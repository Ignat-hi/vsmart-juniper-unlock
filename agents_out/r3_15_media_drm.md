# R3-15 — Media codecs + DRM bring-up for juniper (SM6125) under crDroid 16

Host-only research (no adb, phone untouched). All stock facts below were re-read from the current
stock images (`/root/stock/vendor.img`, `/root/stock/system.img`; vendor md5 `a0a1f4d4e4cdc250453fdf5d045551a1`)
via read-only loop mounts and saved to `agents_out/_r3_media/fresh/`. AOSP facts are from
`android16-release` gitiles; device-tree facts from LineageOS GitHub (cited inline).

Stock identity: `QKQ1.200603.001`, API 29, VNDK 29, kernel 4.14.117, `ro.board.platform=trinket`,
`ro.product.first_api_level=29`, vendor VINTF `target-level="4"`, `ro.zygote=zygote64_32`.

---

## 0. TL;DR

- Stock media stack is **OMX-only** (HIDL `android.hardware.media.omx@1.0`, QTI OMX IL) — **no vendor Codec2**
  (no `libqcodec2`, `c2.qti.*`, `media.c2` in VINTF). The system image does contain `libcodec2_client`,
  `libcodec2_hidl_client@1.0`, `libcodec2_vndk` and `com.google.android.media.swcodec.apex` (c2.android.* sw codecs).
- Stock DRM is HIDL `drm@1.0` default, `@1.1` wfdhdcp, `@1.2` clearkey, `@1.2` widevine (32-bit service,
  `libwvhidl` 15.0.0, `liboemcrypto` → QSEECom → Widevine TA in `/vendor/firmware/widevine.*`). No `ro.widevine*`
  props; only `drm.service.enabled=true`.
- **Android 16 has NOT removed OMX or HIDL media.c2/drm.** `frameworks/av` and `hardware/interfaces` (android16-release)
  still build/keep `ACodec.cpp`, `omx/`, `OMXClient.cpp`, `OmxInfoBuilder.cpp`, `media/omx/1.0`, `media/c2/{1.0,1.1,1.2,aidl}`,
  and `libmediadrm` still links HIDL drm 1.0–1.4. Codec2 AIDL (`android.hardware.media.c2@1 IComponentStore`) is mandatory
  only for devices whose target FCM is 202404/202504 (new launches); a target-level 4/5 manifest passes VINTF on A16 because
  libvintf treats all FCM fragments above the device level as optional.
- Keep-stock-OMX is viable for crDroid 16 (the crDroid-16 A30s template does exactly this at target-level 5).
  The "modern" alternative is the ginkgo (same SM6125) recipe: QTI Codec2 service + `media_codecs_c2.xml` + drm 1.3
  widevine, with target-level 6/7 (which then also *requires* media.c2 + drm 1.3–4 by matrix).
- Widevine on crDroid (unlocked bootloader): **L1 will fail → fall back to L3**; L3 should work with stock blobs
  as long as TEE (`qseecomd`) and `/vendor/firmware/widevine.*` are intact.

---

## 1. Stock architecture (Android 10, vendor)

```
apps → MediaCodec (framework)
  → libstagefright: ACodec/OMXClient  → HIDL IOmx/IOmxStore  "default"
      → hwservice: vendor.media.omx  (/vendor/bin/hw/android.hardware.media.omx@1.0-service, user mediacodec)
          → vendor libstagefright_omx.so + libstagefrighthw.so (QComOMXPlugin)
          → libOmxCore.so / libmm-omxcore.so  → libOmxVdec.so / libOmxVenc.so / libOmx*.so (audio), libstagefright_soft_* (sw)
          → V4L2 VIDC (/dev/video*) → kernel MSM_VIDC_V4L2 → PIL "venus" (firmware in /firmware = modem partition)
  (C2 path exists in /system only: libcodec2_client + swcodec APEX c2.android.*; no vendor C2 store)

DRM: mediadrmserver (system) → HIDL drm@1.0 default | @1.1 wfdhdcp | @1.2 clearkey | @1.2 widevine (32-bit)
     widevine: android.hardware.drm@1.2-service.widevine → libwvhidl.so (32) → libwvdrmengine.so (32/64)
               → liboemcrypto.so → libQSEEComAPI → qseecomd → TEE (widevine TA: /vendor/firmware/widevine.*)
     wfdhdcp: wfdhdcphalservice + libhdcpsrm/libhdcpmgr/libwfdhdcpcp/hdcp1prov/hdcp2p2prov (HDCP via TZ)
CAS:  android.hardware.cas@1.1 IMediaCasService → lib64/mediacas/libclearkeycasplugin.so (clearkey only)
```

## 2. Inventory (verified; dumps in `agents_out/_r3_media/fresh/`)

### 2.1 VINTF (vendor/etc/vintf/manifest.xml, vendor/manifest.xml — both `target-level="4"`)
- `android.hardware.media.omx@1.0` — `IOmx/default`, `IOmxStore/default`.
- `android.hardware.drm`: `@1.0::IDrmFactory/default`; `@1.1::IDrmFactory/wfdhdcp` (vendor/manifest.xml only);
  `@1.2::ICryptoFactory|IDrmFactory/clearkey`; `@1.2::ICryptoFactory|IDrmFactory/widevine`.
- Fragment `etc/vintf/manifest/manifest_android.hardware.drm@1.2-service.widevine.xml` (1.2 widevine only).
- `etc/vintf/manifest/android.hardware.cas@1.1-service.xml` — IMediaCasService.
- `compatibility_matrix.xml`: only `hidl/vendor-ndk 29`, `system-sdk 29`, optional `vendor.qti.hardware.sigma_miracast`.
- **No** `media.c2`/codec2 entry anywhere. (Dumps: `vintf_files.txt`, `vintf_media_grep.txt`, `vintf_sections.txt`.)

### 2.2 Vendor binaries (`vendor/bin`, `vendor/bin/hw`)
- hw: `android.hardware.media.omx@1.0-service` (ELF32), `android.hardware.drm@1.0-service`, `android.hardware.drm@1.2-service.clearkey` (ELF64),
  `android.hardware.drm@1.2-service.widevine` (ELF32, NEEDED drm@1.0/1.1/1.2 + `libwvhidl.so`), `android.hardware.cas@1.1-service` (ELF32),
  `wfdhdcphalservice`, `qseecomd`, `vendor.qti.hardware.qseecom@1.0-service`, `vendor.qti.hardware.qteeconnector@1.0-service`.
- tests: `mm-vidc-omx-test`, `mm-qomx-idec-test`, `mm-qomx-ienc-test`, `hdcp1prov`, `hdcp2p2prov`.

### 2.3 Vendor libs (64-bit `/vendor/lib64`, 32-bit `/vendor/lib`)
- OMX core/plugins: `libOmxCore.so`, `libmm-omxcore.so`, `libstagefrighthw.so`, `libstagefright_softomx.so`,
  `lib/vndk/libstagefright_omx.so`, `lib/vndk/libstagefright_foundation.so`, `libqomx_core.so`.
- Video OMX: `libOmxVdec.so` (roles: `OMX.qcom.video.decoder.{avc,avc.secure,hevc,hevc.secure,mpeg2,mpeg2.secure,mvc,vp8,vp9,vp9.secure}`;
  NEEDED `libion`, `libc2dcolorconvert`, `libqdMetaData`, `libplatformconfig`, `libarbitrarybytes`), `libOmxVenc.so`
  (`encoder.{avc,avc.secure,heic,hevc,hevc.cq,hevc.secure,tme,vp8}`), `libOmxSwVdec.so`, `libOmxSwVencMpeg4.so`,
  `libOmxVideoDSMode.so` (32-bit only), `libqomx_jpegdec/enc*.so`, `libmmqjpeg_codec.so`, `libc2dcolorconvert.so`, `libC2D2.so`, `libc2d30_bltlib.so`.
- Audio OMX (32+64): `libOmx{AacDec,AacEnc,AlacDec,AlacDecSw,AmrDec,AmrEnc,AmrwbplusDec,ApeDec,ApeDecSw,EvrcDec,EvrcEnc,G711Dec,G711Enc,Qcelp13Dec,Qcelp13Enc,WmaDec}.so`, `libOmxMux_proprietary.so` (32).
- Soft AOSP codecs (vendor copies): `libstagefright_soft_{aac,amr,avc,hevc,mpeg2,mpeg4,vpx,opus,vorbis,flac,gsm,g711,raw,…}.so`.
- DRM: `lib/mediadrm/libwvdrmengine.so` (32, 2.69 MB) and `lib64/mediadrm/libwvdrmengine.so` (64, 3.52 MB),
  `libwvhidl.so` (**32-bit only**, 2.78 MB, version string 15.0.0, OID 1.3.6.1.4.1.11129.4.1.1),
  `liboemcrypto.so` (32+64; NEEDED `libQSEEComAPI`, `libhdcpsrm`, `libcpion`), `libdrmclearkeyplugin.so` (32+64),
  `libdrmfs.so`, `libdrmtime.so`, `libdrmutils.so`, `libdrm.so` (QCOM display/DRM not MediaDRM), `libsdedrm.so`,
  `libtzdrmgenprov.so`, `libhdcp{1prov,2p2prov,srm}.so`, `libmm-hdcpmgr.so`, `libwfdhdcpcp.so`, `libwfdmodulehdcpsession.so`,
  `libwfdhdcpservice_proprietary.so`, `libwfdcodecv4l2_proprietary.so`, `libclearkeycasplugin.so` (32+64).
- libs the OMX chain needs that come from the *system* side on A16: `libion.so` (A16 `system/memory/libion` exists,
  `vendor_available: true`, `min_sdk_version: "29"`, double_loadable) and the vendor's own
  `lib/vndk/libstagefright_omx.so` + `libstagefrighthw.so`. Keep the whole NEEDED closure from the stock vendor image.

### 2.4 Configs (vendor/etc — all present, sizes verified)
| file | role on stock |
|---|---|
| `media_codecs.xml` (20475 B) | active OMX list; `Include`: `media_codecs_google_audio.xml`, `media_codecs_google_telephony.xml`, `media_codecs_google_video.xml`; Encoders `OMX.qcom.video.encoder.{avc,vp8,hevc,hevc.cq,h263sw,mpeg4sw}`; Decoders `OMX.qcom.video.decoder.{avc,avc.secure,mpeg2,mpeg2.secure,vp8,vp9,vp9.secure,hevc,hevc.secure}`, `OMX.qti.video.decoder.{h263sw,mpeg4sw}`, `OMX.google.opus.decoder` |
| `media_codecs_vendor.xml` (21431 B) | **not Included** by media_codecs.xml; adds `media_codecs_vendor_audio.xml` + `OMX.qcom.video.encoder.heic` |
| `media_codecs_performance.xml` (12259 B) | measured frame-rates for OMX.qcom.* (used by MediaCodecList) |
| `media_profiles.xml` == `media_profiles_V1_0.xml` | md5 `bd34d9134264a3e4cb650a45325cc3c7` |
| `media_profiles_vendor.xml` (48245 B) | md5 `5ff916f2d3db91134888ce53eb2e7808`; selected by prop `media.settings.xml=/vendor/etc/media_profiles_vendor.xml` (stock getprop) |
| `media_codecs_google_c2.xml`, `_c2_audio.xml`, `_c2_video.xml` | sw C2 lists (`c2.android.*`), **not Included** anywhere in vendor |
| `seccomp_policy/mediacodec.policy` (356 B) | syscall extension list only (pselect6, eventfd2, sendto, recvfrom, _llseek, sysinfo, getcwd, getdents64, ARM_cacheflush, inotify_*, uname, timer_create, rt_sigtimedwait, …) |

Props (`vendor/build.prop`): `drm.service.enabled=true`; `audio.deep_buffer.media=true`;
`debug.stagefright.omx_default_rank.sw-audio=1`; `debug.stagefright.omx_default_rank=0`; `debug.stagefright.ccodec=1`.
No `ro.widevine*` anywhere; `vendor/default.prop`: `ro.vndk.version=29`, `ro.zygote=zygote64_32`.
(Dumps: `props_media.txt`, `media_codecs_summary.txt`.)

### 2.5 Init rc (vendor/etc/init)
- `android.hardware.media.omx@1.0-service.rc` → `service vendor.media.omx … class main, user mediacodec, group camera drmrpc mediadrm audio`.
- `android.hardware.drm@1.0-service.rc` → `vendor.drm-hal-1-0`, interfaces 1.0 default, user media, group mediadrm drmrpc.
- `android.hardware.drm@1.2-service.clearkey.rc` → `vendor.drm-clearkey-hal-1-2`, interfaces 1.0–1.2 clearkey, user media.
- `android.hardware.drm@1.2-service.widevine.rc` → `on property:init.svc.mediadrm=running` mkdir `/data/vendor/mediadrm 0770 media mediadrm`
  + `start vendor.move_data_sh` (`/system/bin/move_widevine_data.sh` — **not present in stock /system either**, per `ls_system.txt`; harmless/removable oneshot);
  `vendor.drm-widevine-hal-1-2`, interfaces 1.0–1.2 ICryptoFactory/IDrmFactory widevine + hidl.base IBase, user media,
  group media mediadrm drmrpc system.
- Also `android.hardware.drm@1.1-service.wfdhdcp.rc`, `qseecomd.rc` (class core, root), `vendor.qti.hardware.qseecom@1.0-service.rc`,
  `vendor.qti.hardware.qteeconnector@1.0-service.rc`.
- Stock getprop shows all of these running (`vendor.media.omx`, `vendor.drm-hal-1-0`, `vendor.drm-clearkey-hal-1-2`,
  `vendor.drm-widevine-hal-1-2`, `wfdhdcphalservice`, `mediadrm`, `media`, `media.swcodec`).

### 2.6 Firmware / kernel
- **No venus firmware file in vendor or system.** Kernel `vmlinux.elf` contains PIL entries `venus`, `venus_boot`, `venus_fw`
  (source path `…/kernel/msm-4.14/drivers/media/platform/msm/vidc/venus_hfi.c`). `/vendor/firmware_mnt` is a vfat mount of
  `by-name/modem` (`fstab.qcom:46`), symlinked `/firmware` (`init.qcom.rc:39`) → venus PIL firmware stays in the modem/firmware partition.
- Widevine TA in `/vendor/firmware/widevine.{b00..b07,mdt}` (512+6952+196126+180+14465+1040+304+25605+7464 B ≈ 253 KB); also
  `tzvin64.*`, `fngap64.*`, `hdl_firmware.img`, `sec_s3nrn3x_firmware.bin`, `ipa_fws.*` present.
- Kernel config (`configs/juniper_defconfig` extract `_r3_phone/juniper_config.txt`): `CONFIG_QSEECOM=y`, `CONFIG_HDCP_QSEECOM=y`,
  `CONFIG_ION=y` (ION_SYSTEM/CHUNK heaps off), `CONFIG_DMA_SHARED_BUFFER=y`, `CONFIG_MSM_VIDC_V4L2=y`, `CONFIG_MSM_VIDC_GOVERNORS=y`,
  `CONFIG_MEDIA_SUPPORT=y`, `CONFIG_VIDEO_V4L2=y`, `CONFIG_DRM=y`; `CONFIG_DRM_MSM_HDCP` not set (MDP HDCP off).
- `_r3_phone/dmesg_coldboot.txt` contains only touchscreen spam (no venus/qseecom/drm lines) — unusable for media evidence.

## 3. Android 16 requirements (verified against AOSP android16-release)

- **OMX not removed.** `frameworks/av/media/libstagefright/` on android16-release still lists `ACodec.cpp`, `omx/`,
  `OMXClient.cpp`, `OmxInfoBuilder.cpp`; `libstagefright/Android.bp` still links `android.hardware.media.omx@1.0` + `libmedia_omx`.
  `hardware/interfaces/media/omx/1.0` still exists. LineageOS `android_frameworks_av` lineage-23.0 has the same files.
  → OMX is deprecated but functional; CTS/VTS no longer require it for new FCM levels.
- **HIDL media.c2 still present**: `hardware/interfaces/media/c2/{1.0,1.1,1.2}` + `aidl`. `libmediadrm` on A16 links HIDL drm 1.0–1.4
  (`DrmHalHidl` + `DrmHalAidl`).
- **Codec2InfoBuilder.cpp (A16)**: `debug.stagefright.ccodec` default **4** (range 0–4); parses
  `/apex/com.android.media.swcodec/etc/media_codecs.xml`, then `media_codecs_c2.xml`, then default XML dirs —
  so the swcodec APEX + `/vendor/etc/media_codecs_c2.xml` (if shipped) are read; `/vendor/etc/media_codecs.xml` remains the OMX list.
- **FCM matrices** (`hardware/interfaces/compatibility_matrices` @ android16-release):
  - `5.xml` = deprecated stub (comment "Android R FCM has been deprecated").
  - `6.xml`, `7.xml`: require HIDL `media.omx@1.0`, HIDL `media.c2@1.0-2`, HIDL `drm@1.3-4`, HIDL `cas@1.1-2` (7 adds AIDL drm 1).
  - `8.xml`: require AIDL `drm@1`, HIDL `media.c2@1.0-2`, HIDL `media.omx@1.0`, AIDL `cas`.
  - `202404.xml`, `202504.xml`: require AIDL `android.hardware.media.c2@1 IComponentStore` (instances `default[0-9]*`,
    `vendor[0-9]*_software`), AIDL `android.hardware.drm@1 IDrmFactory`, AIDL `android.hardware.cas IMediaCasService`; no OMX/HIDL.
- **FCM lifecycle doc**: Android 16 supported target levels = {6, 7, 8, 202404, 202504}; "devices with target FCM outside SF
  cannot upgrade to that release". In practice libvintf `CompatibilityMatrix::combine` treats fragments **> deviceLevel** as optional
  (== deviceLevel: required; < deviceLevel: kernel-only), so a manifest at level 4/5 still passes VintfObject verification on A16.
  The reference crDroid-16 A30s tree ships **target-level 5** (see §5). Official VTS only enforces the rule for devices launching with a release.
- 16 KB page-size compat mode: only relevant to devices launching with 16 KB pages; juniper is 4 KB — no action.
- `libion` (needed by `libOmxVdec`) still exists on A16 (`system/memory/libion`, `vendor_available`, `min_sdk_version "29"`).

## 4. Expected functionality / losses under crDroid 16

| Area | Expectation |
|---|---|
| OMX hw codecs (avc/hevc/vp8/vp9/mpeg2 enc+dec) | Work, provided the vendor blobs + `media_codecs*.xml` + `libion`/VENDOR deps are present and the OMX HIDL service + sepolicy (`hal_omx`, `mediacodec` user) are carried; A16 client code intact. |
| Software OMX (`h263sw`,`mpeg4sw`, audio Omx, google audio/video includes) | Work (vendor libstagefright_soft_* + libOmx*.so present). |
| C2 software (`c2.android.*`) | Available from the system swcodec APEX; stock vendor's `media_codecs_google_c2*.xml` are not Included and unused. Optional `media_codecs_c2.xml` if wanted. |
| Secure decode / `*.secure` OMX instances | Depend on TEE (QSEECom keymaster/HDCP TA). Unlocked bootloader does not by itself disable secure video, but any TEE attestation-linked feature may refuse. |
| Widevine | **L1 likely lost**: L1 requires locked bootloader + working attestation/keybox; unlocked → provisioning rejected → CDM falls back to L3 (strings "Bad Level 1 Root of Trust. Falling Back to L3." in libwvdrmengine). **L3 expected to work** with stock `android.hardware.drm@1.2-service.widevine` + `libwvhidl/libwvdrmengine/liboemcrypto` + `/vendor/firmware/widevine.*` + `qseecomd`; if the TA keybox is destroyed the L3 software path still functions (no TEE required for L3 crypto). |
| ClearKey CAS/DRM | Works (drm 1.2 clearkey + cas 1.1 clearkey plugin). |
| Wi-Fi Display HDCP (`drm@1.1 wfdhdcp`, `wfdhdcphalservice`) | Optional; needs HDCP TZ libs + service kept; not needed for phone use. |
| DRM HAL version | Stock = HIDL drm 1.2 widevine; A16 libmediadrm supports 1.0–1.4 → OK at target-level ≤5. At target-level 6+ the FCM requires drm 1.3–4 → must switch to a 1.3 widevine service (ginkgo recipe). |
| VINTF | Keep stock target-level 4 → all fragments >4 optional → passes. If device tree sets target-level 5 (A30s/crDroid pattern) → `5.xml` is a stub → still passes. Do NOT jump to 6 without adding media.c2 + drm 1.3 + cas 1.1 (matrix 6 requirements). |
| 16 KB / VNDK | n/a (4 KB device). Vendor module deps (`libion` etc.) still resolvable on A16. |

## 5. Porting steps

### Option A — minimal: keep the stock OMX + DRM 1.2 stack (recommended first bring-up; matches A30s template)
0. Baseline: if the crDroid build keeps the **stock vendor partition** untouched, media/DRM already live entirely in vendor —
   nothing to copy; only the device-tree VINTF/sepolicy bits below matter.
1. VINTF (device tree, e.g. `configs/vendor_vintf_manifest.xml` + `vintf_manifest/`):
   - manifest `target-level="5"` (as crDroid-16 `device_samsung_a30s` does; stock is 4 and also passes), with
     `android.hardware.media.omx@1.0` (IOmx, IOmxStore), `android.hardware.drm` 1.0 default + 1.1 wfdhdcp + 1.2 clearkey + 1.2 widevine,
     `android.hardware.cas@1.1`.
   - `DEVICE_MANIFEST_FILE`, `DEVICE_MATRIX_FILE` (stock `compatibility_matrix.xml`), and a
     `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE` (A30s uses `hardware/samsung/vintf/samsung_framework_compatibility_matrix.xml`;
     QCOM analog: `hardware/qcom-caf/common/vendor_framework_compatibility_matrix.xml`).
2. Blobs (only if vendor is rebuilt from blobs — copy from stock vendor image):
   `bin/hw/android.hardware.media.omx@1.0-service`, `android.hardware.drm@1.0-service`, `android.hardware.drm@1.2-service.{clearkey,widevine}`,
   `android.hardware.cas@1.1-service`, `wfdhdcphalservice`, `qseecomd`, `vendor.qti.hardware.qseecom@1.0-service`,
   `vendor.qti.hardware.qteeconnector@1.0-service`; all `libOmx*`, `libmm-omxcore`, `libOmxCore`, `libstagefrighthw`, `libstagefright_softomx`,
   `libstagefright_soft_*`, `libqomx_*`, `libc2dcolorconvert`, `libC2D2`, `libc2d30_bltlib`, `libqdMetaData`, `libplatformconfig`,
   `libarbitrarybytes`, `libmmqjpeg_codec`, libs from §2.3 (both 64 and 32-bit flavours), the vndk copies
   (`lib/vndk/libstagefright_omx.so`, `lib/vndk/libstagefright_foundation.so`), DRM/HDCP libs (§2.3), firmware `widevine.*`.
3. Configs → `vendor/etc` (copy from stock): `media_codecs.xml`, `media_codecs_performance.xml`, `media_codecs_google_{audio,telephony,video}.xml`,
   `media_profiles.xml`, `media_profiles_V1_0.xml`, `media_profiles_vendor.xml`, `seccomp_policy/mediacodec.policy`
   (optionally `media_codecs_vendor.xml` + `media_codecs_vendor_audio.xml`, `media_codecs_google_c2*.xml`).
   A30s analog: `configs/media/{media_codecs.xml,media_codecs_performance.xml,media_profiles_V1_0.xml}` → `vendor/etc`.
4. Init rc → `vendor/etc/init`: the four `.rc` files of §2.5 (drop or keep the harmless `move_widevine_data_sh` service whose script is
   absent system-side even on stock).
5. Props: `drm.service.enabled=true`, `audio.deep_buffer.media=true`, `debug.stagefright.omx_default_rank*=…`.
   `debug.stagefright.ccodec`: on A16 default 4; keep default/4 (no vendor C2 store exists; sw C2 comes from the APEX).
   Ensure `media.settings.xml=/vendor/etc/media_profiles_vendor.xml` (stock getprop) or ship `media_profiles.xml` as the default.
6. SELinux: carry QCOM `hal_omx`/`mediacodec` (and `hal_drm`, `hal_cas`, `qseecomd`/`qseecom` domains, device nodes for VIDC `/dev/video*`,
   `/dev/ion` or dma-buf, `/data/vendor/mediadrm`). A30s defines `hal_omx` for the mediacodec domain.
7. Kernel must keep `CONFIG_MSM_VIDC_V4L2=y`, `CONFIG_MSM_VIDC_GOVERNORS=y`, `CONFIG_QSEECOM=y`, `CONFIG_HDCP_QSEECOM=y`, `CONFIG_ION=y`,
   `CONFIG_DMA_SHARED_BUFFER=y`. Keep `/vendor/firmware_mnt` fstab entry + `/firmware` symlink (venus firmware is PIL'd from modem partition).

### Option B — modern: QTI Codec2 + drm 1.3 widevine (ginkgo/SM6125 LineageOS 22.2–24.0 recipe)
Verified from `https://github.com/LineageOS/android_device_xiaomi_sm6125-common` (branches lineage-22.2, 23.0, 23.1, 23.2, 24.0;
lineage-20 and older still used the OMX libs):
- `media/{Android.bp, media_codecs_c2.xml, media_codecs_performance_c2.xml}` installed to `vendor/etc` as prebuilt_etc;
  codecs `c2.qti.*` with `<Alias>`es mapping `OMX.qcom.video.*` names (e.g. `c2.qti.avc.decoder` alias `OMX.qcom.video.decoder.avc`), secure variants,
  limits e.g. 4096x2160.
- `DEVICE_MANIFEST_FILE += hardware/qcom-caf/sm8150/media/conf_files/sm6150/c2_manifest.xml` (QCOM C2 HIDL manifest; sm6150 family)
  `+ $(COMMON_PATH)/manifest.xml`; `DEVICE_MATRIX_FILE += hardware/qcom-caf/common/compatibility_matrix.xml`;
  `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE += hardware/qcom-caf/common/vendor_framework_compatibility_matrix.xml`
  `+ hardware/xiaomi/vintf/xiaomi_framework_compatibility_matrix.xml`; target-level 6 (22.2/23.0) and 7 (23.2/24.0).
- Blobs taken from Redmi Note 12 Pro 4G `OS1.0.10.0.THGMIXM`: `vendor/bin/hw/vendor.qti.media.c2@1.0-service`,
  `vendor/etc/init/vendor.qti.media.c2@1.0-service.rc`, `vendor/etc/seccomp_policy/codec2.vendor.{base,ext}.policy`,
  `vendor/lib/libqcodec2.so` (+ `vendor/lib64/…` on newer), media profiles (`odm/etc/media_profiles_V1_0.xml`, `vendor/etc/media_profiles*.xml`).
- Widevine 1.3: `android.hardware.drm@1.3-service.widevine` + rc + manifest + `vendor/lib64/liboemcrypto.so` + `libwvhidl.so` +
  `lib64/mediadrm/libwvdrmengine.so`; `vendor.prop`: `debug.stagefright.c2inputsurface=-1`.
- **Only do this together with target-level ≥ 6**, because matrix 6 then *requires* HIDL media.c2 1.0–2 + media.omx 1.0 + drm 1.3–4 + cas 1.1–2.
- Caveat: ginkgo's C2 blobs come from a different QCOM platform (SM7125/SM7150-class, Note 12 Pro 4G); on trinket SM6125, treat it
  as a known-working-on-sibling risk — validate decode/encode, secure playback and camera recording. Keep OMX (Option A) as fallback.

### Reference: crDroid 16 template (`refs/device_samsung_a30s`, Exynos 7885)
- manifest `target-level="5"` with `android.hardware.media.omx`; `configs/media/{media_codecs.xml, media_codecs_performance.xml, media_profiles_V1_0.xml}` → vendor/etc;
  Exynos OMX libs (`libExynosOMX_Core`, `libOMX.Exynos.*`) in `exynos7885-common.mk`; `hal_omx` sepolicy for mediacodec;
  DRM widevine via proprietary-files: `android.hardware.drm@1.3-service.widevine` + rc + manifest + `vendor/lib/mediadrm/libwvdrmengine.so` +
  `liboemcrypto.so` + `libwvhidl.so` (template is at target-level 5 yet still ships the 1.3 service — optional there).
- Difference from juniper: Samsung uses its own OMX libs + a 1.3 widevine service; juniper keeps QTI OMX libs + stock 1.2 widevine service.

## 6. Known SM6125 / ginkgo notes (web)

- ginkgo = Redmi Note 8, same SM6125/trinket. Its LineageOS device tree history is the primary SM6125 precedent for A16:
  lineage-20 OMX libs (`libOmx*`) + `TARGET_ENABLE_MEDIADRM_64 := true`; lineage-22.2+ switched to QTI Codec2 + drm 1.3 (above).
  Source: https://github.com/LineageOS/android_device_xiaomi_sm6125-common (branches lineage-20 … lineage-24.0), files `BoardConfigCommon.mk`,
  `media/Android.bp`, `media/media_codecs_c2.xml`, `proprietary-files.txt`.
- Widevine L1 on unlocked bootloaders: known to break — TEE keybox/attestation fails → provisioning fails → CDM falls back to L3;
  relocking with a valid keybox restores L1; custom ROMs are not certified by Google for L1.
  Source: https://xdaforums.com/t/fix-widevine-l1-unlocked-bootloader.4731374 (technical thread on TEE/keybox); r/LineageOS threads report
  Google does not certify third-party ROMs for L1.
- AOSP references (android16-release):
  - https://android.googlesource.com/platform/frameworks/av/+/refs/heads/android16-release/media/libstagefright/ (ACodec.cpp, omx/, OMXClient.cpp, OmxInfoBuilder.cpp)
  - https://android.googlesource.com/platform/frameworks/av/+/refs/heads/android16-release/media/libstagefright/Android.bp (links android.hardware.media.omx@1.0, libmedia_omx)
  - https://android.googlesource.com/platform/frameworks/av/+/refs/heads/android16-release/media/codec2/sfplugin/Codec2InfoBuilder.cpp (debug.stagefright.ccodec default 4; XML lookup order)
  - https://android.googlesource.com/platform/hardware/interfaces/+/refs/heads/android16-release/media/ (omx/1.0, c2/{1.0,1.1,1.2,aidl})
  - https://android.googlesource.com/platform/hardware/interfaces/+/refs/heads/android16-release/compatibility_matrices/compatibility_matrix.202504.xml (and 5,6,7,8,202404)
  - https://android.googlesource.com/platform/hardware/interfaces/+/refs/heads/android16-release/drm/ (1.0–1.4, aidl)
  - https://android.googlesource.com/platform/system/libvintf/+/refs/heads/android16-release/CompatibilityMatrix.cpp (combine(): fragments > deviceLevel optional)
  - https://android.googlesource.com/platform/system/memory/libion/+/refs/heads/android16-release/Android.bp (vendor_available, min_sdk 29)
  - https://source.android.com/docs/core/architecture/vintf/fcm (supported levels for Android 16: 6, 7, 8, 202404, 202504)
  - https://source.android.com/docs/core/architecture/vintf/match-rules
  - https://developer.android.com/about/versions/16/behavior-changes-all (no media/OMX removal; 16 KB page notes)

## 7. Open risks / to verify on the phone later (not done here — host-only)

1. VINTF check result on device (`adb shell dumpsys` not run): confirm manifest target-level and that VintfObject passes at level 5.
2. SELinux: whether stock Q (vendor policy 29) + A16 system policy boots without `hal_omx`/`hal_drm_*` denials (may need device-tree sepolicy merge).
3. OMX service restart under A16 minijail/seccomp (mediacodec.policy is an extension list) — check `logcat` on first boot.
4. Widevine provisioning state (`/data/vendor/mediadrm` created on first `mediadrm` start); expected L3 only.
5. Venus PIL load from modem partition (`/vendor/firmware_mnt` mount + `/firmware` symlink) — no venus fw in vendor/system.
6. If Option B: SM7125-sourced `libqcodec2` compatibility with trinket (same SM6125 family as ginkgo) and secure playback.

## 8. Evidence index (scratch)

- `agents_out/_r3_media/fresh/`: `vintf_files.txt`, `vintf_media_grep.txt`, `vintf_sections.txt`, `vendor_media_files.txt`,
  `system_media_files.txt`, `props_media.txt`, `media_codecs_summary.txt`, `elf_seccomp_compat.txt`.
- `agents_out/_r3_media/txt/`: `init_media_like.txt`, `vendor_lib64_media.txt`, …; `agents_out/_r3_media/vendor/init/*.rc`,
  `agents_out/_r3_media/vendor/{build.prop,default.prop,manifest.xml,ueventd.rc}`.
- `agents_out/_r3_phone/juniper_config.txt` (kernel config), `_r3_phone/dmesg_coldboot.txt` (no media lines).
- `/mnt/e/wsl/stock/ls_system.txt` (verifies absence of `move_widevine_data.sh`, presence of swcodec APEX + libcodec2*).
