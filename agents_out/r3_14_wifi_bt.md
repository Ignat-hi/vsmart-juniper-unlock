# R3-14 — juniper (SM6125) Wi-Fi / Bluetooth / FM: stock architecture, blobs, kernel needs, Android 16 porting notes

Date 2026-12-21 · host-only (no adb, no phone) · workspace `C:\Users\Ignat\Downloads\Experiment\vsmart`.

Evidence base: stock images `/root/stock/*.img` (WSL; `vendor.img` sha256 `b4f113877d8bd5c2c0d5732f85514afea9e9758ed669872fc5b134be159314ca`, mounted ro as `/root/r3_08_vendor`, `/root/r3_08_system`), stock text tree `E:\wsl\stock\tree\vendor\` (`ls_vendor.txt`, `links_vendor.txt`), boot ramdisk `device_tree_extracted/fstab/init_hw/`, `refs/_dtb_split/07.dtb` → `agents_out/_r3_dtb/split_dts/07.dts`, persist backup `refs/backup/persist.img.gz`, sibling `agents_out/r3_02_sm6125_kernel.md`, saved LineageOS `lineage-23.2` copies in `agents_out/_r3_wifi/los/`. Web sources cited inline (§6).
Stock OTA baseline: `vsmart/juniper_rus/juniper:10/QKQ1.200603.001/V441E_RUS_U_A5_201208`, SPL 2020-12-01.

---

## 0. Bottom line

1. **Radio**: `vendor.qcom.bluetooth.soc=cherokee` — a Qualcomm **WCN3990** combo (WLAN via **ICNSS** `qcom,icnss@C800000` + `wlan_msa_region@53300000`; BT+FM via **SLIMbus** `slim@a340000` → `qcom,btfmslim_slave`). Firmware build IDs from `verinfo`: `WLAN.HL.3.0.2-00542-QCAHLSWMTPLZ-1`, `BTFM.CHE.2.1.4-00571-QCACHROMZ-1`.
2. **Stock WLAN**: out-of-tree, signed `qca_cld3_wlan.ko` (12,913,158 B, module name `wlan`, vermagic `4.14.117-perf+ SMP preempt mod_unload modversions aarch64`, depends empty), insmod'd from `init.target.rc:168`; config `vendor/etc/wifi/WCNSS_qcom_cfg.ini` (13,502 B); firmware `wlanmdsp.mbn` + 31 `bdwlan.*` from the mounted **modem** partition (`/vendor/firmware_mnt/image/`); MAC file symlink `/vendor/firmware/wlan/qca_cld/wlan_mac.bin → /mnt/vendor/persist/wlan_mac.bin`.
3. **Stock stack is HIDL everywhere**: `android.hardware.wifi@1.0-service` (HIDL 1.3 IWifi), vendor `wpa_supplicant` HIDL 1.2 / `hostapd` HIDL 1.1, `android.hardware.bluetooth@1.0-service-qti` (IBluetoothHci; **the same binary also registers FM `vendor.qti.hardware.fm@1.0::IFmHci`**), vendor BT audio 2.0 / SAR 1.0 / btconfigstore 1.0.
4. **Android 16 / LOS 23.2**: Wi-Fi must move to the **AIDL** HAL stack — `android.hardware.wifi-service` (IWifi/default v4) + AIDL `wpa_supplicant`/`hostapd` built from `external/wpa_supplicant_8` + LineageOS `hardware_qcom_wlan` legacy/qcwcn (`libwifi-hal-qcom`, `libwifi-hal-ctrl`, `lib_driver_cmd_qcwcn`). **Do not carry the stock HIDL Wi-Fi service/wpa_supplicant/hostapd/wifilearner.** LOS 23.2 sm6125-common does exactly this (`agents_out/_r3_wifi/los/common.mk` L271-288, `BoardConfigCommon.mk` L113-126).
5. **Bluetooth on Android 16 still accepts HIDL**: A16 stack probes AIDL `IBluetoothHci` first and falls back to HIDL `android.hardware.bluetooth@1.0::IBluetoothHci/default` (declared in sm6125-common `manifest.xml` L13-15; proven on LOS 23.2 bring-ups). Keep the stock QTI vendor blobs (service, impl-qti, hidlclient, btnv, audio 2.0, SAR, btconfigstore) but **match the VINTF to juniper's blob versions** (juniper has `bluetooth_sar@1.0` and `btconfigstore@1.0`, sm6125-common declares `bluetooth_sar@1.1` and `btconfigstore@2.0`).
6. **Kernel**: stock = monolithic helpers in-tree (ICNSS, CNSS_UTILS, CNSS_GENL, CNSS_PREALLOC, CFG80211, BT, BTFM_SLIM, SLIMBUS_MSM_NGD) **without** an in-tree WLAN host driver (`ginkgo-q-oss @82e7d595` is the same shape — no `qcacld-3.0`). `LineageOS/android_kernel_xiaomi_sm6125` (4.14.357) has in-tree `drivers/staging/qcacld-3.0` + `qca-wifi-host-cmn` + `fw-api`; `arch/arm64/configs/vendor/xiaomi-trinket.config` L31 sets `CONFIG_QCA_CLD_WLAN=y`. → Track B (in-tree) is the no-blob path; Track A (ginkgo-q-oss + stock `qca_cld3_wlan.ko`) needs `CONFIG_MODULE_SIG_FORCE` off and a matching CRC (`Module.symvers`) check (reconciles with R3-02).
7. **FM**: HIDL `vendor.qti.hardware.fm@1.0` blobs + `FM2` app; `vendor.audio.feature.fm.enable=true`. `init.qti.fm.rc` → `init.qti.fm.sh` writes `/sys/module/radio_iris_transport/parameters/fmsmd_set`, which **does not exist in the juniper kernel** (no module/symbol/DT node); the script is not `set -e` and continues into `fm_qsoc_patches 199217 0` → sets `vendor.hw.fm.init=1`. FM is optional, treat as last.
8. **A30s template is not usable for Wi-Fi/BT**: `refs/device_samsung_a30s` is Exynos 7904 with Samsung **mx140** Wi-Fi (`.hcf` blobs, proprietary-files.txt L72-83), no WCNSS/QCA at all, and its `device.mk`/`Lineage_a30s.mk` carry no Wi-Fi/BT HAL packages. Use LineageOS `sm6125-common` + `ginkgo` (lineage-23.2) as the Wi-Fi/BT template instead.

---

## 1. Stock architecture (evidence)

### 1.1 Chip / interfaces
- WCN3990 WLAN is hosted by the **ICNSS** (Integrated CNSS Service) block, a QMI-based service running on the WLAN subsystem; BT/FM is a **SLIMbus** slave. Source: `07.dts` (see 1.2), `ver_info.txt` in the modem partition, `vendor/build.prop` (`vendor.qcom.bluetooth.soc=cherokee`).
- `vendor/ueventd.rc` (text tree): `firmware_directories /vendor/firmware_mnt/image/`; `/dev/wlan 0660 wifi wifi`; `/dev/smd7 smd2 smd3 0660 bluetooth bluetooth`; `/dev/btpower 0660 bluetooth system`; `/dev/msm_fm 0660 system audio`; `/dev/wcnss_wlan`, `/dev/wcnss_ctrl`.
- `vendor/etc/fstab.qcom`: `by-name/modem → /vendor/firmware_mnt` (vfat ro, uid 1000, `firmware_file`), `by-name/bluetooth → /vendor/bt_firmware` (vfat ro, uid 1002 gid 3002), `by-name/persist → /mnt/vendor/persist` (ext4).

### 1.2 Device tree (decompiled `07.dts`, = `agents_out/_r3_dtb/split_dts/07.dts`)
| node | lines | content (key properties) |
|---|---|---|
| `bluetooth: bt_wcn3990` | ~5630-5645 | `compatible = "qca,wcn3990"`; `qca,bt-vdd-{io,core,pa,xtal}-supply` + voltage/current regulators |
| `slim_qca: slim@a340000` → `btfmslim_codec: wcn3990` | ~5674-5698 | `compatible = "qcom,slim-ngd"`, status ok; child `compatible = "qcom,btfmslim_slave"`, `elemental-addr = [00 01 20 02 17 02]`, `qcom,btfm-slim-ifd = "btfmslim_slave_ifd"` |
| `icnss: qcom,icnss@C800000` | ~15622-15650 | `compatible = "qcom,icnss"`; `iommus = <0x5e 0x80 1>`, `qcom,wlan-msa-memory = <0x100000>`, `qcom,wlan-msa-fixed-region = <0x1f9>` (→ `wlan_msa_region@53300000`, 2 MB), supplies `vdd-cx-mx`, `vdd-1.8-xo`, `vdd-1.3-rfa`, `vdd-3.3-ch0`, `qcom,smp2p_map_wlan_1_in` |
| `wlan_msa_mem: wlan_msa_region@53300000` | ~15795-15800 | 2 MB reserved MSA region used by ICNSS |
| `sm6150_snd` | — | `qcom,wcn-btfm = <0x01>` (BT/FM codec link into the audio machine driver) |
| FM | — | **no iris/FM DT node** (matches absence of `radio_iris_transport` in vmlinux) |

### 1.3 Kernel config + WLAN module
Stock config (`agents_out/_r3_phone/juniper_config.txt`, quoted by R3-02):
- WLAN/CNSS path built in: `CONFIG_ICNSS=y`, `CONFIG_ICNSS_QMI=y`, `CONFIG_CNSS_UTILS=y`, `CONFIG_CNSS_GENL=y`, `CONFIG_WCNSS_MEM_PRE_ALLOC=y`, `CONFIG_CLD_LL_CORE=y`, `CONFIG_CFG80211=y` (`_INTERNAL_REGDB`, `_CERTIFICATION_ONUS`, `_REG_CELLULAR_HINTS`), `CONFIG_RFKILL=y`.
- BT path: `CONFIG_BT=y`, `_BREDR`, `_HS`, `_LE`, `CONFIG_MSM_BT_POWER=y`, `CONFIG_BTFM_SLIM=y`, `CONFIG_BTFM_SLIM_WCN3990=y`, `CONFIG_SLIMBUS=y`, `CONFIG_SLIMBUS_MSM_NGD=y`.
- Module plumbing: `CONFIG_MODVERSIONS=y`, `CONFIG_MODULE_SIG=y`, `CONFIG_MODULE_SIG_FORCE=y`, `CONFIG_MODULE_SIG_ALL=y`, `CONFIG_MODULE_SIG_SHA512=y`, `CONFIG_LOCALVERSION="-perf"`.
- **No `CONFIG_QCA_CLD_WLAN`** in the stock kernel config, no `CONFIG_MAC80211`, no `CONFIG_BT_HCIUART`.

`/vendor/lib/modules/qca_cld3_wlan.ko` (12,913,158 B, sha256 `10e04cddb37ecac9c8b9b6ed474233f0005beef36e6001712caeceb1c2433b25`):
`vermagic=4.14.117-perf+ SMP preempt mod_unload modversions aarch64`, `name=wlan`, `depends=` (empty; `modules.dep` entry `/vendor/lib/modules/qca_cld3_wlan.ko:`), license `Dual BSD/GPL`, author `Qualcomm Atheros`, description `WLAN HOST DEVICE DRIVER`, signed PKCS#7 sha512 (`Build time autogenerated kernel key`). 415 undefined symbols — `cfg80211_*`, `icnss_*`, `cnss_utils_*`, `wcnss_prealloc_*`, `smp2p_*` (all exported by stock vmlinux; `Module.symvers.juniper` has 11,459 CRCs — R3-02 §2). Strings mention `wlan/qca_cld/WCNSS_qcom_cfg.ini`, `wlan/qca_cld/wlan_mac.bin`, `wlan/qca_cld/grippower.info`, "using MAC address from wlan_mac.bin", `cnss_utils_get_wlan_mac_address`.
Loaded by boot-ramdisk `init.target.rc` L168 (`on boot` at L103): `insmod /vendor/lib/modules/qca_cld3_wlan.ko`.

### 1.4 Firmware partitions (flashed from stock OTA `firmware-update/`, not part of vendor.img)
Provenance: `ota_meta/updater-script` L82-83 (`firmware-update/NON-HLOS.bin` → modem, `firmware-update/BTFM.bin` → bluetooth).

**modem / NON-HLOS.bin** (111,767,552 B; FAT16, mount-image verified from `/root/r3_wifi_scratch/NON-HLOS.bin`, sha256 `2475a47d…`) → `/vendor/firmware_mnt/`:
| path | size | note |
|---|---|---|
| `image/wlanmdsp.mbn` | 3,701,736 | WLAN subsystem firmware loaded by ICNSS |
| `image/bdwlan.*` (31 files: `bdwlan.bin`; `bdwlan.b04 b07 b09 b0a b0b b0d b0e b0f b14 b15 b30–b38`; `bdwlan.102 104 105 106 107 108 109 10e 10f 202 203`) | 26,328 B each (sample) | board-data (BDF) selected by DT/board id |
| `image/modem_pr/…`, `image/*` (modem DSP) | — | modem (not Wi-Fi, do not touch) |
| `verinfo/ver_info.txt` | — | `WLAN.HL.3.0.2-00542-QCAHLSWMTPLZ-1`, `BTFM.CHE.2.1.4-00571-QCACHROMZ-1`, apps `LA.UM.8.11-03800-NICOBAR.0` |

**bluetooth / BTFM.bin** (765,952 B; FAT16; sha256 `432ba412…`) → `/vendor/bt_firmware/`:
| file | size | note |
|---|---|---|
| `image/crbtfw11.tlv` | 29,368 | **cherokee-family BT patch files (`cr*`)** — the vendor `android.hardware.bluetooth@1.0-impl-qti.so` contains `crbtfw` strings |
| `image/crbtfw20.tlv` | 56,180 | |
| `image/crbtfw21.tlv` | 225,620 | |
| `image/crnv11.bin` | 2,798 | BT NV |
| `image/crnv20.bin` | 3,936 | |
| `image/crnv21.bin` | 4,591 | |
| `image/apbtfw10/11.tlv`, `apnv10/11.bin` | 56,052 / 225,620 / 1,243 / 4,756 | APQ variant (`ap*`), not used on phone |

### 1.5 Configs, firmware symlinks, persist
- `E:\wsl\stock\tree\vendor\etc\wifi\WCNSS_qcom_cfg.ini` (13,502 B): stock QCA CLD config (WT/Vsmart edits, e.g. `Chk54586 wangyouxi.wt modify 20200515`); `Intf0MacAddress=000AF58989FF` (QCA placeholder), `gEnableMacAddrSpoof=1` (L357), `gEnableImps=1`, `gEnableBmps=1`, `gChannelBondingMode5GHz=1`, `gNeighborLookupThreshold=76`, `gEnablePowerSaveOffload=2` (L224), `hostscan_adaptive_dwell_mode_no_conn=2` (L502), ends `END` (L506). Differs from sm6125-common's Xiaomi-tuned `configs/wifi/WCNSS_qcom_cfg.ini`.
- `wpa_supplicant.conf` (106 B): `update_config=1 eapol_version=1 ap_scan=1 fast_reauth=1 pmf=1 p2p_add_cli_chan=1 bss_no_flush_when_down=1`.
- `wpa_supplicant_overlay.conf` (179 B): `disable_scan_offload=1 p2p_disabled=1 tdls_external_control=1 wowlan_triggers=magic_pkt bss_max_count=400 interworking=1 config_methods=…`.
- `p2p_supplicant_overlay.conf` (85 B): `disable_scan_offload=1 p2p_no_group_iface=1 persistent_reconnect=1 bss_max_count=400`.
- Also: `icm.conf` (2,897 B), `fstman.ini` (394 B), `grippower.info` (410 B), `wigig_supplicant.conf`, `wigig_p2p_supplicant.conf`, `aoa_cldb_falcon.bin` + `aoa_cldb_swl14.bin` (839,856 B each — 802.11az/AoA LUT, line-of-sight; listed in LOS sm6125-common `proprietary-files.txt`).
- Firmware-path symlinks (`links_vendor.txt`): `firmware/wlan/qca_cld/WCNSS_qcom_cfg.ini → /vendor/etc/wifi/WCNSS_qcom_cfg.ini`; `firmware/wlan/qca_cld/grippower.info → /vendor/etc/wifi/grippower.info`; `firmware/wlan/qca_cld/wlan_mac.bin → /mnt/vendor/persist/wlan_mac.bin`; rfs symlinks to `/vendor/firmware_mnt`.
- **Persist backup has NO Wi-Fi/BT MAC files**: `refs/backup/persist.img.gz` (dbg: `debugfs`) root = `lost+found coresight sensors data time secnvm iar_db rfs hlos_rfs display vpp hvdcp_opti audio factory`; no `/wlan`, no `/bluetooth`, no `wlan_mac.bin`, no `WCNSS_qcom_wlan_nv.bin`, no `.bt_nv.bin` (full-image `strings` scan for `wlan|bluetooth|bt_nv` = 0 hits; `/data/persist/data` holds only `fpdata`). `init.qcom.rc` L150 does `mkdir /persist/bluetooth 0770 bluetooth bluetooth` and L336 `chown system system /persist/WCNSS_qcom_wlan_nv.bin` (dangling). So the stock MAC does not come from a persisted file on this unit — see §7 risk; must be confirmed on-device at runtime.

### 1.6 VINTF manifest (`E:\wsl\stock\tree\vendor\etc\vintf\manifest.xml`, 33,153 B)
| lines | entry |
|---|---|
| 37-46 | `android.hardware.bluetooth` **@1.0::IBluetoothHci/default** |
| 47-56 | `android.hardware.bluetooth.audio` @2.0::IBluetoothAudioProvidersFactory/default |
| 338-347 | `android.hardware.wifi` **@1.3::IWifi/default** |
| 348-357 | `android.hardware.wifi.hostapd` **@1.1::IHostapd/default** |
| 358-367 | `android.hardware.wifi.supplicant` **@1.2::ISupplicant/default** |
| 508-517 | `vendor.qti.hardware.bluetooth_audio` @2.0 |
| 518-527 | `vendor.qti.hardware.bluetooth_sar` **@1.0::IBluetoothSar/default** |
| 528+ | `vendor.qti.hardware.btconfigstore` **@1.0::IBTConfigStore** |
| 610-619 | `vendor.qti.hardware.fm` **@1.0::IFmHci/default** |
| 860-869 | `vendor.qti.hardware.wifi.hostapd` @1.1::IHostapdVendor/default |
| 870-879 | `vendor.qti.hardware.wifi.supplicant` @2.2::ISupplicantVendor/default |
| 880-889 | `vendor.qti.hardware.wifi.wifilearner` @1.0::IWifiStats/wifiStats |
| 890-913 | `vendor.qti.hardware.wifidisplaysession` @1.0 |

### 1.7 Vendor init scripts and HAL binaries (from stock vendor image)
| file (under `/vendor/`) | facts |
|---|---|
| `etc/init/android.hardware.wifi@1.0-service.rc` | `service vendor.wifi_hal_legacy /vendor/bin/hw/android.hardware.wifi@1.0-service`, class hal, caps NET_ADMIN NET_RAW SYS_MODULE, user wifi, group wifi gps |
| `bin/hw/android.hardware.wifi@1.0-service` | 448,352 B; HIDL service; strings `android.hardware.wifi@1.0..1.3.so`, `vendor.wlan.driver.version`, `vendor.wlan.firmware.version`, `libwifi-hal.so` |
| `bin/hw/wpa_supplicant` | 3,053,576 B; `wpa_supplicant v2.10-devel-10`, **HIDL** `android.hardware.wifi.supplicant@1.0/1.1/1.2.so` callbacks |
| `bin/hw/hostapd` | 882,304 B; `etc/init/hostapd.android.rc`: `-dd -g /data/vendor/wifi/hostapd/global`, interfaces `android.hardware.wifi.hostapd@1.0/1.1::IHostapd default`, class main, user wifi |
| `bin/wifilearner` + `etc/init/vendor.qti.hardware.wifi.wifilearner@1.0-service.rc` | service `vendor.wifilearner` (oneshot, disabled) |
| `etc/init/vendor.qti.hardware.fstman@1.0-service.rc` | FST manager (Wi-Fi roaming; optional) |
| `etc/init/android.hardware.bluetooth@1.0-service-qti.rc` | `service vendor.bluetooth-1-0-qti /vendor/bin/hw/android.hardware.bluetooth@1.0-service-qti`, class hal, user bluetooth, group bluetooth system wakelock oem_2901, caps BLOCK_SUSPEND NET_ADMIN |
| `bin/hw/android.hardware.bluetooth@1.0-service-qti` | 15,904 B; registers IBluetoothHci@1.0, **`vendor.qti.hardware.fm@1.0::IFmHci`** ("Registering FM Service"), bluetooth_sar@1.0, btconfigstore@1.0, vendor.qti.hardware.bluetooth_audio@2.0, com.qualcomm.qti.bluetooth_audio@1.0 (strings: `vendor.qti.hardware.fm@1.0.so`, `IFmHci::registerAsService`) |
| `lib64/hw/android.hardware.bluetooth@1.0-impl-qti.so` | the only lib with `crbtfw` + `cherokee` strings (BT firmware loader) |
| `lib64/libbt-hidlclient.so`, `lib64/libbtnv.so` | BT NV / hidl client |
| `lib64/vendor.qti.hardware.bluetooth_sar@1.0.so`, `lib64/hw/vendor.qti.hardware.bluetooth_sar@1.0-impl.so` | SAR (juniper = **1.0**) |
| `lib64/vendor.qti.hardware.btconfigstore@1.0.so`, `lib64/hw/vendor.qti.hardware.btconfigstore@1.0-impl.so` | configstore (juniper = **1.0**) |
| `lib64/vendor.qti.hardware.bluetooth_audio@2.0.so`, `lib64/hw/vendor.qti.hardware.bluetooth_audio@2.0-impl.so`, `lib64/hw/android.hardware.bluetooth.audio@2.0-impl.so`, `lib64/hw/audio.bluetooth.default.so`, `lib64/hw/audio.bluetooth_qti.default.so`, `lib64/btaudio_offload_if.so`, `lib64/libbluetooth_audio_session*.so`, `lib64/vendor.qti.hardware.bluetooth_dun@1.0.so`, `lib64/com.qualcomm.qti.bluetooth_audio@1.0.so` | BT audio / A2DP offload |
| `lib64/hw/vendor.qti.hardware.fm@1.0-impl.so`, `lib64/vendor.qti.hardware.fm@1.0.so`, `lib64/ftm_fm_lib.so` (74,616 B) | FM HAL impl / lib / factory-test |
| `bin/fmconfig`, `bin/fmfactorytest`, `bin/fmfactorytestserver`, `bin/fm_qsoc_patches`, `bin/init.qti.fm.sh`, `etc/init/init.qti.fm.rc` | FM init chain (below) |
| system side (`/system/`): `system/lib64/libbluetooth_qti.so` (3.5 MB), `libbluetooth.so`, `libbtconfigstore.so`, `libbluetooth_jni.so`, `android.hardware.bluetooth@1.0.so`, `android.hardware.bluetooth.a2dp@1.0.so`, `android.hardware.bluetooth.audio@2.0.so`, `Bluetooth.apk`, `BluetoothExt.apk`, `system/bin/wificond`; FM: `system/lib64/fm_helium.so` (44,640), `libfm-hci.so` (45,424), `libqcomfm_jni.so` (74,680) | these come from the ROM build on Android 16 (packages/modules/Bluetooth, wpa_supplicant_8, FM2) — not device blobs; note stock puts fm_helium/libfm-hci in `system/lib64`, LOS ginkgo expects them in `system_ext/lib64` |

### 1.8 Props (`vendor/build.prop`)
`vendor.qcom.bluetooth.soc=cherokee` · `vendor.audio.feature.fm.enable=true` · `vendor.hw.fm.init=0` · `persist.vendor.qcom.bluetooth.enable.splita2dp=true` · `persist.vendor.qcom.bluetooth.a2dp_offload_cap=sbc-aptx-aptxhd-aac-ldac-aptxadaptive` · `ro.bluetooth.a2dp_offload.supported=true` · `persist.bluetooth.a2dp_offload.disabled=false` · `persist.bluetooth.a2dp_offload.cap=sbc-aac-aptx-aptxhd-ldac` · `ro.vendor.bluetooth.wipower=false` · `persist.vendor.qcom.bluetooth.twsp_state.enabled=false` · `persist.vendor.bt.aac_frm_ctl.enabled=true`.

### 1.9 FM chain (stock)
- `etc/init/init.qti.fm.rc`: `service vendor.fm /vendor/bin/init.qti.fm.sh` (class late_start, user system, group system, disabled, oneshot).
- `bin/init.qti.fm.sh` (v199217): `setprop vendor.hw.fm.init 0`; for `vendor.hw.fm.mode=normal` → `echo 1 > /sys/module/radio_iris_transport/parameters/fmsmd_set` then `/vendor/bin/fm_qsoc_patches 199217 0`; wa modes 1/2; sets `vendor.hw.fm.init 1`.
- **`radio_iris_transport` is not in juniper**: no symbol/string in stock vmlinux and no Kconfig symbol in `juniper_config.txt`; the `echo` fails silently, script continues. `fm_qsoc_patches` strings reference `/data/vendor/fm/{fm_cal,fm_dacconfig_mode,fm_dld_enable,fm_wa_mode,Riva_fm_cal}`; `libqcomfm_jni.so` uses `fm_helium.so`, `cherokee`, `/data/misc/fm/Riva_fm_cal`, `/etc/fm/fm_srch_af_th.conf`.
- FM is a client of the BT service: IFmHci is registered by `android.hardware.bluetooth@1.0-service-qti` (see 1.7).

---

## 2. Stock blob / config / firmware list (what a juniper crDroid-16 device tree needs)

**Keep from stock vendor (blobs):**
- BT: `bin/hw/android.hardware.bluetooth@1.0-service-qti` + rc, `lib64/hw/android.hardware.bluetooth@1.0-impl-qti.so`, `lib64/libbt-hidlclient.so`, `lib64/libbtnv.so`, `vendor.qti.hardware.bluetooth_sar@1.0.so` + hw impl, `vendor.qti.hardware.btconfigstore@1.0.so` + hw impl, BT audio stack (`vendor.qti.hardware.bluetooth_audio@2.0*`, `android.hardware.bluetooth.audio@2.0-impl.so`, `audio.bluetooth*.default.so`, `btaudio_offload_if.so`, `libbluetooth_audio_session*.so`, `com.qualcomm.qti.bluetooth_audio@1.0.so`), 32-bit counterparts if present (`vendor/lib/…` — follow sm6125-common list), `vendor.qti.hardware.bluetooth_dun@1.0.so`.
- FM (optional): `lib64/hw/vendor.qti.hardware.fm@1.0-impl.so`, `lib64/vendor.qti.hardware.fm@1.0.so` (+ `vendor/lib/vendor.qti.hardware.fm@1.0.so;MODULE_SUFFIX=_vendor` 32-bit pair), `lib64/ftm_fm_lib.so`, `bin/fmconfig fmfactorytest fmfactorytestserver fm_qsoc_patches init.qti.fm.sh`, `etc/init/init.qti.fm.rc`; system-side `fm_helium.so`, `libfm-hci.so` (juniper: `system/lib64/`).
- Wi-Fi: `etc/wifi/aoa_cldb_falcon.bin`, `aoa_cldb_swl14.bin`; `etc/wifi/WCNSS_qcom_cfg.ini` (take stock juniper or sm6125-common variant), `etc/wifi/wpa_supplicant_overlay.conf`, `etc/wifi/p2p_supplicant_overlay.conf`; optional `grippower.info` (symlink target) and `icm.conf`/`fstman.ini` (only used by FST/ICM features, not in sm6125-common).
- **Track A only** (if not building qcacld in-tree): `lib/modules/qca_cld3_wlan.ko` (12,913,158 B) — needs `CONFIG_MODULE_SIG_FORCE=n` + CRC match.

**Do NOT carry** (Android 16 replaces them): `bin/hw/android.hardware.wifi@1.0-service` + rc, `bin/hw/wpa_supplicant`, `bin/hw/hostapd` + `hostapd.android.rc`, `bin/wifilearner` + rc, `vendor.qti.hardware.fstman@1.0-service.rc`, vendor `android.hardware.wifi{,.hostapd,.supplicant}@*.so` (HIDL 1.x), `android.hardware.bluetooth@1.0.so` (system — from ROM), `system/bin/wificond`, `system/lib64/libbluetooth_qti.so`/Bluetooth.apk (ROM build).

**Firmware (NOT in vendor.img; must stay on the phone's modem/bluetooth partitions):** `/vendor/firmware_mnt/image/wlanmdsp.mbn`, `bdwlan.*` (31), `/vendor/bt_firmware/image/crbtfw11.tlv`, `crbtfw20.tlv`, `crbtfw21.tlv`, `crnv11.bin`, `crnv20.bin`, `crnv21.bin` (+ `ap*`). Custom ROM flashing of boot/system/vendor does not touch these partitions; firmware-update is only in the full stock OTA (`NON-HLOS.bin`, `BTFM.bin`).

---

## 3. Kernel driver/module needs

### 3.1 What the stock module needs from the kernel (already in both trees)
`icnss_*` (ICNSS core/QMI), `cnss_utils_*`, `wcnss_prealloc_*`, `cfg80211_*`, `smp2p_*`, `wlan_msa_region` reservation, `qcom,wlan-msa-fixed-region` phandle, regulators `vdd-cx-mx/vdd-1.8-xo/vdd-1.3-rfa/vdd-3.3-ch0`, `qcom,smp2p_map_wlan_1_in`. `CONFIG_QCA_CLD_WLAN` is **not** a stock Kconfig symbol — the stock host driver is the out-of-tree module.

### 3.2 `ginkgo-q-oss @82e7d595` (Track A base) vs `LineageOS/android_kernel_xiaomi_sm6125` (Track B)
| piece | ginkgo-q-oss 4.14.117 (R3-02) | LOS sm6125 kernel 4.14.357 (verified in `lineage-23.2`, same as R3-02's `lineage-24.0`) |
|---|---|---|
| ICNSS + QMI | in-tree `drivers/soc/qcom/icnss.c` | in-tree |
| cnss_utils / cnss_prealloc / cnss_genl | in-tree (`drivers/net/wireless/cnss_*`) | in-tree |
| cfg80211 / rfkill | in-tree (`=y`) | in-tree (`los_trinket-perf_defconfig` L260 `CONFIG_CFG80211=y` …) |
| btfm_slim / slimbus | in-tree `drivers/bluetooth/btfm_slim*.c`; `BTFM_SLIM` default = `MSM_BT_POWER`, `BTFM_SLIM_WCN3990` default = `BTFM_SLIM` → enabled; `SLIMBUS_MSM_NGD=y` | in-tree (`CONFIG_SLIMBUS_MSM_NGD=y`; `los_trinket-perf_defconfig` L368) |
| qcacld-3.0 host driver | **absent** (no `drivers/staging/qcacld-3.0`, no `qca-wifi-host-cmn`, no `fw-api`) | **in-tree** `drivers/staging/qcacld-3.0`, `qca-wifi-host-cmn`, `fw-api`; `arch/arm64/configs/vendor/xiaomi-trinket.config` L31 `CONFIG_QCA_CLD_WLAN=y` (built-in) |
| Kconfig glue | — | `TARGET_KERNEL_CONFIG := vendor/trinket-perf_defconfig vendor/xiaomi-trinket.config` (sm6125-common `BoardConfigCommon.mk` L67); ginkgo adds `vendor/ginkgo.config` |
| module sig | stock needs `CONFIG_MODULE_SIG_FORCE=n` to load the stock `.ko` | n/a (built-in) |

Consequences:
- **Track B (recommended for Android 16)**: LineageOS sm6125 kernel builds `wlan` in (no `qca_cld3_wlan.ko` blob; no vendor modules needed for Wi-Fi). `init.target.rc:270` `insmod /vendor/lib/modules/qca_cld3_wlan.ko` is harmless (file absent). Kernel 4.14.357 is what official ginkgo LOS 23.2/24.0 ships and Wi-Fi/BT work there.
- **Track A**: ginkgo-q-oss + stock `qca_cld3_wlan.ko` — needs (a) `CONFIG_MODULE_SIG_FORCE=n` (keep MODVERSIONS=y), (b) vermagic `4.14.117-perf+` reproduced (`CONFIG_LOCALVERSION="-perf+"` or equivalent), (c) CRC match for all 415 undefined symbols vs `root/dump/Module.symvers.juniper` (R3-02 §3). Only Wi-Fi is missing from ginkgo-q-oss; BT/FM kernel pieces are already there.
- Bluetooth/FM kernel (either track): `CONFIG_BT=y`, `CONFIG_BTFM_SLIM=y`, `CONFIG_BTFM_SLIM_WCN3990=y`, `CONFIG_SLIMBUS=y`, `CONFIG_SLIMBUS_MSM_NGD=y`, `CONFIG_MSM_BT_POWER` (BTFM_SLIM default). DT nodes `bt_wcn3990` (`qca,wcn3990` + vdd supplies), `slim_qca`/`wcn3990` (`qcom,btfmslim_slave` + `elemental-addr` [00 01 20 02 17 02]), `sm6150_snd` `qcom,wcn-btfm` must be present in juniper's DTS. FM needs no special kernel driver on juniper (no `radio_iris_transport`; FM rides btfm_slim).

---

## 4. Android 16 (crDroid 16 / LineageOS 23.2) requirements

### 4.1 Wi-Fi
- AOSP doc (source.android.com/docs/core/connect/wifi-hal, fetched 2026-12-21): from **Android 14** all three Wi-Fi HAL surfaces (Vendor HAL, Supplicant HAL, Hostapd HAL) are **AIDL**; supplicant/hostapd HAL are AIDL since Android 13; the AOSP default AIDL implementation (`hardware/interfaces/wifi/aidl/default`) is a shim over the pre-HIDL *legacy HAL*; the Vendor HAL is optional for STA/SAP, mandatory only for Wi-Fi Aware/RTT.
- LOS 23.2 sm6125-common (`agents_out/_r3_wifi/los/`):
  - `BoardConfigCommon.mk` L113-126: `BOARD_WLAN_DEVICE := qcwcn`; `BOARD_HOSTAPD_DRIVER := NL80211`; `BOARD_HOSTAPD_PRIVATE_LIB := lib_driver_cmd_qcwcn`; `BOARD_WPA_SUPPLICANT_DRIVER := NL80211`; `BOARD_WPA_SUPPLICANT_PRIVATE_LIB := lib_driver_cmd_qcwcn`; `WIFI_DRIVER_DEFAULT := qca_cld3`; `WIFI_DRIVER_STATE_CTRL_PARAM := "/dev/wlan"`, `_OFF := "OFF"`, `_ON := "ON"`; `WIFI_HIDL_FEATURE_AWARE := true`; `WIFI_HIDL_FEATURE_DUAL_INTERFACE := true`; `WIFI_HIDL_UNIFIED_SUPPLICANT_SERVICE_RC_ENTRY := true`; `WPA_SUPPLICANT_VERSION := VER_0_8_X`.
  - `common.mk` L271-288: `PRODUCT_PACKAGES += android.hardware.wifi-service hostapd libwifi-hal-ctrl libwifi-hal-qcom WifiOverlay wpa_supplicant wpa_supplicant.conf firmware_WCNSS_qcom_cfg.ini_symlink firmware_wlan_mac.bin_symlink`; `PRODUCT_COPY_FILES` of `configs/wifi/{p2p_supplicant_overlay.conf,wpa_supplicant_overlay.conf,WCNSS_qcom_cfg.ini}` → `/vendor/etc/wifi/`; WifiOverlay RRO (`rro_overlays/WifiOverlay/res/values/config.xml`: `config_wifi5ghzSupport=true`, `config_wifi_background_scan_support=true`, `config_wifi_softap_acs_supported=true`…).
  - `android.hardware.wifi-service` is the AIDL service (its vintf fragment: `<hal format="aidl"><name>android.hardware.wifi</name><version>4</version><fqname>IWifi/default</fqname>`; rc `service vendor.wifi_hal_legacy /vendor/bin/hw/android.hardware.wifi-service`, `interface aidl android.hardware.wifi.IWifi/default`). Its legacy-HAL shim is backed on Qualcomm by `hardware_qcom_wlan` `legacy/qcwcn/wifi_hal` (Soong `libwifi-hal-qcom`, built only when `BOARD_WLAN_DEVICE=qcwcn`; `libwifi-hal-ctrl`; `wpa_supplicant_8_lib` → `lib_driver_cmd_qcwcn`) — verified `legacy/qcwcn/wifi_hal/Android.bp` (lineage-23.2).
  - `wpa_supplicant`/`hostapd` built from `external/wpa_supplicant_8` (lineage-23.2 has `wpa_supplicant/aidl` + `hostapd/aidl`).
  - sm6125-common `manifest.xml`: **no Wi-Fi HIDL entries** (wifi is AIDL). `proprietary-files.txt` Wi-Fi block = only `vendor/etc/wifi/aoa_cldb_falcon.bin` + `aoa_cldb_swl14.bin`; no `qca_cld3_wlan.ko` blob, no HIDL wifi service.
  - init: symlinks `/vendor/firmware_mnt → /firmware`, `/vendor/bt_firmware → /bt_firmware`; ueventd keeps `firmware_directories /vendor/firmware_mnt/image/`, `/dev/wlan 0660 wifi wifi`; `init.target.rc:270` `insmod /vendor/lib/modules/qca_cld3_wlan.ko` (real on stock, no-op on LOS); `init.qcom.rc` mkdir `/data/vendor/wlan_logs`, chown `/persist/WCNSS_qcom_wlan_nv.bin`, `start wcnss-service` (leftover – wcnss-service is not packaged; harmless).
- Implication for juniper: the Wi-Fi HAL binaries/wpa_supplicant/hostapd of stock Android 10 (HIDL) **cannot** be reused on Android 16; use the source-built stack (exact sm6125-common configuration). Keep juniper's own `WCNSS_qcom_cfg.ini` (or sm6125-common's), overlays, `aoa_cldb_*`, firmware partitions, persist symlink.

### 4.2 Bluetooth
- Android 16 framework (LOS 23.2): the Bluetooth stack (`packages/modules/Bluetooth`, lineage-23.2 exists) probes AIDL `android.hardware.bluetooth.IBluetoothHci/default` first and **falls back to HIDL** `android.hardware.bluetooth@1.0::IBluetoothHci/default` if the AIDL instance is not in the VINTF manifest ("Could not find android.hardware.bluetooth.IBluetoothHci/default in the VINTF manifest", verified in the LOS 23.2 palm/pepito bring-up plan). `android_hardware_interfaces` lineage-23.2 still ships bluetooth 1.0/1.1 HIDL + aidl + bluetooth_hal.
- sm6125-common LOS 23.2 therefore keeps the HIDL QTI service: `manifest.xml` L13-15 `@1.0::IBluetoothHci/default`; `proprietary-files.txt` L48-66: `vendor/bin/hw/android.hardware.bluetooth@1.0-service-qti` + rc, `lib(64)/hw/android.hardware.bluetooth@1.0-impl-qti.so`, `lib(64)/libbt-hidlclient.so`, `lib(64)/libbtnv.so`, `vendor.qti.hardware.bluetooth_sar@1.1(-impl)`, `vendor.qti.hardware.btconfigstore@1.0/2.0(-impl)`, `bluetooth_audio@2.0`; `vendor.prop`: `vendor.qcom.bluetooth.soc=cherokee` + `persist.vendor.bt.*` + A2DP offload props.
- **juniper differences to fix in the device tree**: stock juniper vendor has `bluetooth_sar@1.0` (manifest 1.0) and `btconfigstore@1.0`; sm6125-common manifest/proprietary list says `bluetooth_sar@1.1` and `btconfigstore@2.0`. Either declare 1.0 in juniper's manifest and list juniper's 1.0 blobs, or pull the 1.1/2.0 blobs + manifest entries from a newer SM6125 vendor (ginkgo). Without alignment hwservicemanager/VINTF will not find the declared versions.
- Alternate (not needed): build the AIDL HCI HAL from AOSP `hardware/interfaces/bluetooth` (source-built path used by some A16 bring-ups when no vendor HIDL fits).
- Keep `ro.bluetooth.a2dp_offload.supported=true`, `persist.vendor.qcom.bluetooth.enable.splita2dp=true`, caps (stock vendor.props) — matches sm6125-common `vendor.prop` approach.

### 4.3 FM
- HIDL `vendor.qti.hardware.fm@1.0::IFmHci/default` (served by the QTI BT service binary) + `init.qti.fm.rc`/`init.qti.fm.sh`/`fm_qsoc_patches` + `fm_helium.so`/`libfm-hci.so`/`libqcomfm_jni.so`; framework app `FM2` (sm6125-common `common.mk` L90-92 `PRODUCT_PACKAGES += FM2`; `proprietary-files.txt` FM block: `system_ext/lib64/fm_helium.so`, `libfm-hci.so`, `vendor.qti.hardware.fm@1.0.so`, `vendor/lib64/hw/vendor.qti.hardware.fm@1.0-impl.so`, 32/64 `vendor/lib*/vendor.qti.hardware.fm@1.0.so;MODULE_SUFFIX=_vendor`). **juniper stock has `fm_helium.so`, `libfm-hci.so`, `libqcomfm_jni.so` under `/system/lib64/`, not `system_ext`** — adjust the blob list.
- On juniper the `radio_iris_transport` sysfs write fails (module absent, no DT node) but the script continues. Expect FM to initialise via btfm_slim; verify at runtime. `vendor.audio.feature.fm.enable=true` / `vendor.hw.fm.init=0` in vendor props.

---

## 5. Porting steps for juniper under crDroid 16 (Wi-Fi/BT/FM scope)

1. **Template**: use LineageOS `android_device_xiaomi_sm6125-common` (lineage-23.2) + `android_device_xiaomi_ginkgo` (lineage-23.2) as the Wi-Fi/BT reference; crDroid's ginkgo device tree tops out at 15.0 (no crDroid-16 ginkgo tree) and the A30s template is Exynos/mx140 (not reusable). Copy `BoardConfigCommon.mk` L113-126 Wi-Fi flags, `common.mk` L271-292 + `Android.bp` symlink modules, `manifest.xml` BT/FM/audio entries, `vendor.prop` BT props, `proprietary-files.txt` BT/FM/Wi-Fi blocks, `rootdir` (ueventd `/dev/wlan`, `/dev/smd7`, `/dev/btpower`, `/dev/msm_fm`; firmware_mnt symlinks), `sepolicy/vendor/hal_wifi_default.te` (+ BT/FM sepolicy from sm6125-common), `rro_overlays/WifiOverlay`.
2. **Kernel**: fork `LineageOS/android_kernel_xiaomi_sm6125` (lineage-23.2 or 24.0, 4.14.357) — Track B with in-tree `qcacld-3.0` (`CONFIG_QCA_CLD_WLAN=y` in `vendor/xiaomi-trinket.config`), ICNSS/cnss_*/btfm_slim/slimbus. Bring juniper's DTS: `icnss` node (iommus, wlan-msa-memory 0x100000, `qcom,wlan-msa-fixed-region` → `wlan_msa_region@53300000` 2 MB, 4 supplies, smp2p map), `bt_wcn3990` (`qca,wcn3990` supplies), `slim@a340000` + `wcn3990` child (`elemental-addr` 00 01 20 02 17 02), `qcom,wcn-btfm` on `sm6150_snd` (all already in stock juniper DT `07.dts` → reuse). If Track A instead: fork ginkgo-q-oss, `CONFIG_MODULE_SIG_FORCE=n` (keep MODVERSIONS=y), `CONFIG_LOCALVERSION="-perf+"`, diff CRCs vs `root/dump/Module.symvers.juniper`; ship stock `qca_cld3_wlan.ko`.
3. **Device blobs (`proprietary-files.txt`)**: copy sm6125-common BT + FM + Wi-Fi lines with juniper paths; juniper stock versions: `vendor.qti.hardware.bluetooth_sar@1.0(.so,+hw impl)`, `vendor.qti.hardware.btconfigstore@1.0(.so,+hw impl)`, `bluetooth_audio@2.0*`, `libbt-hidlclient.so`, `libbtnv.so`, `android.hardware.bluetooth@1.0-impl-qti.so`, `android.hardware.bluetooth@1.0-service-qti` + rc; FM: `vendor.qti.hardware.fm@1.0-impl.so`, `vendor.qti.hardware.fm@1.0.so` (32+64), `ftm_fm_lib.so`, `fmconfig`, `fmfactorytest*`, `fm_qsoc_patches`, `init.qti.fm.sh`, `init.qti.fm.rc`, `system/lib64/{fm_helium.so,libfm-hci.so,libqcomfm_jni.so}`; Wi-Fi: `vendor/etc/wifi/aoa_cldb_{falcon,swl14}.bin`, overlays, `WCNSS_qcom_cfg.ini` (from juniper stock configs), `grippower.info` optional. Do **not** list vendor HIDL wifi service / wpa_supplicant / hostapd / wifilearner / fstman / `qca_cld3_wlan.ko` (Track B).
4. **VINTF**: juniper vendor manifest must declare BT @1.0 IBluetoothHci/default, bluetooth.audio @2.0, `vendor.qti.hardware.bluetooth_sar@1.0`, `vendor.qti.hardware.btconfigstore@1.0`, `vendor.qti.hardware.bluetooth_audio@2.0`, `vendor.qti.hardware.fm@1.0::IFmHci/default`; no HIDL wifi entries (AIDL `android.hardware.wifi-service` fragment supplies `IWifi/default` v4). (sm6125-common manifest's 1.1/2.0 entries are Xiaomi-blob-specific.)
5. **Init/rootdir**: sm6125-common rootdir already has firmware_mnt/bt_firmware symlinks, `/data/vendor/wifi` dirs, `/dev/wlan` ueventd, `/persist/WCNSS_qcom_wlan_nv.bin` chown (harmless when absent), `insmod qca_cld3_wlan.ko` (no-op Track B). Add nothing for HIDL wifi services (they are not packaged).
6. **Firmware stays stock**: do not flash `NON-HLOS.bin`/`BTFM.bin`; the phone's modem + bluetooth partitions carry `wlanmdsp.mbn`/`bdwlan.*` and `crbtfw*`/`crnv*`. fstab (vendor/etc/fstab.qcom) must keep `by-name/modem → /vendor/firmware_mnt` and `by-name/bluetooth → /vendor/bt_firmware`.
7. **Verify at runtime (later, on device)**: `dmesg | grep -iE 'icnss|cnss|wlan'`; `lshal | grep -iE 'wifi|bluetooth'` (expect AIDL `android.hardware.wifi.IWifi/default` v4 + HIDL `android.hardware.bluetooth@1.0::IBluetoothHci/default`); `ip link` for `wlan0`; `getprop vendor.wlan.*`; check `/mnt/vendor/persist/wlan_mac.bin`; BT scan; FM optional.
8. **Fallback if the AIDL/legacy-HAL stack fails**: Track A kernel + check `WCNSS_qcom_cfg.ini`/firmware path first (most likely causes: firmware path/mount, wrong `WCNSS_qcom_cfg.ini` content, missing `/dev/wlan` perms). Wi-Fi STA/SAP needs only the legacy HAL shim (Vendor HAL optional per AOSP).

---

## 6. Known SM6125/ginkgo custom-ROM notes (web; cited)

- **LineageOS ginkgo (Redmi Note 8/8T, SM6125)**: official builds from 17.1 (Android 10) through 24.0 (Android 17; current), including 23.0/23.2 (Android 16); kernel 4.14 from `LineageOS/android_kernel_xiaomi_sm6125`. Wi-Fi/BT are known-good on this stack; no Wi-Fi/BT "known quirk" listed (only Device Integrity). — https://wiki.lineageos.org/devices/ginkgo/variant1/
- **AOSP Android 16 for ginkgo/willow** (tejas101k, XDA Jun 2025, kernel `tejas101k/kernel_xiaomi_ginkgo`): "What's broken? Nothing in my testing", SELinux enforcing. — https://xdaforums.com/t/rom-android16-stable-unified-aosp-for-redmi-note-8-8t-ginkgo-willow.4744291/
- **NetHunter kernel for ginkgo on LineageOS 23.2 / Android 16** (ikteach, XDA Mar–Jun 2026): kernel 4.14.356/357, in-tree `qcacld-3.0` supports monitor mode + injection on the internal WCN3990 (2.4/5 GHz), Bluetooth RFCOMM + l2ping verified working on LOS 23.2; notes the LOS 23.2 ginkgo kernel is already 4.14.357 and that older 4.14.356 kernels bootloop on newer builds due to missing BTF/BPF (`NetBpfLoad: libbpf: BTF loading error: -22`) — relevant to the KernelSU kernel choice, not to Wi-Fi/BT. — https://xdaforums.com/t/kernel-ginkgo-nethunter-ikteach-kernel-lineageos-23-2-android-16-wifi-qcacld-3-0-injection-supported.4782713/
- **Android Wi-Fi HAL doc**: AIDL Vendor/Supplicant/Hostapd HAL for Android 14+ (AIDL supplicant/hostapd since Android 13); AIDL default impl = shim over legacy HAL; Vendor HAL optional for STA/SAP. — https://source.android.com/docs/core/connect/wifi-hal (fetched 2026-12-21)
- **LOS 23.2 Bluetooth HIDL fallback** (pepito bring-up plan): A16 probes AIDL `IBluetoothHci` first; absent AIDL in VINTF → falls back to HIDL `IBluetoothHci/default` (visible in `lshal`); A2DP offload disabled there (pronto). — https://raw.githubusercontent.com/solarkennedy/lineageos-pepito/lineageos23.2/plans/PLAN-bluetooth.md
- Historical ginkgo BT reports (LOS 18.1 era, not A16-specific): gitlab LineageOS/issues/android #6697, #5382 ("Bluetooth not turning on after update"). Treat as 18.1-era regressions, not an A16 blocker.
- LineageOS repos consulted (branch lineage-23.2): `android_device_xiaomi_sm6125-common` (BoardConfigCommon.mk, common.mk, manifest.xml, proprietary-files.txt, vendor.prop, rro_overlays/WifiOverlay, configs/wifi/WCNSS_qcom_cfg.ini, rootdir/*), `android_device_xiaomi_ginkgo`, `android_kernel_xiaomi_sm6125` (`arch/arm64/configs/vendor/xiaomi-trinket.config` L31 `CONFIG_QCA_CLD_WLAN=y`, `drivers/staging/qcacld-3.0`), `android_hardware_qcom_wlan` (`legacy/qcwcn/{wifi_hal,wpa_supplicant_8_lib,wcnss-service,config}`), `android_external_wpa_supplicant_8` (`wpa_supplicant/aidl`, `hostapd/aidl`), `android_hardware_interfaces` (wifi HIDL 1.0-1.6 + aidl + supplicant + hostapd; bluetooth 1.0/1.1 + aidl + bluetooth_hal), `android_packages_modules_Bluetooth`. crDroidAndroid `device_xiaomi_ginkgo` tops at 15.0 (no crDroid-16 ginkgo device tree).

---

## 7. Reconciliation with R3-02 + open items / risks

- **Reconciled, no conflict**: R3-02's facts (qca_cld3_wlan.ko 12,913,158 B, vermagic 4.14.117-perf+, MODVERSIONS, MODULE_SIG_FORCE=y; ginkgo-q-oss lacks qcacld-3.0; Track A/B) match what was re-verified here against the fixed stock images (sha256 vendor.img `b4f1138…`, module sha256 `10e04cdd…`). This report adds the Android 16 side: Track B is the path that also removes the `CONFIG_MODULE_SIG_FORCE`/CRC dependency, and the Bluetooth HIDL fallback means only Wi-Fi has to move to AIDL.
- **wlan_mac.bin / WCNSS_qcom_wlan_nv.bin absent from persist backup** (neither exists at `/mnt/vendor/persist` root; no `bluetooth/.bt_nv.bin`). Options: stock may take the WLAN MAC from modem NV via `cnss_utils` (or from `WCNSS_qcom_cfg.ini` placeholder `Intf0MacAddress=000AF58989FF` with `gEnableMacAddrSpoof=1`); must be checked on-device after first boot (out of scope here — host-only). If the symlink target is missing, LOS's `firmware_wlan_mac.bin_symlink` may dangle — harmless if the driver tolerates absence (it reads NV/`cnss_utils`).
- **VINTF mismatches juniper vs sm6125-common**: `vendor.qti.hardware.bluetooth_sar` 1.0 vs 1.1; `vendor.qti.hardware.btconfigstore` 1.0 vs 2.0; FM libs in `system/lib64` vs `system_ext/lib64`. Device tree must match juniper's blobs (or bring newer blobs).
- **FM**: no `radio_iris_transport` in juniper kernel → `init.qti.fm.sh` sysfs write fails; FM init depends on fm_qsoc_patches + btfm_slim; treat FM as optional/last.
- **A30s template** carries no Wi-Fi/BT information for WCN3990 (Exynos 7904, Samsung mx140 `.hcf`); reuse nothing from it for this scope.
- **Not verified in this task** (would need adb/phone): runtime MAC source, actual BT firmware file selection (`crbtfw11` vs `crbtfw20/21`), FM behaviour, whether stock `bluetooth_sar@1.0`/`btconfigstore@1.0` service registration matches juniper manifest on A16.

---

## 8. Evidence index (local files read for this report)

- `E:\wsl\stock\tree\vendor\etc\wifi\{WCNSS_qcom_cfg.ini,wpa_supplicant.conf,wpa_supplicant_overlay.conf,p2p_supplicant_overlay.conf,icm.conf,fstman.ini,grippower.info}`, `E:\wsl\stock\tree\vendor\etc\vintf\manifest.xml`, `E:\wsl\stock\tree\vendor\ueventd.rc`, `E:\wsl\stock\tree\vendor\etc\fstab.qcom`, `E:\wsl\stock\tree\vendor\build.prop`, `E:\wsl\stock\tree\vendor\etc\init\{android.hardware.wifi@1.0-service.rc,hostapd.android.rc,android.hardware.bluetooth@1.0-service-qti.rc,init.qti.fm.rc,vendor.qti.hardware.wifi.wifilearner@1.0-service.rc,vendor.qti.hardware.fstman@1.0-service.rc}`, `E:\wsl\stock\tree\vendor\bin\init.qti.fm.sh`.
- Stock image contents (mounted `/root/stock/vendor.img`, `/root/stock/system.img`): `/vendor/lib/modules/qca_cld3_wlan.ko`, `/vendor/firmware/wlan/qca_cld/*` symlinks, `/vendor/bin/hw/*`, `/vendor/lib64/hw/*`, `/vendor/lib64/*`, `/system/lib64/*`.
- `device_tree_extracted/fstab/init_hw/{init.target.rc,init.qcom.rc}` (lines L168, L111-140, L150, L161, L298-312, L336, L565).
- `agents_out/_r3_phone/{juniper_config.txt,dmesg_coldboot.txt,recovery_coldboot.log}` (dmesg has 0 wifi/bt/fm hits — late-only log), `agents_out/r3_02_sm6125_kernel.md`.
- `agents_out/_r3_dtb/split_dts/07.dts` (and decompiled copy `/root/r3_wifi_scratch/07.dts`) — icnss/bt_wcn3990/slim/wlan_msa nodes.
- Firmware partitions: `/root/r3_wifi_scratch/{NON-HLOS.bin,BTFM.bin}` (+ `mnt_modem`, `mnt_bt`), `ota_meta/updater-script` L82-83, `verinfo/ver_info.txt`.
- `refs/backup/persist.img.gz` → `/root/r3_wifi_scratch/persist.img` (debugfs listing + strings scan).
- `agents_out/_r3_wifi/los/*` (lineage-23.2 copies: `BoardConfigCommon.mk`, `common.mk`, `manifest.xml`, `proprietary-files.txt`, `vendor.prop`, `los_trinket-perf_defconfig`, `rootdir/*`, `sepolicy_vendor_hal_wifi_default.te`, `configs_wifi_WCNSS_qcom_cfg.ini`).
- Web: source.android.com/docs/core/connect/wifi-hal; wiki.lineageos.org/devices/ginkgo/variant1/; xdaforums.com ginkgo A16 thread 4744291; xdaforums.com ginkgo NetHunter LOS 23.2 thread 4782713; raw.githubusercontent.com/solarkennedy/lineageos-pepito/lineageos23.2/plans/PLAN-bluetooth.md; GitHub raw: LineageOS/android_hardware_qcom_wlan lineage-23.2 legacy/qcwcn/Android.mk + wifi_hal/Android.bp.
