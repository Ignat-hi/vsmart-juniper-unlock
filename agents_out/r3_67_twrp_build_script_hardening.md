# R3-67 — wsl_twrp_build_debian.sh hardening: relink_libraries stale recovery-ramdisk guard

Status: **done** — script edited, syntax checked (`bash -n`), helper dry-run 25/25 PASS, 2 sabotage runs fail as expected.

Scope: host-only edit of `C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_twrp_build_debian.sh`.
No build run, no WSL writes, no phone, no commits.
Scratch (gitignored): `C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out\_r3_67_scratch\`
(`test_relink_guard.sh`, `test_output.txt`, `sabotage_check.txt`, `sabotage_check2.txt`).

## 1. Problem encoded

- An incremental `mka recoveryimage` after editing `bootable/recovery/mtp/ffs/MtpDevHandle.cpp`
  rebuilt `out/target/product/juniper/system/lib64/libtwrpmtp-ffs.so` (patched sha256
  `0ad30f17…`) but left the recovery-ramdisk copy
  `out/target/product/juniper/recovery/root/system/lib64/libtwrpmtp-ffs.so` **stale**
  (`829d9aa9…`): the `relink_libraries` phony package (`bootable/recovery/prebuilt/Android.mk`
  → `prebuilt/relink.sh`, which copies `TARGET_OUT_SHARED_LIBRARIES/*.so` into the recovery
  root) was not re-run.
- Known-good manual recovery: delete
  `out/.../recovery/root/relink_libraries-timestamp` and
  `out/.../obj/FAKE/relink_libraries_intermediates/relink_libraries-timestamp` (plus the stale
  recovery-root lib, `recovery.img`, `ramdisk-recovery.img`), then rebuild.
- Raw `mka recoveryimage` output always fails the offline gate (os_version 0x2004063c,
  cmdline `… buildvariant=user buildvariant=eng`, second_addr 0); the script's repack branch
  (`system/tools/mkbootimg/mkbootimg.py` + second_addr patch to 0x00f00000) is the
  final-image path (48/48 PASS), not a failure fallback.

## 2. Changes (file:line)

All in `C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_twrp_build_debian.sh`
(679 lines, LF; `git diff --stat`: 162 insertions, 6 deletions; 523 → 679 lines).

| lines (new file) | change |
|---|---|
| 412–539 | New `relink guard helpers` section, delimited by `# >>> relink-guard helpers >>>` (413) and `# <<< relink-guard helpers <<<` (539); the test extracts this block verbatim. |
| 424 | `RELINK_VERIFY_LIBS_DEFAULT="libtwrpmtp-ffs.so"` — always-checked lib list. |
| 432–439 | `relink_guard_verify_libs` — prints deduped lib basenames: default `libtwrpmtp-ffs.so` plus optional `TWRP_RELINK_VERIFY_LIBS` (space-separated). |
| 445–478 | `relink_guard_preclean <out_dir> [lib...]` — `rm -f` both `relink_libraries-timestamp` files (logs `removed …` or `absent (ok): …`); removes `recovery/root/system/lib64/<lib>` **only if** it exists, the `system/lib64/<lib>` counterpart exists, and `cmp` differs (logs both sha256 as `removed STALE …`); leaves the lib alone if the system counterpart is missing (fresh tree / not yet built). |
| 483–499 | `relink_guard_check <out_dir> [lib...]` — after mka, both copies must exist and have equal sha256; logs `OK <lib> recovery/root == system/lib64 (<sha>)` or `MISMATCH <lib> recovery/root=<sha|MISSING> system/lib64=<sha|MISSING>`; returns 1 on any mismatch. |
| 503–509 | `relink_guard_recovery_cmd` — exact manual recovery command: `cd <OUT_DIR> && rm -f recovery/root/relink_libraries-timestamp obj/FAKE/relink_libraries_intermediates/relink_libraries-timestamp recovery.img ramdisk-recovery.img recovery/root/system/lib64/<libs> && mka -j<jobs> recoveryimage`. |
| 516–538 | `relink_guard_build_recoveryimage <out_dir> <runner-fn> [lib...]` — preclean → runner → check; on mismatch: preclean again + `rm -f recovery.img ramdisk-recovery.img` + re-run runner **once** (bounded) → re-check; if still mismatched, logs both hashes + the manual recovery command and returns 1. |
| 551–553 | `OUT_DIR`, `RECOVERY_IMG`, `RAMDISK_IMG` defined before the build (previously only after mka). |
| 555–564 | `MKA_RC` + `run_mka_recoveryimage` — old inline `mka -j$JOBS recoveryimage 2>&1 \| tee -a "$BUILD_LOG"` wrapped in a function (same `set +u` guard, same `PIPESTATUS[0]`, same `die "mka recoveryimage failed rc=$MKA_RC"` message). |
| 566–574 | Main guard call: `mapfile -t RELINK_LIBS < <(relink_guard_verify_libs)`; logs the checked libs; `relink_guard_build_recoveryimage "$OUT_DIR" run_mka_recoveryimage "${RELINK_LIBS[@]}"`; `die` if it returns non-zero. Runs before the `recovery.img` existence check, verify and repack. |
| 598–608 | Comment above `if verify_image "$RECOVERY_IMG"` explaining why raw mka output fails the gate (os_version 16.1.0 / 2099-12-31 = 0x2004063c vs stock 10.0.0 / 2020-12; cmdline duplicated `buildvariant=user buildvariant=eng`; second_addr 0 vs 0x00f00000) and that the existing else/repack branch (unchanged) is the normal final-image path. |

## 3. Validation evidence

### 3.1 Syntax + line endings (host, Git Bash 5.3.15)

```
$ bash -n wsl_twrp_build_debian.sh && echo SYNTAX_OK
SYNTAX_OK
$ python -c "d=open('wsl_twrp_build_debian.sh','rb').read(); print('bytes',len(d),'LF',d.count(b'\n'),'CR',d.count(b'\r'))"
bytes 34012 LF 679 CR 0
```

No bash LSP server is installed on this host (the 11 enabled LSP plugins have no bash server),
so `bash -n` is the syntax gate. Working-tree file stays LF (0 CR bytes; HEAD blob was also LF).

### 3.2 Helper dry-run (fake out/ tree in temp dir, no build/WSL)

```
$ bash agents_out/_r3_67_scratch/test_relink_guard.sh
extracted helper block: 125 lines from /c/Users/Ignat/Downloads/Experiment/vsmart/wsl_twrp_build_debian.sh
...
SUMMARY: PASS=25 FAIL=0        (exit 0; full log: agents_out/_r3_67_scratch/test_output.txt)
```

Cases exercised (all asserted in `test_relink_guard.sh`):

| case | setup | asserted result |
|---|---|---|
| 1 | stale recovery-root copy (`STALE-RECOVERY-829d9aa9`) vs fresh system copy (`PATCHED-SYSTEM-0ad30f17`), both timestamps present | preclean removes both timestamps and the stale recovery-root lib, prints both sha256 (`a44cfb9b…` != `efff6b7e…`), leaves system lib; after simulated relink copy `check` → rc=0 `OK` |
| 2 | identical copies, timestamps absent | logs `absent (ok)` twice + `already matches`; lib kept; `check` rc=0 |
| 3 | mismatch, direct `check` | rc=1, `MISMATCH libtwrpmtp-ffs.so recovery/root=a44cfb9b… system/lib64=efff6b7e…`, files untouched |
| 4 | recovery-root copy missing | rc=1, `recovery/root=MISSING` |
| 5 | system counterpart missing (recovery copy exists) | preclean leaves the lib `for mka`; `check` rc=1 `system/lib64=MISSING` |
| 6 | both missing | rc=1, both `MISSING` |
| 7 | lib list | default is exactly `libtwrpmtp-ffs.so`; `TWRP_RELINK_VERIFY_LIBS="libaosprecovery.so libtwrpmtp-ffs.so libaosprecovery.so"` → `libtwrpmtp-ffs.so` + `libaosprecovery.so` (deduped) |
| 8 | full flow: first mka rebuilds system lib only (stale recovery copy), second mka relinks | rc=0, runner called exactly 2 times, recovery-root lib fresh, `recovery.img`/`ramdisk-recovery.img` rebuilt on the retry pass, timestamps gone |
| 9 | full flow: mka never relinks | rc=1, runner called exactly 2 times (bounded), `STILL STALE after one auto-retry`, manual recovery command printed (`cd … && rm -f … && mka -j12 recoveryimage`) |
| 10 | `relink_guard_recovery_cmd` text | exact string match |

### 3.3 Sabotage (test must fail when the guard is broken)

- Copy of the script with `relink_guard_check` forced to always match (`if [ "$h_rec" … ]` → `if true; then`):
  `SUMMARY: PASS=14 FAIL=11`, exit 1 (`agents_out/_r3_67_scratch/sabotage_check.txt`).
- Copy with the timestamp `rm -f "$ts"` stubbed out in preclean:
  `SUMMARY: PASS=23 FAIL=2`, exit 1 — `FAIL: case1 both timestamps removed`, `FAIL: case8 timestamps re-removed by retry preclean` (`sabotage_check2.txt`).
- Both sabotage copies were deleted after the runs; the real script is untouched by them.

### 3.4 Why the guard checks an explicit lib list, not every recovery-root .so

Read-only inspection of the current `/root/twrp/out/target/product/juniper` in WSL (no writes):
`recovery/root/system/lib64/` has 168 entries; 155 `.so` names also exist in `system/lib64/`,
and **27 of 155 differ by design** (recovery variants): `libcgrouprc.so`, `libcrypto_utils.so`,
`libfec.so`, `libfs_mgr.so` (559768 vs 559776 B), `libgsi.so`, `libion.so` (`libion.recovery`,
10,656 B), `libjsoncpp.so`, `libkeystoreinfo.so`, `liblp.so`, `liblzma.so`,
`libpackagelistparser.so`, `libpcre2.so`, `libprocessgroup.so`, `libprocessgroup_setup.so`,
`libresetprop.so`, `libsqlite.so`, `libsquashfs_utils.so`, `libsync.so`, `libunwindstack.so`
(534656 vs 569104 B) — and their mtimes are equal or newer in `recovery/root`.
A blanket scan would false-positive. The TWRP-relinked libs are byte-identical
(`libtwrpmtp-ffs.so`, `libaosprecovery.so`, `libminuitwrp.so`, `libfscrypttwrp.so`,
`libtwrpdigest.so`, `libtwadbbu.so`, `libcrecovery.so`, `libtar.so`, `libutil-linux.so`), and
`libtwrpmtp-ffs.so` is currently `0ad30f17d4e6f157c8fa6a017571951a40a22a318cb40b7fc8fbe6541bdf46cd`
in both trees. Hence default list = `libtwrpmtp-ffs.so`, extendable via `TWRP_RELINK_VERIFY_LIBS`.

## 4. Residual risks / notes

- Every script run now deletes both relink timestamps before `mka`, so `relink_libraries`
  always re-runs (~155 libs copied by `relink.sh`; plain `cp` bumps mtimes, so
  `ramdisk-recovery.img`/`recovery.img` will normally be repacked on each run). Incremental
  compilation of C++ objects is unaffected. This is the intended cost of never shipping a
  stale recovery-root copy.
- The auto-retry is bounded to one extra `mka` invocation; persistent mismatch exits 1 with
  both hashes and the manual command in the build log (`$TWRP_LOG_DIR/twrp_build.log`).
- `relink_guard_preclean` deletes the stale recovery-root lib when the system counterpart
  exists and differs; if the system counterpart is absent (fresh tree) it leaves the lib for
  mka. A lib named in `TWRP_RELINK_VERIFY_LIBS` must exist in both trees after mka or the
  build fails (intended).
- The guard checks file hashes in `out/`; it relies on the build graph running
  `relink_libraries` before the ramdisk is packed when its timestamps are missing (proven by
  the 2026-12-21 manual fix: one `mka -j12 recoveryimage` produced a matching recovery-root
  lib and image). It does not re-verify the hash inside `ramdisk-recovery.img`;
  `verify_twrp_image.py` still checks ramdisk entry presence only.
- `core.autocrlf=true` in this repo makes git warn `LF will be replaced by CRLF the next time
  Git touches it`; the working-tree file is LF (verified 0 CR bytes). Do not re-checkout /
  renormalize it before running it under WSL bash.
- WSL tree was only read (`ls`/`stat`/`cmp`/`sha256sum`); nothing was built, flashed or
  committed.
