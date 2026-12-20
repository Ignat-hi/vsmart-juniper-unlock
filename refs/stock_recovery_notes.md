# Stock recovery ramdisk — facts for validating `device/vsmart/juniper`

All paths under `vsmart/refs/`. Stock = AOSP Android 10 recovery (user build), not TWRP.

## 0. Artifacts, container, compression (item 5)

- `_stock_recovery_ramdisk.gz`: 10,213,930 B, sha256 `32c674b74d1ce78f…11480c1f`; gzip magic `1f 8b 08 00 00 00 00 00 00 03`.
- `gzip -dc` → `_stock_recovery.cpio` 20,143,360 B, sha256 `d2878696c26dc212…2181fe5c` (same as cpio file); newc SVR4 `070701` (no CRC); **434 entries incl. TRAILER = 433 real** (208 regular, 197 symlinks, 28 dirs). Matches plan §0.
- `refs/_stock_recovery/` is **INCOMPLETE** (only 16 root-level entries); everything below was parsed from `_stock_recovery.cpio` (temp extract under `refs/_stock_rec_tmp/`, deleted after writing).
- `_ramdisk.cpio` = boot (normal-boot) ramdisk: gzip, 1,894,400 B decompressed, **10 entries only**: `adb_ga.prop` (271 B, `ro.vendor.enablega=1`), `fstab.qcom` (5493 B), `init` (1,887,216 B, sha256 `89df38be…`, different from recovery's init), dirs `apex/debug_ramdisk/dev/mnt/proc/sys`. `refs/_ramdisk/` holds exactly those 3 files.
- Kernel config (`IKCFG_ST..IKCFG_ED` in `root/firmware/boot_kernel.raw`, gzip, 156,165 B):
  `CONFIG_RD_GZIP=y`, `CONFIG_RD_BZIP2=y`, `CONFIG_RD_LZMA=y`, `# CONFIG_RD_XZ is not set`, `# CONFIG_RD_LZO is not set`, **`# CONFIG_RD_LZ4 is not set`**; `CONFIG_MODULES=y`, `CONFIG_DM_CRYPT=y`, `CONFIG_DM_DEFAULT_KEY=y`, `CONFIG_DM_VERITY=y`, `CONFIG_FS_ENCRYPTION=y`, `CONFIG_EXT4_FS_ICE_ENCRYPTION=y`, `CONFIG_F2FS_FS_ENCRYPTION=y`, `CONFIG_QUOTA=y`, `CONFIG_BLK_DEV_LOOP=y`, `CONFIG_USB_CONFIGFS=y`, `CONFIG_USB_CONFIGFS_F_FS=y`, `CONFIG_USB_CONFIGFS_F_MTP=y`, `CONFIG_USB_CONFIGFS_MASS_STORAGE=y`, `CONFIG_USB_F_MASS_STORAGE=y`, `CONFIG_TOUCHSCREEN_SYNAPTICS_TCM=y` (+SPI/CORE/DEVICE), `CONFIG_SECURITY_SELINUX=y`.
  → Stock ramdisk is gzip; kernel cannot unpack lz4. Plan's `BOARD_RAMDISK_USE_LZ4 := false` + `1f 8b 08` gate is correct and mandatory.

## 1. Stock `/etc/recovery.fstab` (verbatim; `/system/etc/recovery.fstab`, 3308 B, 0644)

```
# non-A/B recovery.fstab variant.
#device         mount point      fstype        [device2] [length=]
system                                     /system         ext4    ro,barrier=1,discard                                            wait,avb=vbmeta_system,logical,first_stage_mount
product                                    /product        ext4    ro,barrier=1,discard                                            wait,avb=vbmeta_system,logical,first_stage_mount
vendor                                     /vendor         ext4    ro,barrier=1,discard                                            wait,avb,logical,first_stage_mount
/dev/block/bootdevice/by-name/cache        /cache          ext4    noatime,nosuid,nodev,barrier=1,data=ordered                     wait,check
/dev/block/bootdevice/by-name/metadata     /metadata       ext4    noatime,nosuid,nodev,discard                                    wait,formattable,wrappedkey
/dev/block/bootdevice/by-name/userdata     /data           f2fs    noatime,nosuid,nodev,discard                                    wait,check,encryptable=footer
/dev/block/mmcblk1p1                       /sdcard         vfat    nosuid,nodev                                                    wait
/dev/block/bootdevice/by-name/boot         /boot           emmc    defaults                                                        defaults
/dev/block/bootdevice/by-name/recovery     /recovery       emmc    defaults                                                        defaults
/dev/block/bootdevice/by-name/misc         /misc           emmc    defaults                                                        defaults
```
(Comments in the file: `# bug 550150, liubaolin, 20200517, ADD, add cache` above cache and metadata.)

Stock first-stage fstab in boot ramdisk (`_ramdisk/fstab.qcom`, 5493 B) differs — key lines:
```
system    /system   ext4  ro,barrier=1,discard  wait,avb=vbmeta_system,logical,first_stage_mount,avb_keys=/avb/q-gsi.avbpubkey:/avb/r-gsi.avbpubkey:/avb/s-gsi.avbpubkey
product   /product  ext4  ro,barrier=1,discard  wait,avb=vbmeta_system,logical,first_stage_mount
vendor    /vendor   ext4  ro,barrier=1,discard  wait,avb,logical,first_stage_mount
csc       /csc      ext4  ro,barrier=1,discard  wait,logical
/dev/block/bootdevice/by-name/cache     /cache     ext4  nosuid,noatime,nodev,barrier=1                    wait
/dev/block/by-name/metadata             /metadata  ext4  noatime,nosuid,nodev,discard                       wait,formattable,wrappedkey,first_stage_mount
/dev/block/bootdevice/by-name/userdata  /data      f2fs  noatime,nosuid,nodev,discard,reserve_root=32768,resgid=1065,fsync_mode=nobarrier  latemount,wait,check,formattable,fileencryption=ice,wrappedkey,reservedsize=128M,quota,checkpoint=fs
/devices/platform/soc/4784000.sdhci/mmc_host*        /storage/sdcard1  vfat  nosuid,nodev  wait,voldmanaged=sdcard1:auto,encryptable=footer
/devices/platform/soc/1da4000.ufshc_card/host*       /storage/sdcard1  vfat  nosuid,nodev  wait,voldmanaged=sdcard1:auto,encryptable=footer
/dev/block/bootdevice/by-name/modem     /vendor/firmware_mnt  vfat  ro,shortname=lower,uid=1000,gid=1000,dmask=227,fmask=337,context=u:object_r:firmware_file:s0 wait
/dev/block/bootdevice/by-name/dsp       /vendor/dsp           ext4  ro,nosuid,nodev,barrier=1                wait
/dev/block/bootdevice/by-name/persist   /mnt/vendor/persist   ext4  noatime,nosuid,nodev,barrier=1           wait
/dev/block/bootdevice/by-name/cache     /cache_wt             ext4  noatime,nosuid,nodev,barrier=1           wait
/dev/block/bootdevice/by-name/bluetooth /vendor/bt_firmware   vfat  ro,shortname=lower,uid=1002,gid=3002,dmask=227,fmask=337,context=u:object_r:bt_firmware_file:s0 wait
/devices/platform/soc/*.ssusb/*.dwc3/xhci-hcd.0.auto*  /storage/usbotg  vfat  nosuid,nodev  wait,voldmanaged=usbotg:auto
/dev/block/bootdevice/by-name/misc      /misc     emmc  defaults  defaults
/dev/block/zram0                        none      swap  defaults  zramsize=1073741824
```

Discrepancies vs the plan's proposal (plan has **no literal recovery.fstab**; §2 only says "stock fstab adapted from `/vendor/etc/fstab.qcom` plus `/dev/block/by-name/userdata` line"; twrp.flags is the de-facto proposal):
- recovery.fstab exists in the cpio and is *not* `/vendor/etc/fstab.qcom`: `/data` is `encryptable=footer` (legacy FDE) vs boot fstab `fileencryption=ice,wrappedkey,reservedsize=128M,quota,checkpoint=fs`; no `csc` line; `/metadata` lacks `first_stage_mount`; no modem/dsp/persist/bluetooth/zram/OTG/sdcard1 entries; has `boot`/`recovery`/`misc` emmc and `/sdcard` `mmcblk1p1`.
- twrp.flags `/sdcard1` = `/dev/block/mmcblk0p1` → stock recovery.fstab says **`/dev/block/mmcblk1p1`**; boot fstab uses sysfs voldmanaged (4784000.sdhci exists in 07.dtb, `1da4000` does not). AOSP recovery binary also has a hardcoded fallback `/dev/block/mmcblk0p1` passed to `mount()` (seen in disasm) — so stock fstab value wins: change to mmcblk1p1, confirm on device.
- twrp.flags `/system /vendor /product /csc` omit `logical` (and avb). Stock marks system/product `avb=vbmeta_system,logical,first_stage_mount`, vendor `avb,logical,first_stage_mount`, csc (boot fstab) `wait,logical`. TWRP 12.1 `partition.cpp:221,1076` has `{ "logical", TWFLAG_LOGICAL }` → `Is_Super=true`; `partitionmanager.cpp:377,3556` only calls `Prepare_Super_Volume()` (→ `fs_mgr_update_logical_partition` → `/dev/block/mapper/*` + symlink `/dev/block/bootdevice/by-name/<name>`) when `Is_Super`. **Fix: add `logical` to those four twrp.flags lines, or keep `logical` in recovery.fstab** (TWRP feeds v2 column-5 fs_mgr flags through the same tw_flags table).
- twrp.flags `/data f2fs flags=fileencryption=ice;wrappedkey` matches boot fstab, not stock recovery.fstab — correct choice for TWRP; do not copy `encryptable=footer`.
- twrp.flags `/metadata flags=wrappedkey;wipeingui`: stock line is `wait,formattable,wrappedkey`; TWRP also knows `formattable` (`partition.cpp` tw_flags) if you want parity.
- `/usb-otg`, `/dtbo`, `/vbmeta`, `/persist`, `/modem`, `/bluetooth` have no stock recovery.fstab entry (only boot fstab sysfs/voldmanaged or offline partitions); fine as TWRP additions.
- Plan §2's `recovery.fstab` for `TARGET_RECOVERY_FSTAB` should be stock recovery.fstab (copy verbatim from cpio) adapted only where noted (data→boot fstab flags, add csc/others if wanted).

## 2. Stock init*.rc / ueventd*.rc (item 2)

Only three rc files exist in the archive: `init.rc`, `init.recovery.qcom.rc`, `ueventd.rc`. No `init.recovery.qcom_decrypt.rc`, no `init.qcom.rc`, no `init.recovery.usb.rc`, no `.ko`.

`init.rc` (188 lines):
- L1: `import /init.recovery.${ro.hardware}.rc` (ro.hardware=qcom from androidboot.hardware=qcom → `init.recovery.qcom.rc`).
- L9 (early-init): `setprop sys.usb.configfs 0`; L3-7 early-init starts ueventd, restorecon /postinstall.
- Services (L72-92): `ueventd` (`/system/bin/ueventd -> init` symlink in cpio), `charger`, `recovery` (`/system/bin/recovery`, socket `recovery stream 422 system system`, `seclabel u:r:recovery:s0`), `adbd` (disabled, `--root_seclabel=u:r:su:s0 --device_banner=recovery`, socket adbd 660 system system), `fastbootd` (disabled). **No vold/decrypt service.**
- L99-100: `on fs && property:ro.debuggable=1` → `setprop sys.usb.config adb` (never fires: prop.default `ro.debuggable=0`; adb starts only when recovery sets `sys.usb.config=sideload/adb` or property).
- L102-113 `on fs && property:sys.usb.configfs=1`: `mount configfs none /config`, mkdir `/config/usb_gadget/g1 0770 shell shell`, `write idVendor 0x18D1`, strings 0x409 (serialno/manufacturer/model), `mkdir functions/ffs.adb`, `mkdir functions/ffs.fastboot`, `mkdir configs/b.1 0777 shell shell`, `mkdir configs/b.1/strings/0x409 0770 shell shell`.
- L122-127 `on fs`: `mkdir /dev/usb-ffs 0775 shell shell`, `mkdir /dev/usb-ffs/adb 0770 shell shell`, `mount functionfs adb /dev/usb-ffs/adb uid=2000,gid=2000`, `mkdir /dev/usb-ffs/fastboot 0770 system system`, `mount functionfs fastboot /dev/usb-ffs/fastboot rmode=0770,fmode=0660,uid=1000,gid=1000`.
- L129-133: `on property:sys.usb.config=adb` → `start adbd`; `=fastboot` → `start fastbootd`.
- L135-187: configfs=0 legacy `/sys/class/android_usb/android0/*` writes (idProduct D001 adb / 4EE0 fastboot) and configfs triggers: `none && configfs=1` (UDC "none", stop adbd/fastbootd, `sys.usb.ffs.ready 0`, rm f1); `adb|sideload && sys.usb.ffs.ready=1 && sys.usb.configfs=1` (idProduct 0xD001, `configs/b.1/strings/0x409/configuration "adb"`, `symlink .../ffs.adb .../configs/b.1/f1`, `write /config/usb_gadget/g1/UDC ${sys.usb.controller}`, `setprop sys.usb.state ${sys.usb.config}`); fastboot variant idProduct 0x4EE0.
- L56-67: wake on `firmware_mounts_complete`; L37-38 `panic_on_oops 1`, `max_map_count 1000000`.

`init.recovery.qcom.rc` (67 lines; the whole body after the license header):
```
on init
    write /sys/class/backlight/panel0-backlight/brightness 200

    mkdir /config
    mount configfs none /config
    mkdir /config/usb_gadget/g1 0770 shell shell
    write /config/usb_gadget/g1/bcdUSB 0x0200
    write /config/usb_gadget/g1/idVendor 0x18d1
    write /config/usb_gadget/g1/idProduct 0xd001
    mkdir /config/usb_gadget/g1/strings/0x409 0770 shell shell
    write /config/usb_gadget/g1/strings/0x409/serialnumber ${ro.serialno}
    write /config/usb_gadget/g1/strings/0x409/manufacturer ${ro.product.manufacturer}
    write /config/usb_gadget/g1/strings/0x409/product ${ro.product.model}
    mkdir /config/usb_gadget/g1/functions/ffs.adb
    write /config/usb_gadget/g1/os_desc/use 1
    write /config/usb_gadget/g1/os_desc/b_vendor_code 0x1
    write /config/usb_gadget/g1/os_desc/qw_sign "MSFT100"
    setprop sys.usb.configfs 1

on property:ro.boot.usbconfigfs=false
   setprop sys.usb.configfs 0

on property:ro.boot.recover_usb=*
    write /sys/bus/platform/devices/a600000.ssusb/mode "peripheral"

on property:ro.boot.usbcontroller=*
    setprop sys.usb.controller ${ro.boot.usbcontroller}

on property:sys.usb.ffs.ready=1
    mkdir /config/usb_gadget/g1/configs/b.1 0777 shell shell
    symlink /config/usb_gadget/g1/configs/b.1 /config/usb_gadget/g1/os_desc/b.1
    mkdir /config/usb_gadget/g1/configs/b.1/strings/0x409 0770 shell shell
    write /config/usb_gadget/g1/configs/b.1/strings/0x409/configuration "adb"
    symlink /config/usb_gadget/g1/functions/ffs.adb /config/usb_gadget/g1/configs/b.1/f1
    write /config/usb_gadget/g1/UDC ${sys.usb.controller}

on fs
    wait /dev/block/platform/soc/${ro.boot.bootdevice}
    symlink /dev/block/platform/soc/${ro.boot.bootdevice} /dev/block/bootdevice
```
Notes: DT 07.dtb has `ssusb@4e00000` (`qcom,dwc-usb3-msm`) + `dwc3@4e00000` (`snps,dwc3`); **`a600000` does not occur in any of 00..08.dtb** → the `ro.boot.recover_usb` write is dead stock code. `ro.boot.usbcontroller` rule only fires if the cmdline carries it; plan says juniper cmdline has no `androidboot.usbcontroller`, so stock's `sys.usb.controller` would stay empty (plan's hard-set `4e00000.dwc3` is justified).

`ueventd.rc` (70 lines): L1 `firmware_directories /etc/firmware/ /odm/firmware/ /vendor/firmware/ /firmware/image/`; L2 `uevent_socket_rcvbuf_size 16M`; subsystems graphics/drm/input/sound; `/dev/*` perms incl. binder/hwbinder/vndbinder, `/dev/input/* 0660 root input`, `/dev/dri/*`, `/dev/snd/*`; sysfs rules trusty_version, input enable/poll_delay, usb_composite enable, cpu scaling_min/max_freq. No block rules, no symlink rules. Recovery ramdisk has none of the firmware dirs (no `/vendor`, `/odm` is 10 symlinks to `/vendor/odm/*`, `etc -> /system/etc`).
Root symlinks: `bin->/system/bin`, `etc->/system/etc`, `init->/system/bin/init`, `default.prop->prop.default`, `d->/sys/kernel/debug`, `product->/system/product`, `product_services->/system/product_services`. `/sbin/` and `/vendor/` are empty dirs.

## 3. Decryption / FBE (item 3)

- **No decrypt stack in stock recovery.** Binaries: `system/bin/{adbd,charger,e2fsdroid,fastbootd,grep,init,linker64,make_f2fs,minadbd,mke2fs,recovery,sh,sload_f2fs,toolbox,toybox,unzip,watchdogd}` (+toybox/toolbox symlinks). No `vold`, no `qseecomd`, no `android.hardware.keymaster@4.0-service-qti`, no `gatekeeper`, no `vendor.qti.hardware.qseecom@1.0-service`, no `libQSEEComAPI.so`, `libkeymaster*.so`, `libqtikeymaster4.so`, no `/vendor/bin` or `/vendor/lib64` content at all.
- `system/lib64/`: AOSP libs only (`libfs_mgr.so`, `libfscrypt.so`, `liblp.so`, `libfec.so`, `libext4_utils.so`, `libbootloader_message.so`, `librecovery_ui.so`, `libhidlbase/transport`, `libkeyutils.so`, …). `libfscrypt.so` exports only `fscrypt_install_keyring`, `fscrypt_is_native`, `fscrypt_policy_ensure`, `fscrypt_set_directory_policy` (no wrapped-key/keymaster path). `libfs_mgr.so` DT_NEEDED has no libkeymaster/libQSEEComAPI.
- `system/bin/recovery` DT_NEEDED: `android.hardware.health@2.0.so`, `libbase`, `libbootloader_message`, `libcrypto`, `libcutils`, `libext4_utils`, `libfs_mgr`, `libfusesideload`, `libhidl-gen-utils`, `libhidlbase`, `libhidltransport`, `liblog`, `libselinux`, `libtinyxml2`, `libutils`, `libz`, `libziparchive`, `librecovery_ui`, libc++/c/m/dl. No keymaster/gatekeeper/qseecom/vold; `libfs_mgr` links `liblp`, `libfec`.
- Stock recovery.fstab `/data` is `wait,check,encryptable=footer` (FDE legacy), not `fileencryption=ice`; `/metadata` has `wrappedkey` but no keymaster service exists in the ramdisk. `init.rc` has no decrypt service. **Stock recovery cannot decrypt FBE /data.** TWRP's `qcom_decrypt`/`qcom_decrypt_fbe` + `root/device/` blobs + `BOARD_USES_QCOM_FBE_DECRYPTION` are net-new, not copies of stock.
- **fstab source at runtime**: disassembly of `android::fs_mgr::ReadDefaultFstab` in stock `system/lib64/libfs_mgr.so` (`_ZN7android6fs_mgr16ReadDefaultFstab...` @0x35df0): (1) `ReadFstabFromDt(&tmp, false)`; (2) `access("/system/bin/recovery", F_OK)`; if 0 → path `"/etc/recovery.fstab"` → `ReadFstabFromFile` → entries **appended after** the DT entries; only in non-recovery does it try `"/odm/etc/fstab."+hw`, `"/vendor/etc/fstab."+hw`, `"/fstab."+hw` (strings @0xeecb, 0x11ec3, 0x10aa4). ⇒ **stock recovery uses the ramdisk copy `/etc/recovery.fstab` (= `/system/etc/recovery.fstab` via `etc` symlink), NOT `/vendor/etc/fstab.qcom`.**
- DT fstab (07.dtb, `/firmware/android/fstab`, `compatible = "android,fstab"`) has one entry: `/firmware/android/fstab/vendor`: `dev = "/dev/block/platform/soc/4804000.ufshc/by-name/vendor"`, `type = "ext4"`, `mnt_flags = "ro,barrier=1,discard"`, `fsmgr_flags = "wait,avb"`, `status = "ok"`, `compatble = "android,vendor"` (sic, typo in stock dtb). `GetEntryForMountPoint` returns the **first** match (@0x364f0) → in stock recovery `/vendor` resolves to this non-logical DT entry first (by-name/vendor does not exist on the super layout) instead of the logical recovery.fstab entry — a stock quirk; do not replicate in TWRP (TWRP never reads DT fstab).
- Logical-partition support is otherwise present in stock: `liblp.so` (`ReadMetadata`, `GetPartitionName`), libfs_mgr strings `Failed to resolve logical device path for:` / `Created logical partition`, `/dev/block/mapper/`.

## 4. Kernel cmdline hints, default.prop (item 4)

- No `/proc/cmdline` file saved in ramdisk (`proc/` empty dir); no `/sbin/recovery` anywhere (`sbin/` empty; `service recovery /system/bin/recovery`).
- `system/bin/recovery` reads `/proc/cmdline` only inside `fs_mgr_get_boot_config_from_kernel_cmdline` (fallback for `androidboot.<key>` when `ro.boot.<key>` absent; e.g. `androidboot.vbmeta.*`, `androidboot.veritymode`). Boot-config props referenced by recovery binary: `ro.boot.avb_version`, `ro.boot.bootdevice`, `ro.boot.bootreason`, `ro.boot.dynamic_partitions`, `ro.boot.product.hardware.sku`, `ro.boot.quiescent`, `ro.boot.vbmeta.avb_version`. No `ro.boot.mode`/`androidboot.mode` recovery marker; recovery mode is simply this ramdisk's init service.
- `default.prop -> prop.default` (symlink). Key values in `prop.default` (17565 B, 561 lines): `ro.adb.secure=1` (L7, L41), `ro.secure=1` (L8), `ro.debuggable=0` (L12), `persist.sys.usb.config=none` (L36), `ro.oem_unlock_supported=1` (L42), `ro.vndk.version=29` (L40), `ro.minui.pixel_format=RGBX_8888` (L55), `ro.build.fingerprint=…juniper_open…V441A_OPN_U_A5_201208:user/release-keys` (L61), `ro.sf.recovery_density=xxhdpi` (L333), `ro.frp.pst=/dev/block/bootdevice/by-name/frp` (L374), `ro.crypto.volume.filenames_mode=aes-256-cts` (L469), `ro.crypto.allow_encrypt_override=true` (L470), `ro.sf.lcd_density=480` (L525), `ro.boot.dynamic_partitions=true` (L324), `ro.treble.enabled=true` (L320), `ro.actionable_compatible_property.enabled=true` (L4), `ro.postinstall.fstab.prefix=/system` (L5).
- `RUS.prop.default` (2754 B) / `OPN.prop.default` (2896 B): CSC overlays selected by stock `system/bin/init` (`system/core/init/property_service.cpp` strings `/%s.prop.default`, `/product/csc/%s/build.prop`, `Failed to read buyer code file '/sys/class/vsm/oeminfo/buyer_code'`): `RUS` → `V441E_RUS_U_A5_201208` / `juniper_rus`, `ru-RU`, `Europe/Moscow`, `ro.csc.carrier=RUS`; `OPN` → `V441A_OPN_U_A5_201208` / `juniper_open`. Not used by rc files or the recovery binary; ignore for TWRP.
- Confirms plan §0: `ro.hardware=qcom` (init.rc import), `ro.minui.pixel_format=RGBX_8888` (= `TARGET_RECOVERY_PIXEL_FORMAT`), `ro.sf.recovery_density=xxhdpi`/density 480 (`TW_THEME := portrait_hdpi`), backlight write 200 (`TW_DEFAULT_BRIGHTNESS := 200`); `TW_MAX_BRIGHTNESS := 255` is not verifiable from the ramdisk.

## 5. Concrete corrections to the plan's rc / flags (item 6)

`init.recovery.qcom.rc` proposal (plan §2) vs stock:
1. `on init: write /sys/class/backlight/panel0-backlight/brightness 200` — **matches** stock L28-29.
2. `on fs: wait /dev/block/platform/soc/${ro.boot.bootdevice}; symlink … /dev/block/bootdevice` — **matches** stock L64-66.
3. `setprop sys.usb.controller 4e00000.dwc3` — **correct** (stock relies on `ro.boot.usbcontroller`, absent on juniper; DT has `ssusb@4e00000`/`dwc3@4e00000`). Stock's `a600000.ssusb` rule is dead code (not in DTB).
4. **Missing configfs gadget + functionfs + `sys.usb.configfs=1`**: plan only does `setprop sys.usb.config adb` on boot. Stock builds the gadget in `init.recovery.qcom.rc` `on init` (mkdir/mount /config, `/config/usb_gadget/g1`, idVendor 0x18d1, idProduct 0xd001, strings, functions/ffs.adb, os_desc MSFT100, `setprop sys.usb.configfs 1`), mounts functionfs in `init.rc` `on fs` (`/dev/usb-ffs/adb` uid=2000,gid=2000), and only writes UDC on `sys.usb.config=adb && sys.usb.ffs.ready=1 && sys.usb.configfs=1` (after `start adbd`). With `TW_EXCLUDE_DEFAULT_USB_INIT := true` TWRP supplies none of this by default → either add the stock gadget/ffs blocks (or an equivalent `init.recovery.usb.rc` import) to the device tree, or drop `TW_EXCLUDE_DEFAULT_USB_INIT`, and verify the TWRP `init.rc` still has the configfs/ffs triggers. Otherwise `sys.usb.controller` is set but nothing binds the UDC and adb will not enumerate.
5. `import /init.recovery.qcom_decrypt.rc` — TWRP-only (stock has no decrypt rc/FBE stack); keep only if twrp-common provides it and the qseecomd/keymaster/gatekeeper binaries + libs are in the recovery root (they are not in stock).
6. Do not copy stock's `ro.boot.usbconfigfs` / `ro.boot.recover_usb` rules (neither cmdline arg exists on juniper; the recover_usb sysfs path is absent from the DTB).

`twrp.flags` proposal (plan §2) vs stock:
- Add `logical` to `/system`, `/vendor`, `/product`, `/csc` (see §1) — required by TWRP's `TWPartitionManager::Process_Fstab` (`Is_Super`→`Prepare_Super_Volume`); without it TWRP treats `/dev/block/bootdevice/by-name/system` as a plain block device, which does not exist.
- `/sdcard1`: `mmcblk0p1` → `mmcblk1p1` (stock recovery.fstab L40); or use sysfs `/devices/platform/soc/4784000.sdhci/mmc_host*` (boot fstab). Keep device-confirm note.
- `/data`: keep `fileencryption=ice;wrappedkey` (boot fstab); stock recovery.fstab's `encryptable=footer` is wrong for TWRP.
- `/metadata`: stock is `wait,formattable,wrappedkey`; optionally add `formattable`.
- `/usb-otg`: stock has no block node; boot fstab uses `/devices/platform/soc/*.ssusb/*.dwc3/xhci-hcd.0.auto*` (dwc3@4e00000 present in 07.dtb). `sdg` guess remains open.
- `recovery.fstab` for `TARGET_RECOVERY_FSTAB`: copy stock recovery.fstab verbatim (it's the only fstab stock recovery reads, §3), not `/vendor/etc/fstab.qcom`; keep `logical`/`avb` flags. TWRP merges `twrp.flags` over it (twrp.flags overrides block device + adds `flags=`), so logical entries in recovery.fstab also give `Is_Super` even if twrp.flags omits it.
