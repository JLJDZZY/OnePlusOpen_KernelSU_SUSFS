# Compatibility — OnePlus Open (`SM8550` / `kalama`)

## Supported Device

- **Device:** OnePlus Open
- **Hardware Models:** `CPH2551`
- **SoC:** Qualcomm Snapdragon 8 Gen 2 (`SM8550` / `kalama`)
- **Kernel KMI:** `android13-5.15`
- **Supported ROMs:** Stock ColorOS 17 (`5.15.227`, first-stage merge) and 16 (`5.15.180`)

> **Important:**
> - Always back up your stock `boot.img` / `init_boot.img` before flashing.
> - Match the kernel sublevel in the ZIP filename to your installed firmware (`uname -r`). Never flash a lower kernel sublevel than your running OS.

## Kernel Version Matrix

> **Note:** OnePlus has discontinued OxygenOS. From version 17 onward the stock firmware is **ColorOS 17**, and all builds here target ColorOS 17 going forward.

| Build target | ROM | Kernel Version | Kernel Source Base |
|---|---|---|---|
| `OPEN-COS17-5.15.227` (default) | ColorOS 17 | `android13-5.15.227` | `JLJDZZY/OnePlusOpen_KernelSU_SUSFS` (`kernel-5.15.227` snapshot; first-stage merge) |
| `OPEN-COS16-5.15.180` | ColorOS / OxygenOS 16 | `android13-5.15.180` | `OnePlusOSS/android_kernel_common_oneplus_sm8550` (`oneplus/sm8550_b_16.0.0_oneplus_open`) |

## 5.15.227 合并说明（第一阶段）

`kernel-5.15.227` 是由 OnePlus 5.15.197 源码与 Android common `android13-5.15-lts` (5.15.227) 做三方合并得到的快照。以下 12 个冲突文件目前仍保留 OnePlus 5.15.197 内容，尚未完整合入 5.15.227：

`Documentation/arm64/silicon-errata.rst`、`android/abi_gki_aarch64.xml`、`drivers/android/binder.c`、`drivers/hid/hid-magicmouse.c`、`drivers/hid/hid-multitouch.c`、`fs/exfat/dir.c`、`fs/f2fs/data.c`、`fs/f2fs/file.c`、`kernel/fork.c`、`mm/rmap.c`、`mm/workingset.c`、`net/xfrm/xfrm_input.c`。

`fs/f2fs/sysfs.c`、`fs/f2fs/xattr.c` 取 5.15.227 版本；`fs/f2fs/segment.c` 移除了对未引入的 `f2fs_submit_all_merged_ipu_writes()` 的调用。

工作流在 `Build Kernel` 前还会应用 SukiSU_patch 的 5.15 `lz4k_oplus.patch` 并复制 `other/zram/lz4k_oplus/` 到 `lib/lz4k_oplus/`，写入 `CONFIG_CRYPTO_LZ4K_OPLUS=y` 与 `CONFIG_ZRAM_DEF_COMP_LZ4K_OPLUS=y`。
