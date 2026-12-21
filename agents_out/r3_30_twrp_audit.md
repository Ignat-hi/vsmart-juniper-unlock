# R3-30 — Vsmart Joy 4 "juniper" TWRP 3.7.1_12 stability audit (host-only)

- Date: 2026-12-21
- Scope: working twrp-12.1 (3.7.1_12) build + `device_tree_juniper/` — find remaining issues and propose patches.
- Method: **host-only** (no adb, phone untouched, no tracked file edited). Evidence = cold-boot `recovery.log` (954 lines) and `dmesg` (8160 lines) from `agents_out/_r3_phone/`, ramdisk staging from the existing WSL build tree (`/root/twrp/.../out/target/product/juniper/recovery/root`, already extracted into `agents_out/_r3_twrpaudit/ramdisk/`), TWRP sources in `/root/twrp/bootable/recovery` (copies in `agents_out/_r3_twrpaudit/src/`), device tree under `device_tree_juniper/`, prior reports `r3_31_mtp_verify.md`, `r3_32_twrp_backup_test.md`, `r3_36_mtp_patch.md` (+ `.diff`).
- Verdict: the build is **functionally sound** (boots, decrypts /data, touch, backup/restore path, CLI backup verified by R3-32, MTP verified by R3-31). Found: **2 device-tree defects worth patching (both tiny)**, a small set of cosmetic/misleading flags, 3 source/kernel-level issues that are not device-tree fixable, and 1 device-recheck item (misc/BCB). No data-loss or boot-loop risk found in the device tree itself.

Legend: **VERIFIED** = read in source/log of this audit; **TO CONFIRM** = needs on-device check when a phone session is allowed.

---

## 1. Log classification (cold boot: `_r3_phone/recovery_coldboot.log`, `dmesg_coldboot.txt`)

| # | Evidence (file:line) | Classification | Explanation |
|---|---|---|---|
| 1 | recovery.log:10 `I:TW_EXCLUDE_ENCRYPTED_BACKUPS := true` | Benign / by design | BoardConfig does not set `TW_EXCLUDE_ENCRYPTED_BACKUPS`; `bootable/recovery/Android.mk:400-404` uses `ifneq ($(TW_EXCLUDE_ENCRYPTED_BACKUPS),)` (non-empty -> link libopenaes, empty -> define `-DTW_EXCLUDE_ENCRYPTED_BACKUPS`). So the macro is defined and encrypted backups are excluded. Log prints `true` (data.cpp:921-925). Consequence: "Encrypt backup" option absent — expected for this build. |
| 2 | recovery.log:12 `boot command: boot-recovery` | Benign | `args::get_args` -> `update_bootloader_message` at every start (install/get_args.cpp:60). Normal. |
| 3 | recovery.log:116,129 `SELinux: Loaded file_contexts`; :625 `Full SELinux support is present.` | Benign | No `androidboot.selinux` in BOARD_KERNEL_CMDLINE, no `ro.boot.selinux` property, **0 AVC lines** in the 59 s dmesg window. TWRP is effectively permissive; no denials observed. |
| 4 | recovery.log:212 `I:Failed to load image from indeterminate013, error -1` | Benign (cosmetic) | Theme references an `indeterminate013` image that is not in the portrait_hdpi resources; only an error line, UI unaffected. |
| 5 | recovery.log:234 `I:Loading page singleaction_page` | Benign | Theme page; relevant only for the CLI race in §5. |
| 6 | recovery.log:629-686 logical partitions (`/system_root`, `/product`, `/vendor`, `/csc`) show `Flags: Can_Be_Mounted IsPresent ... Is_Super`, **no** `Can_Be_Backed_Up`/`Can_Be_Wiped` | Expected by design — **documented trap** | `PartitionManager::Prepare_Super_Volume()` (partitionmanager.cpp:3554-3596) forces `Can_Be_Backed_Up=false; Can_Be_Wiped=false` **after** twrp.flags is applied. So `backup=1;wipeingui` on system/vendor/product/csc in twrp.flags is a **no-op**; GUI shows them as not backuppable (expected in dynamic-partition TWRP). |
| 7 | recovery.log:733-776 `/vbmeta_system` shows only `Flags: IsPresent` (no `Can_Be_Backed_Up`, no `Can_Flash_Img`) | Minor gap — see P2 | `/vbmeta_system` is only in `recovery.fstab` (line 22), not in twrp.flags, so it is invisible in GUI and not backuppable (64 KB partition; `/vbmeta` and `/misc` are `IsPresent` only too, also not backuppable). |
| 8 | recovery.log:836 `Alternate_Block_Device: /dev/block/sdg           flags=removable;storage;display="USB OTG"` | **Real device-tree bug — P1** | twrp.flags pre-scan assigns `line_flags.Alternate_Block_Device = ptr` as `std::string` from the 4th column **before** the token's trailing whitespace is NUL'd -> it captures the rest of the line (partitionmanager.cpp:266-330). The `/usb-otg` line (twrp.flags:27) uses the old 4-column form instead of `altdevice=`. Fix below. |
| 9 | recovery.log:893 `I:InfoManager file '/data/recovery/.twrps' not found.` | Benign | First boot after wipe/no settings yet; TWRP creates it later. |
| 10 | recovery.log:934 `E:[MTP] Failed to start usb driver!` | Known, benign, self-healing — source fix exists (R3-36) | `MtpDevHandle::start()` opens `/dev/mtp_usb` without resetting `mFd` first; single-open device -> EBUSY on retry (retry loop in mtp_MtpServer.cpp:101-104, usleep 800 ms x2 ≈ 1.6 s). R3-31 verified MTP works end-to-end from Windows; R3-36 diff (`mFd.reset();` before `mFd.reset(TEMP_FAILURE_RETRY(open(...)))`) removes the error. Source-only, not device tree. |
| 11 | recovery.log:935,941,947 `I:recv error on uevent` | Benign | uevent socket recv interrupted (signal/EINTR) — handled, loop continues. |
| 12 | recovery.log:934-950 brightness `Set_Brightness ... 5/0/200`, `Atomic Commit succeed` | Benign | Normal TWRP screen-dim / button-light handling. |
| 13 | dmesg: 1466 × `syna_tcm_read_message`, ~733 cycles of ~8 `zeroflash` lines (`Failed to find F$35`), ~40 ms period, 7116 of 8160 lines in 59 s | **Kernel-side noise — not device-tree fixable (P3)** | Stock kernel binds `synaptics_tcm_spi spi2.0` (zeroflash retry) while the panel runs Novatek firmware (`novatek_ts_fw.bin`, `novatek_ts_mp.bin` in vendor; no Synaptics TCM firmware in stock vendor inventory). `touchpanel-input` (event1) and `synaptics_tcm_touch` (event3) both exist and **touch works in TWRP**. Effect = CPU time + log spam on the stock kernel; only a kernel/DT change (e.g. disabling the zeroflash polling in the synaptics driver or fixing the panel DT compatible) would stop it. |
| 14 | dmesg: 59 × health@2.0 init control message `Could not find 'android.hardware.health@2.0::IHealth/default'` (1/s) | **Real device-tree defect — P1** | TWRP battery thread (twrp.cpp:424-476) calls the @2.0 `IHealth/default` service every second; the shipped manifest only declares @2.1 and no startable @2.0 service exists (health rcs are `disabled`, no `interface` lines) -> init error 1/s, and battery shows fake 100 % charging. Fix = `TW_USE_LEGACY_BATTERY_SERVICES := true` (twrp.cpp:426-456 reads `/sys/class/power_supply/battery/capacity` and `/status`; qpnp-smb5 battery psy exposes both — `smb5_batt_props[]` at qpnp-smb5.c:1651 includes `POWER_SUPPLY_PROP_STATUS` and `POWER_SUPPLY_PROP_CAPACITY`, `.name = "battery"` at :2020). |
| 15 | dmesg: ~33 charger lines | Benign | qpnp-smb5 charger probe/state output. |
| 16 | dmesg: **0** `avc: denied` lines | Benign | See #3. |
| 17 | recovery.log: time `Thu Jan 15 14:19:07 1970` at start, later `2026-12-20 23:13:13 UTC` | Benign | `QCOM_RTC_FIX` via `/persist/time/ats_2` sets the clock. Timezone defaults to UTC (no `TW_TIMEZONE` set) — cosmetic. |
| 18 | init: imports of missing `init.recovery.services.qcom_decrypt.rc` / `init.recovery.services.qcom_decrypt.fbe.rc` | Benign | `init.recovery.qcom_decrypt.rc` and `.fbe.rc` import helper files that do not exist in the ramdisk; init prints an import error and continues; the services are defined inline. Optional cleanup. |

---

## 2. Device tree / flags audit (read-only review of `device_tree_juniper/`)

### 2.1 `BoardConfig.mk` TW_* flags (lines 119-139)

| Flag | State | Effect / verdict |
|---|---|---|
| `TW_INCLUDE_CRYPTO := true` | set | FBE/`ice` + metadata `wrappedkey` decryption works (log: `User 0 Decrypted Successfully!` L129-133). |
| `TW_USE_LEGACY_BATTERY_SERVICES` | **not set** | -> health@2.0 init error 1/s + fake battery. **Add `:= true` (P1).** |
| `TW_INCLUDE_FASTBOOTD` | not set | Only affects a printf (data.cpp:717-718). Fastbootd binary + rc are present in the ramdisk (init.rc:118 `service fastbootd`, started by `sys.usb.config=fastboot`); `ro.twrp.fastbootd=0` at normal boot (twrp.cpp:388), `tw_fastboot_mode` const is 1 because `PRODUCT_USE_DYNAMIC_PARTITIONS := true` (data.cpp:721-724), so the Reboot->Fastboot button is shown. Harmless as-is. |
| `TW_EXCLUDE_TWRPAPP := true` | set (line 128) | **No-op / misleading.** `me.twrp.twrpapp.apk` is always in the ramdisk via `TWRP_REQUIRED_MODULES` (Android.mk:502-503); the flag is never checked. Either delete the line or patch Android.mk to actually drop the apk + privapp-permissions. Cosmetic (P2). |
| `TW_EXCLUDE_ENCRYPTED_BACKUPS` | not set | -> macro defined -> encrypted backups excluded (see §1 #1). **Do not set `:= true`**: main Android.mk:400-404 uses `ifneq (...,)` so `true` would skip the openaes module while main still links `libopenaes` (twrpTarMain/openaes use `ifeq (..., true)`). Leave unset. |
| `TW_SCREEN_BLANK_ON_BOOT := true` | set (line 132) | Only prints a flag / no functional problem observed (screen blanking does not interfere with touch or boot). |
| `TW_INCLUDE_CRYPTO_FBE := true`, `TW_INCLUDE_FBE_METADATA_DECRYPT := true` (+ `BOARD_USES_QCOM_FBE_DECRYPTION`, `BOARD_USES_METADATA_PARTITION`) | set | FBE + `wrappedkey` metadata decrypt working (log: `User 0 Decrypted Successfully!`). |
| `TW_EXCLUDE_DEFAULT_USB_INIT := true` (line 125) | set | Uses the device's own USB init rc (`init.recovery.usb.rc`); MTP/adb/fastboot functions confirmed working (R3-31, R3-32). |
| `TW_EXCLUDE_APEX := true` (line 127) | set | Matches log `I:Apex is disabled in this build`; expected (APEX not needed for TWRP). |
| `TW_USE_TOOLBOX := true` (line 126) | set | forced/benign; toolbox tools in ramdisk. |
| `TW_INCLUDE_NTFS_3G := true` (line 129) | set | mkfs/fsck + mount.ntfs in ramdisk (Android.mk:619-624). |
| `TW_EXTRA_LANGUAGES := true`, `TW_DEFAULT_LANGUAGE := en` (130-131) | set | `I:LANG: en` in log; fine. |
| `TW_THEME := portrait_hdpi`, `TW_DEVICE_VERSION := 1` (119-120) | set | `I:LANG`, theme scaling 1.0 x 1.21875 in log; fine. |
| `TW_BRIGHTNESS_PATH := /sys/class/backlight/panel0-backlight/brightness`, `TW_MAX_BRIGHTNESS 255`, `TW_DEFAULT_BRIGHTNESS 200`, `TW_FRAMERATE 60` (121-124) | set | Brightness file found; `Set_Brightness 200` in log; fine. |
| `RECOVERY_SDCARD_ON_DATA := true` | set | log line 3; `/data/media/0` emulated storage working. |
| `TW_HAS_MTP` / MTP flags | via Android.mk:236-238 | MTP works (R3-31). |
| `TW_FORCE_KEYMASTER_VER` | not set | Android.mk:465-467; keymaster@4.0-service-qti + gatekeeper@1.0-service-qti + qseecomd + keystore2 present in ramdisk; decryption succeeded. |
| `TW_INCLUDE_FBE` / metadata | dynamic | `wrappedkey` metadata decryption working. |

### 2.2 `recovery.fstab` vs `twrp.flags` (mount points / backup)

- `recovery.fstab` (31 lines): `/system_root`, `/product`, `/vendor`, `/csc` (super), `/cache`, `/data` (L17), `/misc`, `/vbmeta`, `/vbmeta_system` (L22), `/persist`, `firmware_mnt`/`bt_firmware`/`dsp` (L26-29), `/sdcard1` (L30), `/usb-otg` (L31).
- `twrp.flags` (27 lines): lines 11-25 = partition flags; line 26 `/sdcard1 auto /dev/block/mmcblk0p1 flags=...`; line 27 `/usb-otg auto /dev/block/sdg1 /dev/block/sdg flags=removable;storage;display="USB OTG"`.
- `/super` is auto-added by Prepare_Super_Volume/Setup_Super_Partition (partitionmanager.cpp:3626-3659) as dd, 4,608 MB, `Can_Be_Backed_Up IsPresent Can_Flash_Img` — that is the **only** way the dynamic partitions are backed up (raw super image). `backup=1;wipeingui` in twrp.flags for system/vendor/product/csc = no-ops (§1 #6).
- `/vbmeta_system` only in recovery.fstab -> `IsPresent` only (invisible in GUI). Optional: add to twrp.flags (`backup=1;display="VBMeta System"`) if a 64 KB dd image is wanted (P2).
- `/sdcard1` node `/dev/block/mmcblk0p1`: **TO CONFIRM** with a card inserted (stock by-name table has no SD node; `mmcblk0p1` is the usual SD/SDIO numbering but unverified on this device). `/usb-otg` `/dev/block/sdg1` + alt `/dev/block/sdg`: plausible (USB mass-storage host); **TO CONFIRM** with an OTG stick.
- Settings path `/data/recovery/.twrps`; log dir `/cache/recovery/` (`.version`, `log.gz`, `last_log.gz`), tmp log `/tmp/recovery.log` (twrp-functions.cpp:565-605, 1257-1267).
- Encrypted backups: excluded (above). Timezone: UTC default.

### 2.3 Behavioral code paths checked

- `Clear_Bootloader_Message` (twrp.cpp:479) -> `clear_bootloader_message()` (bootloader_message.cpp:175-178) writes a 2048-byte zeroed `bootloader_message` at `BOOTLOADER_MESSAGE_OFFSET_IN_MISC` (0) through `get_misc_blk_device()` -> `ReadDefaultFstab()` -> `/etc/recovery.fstab` (fs_mgr_fstab.cpp:829-852). The `/etc -> /system/etc` symlink and `/system/bin/recovery` exist in the ramdisk; the `/misc` entry parses under the v2 fstab parser (`ReadFstabFile` accepts any fs_type; `defaults` is a no-op flag). No error in the cold-boot log. **TO CONFIRM on device**: read the first 4096 B of `misc` from TWRP — an earlier observation said misc was not zero after TWRP, which would mean the clear path did not stick. Operational rule from R3-23 stays: zero misc first 4 KiB before leaving TWRP.
- `twrp.crash_counter` increments on soft restart; MTP auto-disabled after a soft restart; /data decryption fragile on first restart (observed by R3-32 §2). Source/design, not device tree.
- adb: `ro.secure=0`, `ro.debuggable=1`, `service.adb.root=1`, no `ro.adb.secure` -> root shell without auth (verified by R3-32). Expected for a TWRP recovery.
- `Disable_Stock_Recovery_Replace` (twrp-functions.cpp:1185-1197): standard.

---

## 3. rc / services / SELinux / permissions

- `init.rc`, `init.recovery.qcom.rc`, `init.recovery.usb.rc` present; `service fastbootd` at init.rc:118 (oneshot, class main -> started on `sys.usb.config=fastboot`). Oneshot services that stopped are by design.
- Decrypt chain: qseecomd, keymaster@4.0-service-qti, gatekeeper@1.0-service-qti, keystore2 in ramdisk; `prepdecrypt` scripts log `crypto.ready=1`, `Script complete. Device ready for decryption.` -> FBE user 0 decrypted successfully.
- No SELinux denials in the captured window; no `androidboot.selinux=` cmdline parameter; `ro.boot.selinux` absent.
- Missing imports: `init.recovery.qcom_decrypt.rc` imports `/init.recovery.services.qcom_decrypt.rc`, `.fbe.rc` imports `/init.recovery.services.qcom_decrypt.fbe.rc` — neither file is in the ramdisk. Benign (init logs an import failure, services are inline). Optional cleanup: add empty files or drop the import lines.

---

## 4. Prioritized patch list (report-only; no tracked files edited)

### P1 — real defects, tiny and safe

**P1-A. Battery HAL mismatch — `device_tree_juniper/BoardConfig.mk`**
Add next to the other TW_* flags (after line ~132):
```make
TW_USE_LEGACY_BATTERY_SERVICES := true
```
Removes the 1/s init error `Could not find 'android.hardware.health@2.0::IHealth/default'` and the fake 100 %/charging battery (twrp.cpp:426-456 reads `/sys/class/power_supply/battery/capacity` + `/status`; qpnp-smb5 qcom battery psy exposes both). No ramdisk change needed; the sysfs nodes exist.

**P1-B. `Alternate_Block_Device` pollution — `device_tree_juniper/twrp.flags` line 27**
Replace:
```
/usb-otg auto /dev/block/sdg1 /dev/block/sdg flags=removable;storage;display="USB OTG"
```
with:
```
/usb-otg auto /dev/block/sdg1 flags=altdevice=/dev/block/sdg;removable;storage;display="USB OTG"
```
`altdevice=` is the supported TW flag (`TWFLAG_ALTDEVICE`, partition.cpp:211, applied at 1062-1064). Fixes `Alternate_Block_Device: /dev/block/sdg    flags=removable;...` (recovery.log:836). Optional cosmetic rename `/usb-otg`->`/usb_otg`, `/sdcard1`->`/external_sd` (keep in sync with recovery.fstab:30-31).

### P2 — optional / cosmetic

- **twrp.flags**: add `/vbmeta_system emmc /dev/block/by-name/vbmeta_system flags=display="VBMeta System";backup=1` so the 64 KB vbmeta_system is backuppable (currently only `IsPresent`). Leaving it out is fine.
- **BoardConfig.mk line 128**: remove the no-op `TW_EXCLUDE_TWRPAPP := true` (apk is always included via `TW_REQUIRED_MODULES`, Android.mk:502-503), or actually patch Android.mk to drop `me.twrp.twrpapp.apk` + `privapp-permissions-twrpapp.xml` if the app is unwanted.
- **init**: add empty `init.recovery.services.qcom_decrypt.rc` / `init.recovery.services.qcom_decrypt.fbe.rc` or drop the imports (build patch, not device tree).
- **timezone**: add `TW_TIMEZONE := Asia/Novosibirsk` (or desired) if UTC default is unwanted.

### P3 — source/kernel only (not device tree; files already exist in `agents_out/`)

1. **MTP double-open** — apply R3-36 diff (`agents_out/r3_36_mtp_fix.diff`): `mFd.reset();` before `mFd.reset(TEMP_FAILURE_RETRY(open(mtp_dev_path, O_RDWR)));` in `MtpDevHandle::start()` (`bootable/recovery/mtp/...`). Removes `E:[MTP] Failed to start usb driver!` and the ~1.6 s retry.
2. **CLI `tw_action2_param` race** — see §5.
3. **Synaptics zeroflash loop** (stock kernel): dmesg spam + CPU; touch works. Kernel/DT change only.
4. **Soft-restart side effects** (crash_counter, MTP off after soft restart) — TWRP design; avoid soft restarts in workflows.

---

## 5. `tw_action2_param` race in `singleaction_page` — assessment for backup CLI

**Verdict: a single `twrp backup …` command issued one at a time is NOT affected (R3-32 verified a CLI backup end-to-end, sha256 match). Any second command that arrives before the first command's trailing page action has finished can be silently dropped and leave the CLI permanently wedged until the recovery process is killed.**

Mechanism (all VERIFIED in source):

1. `ors_command_read` (GUI thread, gui.cpp:454-509): sets `tw_action=twcmd`, `tw_action_param=<command>`, `tw_has_action2=1`, `tw_action2=page`, `tw_action2_param=PageManager::GetCurrentPage()` (the return page), then `gui_changePage("singleaction_page")`.
2. `singleaction_page` (portrait.xml:885-921) auto-actions: `tw_operation_state==1 -> set tw_page_done=1`; `tw_has_action2==0 -> %tw_action%`; `tw_has_action2==1 -> %tw_action% %tw_action_param%` + `%tw_action2% %tw_action2_param%`. `GUIAction::NotifyVarChange` (action.cpp:352-363) fires `doActions()` on page set / variable change.
3. Thread choice `gui_parse_text(mFunction)` (action.cpp:216-239): `twcmd` is not in the caller-thread set (added at :239 after the loop), `page` is -> the whole batch runs in `ActionThread` (`threadActions` action.cpp:124-137, `run` :139-151, `doAction` :494-508, `doActions` :450-492). Each action's argument is `gui_parse_text`'d at execution time.
4. In `twcmd` (action.cpp:1833-1841): `operation_start("TWRP CLI Command")` -> `Run_CLI_Command` (openrecoveryscript.cpp:680-733) -> at :730 `call_after_cli_command()` -> `ors_command_done()` (gui.cpp:439-453) runs **inside the action thread while twcmd is still active**: `gui_set_FILE(NULL); fclose(orsout); orsout=NULL; if (tw_page_done==0) { close(ors_read_fd); setup_ors_command(); }`. That re-creates `/system/bin/orsin|orsout` and re-opens `ors_read_fd`.
5. `twcmd` then calls `operation_end(0)` (action.cpp:525-561) which sets `tw_operation_state=1` -> notify -> `tw_page_done=1`. The GUI select loop (`if (ors_read_fd > 0 && !orsout)`, gui.cpp:591-604) is now watching orsin again.
6. `ActionThread::run` proceeds to action 2: `gui_parse_text("%tw_action2_param%")` reads the **current** value.

Race window: after `operation_end` cleared the busy state (so the next `ors_command_read` passes its "Failed, operation in progress" guard) and before action 2's `gui_parse_text` (or before the page switch has completed):
- command #2's `ors_command_read` overwrites `tw_action2_param = GetCurrentPage()` = `"singleaction_page"` (the return to `main2` has not happened yet);
- writing `tw_has_action2="1"` again triggers block 3 `doActions()` -> `threadActions` sees `m_thread_running==true` -> `LOGERR "Another threaded action is already running -- not running 2 actions starting with '%tw_action%'"` (action.cpp:124-137) -> command #2's `twcmd` never executes -> its `ors_command_done()` is never called -> `orsout` (fopen'd at gui.cpp:463) stays non-NULL forever -> the select loop never reads orsin again -> **CLI dead until the recovery process is killed**;
- command #1's trailing `page` action reads the clobbered `tw_action2_param` = `"singleaction_page"` -> `page("singleaction_page")` -> `gui_changePage` -> another rejected `threadActions`.

This matches the R3-32 wedge log exactly (`recovery.log` 960-972): `get tw_backups_folder` -> `singleaction_page` -> `operation_start`; then `get tw_storage_path` -> 3 × `Another threaded action is already running`. The root cause is the ordering: the ORS listener is re-armed in `ors_command_done()` **before** the wrapping action finished (`operation_end` + trailing `page` action).

Mitigations:
- **Operational (no rebuild)**: one CLI command at a time; wait until `Set page: 'main2'` appears in `recovery.log` (or `twrp get tw_backups_folder` succeeds) before sending the next. Scripted multi-command sequences (e.g. `twrp set …; twrp get …`, back-to-back backups) must sleep/poll for main2 between commands. If wedged: `kill <recovery pid>` / reboot (soft-restart side effects apply, see §2.3).
- **Source fix options** (one or more): snapshot the action list/args at `threadActions()` (or set `tw_action2_param` before releasing the busy flag); move listener re-arm (`setup_ors_command`) out of `ors_command_done()` to after the trailing page action; in `ors_command_read`, reject a new command while `PageManager::GetCurrentPage()=="singleaction_page"` or until `tw_page_done==1`; in `threadActions`, do not drop — queue or return an error to the caller so `orsout` is closed.

---

## 6. Open items (need device, when allowed)

1. `misc` first 4096 B after TWRP `Clear_Bootloader_Message` — earlier observation said not zeroed; source path looks correct (fs_mgr parses `/misc`, no error logged) -> re-read `od -An -tx1 -N64 /dev/block/by-name/misc` in TWRP. Keep the R3-23 rule (zero 4 KiB before leaving TWRP) regardless.
2. `/sdcard1` (`mmcblk0p1`) and `/usb-otg` (`sdg1`/`sdg`) nodes with real media.
3. After the P1 patches: confirm no health init error 1/s and battery % follows sysfs; confirm `Alternate_Block_Device` line shows exactly `/dev/block/sdg`.
4. Optionally: test 2 back-to-back CLI commands to confirm the §5 wedge still repros on the current build (it did in R3-32) and after any source fix.

---

## Appendix — evidence index (all paths under `C:\Users\Ignat\Downloads\Experiment\vsmart\`)

- `agents_out/_r3_phone/recovery_coldboot.log` (954 lines; key lines 1-15, 116/129, 212, 234, 629-686, 733-776, 836, 893, 934-947)
- `agents_out/_r3_phone/dmesg_coldboot.txt` (8160 lines; pattern counts: 1466 syna_tcm_read_message, ~733 zeroflash cycles, 59 health@2.0 init messages, ~33 charger, 0 AVC)
- `agents_out/_r3_twrpaudit/ramdisk/` (files.txt, prop.default, init.rc, init.recovery.qcom.rc, init.recovery.usb.rc, twrp.flags, recovery.fstab, vintf_all.txt)
- `agents_out/_r3_twrpaudit/src/` (twrp.cpp, twrp-functions.cpp/.hpp, partition.cpp, partitionmanager.cpp, data.cpp/.hpp, openrecoveryscript.cpp/.hpp, startupArgs.cpp/.hpp, variables.h, recovery.cpp, Android.mk, gui/*, orscmd/*, mtp/*, theme/portrait.xml)
- `device_tree_juniper/BoardConfig.mk` (TW_* lines 119-139), `twrp.flags`, `recovery.fstab`
- `agents_out/r3_31_mtp_verify.md`, `agents_out/r3_32_twrp_backup_test.md`, `agents_out/r3_36_mtp_patch.md`, `agents_out/r3_36_mtp_fix.diff`
- `agents_out/_r3_drvmatrix/clones/flop_trinket/drivers/power/supply/qcom/qpnp-smb5.c` (smb5_batt_props line 1651, `.name = "battery"` line 2020)
- `agents_out/_r3_blobs/vendor_inventory.tsv` (novatek_ts_fw.bin, novatek_ts_mp.bin, hdl_firmware.img; no Synaptics TCM firmware)
- `device_tree_extracted/hardware/proc_bus_input_devices.txt`, `sysfs_graphics_backlight_leds_power.txt`, `partitions/by_name_sizes.txt`
- WSL sources read: `/root/twrp/bootable/recovery/install/get_args.cpp`, `bootloader_message/bootloader_message.cpp:175-178`, `/root/twrp/system/core/fs_mgr/fs_mgr_fstab.cpp:444-520, 829-852`, ramdisk staging `/root/twrp/out/target/product/juniper/recovery/root` (`/etc -> /system/etc`, `/system/bin/recovery`, `init.recovery.qcom_decrypt*.rc`).
