# R3-05 — Vsmart Joy 4 (juniper): stock vendor.img blob catalogue + proprietary-files.txt draft

Host-only task (no phone / adb). Stock images in WSL `/root/stock/`; text trees `/mnt/e/wsl/stock/`.
Deliverables: this report, `agents_out/r3_05_proprietary-files.txt`, `agents_out/r3_05_vendor_inventory.txt`.

## TL;DR

- **Source**: `/root/stock/vendor.img`, 620,224,512 B, sha1 `dc0e5ddc08569cfc50d6c6a20f2af4bcb6e12f7a` (from
  `root/firmware/google_ota_673c346d.zip`, Vsmart Joy 4 A5 OTA). Stock Android 10 / API 29 / VNDK 29 /
  dynamic partitions; kernel 4.14.117-perf+.
- **Inventory** (`agents_out/r3_05_vendor_inventory.txt`): 3,739 entries = 3,499 files + 240 symlinks,
  774,078,577 B (738.22 MiB). Re-verified 1:1 against a fresh `debugfs rdump` of the current image:
  3739/3739 entries, 0 missing/extra, 0 size/sha1 mismatches.
- **Draft** (`agents_out/r3_05_proprietary-files.txt`): 3,329 active blob lines (734,307,894 B = 700.29 MiB),
  incl. 7 APK packages (`-vendor/app/...`) and 10 files carrying `;SYMLINK=` (182 links total);
  170 drop candidates (39,770,683 B = 37.93 MiB) kept commented out; 58 external-target symlinks and
  3 empty mount dirs listed as comments. Validated with extract_utils' own `File` parser: 3,329 entries,
  0 errors, 0 duplicate dsts, all sha1 40-hex; `sort-blobs-list.py` output is byte-identical.
- **Must-keep evidence**: ArcSoft camera stack (15 files, 88.60 MiB — `lib/hw/camera.trinket.so` NEEDs 7 of
  them); 37 kernel `.ko` (stock 4.14.117-perf+ ABI); 83 firmware files; 10 acdbdata; 9 camera configs;
  td4320 qdcm panel calibration; all 120 `lib{,64}/hw` HALs.
- **Traps**: 59 paths collide with `/system`, 201 with `/product`, and contents differ; no `system_ext`
  partition exists on this stock; the vndk-29 snapshot is on `/system`, not vendor; build.prop/default.prop/
  etc/group/passwd/fs_config/selinux are NOT shipped as blobs (device tree must carry them; §8).

## 1. Source, method, verification

| item | value |
|---|---|
| image | `/root/stock/vendor.img`, 620,224,512 B, sha1 `dc0e5ddc08569cfc50d6c6a20f2af4bcb6e12f7a` (re-checked with `sha1sum`) |
| OTA zip | `C:\Users\Ignat\Downloads\Experiment\vsmart\root\firmware\google_ota_673c346d.zip` = WSL `/mnt/c/Users/Ignat/Downloads/Experiment/vsmart/root/firmware/google_ota_673c346d.zip`, 1,757,644,891 B, 39 entries at zip root: `vendor.new.dat.br` 217,698,234 B, `vendor.transfer.list` 2,896 B, `vendor.patch.dat` 0, `dynamic_partitions_op_list` 825 B, plus `system/product/csc.new.dat.br`+`transfer.list`, `boot.img`, `firmware-update/*` |
| extraction | `debugfs -R "rdump / <dir>" vendor.img` (e2fsck clean) |
| inventory master | `agents_out/_r3_blobs/vendor_inventory.tsv` (3739 rows: type, size, sha1, vendor-relative path, link target) |
| verification | fresh second `rdump` compared against the TSV: 3739/3739 entries, 0 missing/extra, 0 size/sha1 mismatches |
| draft generator | `agents_out/_r3_blobs/gen_proprietary.py` (asserts counts; writes the draft, inventory, `gen_stats.json`) |
| draft validation | `agents_out/_r3_blobs/extract_utils_ref` (LineageOS tools/extract-utils, commit `44e3b073`, 2026-09-15): every non-comment line parsed with `File()` — 0 errors; 7 packages; 10 SYMLINK files / 182 targets; 0 dupes; hashes 40-hex; `sort-blobs-list.py` byte-exact idempotent |
| ELF scan | `/root/r3_blobs/elf_needed.json` — DT_NEEDED of all 2,954 ELFs; 604 distinct sonames; 170 not provided by vendor (platform/VNDK) |

Notes: the dead run's tree was re-verified against the current `/root/stock/vendor.img` (identical sha1; rdump diff
clean). At the end of this run WSL was restarted by the coordinator (disk pressure); afterwards sha1, fs_config and
group/passwd decode, and the extract_utils parser/sorter check were re-run fresh. Large scratch copies in
`/root/r3_blobs` (`vendor_tree`, `vendor_verify`, `vendor_work.img`, `vendor.img` copy) were deleted; only small
artefacts remain (TSV, `elf_needed.json`, verify texts, scripts).

## 2. Stock layout and build identity

Top level (`vendor.img` root): `app/ bin/ bt_firmware/ (empty) build.prop (7,786 B, 204 lines) default.prop (495 B)
dsp/ (empty) etc/ firmware/ firmware_mnt/ (empty) lib/ lib64/ manifest.xml (30,960 B) odm/ overlay/ radio/
rfs/ (57 symlinks, no files) ueventd.rc (21,287 B)` (+ `lost+found`, not counted).

`vendor/build.prop` identity (verified lines):
```
ro.vendor.build.fingerprint=vsmart/juniper_open/juniper:10/QKQ1.200603.001/V441A_OPN_U_A5_201208:user/release-keys
ro.vendor.build.id=QKQ1.200603.001
ro.vendor.build.version.incremental=V441A_OPN_U_A5_201208
ro.vendor.build.version.release=10    ro.vendor.build.version.sdk=29
ro.vendor.build.date=Tue Dec  8 17:46:57 +07 2020 (utc 1607424417)
ro.vendor.build.security_patch=2020-12-01    type=user    tags=release-keys
ro.product.vendor.brand=vsmart  device=juniper  manufacturer=vsmart  model=Joy 4  name=juniper_open
ro.product.first_api_level=29   ro.board.platform=trinket   ro.hardware.egl=adreno   ro.hardware.vulkan=adreno
ro.boot.dynamic_partitions=true
```
`vendor/default.prop`: `ro.vndk.version=29`, `ro.adb.secure=1`, `ro.oem_unlock_supported=1`,
`ro.zygote=zygote64_32`, `ro.bionic.arch=arm64`, `ro.bionic.cpu_variant=kryo300`, `ro.bionic.2nd_arch=arm`,
`ro.bionic.2nd_cpu_variant=cortex-a73`, `dalvik.vm.isa.*`, `ro.minui.pixel_format=RGBX_8888`.

## 3. Inventory

`agents_out/r3_05_vendor_inventory.txt`: 6 header lines + 3,739 rows, tab-separated
`type  size_bytes  sha1  path  symlink_target` (paths vendor-relative; `f` regular file, `l` symlink, sha1 `-` for
links). 3,499 files / 774,078,577 B (738.22 MiB) + 240 symlinks. No file path contains `; : |` or whitespace.

## 4. Classification of stock vendor.img

| area | files | links | bytes | MiB |
|---|---:|---:|---:|---:|
| lib | 2031 | 2 | 369,471,912 | 352.36 |
| lib64 | 503 | 2 | 243,179,104 | 231.91 |
| etc (root files) | 99 | 0 | 40,630,015 | 38.75 |
| bin | 138 | 174 | 23,640,688 | 22.55 |
| lib/modules | 41 | 0 | 22,284,902 | 21.25 |
| app | 21 | 2 | 14,404,723 | 13.74 |
| lib64/hw | 59 | 0 | 9,126,120 | 8.70 |
| lib/hw | 61 | 0 | 8,771,932 | 8.37 |
| bin/hw | 52 | 0 | 7,475,844 | 7.13 |
| lib64/egl | 7 | 0 | 5,451,944 | 5.20 |
| firmware | 84 | 3 | 4,709,097 | 4.49 |
| lib/rfsa | 15 | 0 | 4,213,536 | 4.02 |
| lib/egl | 7 | 0 | 3,923,536 | 3.74 |
| lib64/mediadrm | 2 | 0 | 3,581,472 | 3.42 |
| lib/mediadrm | 2 | 0 | 2,741,528 | 2.61 |
| etc/selinux | 12 | 0 | 2,100,320 | 2.00 |
| etc/acdbdata | 10 | 0 | 2,088,280 | 1.99 |
| etc/wifi | 11 | 0 | 1,697,722 | 1.62 |
| lib64/soundfx | 16 | 0 | 1,155,952 | 1.10 |
| lib/soundfx | 16 | 0 | 1,039,324 | 0.99 |
| lib/vndk | 2 | 0 | 352,980 | 0.34 |
| etc/camera | 57 | 0 | 346,493 | 0.33 |
| etc/cne | 29 | 0 | 332,031 | 0.32 |
| etc/init | 87 | 0 | 268,156 | 0.26 |
| etc/data | 2 | 0 | 201,066 | 0.19 |
| radio/qcril_database | 8 | 0 | 181,657 | 0.17 |
| lib64/mediacas | 1 | 0 | 101,072 | 0.10 |
| overlay | 7 | 0 | 100,966 | 0.10 |
| etc/hostapd | 3 | 0 | 91,346 | 0.09 |
| lib/mediacas | 1 | 0 | 90,144 | 0.09 |
| etc/sensors | 40 | 0 | 71,858 | 0.07 |
| root files (build.prop, default.prop, manifest.xml, ueventd.rc) | 4 | 0 | 60,528 | 0.06 |
| etc/vintf | 7 | 0 | 39,481 | 0.04 |
| etc/perf | 5 | 0 | 37,448 | 0.04 |
| etc/permissions | 38 | 0 | 35,738 | 0.03 |
| etc/audio | 1 | 0 | 31,380 | 0.03 |
| bin/qmi-framework-tests | 1 | 0 | 20,704 | 0.02 |
| etc/lm | 6 | 0 | 12,793 | 0.01 |
| odm | 8 | 0 | 9,934 | 0.01 |
| etc/ssg | 2 | 0 | 1,827 | <0.01 |
| etc/seccomp_policy | 2 | 0 | 1,788 | <0.01 |
| etc/configstore | 1 | 0 | 1,236 | <0.01 |
| rfs | 0 | 57 | 0 | 0.00 |
| **TOTAL** | **3499** | **240** | **774,078,577** | **738.22** |

**ELF class split** (magic scan of all files): bin — 151 ELF64, 22 ELF32, 18 non-ELF (shell scripts);
lib — 2,135 ELF32, 39 ELF64, 2 non-ELF; lib64 — 588 ELF64; app — 7 ELF64 (the .odex), 14 non-ELF; firmware —
6 ELF32 + 6 ELF64 + 72 non-ELF; etc/overlay/radio/odm non-ELF. **Total 2,954 ELFs** (2,157 ELF32, 797 ELF64).
The vendor is 32-bit-heavy: primary camera HAL is `lib/hw/camera.trinket.so` (32-bit) only.

`lib/hw` vs `lib64/hw` (61 vs 59): only in `lib/hw`: `drm@1.0-impl.so`, `soundtrigger@2.1-impl.so`,
`camera.trinket.so`; only in `lib64/hw`: `fpsensor_fingerprint.default.so`.

**Largest files**: `lib64/libril-qc-hal-qmi.so` 32,163,584; `lib64/libllvm-qcom.so` 31,546,720;
`lib64/libarcsoft_beautyshot.so` 23,531,520; `lib/libarcsoft_beautyshot.so` 23,236,564; `lib/libllvm-qcom.so`
23,218,736; `lib/libril-qc-hal-qmi.so` 20,310,724; `lib64/libril-qc-qmi-1.so` 16,715,040;
`lib64/libllvm-glnext.so` 14,690,960; `lib/libril-qc-qmi-1.so` 13,937,104;
`lib/modules/qca_cld3_wlan.ko` 12,913,158; `etc/awinic_cali.wav` 11,520,044.
**Notable large dirs**: lib 352 MiB, lib64 232 MiB, etc root 38.8 MiB (23 qdcm files ≈27 MiB + awinic_cali.wav
11.0 MiB), bin 22.6 MiB, lib/modules 21.3 MiB, app 13.7 MiB, lib{,64}/hw 17.1 MiB, egl 8.9 MiB.

## 5. ELF dependency notes (for the Android 16 check_elf gate)

`elf_needed.json`: 2,954 ELFs, 604 distinct DT_NEEDED sonames, 170 not present in vendor (platform/VNDK libs).
The draft carries no `;DISABLE_CHECKELF` yet — the first real extract run builds the Android.bp with
`check_elf_files` enabled (default `check_elf=True` in extract_utils) and will name any blob that needs
`;DISABLE_CHECKELF` (clears the check) or `;DISABLE_DEPS` (also stops deps generation).

Hard evidence for the ArcSoft stack (NOT drop candidates):
- `vendor/lib/hw/camera.trinket.so` (32-bit) NEEDs 7 ArcSoft libs: `libarcsoft_low_light_hdr`,
  `libarcsoft_low_light_shot`, `libarcsoft_singlecam_bokeh`, `libarcsoft_beautyshot`, `libarcsoft_hdr_detection`,
  `libarcsoft_high_dynamic_range`, `libarcsoft_dualcam_refocus_image`.
- `vendor/lib/libmmcamera_arcrtb_wrapper_lib.so` NEEDs `libarcsoft_dualcam_refocus_video.so`.
- Total ArcSoft: 15 blobs (8 in lib/, 7 in lib64/), 92,907,724 B = 88.60 MiB.

## 6. Draft `r3_05_proprietary-files.txt`

Format: LineageOS extract_utils — `vendor/<path>|sha1` (sha1 = stock vendor.img hash), `-vendor/app/<App>/<App>.apk`
package lines, `;SYMLINK=<link path>` args (emits `install_symlink` rules pointing at the listed blob).
Sections are `# comment` + `# -- N files, B bytes` + entries sorted by path; `sort-blobs-list.py` is a no-op on it.
DROP-CANDIDATES are the same lines prefixed with `#` (remove `#` to re-enable). A trailing commented block lists the
58 external-target symlinks and 3 empty mount dirs.

Active sections (3,329 files, 734,307,894 B = 700.29 MiB):

| section | files | bytes | MiB |
|---|---:|---:|---:|
| vintf (`etc/vintf/*`: manifest.xml, compatibility_matrix.xml, 5 fragments) | 7 | 39,481 | 0.04 |
| init (`etc/init/*` 86 + `ueventd.rc`) | 87 | 286,619 | 0.27 |
| firmware (`vendor/firmware/*`) | 83 | 4,702,447 | 4.48 |
| modules (`lib/modules`: 37 .ko + modules.alias + modules.dep) | 39 | 21,456,642 | 20.46 |
| hw (`lib/hw` 61 + `lib64/hw` 59) | 120 | 17,898,052 | 17.07 |
| egl (`lib{,64}/egl`) | 14 | 9,375,480 | 8.94 |
| soundfx (`lib{,64}/soundfx`) | 32 | 2,195,276 | 2.09 |
| rfsa_drm (`lib/rfsa` 15, `mediadrm` 2+2, `mediacas` 1+1, `lib/vndk` 2) | 23 | 11,080,732 | 10.57 |
| lib32 (`vendor/lib/**`) | 2,026 | 369,185,172 | 352.08 |
| lib64 (`vendor/lib64/**`) | 497 | 242,653,520 | 231.41 |
| bin_hw (`vendor/bin/hw`) | 51 | 7,463,668 | 7.12 |
| bin (`vendor/bin` non-hw) | 108 | 20,133,228 | 19.20 |
| apps (`-vendor/app/...`, 7 APKs) | 7 | 12,281,042 | 11.71 |
| etc_camera (camera_config.xml, cameraconfig.txt, csidtg_camera.xml + 5 sensors + csidtg chromatix) | 9 | 48,075 | 0.05 |
| etc_display (td4320 qdcm + etc/data/dsi_config.xml + wfdconfig.xml) | 3 | 147,023 | 0.14 |
| etc_permissions | 38 | 35,738 | 0.03 |
| etc_acdb | 10 | 2,088,280 | 1.99 |
| etc_sensors | 40 | 71,858 | 0.07 |
| etc_connect (wifi 7, cne 29, hostapd 3, gps/izat/lowi/flp/xtwifi/NFC/netmgr 15) | 54 | 679,460 | 0.65 |
| etc_audio (policy, audio_platform_info, mixer_paths_idp[_aw8825], wt_cust_audio, effects, awinic_cali.wav) | 19 | 11,915,587 | 11.36 |
| etc_media | 14 | 196,371 | 0.19 |
| etc_perf | 16 | 63,577 | 0.06 |
| etc_seccomp | 2 | 1,788 | <0.01 |
| etc_misc (apdr.conf, charger_fstab.qti, fstab.qcom, public.libraries.txt, ssg/*, system_properties.xml) | 7 | 16,221 | 0.02 |
| radio (`radio/qcril_database`) | 8 | 181,657 | 0.17 |
| odm (`odm/csc/{OPN,RUS}/build.prop`, `odm/etc/build.prop`, sku_nfc permissions, `manifest_nfc.xml`) | 8 | 9,934 | 0.01 |
| overlay (7 RRO APKs) | 7 | 100,966 | 0.10 |
| **TOTAL** | **3329** | **734,307,894** | **700.29** |

Apps: `CACertService`, `CneApp`, `ConnectionSecurityService`, `IWlanService`, `TimeService`,
`TrustZoneAccessService`, `pasrservice` (all `-vendor/app/<App>/<App>.apk`). Their A10 `oat/arm64/*.odex|vdex`
(14 files) are drop candidates D08.

VINTF detail: `etc/vintf/manifest.xml` 33,153 B (`<manifest target-level="4">`, 90 `<hal>` entries, fqnames),
`etc/vintf/compatibility_matrix.xml` 2,275 B (8 `<hal>` entries), 5 fragments in `etc/vintf/manifest/`
(atrace@1.0, cas@1.1, gnss@2.0-service-qti, drm@1.2 widevine, vendor.qti.gnss@3.0). The root `/vendor/manifest.xml`
(30,960 B, 91 `<hal>`, legacy pre-fragment) is D09. Target-level 4 / Android 10 needs reconciliation with the
crDroid 16 VINTF (R3-07..18).

## 7. DROP-CANDIDATES (commented out in the draft; 170 files, 39,770,683 B = 37.93 MiB)

| id | group | files | bytes | MiB | why / risk |
|---|---|---:|---:|---:|---|
| D01 | non-juniper qdcm panel calibrations | 22 | 27,583,400 | 26.31 | active panel = `dsi_td4320_tianma_vid_display` (R3-02 cmdline) → keep only `qdcm_calib_data_td4320_fdp_video_tianma.xml` (71,550 B). Low risk |
| D02 | chromatix for sensors not in `camera_config.xml` (incl. 2 `*_chromatix_bear.xml`) | 48 | 298,418 | 0.28 | juniper sensors: s5k2p6sq, gc2375h_jsl_depth, s5k3l6, gc8034_helitai, gc2375h_jsl_macro (+ csidtg_chromatix). Confirm with R3-09 |
| D03 | generic audio: mixer_paths_qrd/tasha/tashalite/tavil, sound_trigger_mixer_paths_{qrd,wcd9335,wcd9340}, audio_platform_info_{intcodec,qrd}, audio_tuning_mixer_tavil | 10 | 609,035 | 0.58 | `audio.primary.trinket.so` strings + snd-card names (`trinket-idp-snd-card`, `sm6150-idp-snd-card`) → juniper uses `mixer_paths_idp_aw8825.xml`, `mixer_paths_idp.xml`, `audio_platform_info.xml`, `wt_cust_audio.xml` (all kept) |
| D04 | FTM test configs (`ftm_test_config*`) | 3 | 95,610 | 0.09 | factory test only |
| D05 | wifi AoA CLDB tables (`aoa_cldb_falcon.bin`, `aoa_cldb_swl14.bin`) | 2 | 1,679,712 | 1.60 | 802.11az AoA tables |
| D06 | wigig 60 GHz (11ad) stack (5 bin, 5 lib+lib64 wigig, 2 ko, rc, 2 conf, wigig.ini, configstore/wigig.xml, 2 supptunnel/netperftuner libs…) | 23 | 3,511,275 | 3.35 | no 60 GHz radio on juniper; **verify with R3-wifi** before trusting the drop |
| D07 | QA / sample / keybox-provision binaries (KmInstallKeybox, StoreKeybox, ftm*, mm-*-test, qmi_simple_ril_test, qseecom_sample_client, soter-provision, …) | 27 | 1,680,796 | 1.60 | test tools |
| D08 | vendor app odex+vdex (oat/arm64) | 14 | 2,123,681 | 2.03 | A10 ART precompiled oat — must not ship on Android 16; APKs kept |
| D09 | `/vendor/manifest.xml` (legacy root manifest) | 1 | 30,960 | 0.03 | vintf reads `etc/vintf/manifest.xml` + fragments |
| D10 | build-provided: build.prop, default.prop, etc/{NOTICE.xml.gz, group, passwd, mkshrc, fs_config_files, fs_config_dirs} | 8 | 57,476 | 0.05 | never ship verbatim — device tree / build must provide them (§8) |
| D11 | vendor SELinux policy (etc/selinux/*: precompiled_sepolicy, *.cil, *_contexts, seapp, mac_permissions, plat_sepolicy_vers.txt …) | 12 | 2,100,320 | 2.00 | A10 precompiled policy is not loadable on crDroid 16; rebuild from source (R3-06) |

## 8. Files not shipped as blobs — the device tree must carry these

**build.prop / default.prop** — carry stock vendor props (processor-specific `vendor.prop` / `PRODUCT_VENDOR_PROPERTIES`):
the `ro.vendor.build.*` ids/fingerprint (§2), `ro.product.vendor.*` juniper/Joy 4, `ro.product.first_api_level=29`,
`ro.vndk.version=29`, `ro.boot.dynamic_partitions=true`, `ro.adb.secure=1`, `ro.zygote=zygote64_32`, adreno egl/vulkan,
`vendor.audio_*` / `vendor.audio.feature.*` flags (numerous in stock build.prop), `persist.sys.*` defaults.

**etc/group + etc/passwd** (149 B / 303 B; re-dumped fresh from vendor.img) — AIDs 2901-2907:
```
vendor_qti_diag 2901, vendor_qdss 2902, vendor_rfs 2903, vendor_rfs_shared 2904,
vendor_adpl_odl 2905, vendor_qrtr 2906, vendor_thermal 2907   (passwd shell /vendor/bin/sh)
```

**etc/fs_config_files** (1,264 B; format `<HHHHQ>` = total record len, mode, uid, gid, caps + NUL-terminated path,
padded; `fs_config_dirs` = 0 B). 25 records — 12 with `system/vendor/...` prefix, 12 with `vendor/...` prefix,
1 firmware_mnt. Decoded fresh (deduped vendor/ entries; all mode 0755 unless noted):
```
vendor/bin/cnd                                      1000:1000 caps 0x0000001000001400
vendor/bin/hw/android.hardware.bluetooth@1.0-service-qti       1002:1002 caps 0x0000001000001000
vendor/bin/hw/android.hardware.bluetooth@1.0-service-qti-lazy  1002:1002 caps 0x0000001000001000
vendor/bin/ims_rtp_daemon                           1001:1001 caps 0x0000000000000400
vendor/bin/imsdatadaemon                            1001:1001 caps 0x0000000000000400
vendor/bin/imsrcsd                                  1001:1001 caps 0x0000001800000400
vendor/bin/loc_launcher                             1021:1021 caps 0x00000000000000c0
vendor/bin/pd-mapper                                1000:1000 caps 0x0000000000000400
vendor/bin/pm-service                               1000:1000 caps 0x0000000000400400
vendor/bin/sensors.qti                              1000:1000 caps 0x0000000000000400
vendor/bin/slim_daemon                              1021:1021 caps 0x0000000000000400
vendor/bin/wcnss_filter                             1002:1002 caps 0x0000001000000000
vendor/bin/xtwifi-client                            1021:1021 caps 0x0000001800000400
vendor/firmware_mnt/image/*                         mode 0771  1000:1000 caps 0
```
**etc/public.libraries.txt** (170 B) lists 11 libs: libqti-perfd-client, libadsprpc, libcdsprpc, libsdsprpc,
libfastcvopt, liblistenjni, liblistensoundmodel2, libOpenCL, libnpu, libhta_hexagon_runtime (kept as blob).
**etc/mkshrc**, **etc/NOTICE.xml.gz** — build/device.mk provided. **etc/selinux/*** — rebuild (R3-06).

## 9. Symlinks (240 in stock)

- **182 modelled** as `;SYMLINK=` on 10 blob lines (all verified to resolve to the same file as stock):
  170 toybox applets on `bin/toybox_vendor`; egrep/fgrep on `bin/grep`; getevent/getprop on `bin/toolbox`;
  `lib{,64}/libEGL_adreno.so` and `lib{,64}/libq3dtools_adreno.so` → `lib{,64}/egl/…` (4);
  `etc/wifi/WCNSS_qcom_cfg.ini` and `etc/wifi/grippower.info` → `firmware/wlan/qca_cld/…` (2);
  `lib64/libvndfwk_detect_jni.qti.so` → `app/QDMA/lib/arm64/…` and `app/QDMA-UI/lib/arm64/…` (2; the QDMA APKs
  are absent from all stock partitions, the links dangle in stock too).
- **58 external-target links** (cannot be `;SYMLINK=` — the generated symlink always points at the listed blob) are
  listed in the draft's trailing block as `# SYMLINK <path> -> <target>`: 57 `rfs/**` links →
  `/mnt/vendor/persist/...`, `/data/vendor/tombstones/rfs/...`, `/vendor/firmware`, `/vendor/firmware_mnt`; and
  `firmware/wlan/qca_cld/wlan_mac.bin` → `/mnt/vendor/persist/wlan_mac.bin`. Recreate them in a postprocess fn /
  device.mk (`ln -s` or `PRODUCT_COPY_FILES`-style symlink package) if the RFS/wifi stack needs them.
- **Empty mount dirs** in stock: `bt_firmware/`, `dsp/`, `firmware_mnt/` → mkdir in device.mk/Android.mk.

## 10. Duplication with system/product; VNDK

- **No `system_ext` partition** in this stock (only vendor/system/product/csc images).
- Path collisions with vendor (same relative path on both partitions, **contents differ** in every sampled case):
  59 with `/system` — bin 6 (awk, dumpsys, grep, logwrapper, sh, toolbox), etc 8 (NOTICE.xml.gz,
  audio_effects.conf, fs_config_dirs, fs_config_files, mkshrc, public.libraries.txt,
  seccomp_policy/mediacodec.policy, vintf/manifest.xml), root 2 (build.prop, ueventd.rc), lib 25, lib64 18;
  201 with `/product` — lib 97, lib64 100, etc 3 (NOTICE.xml.gz, fs_config_dirs, fs_config_files), build.prop;
  4 paths collide with both. Samples (vendor sha1 vs system/product sha1): `lib64/libssc.so` c47e97ca… vs
  c8ffa5a7…; `bin/grep` 6c363b1a… vs 914da6cc…; `etc/audio_effects.conf` 957a5bfd… vs 7459ea98…;
  `lib64/android.hidl.base@1.0.so` f2fb6fdd… vs 2081f7d0…; `lib64/com.qualcomm.qti.ant@1.0.so` eb15f675… vs
  product d374b4de…; `lib64/vendor.display.color@1.0.so` ce25faf0… vs product 3c9d7e4c…. Duplicate sonames are
  expected for vendor-side VNDK/LL-NDK libs — extract_utils' lib_fixups/lib naming resolves the Android.bp modules;
  the vendor copies are the ones the vendor blobs NEED.
- **VNDK-29 snapshot is not in vendor**: `/system/lib{,64}/vndk-29` (216 files each) and `vndk-sp-29` (36 each) —
  those belong to the system image/platform; vendor carries only `lib/vndk/` = 2 stagefright libs
  (`libstagefright_foundation.so` 140,148 B, `libstagefright_omx.so` 212,832 B), kept in section rfsa_drm.

## 11. Regeneration recipe (crDroid 16 / LOS 23.2 tree, tools/extract-utils)

Prereqs on the build host: `debugfs` (e2fsprogs), python3; in-tree `tools/extract-utils` (contains `sdat2img.py`),
`prebuilts/build-tools/linux-x86/bin/brotli`, `prebuilts/extract-tools` (only needed for payload.bin / patchelf
fixups — not for this OTA). OTA zip in WSL: `/mnt/c/Users/Ignat/Downloads/Experiment/vsmart/root/firmware/google_ota_673c346d.zip`.

1. Device tree `device/vsmart/juniper/`:
   - `proprietary-files.txt` ← copy of `agents_out/r3_05_proprietary-files.txt`.
   - `extract-files.py` (chmod +x; note the shebang that sets PYTHONPATH to the tree's extract-utils):
     ```python
     #!/usr/bin/env -S PYTHONPATH=../../../tools/extract-utils python3
     from extract_utils.fixups_blob import blob_fixups_user_type
     from extract_utils.fixups_lib import lib_fixups, lib_fixups_user_type
     from extract_utils.main import ExtractUtils, ExtractUtilsModule

     namespace_imports = ['device/vsmart/juniper', 'vendor/vsmart/juniper']
     lib_fixups: lib_fixups_user_type = {**lib_fixups}
     blob_fixups: blob_fixups_user_type = {}

     module = ExtractUtilsModule('juniper', 'vsmart', blob_fixups=blob_fixups,
                                 lib_fixups=lib_fixups, namespace_imports=namespace_imports)

     if __name__ == '__main__':
         utils = ExtractUtils.device(module)
         utils.run()
     ```
     `ExtractUtilsModule` auto-adds `proprietary-files.txt` (skip_main_proprietary_file=False).
   - `setup-makefiles.py` (chmod +x), exactly the template one-liner:
     `#!./extract-files.py --regenerate_makefiles`
2. Run from the device dir inside the crDroid tree (android_root is derived from `tools/extract-utils`):
   ```
   cd device/vsmart/juniper
   ./extract-files.py /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/root/firmware/google_ota_673c346d.zip
   ./setup-makefiles.py            # == ./extract-files.py -m (makefiles only, no re-extract)
   ```
   Flow: zip → temp dump dir → for partition `vendor` (the only src partition in the list): `brotli -d
   vendor.new.dat.br` → `sdat2img.py vendor.transfer.list vendor.new.dat vendor.img` → `debugfs -R "rdump / <dump>/vendor"
   vendor.img` → copies the 3,329 listed blobs into `vendor/vsmart/juniper/` (checking sha1, and check_elf deps),
   then writes `vendor/vsmart/juniper/{Android.bp, Android.mk, juniper-vendor.mk, BoardConfigVendor.mk}`.
   The default temp dir holds the whole unzipped OTA (~1.7 GB) — use `--keep-dump` to keep it next to the zip
   (dump dir = zip path without `.zip`) and reuse it on the next run.
3. Faster repeat runs: pass a pre-seeded dump dir containing `vendor/` (e.g. a debugfs rdump tree); extraction is
   then skipped and only blobs/makefiles are processed:
   `./extract-files.py --keep-dump /root/juniper_dump`
4. Options that matter here: `-s <section>` (limit to a section, e.g. `-s etc_audio`), `-k` (kang: update hashes),
   `-r` (regenerate), `-m` (regenerate makefiles), `-n` (no cleanup), `--keep-dump`, `--allow-prohibited-files`
   (prohibited-file check only matches Megvii/SenseTime — none present).
5. **Kernel modules**: stay at `vendor/lib/modules/` — 37 `.ko` (33 `audio_*.ko`, `qca_cld3_wlan.ko` 12.9 MB,
   `mpq-adapter.ko`, `mpq-dmx-hw-plugin.ko`, `rdbg.ko`) + `modules.alias` + `modules.dep` = 39 entries
   (21,456,642 B). extract_utils auto-packages `.ko` under `lib/modules` as `prebuilt_lib` modules (`vendor_specific`,
   sub_dir `modules`); `modules.alias`/`modules.dep` are non-package files → generated copy rules. Stock init
   (`etc/init/hw/init.target.rc`, kept in the init section) loads them with modprobe/insmod; vermagic
   `4.14.117-perf+ SMP preempt mod_unload modversions aarch64` — Track A (stock ABI) requires keeping the stock
   kernel's MODVERSIONS CRC surface (R3-02).
6. Legacy alternative: the A30s reference tree (`refs/device_samsung_a30s`) still uses
   `extract-files.sh`/`setup-makefiles.sh` wrappers around the old shell extract-utils; crDroid 16 ships the Python
   `tools/extract-utils`, so use the extract-files.py pattern above. `sort-blobs-list.py` (in tools/extract-utils)
   keeps the blob list sorted.

## 12. Open items / risks

- `check_elf`: first real extract run on the crDroid tree will flag any blob whose DT_NEEDED cannot be resolved
  inside allowed partitions/VNDK; add `;DISABLE_CHECKELF` only to the flagged lines (A30s does this for camera HALs).
- VINTF target-level 4 vs Android 16 requirements (fqname, compatibility matrix) — R3-07..18.
- D06 wigig drop and D02 chromatix drop are evidence-based (no 60 GHz radio; 5 sensors in camera_config) but should be
  confirmed by R3-wifi / R3-09.
- D11 sepolicy must be rebuilt (R3-06); do not ship the A10 precompiled sepolicy.
- 32-bit camera HAL only (`lib/hw/camera.trinket.so`) → 32-bit ArcSoft libs and 32-bit camera provider deps must stay
  in `vendor/lib` (do not remove as "legacy 32-bit").
- Stock `/vendor/odm` files (radios `odm/csc/{OPN,RUS}/build.prop`, sku_nfc permissions, manifest_nfc.xml) are kept
  as vendor blobs (they live inside vendor.img; no separate odm partition image was extracted).

## 13. Artefact index

| path | content |
|---|---|
| `agents_out/r3_05_blobs.md` | this report |
| `agents_out/r3_05_proprietary-files.txt` | draft proprietary-files.txt (3,329 active + 170 commented drop candidates + 58 external symlinks + 3 empty dirs) |
| `agents_out/r3_05_vendor_inventory.txt` | full stock vendor inventory (3,739 entries, sha1, symlink targets) |
| `agents_out/_r3_blobs/vendor_inventory.tsv` | master TSV input of the generator |
| `agents_out/_r3_blobs/gen_proprietary.py`, `gen_stats.json` | generator + stats |
| `agents_out/_r3_blobs/analysis.txt` | stock-side category / ELF / ext census |
| `agents_out/_r3_blobs/extract_utils_ref/` | LineageOS tools/extract-utils reference clone (commit 44e3b073) |
| `/root/r3_blobs/elf_needed.json` | DT_NEEDED scan of all ELFs (WSL) |
