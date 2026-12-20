# Research brief — Qualcomm EDL / devinfo / firehose route (Vsmart Joy 4, `juniper`, SM6125)

Agent C research, read-only. Nothing on the phone was rebooted, flashed or read from block devices.
All device-side facts below are from read-only `adb shell` queries.

## TL;DR feasibility

The EDL route is technically coherent but **gated by one missing asset: a VinSmart-signed SM6125 UFS Firehose programmer**.

- Entry: `adb reboot edl` works without root on this phone (4pda users: "через адб он в этот режим спокойно заходит"), and hardware EDL/UART test points exist (gsmforum). Not tested by us.
- Loader: SM6125 programmers are public (Xiaomi ginkgo etc.), but the PBL verifies the programmer's X.509 chain against the **OEM PK hash fused in QFPROM** and the OEM ID/SW_ID/HW_ID in the leaf cert. The phone reports **VinSmart OEM_ID 0x016E**; Xiaomi/other-OEM signed loaders should be rejected.
- Working loader: gsmforum says a loader exists "at least in emmc_tool2" (paid Chinese service tool), and the paid gsmforum resource is an EDL backup/dump taken with emmc_tool2. No public VinSmart SM6125 `prog_firehose*.elf/.mbn` was found.
- If a working loader is obtained: dump `devinfo` (LUN 4, partition `sde39`), set u32-LE `1` at offsets `0x10`, `0x18`, `0x1c`, write back, reset. Precedent: alephsecurity 2018 + `edlunlock` (unlocks bootloader and disables boot.img verification, no wipe). **Not yet demonstrated on SM6125 / Android 10 ABL.**
- Dead ends: `fastboot boot testboot.img` (that's a Vsmart Live/eMMC guide, unconfirmed on Joy 4, and a locked AVB bootloader rejects/verifies unsigned images); the PBL short-signature (e=3) flaw (confirmed only on APQ8064/APQ8084/MSM8974, not SM6125).

---

## 1. Read-only device indicators (collected this session)

Command: `adb -s BKG00129482 shell 'ls -l /dev/block/by-name'` (full, 106 entries). Key mappings:

| Name | Device | UFS LUN (sda=lun0 … sdf=lun5) |
|---|---|---|
| `devinfo` | `/dev/block/sde39` | lun 4 |
| `frp` | `/dev/block/sda5` (lun 0, p5) | 0 |
| `misc` | `/dev/block/sda3` | 0 |
| `super` | `/dev/block/sda14` | 0 |
| `boot`, `bootbak` | `sde19`, `sde38` | 4 |
| `dtbo`, `dtbobak` | `sde16`, `sde35` | 4 |
| `vbmeta`, `vbmetabak` | `sde15`, `sde34` | 4 |
| `vbmeta_system`, `vbmeta_systembak` | `sda13`, `sda15` | 0 |
| `abl`, `ablbak` | `sde8`, `sde27` | 4 |
| `xbl`, `xbl_config` | `sdb1`, `sdb2` | 1 |
| `xblbak`, `xbl_configbak` | `sdc1`, `sdc2` | 2 |
| `tz`, `tzbak`, `hyp`, `hypbak`, `keymaster`, `devcfg`, `aop`-less set | `sde2`, `sde21`, `sde3`, `sde22`, `sde10`, `sde13` | 4 |

- A-only layout with separate `*bak` partitions (xbl / xblbak on different LUNs; abl/ablbak, vbmeta/vbmetabak, boot/bootbak on LUN 4). `ro.boot.boot_devices=soc/4804000.ufshc` → UFS.
- Props: `ro.boot.flash.locked=1`, `ro.boot.secureboot=yes`, `ro.boot.verifiedbootstate=green`, `ro.boot.vbmeta.device_state=locked`, `ro.boot.veritymode=enforcing`, `ro.boot.avb_version=1.1`, `ro.oem_unlock_supported=1`, `sys.oem_unlock_allowed=0`, `ro.boot.console=ttyMSM0`, `ro.boot.bootreason=hard-reset`.
- `persist.sys.boot.reason.history` shows earlier `bootloader` boots (someone was in fastboot before, no reboot done by us).
- `/dev`: `crw-rw---- system vendor_qti_diag /dev/diag` exists (no EDL/sahara node; those are USB-mode). `ttyHS0` bluetooth. No `su` binary (`/system/bin/su`, `/sbin/su`, `/su` absent). `/system/bin` directory listing is denied by SELinux (0700/0711) — no info on reboot/edl binaries.
- `/proc/cmdline` etc. read fine; `uname` etc. nothing unusual.

---

## 2. `devinfo` unlock technique

### Exact layout (verified from two independent dumps)

- **Header** (16 bytes): `"ANDROID-BOOT!"` + 3 NUL: `41 4e 44 52 4f 49 44 2d 42 4f 4f 54 21 00 00 00`.
- **Flags**: four little-endian `uint32` at `0x10`, `0x14`, `0x18`, `0x1c` (and the rest zero).
- alephsecurity (Xiaomi ugglite, Android 7/8, 2018) — raw read:
  ```
  00000000  41 4e 44 52 4f 49 44 2d 42 4f 4f 54 21 00 00 00  ANDROID-BOOT!...
  00000010  00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00  ................
  ```
  Quote: *"Setting `1` at offsets `0x10`, `0x18`, and flashing the modified `devinfo` will unlock the bootloader"* → `fastboot oem device-info` → `(bootloader) Device critical unlocked: true`. *"This unlocks the bootloader, and disables the verification of `boot.img`… This will not cause any factory reset."*
  URL: https://alephsecurity.com/2018/01/22/qualcomm-edl-2/
- `lowendmains/edlunlock` README shows the same partition as `hexdump` 16-bit word output:
  ```
  # Unlocked bootloader
  0000000 4e41 5244 494f 2d44 4f42 544f 0021 0000
  0000010 0001 0000 0000 0000 0001 0000 0001 0000
  # Locked bootloader
  0000000 4e41 5244 494f 2d44 4f42 544f 0021 0000
  0000010 0000 0000 0000 0000 0000 0000 0000 0000
  ```
  Note: the "`00 01 …`" look is hexdump's little-endian word display. As bytes at `0x10..0x1f` this is
  `01 00 00 00 | 00 00 00 00 | 01 00 00 00 | 01 00 00 00`
  i.e. u32 LE = 1 at **0x10, 0x18, 0x1c**; 0x14 stays 0.
  URL: https://github.com/lowendmains/edlunlock (also `https://github.com/Giovix92/EDLUnlock` — Xiaomi Mi A1/MSM8953, same pattern; "Relies on noauth/bypassed EDL + devinfo").

### Field meaning / what ABL checks at boot

- Community names for the four u32s: `0x10 is_unlocked`, `0x14 is_unlock_critical`, `0x18 is_unlock_allow`, `0x1c` a further unlock-related flag (edlunlock sets it; aleph did not need it). *Caveat: field names are community convention — I did not retrieve Qualcomm's `DeviceInfoLib` source; offsets are verified from the two dumps above.*
- What is verified: the devinfo unlock flag is parsed by the Qualcomm Android Bootloader (ABL). Locked (`is_unlocked=0`): ABL runs AVB against the OEM key (`vbmeta device_state=locked`, `verifiedbootstate=green`, `ro.boot.flash.locked=1`), rejects unsigned `fastboot flash`/`boot`. Unlocked: orange state (`ro.boot.flash.locked=0`), boot.img verification is not enforced (aleph quote above), fastboot flashing is allowed.
- On this phone `sys.oem_unlock_allowed=0` (no OEM-unlock toggle). `is_unlock_allow` at `0x18` is the flag that gates `fastboot flashing unlock`; writing it together with `is_unlocked` is the EDL shortcut that bypasses the toggle.
- **Unverified for Juniper/SM6125/Android 10**: nobody in the fetched sources reports a devinfo write on this device. The ABL code path is the same Qualcomm edk2 design, so it is plausible, but treat as medium confidence until tested. Back up `devinfo` before touching it; write the whole 4096-byte partition image (not 16 bytes).

---

## 3. EDL entry on SM6125 / Juniper

- **Via adb (software)**: 4pda Vsmart Joy 4 thread, post #5107 (18.08.2022, the_garden_fox): *"Прршиться на что-то другое можно разве что через 9008 режим, то есть на компе через адб он в этот режим спокойно заходит."* ("you can only flash something else via 9008 mode, i.e. from a PC via adb it enters that mode without problems"). Source: https://4pda.to/forum/index.php?showtopic=1012846&st=5100 — this is `adb reboot edl` / `adb reboot 9008` territory; not executed by us.
- **Hardware test points**: gsmforum.ru thread "VSmart Joy 4 [juniper] 4 тестпоинты и прошивка + дамп" by Radiotrance (11.11.24), post #1: *"Лоадер есть как минимум в emmc_tool2. Проблемы решаются перекаткой SM6125."* plus attached photo `joy4_edl_uart.webp` (EDL/UART test points; image itself is behind login/attachment, so exact pads were not readable). URL: https://gsmforum.ru/threads/vsmart-joy-4-juniper-4-testpointy-i-proshivka-damp.347161/
- **Sahara identity** (same gsmforum thread, search-result snippet; full post behind paywall): `Connection with Sahara was successful  Serial: 0x00000000EA3C00A2  HW_ID: 0x0010A0E1016E0000 (VinSmart)  HASH...` → Sahara sees the device as VinSmart, OEM_ID **0x016E**, MSM_ID 0x0010A0E1 (SM6125).
- Key combos (Vol+/Vol− while plugging USB) are the usual trinket method but were not verified for this model in the fetched sources; test points are the documented fallback.

---

## 4. Signed Firehose programmer — the gating question

**How the PBL decides** (primary source, `oscardagrach/qualcomm_pbl_siglen_bug` README, Oct 2026):
> "The PBL: 1. Parses the certificate chain and hashes the root, comparing it against the OEM public key hash burned into QFPROM. 2. Reads `SW_ID` and `HW_ID` out of the leaf certificate's subject OU fields and checks them against the image's declared software ID and the SoC's hardware ID… 3. Computes a keyed digest over the image… 4. Raises the signature to the public exponent `s^e mod n` and compares…"
> "Both [SBL1 and the Sahara programmer] go through the same routine, so one flaw covers both."
URL: https://github.com/oscardagrach/qualcomm_pbl_siglen_bug

Corroboration:
- Qualcomm docs (search snippet, dragonwingdocs "Enable secure boot"): *"The hash of the root certificate is blown into the hardware fuse, which serves as the primary RoT."* (https://dragonwingdocs.qualcomm.com/System/Security/enable-secure-boot)
- Fairphone 5 / QCM6490 thread (search snippet): *"Because Qualcomm Secure Boot is enforced on the QCM6490, flashing partitions over EDL requires an OEM-signed Firehose programmer (.elf/.bin) matching Fairphone's OEM private keys (OEM_ID 0x0042 and matching the PK_HASH above)."*
- bkerler/edl README: *"Issues: Secure loader with SDM660 on Xiaomi not yet supported (EDL authentification)"* — even same-SoC cross-flashing hits the auth wall.

**Consequence for Juniper**: a Xiaomi ginkgo (Redmi Note 8, SM6125) or other-OEM SM6125 loader is signed by a different OEM root; the Vsmart fuse hashes to VinSmart's key and the Sahara hello reports OEM_ID 0x016E, so the PBL will refuse the programmer (Sahara error / "invalid image"). We found **no public VinSmart-signed SM6125 Firehose programmer**.

**Public SM6125 programmers that exist (wrong signature, and some eMMC-not-UFS)**:
- https://github.com/Chernobylll/FireHouse_UFS/blob/main/prog_emmc_firehose_Sm6125_ddr.elf
- https://github.com/hoplik/Firehose-Finder (`fh_collection/9FCADFE3/1/prog_emmc_firehose_Sm6125_ddr.elf`)
- Reddit r/androidroot (ID 11t2ix8): *"all of SD665 firehose files I've found are for UFS, but I need one for eMMC"* — UFS SM6125 loaders circulate, but no Vsmart/VinSmart one found in any of these collections.
- `bkerler/Loaders` has folders per OEM (xiaomi, vivo, oppo, qualcomm, unknown, …) — **no vsmart/vinsmart folder**.

**The known working loader**: gsmforum: *"Лоадер есть как минимум в emmc_tool2"*; emmc_tool2 is a paid Chinese service tool. gsmforum resource "Прошивка VSmart Joy 4 [juniper] бэкап EDL и дамп" (https://gsmforum.ru/resources/vsmart-joy-4-juniper-b-ekap-edl-i-damp.25006/, 11.11.24, paid): *"Бэкап снят через emmc_tool2. Должен быть пригоден для прошивки по EDL, естественно оставить свою EFS."* — i.e. emmc_tool2 can read/flash this phone via EDL, so the loader exists in that tool's bundle.

**4pda corroboration that auth blocks casual flashing** (#5109, The_Java): *"При попытке прошить раздел frp просит аутентификацию и пишет, что отказано в доступе. Без прошивки для qfil разблокировать загрузчик не получиться."* ("When trying to flash the frp partition it asks for authentication and says access denied. Without a QFIL firmware you won't unlock the bootloader.")

**PBL short-signature (e=3) bypass** — checked and discarded: README's confirmed-vulnerable list is APQ8064, APQ8084, MSM8974 PBL only. SM6125 (2019) is not listed; the README says the downstream copies were fixed from ~2016 and keys rotated to e=65537, which removes the cube-root trick. Not a realistic SM6125 route.

---

## 5. Tooling on Windows

- **bkerler/edl** (Python; README: https://raw.githubusercontent.com/bkerler/edl/master/README.md). Windows: `install_edl_win10_win11.ps1` or manual (QC 9008 serial driver + UsbDk, or `--serial`). UFS commands:
  - `edl printgpt --memory=ufs` (safe read; confirms a working signed loader — Sahara/Firehose handshake)
  - `edl r devinfo devinfo.bin --memory=ufs --lun=4` (devinfo = `sde39`)
  - `edl w devinfo devinfo_mod.bin --memory=ufs --lun=4`
  - `edl gpt . --genxml --memory=ufs`, `edl rl dumps --memory=ufs --genxml` (full backup)
  - `edl reset` to reboot
  - `edl secureboot` / `edl qfp` only work on EL3 loaders.
  - `edl modules oemunlock enable` exists ("Unlocks OEM if partition `config` exists, fastboot oem unlock is still needed afterwards") — unlikely to apply (no `config` partition in our by-name list).
- **QFIL / QFILv3**: needs `rawprogram*.xml` + `patch*.xml`; still needs the OEM-signed programmer. **emmc_tool2**: the tool with the working Juniper loader per gsmforum (paid).
- **devinfo edit**: read 4096-byte partition, keep header and all other bytes, set `u32 LE 1` at 0x10, 0x18, 0x1c, write back. Keep an untouched backup.

---

## 6. The "`fastboot boot testboot.img`" claim from 4pda

- Source: 4pda Joy 4 thread, post #4864 (15.04.22, the_garden_fox), quoting a Vietnamese guide: *"Hướng dẫn Unlock bootloader nếu đang ở rom không có OEM unlock … Step 1: root tạm thời máy bằng câu lệnh `fastboot boot testboot.img` … Step 3: … `dd if=/sdcard/xbl.img of=/dev/block/platform/soc/7c4000.sdhci/by-name/mmcblk0p1` … `mmcblk0p4` … `mmcblk0p29` … `reboot bootloader` … Step 4: `fastboot boot twrp.img` … Step 5: flash rom gsi … bật oem unlock … Step 6: `fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img`."* URL: https://4pda.to/forum/index.php?showtopic=1012846&st=4860
- **It is not a Joy 4 guide.** It links to the Vietnamese Vsmart **Live** guide (`tinhte.vn/threads/vsmart-live-huong-dan-unlock-boot-root-teamwin-rom.3040031`) and uses Vsmart Live eMMC paths (`7c4000.sdhci`, `mmcblk0p1/4/29`) — different SoC (SDM675-class, eMMC vs Juniper SM6125 UFS).
- **Never confirmed on Joy 4.** Post #4878 (Monarx757): *"Я так понимаю что пост о root фэйк, или каму-то все же удалось?"*; #4881 (the_garden_fox): *"судя по отсутствию ответов, рут так и не пришёл."* ("judging by the lack of replies, root never arrived").
- **Why it can't work on a locked device**: AOSP verified-boot docs: *"If a device is LOCKED, the bootloader goes through the steps in VerifyingBoot to verify the device's software"* (https://source.android.com/docs/security/features/verifiedboot/device-state); *"Devices intended for retail should be shipped in the locked state … to ensure that attackers can't compromise the device by installing a new system or boot image"* (https://source.android.com/docs/core/architecture/bootloader/locking_unlocking). XDA reports show locked bootloaders rejecting `flash`/`boot` ("A locked bootloader rejects commands like flash, boot, and update"; "FAILED (remote: 'Failed to load/authenticate boot image: Load Error')"): https://xdaforums.com/t/phone-bricked-stuck-in-fastboot-mode.4514443/ , https://xdaforums.com/t/solved-stuck-in-fastboot-with-locked-bootloader.4312727/ . On Qualcomm Android 10 ABL `fastboot boot` runs the same AVB verification, and an unsigned `testboot.img` cannot chain to the Vsmart key. **Dead end.**

---

## 7. Practical assessment

1. **Obtain a VinSmart-signed SM6125 UFS Firehose programmer** (emmc_tool2 bundle, repair-shop leaks, gsmforum/4pda paid files, Vietnamese Vsmart groups). Without it, EDL cannot even read `devinfo`. A first, harmless check with a candidate loader is `edl printgpt --memory=ufs` — it either enumerates LUNs/GPT or Sahara errors out.
2. **Dump `devinfo`**, confirm header `ANDROID-BOOT!`, keep a backup.
3. **Patch** `u32 LE 1` at `0x10`, `0x18`, `0x1c`; write LUN 4 `devinfo`; `edl reset`.
4. **Expect** orange state / `ro.boot.flash.locked=0`; then flash patched `boot` (and `vbmeta` with verity/verification disabled if needed).
5. **Risks**: wrong LUN/sector write can brick (write only `devinfo` at LUN 4); a loader failure at Sahara is harmless. `devinfo`-only unlock on SM6125/Android 10 ABL is precedent-backed but unconfirmed for Juniper — if ABL also validates an unlock token in secure storage (RPMB) or enforces anti-rollback, the devinfo write alone would not flip the state.
6. **Dead ends confirmed**: Xiaomi/other-OEM SM6125 loaders (OEM PK hash / OEM_ID 0x016E mismatch), PBL e=3 short-sig bug (old chips only), `fastboot boot testboot.img` (Vsmart Live eMMC guide, unconfirmed, AVB blocks on locked bootloader).

### Sources
- https://alephsecurity.com/2018/01/22/qualcomm-edl-2/
- https://github.com/lowendmains/edlunlock · https://github.com/Giovix92/EDLUnlock
- https://gsmforum.ru/threads/vsmart-joy-4-juniper-4-testpointy-i-proshivka-damp.347161/ · https://gsmforum.ru/resources/vsmart-joy-4-juniper-b-ekap-edl-i-damp.25006/
- https://4pda.to/forum/index.php?showtopic=1012846&st=5100 (posts #5107, #5109) · https://4pda.to/forum/index.php?showtopic=1012846&st=4860 (posts #4864, #4867, #4878, #4881)
- https://raw.githubusercontent.com/oscardagrach/qualcomm_pbl_siglen_bug/main/README.md
- https://raw.githubusercontent.com/bkerler/edl/master/README.md · https://github.com/bkerler/Loaders · https://github.com/hoplik/Firehose-Finder · https://github.com/Chernobylll/FireHouse_UFS
- https://www.reddit.com/r/androidroot/comments/11t2ix8/sm6125_sd665_emmc_firehose_file_for_qfil_needed/
- https://source.android.com/docs/security/features/verifiedboot/device-state · https://source.android.com/docs/core/architecture/bootloader/locking_unlocking
- https://xdaforums.com/t/phone-bricked-stuck-in-fastboot-mode.4514443/ · https://xdaforums.com/t/solved-stuck-in-fastboot-with-locked-bootloader.4312727/
- Fetch failures: temblast.com loaders table (timeout), deepwiki zenlty/Qualcomm-Firehose (Vercel 429); Qualcomm "Enable secure boot" and Fairphone 5 thread are search-snippet-only.
