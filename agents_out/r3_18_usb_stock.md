# R3-18 — Juniper (SM6125) stock USB / OTG / ADB stack and crDroid 16 (Android 16) port notes

Host-only research (no adb, phone untouched). Evidence: stock text tree `E:\wsl\stock\tree\{vendor,system}`
(images `/root/stock/{vendor,system}.img`, e2fsck clean), live props `device_tree_extracted/props/getprop_root.txt`,
kernel config `agents_out/_r3_phone/juniper_config.txt` (4.14.117), juniper DT `refs/_dtb_split/07.dtb`
(text `/root/dtb07.dts`), kernel source `/root/k35/src`, TWRP tree `device_tree_juniper/`, AOSP main
(googlesource), LineageOS 23.2 `device/xiaomi/sm6125-common` + `vendor/qcom/opensource/usb` + `android_hardware_lineage_interfaces`.
Scratch: `agents_out/_r3_usb/`.

## 0. TL;DR

- Stock Android 10 uses the **configfs gadget** (`/config/usb_gadget/g1`), driven by AOSP `init.usb*.rc`
  plus Qualcomm `/vendor/etc/init/hw/init.qcom.usb.rc` + `init.msm.usb.configfs.rc` + `/vendor/bin/init.qcom.usb.sh`.
- Stock `sys.usb.controller=4e00000.dwc3` is **not** from the cmdline (juniper cmdline has no
  `androidboot.usbcontroller` / `androidboot.usbconfigfs`, `refs/backup/proc_cmdline.txt`); AOSP init's
  `SetUsbController()` reads `/sys/class/udc` and picks the first entry.
- Stock `sys.usb.configfs=1` (legacy init-script flow): set by `init.qcom.usb.sh:193` (`setprop vendor.usb.configfs 1`)
  → trigger `init.qcom.usb.rc:131`. On the user build `persist.vendor.usb.config` is left unset.
- Stock USB HAL = **HIDL `android.hardware.usb@1.0::IUsb/default` only** (AOSP default `dual_role_usb` service
  `/vendor/bin/hw/android.hardware.usb@1.0-service`, svc `vendor.usb-hal-1-0`), backed by the kernel
  `dual_role_usb` class device `otg_default` registered by `qpnp-smb5` (PMI632: `pd_not_supported=true`).
  **No gadget HAL** on stock (AOSP `usbd` probes HIDL gadget, finds nothing, exits; `init.svc.usbd=stopped`).
- Framework = legacy handler: no gadget HAL → `UsbHandlerLegacy` writes `sys.usb.config`; vendor rc sets VID/PID
  (`mtp,adb` → 18d1:4ee2 …), AOSP `init.usb.configfs.rc` binds `mtp.gs0`+`ffs.adb`→`b.1`, writes UDC.
- `05C6:9039` seen in TWRP is **TWRP's own mtp composition** (`device_tree_juniper/recovery/root/init.recovery.usb.rc:118,131`);
  stock Android never uses it (stock mtp,adb = 18d1:4ee2).
- Android 16 / crDroid 16: framework prefers AIDL `android.hardware.usb.IUsb` (v1-3) and AIDL
  `android.hardware.usb.gadget.IUsbGadget`, but **still falls back to HIDL 1.x USB HAL**; with no gadget HAL
  `UsbHandlerLegacy` still exists. The Android-16-era SM6125 reference (LOS 23.2 `sm6125-common`) ships
  **HIDL 1.3 dual_role_usb HAL + QTI AIDL gadget HAL** + QTI init scripts + `usb_compositions.conf`.
  Use that as the juniper template; the a30s Exynos template is a different (Samsung) USB stack.
- Kernel is already right: DWC3 dual-role (`CONFIG_USB_DWC3_MSM=y`), QUSB2 PHY, configfs gadget + F_FS/F_MTP/F_PTP/
  F_GSI/F_MIDI/F_HID/NCM/DIAG/CDEV/CCID/QDSS/ACC/AUDIO_SRC, no extcon in DT → dwc3-msm defaults to peripheral.

## 1. Stock key files (sizes / sha256)

| path (stock `vendor` / `system`) | size | sha256 (prefix) | notes |
|---|---|---|---|
| `/vendor/etc/init/hw/init.qcom.usb.rc` | 93,385 B, 1679 lines | 168983f9…49966 | `on charger` 28-49; `on boot` 51-110; svc `vendor.qcom-usb-sh` 119-123; cfgfs trigger 131-132 |
| `/vendor/etc/init/hw/init.msm.usb.configfs.rc` | 80,613 B, 1416 lines | 3be4150c…41e6f | 72 `sys.usb.configfs=1` composition triggers; IDs 1354-1404; EUD 1406-1416 |
| `/vendor/bin/init.qcom.usb.sh` | 9,445 B, 266 lines | 4189ce64…071e5 | sets `vendor.usb.configfs 1` (193); persist logic 56-143; UVC 215-266 |
| `/vendor/etc/init/android.hardware.usb@1.0-service.rc` | 122 B | 758f1b66…7ed87 | service `vendor.usb-hal-1-0`, class hal, user system, group system |
| `/vendor/bin/hw/android.hardware.usb@1.0-service` | 38,552 B | 344065a1…3eea8 | AOSP default dual_role HAL (strings `/sys/class/dual_role_usb/`, `supported_modes`, `/sys/class/power_supply/usb/pd_active`). Only in `ls_vendor.txt:86`; text tree skipped `bin/hw`, extracted to `/root/r3_18_tmp/stock_usb_hal_1_0` |
| `/vendor/etc/init/hw/init.qcom.rc` | — | — | imports both usb rc (28-29); charger/hvdcp services 900-937, 918-922; `on charger` persist 1011-1012; serialno 1121-1125 |
| `/vendor/etc/init/hw/init.target.rc` | — | — | vendor.usb.* props 175-179 (boot); `on charger` 211-213: vendor.usb.controller + sys.usb.configfs 1 |
| `/vendor/manifest.xml` | — | — | 733-742: HIDL `android.hardware.usb@1.0::IUsb/default` (same block in `device_tree_extracted/configs/vendor_vintf_manifest.xml:318-327`) |
| `/vendor/default.prop` | — | — | `ro.vndk.version=29`, `ro.adb.secure=1` |
| `/system/init.usb.rc` | 5,649 B | — | adbd svc 15-20; on boot cfgfs 0 (21-22); persist→sys.usb.config 102-103; typec dual_role writes 110-134 |
| `/system/init.usb.configfs.rc` | 7,690 B | — | adb 17-24, mtp 26-30, mtp,adb 32-40, ptp 42-46, ptp,adb 48-56, accessory, audio_source, midi 58-122 … |
| `/vendor/etc/permissions/android.hardware.usb.{accessory,host}.xml` | 845 / 868 B | — | `ls_vendor.txt:496-497` |
| `/system/bin/adbd` (30,232 B), `/system/bin/usbd` (11,888 B), `/system/etc/init/usbd.rc` | — | — | `ls_system.txt:376,547,846` |
| `/system/lib64/vndk-29/android.hardware.usb@{1.0,1.1,1.2}.so`, `android.hardware.usb.gadget@1.0.so` | — | — | `ls_system.txt:2450-2453` (VNDK-29, gone in Android 16) |

ueventd: `/dev/bus/usb/* 0660 root usb`, `/dev/mtp_usb 0660 root mtp`, `/dev/usb_accessory 0660 root usb`
(`device_tree_extracted/configs/ueventd.rc:55-57`); `/dev/rmnet_ctrl` & `/dev/dpl_ctrl 0660 usb usb`
(`vendor_ueventd.rc:54-55`); `/sys/class/dual_role_usb/* {data_role,power_role,mode} 0660 system system`
(`vendor_ueventd.rc:361-363`).

## 2. Runtime props (stock live capture, `device_tree_extracted/props/getprop_root.txt`)

| prop | value | line |
|---|---|---|
| `persist.sys.usb.config` | `adb` | 315 |
| `persist.vendor.usb.config` | (unset on user build — init.qcom.usb.sh:56-58 gated `ro.build.type != user`) | — |
| `persist.vendor.usb.config.extra` | `none` | 384 |
| `sys.usb.config` / `sys.usb.state` | `mtp,adb` / `mtp,adb` | 815, 819 |
| `sys.usb.configfs` | `1` | 816 |
| `sys.usb.controller` | `4e00000.dwc3` | 817 |
| `sys.usb.ffs.ready` | `1` | 818 |
| `vendor.usb.configfs` | `1` | 925 |
| `vendor.usb.controller` | `4e00000.dwc3` | 926 |
| `vendor.usb.{rmnet.func.name,rndis.func.name}` | `gsi`, `gsi` | 929, 931 |
| `vendor.usb.{rmnet.inst.name,dpl.inst.name,qdss.inst.name}` | `rmnet`, `dpl`, `qdss` | 930, 927, 928 |
| `vendor.usb.rps_mask` | `0` | 932 |
| `init.svc.vendor.usb-hal-1-0` | `running` | 204 |
| `init.svc.usbd`, `init.svc.vendor.qcom-usb-sh` | `stopped`, `stopped` | 151, 189 |
| `ro.usb.*` / `ro.boot.usbcontroller` | none (no such props; cmdline has no usb token) | — |

## 3. Stock boot flow (configfs=1)

1. AOSP `/system/init.usb.rc:21-22`: `on boot → setprop sys.usb.configfs 0`; `SetUsbController()` (AOSP init,
   `system/core/init/init.cpp:540-556`) reads `/sys/class/udc` → `sys.usb.controller=4e00000.dwc3`.
2. `/vendor/etc/init/hw/init.qcom.rc:28-29` imports `init.qcom.usb.rc` + `init.msm.usb.configfs.rc`.
3. `init.qcom.usb.rc` `on boot` (51-110): mount configfs `/config`; mkdir `g1`,`g2` (+`strings/0x409`, `bcdUSB 0x0200`,
   os_desc `b_vendor_code 0x1`, `qw_sign "MSFT100"`); mkdir functions (list in §4); mkdir `/dev/usb-ffs/adb`
   (0770 shell system) + `mount functionfs adb uid=2000,gid=1000,rmode=0770,fmode=0660`; `setprop sys.mtp.device_type 2`;
   `setprop vendor.usb.controller ${sys.usb.controller}` (107); `enable vendor.qcom-usb-sh` (108); `trigger set_serialnumber` (110).
4. svc `vendor.qcom-usb-sh` (119-123; class core, user root, oneshot, disabled) → `init.qcom.usb.sh`: if
   `/config/usb_gadget` exists → product string, serialnumber default `1234567` if empty, `setprop vendor.usb.configfs 1` (173-194);
   `persist.vendor.usb.config.extra=none`; `vendor.usb.rps_mask 0`; UVC tuning only if `functions/uvc.0` exists (kernel has no F_UVC → mkdir fails, block skipped).
5. `init.qcom.usb.rc:131-132`: `on property:vendor.usb.configfs=1 && property:sys.usb.configfs=0 → setprop sys.usb.configfs 1`.
6. `init.usb.rc:102-103`: boot with `persist.sys.usb.config=*` → `sys.usb.config=${persist.sys.usb.config}` (here `adb`).
   Then framework (UsbDeviceManager, legacy handler) sets `sys.usb.config=mtp,adb` (default MTP + enabled adb) → live state.
7. `init.msm.usb.configfs.rc` (`configfs=1`) only sets `idVendor/idProduct` for adb/mtp/ptp/accessory/audio_source/midi
   (1354-1404): adb 18d1:4ee7; mtp 18d1:4ee1; mtp,adb 18d1:4ee2; ptp 18d1:4ee5; ptp,adb 18d1:4ee6; accessory 18d1:2d00/2d01;
   audio_source 18d1:2d02/2d03; accessory,audio_source 2d04/2d05; midi 18d1:4ee8; midi,adb 18d1:4ee9.
   The actual composition body comes from AOSP `init.usb.configfs.rc` (mtp,adb 32-40: `symlink mtp.gs0 → b.1/f1`,
   `symlink ffs.adb → b.1/f2`, `write UDC ${sys.usb.controller}`, `setprop sys.usb.state ${sys.usb.config}`).
8. `on charger` (init.qcom.usb.rc 28-49, init.qcom.rc 1011-1012): mass_storage.0 + ffs.adb, `sys.usb.config mass_storage`.

## 4. Available gadget functions

Created on boot in `init.qcom.usb.rc:67-94`: `mass_storage.0`, `mtp.gs0`, `ptp.gs1`, `accessory.gs2`, `audio_source.gs3`,
`midi.gs5`, `ffs.adb`, `diag.diag`, `diag.diag_mdm`, `diag.diag_mdm2`, `cser.dun.0`, `cser.nmea.1`, `cser.dun.2`,
`gsi.rmnet`, `gsi.rndis`, `gsi.dpl`, `qdss.qdss`, `qdss.qdss_mdm`, `rndis_bam.rndis`, `rndis.rndis`, `rmnet_bam.rmnet`,
`rmnet_bam.dpl`, `rmnet_bam.rmnet_bam_dmux`, `rmnet_bam.dpl_bam_dmux`, `ncm.0`, `ccid.ccid`, `uac2.0`, `uvc.0`
(last two dirs created only if the kernel has F_UAC2/F_UVC — it does not: `CONFIG_USB_CONFIGFS_F_UAC2`/`F_UVC` not set).
Supported by kernel: `CONFIG_USB_CONFIGFS_F_FS/F_MTP/F_PTP/F_ACC/F_AUDIO_SRC/F_MIDI/F_HID/F_DIAG/F_CDEV/F_CCID/F_GSI/F_QDSS=y`,
`CONFIG_USB_CONFIGFS_NCM=y`, `MASS_STORAGE=y`, `CONFIG_USB_CONFIGFS_UEVENT=y`; disabled: `CONFIG_USB_CONFIGFS_RNDIS` (rndis uses gsi.rndis), `SERIAL/ACM/OBEX/ECM/EEM`, `F_UAC1/UAC2/UVC/F_PRINTER`.
`rmnet`/`rndis` = `gsi.<inst>` via `vendor.usb.{rmnet,rndis}.func.name=gsi` + `{rmnet,dpl}.inst.name`.

QCOM-only compositions (configfs=1) in `init.msm.usb.configfs.rc` (72 triggers), e.g.: `diag` 05C6:900E, `diag,adb` 05C6:901D,
`diag,serial_cdev,rmnet,adb` 05C6:9091, `rndis,serial_cdev,diag,adb` 05C6:90B6, `mtp,diag` 05C6:901B,
`mtp,diag,adb` 05C6:903A (393), `ncm` 05C6:A4A1 (530+), `diag,serial_cdev,rmnet,dpl,qdss,adb` 05C6:90DB (939),
`rndis,diag,diag_mdm,qdss,qdss_mdm,serial_cdev,dpl,adb` 05C6:90E7, `diag,diag_mdm,ccid` 05C6:9045,
`diag,diag_mdm,adb,ccid` 05C6:9044 (1346). Huge legacy `configfs=0` (`/sys/class/android_usb/android0`) sections
(init.qcom.usb.rc 183-1679, init.msm.usb.configfs.rc configfs=0 blocks) are dead on juniper (configfs=1).

## 5. Stock USB HAL

- HIDL `android.hardware.usb@1.0::IUsb/default` (VINTF `vendor/manifest.xml:733-742`); service
  `vendor.usb-hal-1-0` (`/vendor/etc/init/android.hardware.usb@1.0-service.rc`; class hal, user system, group system),
  binary `/vendor/bin/hw/android.hardware.usb@1.0-service` = AOSP `hardware/interfaces/usb/1.0/default` generic
  dual_role implementation (reads `/sys/class/dual_role_usb/*`, `supported_modes`, `/sys/class/power_supply/usb/pd_active`).
- The kernel side: `drivers/usb/phy/class-dual-role.c` class `dual_role_usb`; `qpnp-smb5.c` (PMI632_SUBTYPE:
  `use_extcon=true`, `pd_not_supported=true`) → `smb5_init_dual_role_class()` registers `otg_default`
  (`dr_desc.name="otg_default"`, supported modes DFP_AND_UFP) → `/sys/class/dual_role_usb/otg_default/{mode,data_role,power_role}`.
  AOSP `init.usb.rc:110-134` writes those from `sys.usb.typec.*` props.
- No `android.hardware.usb.gadget` HAL, no qti usb HAL, no 1.1/1.2/1.3 service on stock (VNDK-29 libs exist
  only as link-time deps). `/system/bin/usbd` (AOSP 10 `system/core/usbd/usbd.cpp`: probes
  `android.hardware.usb.gadget@1.0::IUsbGadget`, logs "Usb HAL not found" and exits) → `init.svc.usbd=stopped`;
  framework `UsbGadgetHalInstance` returns null → `UsbDeviceManager` uses `UsbHandlerLegacy`.

## 6. Kernel UDC / PHY / OTG / DT

From `agents_out/_r3_phone/juniper_config.txt` (4.14.117, `/proc/config.gz`):
- `CONFIG_USB_DWC3=y`, `CONFIG_USB_DWC3_DUAL_ROLE=y`, `CONFIG_USB_DWC3_MSM=y`, `CONFIG_USB_DWC3_OF_SIMPLE=y` (3766-3775);
  `CONFIG_USB_DWC3_HOST`, `CONFIG_USB_DWC3_GADGET` not set.
- PHY: `CONFIG_MSM_QUSB_PHY=y`, `CONFIG_USB_MSM_SSPHY_QMP=y`, `CONFIG_MSM_HSUSB_PHY=y` (3835-3837); `CONFIG_USB_QCOM_EMU_PHY=y`.
- `CONFIG_USB_CONFIGFS=y`, `CONFIG_USB_LIBCOMPOSITE=y`, `CONFIG_USB_GADGET=y` (`VBUS_DRAW=900`), `CONFIG_DUAL_ROLE_USB_INTF=y`,
  `CONFIG_USB_CONFIGFS_UEVENT=y`; gadget configfs is `drivers/usb/gadget/configfs.c` (no "libusbconfigfs" symbol exists).
- No UCSI/Type-C class: `CONFIG_TYPEC_UCSI`, `CONFIG_TYPEC_TCPM` not set; `CONFIG_USB_PD=y`, `CONFIG_QPNP_USB_PDPHY=y` (but PMI632 has no PD);
  `CONFIG_EXTCON=y` but only `CONFIG_EXTCON_USB_GPIO=y` (not used by juniper DT).
- Charger: `CONFIG_QPNP_SMB5=y` (2600), `CONFIG_POWER_SUPPLY=y`; `CONFIG_USB_BAM=y`, `CONFIG_RNDIS_IPA=y`.
- DT (`refs/_dtb_split/07.dtb`, 336,057 B; text `/root/dtb07.dts`): `usb0: ssusb@4e00000` compatible `qcom,dwc-usb3-msm`
  + `dwc3@4e00000` `snps,dwc3`, PHYs `qusb_phy0` + `usb_nop_phy`, `maximum-speed = "high-speed"` (HS-only, no QMP SS PHY:
  `usb_qmp_phy` disabled), `dr_mode = "otg"`; **no `extcon` property anywhere** (0 matches in 07.dtb).
  In `drivers/usb/dwc3/dwc3-msm.c` a missing `extcon` phandle → default peripheral (`mdwc->vbus_active = true` for OTG),
  mode node `/sys/devices/platform/soc/4e00000.ssusb/mode`; `qcom,default-mode-host/none` absent.
  So the controller is a plain peripheral gadget unless something writes `mode` (none does on stock).
- UDC name: `/sys/class/udc/4e00000.dwc3` → AOSP init `sys.usb.controller` (live 817) → `vendor.usb.controller` (init.qcom.usb.rc:107).
  LOS QTI rc uses `vendor.usb.controller` as a build prop (sm6125-common `vendor.prop:218`).

## 7. Charging detection

- Kernel `qpnp-smb5` bound to DT `pmi632_charger` (`qcom,qpnp-smb5`, DT lines 4974+; `qcom,usb@1300`, `qcom,typec@1500`)
  registers power_supply `usb` (USB_PSY: `POWER_SUPPLY_TYPE_USB*`, USBIN/USB_ICL votes, `USB_PSY_VOTER` in smb5-lib.c),
  `battery`/`bms`, and the `dual_role_usb` device `otg_default` (§5). No PD (`pd_not_supported`), no UCSI → role/type-C
  handled by the dual_role class + `/sys/class/power_supply/usb/pd_active` (read by the HIDL USB HAL).
- Userspace stock: `init.qcom.rc` services `charger`, `charger_monitor`, `qbcharger` (900-937); `hvdcp` (913-922) gated by
  `persist.usb.hvdcp.detect` (not set in tree). Stock health HAL: `/vendor/bin/hw/android.hardware.health@2.0-service`
  (`ls_vendor.txt:75`, rc `vendor/etc/init/android.hardware.health@2.0-service.rc`).
- Android 16: Health HAL must be AIDL (`android.hardware.health.IHealth`); LOS 23.2 sm6125-common ships
  `android.hardware.health-service.qti`, `..._recovery`, `vendor.lineage.health-service.default` (`sm6125_common_common.mk:94-97,114-116`).
  Charger mode: `on charger` path still sets `persist.sys.usb.config mass_storage` (stock) / QTI rc `on charger` configfs=1 block (§3-8).

## 8. Android 16 (crDroid 16 / LOS 23.2) requirements

Verified on AOSP `main` (googlesource):
- `frameworks/base/services/usb/java/com/android/server/usb/hal/port/UsbPortHalInstance.java`: AIDL `android.hardware.usb.IUsb`
  if present → `UsbPortAidl`, else HIDL → `UsbPortHidl`; gadget: `hal/gadget/UsbGadgetHalInstance.java`: AIDL
  `android.hardware.usb.gadget.IUsbGadget` → `UsbGadgetAidl`, else HIDL → `UsbGadgetHidl`.
- `UsbDeviceManager.java`: `mUsbGadgetHal == null` → `UsbHandlerLegacy` (writes `sys.usb.config` / `sys.usb.state` via
  init scripts), else `UsbHandlerHal`. Both still exist on main.
- Framework compatibility matrix `hardware/interfaces/compatibility_matrices/compatibility_matrix.202604.xml` (also 202504, 8):
  AIDL `android.hardware.usb` IUsb `<version>1-3</version>` and AIDL `android.hardware.usb.gadget` IUsbGadget.
  HIDL 1.x USB HAL is still accepted as legacy (that is what LOS 23.2 sm6125-common uses).
- VNDK-29 libs are gone in Android 16 → vendor USB HAL must be built from source (HIDL 1.3 `android.hardware.usb@1.3-service.dual_role_usb`
  from `LineageOS/android_hardware_lineage_interfaces` + QTI AIDL gadget HAL from `LineageOS/android_vendor_qcom_opensource_usb`).
- LOS 23.2 sm6125-common (`lineage-23.2`) USB block (`sm6125_common_common.mk:257-265`):
  `android.hardware.usb@1.3-service.dual_role_usb`, `android.hardware.usb.gadget-service.qti`, `init.qcom.usb.rc`,
  `init.qcom.usb.sh`, `usb_compositions.conf`; `PRODUCT_SOONG_NAMESPACES += vendor/qcom/opensource/usb/etc`;
  copies `android.hardware.usb.{accessory,host}.xml` to vendor/etc/permissions (168-169).
  HAL services: `vendor.usb-hal-1-3` (interfaces usb@1.0..1.3::IUsb default; vintf fragment hidl 1.3; user root, group root system) and
  `vendor.usbgadget-hal` (`interface aidl android.hardware.usb.gadget.IUsbGadget/default`, class hal, user system,
  group system mtp usb; vintf fragment aidl version 1).
- sm6125-common `vendor.prop:216-227` (lineage-23.2): `sys.usb.mtp.batchcancel=1`, `vendor.usb.controller=4e00000.dwc3`,
  `vendor.usb.device=4e00000.ssusb`, `vendor.usb.diag.func.name=diag`, `vendor.usb.dpl.inst.name=dpl`, `vendor.usb.qdss.inst.name=qdss`,
  `vendor.usb.rmnet.func.name=gsi`, `vendor.usb.rmnet.inst.name=rmnet`, `vendor.usb.rndis.func.name=gsi`,
  `vendor.usb.use_ffs_mtp=1`, `vendor.usb.use_gadget_hal=1`. `rootdir/etc/init.target.rc:272-277` re-sets the gsi/inst props.
- QTI `vendor_product.mk` rules (lineage-23.0): trinket → `vendor.usb.controller=4e00000.dwc3`, `ro.boot.usb.dwc3_msm=4e00000.ssusb`,
  `vendor.usb.qdss.inst.name=qdss_sw`, gadget HAL + `usb_compositions.conf` + `vendor.usb.use_gadget_hal=1`;
  kernel 4.9/4.14 → `vendor.usb.use_ffs_mtp=0` and **`android.hardware.usb-service.qti` (AIDL port HAL) is NOT added** (only kernels ≠ 4.9/4.14).
- QTI `etc/init.qcom.usb.rc` (modern, 132,990 B): `on zygote-start` mounts configfs and chowns `g1`/`g2` to `system usb`, creates
  functions incl. `ffs.mtp`, `ffs.ptp`, `ffs.adb`, `ncm.gs6`, `qdss.qdss_sw`, mounts `/dev/usb-ffs/adb` (uid 2000 gid 1000) and runs
  `init.qcom.usb.sh` (as `vendor_qti_init_shell`); `on boot && vendor.usb.use_gadget_hal=1 → sys.usb.configfs 2`;
  `on sys.usb.config=* && configfs=2 → vendor.usb.config=${sys.usb.config}`; `vendor.usb.config=* → start usbd`;
  `on vendor.usb.controller=* && vendor.usb.use_gadget_hal=0 → sys.usb.controller=…; sys.usb.configfs 1`;
  `on zygote-start && vendor.usb.use_ffs_mtp=1` mounts `/dev/usb-ffs/{mtp,ptp}` (uid/gid 1024, no_disconnect=1).
- QTI gadget HAL `hal/UsbGadget.cpp`: parses `/vendor/etc/usb_compositions.conf` (75 lines; e.g. `mtp,diag,adb 0x05C6 0x903A`,
  `diag,serial_cdev,rmnet,dpl,adb 0x05C6 0x90B8`, `ncm 0x05C6 0xA4A1`, …), function map 208-242: `adb→ffs.adb`, `mtp→ffs.mtp`
  (F_FS!), `ptp→ffs.ptp`, `rmnet→gsi.rmnet`, `rndis→gsi.rndis`, `dpl→gsi.dpl`, `qdss→qdss.<inst>`, `ncm→ncm.gs6`,
  `mass_storage→mass_storage.0`, `diag→diag.diag`, …; composes `configs/b.1/f*` symlinks, writes idVendor/idProduct and UDC.
  (AOSP 16 `system/core/usbd/usbd.cpp`: AIDL gadget HAL present → `setCurrentUsbFunctions(ADB if persist.sys.usb.config==adb else MTP)`.)

## 9. What a ROM must provide to keep adb / MTP working (juniper, crDroid 16)

1. Kernel: keep the 4.14 trinket config + juniper DT (DWC3 dual-role + QUSB2 PHY + configfs + F_FS/F_MTP/F_PTP/F_GSI/NCM/
   MIDI/HID/DIAG + no extcon → peripheral default). Nothing to change; sm6125-common uses the same 4.14 kernel family.
2. Vendor userspace USB stack — copy the LOS 23.2 sm6125-common set (all available in LOS repos, A16-ready):
   - `android.hardware.usb@1.3-service.dual_role_usb` (HIDL 1.3 port/role HAL, `/sys/class/dual_role_usb/otg_default`),
   - `android.hardware.usb.gadget-service.qti` (AIDL `IUsbGadget/default`, configfs compositions from `usb_compositions.conf`),
   - `init.qcom.usb.rc`, `init.qcom.usb.sh`, `usb_compositions.conf` (from `vendor/qcom/opensource/usb`),
   - VINTF fragments (shipped by the HAL modules), permissions XML `android.hardware.usb.{host,accessory}.xml`,
   - health: `android.hardware.health-service.qti` (+`_recovery`, `vendor.lineage.health-service.default`).
3. Props (vendor.prop / build): the sm6125-common block in §8 (`vendor.usb.controller=4e00000.dwc3`, `use_gadget_hal=1`,
   `use_ffs_mtp=1`, `rmnet/rndis=gsi`, inst names, `sys.usb.mtp.batchcancel=1`, `vendor.usb.device=4e00000.ssusb`,
   `vendor.usb.diag.func.name=diag`, `vendor.usb.qdss.inst.name=qdss`). `vendor.usb.controller` **must be explicit** because juniper
   cmdline lacks `androidboot.usbcontroller` (the QTI rc relies on `vendor.usb.controller` in `on charger` and waits
   `/sys/class/udc/${sys.usb.controller}`).
4. init: import only `/vendor/etc/init/hw/init.qcom.usb.rc` (Lineage dropped `init.msm.usb.configfs.rc`, commit 357d395aab,
   and rootdir `init.qcom.usb.rc/sh` in favour of the QTI ones, commit 248a7ad15d). Do not ship stock `init.msm.usb.configfs.rc`.
5. adb security: keep `ro.adb.secure=1` (stock `vendor/default.prop:5`; template a30s also leaves `WITH_ADB_INSECURE` unset,
   only testing product adds `service.adb.root=1`). Host keys live in `/data/misc/adb/adb_keys`; do not ship `PRODUCT_ADB_KEYS`.
6. SELinux: vendor usb HAL (hal_usb / hal_usb_gadget), `vendor_qti_init_shell` for init.qcom.usb.sh, ffs/adbd rules from sm6125-common.
7. Do not auto-set `persist.vendor.usb.config` on user builds (stock already gates it, see §4 and issue #2 below).
8. Fallback if the gadget HAL path misbehaves on juniper: `vendor.usb.use_gadget_hal=0` → `sys.usb.configfs=1`
   (`on property:vendor.usb.controller=* && vendor.usb.use_gadget_hal=0`), QTI `init.qcom.usb.rc` has the full configfs=1
   composition blocks (and AOSP `init.usb.configfs.rc` covers adb/mtp/ptp/…); the framework then uses `UsbHandlerLegacy`.
   A second fallback is to skip the gadget HAL entirely (no `android.hardware.usb.gadget` service → legacy handler w/ configfs=1).

## 10. Porting steps for juniper on crDroid 16 (LOS 23.2 base)

1. Use `device/xiaomi/sm6125-common` (lineage-23.2) as the USB reference — same SM6125/trinket, same 4.14 kernel, QTI USB repos
   already wired (also the source for `vendor/qcom/opensource/usb` + `hardware/lineage/interfaces` usb 1.3 HAL).
2. In the juniper device mk: add the `PRODUCT_PACKAGES` list from §8, `PRODUCT_SOONG_NAMESPACES += vendor/qcom/opensource/usb/etc`,
   and the two `android.hardware.usb.*.xml` permission copies.
3. Put the §8 `vendor.usb.*` lines into the juniper vendor.prop (or a `.prop`/init.target.rc block); ensure `vendor.usb.controller=4e00000.dwc3`.
4. rootdir init: `init.qcom.rc` imports `/vendor/etc/init/hw/init.qcom.usb.rc`; `init.target.rc` sets the vendor.usb.* props on boot
   (as sm6125-common `rootdir/etc/init.target.rc:272-277`); remove stock `on charger → sys.usb.configfs 1` (gadget-HAL flow sets
   `sys.usb.configfs 2` in `on boot`).
5. Recovery (TWRP) stays as is — `device_tree_juniper/recovery/root/init.recovery.{qcom,usb}.rc` already build the configfs g1
   (`mtp.gs0`, `ffs.adb`, `ffs.fastboot`, `mass_storage.0`; mtp 05C6:9039; adb 18d1:4ee7; fastboot 18d1:D00D; sideload 18d1:D001).
6. Expect on device after port: `sys.usb.configfs=2` (or 1 with fallback), `vendor.usb.config=<composition>`,
   `init.svc.vendor.usb-hal-1-3=running`, `init.svc.vendor.usbgadget-hal=running`, `ls /config/usb_gadget/g1/functions` shows
   `ffs.mtp ffs.ptp ffs.adb gsi.* …`; `adb devices` shows the phone; MTP enumerates via `usb_compositions.conf` (mtp/adb → 18d1:4ee2 per HAL default).
7. Check VINTF: the HAL fragment XMLs must land in `/vendor/etc/vintf/manifest/` (HIDL 1.3 IUsb and AIDL IUsbGadget);
   `m checkvintf`/`vintf` must report both declared (device target-level 7+ in sm6125-common manifest).

## 11. Known SM6125 USB issues (web; cited)

- **AIDL USB (port) HAL breaks the USB options menu** — LineageOS `android_device_xiaomi_sm6125-common`: 248a7ad15d
  "sm6125-common: Switch to AIDL USB HAL" (2025-02), then 40dff790b8 "Partially revert ... Reason for revert: USB options menu
  is greyed out." + 7e27afa629 "Switch to android.hardware.usb@1.3-service.dual_role_usb" (2025-05-26).
  Telegram channel https://t.me/s/lineageos_sm6125 ("LineageOS Next" post, May 2025: "The builds will also include some changes to the USB HAL").
  → On 4.14 SM6125 keep HIDL 1.3 dual_role_usb HAL for the port side.
- **QCOM init scripts auto-enable USB debugging on non-user builds** — a9a607168e "laurel_sprout: Clear persist.vendor.usb.config
  on boot" ("QCOM init scripts set every possible debug option if USB modes are not set on boot. This is expensive and causes
  USB debugging to be enabled on boot every time."; cites gitlab.com/LineageOS/issues/android/-/issues/308, /4033, /4204) and
  11f791ca56 "init.qcom.usb.rc: Don't apply persist.vendor.usb.config — Otherwise adb turns on after reboot every time."
  Stock juniper has the same trinket branch (`init.qcom.usb.sh:119-126`, Vsmart patch only on non-user).
- **MTP/PTP on kernel 4.14 needs the F_FS driver path** — 480a51fb22 "sm6125-common: Move usage of USB MTP/PTP functionality
  with USB F_FS driver" (`vendor/usb/vendor_product.mk` enables it for 4.9~4.19, "we're on kernel 4.14"; sets
  `vendor.usb.use_ffs_mtp=1`, `sys.usb.mtp.batchcancel=1`); QTI gadget HAL maps `mtp → ffs.mtp` (UsbGadget.cpp:225).
- **QTI gadget AIDL HAL migration** — 3d8644c592 "sm6125-common: Migrate to QTI USB Gadget AIDL HAL" (`vendor.usb.use_gadget_hal=1`,
  + `android.hardware.usb.gadget-service.qti`, `usb_compositions.conf`, drops `sys.usb.configfs 1` from init.target.rc);
  357d395aab "Drop init.msm.usb.configfs.rc — Not necessary when using common USB init configs from USB HAL repo";
  355b988011 "Pull appropriate USB props from vendor_product.mk".
- Xiaomi SM6125 LOS 24 bring-up (Mi CC9e `laurus`, https://github.com/crosstyan/laurus README) uses the same 4.14 kernel family,
  custom kernel with working adb; no extra USB quirk listed.

## 12. Template check — HyperRamzey a30s crDroid-16 (`refs/device_samsung_a30s`, `agents_out/_r3_a30s/`)

- Different SoC stack: Samsung Exynos7885 (`13600000.dwc3`), own `rootdir/etc/init.exynos7885.usb.rc` (functions mtp.0/ptp.0/acm.0/
  uts.0/dm.0/rndis.0/conn_gadget.0/midi.0/accessory.0/audio_source.0/ncm.0/mass_storage.0 + ffs.adb), Samsung AIDL HAL
  `android.hardware.usb-service.samsung` (`exynos7885-common.mk:284-286`), `sys.usb.configfs 2` on `on charger && ro.debuggable=1`
  (and on boot), `zzz-early-adb.rc`: `on property:sys.usb.configfs=2 → setprop sys.usb.config adb` (early adb before UsbService).
  Its rc is copied to recovery as `init.recovery.usb.rc` (`exynos7885-common.mk:114`) and it copies the usb host/accessory permission
  XMLs (205-206). None of the Samsung gadget/HAL files apply to juniper.
- ADB security policy worth copying (and matches stock juniper `ro.adb.secure=1`): `WITH_ADB_INSECURE` unset on all products
  (`lineage_a30s.mk:22-33`), `PRODUCT_ADB_KEYS` unset (no host key shipped, 62-67), `rootdir/adb_keys_empty`;
  testing product `lineage_a30s_testing.mk:83` sets `service.adb.root=1` (with ro.debuggable=1).
- Lesson carried to juniper: on the QTI configfs=2 flow the same `on property:sys.usb.configfs=2 → setprop sys.usb.config adb`
  early-adb trick can be added if needed (sm6125-common relies on `usbd`/gadget HAL + `persist.sys.usb.config` instead).

## 13. Open items / risks for the port

- Untested on device (host-only): juniper DT has no extcon and no `androidboot.usbcontroller` — the sm6125-common QTI flow assumes
  the controller prop is set in vendor.prop and `/sys/class/udc/4e00000.dwc3` exists (it does, stock live). Verify `vendor.usb.controller`
  is present at `on charger` time (vendor.prop is loaded before init actions) — or keep the stock trick `setprop vendor.usb.controller ${sys.usb.controller}`.
- The QTI gadget HAL uses `ffs.mtp`/`ffs.ptp` (FunctionFS MTP) — requires `CONFIG_USB_F_FS` + `CONFIG_USB_CONFIGFS_F_FS` (both =y) and the
  `on zygote-start && vendor.usb.use_ffs_mtp=1` mounts; if FFS MTP misbehaves on the 4.14 kernel set `vendor.usb.use_ffs_mtp=0` /
  fallback to `sys.usb.configfs=1` legacy compositions (kernel also has F_MTP/F_PTP) .
- Kernel lacks F_UAC2/F_UVC/F_RNDIS configfs → `uac2.0`/`uvc.0` mkdir fails harmlessly; UVC/audio not available.
- Stock VNDK-29 USB libs are irrelevant on A16; nothing from stock vendor USB may be reused except images/config knowledge.
