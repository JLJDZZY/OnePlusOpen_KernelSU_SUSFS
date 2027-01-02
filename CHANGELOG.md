# Changelog

All notable changes to **OPEN-SUSFS Kernel** for the OnePlus Open (`SM8550` / `kalama`).
Release tags follow `<SUSFS version>-r<N>`; download builds from [Releases](https://github.com/Enawba/OnePlusOpen_KernelSU_SUSFS/releases).

## Unreleased

- Added native A17/OP-OPEN vendor Hybridswap ZRAM integration via a 5.15 `module overlay`: rebuilds `oplus_bsp_hybridswap_zram.ko` from a pinned OnePlusOSS source snapshot, maps `lz4` to `lz4k_oplus` inside the vendor driver, embeds the raw module bytes in the kernel Image, and intercepts only the matching module name in `kernel/module.c`.
- The new AnyKernel3 package is kernel-only: it ships no vendor images or standalone `.ko`, rewrites the installer entrypoint to call only `flash_boot`, and adds build-time guards that reject any `vendor_dlkm`/`vendor_boot`/`system_dlkm`/`dtbo` install payload. It does not modify `/vendor_dlkm`, the ColorOS nandswap script, Hybridswap, `disksize`, swap, or `modules.load`.
- The previous vendor_dlkm patcher package and the earlier KernelSU script-replacement module are obsolete and should not be used; uninstall `oplus_zram_lz4k_oplus` before flashing.
- Known limitation: OnePlusOSS has not published SM8550 ColorOS 17/A17 hybridswap sources; the rebuild uses the latest public A16 source configured and verified against the A17 stock module's KMI, feature set, and panel callback ABI.

## 2027-01-02 — fork: 5.15.227 + lz4k_oplus

### Added
- `kernel-5.15.227` source-snapshot branch: first-stage three-way merge of OnePlus 5.15.197 + Android common `android13-5.15-lts` (5.15.227).
- Workflow step `Apply lz4k_oplus ZRAM patch` (before `Build Kernel`): clones `SukiSU_patch`, copies `other/zram/lz4k_oplus/` to `lib/lz4k_oplus/`, applies `lz4k_oplus.patch` with minimal conflict adaptation, and enables `CONFIG_CRYPTO_LZ4K_OPLUS=y` + `CONFIG_ZRAM_DEF_COMP_LZ4K_OPLUS=y`.

### Changed
- Default Actions target: `OPEN-COS17-5.15.227`; `OPEN-COS17-5.15.197` kept as a compatibility alias only.
- Actions inputs: replaced the free-form `ksu_options` JSON + `include_ksu` with a `ksu_mode` choice (不内置 / 内置 KernelSU Next / 内置 KernelSU) + optional `ksu_ref`; added `kernel_name` (default `Infinity`).
- Default build: optional patches and built-in KernelSU off → `5.15.227-android13-Infinity`.

### Fixed
- `make_release=true` no longer fails when all SUSFS switches are off (previously tried to extract a SUSFS version from empty active keys); release tag base falls back to `nosusfs`.

### Known limitations
- 12 conflicts from the first-stage merge still contain the OnePlus 5.15.197 file contents; see README for the list.


### Added
- Credits to **WildKernels** (fatalcoder524 & contributors), the original project this is based on: README credits and release notes.

### Changed
- Release pages are now compact: a one-line summary, the changelog and a credits line (build config, feature list, manager links and install steps removed).

### Changed
- OnePlus has discontinued OxygenOS: builds now target **ColorOS 17** going forward, and all "ColorOS / OxygenOS 17" wording is now "ColorOS 17" (installer, README, release notes, issue template).
- Release title renamed to *OPEN-SUSFS Kernel for OnePlus Open (ColorOS 17)*.

### Fixed
- Release notes credits showed empty names (e.g. `KernelSU Next Team ()`) because backticks were run as shell commands.

## v2.4.0-r2 — 2026-11-27 — ColorOS 17

### Added
- **ColorOS 17 build** (`OPEN-COS17-5.15.197`, now the default target): `android13-5.15.197` built from [Enawba/android_kernel_common_oneplus_sm8550](https://github.com/Enawba/android_kernel_common_oneplus_sm8550/tree/oneplus/sm8550_c_17.0.0_oneplus_open) (`sm8550_c_17.0.0_oneplus_open`).
- New **OPEN-SUSFS** AnyKernel3 installer: OPEN banner (device, ROM, kernel version), kernel string `OPEN-SUSFS Kernel by Enawba`, and a footer with the project repository and credits.
- `CHANGELOG.md`.

### Changed
- Build targets renamed: `OPEN-5.15.197` → `OPEN-COS17-5.15.197`, `OPEN-5.15.180` → `OPEN-COS16-5.15.180` (old names still accepted).
- 5.15.197 config and manifest moved to `configs/a17` / `manifests/a17` (`os_version` A17); release zips are now named `AK3_OP-OPEN_A17_…`.
- Releases are now published directly (no longer drafts), titled *OPEN-SUSFS Kernel for OnePlus Open (ColorOS 17)*.
- Release tag numbering also counts existing releases (including drafts), so tags never collide.
- README, release notes, credits and issue templates rebranded to this project; third-party manager links point to KernelSU / KernelSU-Next.

### Removed
- WildKernels / WildKSU branding from the installer, README, release notes and issue templates.
- WildKernels toolchain-cache fallback (this repository's own `toolchain-cache` release is used).

## v2.4.0-r1 — 2026-11-24 (draft, never published — removed; superseded by v2.4.0-r2)

- Initial OnePlus Open KernelSU-Next + SUSFS v2.4.0 builds for `android13-5.15.197` and `android13-5.15.180`.
