# R3-96 — Stock blob extraction recipe validation (juniper / crDroid 16 vendor tree)

Status: DONE (2026-12-21). Host-only validation in WSL (root), no phone.

## TL;DR

- **Verdict: the R3-05 `proprietary-files.txt` is source-correct but NOT yet mechanically runnable against
  `tools/extract-utils` @ 44e3b073 as-is.** All 3,329 active entries exist in stock `vendor.img` and every
  pinned sha1 matches; the real `extract-files.py` copies 3,329/3,329 blobs (734,307,894 B) with hash OK,
  then **aborts while generating makefiles** on 8 entries that are classified as Soong packages but match
  no package writer rule (7 `vendor/overlay/*.apk` + `vendor/odm/etc/vintf/manifest_nfc.xml`).
- **Fix needed (2 mechanical edits, validated):**
  1. append `;MAKE_COPY_RULE_ONLY` to those 8 lines (turns them into `PRODUCT_COPY_FILES` to
     `$(TARGET_COPY_OUT_VENDOR)/overlay/...` and `.../vendor/odm/etc/vintf/manifest_nfc.xml`);
  2. strip the leading `-` from the 7 `vendor/app/*.apk` lines (44e3b073 auto-packages `.apk` and only
     prints a yellow "already a package, no need for -" warning; in older `check_elf=False` extract_utils
     the `-` was required, so this is cosmetic on 44e3b073).
  With those edits: `extract-files.py` exits 0, 0 warnings, 3,329/3,329 dsts covered by generated
  `Android.bp` (2,564 modules incl. 182 `install_symlink`) + `juniper-vendor.mk` (407 `PRODUCT_COPY_FILES`)
  — see `agents_out/_r3_96/proprietary-files.fixed.txt` and `agents_out/_r3_96/generated/`.
- **No missing sources** (0/3,329), **no `:dst` overrides needed** (0 entries use `:`), **no APK/JAR
  deferrals** (7 APKs → `android_app_import`), 182 `;SYMLINK=` args all verified against stock, 58 external
  symlinks + 3 empty dirs cannot be expressed in the list (device-tree `install_symlink`/mkdir needed),
  170 drop-candidates all exist and hash-match.
- Stock accounting is complete: 3,739 stock entries = 3,499 files + 240 symlinks = 3,329 active blobs +
  182 modelled symlinks + 58 external symlinks + 170 drop-candidate files; 0 unaccounted.
- r3_05 inventory cross-check: **3,739 / 3,739 entries match** the fresh mount (type, size, sha1, link
  target): 0 discrepancies.
- Estimated vendor tree (crDroid 16): **734,307,894 B = 700.29 MiB blobs + ~1.91 MB generated makefiles ≈
  702.1 MiB** (~707 MiB on disk at 4K blocks); stock `vendor.img` is 620,224,512 B (591.5 MiB).

## 1. Premise check / format

- The task brief said "`src;dst;args` Lineage extract_utils format". The draft is actually in the **modern
  extract_utils grammar** (`[-]src[:dst][;KEY[=VAL]]*[|sha1[|fixup_sha1]]`, `:dst` optional, default
  dst = src); verified against `tools/extract-utils` clone 44e3b073 (`agents_out/_r3_blobs/extract_utils_ref`):
  - 3,329 active lines: 3,322 `vendor/...` + 7 `-vendor/app/...apk`; all have `|sha1`; 0 with `:dst`;
    0 with 2 hashes; 0 duplicates; 10 lines carry `;SYMLINK=` (182 values total: toybox_vendor 170,
    grep 2, toolbox 2, libEGL_adreno 2, libq3dtools_adreno 2, libvndfwk_detect_jni.qti 2,
    WCNSS_qcom_cfg.ini 1, grippower.info 1).
  - 334 comment lines: 170 drop candidates (D01–D11, with `|sha1`), 58 `# SYMLINK <path> -> <target>`
    (external-target), 3 `# DIR <d>`, plus prose.
- `r3_88` reference tree does not exist in `agents_out/`; used `agents_out/_r3_78/clones/{crd_sm6125-common_15.0,
  los_sm6125-common_23.2,crd_ginkgo_15.0,los_ginkgo_23.2}` as reference (crd_sm6125-common_15.0 hand-writes
  `install_symlink` modules in its device-tree Android.bp for the external `wlan_mac.bin` symlink — same
  pattern needed here, §5 F4).
- `device_tree_crdroid16/` was empty when checked (R3-85 still writing); nothing read from it.

## 2. Source verification (src exists / sha1 / symlink)

Method: `mount -o loop,ro /root/stock/vendor.img /mnt/r3_96_vendor` (ext4, 581 MiB, mounted clean), then
`agents_out/_r3_96/verify_sources.py` (mount + `r3_05_vendor_inventory.txt`); json:
`agents_out/_r3_96/verify_orig.json`.

| check | result |
|---|---|
| active entries | 3,329 |
| src exists (regular file) | **3,329 / 3,329** |
| sha1 == pinned `|sha1` | **3,329 / 3,329** (0 mismatch) |
| missing / symlink-src / dir-src | 0 / 0 / 0 |
| total bytes | **734,307,894** (700.29 MiB) |
| `;SYMLINK=` args resolve to stock symlinks → `/vendor/<dst>` | **182 / 182 ok**, 0 bad |
| external symlinks (`# SYMLINK`) vs stock | **58 / 58 ok** (57 `rfs/**` + `firmware/wlan/qca_cld/wlan_mac.bin`) |
| drop candidates exist + sha1 | **170 / 170 ok** |
| empty dirs `# DIR` | 3 / 3 exist and are empty (`bt_firmware/`, `dsp/`, `firmware_mnt/`) |
| stock entries accounted | 3,739 = 3,329 active + 182 modelled symlinks + 58 external symlinks + 170 drop files; **0 unaccounted** |
| r3_05 inventory vs fresh mount | **3,739 / 3,739 match** (type, size, sha1, link target); 0 bad |

## 3. Real extraction run

Environment: WSL (Debian, root), python 3.14.11; mock crDroid tree `/root/r3_96/tree/`:
`tools/extract-utils` = clone 44e3b073 (no .git), `device/vsmart/juniper/{proprietary-files.txt,
extract-files.py, setup-makefiles.py}` (exact §11 recipe, saved in `agents_out/_r3_96/`),
`vendor/vsmart/juniper/`; dump dir `/root/r3_96/dump/vendor` = bind mount (`ro`) of the loop mount
(0 bytes copied for the dump).

### Run 1 — original R3-05 list (`./extract-files.py /root/r3_96/dump`)
- **Extraction succeeded**: 3,329/3,329 files copied to
  `vendor/vsmart/juniper/proprietary/vendor/...` (mirrors `dst`, per `DiskSource.get_file_copy_path` +
  `module.vendor_path/proprietary`), 3,329 × "found pinned file with hash <sha1>", 0 hash errors,
  `du -sb` = 734,307,894 B, 3,329 files, 0 symlinks created on disk (symlinks are Soong rules only).
  (The 3,329 yellow "Failed to back up" + red "pinned file not found in backup" lines are expected
  first-run noise: backup dir is empty before cleanup.)
- **Makefile generation failed** (`EXIT=1`, `AssertionError` at `extract_utils/makefiles.py:618`,
  `assert not list(base_file_tree)`), after printing 8 × "does not match known package rules":
  - `vendor/overlay/{CarrierConfigResCommon,CellBroadcastReceiverResCommon,FrameworksResCommon,`
    `FrameworksResTarget,SystemUIResCommon,TelecommResCommon,TelephonyResCommon}.apk` (7 RRO APKs —
    `.apk` ⇒ classified as package, but `write_app_package` only covers `<part>/app|priv-app`)
  - `vendor/odm/etc/vintf/manifest_nfc.xml` (contains `etc/vintf` ⇒ package, but `write_etc_package`
    only covers `<part>/etc/...`, not `vendor/odm/etc/...`)
  - plus 7 yellow warnings `already a package, no need for -` on the `-vendor/app/*.apk` lines.
  Log: `agents_out/_r3_96/run1_summary.txt`.

### Run 2 — original + `;MAKE_COPY_RULE_ONLY` on those 8 lines
- `EXIT=0`; only the 7 `-` warnings remain (`run2_mk.log`).
- Generated (in `agents_out/_r3_96/generated/`): `Android.bp` 1,759,365 B — 2,564 modules: 2,157
  `cc_prebuilt_library_shared`, 182 `install_symlink`, 141 `cc_prebuilt_binary`, 37 `prebuilt_lib`
  (the `.ko` under `vendor/lib/modules`, `sub_dir: "modules"`, `soc_specific`), 18 `sh_binary`,
  15 `prebuilt_rfsa`, 7 `android_app_import`, 7 `prebuilt_etc_xml` (vintf), 1 `soong_namespace`;
  `juniper-vendor.mk` 148,752 B — 407 `PRODUCT_COPY_FILES` (all `$(TARGET_COPY_OUT_VENDOR)/...`),
  2,562 `PRODUCT_PACKAGES`; `Android.mk` 80 B; `BoardConfigVendor.mk` 50 B.
- Coverage check: all **3,329 / 3,329 dst paths** appear in exactly one generated rule (0 missing,
  0 extra); 182 `install_symlink` rules have the expected `installed_location`/`symlink_target`
  (incl. the 2 dangling QDMA links, same as stock); `camera.trinket` → `compile_multilib: "32"`,
  `relative_install_path: "hw"`; `libEGL_adreno` → `relative_install_path: "egl"`, multilib both;
  the 8 patched entries appear as copy rules to `$(TARGET_COPY_OUT_VENDOR)/overlay/*.apk` and
  `.../vendor/odm/etc/vintf/manifest_nfc.xml` (keeps stock `/vendor/odm/...` layout — **no dst
  override to `odm/...`**, matching R3-50 §4.2: AOSP-16 `create_root_structure.mk` recreates
  `/odm/* -> /vendor/odm/*`; a real `odm` partition does not exist on juniper).
- `check_elf`: no `DISABLE_CHECKELF` was needed for generation (no unresolved-dep error/warning);
  `check_elf` is default-on in 44e3b073 and emitted `shared_libs` lists from DT_NEEDED. Soong-side
  `check_elf` is NOT validated here (no full AOSP build).

### Run 3 — also strip `-` from the 7 app APKs
- `EXIT=0`, **0 warnings**; generated `Android.bp` and `juniper-vendor.mk` byte-identical to run 2.
  ⇒ `agents_out/_r3_96/proprietary-files.fixed.txt` (diff vs R3-05 original = exactly those 7 + 8 lines).

### Extracted files verification
- All 3,329 extracted files re-hashed vs mounted stock: 3,329/3,329 sha1 identical, 734,307,894 B.
- sha256 manifest (3,329 lines, `proprietary/vendor/...` relative): `agents_out/_r3_96/extracted_sha256.txt`.

## 4. Inventory cross-check (r3_05 vendor_inventory)

`r3_05_vendor_inventory.txt` (3,739 rows) vs fresh `vendor.img` mount: **3,739/3,739 identical**
(type, size, sha1 for files; target for symlinks); mount has exactly 3,499 files + 240 symlinks
(+128 dirs, incl. 3 empty top-level). Discrepancies: **none**. Accounting vs `proprietary-files.txt`
is exact (see §2 table): 3,329 + 182 + 58 + 170 = 3,739.

## 5. Fixes needed

| id | severity | what | evidence |
|---|---|---|---|
| **F1** | **blocker** | Add `;MAKE_COPY_RULE_ONLY` to the 7 `vendor/overlay/*.apk` lines and to `vendor/odm/etc/vintf/manifest_nfc.xml` (before `|sha1`). Otherwise `extract-files.py` aborts in `write_product_packages`. Alt: drop the 7 A10-era RRO APKs (commented) or handle via `rro_overlays`/`EXTRACT_ONLY`; the NFC manifest must stay a copy rule to `/vendor/odm/...` (R3-50 §4.2). | run 1 traceback vs run 2 exit 0 |
| **F2** | cosmetic | Remove leading `-` on the 7 `vendor/app/<App>/<App>.apk` lines (44e3b073 auto-detects packages; warning only). Keep in mind only if crDroid's real `extract-utils` were an old `check_elf=False` version. | run 1/2 warning, run 3 clean |
| **F3** | policy (R3-50) | Comment out `vendor/odm/csc/OPN/build.prop` and `vendor/odm/csc/RUS/build.prop` (L3436-3437): R3-50 §0/§1.5 says drop `vendor/odm/csc` prop overlays, keep the 6 ODM NFC files (`etc/build.prop`, `manifest_nfc.xml`, 4 `sku_nfc` XMLs — note the stock `android.software.nfc.beam.xml` typo is authentic). Extraction works either way (they are today plain copy rules to `/vendor/odm/csc/...`). | R3-50 lines 27, 165-169 |
| **F4** | device tree | 58 external-target symlinks (57 `rfs/**` → `/mnt/vendor/persist/...`, `/data/vendor/tombstones/...`, `/vendor/firmware{,_mnt}`; `firmware/wlan/qca_cld/wlan_mac.bin` → `/mnt/vendor/persist/wlan_mac.bin`) cannot use `;SYMLINK=` (it always targets the listed blob). Add hand-written `install_symlink` modules in the device tree `Android.bp` (as crd_sm6125-common_15.0 does for `wlan_mac.bin`) or a `postprocess_fns` hook. Also `mkdir` the 3 empty dirs (`bt_firmware/`, `dsp/`, `firmware_mnt/`) in device.mk / postprocess. | verify_orig.json; ref tree Android.bp L15-27 |
| **F5** | note | D11 (drop all 12 `vendor/etc/selinux/*`) matches R3-06 **Option A** (vendor rebuilt; A16 builds its own policy). Only if Option B (prebuilt vendor image) is chosen, re-enable `vendor_sepolicy.cil`, `plat_pub_versioned.cil`, `plat_sepolicy_vers.txt` (+ optionally `precompiled_sepolicy` + 2 `.sha256`) per R3-06 §Option B. | r3_06_sepolicy.md L247-280 |
| **F6** | none | No missing sources, no wildcards/generated files, no `:dst` overrides needed; 182 `;SYMLINK=` + 170 drop-candidates + 58 external symlink + 3 empty dir comments all verified. | §2 |
| **F7** | recipe | §11 commands validated: `./extract-files.py <dump_dir>` with pre-seeded `dump_dir/vendor` works directly (source may be a dir; `--keep-dump` not needed). `setup-makefiles.py` = `./extract-files.py --regenerate_makefiles` works (2 s). | run 1-3 |

## 6. Exact commands / artefacts

Standalone extractor (stdlib only, mirrors extract_utils 44e3b073 grammar/layout, supports `--mount`
of a `vendor.img` root or `--dump`, sha1 pin check, `;SYMLINK` rules, `--verify-only`, `--manifest`,
`--report`): **`agents_out/_r3_96/extract_all.py`** (tested: full verify-only 3,329 OK; subset copy in
both mount and dump mode; manifest sha256 matches full real run).

```bash
# 1) mount stock vendor.img read-only (WSL root)
mkdir -p /mnt/vendor_img && mount -o loop,ro /root/stock/vendor.img /mnt/vendor_img
# 2) A) standalone extraction straight from mount (no AOSP tree needed)
python3 agents_out/_r3_96/extract_all.py --mount /mnt/vendor_img \
    --list agents_out/_r3_96/proprietary-files.fixed.txt \
    --out /root/vendor/vsmart/juniper --manifest /root/extracted_sha256.txt --report /root/report.json
# 2) B) real crDroid 16 flow (validated): device tree = device/vsmart/juniper/
mkdir -p /root/dump && mount --bind /mnt/vendor_img /root/dump/vendor && mount -o remount,ro,bind /root/dump/vendor
cp agents_out/_r3_96/extract-files.py agents_out/_r3_96/setup-makefiles.py /root/tree/device/vsmart/juniper/
cp agents_out/_r3_96/proprietary-files.fixed.txt /root/tree/device/vsmart/juniper/proprietary-files.txt
cd /root/tree/device/vsmart/juniper && ./extract-files.py /root/dump && ./setup-makefiles.py
# (in a real crDroid tree: ./extract-files.py <ota.zip>  -- zip -> brotli/sdat2img -> debugfs rdump -> same path)
```

Vendor tree size estimate: **700.29 MiB blobs + 1.91 MB generated ≈ 702.1 MiB** (707 MiB on disk).

Artefacts (`agents_out/_r3_96/`): `extract_all.py`, `verify_sources.py`, `extract-files.py`,
`setup-makefiles.py`, `proprietary-files.orig.txt`, `proprietary-files.fixed.txt`,
`extracted_sha256.txt`, `verify_orig.json`, `extract_all_report.json`, `run1_summary.txt`,
`run2_mk.log`, `run3_mk.log`, `generated/{Android.bp,Android.mk,BoardConfigVendor.mk,juniper-vendor.mk}`.

Cleanup: WSL `/root/r3_96` (tree + 734 MB extraction) and `/mnt/r3_96_vendor` deleted; my loop and bind
mounts unmounted (other agents' `/mnt/sv|ss|sp|sc`, `/mnt/r398/*` left untouched); `fstrim -v /` ran
(906 GiB trimmed); host E: 14.8 GB free after.
