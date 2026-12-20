# Vsmart Joy 4 (juniper) — device-tree extraction summary

Extracted 2026-12-18 via temporary root daemon (read-only, no reboot). Raw files live in this directory (`props/`, `fstab/`, `partitions/`, `configs/`, `hardware/`).

## Identity
- Model Joy 4; brand vsmart; device `juniper`; product/name `juniper_rus`; flavor `juniper_rus-user`.
- SoC SM6125 trinket (QRD), arm64-v8a, 2nd arch cortex-a73; `ro.board.platform=trinket`.
- Android 10, API 29; build `QKQ1.200603.001` / `V441E_RUS_U_A5_201208`; fingerprint `vsmart/juniper_rus/juniper:10/QKQ1.200603.001/V441E_RUS_U_A5_201208:user/release-keys`; build date 2020-12-08; patch 2020-12-01; VNDK 29; first_api_level 29.
- Serial `BKG00129482`; cmdline serialno `1387a80d0013`.
- AVB 1.1, sha256, vbmeta size 9024, digest `9d4be4df658e9ddd4fc16ca6714f93a97bd20c4caf272a2dc0090cdd7394d2b8`, `invalidate_on_error=yes`; locked, green, verity enforcing, secureboot=yes; `ro.oem_unlock_supported=1`.
- A-only (no slots); `dynamic_partitions=true`; DT compatible `qcom,trinket-qrd`,`qcom,trinket`,`qcom,qrd`; msm-id 394,0; board-id 11,0; PMIC pm6125 + pmi632.

## Kernel / cmdline
- `Linux 4.14.117-perf+` clang 8.0.12 (vsm-build-svr09-pp), built 2020-12-08. `/proc/config.gz` -> `hardware/proc_config.gz`. No /proc/bootconfig.
- boot.img header (from local `root/firmware/boot.img`): ANDROID! v2, page 4096, kernel 11394799 @0x8000, ramdisk 809598 @0x01000000, tags 0x100, os 10.0.0/2020-12; cmdline `console=ttyMSM0,115200n8 androidboot.hardware=qcom ... loop.max_part=7 cgroup.memory=nokmem,nosocket buildvariant=user`.
- Panel cmdline `msm_drm.dsi_display0=dsi_td4320_tianma_vid_display:`; DTBO idx 0, dtb idx 7.

## Display / touch / hardware (for TWRP)
- DRM `card0` on `5e00000.qcom,mdss_mdp`; `card0-DSI-1` 1080x2340@60Hz, 165.27 MHz; panel `td4320_fdp_vi`; density 480 (override 432); cutout top 96px; Tianma TD4320 DSI video mode.
- `/sys/class/graphics/fb0` is only `vfb.0` 640x480 — real display is DRM/KMS (msm_drm). Backlight `/sys/class/backlight/panel0-backlight`, max 255.
- Touch: `synaptics_tcm_touch` on SPI `4a88000.spi` (spi2.0), `/dev/input/event3`, ABS X 0..1079, Y 0..2339, pressure 0..255, 10 slots; second node `touchpanel-input` event1 (keys only); gpio-keys event2; qpnp_pon event0 (power); headset jack event4, button jack event5.
- I2C: `0-0020 abov_sar`, `1-0027 sec-nfc`, `1-0034 aw882xx_smartpa`. LEDs: red/green/blue (PMI632 leds@d000), flash/torch, vibrator. Charger smb5 + qg. Storage UFS `4804000.ufshc` (sda..sdf), SD `4784000.sdhci` or `1da4000.ufshc_card`, USB `*.ssusb/*.dwc3` xhci-hcd.0.auto.

## Partition sizes (bytes) — board config
boot 67108864 (sde19, bootbak sde38); recovery 100663296 (sda11, separate partition); dtbo 25165824 (sde16, dtbobak sde35); super 4831838208 (sda14); vbmeta 65536 (sde15, bak sde34); vbmeta_system 65536 (sda13, bak sda15); misc 1048576 (sda3); metadata 16777216 (sda16); userdata 57181810688 (sda17, f2fs, fileencryption=ice,wrappedkey); cache 536870912 (sda12); persist 33554432 (sda2); modem 209715200 (sde4); oem 67108864 (sda6); oeminfo 1048576 (sda10); frp 524288 (sda5); devinfo 4096 (sde39); splash 34226176 (sde43); abl 1 MiB (sde8); xbl 3.5 MiB (sdb1); tz 4 MiB (sde2); keymaster 512 KiB (sde10); bluetooth 1 MiB (sde5); dsp 32 MiB (sde9); limits 4096 (sde44); keystore 512 KiB (sda4); log 64 MiB (sda7); vsm_reserve1 16 MiB (sda8); vsm_reserve2 4 MiB (sda9). Full list: `partitions/by_name_sizes.txt`.

## Dynamic partitions (super, LP metadata v10.0)
- Geometry @0x1000: metadata_max_size 65536, slot_count 2, logical_block_size 4096. Header @0x3000.
- Block device `super`: first_logical_sector 2048, alignment 524288, alignment_offset 425984, size 4831838208. Groups: `default` unlimited, `qti_dynamic_partitions` max 4827643904.
- Logical (attrs READONLY, group qti_dynamic_partitions, LINEAR):
  - system 1836347392, extents (2048,3561472,0x100000),(5410624,192,0xa51e8000),(6128448,24952,0xbb068000)
  - product 945614848, extent (3563520,1846904,0x6cc00000)
  - csc 367349760, extent (5410816,717480,0xa5200000)
  - vendor 620224512, extent (6160384,1211376,0xbc000000)
- Sum 3769536512 B; ~1 GiB free in super. Parser output: `partitions/super_lp_metadata.txt`, header `partitions/super_head_512k.bin`.
- Mounts: dm-4 /, dm-5 /product, dm-6 /vendor, dm-2 /csc (ro ext4), /metadata ext4 rw, /cache ext4 rw, /data f2fs rw, /mnt/vendor/persist ext4 rw, /vendor/firmware_mnt vfat ro, /vendor/dsp ext4 ro, /vendor/bt_firmware vfat ro.

## fstab
- Files found: `/vendor/etc/fstab.qcom` (5493 B, first-stage + main), `/vendor/etc/charger_fstab.qti` (652 B, persist only), `/system/etc/vold.fstab`. **No recovery.fstab** on device.
- fstab.qcom entries: system/product (ext4 ro, avb=vbmeta_system, logical, first_stage_mount), vendor (ext4 ro, avb, logical), csc (ext4 ro, logical), cache (ext4), metadata (ext4 wrappedkey first_stage_mount), userdata (f2fs fileencryption=ice,wrappedkey,reservedsize=128M,quota,checkpoint=fs), sdcard1 (vfat voldmanaged), modem/dsp/persist/bluetooth (ro), cache_wt, usbotg (vfat voldmanaged), misc (emmc), zram0 swap 1 GiB. Full copy: `fstab/fstab.qcom`.
- Init hw rc files (5): init.msm.usb.configfs.rc, init.qcom.factory.rc, init.qcom.rc, init.qcom.usb.rc, init.target.rc (in `fstab/init_hw/`).
- ueventd: `/ueventd.rc`, `/vendor/ueventd.rc`. VINTF: `/vendor/etc/vintf/manifest.xml` + 5 fragments, compatibility_matrix, `/odm/etc/vintf/manifest_nfc.xml`. No `/system_ext`.

## TWRP notes
- Separate recovery partition (sda11, 96 MiB) → TARGET_NO_RECOVERY=false; BOARD_RECOVERYIMAGE_PARTITION_SIZE 100663296; BOARD_BOOTIMAGE_PARTITION_SIZE 67108864; BOARD_DTBOIMG_PARTITION_SIZE 25165824; BOARD_SUPER_PARTITION_SIZE 4831838208.
- Dynamic partitions must be mapped from super; vbmeta_system covers system/product, vbmeta covers boot/vendor/dtbo. Flashing TWRP requires unlocked bootloader.
- FBE/FDE: keymaster 4.0 QTI HAL, gatekeeper 1.0 QTI; TW_INCLUDE_CRYPTO/TW_INCLUDE_FBE.
- Display DRM/SDE msm_drm (not fbdev); touch synaptics_tcm event3 (blacklist event1 touchpanel-input maybe); TW_MAX_BRIGHTNESS 255; backlight panel0-backlight.
- Backup first: boot, recovery, dtbo, vbmeta, vbmeta_system, modem, persist, misc, metadata, oeminfo, devinfo, frp, splash.
