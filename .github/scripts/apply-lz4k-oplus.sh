#!/usr/bin/env bash
set -euo pipefail

: "${COMMON_KERNEL_FOLDER:?COMMON_KERNEL_FOLDER is not set}"
COMMON="$COMMON_KERNEL_FOLDER"
PATCH_DIR="/tmp/SukiSU_patch"
PATCH_FILE="$PATCH_DIR/other/zram/zram_patch/5.15/lz4k_oplus.patch"
SRC_DIR="$PATCH_DIR/other/zram/lz4k_oplus"

echo "::group::Apply lz4k_oplus ZRAM patch"
if [ "${KERNEL_FULL_VER:-}" != "android13-5.15.227" ]; then
  echo "lz4k_oplus patch is wired for android13-5.15.227 only (KERNEL_FULL_VER=${KERNEL_FULL_VER:-unknown}); skipping."
  exit 0
fi

rm -rf "$PATCH_DIR"
git clone --depth 1 https://github.com/SukiSU-Nova/SukiSU_patch.git "$PATCH_DIR"
echo "SukiSU_patch commit: $(git -C "$PATCH_DIR" rev-parse HEAD)"
test -f "$PATCH_FILE"
test -d "$SRC_DIR"
echo "依赖目录 other/zram/lz4k_oplus 存在；other/zram/lz4k 属于 lz4k/lz4kd，本补丁不需要复制。"

cd "$COMMON"

if [ -e lib/lz4k_oplus ]; then
  echo "ERROR: lib/lz4k_oplus already exists" >&2
  exit 1
fi
cp -a "$SRC_DIR" lib/lz4k_oplus

if git apply --check "$PATCH_FILE"; then
  git apply "$PATCH_FILE"
  echo "原始 lz4k_oplus.patch 直接应用成功。"
else
  echo "原始 lz4k_oplus.patch 与 5.15.227 基线上下文冲突（基线没有 LZ4K/LZ4KD 前置补丁）。"
  echo "--- patch --dry-run -p1 -F 3 ---"
  patch -p1 --dry-run -F 3 < "$PATCH_FILE" || true

  python3 - <<'PY'
from pathlib import Path


def require(cond, msg):
    if not cond:
        raise SystemExit("lz4k_oplus manual merge: " + msg)


# --- lib/Kconfig: insert the source line directly. Do not use
# `git apply --include=lib/Kconfig` here: when the kernel tree is nested inside
# another git checkout (as in GitHub Actions), git prefixes the working tree
# path before matching --include, so the filter silently skips this file.
p = Path("lib/Kconfig")
s = p.read_text()
if 'source "lib/lz4k_oplus/Kconfig"' not in s:
    anchor = "config BINARY_PRINTF\n"
    require(s.count(anchor) == 1, "lib/Kconfig anchor not found")
    s = s.replace(anchor, 'source "lib/lz4k_oplus/Kconfig"\n' + anchor, 1)
    p.write_text(s)
require('source "lib/lz4k_oplus/Kconfig"' in s, "lib/Kconfig missing source line")

# --- lib/Makefile: original hunk expects LZ4K/LZ4KD lines that do not exist here.
p = Path("lib/Makefile")
s = p.read_text()
if "obj-y += lz4k_oplus/" not in s:
    old = "obj-$(CONFIG_LZ4_DECOMPRESS) += lz4/\n"
    require(s.count(old) == 1, "lib/Makefile anchor not found")
    s = s.replace(old, old + "obj-y += lz4k_oplus/\n", 1)
    p.write_text(s)

# --- drivers/block/zram/Kconfig: add only the lz4k_oplus dependency/choice/default.
p = Path("drivers/block/zram/Kconfig")
s = p.read_text()
if "ZRAM_DEF_COMP_LZ4K_OPLUS" not in s:
    old = "\tdepends on CRYPTO_LZO || CRYPTO_ZSTD || CRYPTO_LZ4 || CRYPTO_LZ4HC || CRYPTO_842\n"
    require(s.count(old) == 1, "zram Kconfig dependency anchor not found")
    s = s.replace(old, "\tdepends on CRYPTO_LZO || CRYPTO_ZSTD || CRYPTO_LZ4 || CRYPTO_LZ4HC || CRYPTO_LZ4K_OPLUS || CRYPTO_842\n", 1)

    anchor = 'config ZRAM_DEF_COMP_LZ4HC\n\tbool "lz4hc"\n\tdepends on CRYPTO_LZ4HC\n\n'
    require(s.count(anchor) == 1, "zram Kconfig choice anchor not found")
    s = s.replace(anchor, anchor + 'config ZRAM_DEF_COMP_LZ4K_OPLUS\n\tbool "lz4k_oplus"\n\tdepends on CRYPTO_LZ4K_OPLUS\n\n', 1)

    anchor = '\tdefault "842" if ZRAM_DEF_COMP_842\n\nconfig ZRAM_WRITEBACK\n'
    require(s.count(anchor) == 1, "zram Kconfig default anchor not found")
    s = s.replace(anchor, '\tdefault "842" if ZRAM_DEF_COMP_842\n\tdefault "lz4k_oplus" if ZRAM_DEF_COMP_LZ4K_OPLUS\n\nconfig ZRAM_WRITEBACK\n', 1)
    p.write_text(s)

# --- drivers/block/zram/zcomp.c: add the backend string only.
p = Path("drivers/block/zram/zcomp.c")
s = p.read_text()
if "lz4k_oplus" not in s:
    anchor = '#if IS_ENABLED(CONFIG_CRYPTO_LZ4HC)\n\t"lz4hc",\n#endif\n'
    require(s.count(anchor) == 1, "zcomp.c LZ4HC anchor not found")
    s = s.replace(anchor, anchor + '#if IS_ENABLED(CONFIG_CRYPTO_LZ4K_OPLUS)\n\t"lz4k_oplus",\n#endif\n', 1)
    p.write_text(s)

print("lz4k_oplus manual merge applied (missing LZ4K/LZ4KD context adapted).")
PY

  # 若使用了会产生拒绝文件的工具，清掉 .rej/.orig
  find "$COMMON" -type f \( -name '*.rej' -o -name '*.orig' \) -delete
fi

# 启用必要配置。基线 gki_defconfig 没有这两个符号。
for cfg in CONFIG_CRYPTO_LZ4K_OPLUS CONFIG_ZRAM_DEF_COMP_LZ4K_OPLUS; do
  if ! grep -q "^${cfg}=" arch/arm64/configs/gki_defconfig; then
    echo "${cfg}=y" >> arch/arm64/configs/gki_defconfig
    echo "defconfig += ${cfg}=y"
  fi
done

# 接线检查
grep -q 'source "lib/lz4k_oplus/Kconfig"' lib/Kconfig
grep -q '^obj-y += lz4k_oplus/$' lib/Makefile
grep -q 'CRYPTO_LZ4K_OPLUS' drivers/block/zram/Kconfig
grep -q '"lz4k_oplus"' drivers/block/zram/zcomp.c
grep -q '^CONFIG_CRYPTO_LZ4K_OPLUS=y$' arch/arm64/configs/gki_defconfig
grep -q '^CONFIG_ZRAM_DEF_COMP_LZ4K_OPLUS=y$' arch/arm64/configs/gki_defconfig
test "$(grep -R '^config CRYPTO_LZ4K_OPLUS$' crypto lib --include='Kconfig' --include='Kconfig.*' | wc -l)" -eq 1
if grep -q 'CRYPTO_LZ4K_OPLUS' crypto/Kconfig crypto/Makefile; then
  echo "ERROR: unexpected CRYPTO_LZ4K_OPLUS wiring in crypto/Kconfig or crypto/Makefile" >&2
  exit 1
fi
echo "lz4k_oplus wiring OK: lib/Kconfig, lib/Makefile, zram Kconfig/zcomp.c, gki_defconfig; crypto/Kconfig & crypto/Makefile need no change."
echo "::endgroup::"
