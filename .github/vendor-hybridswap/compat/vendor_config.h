#ifndef _OPLUS_HYBRIDSWAP_ZRAM_VENDOR_CONFIG_H_
#define _OPLUS_HYBRIDSWAP_ZRAM_VENDOR_CONFIG_H_

/*
 * The value of these options is determined from the A17 stock module:
 * - Hybridswap, swapd, core and kshrink integration are present.
 * - FG_TASK_UID is present and the module calls is_fg() from oplus_schedinfo.
 * - QCOM panel event notifier is used; OPLUS_FEATURE_DISPLAY selects the
 *   same client IDs (14/15) and callback ABI as the A17 stock module.
 * - kcompressd, ezreclaimd, JANK, zstdn_o and the in-module lz4k backend are
 *   not present in the stock A17 module.
 * - zstdn is listed in the zram backend table and is provided at runtime by
 *   the separate vendor crypto_zstdn module, so it is enabled in C only and
 *   the vendor zstd/ subdirectory is not built here.
 */
#define CONFIG_HYBRIDSWAP_ZRAM 1
#define CONFIG_HYBRIDSWAP 1
#define CONFIG_HYBRIDSWAP_SWAPD 1
#define CONFIG_HYBRIDSWAP_CORE 1
#define CONFIG_KSHRINK_SLABD 1
#define CONFIG_FG_TASK_UID 1
#define CONFIG_QCOM_PANEL_EVENT_NOTIFIER 1
#define CONFIG_IOMMU_DMA_ALLOC_ADJUST_FLAGS 1
#define CONFIG_CRYPTO_ZSTDN 1
#define OPLUS_FEATURE_DISPLAY 1

#endif
