# Audit — `vsmart\verify_twrp_image.py` (TWRP image offline verification gate)

Audited file: `C:\Users\Ignat\Downloads\Experiment\vsmart\verify_twrp_image.py` (621 lines, 28,648 bytes).
Related files examined (read-only): `C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_after_reboot.ps1` (report/verdict wrapper), `C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_twrp_build.sh` (in-WSL build gate), `C:\Users\Ignat\Downloads\Experiment\vsmart\device_tree_juniper\BoardConfig.mk` (expected values), `refs\` and `device_tree_juniper\prebuilt\` inputs.

No phone access, no adb, no subagents, no workspace mutations. One synthetic image was built in-memory / OS temp dir for red-team proof and deleted immediately.

---

## 1. CLI usage (observed)

- `python verify_twrp_image.py --help` → exit 0:

```
usage: verify_twrp_image.py [-h] [--refs REFS] [--devicetree DEVICETREE] image
positional arguments:
  image                 path to the recovery image (recovery.img / twrp-*.img)
options:
  --refs REFS           reference blobs directory (default: <script dir>/refs)
  --devicetree DEVICETREE
                        device tree directory containing BoardConfig.mk and prebuilt/
                        (default: <script dir>/device_tree_juniper)
```

- `python verify_twrp_image.py` (no args) → argparse error `the following arguments are required: image`, exit 2 (lines 589-595).
- Defaults point at `<script dir>/refs` and `<script dir>/device_tree_juniper` (`main`, lines 587-595), so from the workspace it runs with just the image path.
- Exit codes: 0 PASS / 1 FAIL / 2 argparse usage (lines 17, 606-617). Note docstring says exit 2 = "usage / unreadable input", but a missing/unreadable image yields exit 1 (`input image exists` FAIL, lines 318-320, 615-617); only argparse returns 2.
- The script itself does **not** write `twrp_verify_report.txt` and does **not** print `FINAL: PASS`. That is done by `wsl_after_reboot.ps1` (see §4). The verifier prints `RESULT: PASS (N passed, 0 failed)`.
- Currently `vsmart\twrp_verify_report.txt` does not exist in the workspace (build/verify phase has not run).

---

## 2. Every check the script performs (in execution order, with line citations)

Pure stdlib (argparse, gzip, hashlib, re, struct, sys, pathlib; lines 23-29). No Magisk checks and no AVB/vbmeta checks anywhere in the file.

### 2.1 Inputs / preconditions

| Check | Lines | Criteria |
|---|---|---|
| refs directory exists | 602-603 | `Path.is_dir()`; FAIL otherwise (exit 1) |
| device tree directory exists | 604-605 | `Path.is_dir()`; FAIL otherwise (exit 1) |
| image file exists | 318-320 | `image_path.is_file()`; FAIL + early return |
| image read + info | 321-323 | `read_bytes()` (uncapped); INFO prints size + sha256 |
| `BoardConfig.mk` exists and parses | 325-333 | `parse_make_vars` (text read); FAIL on missing/exception |

### 2.2 BoardConfig parsing and expected values

`parse_make_vars` (lines 176-222) is a minimal recursive-make parser:
- Joins `\` line continuations (lines 180-191).
- Matches `NAME (:=|?=|\+=|=) value` (lines 194-205); `?=` skipped if already defined, `+=` appends if already defined.
- Strips comments with `re.sub(r"(^|\s)#.*$", "", value)` (line 172-173) — only `#` at start or after whitespace.
- Expands `$(VAR)` / `${VAR}` recursively up to depth 12 (lines 207-222); unknown vars left literal.

`parse_make_int` (lines 225-230): strips quotes, `int(v, 0)`.

Expected values derived (lines 336-368):
- `exp_base = BOARD_KERNEL_BASE` — **silently defaults to `0x00000000` if missing** (line 338).
- Required (missing → FAIL, lines 339-345, 349-351): `BOARD_KERNEL_PAGESIZE`, `BOARD_KERNEL_OFFSET`, `BOARD_RAMDISK_OFFSET`, `BOARD_KERNEL_TAGS_OFFSET`, `BOARD_DTB_OFFSET`, `BOARD_BOOTIMG_HEADER_VERSION`.
- `exp_partition_size = BOARD_RECOVERYIMAGE_PARTITION_SIZE`, **silently defaults to `STOCK_PARTITION_SIZE` (100663296) if missing** (lines 346-348).
- `exp_second_off` = `--second_offset <val>` parsed from `BOARD_MKBOOTIMG_ARGS`; **defaults to `0x00F00000`** when absent (lines 353-355; current BoardConfig has no `--second_offset`, so default is used).
- Addresses: `exp_kernel_addr = base + BOARD_KERNEL_OFFSET` (0x8000), `exp_ramdisk_addr = base + BOARD_RAMDISK_OFFSET` (0x01000000), `exp_second_addr = base + second_off` (0x00F00000), `exp_tags_addr = base + BOARD_KERNEL_TAGS_OFFSET` (0x100), `exp_dtb_addr = base + BOARD_DTB_OFFSET` (0x01F00000) (lines 356-360).
- `exp_cmdline = normalize_ws(BOARD_KERNEL_CMDLINE)` (line 361).

For the current `device_tree_juniper\BoardConfig.mk`: base=0, page=4096, header_version=2, partition=100663296 (lines 99-106, 56), cmdline 322 chars.

### 2.3 Reference / prebuilt blob checks (lines 370-402)

`load_file_bytes` (304-313) FAILs if file unreadable or empty. Loaded:
- `refs/_dtb.bin` (required, line 378)
- `refs/_dtbo_trimmed.img` (required, line 379)
- `device_tree_juniper/prebuilt/Image.gz` (required, line 380)
- `device_tree_juniper/prebuilt/dtbo.img` (required, line 381)

Checks:
- `prebuilt/dtb/*.dtb` present (glob sorted; FAIL if none, lines 383, 396-397). Concatenation of sorted blobs vs `refs/_dtb.bin` byte-equality (lines 384-395). Workspace has 9 blobs `00.dtb..08.dtb` totaling 512,494 bytes, sha256 `1fd9acf5…`, equal to `refs/_dtb.bin`.
- `prebuilt/dtbo.img == refs/_dtbo_trimmed.img` byte-equality (lines 399-402). Workspace: both sha256 `79b1fa6a…`, 117,968 bytes.

`refs/_stock_recovery_head.bin` (lines 404-418): optional.
- If present: `parse_header` on it (file is 8192 bytes; parses as v2 with os_version=0x1400014C, header_size=0x67C, cmdline 322 chars, page 4096, addresses matching BoardConfig). **A parse failure here is only INFO, not FAIL** (lines 411-412), silently falling back to built-in constants.
- If absent: built-in constants `STOCK_OS_VERSION=0x1400014C`, `STOCK_HEADER_SIZE=0x67C`, `STOCK_KERNEL_SIZE=11394799`, `STOCK_DTB_SIZE=512494`, `STOCK_RECOVERY_DTBO_SIZE=117968`, `STOCK_PARTITION_SIZE=100663296`, `STOCK_CMDLINE` (lines 38-49).
- Only three fields are taken from the stock header: `os_version`, `header_size`, `cmdline` (lines 416-418). Its other fields (`kernel_addr=0x8000`, `ramdisk_addr=0x1000000`, `second_addr=0xF00000`, `tags_addr=0x100`, `page_size=4096`, `header_version=2`, `dtb_addr=0x1F00000`, sizes, and the non-zero 20-byte SHA-1 `id` at bytes 576-608) are **not** cross-checked.

### 2.4 Boot/recovery image header parsing (v0/v1/v2) — `parse_header`, lines 86-145

Parses the AOSP `boot_img_hdr` in little-endian:
- `len < 48` → HeaderError (lines 88-89).
- Magic bytes 0-7 must equal `b"ANDROID!"` (lines 90-92). (Header v3/v4 also use `ANDROID!` but different field layout; version field would be 3/4 and is rejected at lines 142-143.)
- 10×uint32 at offset 8: `kernel_size, kernel_addr, ramdisk_size, ramdisk_addr, second_size, second_addr, tags_addr, page_size, header_version, os_version` (lines 94-95).
- `page_size` must be non-zero, ≤ 1 MiB, and a power of two (lines 97-98).
- Length check `len(data) < min(page_size, HEADER_V0_SIZE)` (lines 100-102; HEADER_V0_SIZE=1632).
- Fixed fields: `name` 48:64 (16B), `cmdline` 64:576 (512B), `id` 576:608 (32B), `extra_cmdline` 608:1632 (1024B); each C-string split at first NUL (`cs`, lines 81-83; dict lines 104-125).
- v1/v2 (lines 129-135): at 1632 `<IQI` → `recovery_dtbo_size`, `recovery_dtbo_offset`, `header_size`; requires file ≥ 1648 (HEADER_V1_SIZE).
- v2 (lines 136-141): at 1648 `<IQ` → `dtb_size`, `dtb_addr`; requires file ≥ 1660 (HEADER_V2_SIZE).
- `header_version` not in {0,1,2} → HeaderError (lines 142-143).

`compute_layout` (lines 148-169): offsets are derived purely from header sizes (the v0-v2 header has no component offset fields except `recovery_dtbo_offset`):
- `kernel_off = page`
- `ramdisk_off = kernel_off + align(kernel_size, page)`
- `second_off = ramdisk_off + align(ramdisk_size, page)`
- `recovery_dtbo_off = second_off + align(second_size, page)`
- `dtb_off = recovery_dtbo_off + align(recovery_dtbo_size, page)`
- `end` = per version: v0 after second; v1 after dtbo; v2 `dtb_off + align(dtb_size, page)`.

### 2.5 Header field checks (lines 421-486)

If `parse_header` raises → FAIL + early return (lines 421-425); else `[PASS] boot image header parses` (426-428). Then:

| # | Check | Lines | Pass criterion |
|---|---|---|---|
| 1 | magic == `ANDROID!` | 439 | tautological after parser |
| 2 | `header_version` == BoardConfig | 440-441 | 2 |
| 3 | `page_size` == BoardConfig, ≥ 2048, power of two | 442-445 | 4096 |
| 4 | `header_size` == stock header size | 446-447 | 0x67C (1660) |
| 5 | `os_version` == stock | 448-449 | 0x1400014C (Android 10.0.0, patch 2020-12) |
| 6 | `kernel_addr` == base + `BOARD_KERNEL_OFFSET` | 450-451 | 0x8000 |
| 7 | `ramdisk_addr` == base + `BOARD_RAMDISK_OFFSET` | 452-454 | 0x1000000 |
| 8 | `second_addr` == base + second_offset | 455-457 | 0xF00000 |
| 9 | `tags_addr` == base + `BOARD_KERNEL_TAGS_OFFSET` | 458-459 | 0x100 |
| 10 | `dtb_addr` == base + `BOARD_DTB_OFFSET` | 460-461 | 0x1F00000 |
| 11 | `name` field == "" | 462 | 16-byte name empty |
| 12 | `extra_cmdline` == "" | 463 | 1024-byte field empty |
| 13 | `cmdline` (whitespace-normalized) == BoardConfig cmdline | 464-465 | 322 chars |
| 14 | `cmdline` == stock recovery cmdline | 466-467 | equality to stock head / built-in constant |
| 15 | `second_size` == 0 | 468 | no second stage |
| 16 | `kernel_size` == len(prebuilt/Image.gz) (else STOCK_KERNEL_SIZE) | 470-475 | 11,394,799 |
| 17 | `ramdisk_size` > 0 | 476 | any positive value (no upper bound / no size floor) |
| 18 | `recovery_dtbo_size` == len(refs/_dtbo_trimmed.img) | 477-480 | 117,968 |
| 19 | `recovery_dtbo_size` == STOCK_RECOVERY_DTBO_SIZE | 481-482 | 117,968 |
| 20 | `dtb_size` == len(refs/_dtb.bin) | 483-485 | 512,494 |
| 21 | `dtb_size` == STOCK_DTB_SIZE | 486 | 512,494 |

Not checked in the header: `id` (bytes 576-608) — parsed at line 118, never referenced again. Stock `id` is non-zero: `b6161e3021d6b226f2a2dead708db1ccefadb603` + 12 zero bytes (stock boot.img likewise `4d06b5b2…` + 12 zeros).

### 2.6 Layout / alignment / size checks (lines 488-515)

| Check | Lines | Criterion |
|---|---|---|
| computed layout INFO | 489-493 | offsets + end |
| offsets page-aligned | 494-498 | **tautology**: offsets come from `align()` with a power-of-two page, cannot fail |
| `recovery_dtbo_offset` == computed rd offset (when v≥1 and size>0) | 499-503 | equality |
| else `recovery_dtbo_offset` in (0, computed) | 504-508 | fallback branch (unreachable here since dtbo size 117968 is enforced) |
| image not truncated: `image_size >= layout["end"]` | 509-510 | ≥ |
| `image_size < exp_partition_size` | 511-513 | **strict `<`** 100,663,296 |
| `layout["end"] < exp_partition_size` | 514-515 | strict `<` |

If truncated, payload checks are skipped with a FAIL and return (lines 518-520).

### 2.7 Payload checks (lines 522-583)

Region slicing from computed offsets and header sizes (lines 522-533).

**Kernel**
- First 3 bytes `1f 8b 08` (gzip) (lines 536-537).
- SHA-256 of kernel region == SHA-256 of `prebuilt/Image.gz` (lines 538-540). Kernel is trusted only through this prebuilt file; there is no independent stock-kernel anchor.
- `gzip.decompress(kernel)` succeeds and len > 0 (lines 541-545). Workspace prebuilt decompresses to 32,981,504 bytes (matches `root/firmware/boot_kernel.raw` size; note the decompressed kernel's ELF/ARM64 Image header is not checked).
- No check that decompressed kernel is an ARM64 Linux Image (`ARM\x64` magic at offset 0x38), no kernel config/version check.

**Ramdisk**
- First 3 bytes `1f 8b 08` (lines 548-549).
- First 4 bytes != `04 22 4d 18` (LZ4) (lines 550-551) — **redundant/dead**: if it were LZ4 the gzip-magic check already failed; cannot fail independently.
- `gzip.decompress(ramdisk)` → newc/crc cpio parse via `cpio_list_names` (lines 552-559). `cpio_list_names` (lines 242-267):
  - Walks 110-byte newc headers; magic must be `070701` or `070702` (lines 249-251).
  - Parses all 13 hex fields (lines 252-255) but **keeps only `filesize=fields[6]` and `namesize=fields[11]`** (lines 256-257). Mode (`fields[1]`), uid/gid (`fields[2..3]`), nlink, mtime, dev/rdev, CRC (`fields[12]`) and file contents are discarded.
  - Name must fit (lines 258-259), NUL-split, UTF-8 replace-decoded (lines 260-261); advances 4-byte-aligned (lines 262-263); stops at `TRAILER!!!` (lines 264-265); raises if no trailer (line 267).
  - `normalize_cpio_name` (lines 233-239): replaces `\`, strips leading `./` and `/`, strips trailing `/`. **No type check** — a directory or symlink entry normalizes to the same name as a regular file.
- Required entry names (lines 51-56, 561-564): `init`, `sbin/recovery`, `system/etc/twrp.flags`, `init.recovery.qcom.rc` — existence of the name in the list only.
- Decrypt presence proxy (lines 57, 565-568): at least one entry name matches regex `qcom_decrypt|qseecomd|keymaster|gatekeeper` (case-insensitive) anywhere in the path. No specific binary, no content/ELF check.
- No check of: `system/etc/recovery.fstab` presence/content, `twrp.flags` content, cpio mode/uid/gid, regular-file type, non-zero size, ELF magic, symlink targets, `import` directives in `init.recovery.qcom.rc` (`import /init.recovery.qcom_decrypt.rc`), TWRP version/props strings, `file_contexts`, kernel modules, ramdisk size vs stock.

**DTBO region**
- `dtbo_bytes == refs/_dtbo_trimmed.img` (lines 571-573).
- Region length == 117,968 (lines 574-575).
- No structural dtbo table parse (magic `0xd7b7ab1e`, entries); raw equality is used instead.

**DTB region**
- `dtb_bytes == refs/_dtb.bin` (lines 578-580).
- Region length == 512,494 (lines 581).
- `dtb_bytes == prebuilt/dtb/*.dtb` concat (lines 582-583) — redundant with lines 393 and 579.
- No FDT magic parse (`0xd00dfeed`); raw equality to refs is used instead.

### 2.8 Report / result logic (lines 270-301, 586-617)

- `Report` collects PASS/FAIL/INFO; `render` prints `[STATUS] name: detail` and `RESULT: PASS|FAIL (N passed, M failed)`.
- `run_checks` is wrapped in `try/except Exception` → FAIL `unexpected verifier error` (lines 610-613), so no silent crash.
- `result = "PASS" if not report.failed else "FAIL"`; exit 0 on PASS, 1 otherwise (lines 615-617).
- Empirically a passing run emits **45 PASS, 0 FAIL** checks (with all refs/prebuilt present).

---

## 3. Red-team: ways a broken/wrong image can falsely pass

### R1 (CRITICAL, empirically proven) — Almost arbitrary ramdisk passes

The only ramdisk gates are: gzip magic, gzip→newc-cpio decompression, four entry **names** present, and one name matching `qcom_decrypt|qseecomd|keymaster|gatekeeper` (lines 548-568). Consequently an image with a useless/broken ramdisk passes with `RESULT: PASS (45 passed, 0 failed)`, exit 0.

Proof: constructed a synthetic 12,038,144-byte v2 image in a temp file using the real prebuilt kernel (11,394,799 B), real dtbo and dtb from refs, stock header values with **`id` zeroed**, and a **192-byte gzip ramdisk** containing 5 empty cpio entries:
- `init` — empty regular file, mode 0644 (non-executable)
- `sbin/recovery` — **directory** (mode 040755), zero bytes
- `system/etc/twrp.flags` — empty file, mode 0600
- `init.recovery.qcom.rc` — empty file, mode 0600
- `vendor/whatever/libkeymaster_nothing.so` — empty file (only to satisfy the regex)
- no `system/etc/recovery.fstab`, no decrypt binaries, no libs, no TWRP binary.

Output: `RESULT: PASS (45 passed, 0 failed)`, `EXIT_CODE: 0`. So any broken TWRP build (missing binary/libs, empty files, wrong permissions, stale/empty fstab, non-TWRP recovery) still passes.

### R2 — CPIO mode/type/uid/gid/content ignored

`cpio_list_names` discards `fields[1]` (mode), `fields[2]` (uid), `fields[3]` (gid), nlink, CRC and file data (lines 252-266). `normalize_cpio_name` strips trailing `/`, so a directory or dangling symlink counts as `init`/`sbin/recovery`/`twrp.flags`. Wrong permissions (e.g., `init` non-executable, binaries owned by non-root, rc 0600) or empty files pass — confirmed by R1. `070702` CRC field is never validated.

### R3 — Decrypt check is a name regex, not a binary check

Line 565-568 matches any path containing `keymaster`, `gatekeeper`, `qseecomd` or `qcom_decrypt`. An empty file named `vendor/whatever/libkeymaster_nothing.so` satisfied it in R1. A build that removed `qcom_decrypt`/`qseecomd` but has an unrelated path containing "keymaster" passes; conversely a build with real decrypt support under other names would fail (false negative).

### R4 — No `recovery.fstab` check and no partition coverage check

`system/etc/recovery.fstab` is not even required (lines 51-56). `twrp.flags` only needs its name to exist; its content is never compared to `device_tree_juniper\twrp.flags` or parsed. Nothing enforces that the fstab/flags cover the partition table (`boot, recovery, dtbo, vbmeta, system, vendor, product, csc, metadata, data, cache, persist, misc, modem, bluetooth, sdcard1, usb-otg` in the device tree files), nor that `/dev/block/bootdevice/by-name/...` entries are syntactically valid. A ramdisk with an empty or truncated fstab/flags passes.

### R5 — No TWRP identity/version check

No check for "TWRP"/"twrp" strings, `ro.twrp.version`, `TW_DEVICE_VERSION`, `prop.default`/`default.prop`, or TWRP-specific binaries (`sbin/recovery` content). A stock AOSP-style recovery ramdisk (or wrong-device TWRP ramdisk) with four planted entries passes — as long as a decrypt-regex-matching name exists.

### R6 — Header `id` field never verified

`hdr["id"]` is parsed (line 118) and never used. Stock header carries a non-zero SHA-1+12-zero id (`b6161e3021d6b226f2a2dead708db1ccefadb603000000000000000000000000` in `refs/_stock_recovery_head.bin`). A header with stale/zero/wrong `id` (as in R1) passes. `mkbootimg` computes `id = SHA1(kernel‖ramdisk‖second‖dtbo‖dtb)` (20 bytes, zero-padded to 32).

### R7 — Trust-anchor gaps

- All address/page/header_version expectations come solely from mutable `BoardConfig.mk` (lines 338-361). The stock header dump (parsed at 407) already contains `page_size=4096`, `header_version=2`, addresses `0x8000/0x1000000/0xF00000/0x100/0x1F00000`, sizes and `recovery_dtbo_offset=0x149D000`, but only `os_version`, `header_size` and `cmdline` are taken from it (lines 416-418). Editing BoardConfig + building accordingly (e.g., different `BOARD_KERNEL_BASE`/offsets) would pass with no independent anchor.
- Kernel is anchored only to `device_tree_juniper/prebuilt/Image.gz` (lines 539-540) — itself never compared to a reference. A wrong/replaced prebuilt kernel passes. (Note: `root/firmware/boot_kernel.bin` exists and has the identical sha256 `d5c73d254f0236f21d81117724fe5533738f1c1d76d4c881621b10c018ca8767`, so an independent anchor is readily available.)
- `_stock_recovery_head.bin` parse failure is only INFO (lines 411-412), silently falling back to built-in constants instead of FAIL.
- Silent defaults mask missing BoardConfig vars: `BOARD_KERNEL_BASE` → 0 (line 338), `BOARD_RECOVERYIMAGE_PARTITION_SIZE` → stock (lines 346-348), `--second_offset` → 0x00F00000 (lines 353-355).

### R8 — Trailing garbage accepted; partition-size boundary

The image may contain arbitrary bytes after `layout["end"]` up to `exp_partition_size - 1` (only `image_size >= end` at 509 and `< partition_size` at 511 are checked). No check that padding is zero or that size equals `end` (or `end` + known trailing). Conversely, `image_size < exp_partition_size` is strict: a valid image filling the partition exactly (100,663,296 bytes) would **fail** (line 511).

### R9 — Resource exhaustion / unbounded processing (robustness, not false pass)

- `image_path.read_bytes()` (line 321) reads the whole file before any size bound; a huge file can exhaust memory. `prebuilt/dtb/*.dtb` reads are also uncapped (line 386).
- `gzip.decompress` on kernel (line 542) and ramdisk (line 554) is uncapped: a crafted ramdisk up to partition size (~96 MiB) can decompress thousands-fold (gzip bomb) and thrash memory before the `except` catches `MemoryError`. No cap on entry count or decompressed bytes.

### R10 — Tautological / redundant checks inflating the pass count

- "offsets page-aligned" (lines 494-498) cannot fail: offsets are computed with `align()` using a power-of-two page (validated at 97-98).
- "magic == ANDROID!" (line 439) cannot fail after `parse_header` (90-92).
- "ramdisk is not LZ4-compressed" (lines 550-551) cannot fail once gzip magic (548) passes (LZ4 would already fail 548).
- "kernel sha256 == prebuilt … else False" (lines 539-540) and kernel_size fallback (470-475): if prebuilt missing, `load_file_bytes` already FAILed (380).
- "dtb region == prebuilt concat" (lines 582-583) is implied by 393 + 579.

### R11 — Parser bugs / fragilities

- `parse_header` length check uses `min(page_size, HEADER_V0_SIZE)` (lines 100-102) instead of requiring a full `page_size` header page; a v0 header file of 1632 bytes with page_size=4096 parses (later `image_size >= end` catches it, so not a false pass). Also `header_size` defaults to 0 for v0 (line 122).
- `strip_make_comment` regex `(^|\s)#.*$` (lines 172-173) does not strip `#` directly attached to a value (`X:=a#b` keeps `a#b`, whereas GNU make starts a comment at `#`), and would truncate a quoted value containing ` #`. Not triggered by current BoardConfig.
- `parse_make_vars` ignores `ifeq/ifneq/ifdef/include/override/export` and `::=`; it would take both branches of a conditional sequentially. Current BoardConfig has none (lines 1-140 checked), but the parser is fragile against future edits.
- `exp_second_off` line 355 (`parse_make_int` on `--second_offset`) sits **outside** the try/except (337-351); a malformed value raises ValueError and becomes a generic `unexpected verifier error` FAIL in `main` (610-613) rather than the BoardConfig check.
- `--second_offset` is the only offset read from `BOARD_MKBOOTIMG_ARGS`; `--ramdisk_offset/--tags_offset/--dtb_offset/--header_version` overrides in `BOARD_MKBOOTIMG_ARGS` are ignored in favor of `BOARD_*_OFFSET` variables (currently identical in BoardConfig line 107, so no discrepancy).
- `parse_make_int` uses `int(v, 0)`, which rejects zero-padded decimals like `04096` (Python 3). Not currently used.
- Unreadable image (line 321) and unreadable dtb file (line 386) are not caught locally; they surface as generic `unexpected verifier error` FAIL (acceptable failure mode, poor message).
- Docstring says exit 2 for "usage / unreadable input" (line 17); missing image returns exit 1 (318-320).
- No AVB/vbmeta modeling at all: no detection of an unexpected `AVBf` footer in the image, no check against `refs/_vbmeta.img` / `_vbmeta_system.img`, so a PASS image can still be rejected by the bootloader if vbmeta verification is not disabled, and an image with an unexpected AVB footer is accepted silently.
- In-WSL build gate (`wsl_twrp_build.sh` lines 380-393) returns 0 (skips) if the verifier script or `python3` is missing; failures fall back to manual repack with `mkbootimg.py` (lines 398+). The Windows orchestrator re-verifies the final image, so this is by design, but the in-WSL gate alone is not fail-closed.

---

## 4. Final verdict logic and `FINAL: PASS` report format

- Verifier itself: `RESULT: PASS (45 passed, 0 failed)` / `RESULT: FAIL (N passed, M failed)` (line 300), exit 0/1 (lines 615-617).
- `wsl_after_reboot.ps1` wraps it:
  - `$reportPath = Join-Path $root 'twrp_verify_report.txt'` (line 46).
  - Invokes `python verify_twrp_image.py "<image>" --refs "<refsDir>" --devicetree "<deviceTreeDir>"` with a 180 s timeout (lines 363-366).
  - Writes header lines (`TWRP recovery image verification report`, time, image, image size, `verify_twrp_image.py exit code: …`, optional `verify timed out: True`), then the verifier output (lines 370-378).
  - Verdict: `PASS` only if `$vr.ExitCode -eq 0 -and $vout -match 'RESULT: PASS'`; otherwise `FAIL` (lines 380-381).
  - Appends `FINAL: PASS` or `FINAL: FAIL` (line 382) and `verdict line: TWRP_VERIFY_PASS|FAIL` (line 383), writes UTF-8 (no BOM) to `vsmart\twrp_verify_report.txt` (line 384), exits 0 only on PASS (lines 387-392).
  - So `FINAL: PASS` in `vsmart\twrp_verify_report.txt` is produced exclusively by the wrapper, not by `verify_twrp_image.py`. A direct run of the verifier gives `RESULT: PASS` and rc 0 only.

---

## 5. Suggested additional checks and minimal code changes

Ordered by impact.

### 5.1 Parse full cpio entries (fix R1/R2/R3) — ~25 lines in `cpio_list_names` + new checks

Change `cpio_list_names` (lines 242-267) to return dicts instead of names:

```python
# fields: [ino, mode, uid, gid, nlink, mtime, filesize, devmaj, devmin, rdevmaj, rdevmin, namesize, check]
mode, uid, gid, nlink = fields[1], fields[2], fields[3], fields[4]
data_off = name_offset
data = raw[data_off:data_off + filesize]
entries.append({"name": normalize_cpio_name(name), "mode": mode, "uid": uid,
                "gid": gid, "nlink": nlink, "data": data})
# for magic == b"070702": if fields[12] != (~sum(data) & 0xFFFFFFFF): raise ValueError("cpio CRC mismatch")
```

Then in `run_checks` (561-568) index by name (`by_name = {e["name"]: e for e in entries}`), and check:

- Type bits (`mode & 0o170000`): `S_IFREG=0o100000`, `S_IFLNK=0o120000`, `S_IFDIR=0o040000`.
- `init`: `S_IFREG` with ELF magic `\x7fELF` (or `S_IFLNK` whose `data` target resolves to an existing ELF entry); `(mode & 0o111) == 0o111`; uid==0, gid==0.
- `sbin/recovery`: **regular file** (reject directory), `len(data) > 1_000_000` (TWRP binary is multi-MB), starts with `\x7fELF`, `mode & 0o111` executable, uid/gid 0; if TWRP 12.1 ships it as a symlink, resolve the target inside the archive and require the target ELF.
- `system/etc/twrp.flags`, `system/etc/recovery.fstab`, `init.recovery.qcom.rc`: regular files, `len(data) > 0`, uid/gid 0, mode `& 0o022 == 0`, readable bits `0o444`.
- Parse `import <path>` lines from `init.recovery.qcom.rc` and require each referenced path exists in the archive (catches missing `/init.recovery.qcom_decrypt.rc` from the device-tree rc line 9).
- Reject duplicate names / normalize with `posixpath.normpath` and reject `..`.

### 5.2 Concrete decrypt entries + device-tree overlay comparison (fix R3/R4) — ~20 lines

- Replace the generic `DECRYPT_ENTRY_RE` name check (57, 565-568) with explicit required entries matching `device_tree_juniper/recovery/root`:
  - `system/bin/qseecomd`, `system/bin/android.hardware.keymaster@4.0-service-qti`, `system/bin/android.hardware.gatekeeper@1.0-service-qti`, `vendor/lib64/libQSEEComAPI.so`, `vendor/lib64/libkeymasterutils.so`, `vendor/lib64/hw/android.hardware.gatekeeper@1.0-impl-qti.so`, etc. (each: regular ELF, executable where a binary, size > 0).
  - Generic method: walk `dt_dir / "recovery/root"`; for every file, require the same relative path in the ramdisk cpio with identical bytes (`data == p.read_bytes()`) or at least identical size/sha256. This automatically covers `system/etc/recovery.fstab`, `system/etc/twrp.flags`, the decrypt binaries and libs identical to the device tree sources.
- Parse `twrp.flags` and `recovery.fstab` from the ramdisk and require mount-point coverage for at least: `/boot /recovery /dtbo /vbmeta /system /vendor /product /csc /metadata /data /cache /persist /misc /modem /bluetooth` (and `/sdcard1 /usb-otg` if intended). Verify each `by-name` device follows `/dev/block/bootdevice/by-name/<partition>` and is in the known partition list.

### 5.3 TWRP identity check (fix R5) — ~5 lines

- Require `b"TWRP"` (or `b"teamwin"`/`b"twrp"`) in the resolved `sbin/recovery` / `system/bin/recovery` binary data; optionally extract `prop.default`/`default.prop` and assert `ro.twrp.version` or `ro.build.product`/`ro.product.device` contains `juniper` when present.
- Reject stock AOSP recovery fingerprints if desired (e.g., absence of TWRP string). Check `TW_DEVICE_VERSION` string `-1` suffix if embedded in `sbin/recovery`/`twrp.flags`.

### 5.4 Header `id` digest check (fix R6) — ~6 lines

```python
sha = hashlib.sha1()
for blob in (kernel_bytes, ramdisk_bytes, second_bytes, dtbo_bytes, dtb_bytes):
    sha.update(blob)
expected_id = sha.digest() + b"\x00" * (32 - sha.digest_size)  # 20 + 12 zero bytes
report.check(bytes(data[576:608]) == expected_id, "header id == sha1(kernel+ramdisk+second+dtbo+dtb)")
```

(`second_bytes = b""` since `second_size == 0` is enforced; verify formula against `refs/_stock_recovery_head.bin` id `b6161e30…` if stock components are available.)

### 5.5 Independent anchors from stock header (fix R7) — ~10 lines

- Since `stock` is already parsed (lines 405-412), compare image values against the stock header fields too: `page_size`, `header_version`, `kernel_addr`, `ramdisk_addr`, `second_addr`, `tags_addr`, `dtb_addr`, `recovery_dtbo_size`, `dtb_size`, `recovery_dtbo_offset` (all match BoardConfig today).
- Make a parse failure of an existing `_stock_recovery_head.bin` a FAIL (lines 411-412), not INFO.
- Add an independent kernel anchor: compare `prebuilt/Image.gz` and the image kernel region to `root/firmware/boot_kernel.bin` (sha256 `d5c73d254f0236f21d81117724fe5533738f1c1d76d4c881621b10c018ca8767`) or store that sha256 as a constant/refs blob; add `--stock-kernel` optional argument defaulting to `refs/_stock_kernel.gz` or root/firmware path.
- Optionally decompress and check ARM64 Image magic `b"ARM\x64"` at offset 0x38 and compare decompressed sha256 to `root/firmware/boot_kernel.raw`.

### 5.6 Resource bounds (fix R9) — ~10 lines

- Before `read_bytes()` in `run_checks` (line 321): `if image_path.stat().st_size > 256 * 1024 * 1024: FAIL early`.
- Read gzip with a cap:

```python
with gzip.GzipFile(fileobj=io.BytesIO(kernel_bytes)) as gz:
    decompressed = gz.read(64 * 1024 * 1024 + 1)
if len(decompressed) > 64 * 1024 * 1024: raise ValueError("kernel decompressed size cap exceeded")
```

(same for ramdisk with e.g. 192 MiB cap; cap cpio entry count e.g. 50,000).

### 5.7 Minor cleanup / hardening (fix R8/R10/R11) — a few lines each

- Line 511: change strict `<` to `<=` for exact-partition-size images; optionally require trailing bytes after `layout["end"]` to be zero (or reject nonzero trailing bytes / require `image_size == layout["end"]`).
- Remove or downgrade vacuous checks (lines 494-498, 439, 550-551, 582-583) so the pass count reflects real gates.
- `strip_make_comment`: strip `#` anywhere outside quotes (`re.sub(r"#.*$", "", value)` or quote-aware), and fail on unknown make conditionals? At least document limitation.
- Remove silent defaults: fail if `BOARD_KERNEL_BASE` missing (line 338); log INFO when using default `BOARD_RECOVERYIMAGE_PARTITION_SIZE` / `--second_offset`, or require them.
- Wrap line 355 in try/except ValueError so malformed `--second_offset` reports the BoardConfig check.
- `parse_header` line 100: require `len(data) >= page_size` for a valid image (or keep min() but note layout check covers it).
- Optional: verify FDT magic `0xd00dfeed` on `_dtb.bin` blobs and dtbo table magic `0xd7b7ab1e` + entry count on `_dtbo_trimmed.img`; check image contains no unexpected `AVBf` footer (or report presence as INFO/FAIL depending on intended flashing flow), and keep the vbmeta disable step in the operator runbook.
- Wrapper: keep the exit-code-0 requirement (already there); no change needed.

---

## 6. Verification evidence (commands run)

- `python verify_twrp_image.py --help` → usage shown, rc 0.
- `python verify_twrp_image.py` → argparse error, rc 2.
- Hash cross-checks (read-only):
  - `device_tree_juniper/prebuilt/Image.gz` == `root/firmware/boot_kernel.bin` → `d5c73d254f0236f21d81117724fe5533738f1c1d76d4c881621b10c018ca8767`.
  - `device_tree_juniper/prebuilt/dtbo.img` == `refs/_dtbo_trimmed.img` → `79b1fa6a6b89c9d962a331894612312fedc73d71130e4489997fbac28a8b4498`.
  - `refs/_dtb.bin` → `1fd9acf560d9fcee2ec79fdd9f7c747b92d473e8a9fe65afffe61cb3d3eeacc8` (concat of 9 dtbs, 512,494 B).
  - `refs/_stock_recovery_head.bin`: 8192 B, v2, page 4096, kernel_addr 0x8000, ramdisk_addr 0x1000000, second_addr 0xF00000, tags 0x100, os_version 0x1400014C, dtbo 117968@0x149D000, header_size 0x67C, dtb 512494@0x1F00000, `id` = `b6161e3021d6b226f2a2dead708db1ccefadb603` + 12 zero bytes.
- Synthetic broken image test (temp file, deleted): fake 192-byte gzip ramdisk with empty/non-executable/directory entries and zeroed header `id` → verifier output `RESULT: PASS (45 passed, 0 failed)`, exit 0.
- In-memory parser probes: `compute_layout` offsets always aligned; `cpio_list_names` returns names only and accepts directory `sbin/recovery` + empty files + `vendor/etc/keymaster`.
- `twrp_verify_report.txt` not present in `vsmart\` (verification phase has not run).
