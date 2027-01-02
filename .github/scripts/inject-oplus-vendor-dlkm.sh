#!/usr/bin/env bash
set -euo pipefail

# Inject the A17 OP-OPEN OPlus hybridswap zram module and its on-device
# vendor_dlkm installer into an unpacked AnyKernel3 directory.

AK3_DIR="${1:?usage: $0 <anykernel3-dir> <oplus_bsp_hybridswap_zram.ko>}"
MODULE_KO="${2:?usage: $0 <anykernel3-dir> <oplus_bsp_hybridswap_zram.ko>}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VENDOR_DIR="$ROOT/.github/vendor-hybridswap"

[ -d "$AK3_DIR" ] || { echo "AnyKernel3 directory not found: $AK3_DIR" >&2; exit 1; }
[ -f "$MODULE_KO" ] || { echo "vendor module not found: $MODULE_KO" >&2; exit 1; }
[ -f "$AK3_DIR/anykernel.sh" ] || { echo "anykernel.sh not found in $AK3_DIR" >&2; exit 1; }

mkdir -p "$AK3_DIR/tools"
cp "$MODULE_KO" "$AK3_DIR/tools/oplus_bsp_hybridswap_zram.ko"
cp "$VENDOR_DIR/selinux-vendor-file.xattr" "$AK3_DIR/tools/selinux-vendor-file.xattr"
cp "$VENDOR_DIR/oplus-vendor-dlkm.sh" "$AK3_DIR/tools/oplus-vendor-dlkm.sh"
chmod 0755 "$AK3_DIR/tools/oplus-vendor-dlkm.sh"

tar -xzf "$VENDOR_DIR/e2fs-aarch64.tar.gz" -C "$AK3_DIR/tools"
# Never ship macOS AppleDouble metadata if the tool archive was repacked on macOS.
find "$AK3_DIR/tools/e2fs-aarch64" -name '._*' -delete
rm -f "$AK3_DIR/tools/._e2fs-aarch64"
chmod 0755 \
    "$AK3_DIR/tools/e2fs-aarch64/bin/debugfs" \
    "$AK3_DIR/tools/e2fs-aarch64/bin/e2fsck" \
    "$AK3_DIR/tools/e2fs-aarch64/lib/ld-musl-aarch64.so.1"

cat > "$AK3_DIR/ZRAM-NATIVE.txt" <<'EOF'
OnePlus Open native ZRAM lz4k_oplus installer
=============================================

This AnyKernel3 package contains:
  * the rebuilt kernel Image with CONFIG_CRYPTO_LZ4K_OPLUS=y
  * tools/oplus_bsp_hybridswap_zram.ko built from the pinned OnePlusOSS
    hybridswap source with a single lz4 -> lz4k_oplus mapping
  * a flash-time patcher that reads the active vendor_dlkm ext4 image, replaces
    only lib/modules/oplus_bsp_hybridswap_zram.ko, restores root:root 0644 and
    security.selinux=u:object_r:vendor_file:s0, runs e2fsck and verifies the
    read-back module before flashing the logical partition with lptools.

The stock /product/bin/init.oplus.nandswap.sh is not replaced. ColorOS still
sets comp_algorithm=lz4, disksize and swap; the rebuilt vendor zram driver
maps that request to lz4k_oplus when the kernel provides the crypto algorithm.
Hybridswap, nandswap, kswapd and vendor_dlkm modules.load are not changed.

Before flashing, uninstall the old KernelSU module "oplus_zram_lz4k_oplus".
After reboot, verify:
  su -c 'cat /sys/block/zram0/comp_algorithm'
  su -c 'cat /sys/block/zram0/disksize'
  su -c 'cat /proc/swaps'
EOF

python3 - "$AK3_DIR/anykernel.sh" <<'PY'
import sys

path = sys.argv[1]
text = open(path, "r", encoding="utf-8").read()
if "prepare_oplus_vendor_dlkm" in text:
    raise SystemExit("anykernel.sh already contains the OPlus vendor_dlkm hook")

block = (
    'if [ -f "$SPLITIMG/ramdisk.cpio" ]; then\n'
    "    unpack_ramdisk\n"
    "    write_boot\n"
    "else\n"
    "    flash_boot\n"
    "fi\n"
)
if text.count(block) != 1:
    raise SystemExit("expected AnyKernel3 boot install block was not found exactly once")

injected = (
    "# OPlus Hybridswap ZRAM vendor module (A17)\n"
    '. "$AKHOME/tools/oplus-vendor-dlkm.sh"\n'
    "prepare_oplus_vendor_dlkm\n"
    "\n"
    + block
    + "\n"
    "# Also flash vendor_dlkm when the boot image has no ramdisk path.\n"
    + "flash_generic vendor_dlkm\n"
)

text = text.replace(block, injected, 1)
open(path, "w", encoding="utf-8").write(text)
PY

echo "Injected OPlus hybridswap module installer into $AK3_DIR"
echo "  module: $(sha256sum "$AK3_DIR/tools/oplus_bsp_hybridswap_zram.ko")"
