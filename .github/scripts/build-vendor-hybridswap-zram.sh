#!/usr/bin/env bash
set -euo pipefail

# Build the OPlus Hybridswap ZRAM vendor module with the lz4k_oplus mapping.
#
# Usage:
#   build-vendor-hybridswap-zram.sh validation|final
#
# Required environment:
#   VENDOR_SRC     synced vendor/oplus/kernel/mm/hybridswap_zram source tree
#   COMMON_KERNEL  prepared common kernel source tree
#   OUT            common kernel O= build directory (default: $COMMON_KERNEL/out)

MODE="${1:-final}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VENDOR_SRC="${VENDOR_SRC:?VENDOR_SRC is required}"
COMMON_KERNEL="${COMMON_KERNEL:?COMMON_KERNEL is required}"
OUT="${OUT:-$COMMON_KERNEL/out}"
BUILD_DIR="${BUILD_DIR:-$ROOT/build/vendor-hybridswap-zram}"

if [ "$MODE" != "validation" ] && [ "$MODE" != "final" ]; then
    echo "usage: $0 validation|final" >&2
    exit 2
fi

[ -d "$VENDOR_SRC" ] || { echo "vendor source not found: $VENDOR_SRC" >&2; exit 1; }
[ -f "$COMMON_KERNEL/Makefile" ] || { echo "common kernel not found: $COMMON_KERNEL" >&2; exit 1; }
[ -f "$OUT/.config" ] || { echo "kernel .config not found: $OUT/.config" >&2; exit 1; }

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR/src" "$BUILD_DIR/out" "$BUILD_DIR/orig" "$BUILD_DIR/patched"

cp -a "$VENDOR_SRC/." "$BUILD_DIR/src/"

echo "==> Verifying the pinned A16 vendor source"
printf '%s  %s\n' \
    "32d8fa9ef5388cba74d1e2e484556397ef0cabe08c01af21bd2ba37e0089277a" \
    "$BUILD_DIR/src/zram_drv.c" | sha256sum -c -

cp "$BUILD_DIR/src/zram_drv.c" "$BUILD_DIR/orig/zram_drv.c"
sha256sum \
    "$VENDOR_SRC/zram_drv.c" \
    "$VENDOR_SRC/Makefile" \
    "$VENDOR_SRC/zcomp.c" > "$BUILD_DIR/vendor-source.sha256"

echo "==> Applying the lz4k_oplus mapping patch"
patch -p1 --forward --batch -d "$BUILD_DIR/src" \
    < "$ROOT/.github/vendor-hybridswap/patches/0001-zram-map-lz4-to-lz4k_oplus.patch" \
    2>&1 | tee "$BUILD_DIR/patch.log"

printf '%s  %s\n' \
    "6aed3596d764b7e8d9383f54ad18f542a21d3018c888eaffee225a642d066d6c" \
    "$BUILD_DIR/src/zram_drv.c" | sha256sum -c -

cp "$BUILD_DIR/src/zram_drv.c" "$BUILD_DIR/patched/zram_drv.c"
if diff -u --label a/zram_drv.c --label b/zram_drv.c \
    "$BUILD_DIR/orig/zram_drv.c" "$BUILD_DIR/patched/zram_drv.c" \
    > "$BUILD_DIR/zram_drv.diff"; then
    echo "unexpected empty vendor diff" >&2
    exit 1
else
    diff_rc=$?
    [ "$diff_rc" -eq 1 ] || exit "$diff_rc"
fi

cp "$OUT/.config" "$BUILD_DIR/kernel.config"

# Always use the A17 stock CRCs for the module ABI. In validation mode the
# complete table is supplied as KBUILD_EXTRA_SYMBOLS. In final mode the
# Image's own Module.symvers supplies common-kernel symbols and the vendor
# subset supplies only the four external vendor modules.
COMMON_SYMVERS="$OUT/Module.symvers"
HIDDEN_SYMVERS=""
restore_symvers() {
    if [ -n "$HIDDEN_SYMVERS" ] && [ -f "$HIDDEN_SYMVERS" ]; then
        mv -f "$HIDDEN_SYMVERS" "$COMMON_SYMVERS"
    fi
}
trap restore_symvers EXIT

VERIFY_COMMON_ARGS=()
if [ "$MODE" = "final" ] && [ -s "$COMMON_SYMVERS" ] && grep -q 'module_layout' "$COMMON_SYMVERS"; then
    SYMVERS="$ROOT/.github/vendor-hybridswap/a17-vendor.symvers"
    VERIFY_COMMON_ARGS=(--common-symvers "$COMMON_SYMVERS")
    echo "==> Using Image Module.symvers + A17 vendor-module symbol table"
else
    if [ -f "$COMMON_SYMVERS" ]; then
        mv "$COMMON_SYMVERS" "$OUT/Module.symvers.hybridswap-hidden"
        HIDDEN_SYMVERS="$OUT/Module.symvers.hybridswap-hidden"
        echo "==> Temporarily hiding common Module.symvers to avoid duplicate symbol exports"
    fi
    SYMVERS="$ROOT/.github/vendor-hybridswap/a17-stock-versions.symvers"
    echo "==> Using the full A17 stock symbol table for validation/fallback"
fi

export ARCH=arm64
export SUBARCH=arm64
export CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
export LLVM="${LLVM:-1}"
export LLVM_IAS="${LLVM_IAS:-1}"
export LD="${LD:-ld.lld}"
export HOSTLD="${HOSTLD:-ld.lld}"
export AR="${AR:-llvm-ar}"
export NM="${NM:-llvm-nm}"
export OBJCOPY="${OBJCOPY:-llvm-objcopy}"
export OBJDUMP="${OBJDUMP:-llvm-objdump}"
export STRIP="${STRIP:-llvm-strip}"

COMPAT="$ROOT/.github/vendor-hybridswap/compat"
BASE_KCFLAGS="${KCFLAGS:- -D__ANDROID_COMMON_KERNEL__ -O2}"
BASE_KCPPFLAGS="${KCPPFLAGS:-}"

if [ ! -f "$OUT/scripts/module.lds" ]; then
    echo "==> Generating module build support files (scripts/module.lds)"
    make -C "$COMMON_KERNEL" O="$OUT" \
        ARCH=arm64 SUBARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" \
        LLVM="$LLVM" LLVM_IAS="$LLVM_IAS" \
        KCFLAGS="$BASE_KCFLAGS" KCPPFLAGS="$BASE_KCPPFLAGS" \
        -j"$(nproc)" modules_prepare 2>&1 | tee "$BUILD_DIR/prepare.log"
    [ -f "$OUT/scripts/module.lds" ] \
        || { echo "error: modules_prepare did not generate scripts/module.lds" >&2; exit 1; }
fi

KCFLAGS="$BASE_KCFLAGS -I$COMPAT/include -include $COMPAT/vendor_config.h"
KCPPFLAGS="$BASE_KCPPFLAGS"

echo "==> Building oplus_bsp_hybridswap_zram.ko"
make -C "$COMMON_KERNEL" O="$OUT" M="$BUILD_DIR/src" \
    ARCH=arm64 SUBARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" \
    LLVM="$LLVM" LLVM_IAS="$LLVM_IAS" \
    CONFIG_HYBRIDSWAP_ZRAM=m \
    CONFIG_HYBRIDSWAP=y \
    CONFIG_HYBRIDSWAP_SWAPD=y \
    CONFIG_HYBRIDSWAP_CORE=y \
    CONFIG_KCOMPRESSD=n \
    CONFIG_OPLUS_FEATURE_MM_EZRECLAIMD=n \
    CONFIG_CRYPTO_ZSTDN=n \
    CONFIG_CRYPTO_ZSTDN_O=n \
    CONFIG_CRYPTO_LZ4K=n \
    KCFLAGS="$KCFLAGS" \
    KCPPFLAGS="$KCPPFLAGS" \
    KBUILD_EXTRA_SYMBOLS="$SYMVERS" \
    -j"$(nproc)" modules 2>&1 | tee "$BUILD_DIR/build.log"

KO="$BUILD_DIR/src/oplus_bsp_hybridswap_zram.ko"
[ -f "$KO" ] || { echo "built module not found: $KO" >&2; exit 1; }
cp "$KO" "$BUILD_DIR/out/oplus_bsp_hybridswap_zram.ko"

echo "==> Stripping DWARF debug sections (keeping symbols, relocations, __versions and BTF)"
"$STRIP" --strip-debug "$BUILD_DIR/out/oplus_bsp_hybridswap_zram.ko"

KO_SIZE="$(stat -c%s "$BUILD_DIR/out/oplus_bsp_hybridswap_zram.ko")"
echo "==> Stripped module size: $KO_SIZE bytes"
if [ "$KO_SIZE" -ge 1000000 ]; then
    echo "error: module is too large for the OnePlus Open vendor_dlkm image: $KO_SIZE bytes" >&2
    exit 1
fi

echo "==> Module metadata"
modinfo "$BUILD_DIR/out/oplus_bsp_hybridswap_zram.ko" | tee "$BUILD_DIR/modinfo.txt"

echo "==> Verifying A17 KMI and feature compatibility"
python3 "$ROOT/.github/scripts/verify-vendor-hybridswap.py" \
    --module "$BUILD_DIR/out/oplus_bsp_hybridswap_zram.ko" \
    --stock-symvers "$ROOT/.github/vendor-hybridswap/a17-stock-versions.symvers" \
    "${VERIFY_COMMON_ARGS[@]}" \
    --expect-depends "panel_event_notifier,oplus_bsp_kshrink_slabd,oplus_schedinfo,oplus_bsp_zsmalloc" \
    --expect-vermagic-prefix "5.15.227-android13-Infinity" \
    2>&1 | tee "$BUILD_DIR/verify.log"

echo "==> Built module: $BUILD_DIR/out/oplus_bsp_hybridswap_zram.ko"
sha256sum "$BUILD_DIR/out/oplus_bsp_hybridswap_zram.ko"
