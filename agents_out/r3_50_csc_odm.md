# R3-50 — Stock `csc` + `odm` deep-dive → what the crDroid-16 port carries, converts, drops

Host-only research (no adb). Date 2026-12-21. Sources (read-only): stock A5/A10 images + extracted tree
`E:\wsl\stock\{*.img,tree\}` (`V441A_OPN_U_A5_201208` super: system/product/vendor/csc), phone capture
`device_tree_extracted\`, B8/A11 OTA images in WSL `/root/b8/img` (now deleted after extraction; the B8
props were re-dumped to `/root/r350/b8` and are quoted below), AOSP `main` / LineageOS `23.2` build and
init sources fetched from android.googlesource.com and GitHub (local copies in `agents_out/_r3_50/`),
the `ginkgo` reference files in `agents_out/_r3_telephony/ginkgo/`, and the sibling reports
`r3_04_stock_inventory.md`, `r3_13_telephony.md`, `r3_17_gps_nfc.md`, `r3_26_crdroid16_build.md`.
WSL scratch used for the dex/init disasm (`/root/r350`, 79 MB) has been deleted; the load-bearing
excerpts are quoted inline. No file under `device_tree_extracted`, `device_tree_juniper` or the stock
trees was modified.

---

## 0. Bottom line

| Question | Answer |
|---|---|
| `csc` format / mount | **ext4** (4 KiB blocks, `shared_blocks`, UUID `c4ebfd6f-a431-5f13-9a18-8e93f89eb080`), a **real dynamic logical partition** in `super` (367,349,760 B = 350.3 MiB), mounted at `/csc` by `/vendor/etc/fstab.qcom` L39 `csc /csc ext4 ro,barrier=1,discard wait,logical` (second stage, dm-2, ro). **No `/system/csc` symlink** anywhere (system root has no `csc` entry). |
| What is in `csc` | **Only** two buyer variants of preinstalled apps + 2–3 feature XMLs + a `build.prop` symlink per variant. 32 files total: `OPN/` 147.9 MiB (7 Vsmart apps), `RUS/` 202.8 MiB (Yandex Browser 156.7 MiB, GooglePayRUS 34.7 MiB, VSmart_YandexApp 7.9 MiB, VinAccountRus 3.5 MiB). **No** customer.xml / contents.db / feature.xml / cscfeature / apns-conf / media / wallpapers / init scripts / .props. |
| How stock reads it | Vsmart-patched `init` reads the buyer code from `/sys/class/vsm/oeminfo/buyer_code` (fallback `ro.boot.buyercode`) and adds `/product/csc/%s/build.prop` **and** `/vendor/odm/csc/%s/build.prop` as the first property source `csc` (`ro.product.property_source_order=csc,odm,vendor,product,product_services,system`). Vsmart-patched `framework` exposes `Environment.getCscDirectory()` = `/csc/<ro.csc.carrier>`; patched `SystemConfig` reads `/csc/<carrier>/etc/{permissions,sysconfig}`; patched `PackageManagerService` scans `/csc/overlay` and `/csc/<carrier>/app` with `SCAN_AS_CSC` = 0x1000000. |
| `odm` format / mount | **Not a partition.** No `odm` in the super LP metadata (only system, product, vendor, csc) and no fstab line. ODM = directory `odm/` **inside `vendor.img`** (`/vendor/odm`), exposed at `/odm` by 10 symlinks in the system-image root: `/odm/{app,bin,etc,firmware,framework,lib,lib64,overlay,priv-app,usr} -> /vendor/odm/...`. Only `etc` resolves (only `odm/etc` exists in vendor.img); the other 9 are dangling. Live: `/odm/etc/vintf/manifest_nfc.xml` visible, `dev.mnt.blk.csc=dm-2`, nothing for odm. |
| What is in `odm` | 9 files: `etc/build.prop` (880 B), `etc/vintf/manifest_nfc.xml` (311 B), `etc/permissions/sku_nfc/` 4 feature XMLs, `csc/{OPN,RUS}/build.prop` (redundant copies of the product ones for the patched init's second path). **NFC HAL binary/libs/rc/sepolicy are NOT in odm** — they live in `/vendor` + `/system`. |
| What ODM does for NFC | Gates the whole NFC stack: cmdline `androidboot.nfc=true` → `ro.boot.nfc=true` → vendor `init.nfc.sec.rc` sets `persist.hardware.sku=nfc` + `ro.boot.product.hardware.sku=nfc` → VINTF loads **only** `/odm/etc/vintf/manifest_<sku>.xml` = `manifest_nfc.xml` (HIDL `android.hardware.nfc@1.2::INfc/default`; not declared in the vendor manifest) and SystemConfig loads `/odm/etc/permissions/sku_nfc/*`; `android.hardware.nfc@1.2-service.sec.rc` starts `nfc_hal_service` on `property:ro.boot.nfc=true`. |
| `csc` effect on telephony / VoLTE / APN | **None.** No APN, IMS, carrier-config, MCFG or feature-flag content in `csc` (APNs: `/system/etc/apns-conf.xml`, 837 KB, mcc 250; IMS: QTI stack in `/product`; see R3-13). The only carrier-adjacent CSC values are identity/locale/TZ props (`ro.csc.carrier=RUS`, `ru-RU`, `Europe/Moscow`, and for OPN two `ro.com.google.clientidbase.{ms,vs}` lines). |
| Port verdict | **Drop** the `csc` partition (367 MB; `csc` is not even a valid dynamic-partition name any more), **drop** its APKs/odex, **drop** product/csc + vendor/odm/csc prop overlays; **convert** the few RUS identity/locale/TZ props to device-tree props. **Keep** the 6 ODM NFC files + stock vendor NFC pieces exactly where they are: on crDroid-16/LineageOS-23.2 the stock `/vendor/odm` layout works unchanged because AOSP-16 `create_root_structure.mk` recreates the same `/odm/* -> /vendor/odm/*` symlinks in the new system image; the `ro.boot.product.hardware.sku=nfc` value is set by the stock vendor init rc and A16 init still honours it (allowed source, `exported_default_prop`, settable by `vendor_init`). No `odm` partition needed. |

---

## 1. `csc` partition (stock A5, 367,349,760 B)

### 1.1 Partition facts

| property | value | evidence |
|---|---|---|
| type | ext4, 4096 B blocks, 89,685 blocks (= 367,349,760 B), features incl. `shared_blocks`; UUID `c4ebfd6f-a431-5f13-9a18-8e93f89eb080`, volume name `csc`; inode count 96, free 14 (the rest = 32 files + 2 symlinks + dirs + reserved/root/lost+found) | `dumpe2fs` on `/root/stock/csc.img` (WSL, this session's scratch) |
| dynamic partition | partition `[2] csc` in group `qti_dynamic_partitions`, `attrs=0x1` (read-only), 1 linear extent 717,480 sectors, start sector 5,410,816 (byte 0xa5200000) | `device_tree_extracted/partitions/super_lp_metadata.txt` |
| super | 4,831,838,208 B; group max 4,827,643,904 B; 4 partitions: system 1,836,347,392 + product 945,614,848 + csc 367,349,760 + vendor 620,224,512 = 3,769,536,512 B (≈1.0 GiB free in the group) | same file |
| mount | `/vendor/etc/fstab.qcom` L39: `csc /csc ext4 ro,barrier=1,discard wait,logical` — **no `first_stage_mount`** → mounted at second stage by init; live `/dev/block/dm-2 /csc ext4 ro` in `proc_mounts.txt`; `df`: `/dev/block/dm-2 350M 349M 1.0M 100% /csc`; `dev.mnt.blk.csc=dm-2` | `device_tree_extracted/fstab/fstab.qcom`, `partitions/proc_mounts.txt`, `partitions/df.txt`, `props/getprop_root.txt` |
| other access paths | **none**. System-image root has no `csc` entry (`links_system.txt`); the `OPN/build.prop` and `RUS/build.prop` entries inside the csc partition are **symlinks to `/product/csc/<variant>/build.prop`** (`links_csc.txt`) — the real files are in `product.img` (see 2.5) | `ls_csc.txt`, `links_csc.txt`, `links_system.txt` |
| SELinux labels | all csc files carry `u:object_r:system_file:s0` (xattr checked on `/OPN`, `/OPN/app`, apks, permission xml, `/RUS/app`) | `getfattr` via debugfs in WSL |
| fill | logical file sizes sum to 367,669,244 B (350.6 MiB) > partition size 367,349,760 B — it only fits because of ext4 `shared_blocks` dedupe; `df` shows 349M used, 1.0M free | `ls_csc.txt`, `df.txt` |

Note: the partition is exactly the stock `BOARD_CSCIMAGE_PARTITION_SIZE` seen in the TWRP tree
(`device_tree_juniper/BoardConfig.mk` L69/L78/L88). `BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST`
cannot contain it in a modern build: `build/make/core/config.mk:907: error: ... contains invalid
partition name csc. Valid names are system vendor system_ext odm vendor_dlkm` (hit while building
TWRP, `r2_01_wsl2_twrp_build.md` §3.2).

### 1.2 Directory tree and sizes (every file, from `E:\wsl\stock\ls_csc.txt`)

```
/csc/                                (ext4 root, 4096)
├── lost+found/                      (empty)
├── OPN/                             (dir, uid 0 gid 2000, 4096)         147.9 MiB / 22 files
│   ├── build.prop -> /product/csc/OPN/build.prop   (symlink, 0 B)
│   ├── app/
│   │   ├── ThemeWidget/    ThemeWidget.apk        5,836,645   + oat/arm64/{ThemeWidget.odex 74,672; .vdex 22,858}
│   │   ├── VBoardOPN/      VBoardOPN.apk        61,902,818   + oat/arm64/{.odex 173,672; .vdex 64,628}
│   │   ├── VDefense/       VDefense.apk         60,669,646   + oat/arm64/{.odex 83,464; .vdex 29,355}
│   │   ├── VinAccount/     VinAccount.apk        6,744,250   + oat/arm64/{.odex 120,056; .vdex 32,720}
│   │   ├── VinWeather/     VinWeather.apk        8,673,096   + oat/arm64/{.odex 144,632; .vdex 32,393}
│   │   ├── vlocksim/       vlocksim.apk          3,336,555   + oat/arm64/{.odex 46,000; .vdex 21,132}
│   │   └── VsmartSolutions/ VsmartSolutions.apk  6,887,283   + oat/arm64/{.odex 119,728; .vdex 30,503}
│   └── etc/permissions/net.vsmart.feature_query.xml   1,820
└── RUS/                             (dir, uid 0 gid 2000, 4096)         202.8 MiB / 10 files
    ├── build.prop -> /product/csc/RUS/build.prop   (symlink, 0 B)
    ├── app/
    │   ├── GooglePayRUS/   GooglePayRUS.apk      19,139,283   + oat/arm64/{.odex 386,032; .vdex 16,868,008}
    │   ├── VinAccountRus/  VinAccountRus.apk      3,573,394   + oat/arm64/{.odex 50,424; .vdex 22,431}
    │   ├── VSmart_YandexApp/ VSmart_YandexApp.apk 8,292,034   (no oat)
    │   └── Yandex_Browser/ Yandex_Browser.apk   164,287,665   (no oat)
    └── etc/permissions/
        ├── com.google.android.feature.RU.xml          227
        └── net.vsmart.feature_query.xml             1,820
```

- Every file is mode 0644, uid 0 gid 0; dirs uid 0 gid 2000 (`system` group). Only two top-level
  variants exist: **OPN** (open/Vietnam) and **RUS** (Russia).
- There is **no** `etc/sysconfig`, no `etc/permissions` beyond the 2 XMLs, no `overlay/`, no `media/`,
  no `.apk` under any other name, no hidden files.
- `net.vsmart.feature_query.xml` (both variants, identical 1,820 B): `<permissions>` with feature
  names `net.vsmart.feature_query`, `net.vsmart.vprivacyshape`, `net.vsmart.vinservice`,
  `net.vsmart.antispy`, `net.vsmart.privatespace.allowscreenrecord`, `net.vsmart.vsecurereading`,
  `net.vmsart.vsecurereading.vsecurereading.newlib` (typo `vmsart` in stock), `net.vsmart.vintzservice`,
  `net.vsmart.vdefense.findmyphone.disable`, `net.vsmart.fliptolock`, `net.vsmart.privatespace`.
  Several other candidate features are commented out ("is not enable").
- `com.google.android.feature.RU.xml` (RUS only): `<feature name="com.google.android.feature.RU"/>`
  (Chrome Search Widget for Russia).
- **What is absent** (all checked against the full 32-entry file list): `customer.xml`, `contents.db`,
  `feature.xml`, `cscfeature.xml`, `apns-conf.xml`, `sales_code.dat`, any `.prop` other than the
  `build.prop` symlinks, any `init*.rc`, any media/wallpaper/ringtone, any overlay APK, any `etc/sysconfig`.

### 1.3 How stock Android 10 reads the CSC (the Vsmart patches)

Stock `system/bin/init` is **patched** (strings from `/root/r350/init.bin`, dumped from `system.img`):

```
"ro.product.property_source_order"
"csc,product,product_services,odm,vendor,system"          (patched default)
"Failed to read buyer code file '/sys/class/vsm/oeminfo/buyer_code'"
"/sys/class/vsm/oeminfo/buyer_code"
"ro.boot.buyercode"
"Value of buyer code is empty"
"/product/csc/%s/build.prop"
"/vendor/odm/csc/%s/build.prop"
"Found unexpected source in ro.product.property_source_order; using the default property source order"
```

- The buyer code is `RUS` on this phone: cmdline `androidboot.buyercode=RUS` and live
  `ro.boot.buyercode=RUS`; `/sys/class/vsm/oeminfo/buyer_code` is chowned `system:system 0664` by
  vendor `init.target.rc` L171-172.
- The patched init adds the per-buyer `build.prop` files as source **`csc`**, then honours
  `ro.product.property_source_order`. `system/system/build.prop` sets it twice — L252
  `odm,vendor,product,product_services,system` and L284 `csc,odm,vendor,product,product_services,system`
  (the later definition wins) → `ro.product.csc.*` is the first source for `ro.product.{brand,device,
  manufacturer,model,name}`, and the csc file's `ro.build.*`, `ro.csc.*`, `ro.odm.*`, `ro.vendor.*`,
  `ro.product.*`, `ro.system.*`, `ro.bootimage.*` values are loaded. Live result:
  `ro.csc.carrier=RUS`, `ro.product.name=juniper_rus`, `ro.build.fingerprint=vsmart/juniper_rus/...`.
- Patched `framework.jar` (`android.os.Environment`): `DIR_CSC_ROOT` = `/csc` (env override
  `CSC_ROOT`), `getCscDirectory()` returns `/csc/<ro.csc.carrier>`.
- Patched `services.jar` (`com.android.server.SystemConfig.<init>`, disasm excerpt):
  after `/system/etc/{sysconfig,permissions}`, `/vendor/...`, `/odm/etc/{permissions,sysconfig}`,
  `/odm/etc/{permissions,sysconfig}/sku_<ro.boot.product.hardware.sku>`, `/oem`, `/product`,
  `/product_services` it calls `Environment.getCscDirectory()` twice and reads
  `<csc>/etc/permissions` and `<csc>/etc/sysconfig` (calls at bytecode 0x1ff and 0x20f) — so
  `/csc/RUS/etc/permissions/*.xml` are registered as system features.
- Patched `services.jar` (`PackageManagerService.<init>`): after the overlay dirs
  `/vendor/overlay`, `/product/overlay` (0x200000), `/product_services/overlay` (0x400000),
  `/csc/overlay` (**0x1000000 = SCAN_AS_CSC**, bytecode 0x55d-0x570), `/odm/overlay` (0x800000),
  `/oem/overlay` (0x80000), it scans `getProductServicesDirectory()/app`, then
  `new File(Environment.getCscDirectory(), "app")` with the same 0x1000000 flag (bytecode 0x77a-0x79f).
  So CSC APKs are installed as "CSC apps" (uninstallable, flagged) at boot. `/csc/overlay` does not
  exist in this build.

Summary: the CSC partition is **app payload + feature flags** for the buyer variant; its property
overlay lives in `product.img` and its only framework coupling is the three patches above.

### 1.4 CSC property overlay: `/product/csc/{OPN,RUS}/build.prop` (also mirrored in `/vendor/odm/csc/`)

Sizes: OPN 2,896 B (copy in `vendor/odm/csc/OPN` 2,593 B), RUS 2,754 B (copy 2,578 B). The
`vendor/odm/csc` copies are the same file **minus** the trailing `vendor/vinsmart/csc/juniper/juniper_open/
<variant>/system.prop` block (RUS block is only comments; OPN block adds two Google client-ID lines).

| key | RUS (this phone) | OPN |
|---|---|---|
| `ro.csc.carrier` | `RUS` | `OPN` |
| `ro.build.version.incremental` / `ro.csc.build.version.incremental` | `V441E_RUS_U_A5_201208` | `V441A_OPN_U_A5_201208` |
| `ro.build.flavor` | `juniper_rus-user` | `juniper_open-user` |
| `ro.build.fingerprint`, `ro.csc.build.fingerprint`, `ro.odm.build.fingerprint`, `ro.vendor.build.fingerprint`, `ro.product.build.fingerprint`, `ro.system.build.fingerprint`, `ro.bootimage.build.fingerprint` | `vsmart/juniper_rus/juniper:10/QKQ1.200603.001/V441E_RUS_U_A5_201208:user/release-keys` | `.../juniper_open/...V441A_OPN_U_A5_201208...` |
| `ro.csc.build.date{,utc}`, `ro.*.build.date{,utc}` | `Tue Dec  8 17:46:57 +07 2020` / `1607424417` | same |
| `ro.product.csc.*`, `ro.product.odm.*`, `ro.product.vendor.*`, `ro.product.product.*`, `ro.product.system.*` (brand/device/manufacturer/model/name) | `vsmart` / `juniper` / `vsmart` / `Joy 4` / **`juniper_rus`** | `vsmart` / `juniper` / `vsmart` / `Joy 4` / **`juniper_open`** |
| `ro.product.locale` | **`ru-RU`** | `en-US` |
| `persist.sys.timezone` | **`Europe/Moscow`** | `Asia/Ho_Chi_Minh` |
| `ro.com.google.clientidbase.ms`, `.vs` | — (absent) | **`android-vsmart-rvo2`** (both) |

System-side defaults that stay for both (from `system/system/build.prop`): `ro.com.google.clientidbase=
android-vsmart` (L278), `ro.product.property_source_order=...` (L252/284), `ro.nfc.port=I2C` (L200),
`ro.boot.hardware.nfc=false` (L263, a Vsmart hook prop — only the vendor property_contexts labels it,
no in-tree reader found). Live getprop confirms all RUS values (`ro.product.csc.name=juniper_rus`,
`ro.product.name=juniper_rus`, `ro.product.locale=ru-RU`, `persist.sys.locale=ru-RU`,
`ro.com.google.clientidbase=android-vsmart`; user had changed the TZ to `Asia/Almaty`).

### 1.5 ODM-side CSC duplicates (`/vendor/odm/csc/{OPN,RUS}/build.prop`)

Read by the patched init's second path `/vendor/odm/csc/%s/build.prop`; they exist only so both
possible source files exist in the two partitions. Neither is needed by crDroid (no `csc` source).

---

## 2. `odm` on stock A5 (not a partition — `/vendor/odm` inside `vendor.img`)

### 2.1 Where it is and how it is exposed

- Super LP metadata lists **only** `system`, `product`, `csc`, `vendor` — there is **no `odm`**.
- `vendor.img` (620,224,512 B) contains an `odm/` directory at its root (= `/vendor/odm` at runtime).
  Content (complete, from `ls_vendor.txt` L3476-3483):

| path inside `vendor.img` (= `/vendor/odm/...`) | size | purpose |
|---|---|---|
| `odm/etc/build.prop` | 880 | ODM build.prop: `ro.odm.product.cpu.abilist{32,64}`, `ro.odm.build.{date,date.utc,fingerprint,id,tags,type,version.incremental}`, `ro.product.odm.{brand,device,manufacturer,model,name}` (vsmart/juniper/Joy 4/juniper_open, A5 OPN fingerprint), `ro.vendor.qti.va_odm.support=1` |
| `odm/etc/vintf/manifest_nfc.xml` | 311 | **the only VINTF declaration of NFC** (see 2.3) |
| `odm/etc/permissions/sku_nfc/android.hardware.nfc.xml` | 921 | features `android.hardware.nfc`, `android.hardware.nfc.any` |
| `odm/etc/permissions/sku_nfc/android.hardware.nfc.hce.xml` | 888 | `android.hardware.nfc.hce`, `android.hardware.nfc.any` |
| `odm/etc/permissions/sku_nfc/android.hardware.nfc.hcef.xml` | 891 | `android.hardware.nfc.hcef`, `android.hardware.nfc.any` |
| `odm/etc/permissions/sku_nfc/android.software.nfc.beam.xml` | 872 | `android.sofware.nfc.beam` — **stock typo (missing `t`)**, correct AOSP name is `android.software.nfc.beam` |
| `odm/csc/OPN/build.prop` | 2,593 | duplicate of product/csc/OPN (see 1.5) |
| `odm/csc/RUS/build.prop` | 2,578 | duplicate of product/csc/RUS (see 1.5) |

- **Exposure at `/odm`**: the system image root contains a real dir `odm/` with 10 symlinks
  (`links_system.txt` L8-17): `odm/{app,bin,etc,firmware,framework,lib,lib64,overlay,priv-app,usr} ->
  /vendor/odm/<same>`. Only `odm/etc` resolves (only `etc/` exists in vendor.img's odm); the rest are
  dangling. There is no fstab entry, no mount point, no dm device for `/odm`.
- Nothing else ODM-specific exists: **no** ODM libs/firmware/apps/bin/overlay/usr in `vendor.img`
  (`odm/` has only `etc/` + `csc/`). The NFC HAL and its deps live in `/vendor` (`bin/hw/
  android.hardware.nfc@1.2-service.sec`, `lib64/nfc_nci_sec.so`, `lib/nfc_nci_sec.so`,
  `etc/libnfc-nci.conf`, `etc/libnfc-sec-vendor.conf`, `etc/init/init.nfc.sec.rc`,
  `etc/init/android.hardware.nfc@1.2-service.sec.rc`) and `/system` (`system/app/NfcSec/NfcSec.apk`,
  `lib64/libnfc_sec_jni.so`, `libnfc-sec.so`, HIDL `android.hardware.nfc@1.{0,1,2}.so` + vndk-29 copies).

### 2.2 `manifest_nfc.xml` (exact content)

```xml
<manifest version="1.0" type="device">
    <hal format="hidl">
        <name>android.hardware.nfc</name>
        <transport>hwbinder</transport>
        <version>1.2</version>
        <interface>
            <name>INfc</name>
            <instance>default</instance>
        </interface>
    </hal>
</manifest>
```

(No `target-level`; the vendor manifest `/vendor/etc/vintf/manifest.xml` and the legacy
`/vendor/manifest.xml` do **not** declare `android.hardware.nfc` — the ODM SKU manifest is the only
source. The legacy manifest has an NFC stanza commented out.)

### 2.3 NFC SKU gating chain (live-verified on the phone)

1. Bootloader cmdline: `androidboot.nfc=true` → `ro.boot.nfc=true` (also `ro.boot.product.hardware.sku`
   is **not** on the cmdline — the rc sets it). `ro.boot.buyercode=RUS` is on the cmdline too.
2. Vendor `/vendor/etc/init/init.nfc.sec.rc`:
   ```
   on post-fs-data
       mkdir /data/nfc
       chown nfc nfc /dev/sec-nfc ; chmod 0770 /dev/sec-nfc
       chown nfc nfc /data/nfc    ; chmod 0770 /data/nfc
   on init && property:ro.boot.nfc=true
       setprop persist.hardware.sku nfc
       setprop ro.boot.product.hardware.sku nfc
   ```
3. Vendor `/vendor/etc/init/android.hardware.nfc@1.2-service.sec.rc`: service `nfc_hal_service
   /vendor/bin/hw/android.hardware.nfc@1.2-service.sec` (class hal, user nfc, group nfc, disabled),
   `on property:ro.boot.nfc=true start nfc_hal_service`.
4. VINTF: `ro.boot.product.hardware.sku` → `VintfObject::fetchOdmHalManifest()` loads
   `/odm/etc/vintf/manifest_<sku>.xml` → `manifest_nfc.xml` (priority: manifest_<sku>.xml,
   manifest.xml, legacy `manifest_<sku>.xml`, legacy manifest.xml). Android-16 code in
   `agents_out/_r3_telephony/ginkgo/VintfObject.cpp` L386-428 confirms this is unchanged.
5. SystemConfig: `ro.boot.product.hardware.sku` → `/odm/etc/permissions/sku_<sku>/*.xml` (stock
   SystemConfig disasm reads the same `sku_` dirs; A16 `SystemConfig.java` does the same). The four
   `sku_nfc` files add the NFC features to PackageManager.
6. Live getprop: `ro.boot.nfc=true`, `ro.boot.product.hardware.sku=nfc`, `persist.hardware.sku=nfc`,
   `ro.boot.hardware.nfc=false` (stock system hook), `init.svc.nfc_hal_service=running`,
   `nfc.initialized=true`.

Vendor sepolicy labels the SKU prop and NFC props: `vendor_property_contexts` L178
`ro.boot.hardware.nfc u:object_r:vendor_nfcHW_prop:s0` (there is **no** explicit `ro.csc.*` or
`ro.boot.product.hardware.sku` line in the stock vendor contexts — `ro.boot.product.hardware.sku` is
labelled by the **platform** (A16: `exported_default_prop`, `system/sepolicy/private/property_contexts`
L1356), which `vendor_init` may set, A16 `private/vendor_init.te` L286
`set_prop(vendor_init, exported_default_prop)`). `vendor_hwservice_contexts` has
`android.hardware.nfc::INfc u:object_r:hal_nfc_hwservice:s0`.

---

## 3. B8 (Android 11 VOS 4.0) reference — what Vsmart itself did one year later

B8 = `V441A_OPN_U_B8_210521` (RKQ1.201105.002, SDK 30), super = `system, vendor, product, system_ext`
**only — no `csc`, no `odm`**. Extracted to WSL `/root/b8/img` (now removed; props quoted from the
re-dump in `/root/r350/b8`, also deleted).

| item | A5 (Android 10) | B8 (Android 11) |
|---|---|---|
| `csc` partition | present (system/product/vendor/csc) | **removed** (super: system/vendor/product/system_ext) |
| `/product/csc/<variant>` | OPN/RUS props | none (no `csc` dir in product) |
| patched init buyer code | yes (strings above) | **no** (`b8_init.bin` has no `buyer_code`/`csc` strings) |
| `ro.product.property_source_order` | `csc,odm,vendor,product,product_services,system` | `odm,vendor,product,system_ext,system` |
| identity | juniper_open (OPN) via csc | `ro.product.*.name=juniper_open` in each partition's build.prop; `ro.product.locale=en-US`, `persist.sys.timezone=Asia/Ho_Chi_Minh`, **`ro.com.google.clientidbase.ms/vs=android-vsmart-rvo2` moved into system build.prop** |
| ODM | `/vendor/odm/etc/vintf/manifest_nfc.xml` (NFC 1.2) + `sku_nfc/*` + `etc/build.prop` + `csc/*` | `/vendor/odm/etc/vintf/manifest_nonnfc.xml` (249 B, `<manifest version="2.0" type="device" target-level="4"><hal format="hidl" override="true"><name>android.hardware.nfc</name>…`) — **a `override="true"` stub that removes the NFC HAL**; `odm/etc/build.prop` same shape (A11 values, `ro.vendor.qti.va_odm.support=1`); no `sku_nfc` permissions, no `csc/` |
| NFC | present (HK SKU) | absent (B8 build is the non-NFC Vietnam variant; no `init.nfc.sec.rc`, `nfc_hal_service` not in vendor) |

Take-aways: (a) Vsmart itself dropped the CSC partition/property source in A11 — the variant props
became plain product/system props; (b) ODM stayed `/vendor/odm` inside vendor.img and stayed the SKU
gate (NFC on ↔ non-NFC stub); (c) nothing in B8 suggests CSC ever held telephony/APN config.

---

## 4. How crDroid 16 / LineageOS 23.2 (Android 16) handles these things

Local copies of the fetched sources are in `agents_out/_r3_50/`:
`_r3_50_property_service.cpp` (AOSP main, `system/core/init/property_service.cpp`),
`_r3_50_create_root_structure.mk` (AOSP main), `_r3_50_los_root_structure.mk` (LineageOS
`android_system_core` `lineage-23.2`), `_r3_50_sysprop.mk`, `_r3_50_post_process_props.py`.

### 4.1 There is no CSC support

- LineageOS/crDroid have **no** `/csc` mount, no `Environment.getCscDirectory()`, no `SCAN_AS_CSC`
  scan, no `csc` property source, no buyer-code init patch. The stock `framework.jar`/`services.jar`
  patches do not exist upstream.
- A16 init's property source order accepts only `odm, product, system_ext, system, vendor`
  (`property_service.cpp` `RO_PRODUCT_PROPS_ALLOWED_SOURCES`); default order is
  `product,odm,vendor,system_ext,system`. The stock string
  `csc,odm,vendor,product,product_services,system` would hit
  `Found unexpected source in ro.product.property_source_order; using the default property source order`
  and be discarded. So carrying the stock `property_source_order`/`product/csc` props is pointless.
- If `ro.product.{brand,device,manufacturer,model,name}` are **explicitly** set (non-empty after
  all build.prop files load), init keeps them and skips its derive-from-partition step
  (`property_service.cpp` L906-911: `if (!base_prop_val.empty()) continue;`). This is the door for
  forcing `ro.product.name=juniper_rus` without any csc source.
- In A16 the `ro.product.<part>.*` values are generated by `sysprop.mk` as `PRODUCT_BRAND` /
  `PRODUCT_MANUFACTURER` / `PRODUCT_MODEL` / `TARGET_DEVICE` / `TARGET_PRODUCT` (= `PRODUCT_NAME`),
  per partition; `ro.build.fingerprint` is derived by init from the merged identity + build
  props (unless set). Stock per-partition fingerprints (`ro.odm.build.fingerprint` etc.) are not
  used for that derivation.

### 4.2 `/odm` works without an `odm` partition — the AOSP-16 system image recreates the stock symlinks

`system/core/rootdir/create_root_structure.mk` (AOSP main; identical in LineageOS 23.2; included by
`build/make/core/main.mk` L292 — AOSP main L316) runs:

```
mkdir -p $(TARGET_ROOT_OUT)/odm
ln -sf /vendor/odm/app      $(TARGET_ROOT_OUT)/odm/app
ln -sf /vendor/odm/bin      $(TARGET_ROOT_OUT)/odm/bin
ln -sf /vendor/odm/etc      $(TARGET_ROOT_OUT)/odm/etc
ln -sf /vendor/odm/firmware $(TARGET_ROOT_OUT)/odm/firmware
ln -sf /vendor/odm/framework $(TARGET_ROOT_OUT)/odm/framework
ln -sf /vendor/odm/lib      $(TARGET_ROOT_OUT)/odm/lib
ln -sf /vendor/odm/lib64    $(TARGET_ROOT_OUT)/odm/lib64
ln -sf /vendor/odm/overlay  $(TARGET_ROOT_OUT)/odm/overlay
ln -sf /vendor/odm/priv-app $(TARGET_ROOT_OUT)/odm/priv-app
ln -sf /vendor/odm/usr      $(TARGET_ROOT_OUT)/odm/usr
```

…which is **byte-for-byte the same layout stock A5 used** (`links_system.txt` L8-17). So provided no
`odm` partition is mounted over `/odm` (juniper: none, don't add one), keeping the stock vendor
content makes `/odm/etc/vintf/manifest_nfc.xml` and `/odm/etc/permissions/sku_nfc/` resolve for
A16 libvintf / SystemConfig with zero extra work.

Also: A16 init still loads `/odm/etc/build.prop` — `load_properties_from_partition("odm", 28)` tries
`/<part>/etc/build.prop` first (canonical S+ location). With the stock `/vendor/odm/etc/build.prop`
present, init will load its `ro.product.odm.*` (juniper_open) and `ro.odm.build.*` (A5 OPN) values.
With the default source order (`product` first) merged `ro.product.*` is unaffected, and
`ro.build.fingerprint` is not derived from `ro.odm.build.fingerprint` — harmless. If you prefer no
stale stock props, replace `odm/etc/build.prop` when building vendor (or drop it), or use
`TARGET_ODM_PROP` if you ever create a real odm partition.

### 4.3 The ginkgo (SM6125, LineageOS 23.2) precedent

`agents_out/_r3_telephony/ginkgo/` (Redmi Note 8 `ginkgo`/`willow`):

- `BoardConfig.mk` L35-36: `ODM_MANIFEST_WILLOW_FILES := $(DEVICE_PATH)/manifest_willow.xml`,
  `ODM_MANIFEST_SKUS += willow`; `manifest_willow.xml` is **identical** to juniper's
  `manifest_nfc.xml` (same 311 B HIDL nfc 1.2 stanza).
- `device.mk` L61-66: copies the AOSP `frameworks/native/data/etc/` NFC XMLs
  (`android.hardware.nfc.xml`, `.hce.xml`, `.hcef.xml`, `com.android.nfc_extras.xml`, `com.nxp.mifare.xml`,
  `android.hardware.nfc.uicc.xml`) to `$(TARGET_COPY_OUT_ODM)/etc/permissions/sku_willow/`.
- `common/BoardConfigCommon.mk` L90 `TARGET_ODM_PROP += $(COMMON_PATH)/odm.prop`;
  `common/proprietary-files.txt` L471 `odm/etc/media_profiles_V1_0.xml`.
- ginkgo **has** a real `odm` partition (SKU mechanism via `ODM_MANIFEST_SKUS`), unlike juniper. The
  SKU *pattern* is the same; for juniper we keep the files in `vendor/odm/...` (stock layout) and do
  not create an odm partition.

### 4.4 Dynamic partitions in crDroid 16

Valid partition names: `system vendor system_ext odm vendor_dlkm` (config.mk:907). So a `csc` image
cannot be produced at all. Plan from `r3_04` §5.1: `BOARD_SUPER_PARTITION_SIZE := 4831838208`,
group `qti_dynamic_partitions` max `4827643904`, partitions `system product vendor` (drop `csc`).
Dropping csc frees 367,349,760 B inside the group (stock logical sum 3.77 GB → 3.40 GB); if an
`odm` partition were ever wanted it would fit trivially, but it is not needed (4.2).

### 4.5 extract_utils (LineageOS 23.2 `extract_utils`) and `odm/` blobs

`extract_utils/file.py` accepts `src:dst` (the `:dst` sets the install path/partition);
`extract_utils/makefiles.py` L646 installs to `$(TARGET_COPY_OUT_<PARTITION>)` of the **dst** first
component; `extract_utils/bp_builder.py` L56 maps partition `odm` → `device_specific: true`. So in
the stock-vendor proprietary-files list the ODM files must be written with an explicit vendor
destination, otherwise they would be aimed at `out/.../odm/...` and never reach the device:

```
odm/etc/vintf/manifest_nfc.xml:vendor/odm/etc/vintf/manifest_nfc.xml
odm/etc/permissions/sku_nfc/android.hardware.nfc.xml:vendor/odm/etc/permissions/sku_nfc/android.hardware.nfc.xml
odm/etc/permissions/sku_nfc/android.hardware.nfc.hce.xml:vendor/odm/etc/permissions/sku_nfc/android.hardware.nfc.hce.xml
odm/etc/permissions/sku_nfc/android.hardware.nfc.hcef.xml:vendor/odm/etc/permissions/sku_nfc/android.hardware.nfc.hcef.xml
odm/etc/permissions/sku_nfc/android.software.nfc.beam.xml:vendor/odm/etc/permissions/sku_nfc/android.software.nfc.beam.xml
# optional: odm/etc/build.prop:vendor/odm/etc/build.prop
```

(or plain `PRODUCT_COPY_FILES` from the device tree with destination
`$(TARGET_COPY_OUT_VENDOR)/odm/...`).

---

## 5. Port decision list (crDroid 16, juniper, RUS buyer + NFC SKU)

### 5.1 DROP

| item | stock location / size | why |
|---|---|---|
| the whole `csc` logical partition | super, 367,349,760 B | no reader in crDroid (no csc property source, no `getCscDirectory`, no `SCAN_AS_CSC`); invalid dynamic-partition name; remove the `csc` line from the port fstab (the TWRP tree's `recovery/root/system/etc/recovery.fstab` still lists it — drop it there for the crDroid fstab). The stock `/vendor/etc/fstab.qcom` inside vendor.img is not the first-stage fstab of the new build, but do not copy the `csc` line into the device fstab. |
| 7 OPN apps + their odex/vdex | `/csc/OPN/app/*`, 147.9 MiB | Vsmart/Vietnam bloat (VBoardOPN 59.3 MiB, VDefense 58.0 MiB, VinWeather, VinAccount, VsmartSolutions, ThemeWidget, vlocksim). A10 APKs with A10 odex; not needed. |
| 4 RUS apps | `/csc/RUS/app/*`, 202.8 MiB | Yandex_Browser.apk 156.7 MiB, GooglePayRUS 34.7 MiB, VSmart_YandexApp 7.9 MiB, VinAccountRus 3.5 MiB. Optional prebuilts at most (they are plain APKs; Yandex Browser and VSmart_YandexApp are not even pre-opted); do **not** carry the A10 odex/vdex. |
| `/product/csc/{OPN,RUS}/build.prop` (2 files, 5,650 B) and the `csc/` dir | product.img | not read without the patched init; values are converted below. |
| `/vendor/odm/csc/{OPN,RUS}/build.prop` | vendor.img `odm/csc/`, 5,171 B | stock-init-only duplicates; nothing in crDroid reads them. |
| CSC feature XMLs | `net.vsmart.feature_query.xml` (2 copies), `com.google.android.feature.RU.xml` | only meaningful to the Vsmart apps (gone); not read by crDroid's SystemConfig (`/csc/...` is not scanned). Do not ship unless Vsmart apps are re-added. |
| variable/fingerprint noise | `ro.build.*`/`ro.*.build.fingerprint`/`ro.csc.build.*`/`ro.bootimage.build.*` from the csc props | crDroid generates its own build id/fingerprint; do not overwrite them with the Android-10 RUS fingerprint. |

### 5.2 KEEP (must stay byte-identical in the stock vendor content)

| item | stock location | why / what carries it |
|---|---|---|
| `manifest_nfc.xml` (HIDL nfc 1.2 `INfc/default`) | `vendor.img` `odm/etc/vintf/manifest_nfc.xml` = `/odm/etc/vintf/manifest_nfc.xml` | the only VINTF declaration of NFC; loaded only via SKU path `manifest_nfc.xml` |
| 4 `sku_nfc` permission XMLs | `vendor.img` `odm/etc/permissions/sku_nfc/*` | `android.hardware.nfc`, `.hce`, `.hcef` (+ `android.hardware.nfc.any`), beam. **Fix the stock typo** `android.sofware.nfc.beam` → `android.software.nfc.beam` (or replace all four by the AOSP `frameworks/native/data/etc/` originals, ginkgo-style; then maybe add `android.hardware.nfc.uicc`? — stock has no eSE/UICC NFC, so no) |
| SKU gating rc + service rc | `/vendor/etc/init/init.nfc.sec.rc`, `/vendor/etc/init/android.hardware.nfc@1.2-service.sec.rc` | sets `ro.boot.product.hardware.sku=nfc` from `ro.boot.nfc=true`; starts `nfc_hal_service`. A16: source `odm` is allowed, prop is `exported_default_prop`, `vendor_init` may set it |
| NFC HAL + libs + conf + sepolicy | `/vendor/bin/hw/android.hardware.nfc@1.2-service.sec`, `/vendor/lib(64)/nfc_nci_sec.so`, `vendor/etc/libnfc-nci.conf`, `libnfc-sec-vendor.conf`, `vendor_property_contexts` L178, `vendor_hwservice_contexts` | the actual NFC stack (see R3-17). Stays as part of the stock vendor content (blobs list / vendor image). |
| boot cmdline `androidboot.nfc=true`, `androidboot.buyercode=RUS` | bootloader (not ROM) | `ro.boot.nfc=true` drives the chain; do not override in the new boot img cmdline |
| `ro.nfc.port=I2C` (stock **system** build.prop L200 only; live `ro.nfc.port=I2C`) | not in vendor build.prop | no reader for the string found in vendor bin/lib/etc or framework/NfcSec (the NFC stack reads `/vendor/etc/libnfc-nci.conf`); carry as a cosmetic `PRODUCT_SYSTEM_PROPERTIES` line if wanted |
| `odm/etc/build.prop` (optional) | `vendor.img` `odm/etc/build.prop` | loaded by A16 init via `/odm/etc/build.prop`; harmless stock values (juniper_open/A5 OPN `ro.odm.build.*`). Keep if the stock vendor is kept as-is; otherwise drop or rewrite. Its `ro.vendor.qti.va_odm.support=1` has no in-tree reader (grep over system/vendor/product found only the prop file itself) — carry as a cosmetic prop if the file is kept. |

### 5.3 CONVERT to device-tree properties (no csc, no stock init/framework)

The phone is the **RUS** buyer (`androidboot.buyercode=RUS`, live `ro.csc.carrier=RUS`) with NFC
(`androidboot.nfc=true`). crDroid cannot select a variant at runtime, so bake the RUS identity in.
Suggested `device/vsmart/juniper/device.mk` (verify against the final crDroid-16 tree):

```make
# identity (stock RUS CSC values; PRODUCT_NAME stays the lunch target)
PRODUCT_DEVICE := juniper
PRODUCT_NAME := lineage_juniper
PRODUCT_MODEL := Joy 4
PRODUCT_BRAND := vsmart
PRODUCT_MANUFACTURER := vsmart
PRODUCT_SHIPPING_API_LEVEL := 29

# stock /product/csc/RUS/build.prop values, converted (crDroid has no csc source)
PRODUCT_SYSTEM_PROPERTIES += \
    ro.product.name=juniper_rus \
    ro.product.locale=ru-RU \
    ro.csc.carrier=RUS \
    persist.sys.timezone=Europe/Moscow \
    ro.com.google.clientidbase=android-vsmart
```

- `ro.product.name=juniper_rus`: explicit `ro.product.name` survives A16 init's derive step
  (property_service.cpp L906-911). If the build system already emits `ro.product.name` (or
  `post_process_props` reports a duplicate), drop this line — it is cosmetic (no hardware/telephony
  dependency); `lineage_juniper` is the normal Lineage value.
- `ro.product.locale`, `persist.sys.timezone`: defaults only; the user's locale/TZ overrides them
  anyway (live phone had `Asia/Almaty`).
- `ro.csc.carrier=RUS`: no crDroid reader; only for legacy Vsmart apps/scripts that may check it.
  It is unlabeled in stock vendor contexts too; init can set it from build.prop.
- Google client-ID: RUS had only the system default `ro.com.google.clientidbase=android-vsmart`
  (no `.ms/.vs`; those two `android-vsmart-rvo2` lines are **OPN only** — if you ever build the OPN
  variant, add them to `PRODUCT_SYSTEM_PROPERTIES`, as Vsmart itself did in B8).
- Do **not** set `ro.product.property_source_order` (A16 rejects `csc`/`product_services` and logs
  an error, then uses the default order).
- Optional stock hook props (from stock system build.prop, cosmetic — no in-tree reader found):
  `ro.nfc.port=I2C` (L200) and `ro.boot.hardware.nfc=false` (L263, vendor property context
  `vendor_nfcHW_prop`). Carry them in `PRODUCT_SYSTEM_PROPERTIES` only if some stock app misbehaves
  without them.

### 5.4 NFC port checklist (what to verify after the first boot)

1. `getprop ro.boot.product.hardware.sku` → `nfc` (set by stock vendor `init.nfc.sec.rc` on
   `ro.boot.nfc=true`; A16 allows `vendor_init` → `exported_default_prop`).
2. `ls -l /odm/etc/vintf/manifest_nfc.xml` resolves (A16 `create_root_structure.mk` symlink →
   `/vendor/odm/etc/...`), `getprop init.svc.nfc_hal_service` → `running`, `getprop nfc.initialized`
   → `true` (if the driver `sec_nfc` is present in the kernel — R3-17/R3-02 kernel item).
3. `adb shell dumpsys package` / `pm list features | grep nfc` → `android.hardware.nfc`,
   `.hce`, `.hcef`, `android.software.nfc.beam` (after the typo fix).
4. `checkvintf`-equivalent: no VINTF error about `android.hardware.nfc` (SKU manifest), and no
   "unexpected source" log line in `logcat -b all | grep property_source_order`.
5. Confirm `ro.product.name`, `ro.product.locale`, `persist.sys.timezone` after boot; `ro.csc.carrier`
   if set.
6. Confirm the device fstab has no `csc` entry and the LP metadata on the flashed super lists only
   `system product vendor` (no mounting errors in early boot logs).

### 5.5 Explicitly NOT needed / not applicable

- No wallpapers/videos/ringtones exist in stock `csc`/`odm` to omit — nothing of that kind.
- No APN/carrier/IMS config to move: `/system/etc/apns-conf.xml` (ROM side, R3-13), QTI IMS in
  `/product`, carrier config app in the ROM. CSC never had them.
- No `odm` partition: don't add `odm` to the dynamic-partition list unless you deliberately switch
  to the ginkgo `ODM_MANIFEST_SKUS` approach (then you would also need `BOARD_ODMIMAGE_*`, an fstab
  `odm` line and `TARGET_ODM_PROP` — unnecessary, the symlink layout already matches stock).
- No need for `/vendor/odm/{app,bin,lib,...}` dirs; they don't exist in stock and the symlinks stay
  dangling as they did stock.
- No need for `csc` sepolicy/file_contexts (the partition is gone).

---

## 6. Evidence index / scratch

| what | where |
|---|---|
| stock listings (file → size) | `E:\wsl\stock\ls_{csc,vendor,product,system}.txt`, `top_csc.txt`, `links_{csc,vendor,system,product}.txt` |
| extracted tree | `E:\wsl\stock\tree\{csc,product,vendor,system}\...` |
| super LP metadata, fstab, mounts, df, cmdline | `device_tree_extracted\partitions\{super_lp_metadata.txt,proc_mounts.txt,df.txt,proc_cmdline.txt}`, `device_tree_extracted\fstab\fstab.qcom` |
| phone props | `device_tree_extracted\props\getprop_root.txt` (RUS, NFC) |
| A16/LOS 23.2 sources fetched | `agents_out\_r3_50\_r3_50_{property_service.cpp,create_root_structure.mk,los_root_structure.mk,sysprop.mk,post_process_props.py}` |
| ginkgo reference | `agents_out\_r3_telephony\ginkgo\{BoardConfig.mk,device.mk,common\BoardConfigCommon.mk,common\proprietary-files.txt,manifest_willow.xml,VintfObject.cpp}` |
| extract_utils reference | `agents_out\_r3_blobs\extract_utils_ref\extract_utils\{file.py,makefiles.py,bp_builder.py,extract.py}` |
| WSL scratch | `/root/r350` (framework/services dex, init from stock system.img, B8 props) and `/root/b8` images — **deleted** after the analysis (79 MB); nothing large left behind |
| scratch kept | `agents_out\_r3_50\` — five small source files (~93 KB) cited above |
