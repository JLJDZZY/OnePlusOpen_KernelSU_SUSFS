<div align="center">

# OnePlus Open KernelSU + SUSFS（JLJDZZY fork）

[![Device](https://img.shields.io/badge/Device-OnePlus%20Open%20(SM8550)-red)](https://github.com/JLJDZZY/OnePlusOpen_KernelSU_SUSFS)
[![KernelSU-Next](https://img.shields.io/badge/KernelSU_Next-Supported-green)](https://kernelsu-next.github.io/webpage/)
[![KernelSU](https://img.shields.io/badge/KernelSU-Supported-green)](https://kernelsu.org/)
[![SUSFS](https://img.shields.io/badge/SUSFS-Integrated-orange?logo=gitlab)](https://gitlab.com/simonpunk/susfs4ksu)
[![Actions](https://img.shields.io/badge/GitHub%20Actions-builds-green?logo=githubactions&logoColor=white)](https://github.com/JLJDZZY/OnePlusOpen_KernelSU_SUSFS/actions)

</div>

---

## ⚠️ Disclaimer

Flashing a custom kernel carries a risk of bootloops or data loss. Please make sure to:
- 💾 Back up your data and your stock `boot.img` / `init_boot.img` before flashing
- 🧠 Understand how to restore stock boot images via `fastboot` if needed
- By flashing this kernel, **YOU** are choosing to make these modifications and assume full responsibility.

<div align="center">

# **🚨 Proceed at your own risk!**

</div>

---

---

## 🔧 本 fork 当前状态（JLJDZZY）

- **ColorOS 17 目标**：默认 `OPEN-COS17-5.15.227`；源码为同仓库 [`kernel-5.15.227`](https://github.com/JLJDZZY/OnePlusOpen_KernelSU_SUSFS/tree/kernel-5.15.227) 分支快照。
- **内核版本**：`5.15.227`（Android common `android13-5.15-lts`）。`5.15.227` 是 5.15 的最后一个版本，kernel.org 已标记 EOL。
- **合并状态**：第一阶段合并。12 个冲突文件保留 OnePlus 5.15.197 原文件；`fs/f2fs/sysfs.c`、`fs/f2fs/xattr.c` 取 5.15.227 版本；`fs/f2fs/segment.c` 移除了对未引入的 `f2fs_submit_all_merged_ipu_writes()` 的调用。
- **默认构建**：全部可选补丁关闭，`ksu_mode` 默认为“不内置 KernelSU”，输出 `uname -r` 为 `5.15.227-android13-Infinity`。纯净 5.15.227 已实测开机；`lz4k_oplus` crypto 已注册到内核，但原厂 nandswap 脚本仍写入 `lz4`，实际使用由下文 module overlay 用内核内嵌的重建模块替换目标 vendor 模块。
- **lz4k_oplus**：构建前由 workflow 自动应用 [SukiSU_patch 的 lz4k_oplus 补丁](https://github.com/SukiSU-Nova/SukiSU_patch/blob/main/other/zram/zram_patch/5.15/lz4k_oplus.patch)：复制 `other/zram/lz4k_oplus/` 到 `lib/lz4k_oplus/`，并启用 `CONFIG_CRYPTO_LZ4K_OPLUS=y`、`CONFIG_ZRAM_DEF_COMP_LZ4K_OPLUS=y`。该步骤仅对 `android13-5.15.227` 目标生效。

<details>
<summary>仍保留 OnePlus 5.15.197 的 12 个冲突文件</summary>

```text
Documentation/arm64/silicon-errata.rst
android/abi_gki_aarch64.xml
drivers/android/binder.c
drivers/hid/hid-magicmouse.c
drivers/hid/hid-multitouch.c
fs/exfat/dir.c
fs/f2fs/data.c
fs/f2fs/file.c
kernel/fork.c
mm/rmap.c
mm/workingset.c
net/xfrm/xfrm_input.c
```

</details>

## 🧠 原生 `lz4k_oplus` 接入（A17 / OP-OPEN，module overlay）

设备上真正的 ZRAM 提供者是 `/vendor_dlkm/lib/modules/oplus_bsp_hybridswap_zram.ko`（OnePlus vendor 模块），不是 common 树里的 `drivers/block/zram` 或 `zram.ko`。因此只设置 `CONFIG_ZRAM_DEF_COMP="lz4k_oplus"` 不会改变设备行为：原厂 `/product/bin/init.oplus.nandswap.sh` 会在 `boot_completed` 阶段显式写入 `comp_algorithm=lz4`，然后才设置 `disksize`、`mkswap` 和 `swapon`。

`fix/zram-native-init` 采用 **module overlay**，只刷内核 `Image`，不修改 `vendor_dlkm`、`vendor_boot`、`system_dlkm`、`dtbo` 或其他系统分区：

1. common Image 继续编入 `lz4k_oplus` crypto 算法（保持 `CONFIG_CRYPTO_LZ4K_OPLUS=y`）。
2. 在 `Build Kernel` 编译 Image 之前，用固定到 OnePlusOSS A16 提交 `14c3663` 的 `vendor/oplus/kernel/mm/hybridswap_zram` 源码树重建 `oplus_bsp_hybridswap_zram.ko`；唯一逻辑补丁把 `comp_algorithm_store()` 里用户态请求的 `"lz4"` 映射为 `"lz4k_oplus"`（前提是 `crypto_has_comp("lz4k_oplus")` 可用）。
3. 构建脚本检查源码哈希、219 条 A17 原厂符号版本、218 条未解析符号、四个依赖模块以及关键 Hybridswap 函数；去掉 DWARF 但保留符号/重定位/`__versions`。
4. [embed-oplus-zram-overlay.py](.github/scripts/embed-oplus-zram-overlay.py) 生成数据头，把重建模块的原始未压缩字节直接链接进 Image。目标内核补丁见 [0001-oplus-zram-module-overlay.patch](.github/vendor-hybridswap/module-overlay/0001-oplus-zram-module-overlay.patch)：5.15 的 `kernel/module.c` 在首次 `setup_load_info()` 识别出模块名后，只对 `oplus_bsp_hybridswap_zram` 分配并校验内嵌副本（重新执行 `module_sig_check()`、`elf_validity_check()` 和 `setup_load_info()`），全部通过后才释放原厂缓冲区并替换；分配或校验失败则继续加载原厂模块。其他模块的加载路径不变。
5. 构建完成后 [verify-embedded-zram.py](.github/scripts/verify-embedded-zram.py) 检查最终 Image 包含完整模块字节和 `OPLUS_ZRAM_OVERLAY_ACTIVE_20270102` 标记，并用最终 Image 的 `Module.symvers` 再次核对 KMI。
6. [make-anykernel-kernel-only.py](.github/scripts/make-anykernel-kernel-only.py) 把目标 AnyKernel3 入口改成只调用 `split_boot`、`repack_ramdisk`（仅当 boot 带 ramdisk）和 `flash_boot`；[verify-kernel-only-ak3.py](.github/scripts/verify-kernel-only-ak3.py) 会拒绝调用 `write_boot`/`flash_generic` 的入口、任何 `vendor_dlkm`/`vendor_boot`/`system_dlkm`/`dtbo`/`e2fs` 输入、独立 `.ko` 和额外安装脚本。原厂 `/product/bin/init.oplus.nandswap.sh`、`disksize`、swap、Hybridswap 参数和 `modules.load` 都不修改。

内嵌模块由上述构建脚本生成，没有签名尾。该内核未开启 `CONFIG_MODULE_SIG_FORCE`，且 `android/abi_gki_modules_protected` 与 `android/abi_gki_modules_exported` 清单为空，因此加载会成功并正常记录 unsigned module taint；若以后启用强制签名或保护清单，需同步为内嵌模块配置签名，否则 `module_sig_check()` 会让 overlay 回退到原厂模块。

限制与注意事项：

- OnePlusOSS 目前没有公开 SM8550 的 ColorOS 17/A17 vendor hybridswap 源码，重建使用公开的最新 A16 源码；构建已对齐 A17 模块的 KMI/符号/功能开关和面板回调 ABI，但这仍是 A16 源码级替代，不能等同于拿到了 A17 原厂源码。
- 该 module overlay 只对 `OP-OPEN` + `A17` 构建生效；其它目标保持原打包行为。
- 之前用于替换 `/product/bin/init.oplus.nandswap.sh` 的 KernelSU 模块 `oplus_zram_lz4k_oplus` 已废弃，刷入前请在 KernelSU 管理器卸载它，避免两套机制并存。
- 刷机前仍然建议备份当前 `boot`、`init_boot`、`vendor_boot` 和 `vendor_dlkm`；本次新方案只写 boot，回滚只需刷回上一版 boot Image（或完整原厂 boot 备份）。`vendor_dlkm` 不会被改动。
- 旧的会修改 `vendor_dlkm` 的刷机包已经废弃，不应再用。

刷入后验证：

```sh
su -c 'cat /sys/block/zram0/comp_algorithm'   # 应看到 [lz4k_oplus]
su -c 'cat /sys/block/zram0/disksize'         # 应仍为 ColorOS 设置的容量
su -c 'cat /proc/swaps'                       # 应有 /dev/block/zram0
su -c 'dmesg | grep -i oplus_zram_overlay'    # 应出现 using embedded oplus_bsp_hybridswap_zram
su -c 'dmesg | grep -iE "HYB_ZRAM|zram|nandswap"'
su -c 'logcat -b all -d | grep -iE "avc: denied|nandswap|hybridswap"'
```

如果内嵌副本校验失败或加载失败，`dmesg` 会显示 `oplus_zram_overlay` 相关日志，内核继续使用原厂模块（不会因此无法开机），但 ZRAM 仍是 `lz4`。最终 AnyKernel3 ZIP 内附带 `kernel.config`、`vendor-hybridswap-build.log`、`vendor-hybridswap-prepare.log`、`vendor-hybridswap-verify.log`、`vendor-hybridswap-verify-image.log`、`vendor-hybridswap-embed.log`、`vendor-hybridswap.modinfo` 和 `ZRAM-OVERLAY.txt`，不包含 vendor 分区镜像或独立 `.ko`。

## 📱 Device Information & Compatibility

This repository builds **OnePlus Open** GKI AnyKernel3 packages from the [`kernel-5.15.227`](https://github.com/JLJDZZY/OnePlusOpen_KernelSU_SUSFS/tree/kernel-5.15.227) source-snapshot branch in this fork. The snapshot is a first-stage merge of Enawba's OnePlus 5.15.197 tree and Android common `android13-5.15-lts` (5.15.227); the workflow/build framework comes from [Enawba/OnePlusOpen_KernelSU_SUSFS](https://github.com/Enawba/OnePlusOpen_KernelSU_SUSFS).

| Property | Value |
|---|---|
| **Device** | OnePlus Open |
| **Supported Models** | `CPH2551` |
| **SoC / Platform** | Qualcomm Snapdragon 8 Gen 2 (`SM8550` / `kalama`) |
| **Kernel KMI** | `android13-5.15` |
| **Supported ROMs** | Stock ColorOS 17 (5.15.227 first-stage merge), ColorOS / OxygenOS 16 (5.15.180) |
| **Kernel `uname`** | `5.15.227-android13-Infinity` (default build) |

### Supported Kernel Versions

> **Note:** OnePlus has discontinued OxygenOS. From version 17 onward the stock firmware is **ColorOS 17**, and all builds here target ColorOS 17 going forward.

| Build target | ROM | Kernel Version | Source Tree |
|---|---|---|---|
| `OPEN-COS17-5.15.227` (default) | ColorOS 17 | `android13-5.15.227` | [kernel-5.15.227](https://github.com/JLJDZZY/OnePlusOpen_KernelSU_SUSFS/tree/kernel-5.15.227) *(OnePlus 5.15.197 + `android13-5.15-lts` 5.15.227, first-stage merge)* |
| `OPEN-COS16-5.15.180` | ColorOS / OxygenOS 16 | `android13-5.15.180` | `OnePlusOSS/android_kernel_common_oneplus_sm8550` (`oneplus/sm8550_b_16.0.0_oneplus_open`) |

> **Note:** Always verify your running kernel (`uname -r`) matches the target ZIP version before flashing. Do not flash an older kernel sublevel than your installed firmware.

> **First run:** enable `mirror_toolchains` on the first workflow run in this repo so the `toolchain-cache` release gets populated.

---

### Actions 选项

在 `Actions → 构建并发布 OnePlus Open 内核 → Run workflow` 中：

| 选项 | 默认 | 说明 |
|---|---|---|
| `op_model` | `OPEN-COS17-5.15.227` | 目标选择；旧的 `OPEN-COS17-5.15.197` 仍作为兼容别名被识别 |
| `kernel_name` | `Infinity` | 自定义内核名字（`uname -r` 的 `android13-<名字>` 后缀） |
| `ksu_mode` | `不内置（使用 init_boot 的 KernelSU LKM）` | 三选一：不内置 / 内置 KernelSU Next / 内置 KernelSU |
| `ksu_ref` | 空 | 内置 KernelSU 时的分支 / 标签 / commit；留空时 Next 用 dev、KernelSU 用 main |
| `susfs` / `opt` / `ds` / `bbg` / `bbr` / `bbr3` / `ttl` / `ip_set` / `unicode` / `ntsync` / `sdp900ma` | 全部 `false` | 可选的内核功能开关 |
| `use_module_blacklist` | `false` | 是否启用原 Oplus vendor 模块黑名单 |
| `fixed_extra_patches` | `false` | 是否启用那批固定附加补丁（ABI 清理、gki_ptrace、module overlay、tmpfs、qdisc、Fake config.gz、vendor 模块过滤） |
| `optimize_level` | `O2` | `O2` 或 `O3` |
| `mlgo` | `false` | MLGO 编译优化（原厂 Clang 不支持时会自动跳过） |
| `clean_build` | `false` | 不使用 ccache 的干净构建 |
| `debug` | `false` | 输出调试日志与中间产物 |
| `mirror_toolchains` | `false` | 首次在 fork 里构建时请设为 `true` |
| `build_timestamp` | 空 | 写入 uname 的自定义构建时间 |
| `android13-5_15_susfs_branch_or_commit` | 空 | SUSFS 的 5.15 分支或 commit |

> `lz4k_oplus` 没有单独的开关：当 `KERNEL_FULL_VER` 为 `android13-5.15.227` 时，步骤会在 `Build Kernel` 之前自动执行。
> 勾选 `make_release` 也支持所有 SUSFS 开关都关闭的配置：此时 Release tag 前缀使用 `nosusfs`（例如 `nosusfs-r1`），标题/说明显示 No SUSFS。

## 🔗 Additional Resources

- 🏠 [Project Repository](https://github.com/JLJDZZY/OnePlusOpen_KernelSU_SUSFS)
- 📝 [Changelog](CHANGELOG.md)
- 📦 [Actions builds / artifacts](https://github.com/JLJDZZY/OnePlusOpen_KernelSU_SUSFS/actions)
- 🐺 [WildKernels OnePlus_KernelSU_SUSFS (original project)](https://github.com/WildKernels/OnePlus_KernelSU_SUSFS) · [WildKernels Kernel Patches](https://github.com/WildKernels/kernel_patches)
- 🌿 [COS 17 Kernel Source (5.15.227 snapshot)](https://github.com/JLJDZZY/OnePlusOpen_KernelSU_SUSFS/tree/kernel-5.15.227)
- ⚡ [Kernel Flasher](https://github.com/fatalcoder524/KernelFlasher)
- 🔧 [KernelSU-Next Manager](https://github.com/KernelSU-Next/KernelSU-Next/releases) / [KernelSU Manager](https://github.com/tiann/KernelSU/releases)
- 🥷 [SUSFS Userspace Module](https://github.com/sidex15/ksu_module_susfs/releases)

---

## ✨ Features

- 🔐 **KernelSU / KernelSU-Next**: Kernel-mode root solution for Android GKI devices
- 🥷 **SUSFS**: Integrated `susfs4ksu` kernel patches for mount, path, kstat, uname, cmdline, and memory-map hiding, plus ADB JDWP socket hiding
- 🛡️ **BBG (Baseband Guard)**: LSM-based security protecting critical device partitions
- 🖧 **BBRv1 & BBRv3**: Improved TCP congestion control
- 🚦 **CAKE & PIE qdisc Support**: Better network schedulers
- ✅ **Thin LTO**: Link Time Optimization enabled
- ✅ **MLGO**: Machine Learning-Guided Optimization (`-mllvm -regalloc-enable-advisor=release`), applied only when the toolchain's Clang supports it (the stock OnePlus Open Clang `r450784e` may not)
- 🚀 **Optimisation Patches**: Memory, I/O, CPU scheduler, and network tunings
- 🌐 **TTL Target Support**: Network packet TTL/HL modification
- 🧱 **IP Set & IPv6 NAT Support**: Advanced firewall and IPv6 NAT capabilities
- ⚡️ **TMPFS XATTR / POSIX ACL**: Extended tmpfs support for meta-modules and Mountify
- </> **Unicode Bypass Fix**: Mitigates path traversal detections using non-printable Unicode codepoints
- 🖥️ **Droidspaces Support**: Portable Linux container support
- 🔃 **NTSync**: Low-latency Windows NT synchronization primitives
- 🔌 **Faster SDP charging**: Allow 900 mA instead of 500 mA on USB data (SDP) ports when the host port supports 900 mA (USB 3.0)

---

## 📋 Installation Instructions

### Prerequisites
- Unlocked bootloader on your **OnePlus Open**
- Stock `boot.img` / `init_boot.img` backed up for your exact current ColorOS build
- Existing root access (Magisk / KernelSU / APatch) to flash via Kernel Flasher

### Steps (via Kernel Flasher)
1. Download the matching `AK3_OP-OPEN_*.zip` for your Android & kernel version from the latest [Actions run](https://github.com/JLJDZZY/OnePlusOpen_KernelSU_SUSFS/actions).
2. If migrating from another root method:
   - **Magisk:** Perform a complete Magisk uninstall **after** flashing the AnyKernel3 ZIP.
   - **KernelSU LKM (`init_boot`/`boot` patched):** Restore stock `init_boot.img` / `boot.img` first so LKM does not conflict with GKI KernelSU.
   - **APatch:** Clean up `/data/adb` leftovers **after** flashing the AnyKernel3 ZIP.
3. Flash the AnyKernel3 ZIP to your active slot using [Kernel Flasher](https://github.com/fatalcoder524/KernelFlasher/releases).
4. Install the matching [KernelSU-Next](https://github.com/KernelSU-Next/KernelSU-Next/releases) (or [KernelSU](https://github.com/tiann/KernelSU/releases)) Manager APK and flash [sidex15/ksu_module_susfs](https://github.com/sidex15/ksu_module_susfs/releases) inside the manager.
5. Reboot and verify `uname -r` and root status.

---

## 🌟 Credits

**OPEN-SUSFS Kernel** is built and maintained by **[Enawba](https://github.com/Enawba)** — [Enawba/OnePlusOpen_KernelSU_SUSFS](https://github.com/Enawba/OnePlusOpen_KernelSU_SUSFS). 本 fork 的 5.15.227 / lz4k_oplus 改动由 JLJDZZY 维护。

This project is based on **[WildKernels/OnePlus_KernelSU_SUSFS](https://github.com/WildKernels/OnePlus_KernelSU_SUSFS)** by **fatalcoder524 and the WildKernels contributors**. The build framework, CI workflows, compatibility layer, kernel patches ([WildKernels/kernel_patches](https://github.com/WildKernels/kernel_patches)) and the AnyKernel3 installer ([WildKernels/AnyKernel3](https://github.com/WildKernels/AnyKernel3)) all come from their work. Huge thanks to them.

<div align="center">

| 🔧 **Project** | 👨‍💻 **Developer / Maintainer** | 🔗 **Link** |
|:---------------:|:----------------:|:-----------:|
| **OPEN-SUSFS Kernel** | Enawba | [![GitHub](https://img.shields.io/badge/GitHub-Enawba-blue?style=flat-square&logo=github)](https://github.com/Enawba/OnePlusOpen_KernelSU_SUSFS) |
| **COS 17 Kernel Source** | Enawba | [![GitHub](https://img.shields.io/badge/GitHub-sm8550__kernel-blue?style=flat-square&logo=github)](https://github.com/Enawba/android_kernel_common_oneplus_sm8550) |
| **WildKernels (original project)** | fatalcoder524 & contributors | [![GitHub](https://img.shields.io/badge/GitHub-WildKernels-blue?style=flat-square&logo=github)](https://github.com/WildKernels/OnePlus_KernelSU_SUSFS) |
| **Kernel Patches** | WildKernels | [![GitHub](https://img.shields.io/badge/GitHub-kernel__patches-blue?style=flat-square&logo=github)](https://github.com/WildKernels/kernel_patches) |
| **AnyKernel3 (fork)** | WildKernels | [![GitHub](https://img.shields.io/badge/GitHub-AnyKernel3-blue?style=flat-square&logo=github)](https://github.com/WildKernels/AnyKernel3) |
| **KernelSU** | tiann | [![GitHub](https://img.shields.io/badge/GitHub-tiann-blue?style=flat-square&logo=github)](https://github.com/tiann/KernelSU) |
| **KernelSU-Next** | rifsxd | [![GitHub](https://img.shields.io/badge/GitHub-rifsxd-blue?style=flat-square&logo=github)](https://github.com/KernelSU-Next/KernelSU-Next) |
| **Magic-KSU** | 5ec1cff | [![GitHub](https://img.shields.io/badge/GitHub-5ec1cff-blue?style=flat-square&logo=github)](https://github.com/5ec1cff/KernelSU) |
| **SUSFS** | simonpunk | [![GitLab](https://img.shields.io/badge/GitLab-simonpunk-orange?style=flat-square&logo=gitlab)](https://gitlab.com/simonpunk/susfs4ksu.git) |
| **SUSFS Module** | sidex15 | [![GitHub](https://img.shields.io/badge/GitHub-sidex15-blue?style=flat-square&logo=github)](https://github.com/sidex15/ksu_module_susfs) |
| **AnyKernel3** | osm0sis | [![GitHub](https://img.shields.io/badge/GitHub-osm0sis-blue?style=flat-square&logo=github)](https://github.com/osm0sis/AnyKernel3) |
| **Baseband Guard** | vc-teahouse | [![GitHub](https://img.shields.io/badge/GitHub-vc--teahouse-blue?style=flat-square&logo=github)](https://github.com/vc-teahouse/Baseband-guard.git) |
| **Droidspaces** | ravindu644 | [![GitHub](https://img.shields.io/badge/GitHub-ravindu644-blue?style=flat-square&logo=github)](https://github.com/ravindu644/Droidspaces-OSS.git) |
| **OnePlus Kernel Source** | OnePlusOSS | [![GitHub](https://img.shields.io/badge/GitHub-OnePlusOSS-blue?style=flat-square&logo=github)](https://github.com/OnePlusOSS) |

</div>

---

## 💬 Support

If you encounter any issues specific to these OnePlus Open builds, open an issue in [JLJDZZY/OnePlusOpen_KernelSU_SUSFS](https://github.com/JLJDZZY/OnePlusOpen_KernelSU_SUSFS/issues).
