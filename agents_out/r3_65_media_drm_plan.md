# R3-65 — Media + DRM bring-up plan for juniper (SM6125) on LineageOS 23 / crDroid 16

Status: READY (skeleton created first; sections 0-8 appended incrementally). Scope: host-only
plan — no phone/adb, no builds, no commits. All stock-side facts are re-verified against the
stock A5 tree and the B8 vendor image; LineageOS side against the cached lineage-23.2 trees.
Evidence tags `E-B8V` = fresh read-only `debugfs` listing of `/root/b8/img/vendor.img` done for
this report (commands in §8).

## 0. TL;DR / decisions

| # | area | decision | one-line reason |
|---|---|---|---|
| D1 | vendor blob base | **B8** (Android 11 / VOS 4.0 `V441A_OPN_U_B8_210521`) for all media/DRM/camera/display blobs; A5 stays on the phone | B8 vendor is the same HAL generation LineageOS 23.2 `sm6125-common` builds against and target-level 7 requires (`_r3_b8/b8_vintf.txt:30-92`, `r3_39_b8_ota.md:157-176`) |
| D2 | codecs | **keep QTI OMX (B8) + add QTI Codec2** (`vendor.qti.media.c2@1.0-service`, `libqcodec2.so`, `media_codecs_c2.xml`) | target-level 7 needs BOTH `media.omx@1.0` and `media.c2@1.0-2` (`_r3_display/aosp16/fcm.7.xml:413-443`) |
| D3 | DRM | **keep Widevine 1.3 (HIDL, B8)**, **replace clearkey/cas with AOSP-built** AIDL `drm-service.clearkey` + `cas@1.2-service` | fcm 7 needs HIDL drm 1.3-4 **and** AIDL drm 1 (`fcm.7.xml:215-236`); AOSP base_vendor builds cas 1.2 + clearkey plugins (`_r3_52/refs/aosp_base_vendor.mk:50-63,97-101`) |
| D4 | camera | **replace HIDL 2.4 provider with Lineage AIDL provider (32-bit)** + `camera.qcom` wrapper + B8 `camera.trinket.so` + ArcSoft | sm6125-common recipe (`_r3_camera/sm6125common_232_common.mk:44-47`, `_r3_camera/lineage_iface/Android.bp`) |
| D5 | display/GPU | **build** `hardware/qcom-caf/sm8150/display` HALs from source (composer 2.4, mapper 3/4, allocator, hwc/gralloc qcom) + **B8 vendor display libs** (libsdm-color…, vendor.display.color/postproc) + A5 td4320 qdcm | B8 display VINTF (composer 2.4, mapper 3.0/4.0, allocator 3.0/4.0, display.config 2.0) equals what the source HALs emit (`_r3_b8/b8_vintf.txt:66-70`, `_r3_display/crd_display/config_display-product.mk:2-24`) |
| D6 | VINTF | target-level **7** (inherited from sm6125-common `manifest.xml`), add `c2_manifest.xml`, vendor fragments from B8 (omx, widevine, display.config), built fragments (composer/mapper/allocator, AIDL clearkey, AIDL camera) | sm6125-common `BoardConfigCommon.mk:37-43`, `sm6125common_232_manifest.xml:1` |
| D7 | Widevine level | **L3 only** on unlocked bootloader; L1 not recoverable on a custom ROM | r3_15:160,232-235 |
| D8 | sepolicy | inherit `device/qcom/sepolicy_vndr/SEPolicy.mk` (B8 base) + sm6125-common vendor sepolicy + small juniper media/drm deltas | `sm6125common_232_BoardConfigCommon.mk:101-104` |

Order of work (implementation): 1) create juniper tree on top of sm6125-common (as planned in
`r3_41_crdroid_prep.md`); 2) pull B8 vendor image, run `extract-files.py` against it for the
keep-list §2; 3) add the build-time packages/fragments in §4; 4) build; 5) on-device checks §6.

## 1. Inputs and ground truth

| input | where | what it gives |
|---|---|---|
| stock A5 vendor (Android 10, API 29, VNDK 29, target-level 4) | `E:/wsl/stock/tree/vendor`, hash list `r3_05_proprietary-files.txt` | full file-level catalogue + sha1; OMX-only stack, drm 1.2 |
| stock B8 vendor image | WSL `/root/b8/img/vendor.img` (unpacked tree `/root/b8/tree{,_full}`; `E:/wsl/b8/tree/{product,system,system_ext}` has no vendor dir) | the vendor HAL generation to use; VINTF dump `_r3_b8/b8_vintf.txt`; selected etc files in `_r3_b8/b8_art/vendor_etc/` |
| B8 OTA metadata | `_r3_b8/b8_art/ota_info.txt` | post-build `vsmart/juniper_open/juniper:11/RKQ1.201105.002/V441A_OPN_U_B8_210521`, sdk 30, patch 2021-05-01 |
| B8 comparison verdict | `r3_39_b8_ota.md:155-176,256-270` | B8 is the port base; A5 kept on phone; do not flash B8 now |
| stock media/DRM evidence | `_r3_media/fresh/*` | A5 VINTF media/drm stanzas, props, codec XML summary, seccomp compatibility |
| sm6125-common lineage-23.2 | `_r3_camera/sm6125common_232_*`, `_r3_display/los_sm6125_common_mk_fresh.txt`, `_r3_52/refs/*` | LineageOS 23.2 recipe (packages, VINTF, blobs, props, sepolicy) |
| ginkgo (same SM6125) | `_r3_camera/ginkgo_232_*`, `_r3_refs/device_xiaomi_sm6125-common/*` | device-level inheritance pattern, vendor tree file list `_r3_52/refs/vendor_tree_files.txt` |
| AOSP 16 FCM + code | `_r3_display/aosp16/*` (fcm.6/7/8, HalManifest, CompatibilityMatrix), `_r3_52/refs/Codec2InfoBuilder.cpp`, `av_libstagefright_Android.bp` | exact matrix requirements and platform behaviour |
| camera | `_r3_camera/*` (camera config, camera.cpp, lineage_iface), `E:/wsl/stock/tree/vendor/etc/camera/camera_config.xml` | 5 modules IDs 0-4; wrapper mechanics; AIDL provider |
| crDroid 16 display fork | `_r3_display/crd_display/*`, `_r3_display/qcom_caf_common/*` | crDroid 16 uses `hardware/qcom-caf/sm8150/display` rev `16.0-caf-sm8150`; sm6150-family config |

Ground-truth facts that drive the design:

1. **Stock A5 is OMX-only, DRM 1.2** — `_r3_media/fresh/vintf_sections.txt:9-29,42-56`;
   `_r3_b8/a5_vintf.txt` (drm 1.2 clearkey/widevine/wfdhdcp, composer 2.3, allocator 2.0,
   mapper 2.1, cas 1.1).
2. **B8 vendor is DRM 1.3, CAS 1.2, composer 2.4, allocator 3.0+4.0, mapper 3.0+4.0,
   display.config 2.0, display.allocator/mapper 3.0+4.0, AIDL power/light/vibrator**, VINTF
   manifest v2.0 — `_r3_b8/b8_vintf.txt:30-92`. Still OMX-only: `android.hardware.media.omx 1.0`
   (`b8_vintf.txt:10`), no `media.c2` entry.
3. **B8 vendor image content (E-B8V)**: `bin/hw/` has `android.hardware.drm@1.3-service.{clearkey,widevine}`,
   `android.hardware.cas@1.2-service`, `android.hardware.graphics.composer@2.4-service`,
   `android.hardware.media.omx@1.0-service`, `android.hardware.memtrack@1.0-service`,
   `vendor.display.color@1.0-service`, `vendor.qti.hardware.display.allocator-service`,
   `vendor.qti.hardware.qseecom@1.0-service`; `lib/hw` + `lib64/hw` have `grappler/mapper@3.0,4.0-impl-qti-display`,
   `gralloc.trinket.so`, `hwcomposer.trinket.so`, `vulkan.adreno.so`, `camera.trinket.so` (32-bit
   only — no `lib64/hw/camera.trinket.so`); `lib64` has the Widevine libs (`libwvhidl.so` 2,541,856,
   `liboemcrypto.so` 119,160, `libtrustedapploader.so` 50,752) and both arch OMX libs
   (`libOmx*`, `libstagefrighthw.so`, `libmm-omxcore.so`, `libqomx_*`); `etc/` has
   `juniper_media_profiles.xml`, `media_codecs*.xml`, `media_profiles*.xml`, `qdcm_calib_data_*`
   (td4328/td4330, **no td4320**), `etc/data/dsi_config.xml`, `etc/camera/juniper_camera.xml` + 50+
   chromatix files; `lib/vndk` has `libstagefright_foundation.so`, `libstagefright_omx.so`.
4. **LineageOS 23.2 sm6125-common builds one HAL generation newer** — `common.mk:44-47` camera AIDL
   provider + `camera.qcom`; `:64-76` composer@2.4-service, allocator-service, mapper@3.0/4.0 impls,
   `gralloc.qcom`, `hwcomposer.qcom`; `:78-80` `android.hardware.drm-service.clearkey`;
   `:124-127` `media_codecs_c2.xml`, `media_codecs_performance_c2.xml`; `BoardConfigCommon.mk:37-43`
   c2_manifest + common manifest + qcom-caf compatibility matrices; `manifest.xml` target-level 7.
5. **Target-level 7 FCM requirements** (`_r3_display/aosp16/fcm.7.xml`): camera.provider HIDL
   2.4-7 or AIDL 1 (`:177-190`); cas 1.1-2 (`:191-198`); drm AIDL 1 `IDrmFactory` (`:215-222`) and
   HIDL 1.3-4 `ICryptoFactory`+`IDrmFactory` (`:223-236`); graphics allocator 2.0/3.0/4.0 or AIDL
   (`:266-283`), composer HIDL 2.1-4 or composer3 AIDL (`:285-300`), mapper 2.1/3.0/4.0 or AIDL
   (`:304-318`); media.c2 1.0-2 `IComponentStore` (`software|default<N>|vendor<N>_software`) and
   `IConfigurable` (`default`,`software`) (`:413-431`); media.omx 1.0 `IOmx`+`IOmxStore`
   (`:432-443`).
6. **AOSP 16 / Lineage 23.2 still ship OMX client + service and HIDL drm 1.0-1.4** —
   `_r3_52/refs/av_libstagefright_Android.bp:67,267,288,314,323`; `aosp_base_vendor.mk:91-96`
   (AOSP builds `android.hardware.media.omx@1.0-service` for shipping API <=33); `r3_15:130-144`.
7. **Codec2 option semantics** — `_r3_52/refs/Codec2InfoBuilder.cpp:405-430`: `debug.stagefright.ccodec`
   0..4, default 4; 1 = c2.android audio first, all other `.avc.decoder/.avc.encoder` ranked last;
   4 = all components at normal ranks; vendor XML parsed is `media_codecs_c2.xml` +
   `media_codecs_performance_c2.xml` from the vendor dir and `/apex/com.android.media.swcodec/etc`.

## 2. What stays stock (keep list) — with rationale and evidence

All "keep" blobs are taken from the **B8 vendor image** (`/root/b8/img/vendor.img`), not from the
A5 list in `r3_05_proprietary-files.txt`. The A5 list is used here only as a line-referenced
catalogue (it shows the same file families; A5 sha1 lines are NOT valid for B8 — extract-utils
will compute B8 sha1s on the first extraction).

### 2.1 Media — OMX (keep, B8)

| what | B8 evidence (E-B8V) | A5 catalogue lines |
|---|---|---|
| `vendor/bin/hw/android.hardware.media.omx@1.0-service` (9,792 B) + `etc/init/android.hardware.media.omx@1.0-service.rc` | bin/hw listing; rc `_r3_b8/b8_art/vendor_etc/init/android.hardware.media.omx@1.0-service.rc` (`service vendor.media.omx`, user `mediacodec`, group `camera drmrpc mediadrm audio`) | `r3_05:3008`, `r3_05:51` |
| OMX IL libs 32-bit: `libOmxCore`, `libOmxVdec/Venc`, `libOmxSwVdec/SwVencMpeg4`, `libOmxVideoDSMode`, audio Omx (`Aac,Alac,AlacSw,Amr,AmrEnc,Amrwbplus,Ape,ApeSw,Dsd,Evrc,EvrcEnc,G711,G711Enc,Qcelp13,Qcelp13Enc,Wma`), `libmm-omxcore`, `libqomx_core/jpegdec/jpegenc/jpegenc_pipe`, `libstagefrighthw` | E-B8V `/lib` listing (same names as A5; 32-bit set 25 files) | `r3_05:509-532`, `r3_05:524` (`libOmxMux_proprietary`), `r3_05:1992` (`libmm-omxcore`), `r3_05:2217-2220` (`libqomx_*`), `r3_05:2320` (`libstagefrighthw`) |
| OMX IL libs 64-bit: `libOmxAacDec..libOmxVenc` (21), `libstagefrighthw.so` | E-B8V `/lib64` listing | `r3_05:2538-2558`, `r3_05:2833` |
| software OMX / stagefright soft libs: `libstagefright_softomx.so`, `libstagefright_softomx_plugin.so`, `libstagefright_soft_{aac,amr,avc,flac,hevc,mpeg4,mpeg2,mp3,opus,vorbis,vpx,...}.so`, `libstagefright_amrnb_common.so`, `libstagefright_enc_common.so`, `libstagefright_sw_*.so` (B8 has `libswvdec.so` 64) | E-B8V `/lib` (`libswvdec.so` 64-bit per `/lib64` listing) | `r3_05:2293-2319`, `r3_05:2831-2832` |
| `vendor/lib/vndk/{libstagefright_foundation.so,libstagefright_omx.so}` (and check `/lib64/vndk` at extraction) | E-B8V `/lib/vndk` | `r3_05:450-451` |
| `libC2D2.so`, `libc2d30_bltlib.so`, `libc2dcolorconvert.so` (B8: `libC2D2`, `libc2d30_bltlib` present in `/lib` and `/lib64`) | E-B8V `/lib`/`/lib64` | `r3_05:499,596-597,2529,2599-2600` |
| codec XMLs: `vendor/etc/media_codecs.xml`, `media_codecs_vendor.xml`, `media_codecs_google_{audio,video,video_le,telephony}.xml`, `media_codecs_google_c2{,_audio,_video}.xml`, `media_codecs_performance.xml` | E-B8V `/etc` | `r3_05:3369-3379` |
| `vendor/etc/media_profiles.xml`, `media_profiles_vendor.xml`, `juniper_media_profiles.xml` (B8 new; A5 `media_profiles.xml` == `media_profiles_V1_0.xml`) | E-B8V `/etc` | `r3_05:3380-3382`; `_r3_media/fresh/media_codecs_summary.txt:169-172` |
| `vendor/etc/seccomp_policy/mediacodec.policy` (B8 still has it — E-B8V `/etc/seccomp_policy`) | E-B8V | `r3_05:3410` |
| `ro.media.xml_variant.*`? none in B8; `media.settings.xml=/vendor/etc/media_profiles_vendor.xml` (sm6125-common system.prop:36) | | |

Why keep OMX: (a) FCM 7 requires `media.omx@1.0` anyway (`fcm.7.xml:432-443`); (b) all hardware
video decode/encode on trinket today runs through these blobs and the QTI OMX IL
(`_r3_media/fresh/media_codecs_summary.txt:1-56` shows `OMX.qcom.video.(encoder|decoder).*`
avc/hevc/vp8/vp9/mpeg2 + `.secure` variants); (c) AOSP 16/Lineage 23.2 still ships the client and
can build the service (`r3_15:130-133`, `aosp_base_vendor.mk:89-96`). Keep the B8 service binary
(not the AOSP one) for the first build: same-build libstagefrighthw <-> libOmxCore pairing.

### 2.2 Media — Codec2 (add, from ginkgo / sm6125-common recipe)

Not stock on juniper (A5 or B8); comes from the sm6125-common proprietary list (source: Redmi
Note 12 Pro 4G `OS1.0.10.0.THGMIXM`, `_r3_camera/sm6125common_232_proprietary-files.txt:463-468`):

| file | sha1 (sm6125-common list) |
|---|---|
| `vendor/bin/hw/vendor.qti.media.c2@1.0-service` | `83c2effb6f76cb095bae840d95a2026014d92fe9` |
| `vendor/etc/init/vendor.qti.media.c2@1.0-service.rc` | `11209316ba8aae64b689217bc13b0804f6620678` |
| `vendor/etc/seccomp_policy/codec2.vendor.base.policy` | `05b0779b5da2ea640984d46a46a796edeaab5fab` |
| `vendor/etc/seccomp_policy/codec2.vendor.ext.policy` | `6a9a9eb3261048f02805261568097410e1a23b2d` |
| `vendor/lib/libqcodec2.so` (32-bit only — no lib64 in the ginkgo vendor tree, `_r3_52/refs/vendor_tree_files.txt:282`) | `01b1f94e7d17c5616635141ff7bc5e3f304b48f0` |

These blobs live in TheMuppets `vendor/xiaomi/sm6125-common` (extracted by `extract-files.py`
from `LineageOS/android_device_xiaomi_sm6125-common` list). For juniper, either inherit
`vendor/xiaomi/sm6125-common` (same as ginkgo does) or copy these 5 lines + the vendor graphics
prebuilts into `vendor/vsmart/juniper`. The device-tree `media_codecs_c2.xml` /
`media_codecs_performance_c2.xml` (`c2.qti.avc|hevc|vp8|vp9.decoder[.secure]`, `c2.qti.avc|hevc|hevc.cq|heic|vp8.encoder`,
aliases to `OMX.qcom.*`, 12 codecs total — `_r3_52/refs/dt_media_media_codecs_c2.xml`) are built
by `media/Android.bp` prebuilt_etc (`vendor: true`, `_r3_52/refs/dt_media_Android.bp`).

Note the ginkgo vendor tree has **no OMX libs** (`_r3_52/refs/vendor_tree_files.txt` has no
libOmx/libstagefrighthw): ginkgo is a C2-only device. Juniper keeps its own B8 OMX set, so juniper
is a **dual OMX + C2** device (the safest combination, and what the FCM wants).

### 2.3 DRM / Widevine / TEE (keep, B8)

| what | B8 evidence (E-B8V) | A5 catalogue |
|---|---|---|
| `vendor/bin/hw/android.hardware.drm@1.3-service.widevine` (16,016 B) + `etc/init/android.hardware.drm@1.3-service.widevine.rc` + `etc/vintf/manifest/manifest_android.hardware.drm@1.3-service.widevine.xml` | bin/hw; `_r3_b8/b8_art/vendor_etc/init/android.hardware.drm@1.3-service.widevine.rc`; `.../vintf/manifest/manifest_android.hardware.drm@1.3-service.widevine.xml` | `r3_05:3000`, `r3_05:44`, `r3_05:27` (A5 1.2 equivalents) |
| `vendor/lib64/libwvhidl.so` (2,541,856), `vendor/lib64/liboemcrypto.so` (119,160), `vendor/lib64/libtrustedapploader.so` (50,752), `vendor/lib64/libdrmfs.so`, `vendor/lib64/libdrmtime.so`, `vendor/lib64/libtzdrmgenprov.so` | E-B8V `/lib64` sizes | A5 has 32-bit `libwvhidl` only (`r3_05:2364`), `liboemcrypto` `r3_05:2187,2729`, `libwvdrmengine` `r3_05:434,454`, `libdrmfs/time/utils` `r3_05:2627-2630` |
| Widevine TA firmware: `vendor/firmware/widevine.b00..b07`, `widevine.mdt` | B8 vendor has them? — re-extract from B8 vendor.img (same TA family; must be the B8 set, not A5 — TEE blobs are paired with B8 tz.mbn) | `r3_05:198-206` |
| TEE/QSEECom stack: `vendor/bin/qseecomd` + `etc/init/qseecomd.rc`, `vendor/bin/hw/vendor.qti.hardware.qseecom@1.0-service` + rc, `vendor/lib(64)/hw/vendor.qti.hardware.qseecom@1.0-impl.so`, `libQSEEComAPI.so`, `vendor.qti.hardware.qseecom@1.0.so`, `libGPreqcancel*.so`, `libSecureUILib.so`, `libStDrvInt.so`, `libcpion.so`, `libops.so`, `libqisl.so`, `librpmb.so`, `libsecureui*.so`, `libssd.so`, `vendor.qti.hardware.qteeconnector@1.0-service` + impl | E-B8V bin/hw + lib/hw + lib64/hw; rc `.../qseecomd.rc` (`wait /dev/qseecom` is B8-new) | `r3_05:3119` (qseecomd), `r3_05:3027` (qseecom service), `r3_05:505-506,2534-2535` (libGPreqcancel), `r3_05:537,2563` (libSecureUILib), `r3_05:3026` (qteeconnector) |
| A5 wfdhdcp/HiFi: `android.hardware.drm@1.1-service.wfdhdcp` + rc, `wfdhdcphalservice`, `hdcp1prov`, `hdcp2p2prov`, `libhdcp1prov`, `libhdcp2p2prov`, `libhdcpsrm`, `libmm-hdcpmgr`, `libwfdhdcpcp`, `libwfdhdcpservice_proprietary`, `libwfdmodulehdcpsession` | B8: `etc/init/android.hardware.drm@1.1-service.wfdhdcp.rc` exists; optional — keep only if Wi-Fi Display HDCP wanted | `r3_05:3071-3072`, `3119/3142`, `1953-1955`, `1991`, `2343-2348` |

Widevine service details (B8 rc, from `b8_art/vendor_etc/init/android.hardware.drm@1.3-service.widevine.rc`):
- `service vendor.drm-widevine-hal-1-3 /vendor/bin/hw/android.hardware.drm@1.3-service.widevine`
  registering HIDL `1.0/1.1/1.2/1.3 :: ICryptoFactory + IDrmFactory` instance `widevine`,
  `class hal`, `user media`, `group media mediadrm drmrpc system`, `ioprio rt 4`.
- starts `vendor.move_data_sh /system/bin/move_widevine_data.sh` when `init.svc.mediadrm=running`.
  That script is absent from stock system (`r3_15:190-191`) — harmless (oneshot, disabled). Drop
  the two `on property`/`move_data_sh` stanzas in the juniper copy if the build complains about the
  missing binary; the `mkdir /data/vendor/mediadrm 0770 media mediadrm` is still useful to keep.
- Widevine service is **64-bit** in B8 (lib64 libwvhidl/oemcrypto/trustedapploader; no 32-bit
  libwvhidl in B8 `/lib`, E-B8V) — matches sm6125-common's ginkgo widevine 1.3 blob set
  (`sm6125common_232_proprietary-files.txt:236-243`, all `lib64`).

### 2.4 Camera (keep, B8) — all ArcSoft + chromatix + configs

| what | B8 evidence (E-B8V) | A5 catalogue |
|---|---|---|
| `vendor/lib/hw/camera.trinket.so` (1,255,640 B, **32-bit only**) | /lib/hw | `r3_05:284` |
| `vendor/lib/hw/android.hardware.camera.provider@2.4-impl.so`, `vendor/lib64/hw/…`, `vendor/lib(64)/android.hardware.camera.provider@2.4-{external,legacy}.so` (only needed if the HIDL provider is kept as fallback) | /lib/hw, /lib64/hw | `r3_05:263,324,464-465,2494-2495` |
| ArcSoft 32-bit 8 libs: `libarcsoft_beautyshot, _dualcam_refocus_image, _dualcam_refocus_video, _hdr_detection, _high_dynamic_range, _low_light_hdr, _low_light_shot, _singlecam_bokeh` | /lib | `r3_05:574-581` |
| ArcSoft 64-bit 7 libs: same minus `dualcam_refocus_video` | /lib64 | `r3_05:2579-2585` |
| camera configs: `vendor/etc/camera/camera_config.xml`, `cameraconfig.txt`, `csidtg_camera.xml`, `csidtg_chromatix.xml`, `gc2375h_jsl_depth_chromatix.xml`, `gc2375h_jsl_macro_chromatix.xml`, `gc8034_helitai_chromatix.xml`, `s5k2p6sq_chromatix.xml`, `s5k3l6_chromatix.xml` (+ B8's `juniper_camera.xml`, `imx214/…` generic chromatix files) | /etc/camera (`juniper_camera.xml` + 50+ generic files in B8) | `r3_05:3169-3177` |
| `libmm-qcamera.so` (in A5; check B8 `/lib` at extraction), `libqomx_jpeg*` (2.1), `libqomx_core.so`; `libcamera_scene.so` is a ginkgo blob (`sm6125common_232_proprietary-files.txt:31`), NOT in A5 juniper — check whether B8 has it | /lib, /lib64 | `r3_05:1993` (libmm-qcamera), `r3_05:2217-2220` (libqomx) |
| camera feature permissions XMLs (`android.hardware.camera.{flash-autofocus,front,full,raw}.xml`) | A5/B8 vendor/etc/permissions | `r3_05:3188-3191` |
| `libc2d30_bltlib` etc. (2.1) | | |

### 2.6 Files NOT extracted (duplicate/conflict with platform builds — see §3)

Do **not** put these B8 vendor files into juniper's proprietary-files.txt; Soong would see two
modules with the same name/path (AOSP `base_vendor.mk` installs them for
`PRODUCT_SHIPPING_API_LEVEL <= 33`, and ginkgo sets `PRODUCT_SHIPPING_API_LEVEL := 28`,
`ginkgo_232_device.mk:78`, juniper will be 29):

- `vendor/bin/hw/android.hardware.media.omx@1.0-service` + `etc/init/android.hardware.media.omx@1.0-service.rc`
  (AOSP-built, `aosp_base_vendor.mk:89-96`; its own vintf fragment declares `media.omx@1.0`)
  — fallback: set `TARGET_SUPPORTS_OMX_SERVICE := false` in BoardConfig and ship the B8 binary+rc.
- `vendor/bin/hw/android.hardware.cas@1.2-service` + `etc/init/android.hardware.cas@1.2-service.rc`
  (AOSP-built, `aosp_base_vendor.mk:97-101`) — fallback: `TARGET_REQUIRES_HIDL_CAS_HAL := false`.
- `vendor/lib(64)/mediacas/libclearkeycasplugin.so` (AOSP-built `libclearkeycasplugin`, `aosp_base_vendor.mk:60`).
- `vendor/lib(64)/mediadrm/libdrmclearkeyplugin.so` (AOSP-built `libdrmclearkeyplugin`, `aosp_base_vendor.mk:66`).
- `vendor/bin/hw/android.hardware.drm@1.3-service.clearkey` + rc + clearkey fragment
  (replaced by AIDL `android.hardware.drm-service.clearkey`, sm6125-common `common.mk:78-80`).
- `vendor/etc/vintf/manifest.xml` and `compatibility_matrix.xml` from B8 (the device tree authors
  its own `manifest.xml`; see §4.4).

## 3. What is replaced by LineageOS/AOSP builds (replace list)

| stock B8 blob(s) | replaced by (built) | package / source | evidence |
|---|---|---|---|
| `android.hardware.camera.provider@2.4-service` (HIDL 2.4, 5,952 B) + rc + `android.hardware.camera.provider@2.4-impl.so` (32+64) + `android.hardware.camera.provider@2.4-{legacy,external}.so` | **AIDL camera provider** `android.hardware.camera.provider-service_32.lineage` (instance `internal/0`) + 32-bit `camera.qcom` wrapper | `sm6125-common/common.mk:44-47`; `_r3_camera/lineage_iface/Android.bp` (`compile_multilib: "32"`, vintf `ICameraProvider/internal/0`, rc `user cameraserver`); `_r3_camera/sm6125common_232_camera_Android.bp` (`camera.qcom`, `compile_multilib: "32"`) | fcm 7 accepts AIDL 1 with instance regex `[^/]+/[0-9]+` (`fcm.7.xml:177-190`); `service.cpp:40` |
| `android.hardware.graphics.composer@2.4-service` (155,880 B) | built `android.hardware.graphics.composer@2.4-service` + `hwcomposer.qcom` | `hardware/qcom-caf/sm8150/display` (crDroid fork rev `16.0-caf-sm8150`, `r3_26_crdroid16_build.md:294`); `sm6125common_232_common.mk:64-76`; `crd_display/sdm_libs_hwc2_Android.bp` | built fragment `android.hardware.graphics.composer-qti-display.xml` (`sdm_libs_hwc2_Android.bp` tail) declares composer 2.4 + `vendor.display.config 2.0` |
| `vendor.qti.hardware.display.allocator-service` (34,432 B) + fragment | built `vendor.qti.hardware.display.allocator-service` | `sm6125common_232_common.mk:66`; `crd_display/gralloc_Android.bp:214` | fragment `vendor.qti.hardware.display.allocator-service.xml` (allocator 3.0+4.0 hwbinder, `vendor.qti.hardware.display.allocator` 3.0+4.0) |
| `lib(64)/hw/android.hardware.graphics.mapper@3.0/4.0-impl-qti-display.so` | built `android.hardware.graphics.mapper@3.0-impl-qti-display`, `@4.0-impl-qti-display` | `sm6125common_232_common.mk:70-72`; `crd_display/gralloc_Android.bp:137-205` | fragment mapper 3.0+4.0 passthrough 32+64 |
| `lib(64)/hw/hwcomposer.trinket.so`, `gralloc.trinket.so`, `libgralloc.qti.so`, `libsdmcore.so`, `libsdmutils.so`, `libqdutils.so`, `libqdMetaData.so`, `libgralloccore/utils.so`, `vendor.qti.hardware.display.mapper@3.0/4.0.so` | built `hwcomposer.qcom`, `gralloc.qcom`, `libgralloccore`, `libgrallocutils`, `libsdmcore`, `libsdmutils`, `libqdutils`, `libqdMetaData`, display.config libs, mapper@3.0/4.0 | `sm6125common_232_common.mk:64-76`; `crd_display/config_display-product.mk:2-24` (`vendor.display.config@1.0..2.0.vendor`, `vendor.qti.hardware.display.mapper@3.0`, `@4.0.vendor`, `libdisplayconfig*.vendor`, `libqdMetaData.vendor`) | sm6125-common proprietary list carries **no** libsdmcore/qdutils/gralloc lines (`_r3_camera/sm6125common_232_proprietary-files.txt`) |
| `android.hardware.drm@1.3-service.clearkey` (166,648 B) + fragment + `lib/mediadrm/libdrmclearkeyplugin.so` | built AIDL **`android.hardware.drm-service.clearkey`** | `sm6125common_232_common.mk:78-80` | fcm 7 AIDL drm 1 `IDrmFactory` (`fcm.7.xml:215-222`) |
| `android.hardware.cas@1.2-service` + `lib(64)/mediacas/libclearkeycasplugin.so` | AOSP-built `android.hardware.cas@1.2-service` + `com.android.hardware.cas` + `libclearkeycasplugin` + `libdrmclearkeyplugin` | `aosp_base_vendor.mk:50-66,97-101` (auto when `PRODUCT_SHIPPING_API_LEVEL <= 33`) | fcm 7 cas 1.1-2 (`fcm.7.xml:191-198`) |
| `android.hardware.media.omx@1.0-service` (stock 9,792 B) | AOSP-built omx service (see §2.6) | `aosp_base_vendor.mk:89-96` | fcm 7 media.omx 1.0 (`fcm.7.xml:432-443`) |
| `android.hardware.drm@1.1-service.wfdhdcp` + wfdhdcp blobs (optional) | **drop** (Wi-Fi Display HDCP; not required by FCM, not needed on phone) | — | fcm 7 has no wfdhdcp requirement |
| B8 `lib/mediadrm/libwvdrmengine.so` | B8 does not ship it (1.3 widevine = `libwvhidl` only) — nothing to carry | — | E-B8V `/lib/mediadrm` = only `libdrmclearkeyplugin.so` |

Keep-vs-replace rule of thumb for the juniper tree: **anything AOSP 16/Lineage 23.2 has source for
and builds for `PRODUCT_SHIPPING_API_LEVEL <= 33` comes from the build; the rest comes from B8
vendor blobs.** Exception: the Widevine 1.3 HIDL service (proprietary) and the OMX IL/HAL libs
(proprietary `libstagefrighthw`/`libOmx*` — the AOSP service is only the generic host).


Closed-source pieces that sm6125-common keeps as vendor blobs
(`_r3_camera/sm6125common_232_proprietary-files.txt:159-187,339-361`), taken from B8:

| group | files (B8 /lib64 unless noted) | A5 catalogue |
|---|---|---|
| SDM closed libs | `libsdm-color.so`, `libsdm-colormgr-algo.so`, `libsdm-diag.so`, `libsdm-disp-vndapis.so`, `libsdmextension.so`, `libhdr_tm.so`, `libdisplayqos.so`, `libqseed3.so`, `libtinyxml2_1.so` | `r3_05:1918,1958,2223,2262-2269,2332`; 64-bit twins `r3_05:2624,2661,2761,2800-2807` |
| GPU user | `libgsl.so`, `libadreno_utils.so`, `libadreno_app_profiles.so`, `libgpu_tonemapper.so` (B8 check), `vendor/lib(64)/egl/*` (EGL/GLES Adreno drivers 14 files), `vendor/lib(64)/hw/vulkan.adreno.so`, GPU firmware `vendor/firmware/a610_zap.*`, `a630_gmu.bin`, `a630_sqe.fw`, `a640_gmu.bin` | `r3_05:376-394`, `314/373` (vulkan.trinket), `143-151` (fw) |
| display postproc | `vendor/bin/hw/vendor.display.color@1.0-service` + rc, `vendor/lib64/vendor.display.color@1.0..1.5.so`, `vendor.display.postproc@1.0.so`, `ppd` (optional) | `r3_05:3020`, `92`, `2865-2868`, `2373-2376` |
| qdcm / panel config | **A5** `vendor/etc/qdcm_calib_data_td4320_fdp_video_tianma.xml` (B8 /etc has td4328/td4330 and many others but **not** td4320 — E-B8V) — carry this one file from A5; `vendor/etc/data/dsi_config.xml`, `vendor/etc/wfdconfig.xml` (B8 has both) | `r3_05:3180-3184` |
| vendor.display.config libs | built from source by qcom-caf display (vendor.display.config@1.x/2.0) — see §3 | `r3_05:2373-2376` are color, not config |
| interfaces | `vendor/qti/hardware/display/mapper`/`allocator` built from source (§3) | |

Note: `libsdmcore.so`, `libsdmutils.so`, `libqdutils.so`, `libqdMetaData.so`, `libgralloccore.so`,
`libgrallocutils.so`, `libdisplaydebug.so`, `libqservice.so`, `libgralloc.qcom.so`,
`hwcomposer.qcom.so`, `gralloc.qcom.so` are **built from source** by `hardware/qcom-caf/sm8150/display`
(sm6125-common proprietary list does NOT carry them — confirmed:
`_r3_camera/sm6125common_232_proprietary-files.txt` has no libsdmcore/libsdmutils/libqdutils/
libqdMetaData/libgralloc lines). B8's copies of `libgralloc.qti.so`, `libsdmcore.so`, etc. are
therefore not extracted for juniper unless the build errors show a missing symbol (fallback only).

## 4. Device tree fragments

Snippet files live in `agents_out/_r3_65/`:
`device_juniper_media_drm.mk`, `BoardConfig_juniper_media_drm.mk`,
`proprietary-files_juniper_media_drm.txt`, `vendor_prop_media_drm.prop`,
`sepolicy_juniper_media_drm.te`, `init_rc_deltas.txt`.

### 4.1 device.mk / BoardConfig.mk / common.mk

Assumed juniper tree layout (consistent with `r3_41_crdroid_prep.md`): `device/vsmart/juniper`
inherits `device/xiaomi/sm6125-common` (ginkgo pattern, `ginkgo_232_device.mk:9`,
`ginkgo_232_device.mk:78` `PRODUCT_SHIPPING_API_LEVEL := 28` — juniper sets **29**). If the juniper
tree is standalone instead, copy the four blocks from `sm6125common_232_common.mk` directly.

a) `device/vsmart/juniper/device.mk` — after the sm6125-common inherit, include:
```makefile
$(call inherit-product, device/xiaomi/sm6125-common/common.mk)   # if inherited
include device/vsmart/juniper/media_drm.mk                       # content = _r3_65/device_juniper_media_drm.mk
PRODUCT_SHIPPING_API_LEVEL := 29
```
The fragment adds (packages; exact list in `_r3_65/device_juniper_media_drm.mk`):
`android.hardware.drm-service.clearkey`, `android.hardware.camera.provider-service_32.lineage`,
`camera.qcom`, `media_codecs_c2.xml`, `media_codecs_performance_c2.xml`,
`android.hardware.graphics.composer@2.4-service`, `vendor.qti.hardware.memtrack-service`,
`vendor.qti.hardware.display.allocator-service`,
`android.hardware.graphics.mapper@3.0-impl-qti-display`,
`android.hardware.graphics.mapper@4.0-impl-qti-display`, `gralloc.qcom`, `hwcomposer.qcom`.
These are the sm6125-common packages (`sm6125common_232_common.mk:44-47,64-80,124-127`) — if
inherited they are already present; duplicates are harmless in `PRODUCT_PACKAGES`.

b) `device/vsmart/juniper/BoardConfig.mk` — see `_r3_65/BoardConfig_juniper_media_drm.mk`:
`DEVICE_MATRIX_FILE += hardware/qcom-caf/common/compatibility_matrix.xml`;
`DEVICE_MANIFEST_FILE += hardware/qcom-caf/sm8150/media/conf_files/sm6150/c2_manifest.xml` and
`device/vsmart/juniper/manifest.xml`;
`DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE += hardware/qcom-caf/common/vendor_framework_compatibility_matrix.xml hardware/xiaomi/vintf/xiaomi_framework_compatibility_matrix.xml`
(`sm6125common_232_BoardConfigCommon.mk:37-43`); `PRODUCT_SHIPPING_API_LEVEL := 29`;
`TARGET_BOARD_PLATFORM := trinket` + `BOARD_USES_QCOM_HARDWARE := true` (mapped to
`QCOM_HARDWARE_VARIANT := sm8150` by `hardware/qcom-caf/common/BoardConfigQcom.mk`,
`_r3_display/qcom_caf_common/BoardConfigQcom.mk`, `_r3_display/qcom_boards.mk:27`); the display
`TARGET_USES_*` flags from `crd_display/config_display-board.mk` (verbatim in the snippet);
sepolicy include `device/qcom/sepolicy_vndr/SEPolicy.mk` (`BoardConfigCommon.mk:101-104`).

c) Inherit/product setup already assumed by sm6125-common: `TARGET_KERNEL_SOURCE/ CONFIG`
(sm6125 kernel; B8 needs the 4.14.190 kernel per `r3_39:189-194` — kernel choice is outside this
report), `TARGET_SYSTEM_PROP`/`TARGET_VENDOR_PROP`/`TARGET_PRODUCT_PROP`/`TARGET_ODM_PROP`
(`sm6125common_232_BoardConfigCommon.mk:85-89`), `TARGET_FS_CONFIG_GEN` (`config.fs`,
`BoardConfigCommon.mk:32`).

d) Vendor blobs repo: juniper needs `vendor/vsmart/juniper` (its own extraction from the **B8**
vendor image) with `BoardConfigVendor.mk`; optionally also inherit
`vendor/xiaomi/sm6125-common` for the shared prebuilts (ginkgo vendor tree = 631 entries,
`_r3_52/refs/vendor_tree_files.txt`) — if inherited, **override** the paths in §2.6 (drop the
duplicates listed there from the juniper list; the sm6125-common tree does not have OMX/CAS
blobs, so those are juniper-only).

### 4.2 proprietary-files.txt additions (+ qcom/lineage flags)

Full fragment: `_r3_65/proprietary-files_juniper_media_drm.txt`. Rules that differ from the
A5-derived `r3_05_proprietary-files.txt`:

- **Source = B8 vendor image** (`/root/b8/img/vendor.img`). The A5 sha1 list (`r3_05`) is not
  reusable: B8's files differ (e.g. new `juniper_media_profiles.xml`, `juniper_camera.xml`,
  `libwvhidl.so` moved to `/lib64`, drm 1.3, mapper 3.0/4.0 impls, `qseecomd.rc` now
  `wait /dev/qseecom`). No `;DISABLE_CHECKELF` flags are predicted; add them only if
  `extract-files.py` ELF-dep checks fail on a blob (mostly B8 blobs were built for A11 VNDK
  30 and will reference some libs the A16 tree no longer has).
- One **[A5]** line kept on purpose: `vendor/etc/qdcm_calib_data_td4320_fdp_video_tianma.xml|7bcd04d68764f0aeca726724e64ea77bb0caa53e`
  (`r3_05:3182`) — the panel calibration for juniper's TD4320 FHD+ Tianma panel; B8 `/etc` ships
  td4328/td4330 and many other panels but **not** td4320 (E-B8V).
- The 5 Codec2 lines from sm6125-common (`_r3_camera/sm6125common_232_proprietary-files.txt:463-468`)
  are already hashed and can be copied verbatim.
- Everything in §2.6 is **excluded** (AOSP-built modules would collide).
- The `-vendor/app/...` (negated APK) and symlink syntax from r3_05 stays valid; the EGL symlinks
  in §2.5 of the snippet use `;SYMLINK=` like `r3_05:377-394`.

### 4.3 init rc / scripts

Detailed list in `_r3_65/init_rc_deltas.txt`. Summary:

- Extract B8 `vendor/etc/init` as part of the normal vendor blobs: `hw/init.qcom.rc`,
  `hw/init.target.rc`, `qseecomd.rc` (B8 adds `wait /dev/qseecom` before starting
  `vendor.qseecomd` — `_r3_b8/b8_art/vendor_etc/init/qseecomd.rc`), widevine 1.3 rc,
  `vendor.qti.media.c2@1.0-service.rc` (from sm6125-common blobs), `vendor.display.color@1.0-service.rc`.
- **Not** extracted (built modules ship their own rc / vintf): omx@1.0-service, cas@1.2-service,
  drm@1.3-service.clearkey, composer@2.4-service, allocator-service, camera.provider@2.4-service.
- B8 widevine rc contains two stanzas referencing `/system/bin/move_widevine_data.sh` which does
  not exist on stock system (`r3_15:190-191`; `_r3_b8/b8_art/vendor_etc/init/android.hardware.drm@1.3-service.widevine.rc`).
  Keep the `mkdir /data/vendor/mediadrm 0770 media mediadrm` `on property` trigger; drop the
  `start vendor.move_data_sh` + service block (edited file in snippet init_rc_deltas.txt C).
- B8 `vendor/etc/ueventd.rc` (or the dt `ueventd.rc` merged into vendor) carries the device node
  permissions for `/dev/video*`, `/dev/qseecom`, `/dev/qce`, `/dev/kgsl-3d0`, `/dev/ion`,
  `/dev/msm_vidc_*`, `/dev/adsprpc-smd` (lines 39-43, 132, 136-137, 159, 162, 189-192 of
  `_r3_b8/b8_art/vendor_etc/ueventd.rc`). For the AOSP-built omx service the rc in the AOSP
  module starts `service vendor.media.omx ... user mediacodec group camera drmrpc mediadrm audio`
  (same as B8's and A5's rc, `_r3_media/vendor/init/android.hardware.media.omx@1.0-service.rc`).

### 4.4 VINTF (manifest + compatibility matrix + target-level)

**Target-level 7.** `sm6125-common/manifest.xml` is `<manifest version="2.0" type="device"
target-level="7">` (`sm6125common_232_manifest.xml:1`). Juniper needs its own
`device/vsmart/juniper/manifest.xml` modeled on it, at target-level 7; do **not** reuse the
sm6125-common file as-is: it declares the Xiaomi vendor's HALs (audio 7.0, sensors 2.0, AIDL
power/light, etc.) which do not all match juniper B8 (audio 6.0, HIDL light 2.0? — B8 juniper has
AIDL light; see `_r3_b8/b8_vintf.txt:30-92`). The media/drm/camera/display part of the juniper
manifest is **empty** — every HAL in this report arrives as a VINTF fragment from a module or a
blob, which is how sm6125-common itself works (`sm6125common_232_manifest.xml` has no media, drm,
graphics, camera entries; its `BoardConfigCommon.mk:38` adds `c2_manifest.xml`).

Assembled vendor manifest sources for media/DRM/camera/display:

| HAL (FCM 7 requirement, `fcm.7.xml`) | provider | fragment |
|---|---|---|
| `android.hardware.media.c2` 1.0 `IComponentStore/default` (`:413-420`) | `vendor.qti.media.c2@1.0-service` | `hardware/qcom-caf/sm8150/media/conf_files/sm6150/c2_manifest.xml` (`_r3_52/refs/qcom_media_c2_manifest_sm6150.xml`: hidl, version 1.0, instance `default`) |
| `android.hardware.media.c2` 1.0-2 `IComponentStore/software` + `IConfigurable/{default,software}` (`:422-431`) | platform `com.android.media.swcodec` APEX (`/apex/.../bin/mediaswcodec`, `prepare`d by `mediaswcodec.rc`, gitiles `frameworks/av/apex/mediaswcodec.rc`) | APEX manifest (platform, no device action) |
| `android.hardware.media.omx` 1.0 `IOmx`+`IOmxStore/default` (`:432-443`) | AOSP-built `android.hardware.media.omx@1.0-service` (its vintf fragment) — or B8 `vendor/etc/vintf/manifest.xml` entry if the stock-B8-binary fallback is taken | built module |
| `android.hardware.drm` HIDL 1.3-4 `ICryptoFactory`+`IDrmFactory` (`:223-236`) | B8 `android.hardware.drm@1.3-service.widevine` | `vendor/etc/vintf/manifest/manifest_android.hardware.drm@1.3-service.widevine.xml` (B8; `@1.3::.../widevine`, `_r3_b8/b8_art/vendor_etc/vintf/manifest/`) |
| `android.hardware.drm` AIDL 1 `IDrmFactory` (`:215-222`) | built `android.hardware.drm-service.clearkey` | built module fragment |
| `android.hardware.cas` HIDL 1.1-2 (`:191-198`) | AOSP-built `android.hardware.cas@1.2-service` | built module fragment (same as B8 `android.hardware.cas@1.2-service.xml`, `_r3_b8/b8_art/vendor_etc/vintf/manifest/`) |
| `android.hardware.camera.provider` AIDL 1 `ICameraProvider/[^/]+/[0-9]+` (`:177-190`) | `android.hardware.camera.provider-service_32.lineage` | `android.hardware.camera.provider-service.lineage.xml` → `<fqname>ICameraProvider/internal/0</fqname>` (`_r3_camera/lineage_iface/android.hardware.camera.provider-service.lineage.xml`) |
| graphics composer 2.1-4 + AIDL composer3 (`:285-302`) | built composer@2.4-service | `android.hardware.graphics.composer-qti-display.xml` (composer 2.4 + `vendor.display.config` 2.0; built module `required`, `crd_display/sdm_libs_hwc2_Android.bp`; identical to B8's `_r3_b8/.../android.hardware.graphics.composer-qti-display.xml`) |
| graphics mapper 2.1/3.0/4.0 (`:304-318`) | built mapper@3.0/4.0 impls | `android.hardware.graphics.mapper-impl-qti-display.xml` (mapper 3.0+4.0 and `vendor.qti.hardware.display.mapper` 3.0+4.0, passthrough 32+64; `crd_display/gralloc_android.hardware.graphics.mapper-impl-qti-display.xml`) |
| graphics allocator 2.0/3.0/4.0 (`:266-283`) | built allocator-service | `vendor.qti.hardware.display.allocator-service.xml` (allocator 3.0+4.0 hwbinder + `vendor.qti.hardware.display.allocator` 3.0+4.0; `crd_display/gralloc_vendor.qti.hardware.display.allocator-service.xml`) |

Fragments NOT to carry: B8 `vendor/etc/vintf/manifest/manifest_android.hardware.drm@1.3-service.clearkey.xml`,
`android.hardware.cas@1.2-service.xml` (AOSP-built equivalent declares it), wfdhdcp (dropped),
B8 `vendor/etc/vintf/manifest.xml` and `compatibility_matrix.xml` (authored by the device tree:
`manifest.xml` = juniper's; the device matrix = `hardware/qcom-caf/common/compatibility_matrix.xml`).

Compatibility matrices / framework matrix (from `sm6125common_232_BoardConfigCommon.mk:37-43`):
```makefile
DEVICE_MATRIX_FILE += hardware/qcom-caf/common/compatibility_matrix.xml
DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE += \
    hardware/qcom-caf/common/vendor_framework_compatibility_matrix.xml \
    hardware/xiaomi/vintf/xiaomi_framework_compatibility_matrix.xml
```
`hardware/xiaomi` is a separate repo (`_r3_52/refs/dt_lineage.dependencies`: android_hardware_xiaomi
→ hardware/xiaomi, android_kernel_xiaomi_sm6125 → kernel/xiaomi/sm6125).

Level rationale: at target-level 4/5 the A16 framework matrix treats fragments > level as optional
(`r3_15:145-148`), so a lower level is a valid *escape hatch* if the level-7 assembly fails on
non-media HALs; but the sm6125-common base is already level 7 and the media/DRM/graphics entries
above are exactly what level 7 asks for. Warning: if level 7 is kept, every level-7 requirement
(camera, cas, drm HIDL+AIDL, c2, omx, composer, mapper, allocator) must be present —
`checkvintf` fails the build otherwise.

### 4.5 SELinux (vendor sepolicy policy + file_contexts + genfs)

Snippet: `_r3_65/sepolicy_juniper_media_drm.te`.

- Base: `include device/qcom/sepolicy_vndr/SEPolicy.mk`
  (`sm6125common_232_BoardConfigCommon.mk:101-104`) — the QCOM policy defines the domains for
  `hal_omx`, `hal_drm`/`hal_drm_widevine`, `hal_cas`, `hal_graphics_composer`,
  `hal_graphics_allocator`, `hal_camera_default`, `qseecomd`, `mediacodec` and labels
  `/dev/video*`, `/dev/ion`, `/dev/qseecom`, `/dev/kgsl-3d0`, `/dev/msm_vidc_*` for trinket.
- Device policy: copy the relevant sm6125-common vendor files
  (`_r3_refs/device_xiaomi_sm6125-common/sepolicy/vendor/`):
  `hal_camera_default.te` (domain grants quoted in the snippet, incl. `vendor_sysfs_kgsl`,
  `camera_persist_file`, `vendor_xdsp_device`, `public_adsprpcd_file`), `gpuservice.te`, `tee.te`,
  `app.te`, `domain.te`, `system_app.te`, `system_server.te`, `untrusted_app.te`,
  `vendor_init.te`, `uevent.te`, `file_contexts`, `genfs_contexts`, `property_contexts`,
  `hwservice_contexts`, `property.te`, `file.te`, `device.te`, `hwservice.te`, `kernel.te`.
- **Check before reuse**: sm6125-common `file_contexts` / `genfs_contexts` mdss entries use
  ginkgo's DT names (`5e00000.qcom,mdss_mdp`, `soc:qcom,dsi-display`,
  `_r3_refs/.../sepolicy/vendor/genfs_contexts:1-3`, `file_contexts:9-10`); juniper's trinket
  mdss node may differ — verify on the juniper DTB and adjust.
- New juniper-specific items: label the AIDL camera provider exec
  `/vendor/bin/hw/android\.hardware\.camera\.provider-service_32\.lineage` as
  `hal_camera_default_exec`; label `/dev/qce` (B8 new, `ueventd.rc:137`) if the QCOM B8 policy
  doesn't; Codec2 service domain only if the blobs' rc uses a non-standard domain.
- Do **not** carry B8 `vendor/etc/selinux/precompiled_sepolicy*`, `vendor_sepolicy.cil`,
  `vendor_service_contexts` — sepolicy is compiled from source by the Lineage build
  (`plat_sepolicy_vers` 30.0 on B8 vs Lineage 23's platform policy; `r3_39:180-187`).

### 4.6 props (vendor.prop / system.prop / product.prop)

Snippet: `_r3_65/vendor_prop_media_drm.prop`. Minimal deltas vs. stock B8 (`b8_art/vendor_etc/build.prop`)
and sm6125-common (`sm6125common_232_{vendor,system,product}.prop`):

| prop | value | where | why |
|---|---|---|---|
| `drm.service.enabled` | `true` | vendor.prop (B8 build.prop:58; sm6125-common vendor.prop:162) | start mediadrm |
| `debug.stagefright.ccodec` | `1` first bring-up → `4` after C2 validation | vendor.prop (B8 build.prop:197; A16 default 4, `Codec2InfoBuilder.cpp:430`) | 1 keeps OMX avc/hevc first while c2.qti is ranked last; 4 gives c2.qti normal ranks (`:405-429`) |
| `debug.stagefright.omx_default_rank` / `.sw-audio` | `0` / `1` | vendor.prop (B8 build.prop:196; A5 r3_15:192) | OMX rank |
| `debug.stagefright.c2inputsurface` | `-1` | vendor.prop (sm6125-common vendor.prop:188) | C2 input surface handling, ginkgo recipe |
| `audio.deep_buffer.media` | `true` | vendor.prop (B8 build.prop:72) | audio/media buffer path |
| `media.settings.xml` | `/vendor/etc/media_profiles_vendor.xml` | **system.prop** (sm6125-common system.prop:36) | media profiles: B8 vendor has `media_profiles_vendor.xml` + `juniper_media_profiles.xml`; `media_profiles.xml` also present |
| `media.aac_51_output_enabled`, `media.stagefright.enable-*`, `media.stagefright.thumbnail.prefer_hw_codecs`, `ro.media.recorder-max-base-layer-fps` | as sm6125-common | system.prop (`sm6125common_232_system.prop:34-47`) | standard media props |
| display/SF props | as `_r3_65/vendor_prop_media_drm.prop` | vendor.prop (sm6125-common vendor.prop:138-212; crDroid display-product.mk trinket branch) | trinket = no WCG/HDR (`ro.surface_flinger.has_wide_color_display=false`, `has_HDR_display=false`, `use_color_management=false`) |
| `ro.surface_flinger.protected_contents` | `true` | vendor.prop (crDroid display-product.mk) | secure video / DRM surfaces |
| `ro.vendor.qti.va_odm.support`? | — | — | not media; skip |

Notes: keep B8's `vendor/default.prop` values that the props partition needs (`ro.vndk.version`
is ignored on A16; `ro.zygote=zygote64_32` must be kept via product/board config, see
`r3_04_stock_inventory.md` §5). Check `ro.build.product` value: the camera wrapper branches on
`ro.build.product == "laurel_sprout"` only (`camera.cpp:47`) — juniper is not, so no change.

### 4.7 camera (ArcSoft + QTI camera HAL/provider)

Stock juniper facts (`E:/wsl/stock/tree/vendor/etc/camera/camera_config.xml`, 5 modules):
ID 0 `s5k2p6sq` BACK (+ gt9769 VCM + pmic), 1 `gc2375h_jsl_depth` BACK_AUX, 2 `s5k3l6` FRONT,
3 `gc8034_helitai` BACK_AUX, 4 `gc2375h_jsl_macro` BACK_AUX; 9 config/chromatix files listed
`r3_05:3166-3177`. B8 `/etc/camera` adds `juniper_camera.xml` plus 50+ generic chromatix files
(E-B8V); B8 retains `camera.trinket.so` (1,255,640 B, 32-bit only) and the same ArcSoft set
(8× lib32, 7× lib64; E-B8V).

Build recipe (sm6125-common, lineage-23.2):
- Provider: `android.hardware.camera.provider-service_32.lineage` — AIDL
  `ICameraProvider/internal/0` (`_r3_camera/lineage_iface/Android.bp`,
  `service.cpp:40-43`, `android.hardware.camera.provider-service_32.lineage.rc`:
  `user cameraserver`, `group audio camera input drmrpc usb`, `capabilities SYS_NICE`).
  **32-bit only** (`compile_multilib: "32"`) because the vendor camera HAL is 32-bit
  (`vendor/lib/hw/camera.trinket.so`, no lib64/hw twin). This is the binding constraint for the
  whole camera stack — do not switch to the 64-bit variant.
- HAL wrapper: `camera.qcom` (`cc_library_shared`, `relative_install_path: "hw"`,
  `compile_multilib: "32"`, `sm6125common_232_camera_Android.bp`) built from
  `device/xiaomi/sm6125-common/camera/camera.cpp`: constructor `dlopen("/vendor/lib/hw/camera.trinket.so")`,
  `dlsym(handle, "HMI")`, copies `camera_module HMI = *HMI_qcom`, swaps `methods.open`.
- **ginkgo-specific hack in camera.cpp** (`sm6125common_232_camera_camera.cpp:25-35,47-68`):
  - branch `ro.build.product == "laurel_sprout"`: struct-shift workaround;
  - else: `HMI.get_camera_info = get_camera_info` which for `camera_id == 61` rewrites
    `ANDROID_LOGICAL_MULTI_CAMERA_PHYSICAL_IDS` to `"0\0" "20\0"` (ginkgo registers 4-byte
    logical ids; a 5-byte buffer). Juniper IDs are 0..4 and there is no logical camera id 61
    — the hack is a **no-op for juniper but harmless**. Recommendation: fork `camera.cpp` into
    `device/vsmart/juniper/camera` with the `camera_id == 61` and laurel_sprout blocks removed
    (keeps the wrapper a pure pass-through; avoids the out-of-bounds static-info update if some
    future juniper config ever exposes id 61). Not required for first boot.
- Blobs: §2.4/§3 of `_r3_65/proprietary-files_juniper_media_drm.txt` (B8 `camera.trinket.so` +
  ArcSoft + configs + camera permissions). Keep B8 `libqomx_jpeg*` (in the OMX group) — the QTI
  camera HAL uses the JPEG OMX encoder via `libqomx_jpegenc`.
- Drop: `android.hardware.camera.provider@2.4-service` + its rc + the
  `android.hardware.camera.provider@2.4-{impl,legacy,external}.so` (AIDL provider replaces them;
  `fcm.7.xml:177-190` accepts the AIDL form). Keep the rc line in mind: the stock rc names
  instance `legacy/0`; the Lineage rc names `internal/0` — frameworks/av 16's camera service
  enumerates any `ICameraProvider` instance, so internal/0 is fine (ginkgo uses it).
- Camera service permissions / feature XMLs (`android.hardware.camera.{flash-autofocus,front,full,raw}.xml`)
  stay as in stock (permissions lines in the snippet).
- Risk: `camera.qcom` (`HMI` `dlsym`) expects the B8 `camera.trinket.so` to export `HMI`
  (checked on A5 camera blob in earlier rounds; re-verify with `nm -D` on B8 blob at extraction).

### 4.8 display/GPU userspace (graphics composer, gralloc, allocator, sde, vulkan)

- **Built from source** (crDroid 16: `hardware/qcom-caf/sm8150/display` rev `16.0-caf-sm8150`,
  `r3_26_crdroid16_build.md:294`; lineage-23.2 equivalent `lineage-23.2-caf-sm8150`):
  `android.hardware.graphics.composer@2.4-service`, `hwcomposer.qcom` (HWC2 session wrapper,
  `crd_display/sdm_libs_hwc2_Android.bp`), `gralloc.qcom`, `libgralloccore`, `libgrallocutils`,
  `android.hardware.graphics.mapper@3.0-impl-qti-display`, `@4.0-impl-qti-display`,
  `vendor.qti.hardware.display.allocator-service`, `libsdmcore`/`libsdmutils`/`libqdutils`/
  `libqdMetaData`/`libdisplayconfig*`/`vendor.display.config@1.x..2.0`.
  Packages: `sm6125common_232_common.mk:64-76`; full list `crd_display/config_display-product.mk:2-24`
  (`libqdMetaData.vendor`, `libdisplayconfig.vendor`, `libdisplayconfig.qti.vendor`,
  `vendor.display.config@1.0..2.0.vendor`, `vendor.qti.hardware.display.mapper@3.0`,
  `@4.0.vendor`, `modetest`), `config_display-board.mk` flags (in the BoardConfig snippet).
  Board-side soong config: `SOONG_CONFIG_NAMESPACES += qtidisplay` and
  `SOONG_CONFIG_qtidisplay_*` vars in `hardware/qcom-caf/common/BoardConfigQcom.mk:163-230`
  (composer_version, gralloc4, mapper_ext, wide_color, …).
- **Vendor blobs** (closed parts, §2.5): `libsdm-color`, `libsdm-colormgr-algo`, `libsdm-diag`,
  `libsdm-disp-vndapis`, `libsdmextension`, `libhdr_tm`, `libdisplayqos`, `libqseed3`,
  `libsdedrm`, `libtinyxml2_1`, `libgsl`, `libadreno_utils`, `libadreno_app_profiles`,
  `vendor.display.color@1.0..1.5`, `vendor.display.postproc@1.0`, `vendor.display.color@1.0-service`
  (+rc), `egl/*` (14 Adreno EGL/GLES drivers, `r3_05:376-394`), `lib(64)/hw/vulkan.adreno.so`,
  `a610_zap.*`/`a630_gmu.bin`/`a630_sqe.fw`/`a640_gmu.bin` (Adreno firmware, `r3_05:143-151`).
- **Panel**: `vendor/etc/qdcm_calib_data_td4320_fdp_video_tianma.xml` — take from **A5**
  (`r3_05:3182`, sha1 `7bcd04d6…`), because B8 `/etc` has td4328/td4333/etc. but no td4320
  (E-B8V). `vendor/etc/data/dsi_config.xml`, `vendor/etc/wfdconfig.xml` from B8.
  The crDroid display-product.mk copies a long list of `qdcm_calib_data_*.xml` from the display
  repo with `PRODUCT_COPY_FILES` (`config_display-product.mk:26-60`); if juniper inherits that
  makefile, ensure the td4320 file lands in `/vendor/etc` without being overwritten — the stock
  blob path `vendor/etc/qdcm_calib_data_td4320_fdp_video_tianma.xml` is not in those copy lists
  (only td4328/td4330/nt36672/…), so there is no conflict.
- **Fallback** if the source-built display HALs fail to link/enumerate against B8 vendor libs:
  ship the B8 binaries (they are the same ABI generation: composer@2.4-service with
  `hwcomposer.trinket.so`, `vendor.qti.hardware.display.allocator-service`, mapper 3.0/4.0 impls,
  fragments `_r3_b8/b8_art/vendor_etc/vintf/manifest/*`) and drop the built packages from
  `device_juniper_media_drm.mk`; one or the other, never both (duplicate modules/paths).
- **GPU/EGL**: `vendor/lib(64)/hw/vulkan.adreno.so` is the B8 blob (B8 has `vulkan.adreno.so` in
  lib/hw 1,448,132 B and lib64/hw 1,885,864 B; A5 named it `vulkan.trinket.so`); EGL drivers from
  B8 (`egl/*`). Vulkan feature permissions `android.hardware.vulkan.{compute-0,level-1,version-1_1}.xml`
  from stock (`r3_05:3213-3215`).
- **SDE / DRM**: SDM core talks to `/dev/sde*`/DRM through `libsdmcore` (built) — kernel side must
  keep the display driver; nothing to extract beyond the libs above.
- **memtrack**: `vendor.qti.hardware.memtrack-service` (built, sm6125-common `common.mk:66-68`)
  + `memtrack.trinket.so`? (B8 `lib(64)/hw/memtrack.trinket.so` exists — E-B8V — check whether the
  built service loads it; ginkgo vendor ships `lib64/hw/memtrack.trinket.so`? if the built
  service dlopens it, add the B8 `lib(64)/hw/memtrack.trinket.so` + `lib(64)/hw/android.hardware.memtrack@1.0-impl.so`
  to the props/blobs. Keep on the extraction checklist.)

## 5. Widevine L1/L3 expectations

Stack we ship: B8 HIDL `android.hardware.drm@1.3-service.widevine` (64-bit) → `libwvhidl.so` →
`liboemcrypto.so` → `libQSEEComAPI` → `qseecomd` → TEE (B8 `tz.mbn`) → Widevine TA
`/vendor/firmware/widevine.{mdt,b00..b07}` (B8 set). `libtrustedapploader.so` also carried.

| level | expectation | why |
|---|---|---|
| **L1** | **not available** | L1 needs provisioned device keybox + hardware attestation rooted in a locked bootloader; unlocking (this device's unlock path) + non-Google-certified custom ROM breaks provisioning; stock `libwvdrmengine` logs "Bad Level 1 Root of Trust. Falling Back to L3." (`r3_15:160,232-235`) |
| **L3** | **expected to work** | software CDM in `libwvhidl`; no TEE keybox needed; needs the service + `drm.service.enabled=true` + `/data/vendor/mediadrm` (created by the widevine rc `on property:init.svc.mediadrm=running`) + readable TA firmware + `qseecomd` up |
| ClearKey (DRM AIDL + CAS) | works | AOSP-built AIDL clearkey service + CAS 1.2 (`r3_15:161`) |
| c2.qti `*.secure` / OMX `*.secure` | uncertain | secure video depends on TEE (keymaster/HDCP TA in B8 tz). L3 playback uses non-secure decode; L1-style secure paths may fail |

Consequences: apps that demand L1 (Netflix HD, Disney+ HD, some streaming HD tiers) fall back to
SD or refuse. Do not chase L1. If L3 provisioning also fails on first boot, check in order:
`lshal | grep -i widevine` (service listed), `dumpsys media.drm | head -80` (plugin list, security
level), `logcat -s DrmHalHidl WidevineDrmService mediadrm`, existence of `/data/vendor/mediadrm`,
and `qseecomd` in `ps -A`. Mixing A5 widevine TA with B8 TZ is a known way to break the trustlet —
always take the B8 firmware (`r3_39:248-252` every blob differs from A5).

## 6. Validation plan (host checks now, on-device checklist for later)

Host (all bounded, no phone):
1. **Blob source**: confirm `/root/b8/img/vendor.img` (WSL) and re-run the targeted `debugfs`
   listings in §8 to list every keep-path; fail the plan if a path in
   `_r3_65/proprietary-files_juniper_media_drm.txt` is absent from B8 (except the [A5] td4320
   line and lines explicitly marked "if present"/"verify").
2. **export `HMI`, NEEDED closure**: on the extracted B8 `camera.trinket.so`,
   `libwvhidl.so`, `libqcodec2.so`, `libqcom.media.c2` service check `readelf -d` / `nm -D`:
   every `DT_NEEDED` must be either in the blob list or built by the source tree; `HMI` must be a
   global symbol in camera.trinket.so (the wrapper dlsym's it).
3. **No duplicate modules**: after `extract-files.py`, grep the generated `Android.bp` for the
   module names in §2.6/§3 (`android.hardware.media.omx@1.0-service`,
   `android.hardware.cas@1.2-service`, `composer@2.4-service`, `mapper@3.0-impl-qti-display`,
   `vendor.qti.hardware.display.allocator-service`, `android.hardware.drm-service.clearkey`) and
   compare against `m nothing` module graph (Soong "duplicate module" error).
4. **VINTF**: run the build's `checkvintf` on the assembled
   `out/target/product/juniper/vendor/etc/vintf/manifest.xml` vs `system_compatibility_matrix.xml`
   (or `m checkvintf` / `checkvintf --check-compat`), expect: target-level 7, all rows of §4.4
   present, no `media.omx`/`drm` 1.2 leftovers, no wfdhdcp/clearkey-1.3 leftovers.
5. **Config sanity**: `media_codecs_c2.xml` (12 `c2.qti.*` codecs + OMX aliases) lands in
   `/vendor/etc`; `media_codecs.xml` from B8 still lists the `OMX.qcom.*` entries
   (`media_codecs_summary.txt:7-56`); `media.settings.xml` points at
   `/vendor/etc/media_profiles_vendor.xml`; `debug.stagefright.ccodec` present.
6. **SELinux**: build the vendor policy (`m selinux_policy`); `sepolicy-analyze` / build has no
   `neverallow` violation for the new camera/display labels; diff file_contexts against the
   juniper DTB mdss node name.

On device (later, after flashing — NOT part of this host-only task):
- Services: `adb shell lshal | grep -E "media\.(omx|c2)|drm|cas|camera|graphics\.(composer|mapper|allocator)|display\.config|memtrack"`.
- VINTF: `adb shell dumpsys android.hardware.vintf`? use `adb shell cat /vendor/etc/vintf/manifest.xml` after first boot; `adb shell dumpsys media.drm` (DRM plugins + security level).
- Codecs: stock video playback + recording (`adb shell am start -a android.intent.action.VIEW -d file:///sdcard/t.mp4`), `logcat -s Codec2Client C2Store C2Component OMXClient ACodec`; codec list via `adb shell dumpsys media.codec` (or a codec-info app); expect c2.qti.avc/hevc Decoder preferred with `ccodec=4`, OMX fallback with `ccodec=1`.
- Camera: `adb shell dumpsys media.camera | head -60` → 5 cameras (IDs 0..4), provider instance internal/0; Camera app photo/video; `logcat -s CameraService CameraProvider camera.qcom`.
- Display: `adb shell dumpsys SurfaceFlinger | head -40` (HWC 2.4, GLES driver), `adb shell dumpsys display | head -30`, brightness/qdcm modes (`vendor.display.color@1.0` service alive).
- Widevine: `adb shell dumpsys media.drm | head -80`, `adb shell ls -lZ /data/vendor/mediadrm`, DRM test playback; expect L3.
- Denials: `adb shell dmesg | grep -i avc` and `adb logcat -b events | grep avc`; `getenforce` = Enforcing.

## 7. Risks / open questions

1. **Kernel/vendor pairing (highest)**: B8 media/DRM userspace needs B8 kernel drivers (VIDC V4L2,
   QSEECOM, HDCP, KGSL, ION; B8 modules vermagic `4.14.190-perf+`, A5 `4.14.117-perf+`,
   `r3_39:189-194`). The B8-vendor plan implies the B8 4.14.190 kernel (no public SM6125 4.14.190
   source; B8 prebuilt kernel works — `r3_39:193-194`). Owned by the kernel/boot workstream.
2. **TEE blob consistency**: use the B8 `widevine.*` TA with B8 `tz.mbn`/`qseecomd`; A5 TA mix is a
   silent L3 breakage risk.
3. **AOSP omx service ↔ QCOM OMX IL ABI**: A16-built `android.hardware.media.omx@1.0-service`
   must dlopen B8 `libstagefrighthw.so` and enumerate 20+ `OMX.qcom.*` components. If it fails,
   fallback is the B8 binary + `TARGET_SUPPORTS_OMX_SERVICE := false` (one line).
4. **Codec2 blob provenance**: `libqcodec2.so` / `vendor.qti.media.c2@1.0-service` are taken from
   Redmi Note 12 Pro 4G (SM7125-class) via sm6125-common, which runs them on ginkgo (SM6125);
   juniper's B8 venus firmware may differ. Validate c2.qti encode/decode + secure variants;
   `ccodec=1` keeps OMX as the default path until then.
5. **VINTF level 7** is all-or-nothing: any missing level-7 HAL (camera AIDL instance, cas, AIDL
   drm, AIDL memtrack, composer/mapper/allocator versions) fails `checkvintf`. Drop to
   target-level 5/6 only as a deliberate fallback (level 5 matrix is a stub, `r3_15:140,164`).
6. **B8 blob list not hash-verified**: this report's B8 keep-list is built from `debugfs` listings
   and VINTF dumps; hashes must be generated from the image at extraction. A5 sha1s in `r3_05`
   are not transferable.
7. **Missing B8 files**: `libtrustedapploader.so` exists only in lib64 (present in B8);
   `libdrmfs.so`/`libdrmtime.so`/`libtzdrmgenprov.so` presence in B8 to confirm at extraction;
   `libcamera_scene.so` absent from A5 (ginkgo-only) — check B8.
8. **`debug.stagefright.ccodec`**: leaving B8's `1` means Android picks OMX for `.avc.*` even
   though c2.qti exists; test both `1` and `4`.
9. **memtrack**: FCM 7 needs AIDL `android.hardware.memtrack` (`fcm.7.xml:444-452`); sm6125-common
   builds `vendor.qti.hardware.memtrack-service`; B8's HIDL `android.hardware.memtrack@1.0-service`
   is dropped (check whether the built one needs B8 `lib(64)/hw/memtrack.trinket.so`).
10. **A5 qdcm td4320 xml**: only A5 has it; if B8's `vendor.display.color` rejects it, try the B8
    `qdcm_calib_data_td4330_*` / `td4328_*` fallbacks (different panels) — cosmetic color risk only.

## 8. Evidence index and snippet files

Snippet files (`agents_out/_r3_65/`):
- `device_juniper_media_drm.mk` — product packages (DRM clearkey AIDL, camera AIDL+wrapper, C2 XMLs, display HALs) + AOSP-built notes + fallbacks.
- `BoardConfig_juniper_media_drm.mk` — VINTF files, shipping API 29, display flags, trinket/qcom-caf.
- `proprietary-files_juniper_media_drm.txt` — B8 keep list + 5 ginkgo C2 lines + [A5] td4320 + exclusion list.
- `vendor_prop_media_drm.prop` — media/DRM/display props.
- `sepolicy_juniper_media_drm.te` — sepolicy deltas + inherited sm6125-common policy summary.
- `init_rc_deltas.txt` — rc keep/drop/edits, ueventd nodes, widevine rc trimmed.

Reports/scratch cited:
- `r3_15_media_drm.md:13-31,128-165,169-224,249-265` — stock A5 media/DRM, A16 requirements, Option A/B.
- `r3_39_b8_ota.md:155-194,248-270` — B8 vs A5 VINTF, sepolicy/VNDK, kernel modules, firmware.
- `r3_05_proprietary-files.txt` — A5 vendor catalogue with sha1 (line numbers quoted per row in §2).
- `r3_05_blobs.md` — blob drop/keep groups (ArcSoft must-keep), files not shipped as blobs.
- `_r3_media/fresh/{vintf_sections.txt,props_media.txt,media_codecs_summary.txt,system_media_files.txt,vendor_media_files.txt}` — A5 media/DRM evidence.
- `_r3_media/vendor/init/*.rc` — A5 drm/omx/qseecom rc stanzas.
- `_r3_b8/b8_vintf.txt`, `_r3_b8/a5_vintf.txt` — parsed vendor VINTF HAL lists (A5 vs B8).
- `_r3_b8/b8_art/ota_info.txt` — B8 build fingerprint/sdk/date.
- `_r3_b8/b8_art/vendor_etc/{build.prop,ueventd.rc,init/*,vintf/manifest/*}` — B8 vendor configs and fragments (line numbers quoted).
- `_r3_camera/sm6125common_232_{common.mk,BoardConfigCommon.mk,manifest.xml,proprietary-files.txt,Android.bp (camera),camera_camera.cpp,vendor.prop,system.prop}`, `_r3_camera/lineage_iface/*`, `_r3_camera/ginkgo_232_device.mk:78`.
- `_r3_display/aosp16/fcm.{6,7,8}.xml` (quoted line ranges in §0/§1/§4.4), `_r3_52/refs/Codec2InfoBuilder.cpp:405-430`, `_r3_52/refs/av_libstagefright_Android.bp:67,267,288,314,323`, `_r3_52/refs/aosp_base_vendor.mk:50-66,89-101`, `_r3_52/refs/qcom_media_c2_manifest_sm6150.xml`, `_r3_52/refs/dt_media_Android.bp`, `_r3_52/refs/dt_media_media_codecs_c2.xml`.
- `_r3_display/crd_display/{config_display-product.mk,config_display-board.mk,sdm_libs_hwc2_Android.bp,gralloc_Android.bp,gralloc_android.hardware.graphics.mapper-impl-qti-display.xml,gralloc_vendor.qti.hardware.display.allocator-service.xml}`, `_r3_display/qcom_caf_common/BoardConfigQcom.mk`, `_r3_display/qcom_boards.mk:27`.
- `_r3_refs/device_xiaomi_sm6125-common/sepolicy/vendor/*`, `_r3_refs/device_xiaomi_sm6125-common/{vendor.prop,system.prop,manifest.xml}`.
- gitiles (android16-release, fetched 2026-12-21): `frameworks/av/media/codec2/hal/services/Android.bp` (software C2 default service is an example, `enabled: false`), `frameworks/av/apex/mediaswcodec.rc` (the real software C2 store runs inside `com.android.media.swcodec` APEX), `hardware/interfaces/media/c2/1.0/default` (NOT_FOUND → C2 default lives elsewhere).

E-B8V (fresh `debugfs` reads of `/root/b8/img/vendor.img` for this report; run in WSL as root):
- `debugfs -R "ls -l /bin/hw" …/vendor.img` → service binaries/sizes (drm 1.3 clearkey 166,648; widevine 16,016;
  cas 1.2 38,800; composer 2.4 155,880; omx 9,792; memtrack 11,608; display.color 54,048;
  allocator 34,432; qseecom 11,656; camera.provider@2.4 5,952).
- `debugfs -R "ls -l /lib/hw" …`, `"ls -l /lib64/hw" …` → camera.trinket.so 1,255,640 (lib only),
  mapper@3.0/4.0 impl (both arch), gralloc/hwcomposer.trinket.so, vulkan.adreno.so (1,448,132 /
  1,885,864), memtrack.trinket.so, camera.provider@2.4-impl.so.
- `debugfs -R "ls -l /lib64" … | grep -iE "libwvhidl|liboemcrypto|libtrustedapploader|libqcodec"` →
  libwvhidl.so 2,541,856, liboemcrypto.so 119,160, libtrustedapploader.so 50,752 (no libqcodec2 in B8).
- `debugfs -R "ls -l /lib/mediadrm" …` / `/lib64/mediadrm` → only `libdrmclearkeyplugin.so` (42,300 / 60,368);
  no `libwvdrmengine.so` in B8.
- `debugfs -R "ls /lib" …` / `"ls /lib64" …` → OMX lib sets (22 lib32 incl. DsdDec/VideoDSMode, 20 lib64),
  libmm-omxcore, libqomx_*, libstagefrighthw, arcsoft 8/7, libsdm*, libgsl, libadreno_*.
- `debugfs -R "ls /lib/vndk" …` → libstagefright_foundation.so (122,224), libstagefright_omx.so (203,792).
- `debugfs -R "ls /etc" …`, `"ls /etc/camera" …`, `"ls /etc/data" …` → juniper_media_profiles.xml,
  media_codecs*.xml, media_profiles*.xml, qdcm list (no td4320), dsi_config.xml, wfdconfig.xml,
  camera_config.xml + juniper_camera.xml + generic chromatix.
- `debugfs -R "ls /etc/vintf/manifest" …`, `"ls /etc/init" …`, `"ls /etc/seccomp_policy" …` →
  B8 fragments (widevine 1.3, clearkey 1.3, cas 1.2, composer-qti-display, mapper-impl,
  allocator-service, …), rc list, `mediacodec.policy`.
- `_r3_b8/b8_art/vendor_etc/vintf/manifest/*` and `.../init/*` — local copies of the B8 files
  quoted in §2-§4.


---
