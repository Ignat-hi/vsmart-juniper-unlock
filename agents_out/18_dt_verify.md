# 18 — Audit of `device_tree_juniper/verify_device_tree.py`

## 1. Verdict / baseline run

Command: `cd device_tree_juniper && python verify_device_tree.py`

Result: **52 checks, 52 passed, 0 failed -> PASS, exit 0** (matches the prior note).
The real tree was not modified during this audit.

The verifier is genuinely useful — it pins sizes and sha256 for all 9 prebuilts and all 25
decrypt blobs, pins ~60 BoardConfig values, validates required fstab/twrp.flags entries and
byte-identical root mirrors, checks init rc directive lines, and parses ELF64/aarch64 headers
plus `DT_NEEDED` closure. It is **not** a formality.

However, the audit found real false-positive gaps (demonstrated by confirmed sabotages below),
several checks that become unconditional PASS/skip when workspace source artifacts are absent,
and a few crash/detail bugs.

### Tree/workspace resolution (matters for copies)

- `tree = args.tree or Path(__file__).resolve().parent` (script directory)
- `ws = args.workspace or tree.parent`

Therefore a copied tree run standalone without `--workspace` resolves `ws` to the copy's parent
(e.g. `agents_out`). In that mode the source cross-checks degrade:

- `prebuilt/Image.gz`, `dtbo.img`, `dtb/_dtb_split` source checks PASS with `"source absent; embedded hash only"`.
- `refs/_dtb.bin` comparison check is **not added at all** (row count drops 52 -> 51).
- by-name partition-table check PASSes as `"partition dump absent; skipped"`.
- `root/device` check PASSes as `"0 checked"`.

Evidence: standalone copy at `agents_out/dt_sabotage_copy` -> `SUMMARY: 51 checks, 51 passed, 0 failed -> PASS`
(exit 0). Same copy with `--workspace C:/Users/Ignat/Downloads/Experiment/vsmart` ->
`SUMMARY: 52 checks, 52 passed, 0 failed -> PASS` (exit 0).

---

## 2. Checks (grouped, baseline numbering)

### files (4)
1. All 49 `REQUIRED_FILES` exist (`is_file`): 7 top-level files (makefiles, README, this script), `prebuilt/Image.gz`, `prebuilt/dtbo.img`, 9 dtbs, 2 init rc files, canonical fstab/twrp.flags, 2 root mirrors, 25 blobs.
2. `prebuilt/dtb` contains exactly the 9 names `00.dtb..08.dtb`, no extra entries.
3. No top-level `.staging*` / `*.tmp` leftovers.
4. `README_BUILD.md` exists and is > 500 bytes.

### prebuilt (13)
5. `Image.gz` size == 11394799.
6. `Image.gz` sha256 == `d5c73d25…` (stock `boot_kernel.bin`).
7. `Image.gz` matches workspace source `root/firmware/boot_kernel.bin` (PASS-skip if source absent).
8. `Image.gz` begins with gzip magic `1f 8b 08`.
9. `dtbo.img` size == 117968.
10. `dtbo.img` sha256 == `79b1fa6a…` (`_dtbo_trimmed.img`).
11. `dtbo.img` matches workspace source `refs/_dtbo_trimmed.img` (PASS-skip if source absent).
12. `prebuilt/dtb` has exactly 9 `*.dtb`, names `00..08` (also catches extra `.dtb`).
13. Each of the 9 dtbs: exact size + sha256 + FDT magic `d00dfeed`.
14. Each dtb byte-identical to `refs/_dtb_split` (PASS-skip if source dir absent).
15. Concatenation of `00..08` in order == `refs/_dtb.bin` size 512494 + sha256 `1fd9acf5…` (order/content check).
16. `07.dtb` contains `qcom,trinket` and is 336057 B (row omitted if `07.dtb` is missing).
17. Concatenation byte-identical to `refs/_dtb.bin` file (row **only added** when that workspace file exists).

### BoardConfig (11)
18. `DEVICE_PATH == device/vsmart/juniper`.
19–25. Seven groups of exact values (whitespace-normalized) pinned against device dump/plan:
arch/platform/ABI, A-only flags (`AB_OTA_UPDATER`/`TARGET_NO_RECOVERY`/`BOARD_USES_RECOVERY_AS_BOOT`),
partition sizes, A5 dynamic super sizes/list, filesystem flags, kernel/boot header args/cmdline/mkbootimg,
recovery/TWRP flags.
26. Dynamic arithmetic: `sum(system+product+vendor+csc) <= QTI_DYNAMIC_PARTITIONS_SIZE < SUPER_PARTITION_SIZE`,
and `super - group == 4194304`.
27. All 5 file/dir-referencing BoardConfig keys (`TARGET_PREBUILT_KERNEL`, `BOARD_PREBUILT_DTBIMAGE_DIR`,
`BOARD_PREBUILT_DTBOIMAGE`, `TARGET_RECOVERY_FSTAB`, `TARGET_RECOVERY_DEVICE_DIRS`) resolve via
`$(DEVICE_PATH)` to existing paths inside the tree.
28. `BOARD_PREBUILT_DTBIMAGE_DIR` resolves to a dir holding exactly the 9 ordered dtbs.

### makefiles (4)
29. `AndroidProducts.mk` raw text contains substrings `twrp_juniper.mk` and `twrp_juniper-eng`.
30. `twrp_juniper.mk` raw text contains 9 substrings (inherit base/64-bit/TWRP/device.mk; `PRODUCT_DEVICE/NAME/BRAND/MODEL/MANUFACTURER`).
31. `device.mk` (comments stripped) contains `PRODUCT_SHIPPING_API_LEVEL := 29`, `PRODUCT_USE_DYNAMIC_PARTITIONS := true`,
both `qcom_decrypt` and `qcom_decrypt_fbe` strings, and forbids `PRODUCT_RETROFIT_DYNAMIC_PARTITIONS`.
32. `Android.mk` raw text contains `all-makefiles-under` and `TARGET_DEVICE),juniper`.

### fstab (9)
33. Every non-comment line of `recovery/root/system/etc/recovery.fstab` parses as exactly 5 columns.
34. All 21 required fstab mount points present with exact src, exact fstype, and required flag-token subset.
35. `recovery/root/system/etc/twrp.flags` parses 17 entries with no malformed lines.
36. All 17 required twrp.flags mount points present with exact device, alt device (`/usb-otg`), and required flag-token subset.
37. No partition line has `slotselect` as a whitespace-delimited token (A-only guard — see bug below).
38. Shared mount points agree between fstab `src` and twrp.flags `dev` (logical entries skipped).
39. Every `by-name/<name>` referenced in fstab/twrp.flags exists in
`device_tree_extracted/partitions/by_name_sizes.txt` or the dynamic-partition list (PASS-skip if table absent).
40. Root `recovery.fstab` byte-identical to canonical `recovery/root/system/etc/recovery.fstab`.
41. Root `twrp.flags` byte-identical to canonical `recovery/root/system/etc/twrp.flags`.

### init (4)
42. `init.recovery.qcom.rc` contains 6 exact non-comment lines: decrypt import, backlight write 200, wait bootdevice, bootdevice symlink, `sys.usb.controller=4e00000.dwc3`, `sys.usb.config=adb`.
43. `init.recovery.usb.rc` contains 9 exact non-comment lines: `configfs 0/1`, controller, mount configfs, mkdir `mtp.gs0`/`ffs.adb`/`mass_storage.0`, functionfs adb mount, write UDC.
44. Property triggers for `adb`, `mtp,adb`, `sideload`, `fastboot`, `none` present.
45. `TW_EXCLUDE_DEFAULT_USB_INIT == true` AND `u_ok` AND `trig_ok` (derived AND of #25/#43/#44).

### blobs (6)
46. 4 `recovery/root/system/bin/*` blobs present with exact size/sha256.
47. 20 `recovery/root/vendor/lib64/*` blobs present with exact size/sha256.
48. 1 `vendor/lib64/hw/...gatekeeper@1.0-impl-qti.so` present with exact size/sha256.
49. `root/device` source copies match manifest (8 checked when workspace present; PASS with "0 checked" otherwise).
50. All 25 blobs parse as ELF64 LE, `e_machine == 183` (aarch64), bins interpreter `/system/bin/linker64`.
51. `DT_NEEDED` closure satisfied by local vendor libs or the `TWRP_PROVIDED_LIBS` allowlist.

### README (1)
52. README contains 7 tokens: the 4 A5 dynamic sizes, `twrp-common`, `init.recovery.usb.rc`, `google_ota_673c346d.zip`.

---

## 3. Weaknesses

### 3.1 Tautological / redundant checks
- #8 gzip magic, FDT magic inside #13, and `len == 336057` inside #16 are logically implied by the pinned sha256 matches (#6/#10/#13). They can never fail while the hash checks pass; they only sanity-check the embedded manifest itself.
- #26 dynamic arithmetic is implied by the exact values pinned in #22.
- #45 is `flag == true and u_ok and trig_ok`, i.e. a pure AND of #25/#43/#44; it cannot fail independently while those pass.
- #50 ELF sanity and #51 DT_NEEDED closure are redundant with pinned blob hashes except as validation of the embedded manifest; #50 also tolerates truncated ELFs because `elf_info` breaks out of phdr/dynamic loops on out-of-range offsets (a 1000-byte truncated `.so` still parsed as ELF64/aarch64 and passed #50/#51; only #47 caught it).
- #37 `slotselect` check is **broken for the real TWRP syntax**: it tests `"slotselect" in e["line"].split()` (whitespace tokens). Normal `flags=backup=1;slotselect` is one whitespace token and is **not** caught (empirically confirmed: PASS 52/52); only a standalone whitespace token is caught.

### 3.2 Workspace-conditional passes / silent skip
- #7, #11, #14, #49 become unconditional PASSes with "source absent"/"0 checked" when workspace files are absent; #39 PASSes as “skipped”; #17 disappears from the table (52 -> 51 rows).
- #49 counts only `root/device` files that happen to exist; missing source files silently shrink coverage (0..8 checked) and still PASS.
- #27's detail string `"5 refs resolved"` is hardcoded, not computed.
- The partition-size group (#21) is labelled "match by_name_sizes.txt" but compares against embedded constants; it never reads the dump, so a changed dump would not be noticed.
- #52 (README) is keyword-only; #4 is size-only (`> 500 B`).

### 3.3 Confirmed false positives (corrupted tree still PASSes)
Each probe below was applied to the copy (canonical + root mirror synced where relevant) and the verifier returned **exit 0, 52/52 PASS**:

| Probe | Deliberate corruption | Result |
|---|---|---|
| F | Comment out `PRODUCT_NAME := twrp_juniper` in `twrp_juniper.mk` | PASS (substring check counts commented code) |
| F2 | Comment out `include $(call all-makefiles-under,$(LOCAL_PATH))` in `Android.mk` | PASS (same) |
| G | Insert `;slotselect` into `/boot` flags in canonical+mirror `twrp.flags` | PASS (`#37` whitespace-token bug) |
| H | Change `/data` fstype `f2fs` -> `ext4` in canonical+mirror `twrp.flags` | PASS (twrp.flags fstype never checked; #38 only compares block devices) |
| I | Replace `/data` mount opts with `defaults` and drop `latemount,check,formattable` (mirror synced) | PASS (only required-token subset is checked; `mnt_flags` unvalidated) |
| J | Add stray `recovery/root/system/bin/rogue_payload` (1234 B) and top-level `BoardConfig.mk.bak` | PASS (inventory flags extras only in `prebuilt/dtb`; leftovers only top-level `.tmp`/`.staging`) |

### 3.4 Unchecked properties (by code inspection; not all probed)
- **fstab**: extra valid 5-column entries allowed (no total row count check); duplicate mount points silently overwrite in `parse_fstab`/`parse_twrp_flags`; dead code at lines 408–409; critical flags not in the required subset (e.g. `latemount`, `check`, `formattable`, `first_stage_mount`, `ro` mount options, `reserve_root`, `resgid`, `fsync_mode`) can be removed/corrupted.
- **twrp.flags**: fstype column unused; extra flag tokens allowed; line must have ≥3 tokens only; `parse_twrp_flags` tokenizer does not validate flag syntax.
- **BoardConfig**: docstring claims "parses cleanly", but `read_mk` silently ignores unrecognized/malformed lines, treats `=` / `:=` / `?=` identically for simple variables, has no line-continuation/`include`/conditional support; later duplicate assignment silently overrides; `resolve_device_path` resolves non-`$(DEVICE_PATH)` tokens relative to cwd, not the tree. Unpinned keys include `TARGET_CPU_ABI2`, `PLATFORM_VERSION`, `PLATFORM_SECURITY_PATCH`, `VENDOR_SECURITY_PATCH`, `SOONG_ALLOW_MISSING_DEPENDENCIES`, `BUILD_BROKEN_*`.
- **makefiles**: #29/#30/#32 are raw substring matches (comments satisfy them); `twrp_juniper.mk` does not verify the referenced `device.mk` path exists (only string `device/vsmart/juniper/device.mk`), `PRODUCT_DEVICE` vs actual directory name, or that `PRODUCT_MAKEFILES` references `$(LOCAL_DIR)/twrp_juniper.mk`; `device.mk` package check uses substring `"qcom_decrypt"` (satisfied by `qcom_decrypt_fbe` alone) and ignores package list variable name/continuations.
- **by-name vs partition table**: #39 checks only that referenced names exist, not that the `/dev/block/sdXN` mapping or block counts agree with BoardConfig sizes (e.g. `boot=sde19`, `recovery=sda11`, `dtbo=sde16`, `super=sda14`, `metadata=sda16`, `userdata=sda17`, `cache=sda12`). Regex scans raw file text including comments (a bogus name in a comment would cause a false FAIL).
- **prebuilts**: no structural validation of Image.gz (gzip integrity/ARM64 Image header), DTBO header magic `0xd7b7ab1e`/total_size, or FDT header totalsize; hash pinning makes this mostly acceptable, but source hashes are unverified when workspace is absent.
- **init**: checks only exact line presence, not which `on` section each line belongs to; #43 omits several required gadget setup lines actually present (`mkdir /config/usb_gadget/g1`, strings, configs dir, fastboot functionfs mount); triggers checked only by header substring, not actions.
- **external decrypt rc**: `init.recovery.qcom.rc` imports `/init.recovery.qcom_decrypt.rc`, which is not in the tree (supplied by `device/qcom/twrp-common` per README); the script cannot/does not verify that package or the import target. It does verify the `qcom_decrypt(_fbe)` mention in `device.mk`.
- **permissions**: all tree files are mode 644 on NTFS except `verify_device_tree.py` (755); README documents needing `chmod 755` on the WSL copy for `recovery/root/system/bin/*`. Script has no mode check (expected on NTFS, but on Linux a missing +x would pass).
- **case sensitivity**: on Windows, path lookups are case-insensitive; wrong-case filenames would pass here and break a Linux build.
- **blob sources**: only 8 of 25 blobs have a workspace `root/device` source cross-check; the remaining 17 rely solely on the embedded manifest (README says extracted from the A5 OTA vendor image; script does not re-check that image/zip).

### 3.5 Robustness / cosmetic bugs
- **Crash on missing text file**: deleting `recovery/root/init.recovery.usb.rc` (or `BoardConfig.mk`, fstab, makefiles) raises uncaught `FileNotFoundError` — exit 1 but **no PASS/FAIL table and no SUMMARY**. Only prebuilt blobs and some blobs are guarded.
- **Dynamic row count/shift**: missing `Image.gz`/`dtbo.img`/`07.dtb`/`refs/_dtb.bin` adds or omits rows, so the table count changes (52 -> 50/51) and row numbers shift — README says "52 checks".
- **Wrong detail strings**: when a check fails, some details remain hardcoded positive: e.g. `concatenated dtb == refs/_dtb.bin file` printed `byte-identical` while FAILing; `5 refs resolved` hardcoded.
- `check_prebuilts` reads the 11 MB `Image.gz` fully twice for the 3-byte magic check after hashing it (performance only).
- #16 (trinket check) is only added if `07.dtb` exists; #17 only if `refs/_dtb.bin` exists.

---

## 4. Suggested additional checks

1. **Fix `slotselect`**: check `slotselect` in `e["flags"].split(";")` and as a whitespace token (`re` on `(?:^|\s|;)slotselect(?:\s|;|$)`).
2. **twrp.flags fstype**: add expected fstype to `TWRP_FLAGS_REQUIRED` (or compare against fstab where both exist).
3. **Strict fstab validation**: exact 21-row count, duplicate mount-point detection, exact/whitelist flag sets, validate `mnt_flags` (critical options like `latemount`, `check`, `formattable`, `first_stage_mount`, `ro`, `reserve_root`, `resgid`, `fsync_mode`) against stored expectations.
4. **Makefile parsing**: strip comments and parse `VAR := value` assignments (reuse `read_mk`) before asserting; require `ifeq ($(TARGET_DEVICE),juniper)` + include not commented; require `PRODUCT_MAKEFILES := $(LOCAL_DIR)/twrp_juniper.mk` and `COMMON_LUNCH_CHOICES` assignment; require standalone tokens for both `qcom_decrypt` and `qcom_decrypt_fbe` under `PRODUCT_PACKAGES_ENG`.
5. **Strict inventory**: maintain expected relative path set for the whole tree; fail on any unexpected file anywhere (including `recovery/root` and top-level backups), recursively flag `.tmp`/`.staging*`; compare exact case-sensitive names.
6. **Live partition-table cross-check**: parse `by_name_sizes.txt` (`name /dev/block/sdXN blocks`), derive size `blocks*512`, compare `BOARD_*IMAGE_PARTITION_SIZE` constants for boot/recovery/dtbo/metadata/cache/userdata/super, and assert expected device-node mapping; require `--require-workspace` (or fail) so copies cannot skip source/table checks; always emit all checks (FAIL rather than omit) so count stays 52.
7. **Graceful failure**: guard all text reads (`if not path.is_file(): add(FAIL)`) so missing files produce FAIL rows + SUMMARY instead of traceback.
8. **POSIX permission check**: when running on a POSIX filesystem, verify `recovery/root/system/bin/*` and scripts are executable (0755); skip with explicit note on NTFS.
9. **Structural validation**: `gzip.decompress` smoke test + ARM64 Image magic for `Image.gz`; DTBO header magic `0xd7b7ab1e` and `total_size`; FDT header `totalsize == file size`; check blobs are regular files (not symlinks) and ELF phdr bounds.
10. **Full blob provenance**: when workspace/OTA extraction exists, compare all 25 blobs (not just the 8 `root/device` copies) against extracted vendor image; when workspace present, require all 8 `root/device` files to exist (currently missing ones just reduce the count).
11. **init completeness**: verify `mkdir /config/usb_gadget/g1` and strings/configs dirs; verify each trigger block contains actions (`start adbd`, `write .../UDC`, symlink function); optionally verify `twrp-common` offers `init.recovery.qcom_decrypt.rc` if a local checkout is present.
12. **README integrity**: pin README sha256 or section headings instead of 7 keywords (at minimum, check the documented check count matches computed count of 52).

---

## 5. Sabotage evidence

Copy used: `agents_out/dt_sabotage_copy` (full `cp -r` of `device_tree_juniper`, 49 files, 13 MB).
Verifier invoked inside the copy with `--workspace C:/Users/Ignat/Downloads/Experiment/vsmart` so all source
cross-checks were active. Each mutation was applied **one at a time**, the verifier run, the file restored from
the pristine real tree, and a final sanity run confirmed `52 checks, 52 passed` (exit 0).

| Case | Mutation | Exit | Verifier outcome |
|---|---|---|---|
| A | Truncate `recovery/root/vendor/lib64/libQSEEComAPI.so` to 1000 bytes | 1 | **FAIL**: check #47 (`size 1000!=35968`); 51/52. (ELF/closure checks #50/#51 still passed due to tolerant phdr parsing.) |
| B | Delete `prebuilt/dtb/07.dtb` | 1 | **FAIL** (7 checks): #1 missing, #12 `8 present`, #13 `07.dtb missing`, #14 differs, #15 concat 176437 B wrong hash, #17 concat != `_dtb.bin` (printed detail `byte-identical` despite FAIL), #28 dtb dir mismatch. Summary `51 checks, 44 passed, 7 failed` (#16 row omitted -> count drift). |
| C | `TW_THEME := portrait_hdpi` -> `landscape_hdpi` in `BoardConfig.mk` | 1 | **FAIL**: #25 (`TW_THEME='landscape_hdpi'`); 51/52. |
| D | Remove `/cache` line from canonical `recovery/root/system/etc/recovery.fstab` | 1 | **FAIL**: #34 (`/cache missing`), #40 (mirror differs); 50/52. |
| E (probe) | Delete `recovery/root/init.recovery.usb.rc` | 1 | **Crash**: uncaught `FileNotFoundError` traceback, no FAIL table/SUMMARY. |
| F (false-positive probe) | Comment out `PRODUCT_NAME := twrp_juniper` in `twrp_juniper.mk` | 0 | **PASS 52/52** (missed). |
| F2 (probe) | Comment out `include $(call all-makefiles-under,$(LOCAL_PATH))` in `Android.mk` | 0 | **PASS 52/52** (missed). |
| G (probe) | Add `;slotselect` to `/boot` `flags=` in canonical+mirror `twrp.flags` | 0 | **PASS 52/52** (missed; A-only violation). |
| G3 (control) | Add `slotselect` as a whitespace token on `/boot` (canonical+mirror synced) | 1 | **FAIL**: #37 `/boot` — confirms #37 only matches whitespace tokens. |
| H (probe) | `/data` fstype `f2fs` -> `ext4` in canonical+mirror `twrp.flags` | 0 | **PASS 52/52** (missed; fstype unchecked). |
| I (probe) | `/data` mount opts -> `defaults`; drop `latemount,check,formattable` (mirror synced) | 0 | **PASS 52/52** (missed; critical flags unchecked). |
| J (probe) | Add `recovery/root/system/bin/rogue_payload` + `BoardConfig.mk.bak` | 0 | **PASS 52/52** (missed; extras not inventoried). |

### Standalone-copy check (no `--workspace`)
- Copy in `agents_out/dt_sabotage_copy`, run `python verify_device_tree.py`: **51 checks, 51 passed, exit 0**.
  Rows #7/#11/#14 report `"source absent; embedded hash only"`, #39 reports `"partition dump absent; skipped"`,
  #49 reports `"(0 checked) ok"`, and the `refs/_dtb.bin` comparison row is missing entirely.

---

## 6. Cleanup

`agents_out/dt_sabotage_copy` was deleted after the runs; the real `device_tree_juniper` was only read, never modified.
