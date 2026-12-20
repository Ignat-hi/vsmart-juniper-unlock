# Vsmart Joy 4 (`juniper`) — public web research

Date: 2026-12-20
Scope: public web sources only. No adb, no phone access, no subagents, no system changes.
Evidence tags used below:

- **[V]** — URL fetched in this session (HTTP 200 and content read).
- **[S]** — search-result snippet only (page 403/login-walled/JS-only).
- **[L]** — local workspace artifact (our own captures / RE, **not public**); included only where a public fact needs cross-checking.
- **[X]** — link from an older research pass, not re-verified today.

---

## 0. Bottom line

1. **No public TWRP, custom ROM, device tree, kernel source, or unlock tool exists for `juniper` (Vsmart Joy 4).** GitHub, XDA, 4PDA, Vietnamese forums and search engines return nothing juniper-specific except firmware/dump archives and repair threads. The only GitHub repo about juniper is a stock firmware dump, `THE-Neutron/vsmart_juniper_dump`.
2. **No public bootloader unlock method exists.** VinSmart left the phone market in May 2021 and shut down its unlock verification servers; the Joy 4 shipped with VOS 3.0 / Android 10 (server-gated unlock, no "OEM unlocking" toggle). 4PDA consensus: bootloader cannot be unlocked; `fastboot flashing unlock` is denied.
3. **The one public vulnerability class that plausibly applies is CVE-2021-1931** — Qualcomm ABL `fastboot` RX-buffer overflow (CWE-120, CVSS 3.1 6.7 Medium). Qualcomm's affected-version list explicitly includes **SD665, SD662, QCM6125, QCS6125**. The upstream edk2 fix (commit `0727b7b`, 2020-11-18) is exactly the 1 MiB RX buffer vs 16 MiB `GetXfrSize()` mismatch. Public exploits exist for other Qualcomm devices (BlackBerry KEY2, Sony Xperia, Meta Quest); **no juniper exploit exists publicly**. [L] Our own ABL RE says juniper's ABL (build stamp 2020-12-08) still contains the vulnerable 1 MiB-RX / 16 MiB-re-arm pattern and is reachable from locked fastboot — that is local work, not public.
4. **Model identifier is not "VDRV...".** `ro.product.model` is `Joy 4`; the project code is V441: build IDs `V441A_OPN_U_A3_201022` (juniper_open) and `V441E_RUS_U_A3_201022` (juniper_rus). Fingerprint for the dump: `vsmart/juniper_open/juniper:10/QKQ1.200603.001/V441A_OPN_U_A3_201022:user/release-keys`. [V]
5. **For our device tree**, the public stock dump confirms most of our `recovery.fstab` verbatim (logical `csc`, `metadata` wrappedkey, userdata `fileencryption=ice,wrappedkey,...`, `firmware_mnt`, `dsp`, `bt_firmware`). It also answers two open questions: the SD slot is the SDHCI controller `4784000.sdhci` (so `/dev/block/mmcblk0p1` is the natural node, not `mmcblk1p1`), and OTG is the dwc3 xHCI host (`xhci-hcd.0.auto*`, stock vold mount `/storage/usbotg`) — the `/dev/block/sdg1` block letter remains an unverified guess.
6. **Nobody has reported any working TWRP feature on juniper** (no build exists). The reusable references are SM6125/trinket trees (ginkgo, laurel_sprout, trinket-common) and the Vsmart `casuarina` (Joy 3) trees, including official LineageOS support.

---

## 1. Search method and results (what was run, what was blocked)

Queries actually run (DDG, RU + EN), among others:

- `Vsmart Joy 4 TWRP`
- `Vsmart Joy 4 juniper прошивка root`
- `Vsmart Joy 4 разблокировка загрузчика`
- `vsmart juniper device tree github`
- `Vsmart Joy 4 fastboot getvar`
- `SM6125 juniper`
- `vsmart twrp`, `vsmart joy`, `twrp_juniper`, `V441E_RUS`, `vsmart juniper dump`, `juniper abl`
- `Vsmart fastboot vsm get-session unlock command`
- `"Vsmart Joy 4" root TWRP custom ROM`
- `4pda Vsmart Joy 4 juniper прошивка форум`
- `gsmforum VSmart Joy 4 juniper тестпоинты прошивка дамп`
- `nura wiki Vsmart Joy 3 casuarina unlock bootloader`
- `"wall of shame" Android bootloader unlock Vsmart permanently locked`
- `Pentest Partners Breaking the Android Bootloader Qualcomm Snapdragon 660`
- `voz.vn Up rom Vsmart Joy 4`, `voz.vn Unlock Boot Loader Vsmart Joy 4`

Also: GitHub API (`gh search repos/code/users` for `vsmart juniper`, `twrp_juniper`, `vsmart twrp`, `twrp vsmart`, `vsmart joy`, `juniper vsmart`, `SM6125`, `"VDRV vsmart"`), and `gh api` existence checks for every repo listed in this report.

Fetch obstacles hit (so the reader knows which claims are snippet-only):

- **4pda.to** returns 403 to DDG's fetcher; direct `scrapling.make_request` works. 4PDA pages are therefore readable but not from the search tool.
- **wiki.nura.eco** serves an Anubis proof-of-work interstitial to plain HTTP; `browser_fetch_once` with `wait=15000` works.
- **docs.qualcomm.com** bulletin is JS-only (empty text extraction); the CVE data below comes from the CVE Services JSON instead.
- **nvd.nist.gov** empty response; **deepwiki.com** 429; **git.codelinaro.org** 429 (used the GitHub mirror of the edk2 patch); **web.archive.org** 429.
- **facebook.com** group posts are login-walled — snippet only.
- **t.me/s/...** returns an embed stub — snippet only.
- DDG sometimes answers long queries with a bot-detection "No results"; re-phrasing with fewer words fixes it.

---

## 2. TWRP / custom ROM / device tree: what exists for `juniper`

**Nothing.** Checked:

- GitHub repo search (`vsmart twrp`, `twrp vsmart`, `vsmart juniper`, `twrp_juniper`, `juniper vsmart`, `V441E_RUS`) — no juniper tree, kernel, recovery, ROM or tool. Only juniper repo: `THE-Neutron/vsmart_juniper_dump` (stock dump, section 3).
- GitHub user `SM6125` — unrelated repos (Burn-In-Fixer, Counter, genshinda). Repo `Dhr-PhucThanh/maple-craft-juniper-able` is an unrelated JavaScript project.
- XDA: the `vsmart` tag (https://xdaforums.com/tags/vsmart/ [S: 403 to curl]) has only Active 1+ GSI, Joy 3 red-screen custom-kernel and Joy 1 Plus QFIL threads — **no Joy 4 thread**.
- 4PDA thread "Vsmart Joy 4 - Обсуждение" (https://4pda.to/forum/index.php?showtopic=1012846 [V via scrapling]) — firmware/modding discussion only, no TWRP/ROM.
- Vietnamese forums: voz.vn "Up rom Vsmart Joy 4" (https://voz.vn/t/up-rom-vsmart-joy-4.746617/ [S]) and "Unlock Boot Loader Vsmart Joy4" (https://voz.vn/t/unlock-boot-loader-vsmart-joy4.1290221/ [S], Oct 2026, 0 replies) — no custom ROM, no unlock.

### What exists for other Vsmart models (reusable conventions, not juniper code)

All verified via `gh api` on 2026-12-20:

| Repo | Device | Note |
|---|---|---|
| https://github.com/LineageOS/android_device_vsmart_casuarina | Vsmart Joy 3 / Joy 3+ (V430A, MSM8953) | **Official LineageOS** device tree; wiki https://wiki.lineageos.org/devices/casuarina/ [V] |
| https://github.com/LineageOS/android_kernel_vsmart_msm8953 | casuarina | Official kernel |
| https://github.com/nhglong/twrp_device_vsmart_casuarina | casuarina | TWRP tree ("TWRP Tree for Vsmart Joy 3/Joy 3+", 2022) |
| https://github.com/long266/twrp_device_vsmart_casuarina | casuarina | TWRP tree, 2022 |
| https://github.com/hyperion70/twrp_device_vsmart_casuarina | casuarina | TWRP tree, 2021 |
| https://github.com/kuroyam1/android_device_vsmart_casuarina | casuarina | "Device tree for Vsmart Joy 3", 2024 |
| https://github.com/LumiPlayground/android_device_vsmart_vin8953 | Joy 3 (vin8953) | Lineage-style tree, 2024 |
| https://github.com/LumiPlayground/proprietary_vendor_vsmart_vin8953 | Joy 3 | Vendor tree |
| https://github.com/LumiPlayground/android_device_vsmart_pine | Vsmart Joy 2 (pine) | 2025 |
| https://github.com/xuanan609/twrp-tree-for-Vsmart-Joy-2-V420A- | Joy 2+ (V420A) | OrangeFox "OFOX" build, 2022 |
| https://github.com/ngockhoi1621-eng/twrp_vsmart_willowpro | Vsmart (willowpro) | 2026 |
| https://github.com/twrpdtgen/android_device_vsmart_willowpro | willowpro | twrpdtgen output, 2021 |
| https://github.com/romgsivn/Vsmart | — | "VOS GSI" for Treble devices (2020) |

SM6125/trinket templates (same SoC as juniper; verified via `gh api`):

| Repo | Note |
|---|---|
| https://github.com/TeamWin/android_device_xiaomi_ginkgo | TWRP for Xiaomi Redmi Note 8 (ginkgo), branch `android-12.1` |
| https://github.com/LineageOS/android_device_xiaomi_ginkgo | LineageOS device tree |
| https://github.com/LineageOS/android_kernel_xiaomi_sm6125 | SM6125 kernel source |
| https://github.com/xiaomi-trinket/android_device_xiaomi_trinket-common | trinket-common tree |
| https://github.com/LineageOS/android_device_xiaomi_laurel_sprout | Mi A3 (laurel_sprout), SM6125 — the plan's "laurel_sprout twrp-14.1" base |
| https://github.com/CaptainThrowback/android_device_qcom_twrp-common | branch `android-10` (twrp-common, no binaries) |
| https://github.com/twindragon6/android_device_qcom_twrp-common | fork with an `android-12.1` branch |

### Vsmart-specific security research on a similar device

- https://github.com/itzfelixv/casuarina-exploit [V] — "getting u:r:kernel:s0 on vsmart joy 3 (codename: casuarina)", created 2026-12-11. Write-up only. Joy 3 (casuarina, MSM8953, Android 10, kernel 4.9.206-perf+, SPL 2021-11-01): unprivileged adb shell to uid=0 via a `uhid` UAF (fixed Jan 2022, no CVE) + CVE-2022-25664 KGSL info leak for KASLR, AF_UNIX datagram heap spray, JOP write primitive, `core_pattern` overwrite. Mitigations on that device: KASLR/PAN/KPTI/SELinux, no CFI/SHADOW_CALL_STACK/SLAB_FREELIST_RANDOM. **Not a fastboot method and not for juniper** — listed because it is the only recent Vsmart-specific exploit research found.

---

## 3. Firmware, OTA, dump and repair links (all HTTP 200 verified today unless marked)

| What | URL | Notes |
|---|---|---|
| Google OTA zip, Android 10 RU (A5) | https://android.googleapis.com/packages/data/ota-api/package/673c346dd5d36a22430fb0245cc1746df4fa58d2.zip | linked from 4PDA post #193; [L] same file as local `root/firmware/google_ota_673c346d.zip` |
| Google OTA zip, Android 11 / VOS 4 VN (B8) | https://android.googleapis.com/packages/ota-api/package/b509d2a5eb4453eeb6e8c3c8930f84ace0342478.zip | linked from 4PDA post #2255 (the "Vietnamese VOS 4 without NFC" firmware) |
| xdafirmware page | https://xdafirmware.com/vsmart-joy-4/ | `Vsmart_Joy_4_Qual_3.0_OTA.zip`, Google Drive mirror id `1yEnQL7sn2kHgCAWs4I8aQeINHVDGz3xD` |
| firmwaredrive (paid) | https://firmwaredrive.com/files/66771 | paid download page |
| GitHub stock dump | https://github.com/THE-Neutron/vsmart_juniper_dump | single branch `juniper_open-user-10-QKQ1.200603.001-V441A_OPN_U_A3_201022-release-keys`, created 2022-02-08 |
| GSMForum thread (EDL backup + dump, paid) | https://gsmforum.ru/threads/vsmart-joy-4-juniper-4-testpointy-i-proshivka-damp.347161/ | author Radiotrance, 11/11/24; see below |
| GSMForum resource | https://gsmforum.ru/resources/vsmart-joy-4-juniper-b-ekap-edl-i-damp.25006/ | "Бэкап снят через emmc_tool2 ... Дамп частичный, без больших разделов" |
| 4PDA thread | https://4pda.to/forum/index.php?showtopic=1012846 | Vsmart Joy 4 - Обсуждение |
| 4PDA FAQ / late posts | https://4pda.to/forum/index.php?showtopic=1012846&st=5100 | Aug 2022 posts, see section 4 |
| 4PDA NFC/VOS4 post page | https://4pda.to/forum/index.php?showtopic=1012846&st=40 | "Ручное обновление до VOS4 (Вьетнамская прошивка без NFC)" — [S] |

### GitHub dump contents (verified paths, `git/trees?recursive=1`)

`board-info.txt`, `boot/ramdisk/fstab.qcom`, `product/build.prop`, `product/csc/OPN/build.prop`, `product/csc/RUS/build.prop`, `system/init.recovery.qcom.rc`, `system/system/build.prop`, `system/system/etc/vold.fstab`, `vendor/build.prop`, `vendor/etc/charger_fstab.qti`, `vendor/etc/fstab.qcom`, `vendor/odm/csc/OPN/build.prop`, `vendor/odm/csc/RUS/build.prop`, `vendor/odm/etc/build.prop`.

### Build identifiers seen in public material

| Build id | Variant | Android | Evidence |
|---|---|---|---|
| `V441A_OPN_U_A3_201022` | `juniper_open` | 10 | dump branch, fingerprints in all dump `build.prop`s [V] |
| `V441E_RUS_U_A3_201022` | `juniper_rus` | 10 | dump `product/csc/RUS/build.prop` [V] |
| `V441E_RUS_U_A5_201208` | `juniper_rus` | 10 | current phone build [L] |
| `V441A_OPN_U_B8_210521` | `juniper_open` | 11 (VOS 4) | Android 11 VN OTA (4PDA) [S] |

Fingerprint format: `vsmart/juniper_open/juniper:10/QKQ1.200603.001/V441A_OPN_U_A3_201022:user/release-keys`. Dump build date: `Wed Oct 21 20:20:50 +07 2020` = epoch `1603286450`, which equals `version-vendor` in `board-info.txt` (sanity check). `ro.product.model=Joy 4`, `ro.product.device=juniper`, `ro.product.name=juniper_open`, `ro.build.characteristics=nosdcard` (despite the physical microSD slot — quirk), `ro.vendor.vsmart.privatespace.fwversion=10102`.

**"VDRV"**: no occurrence of `VDRV` in the dump build props, no GitHub code hits, no search hits. The model string is `Joy 4`. Treat "VDRV" as a misremembering; the build-code stems are `V441A` / `V441E`.

---

## 4. Bootloader unlock: what the public record says

### 4.1 Company status

- VinSmart / Vingroup stopped smartphone/TV manufacturing in May 2021: VnExpress https://e.vnexpress.net/news/business/companies/vingroup-shuts-down-smartphone-tv-manufacturing-4275318.html [V]; VietnamNet https://vietnamnet.vn/en/vinsmart-stops-smartphone-and-tv-manufacturing-734349.html [V].
- Wall-of-shame project, Vsmart page: https://github.com/zenfyrdev/bootloader-unlock-wall-of-shame/blob/main/brands/Vsmart/README.md [V]. Quotes: *"Vsmart (VinSmart) devices are currently unable to be bootloader unlocked officially after the company's exit from the mobile market in May 2021 and the subsequent shutdown of all verification servers. But early models (e.g. Active 1/1+) running VOS 2.5 or lower supported standard fastboot unlocking, the release of VOS 3.0 had removed the 'OEM Unlocking' option and started server-dependent restrictions that are now impossible to bypass. So, most modern devices like the Aris, Live 4, and Joy 4 remain permanently locked, with the only way to unlock is to use MTKClient for Mediatek model."*

### 4.2 The old (pre-VOS 3) route, as documented for Joy 3 (`casuarina`)

From Nura Wiki "Vsmart Joy 3 (vsmart-casuarina)" https://wiki.nura.eco/wiki/Vsmart_Joy_3_(vsmart-casuarina) [V via browser_fetch_once]: flash older firmware in EDL mode, boot it, enable OEM Unlocking, then

```
fastboot flashing unlock
fastboot flashing unlock_critical
```

EDL entry: power off, hold all three buttons, plug the cable. Fastboot mode: Volume Down + Power. (LineageOS wiki casuarina variant page says: *"An official method of unlocking the bootloader is not available, but there may be some unofficial methods available"* [S].)

### 4.3 Joy 4 specifics — the answer is "no" everywhere

- 4PDA thread FAQ: "Возможность разблокировать загрузчик пока нет" [S/V — thread read via scrapling].
- Vsmart support reply (Apr 2021, quoted in the 4PDA thread): "Нет, нельзя. Vsmart исправил ошибки".
- 4PDA, Aug 2022 (https://4pda.to/forum/index.php?showtopic=1012846&st=5100): Joy 3+ owners unlocked by flashing a Vietnamese firmware (no NFC), unlocking, then re-flashing global/RU. For Joy 4: "Но для Joy 4 такой прошивки не нашли". Also: "Прршиться на что-то другое можно разве что через 9008 режим, то есть на компе через адб он в этот режим спокойно заходит" and "При попытке прошить раздел frp просит аутентификацию и пишет, что отказано в доступе. Без прошивки для qfil разблокировать загрузчик не получиться."
- voz.vn: "Up rom Vsmart Joy 4" (2023, https://voz.vn/t/up-rom-vsmart-joy-4.746617/ [S]) — questions only, no ROM. "Unlock Boot Loader Vsmart Joy4" (Oct 2026, https://voz.vn/t/unlock-boot-loader-vsmart-joy4.1290221/ [S]) — 0 replies.
- Facebook group posts (login-walled, [S]) asking "Vsmart Joy 4 up rom gg dc ko" / "Ai biết root vsmart joy 4 không" — no answers visible. One post titled "How to unlock Bootloader Vsmart Joy 4" (https://www.facebook.com/groups/VsmartVietnam/posts/985398742367849/) carries a generic `fastboot -i 0x0fce oem unlock 0xKEY` guide copied from another device; **not applicable** (Sony vendor id, and juniper's fastboot has no such command path).
- "AI slop" root-guide sites (mobilespecs.net, hardreset.info, droidrecovery.com, android-hit, nfcmob) have "How to root Vsmart Joy 4" pages with no real method — ignore.

### 4.4 EDL / 9008 state of play (public)

From the GSMForum thread (Radiotrance, 11/11/24) [V]:

- "Лоадер есть как минимум в emmc_tool2. Проблемы решаются перекаткой SM6125. Бэкап под EDL и дамп."
- Sahara handshake succeeded: `Serial: 0x00000000EA3C00A2 HW_ID: 0x0010A0E1016E0000 (VinSmart)`.
- Backup taken with emmc_tool2; resource description: partial dump, big partitions only in the backup (paid access to both).
- The thread title also mentions "4 тестпоинты" (test points) — i.e. board-level EDL entry was at least discussed.

Interpretation: EDL mode is reachable (buttons/ADB on some units, test points on the board) and the Sahara protocol accepts the device, but per 4PDA the QFIL/Firehose flashing path is authenticated ("frp partition asks authentication, access denied"), and no public firehose programmer for juniper was found. Nothing public shows anyone flashing juniper in 9008.

### 4.5 Paid unlock claims (unverified)

Telegram channels `t.me/vsmart_vn` and `t.me/vsmartvietnam` (e.g. https://t.me/s/vsmartvietnam/49679, embed stub only [S]) advertise paid VinSmart unlock services, and older posts describe an "frp partition dd" trick for earlier Vsmart models. **No public report shows either working on juniper**; treat as paid claims. [X for the channel URLs]

---

## 5. Fastboot quirks

Public record: there is almost nothing juniper-specific on the web — no `getvar` capture, no fastboot transcript, no XDA thread. The local capture [L] (`fastboot_getvar_all.txt`) is the only known one; the noteworthy values:

- `kernel:uefi`, `product:trinket`, `is-userspace:no`, `secure:yes`, `unlocked:no`, `variant:SM_ UFS`, `hw-revision:10000`
- `max-download-size:804263936`, `erase-block-size: 0x1000`, `logical-block-size: 0x1000`, `parallel-download-flash:yes`, `support-erase-frp:yes`
- `version-baseband` and `version-bootloader` empty (even though `board-info.txt` requires `version-baseband=4.3.1-00376-NICOBAR_GEN_PACK-1.326116.1`, `version-trustzone=TZ.XF.5.1.1-00098`, `version-vendor=1603286450`)
- full partition list incl. `boot` 0x4000000, `bootbak`, `recovery` 0x6000000, `dtbo` 0x1800000, `super` 0x120000000, `vbmeta`, `vbmeta_system`, `cache` 0x20000000, `userdata` 0xD504D3000 f2fs, `metadata`, `misc`, `persist`, `modem` 0xC800000, `xbl` 0x380000, `abl` 0x100000, `tz`, `hyp`, `keymaster`, `cmnlib`, `cmnlib64`, `devcfg`, `dsp`, `imagefv`, `uefisecapp`, `qupfw`, `bluetooth`, `mdtp`, `mdtpsecapp`, `vsm_reserve1` 0x1000000, `vsm_reserve2` 0x400000, `oeminfo` 0x100000, `oem` 0x4000000, `splash` 0x20A4000, `rawdump`, `logdump`, `logfs`, `catefv`, `catecontentfv`, `cateloader`, `multiimgoem`, `multiimgqti`, `spunvm`, `storsec`, `uefivarstore`, `secdata`, `limits`, `apdp`, `dip`, `frp`, `fsc`, `fsg`, `modemst1/2`, `keystore`, `log`, `ALIGN_TO_128K_1/2`, `cdt`, `ddr`, `toolsfv`, and `*bak` copies.

Vsmart-specific partition names public via the dump fstab: `csc` is a logical (dynamic) partition in `super` (`csc /csc ext4 ro,barrier=1,discard wait,logical`) — the standard trinket templates do not have it. `vsm_reserve1/2`, `oeminfo`, `oem`, `cate*`, `splash`, `logdump` are only visible in our getvar capture (no public list found).

VSM unlock protocol (custom `fastboot vsm ...` commands, RSA-2048 session) is **not documented publicly** anywhere we could find. All knowledge of it is [L]: `root/abl_dec/agent_vsm_auth_findings.md`, `root/abl_dec/agent_fastboot_reach_findings.md`.

---

## 6. ABL / fastboot vulnerability research

### 6.1 CVE-2021-1931 (the relevant one)

CVE Services record: https://cveawg.mitre.org/api/cve/CVE-2021-1931 [V]

- Assigner: Qualcomm; published 2021-07-13; CWE text "Buffer Copy Without Checking Size of Input in Boot" (CWE-120).
- Description: *"Possible buffer overflow due to improper validation of buffer length while processing fast boot commands in Snapdragon Auto, Snapdragon Compute, Snapdragon Connectivity, Snapdragon Consumer IOT, Snapdragon Industrial IOT, Snapdragon Mobile, Snapdragon Voice & Music"*.
- CVSS 3.1: `AV:L/AC:L/PR:H/UI:N/S:U/C:H/I:H/A:H`, base score 6.7 Medium.
- Affected version list (single string) **includes `QCM6125`, `QCS6125`, `SD662`, `SD665`** (along with SD660, SD675, SD855, SD888, etc.) — i.e. the SM6125/trinket family is named as affected by Qualcomm itself.
- Reference: Qualcomm July 2021 bulletin https://www.qualcomm.com/company/product-security/bulletins/july-2021-bulletin (page is JS-only for us; the CVE JSON is the source of the data above). The bulletin's fix date for the entry was recorded in earlier passes as 2021-07-05.

**Upstream fix** — edk2 commit `0727b7b0d4cafb091397b76f75a3a4f66852a361` (Mayank Grover, 2020-11-18), https://github.com/tianocore/edk2/commit/0727b7b0d4cafb091397b76f75a3a4f66852a361.patch [V]:

```
QcomModulePkg: Allocate gRXBuffer size to match requested size

Allocated fbd.gRxBuffer currently is 1MB which queued to
receive cmd from host is less than size of command requested
which is GetXfrSize() 16MB.

The command size buffer of more than 1MB can cause crash
on device, which is due to buffer overflow.

Change to allocate fbd.gRxBuffer equal to maximum requested size.

- #define USB_BUFF_SIZE 1024 * 1024 * 1
+ #define USB_BUFF_SIZE USB_BUFFER_SIZE

 QcomModulePkg/Library/FastbootLib/FastbootMain.c
```

So: the fastboot RX buffer is 1 MiB while the transport can request 16 MiB (`GetXfrSize()`) — a fastboot host that sends more than the RX buffer without the normal `download:` framing (or with a bigger transfer) overflows it.

**Discovery write-up** — Pen Test Partners, Christopher Wade, 2021-08-09, "Breaking the Android Bootloader on the Qualcomm Snapdragon 660", https://www.pentestpartners.com/security-blog/breaking-the-android-bootloader-on-the-qualcomm-snapdragon-660/ [V] (companion to DEF CON 29, https://www.youtube.com/watch?v=z4gIxdFfJDg). Key points:

- Trigger: send `flash:<partition>` *without* the preceding `download:<size>`, then send the payload, then another `flash:` — the payload is treated as a fastboot command; the bootloader crashes and USB dies.
- Binary search on one SDM660 device: largest payload that does not crash is `0x11bae0` (1,161,952 bytes). At `0x11bae1` the next byte had to be `0xff` — no stack canary.
- ABL lives in an EFI filesystem inside the `abl` partition; `LinuxLoader` is a PE. The payload overwrites the bootloader in RAM starting at `0x101000`; overwriting it with a copy of itself (byte-exact, patched) then lets you patch the unlock code.
- Unlock: patch the RSA-signature verification branch (a `BL` instruction) to jump straight to the unlock routine; the phone wipes userdata and boots unlocked.
- Second SDM660 device (unlock fully disabled, no tool): the same overflow worked but the overwrite offset was `0x403000`; a single branch `NOP` bypassed the signature check. Disclosed to Qualcomm; assigned CVE-2021-1931. The article says *"I was unable to identify any other Qualcomm Snapdragon chips which were vulnerable"* at the time — Qualcomm's CVE record later listed the wider affected set including SD665.

**Public exploit projects** (all verified to exist via `gh api`, 2026-12-20):

| Repo | Target | Approach / note |
|---|---|---|
| https://github.com/j4nn/xperable | Sony Xperia (Yoshino/Tama, MSM8998 / SDM845) | "Xperia ABL fastboot Exploit"; finds the LinuxLoader PE distance via a leak, patches the ABL image, `oem unlock Y/X` |
| https://github.com/darknight1050/quest-bootloader-unlocker | Meta Quest 1/2 | C#; patches signature checks; README cites the edk2 fix commit + Pentest Partners article |
| https://github.com/darknight1050/quest1-bootloader-unlocker-web | Meta Quest 1 | Web variant; rolls the inactive slot's ABL back to a vulnerable build, then applies the CVE |
| https://github.com/starseed12345/QuestStack | Meta Quest 1 | "GhostLock + CVE-2021-1931" unlock |
| https://github.com/BotchedRPR/kibo | BlackBerry SDM660 | "BlackBerry SDM660 Bootloader tools" |
| https://github.com/stanw47/Blackberry-Key2-Research | BlackBerry KEY2 (BBF100-6) | KEY2 bootloader unlock research (CVE-2021-1931), unlock-tool RE, LineageOS research (2026) |
| https://github.com/FakeShell/CVE-2021-1931-BBRY-KEY2 | BlackBerry KEY2 (LE) | PoC allowing temporary flashing of unsigned images |

BlackBerry KEY2 recipe noted from the KEY2 research (READMEs, earlier fetch): `0x100000` zero padding + byte-exact stock ABL PE with 9 patched instructions; trigger via `getvar:all`; unlocks in a "FACTORY" mode that persists to RPMB. Min overflow `0x11bae0` — the same number Pentest Partners found on the first SDM660 device.

**Applicability to juniper** (reasoning, not a public claim):

- Qualcomm's own list names SD665 / QCM6125 / QCS6125 as affected, and the vulnerable code is in the generic Qualcomm `FastbootMain.c`; the upstream fix is dated 2020-11-18 — one month before the juniper ABL build stamp.
- [L] Local RE of this phone's `abl` (`root/firmware/abl_unpacked2/abl_pe.efi`, build string `Dec  8 2020 18:33:06`): the RX re-arm path (`sub_37808`/`sub_381F4`) re-arms 0x1000000 (16 MiB) into a 1 MiB RX buffer, the TX buffer sits right after RX, there is no runtime-size clamp in UsbDeviceDxe/UsbfnDwc3Dxe, no heap bounds check — the same bug class survives in this build. See `root/abl_dec/agent_abl_vuln_findings.md`.
- No juniper-specific exploit or even a juniper-specific public crash report exists. The public offsets (`0x101000`, `0x403000`) are build-specific; the KEY2's 9-instruction patch is KEY2-specific. Any juniper port needs its own layout work (our [L] notes: RX→TX adjacency; the heap layout/offsets are not known publicly).
- The public exploit methods do not involve the VinSmart VSM signature at all (they patch the in-RAM ABL code after the overflow), which is why they are the only unlock-relevant direction left — public evidence says the official VSM path is dead.

### 6.2 Other ABL / fastboot issues checked and ruled out

- **`fastboot oem set-gpu-preemption` cmdline injection / "GBL" exploit chain** (older Qualcomm bootloader command that modifies the kernel cmdline; 2025/2026 Qualcomm GBL exploit chain, SD 8 Elite / Android 16 era): **not applicable** — juniper's `getvar` says `kernel:uefi` (Qualcomm ABL, no GBL), and [L] a strings search of juniper's ABL has 0 occurrences of `set-gpu-preemption`. Juniper's `oem` subcommands are only: `oem device-info`, `oem enable-charger-screen`, `oem disable-charger-screen`, `oem off-mode-charge`, `oem select-display-panel`, `oem get_bk_log`.
- **CVE-2025-36907** (ABL `draw_surface_image` heap overflow, described as requiring a bootloader-unlocked device): not an unlock path.
- **VSM unlock protocol**: [L] RSA-2048 PKCS#1 v1.5 signature over a per-session digest, OEM certificate hard-coded in the ABL, 1-hour session timeout — no public forgery/replay path; this matches the public "server-side unlock, servers are gone" statements.

---

## 7. Device-tree validation notes (public data, compared with our tree)

### 7.1 Public stock files fetched

- `vendor/etc/fstab.qcom` (and identical `boot/ramdisk/fstab.qcom`) — raw from the dump branch [V].
- `system/init.recovery.qcom.rc` — raw from the dump branch [V].
- `product/build.prop`, `product/csc/RUS/build.prop`, `product/csc/OPN/build.prop`, `system/system/build.prop`, `vendor/build.prop`, `vendor/odm/etc/build.prop` — filtered props [V].
- `board-info.txt` (values from earlier pass [X], re-checked vs build date: `version-vendor=1603286450` = dump build epoch `1603286450`).

### 7.2 Stock `vendor/etc/fstab.qcom` vs our `device_tree_juniper/recovery/root/system/etc/recovery.fstab`

| Partition | Stock `vendor/etc/fstab.qcom` | Ours | Verdict |
|---|---|---|---|
| system | `system /system ext4 ro,barrier=1,discard wait,avb=vbmeta_system,logical,first_stage_mount,avb_keys=/avb/q-gsi.avbpubkey:/avb/r-gsi.avbpubkey:/avb/s-gsi.avbpubkey` | same minus `avb=...`, `avb_keys=...` | consistent (we drop AVB on purpose) |
| product | `product /product ext4 ro,barrier=1,discard wait,avb=vbmeta_system,logical,first_stage_mount` | same minus `avb=vbmeta_system` | consistent |
| vendor | `vendor /vendor ext4 ro,barrier=1,discard wait,avb,logical,first_stage_mount` | same minus `avb` | consistent |
| csc | `csc /csc ext4 ro,barrier=1,discard wait,logical` | **identical** | confirms logical `csc` ext4, no first_stage_mount |
| cache | `/dev/block/bootdevice/by-name/cache /cache ext4 nosuid,noatime,nodev,barrier=1 wait` | same + `,check` | ok |
| metadata | `/dev/block/by-name/metadata /metadata ext4 noatime,nosuid,nodev,discard wait,formattable,wrappedkey,first_stage_mount` | `/dev/block/bootdevice/by-name/metadata`, `wait,formattable,wrappedkey` | ok (path via symlink; first_stage_mount not needed in recovery) |
| data | `.../userdata /data f2fs noatime,nosuid,nodev,discard,reserve_root=32768,resgid=1065,fsync_mode=nobarrier latemount,wait,check,formattable,fileencryption=ice,wrappedkey,reservedsize=128M,quota,checkpoint=fs` | **identical** | confirms our line byte-for-byte |
| modem | `.../modem /vendor/firmware_mnt vfat ro,shortname=lower,uid=1000,gid=1000,dmask=227,fmask=337,context=u:object_r:firmware_file:s0 wait` | same, flags `wait,mounttodecrypt` | ok |
| dsp | `.../dsp /vendor/dsp ext4 ro,nosuid,nodev,barrier=1 wait` | identical | ok |
| persist | `.../persist /mnt/vendor/persist ext4 noatime,nosuid,nodev,barrier=1 wait` | `/persist` (TWRP convention) | deliberate difference; stock point is `/mnt/vendor/persist` |
| bluetooth | `.../bluetooth /vendor/bt_firmware vfat ro,shortname=lower,uid=1002,gid=3002,dmask=227,fmask=337,... wait` | identical, plus an extra emmc `/bluetooth` entry | ok |
| misc | `.../misc /misc emmc defaults defaults` | identical | ok |
| SD card | `/devices/platform/soc/4784000.sdhci/mmc_host* /storage/sdcard1 vfat ... voldmanaged=sdcard1:auto,encryptable=footer` **and** `/devices/platform/soc/1da4000.ufshc_card/host* ...` | `twrp.flags`: `/sdcard1 auto /dev/block/mmcblk0p1` | see 7.3 |
| USB OTG | `/devices/platform/soc/*.ssusb/*.dwc3/xhci-hcd.0.auto* /storage/usbotg vfat ... voldmanaged=usbotg:auto` | `twrp.flags`: `/usb-otg auto /dev/block/sdg1 /dev/block/sdg` | see 7.3 |
| extras | `/cache_wt` duplicate cache entry (comment "bug 550150, liubaolin, 20200517"); `/dev/block/zram0 none swap defaults zramsize=1073741824` | not present | stock-only; harmless |

### 7.3 What the stock fstab resolves about the README's open questions

- **SD node.** Stock attaches the SD card to the SDHCI controller `4784000.sdhci` (`mmc_host*`), with a second wildcard for `1da4000.ufshc_card` (UFS-card host variant). Internal storage is UFS, which is exposed as SCSI disks (`sda...`), not `mmcblk`. So the SDHCI host is the only mmc block host on this board and `mmcblk0p1` is the natural node — the README's worry that "it normally enumerates as mmcblk1p1" is not supported: i.e. keep `/dev/block/mmcblk0p1` (fallback `mmcblk1p1` only if a device test says otherwise). Stock mounts it at `/storage/sdcard1` via vold; our TWRP static entry uses display name "MicroSD" with `/sdcard1` (TWRP's auto-detect only recognises `/sdcard`, `/external_sd`, `/external_sdcard` — still an on-device check; also note `ro.build.characteristics=nosdcard` in the product build.prop does not mean no slot).
- **OTG node.** Stock says OTG mass storage comes up on the same dwc3 controller's xHCI host (`*.ssusb/*.dwc3/xhci-hcd.0.auto*`) and is mounted at `/storage/usbotg` via vold. Our `/usb-otg` + `/dev/block/sdg1` guess keeps its open item: the disk letter depends on how many UFS SCSI disks/LUNs exist (`sda`..`sdf` locally mapped in TWRP), and TWRP's storage auto-detect name would be `/usb_otg`. Verify on device.
- **Stock recovery init (`system/init.recovery.qcom.rc`)** [V], verbatim highlights:
  - `on init`: `write /sys/class/backlight/panel0-backlight/brightness 200`; `mkdir /config; mount configfs none /config`; gadget `g1` with `bcdUSB 0x0200`, `idVendor 0x18d1`, `idProduct 0xd001`, strings from `${ro.serialno}` / `${ro.product.manufacturer}` / `${ro.product.model}`, function `ffs.adb`, `os_desc/use 1`, `b_vendor_code 0x1`, `qw_sign "MSFT100"`, `setprop sys.usb.configfs 1`.
  - `on property:ro.boot.usbconfigfs=false` -> `sys.usb.configfs 0`.
  - `on property:ro.boot.recover_usb=*` -> `write /sys/bus/platform/devices/a600000.ssusb/mode "peripheral"`.
  - `on property:ro.boot.usbcontroller=*` -> `setprop sys.usb.controller ${ro.boot.usbcontroller}`.
  - `on property:sys.usb.ffs.ready=1` -> build `configs/b.1`, `os_desc/b.1` symlink, configuration string "adb", symlink `ffs.adb` to `f1`, `write .../UDC ${sys.usb.controller}`.
  - `on fs`: `wait /dev/block/platform/soc/${ro.boot.bootdevice}`; `symlink /dev/block/platform/soc/${ro.boot.bootdevice} /dev/block/bootdevice`.

  Our `init.recovery.qcom.rc` + `init.recovery.usb.rc` matches the important pieces (backlight path/value 200, bootdevice wait/symlink, configfs g1, VID 0x18d1). Differences: stock takes the USB controller from `ro.boot.usbcontroller` (we hard-set `4e00000.dwc3` because [L] the cmdline has no such property) and stock has the `ro.boot.recover_usb` ssusb peripheral-mode write at `a600000.ssusb` (ours relies on the UDC bind). Stock recovery only sets up `ffs.adb` — the extra TWRP functions (`ffs.fastboot`, `mtp.gs0`, `mass_storage.0`) come from our own usb.rc, as expected.
- Everything else in README's "Assumptions and open questions" (keymaster firmware at `/firmware`, no `system.prop`, `/vbmeta_system` in fstab only, `twrp-common` branch) is untouched by public data.

### 7.4 Partition/size sanity checks (public OTA vs our BoardConfig)

- `getvar` [L]: `super` `0x120000000` = 4,831,838,208 — matches `BOARD_SUPER_PARTITION_SIZE`; `recovery` 0x6000000 = 100,663,296 and `boot` 0x4000000 = 67,108,864 and `dtbo` 0x1800000 = 25,165,824 match BoardConfig.
- Dynamic-partition op-list values used in `BoardConfig.mk` (system 1,836,347,392; product 945,614,848; vendor 620,224,512; csc 367,349,760; group 4,827,643,904) come from the A5 OTA — the A3 dump build.prop sets `ro.product.build.date.utc=1603286450`, consistent with the `version-vendor` requirement 1603286450 in `board-info.txt`.
- The public dump's fstab has no `product`/`csc` size data (sizes live in the OTA metadata payload, not in the dump) — nothing to contradict our numbers.

---

## 8. What this means for our device tree (actionable)

1. Keep `recovery.fstab` as is; the public stock fstab agrees with it on every line that matters (`csc` logical, metadata wrappedkey, userdata with `fileencryption=ice,wrappedkey,reservedsize=128M,quota,checkpoint=fs`, firmware_mnt/dsp/bt_firmware). Only real differences are our deliberate ones (no AVB flags, `/persist` vs `/mnt/vendor/persist`, extra `/bluetooth` and `/cache check`).
2. SD: evidence points to `/dev/block/mmcblk0p1` (SDHCI is the only mmc host; internal UFS is `sda*`). Keep the `mmcblk1p1` fallback in mind but do not switch by default.
3. OTG: `/dev/block/sdg1` is still unverified; stock path is the dwc3 xHCI host, vold-managed `/storage/usbotg`. TWRP name `/usb-otg` vs `/usb_otg` still needs a device check.
4. `init.recovery.qcom.rc` is consistent with stock; stock's `a600000.ssusb` peripheral-mode write is absent from ours (our usb.rc binds the UDC directly). If USB misbehaves in recovery, that stock write is the first public-proven thing to add.
5. No public "working TWRP features" list for juniper exists; do not expect any external validation beyond the stock files above. Templates: ginkgo (twrp-12.1, same SoC) and the Vsmart casuarina trees (Vsmart conventions).

---

## 9. Unlocking: what the public record supports (summary)

| Route | Public status | Juniper |
|---|---|---|
| `fastboot flashing unlock` / `unlock_critical` with OEM-unlock toggle | worked on VOS <= 2.5 (Active 1/1+); joy 3 via EDL downgrade to old firmware [Nura] | no toggle in any known VOS 3+ build; denied; no downgrade firmware found (4PDA) |
| VinSmart server unlock (VSM session) | servers shut down May 2021 | dead; [L] RSA-protected, no forgery |
| EDL 9008 + Firehose/QFIL | Sahara handshake works on juniper (GSMForum); flashing auth-gated per 4PDA ("frp ... authentication"); no public programmer | no public success story |
| Kernel/Android exploit (e.g. casuarina uhid UAF) | only on Joy 3, write-up only | n/a |
| **CVE-2021-1931 ABL fastboot overflow** | multiple public exploits on other Qualcomm devices; Qualcomm lists SD665/QCM6125/QCS6125 as affected | **no public juniper exploit**; [L] our RE says the bug is present and locked-reachable |
| Paid Telegram "unlock" services | advertised, no verifiable report | unverified |

---

## 10. Source index (fetched this session unless tagged)

- CVE: https://cveawg.mitre.org/api/cve/CVE-2021-1931
- Qualcomm bulletin ref: https://www.qualcomm.com/company/product-security/bulletins/july-2021-bulletin [S — JS-only]
- edk2 fix: https://github.com/tianocore/edk2/commit/0727b7b0d4cafb091397b76f75a3a4f66852a361.patch
- Pen Test Partners: https://www.pentestpartners.com/security-blog/breaking-the-android-bootloader-on-the-qualcomm-snapdragon-660/
- Exploits: the 7 GitHub repos in section 6.1 (all `gh api`-verified)
- Wall of shame Vsmart: https://github.com/zenfyrdev/bootloader-unlock-wall-of-shame/blob/main/brands/Vsmart/README.md
- Nura wiki: https://wiki.nura.eco/wiki/Vsmart_Joy_3_(vsmart-casuarina)
- LineageOS wiki: https://wiki.lineageos.org/devices/casuarina/
- 4PDA: https://4pda.to/forum/index.php?showtopic=1012846 (+ `&st=40`, `&st=5100`)
- GSMForum: https://gsmforum.ru/threads/vsmart-joy-4-juniper-4-testpointy-i-proshivka-damp.347161/ ; https://gsmforum.ru/resources/vsmart-joy-4-juniper-b-ekap-edl-i-damp.25006/
- voz.vn: https://voz.vn/t/up-rom-vsmart-joy-4.746617/ ; https://voz.vn/t/unlock-boot-loader-vsmart-joy4.1290221/
- Dump: https://github.com/THE-Neutron/vsmart_juniper_dump (branch `juniper_open-user-10-QKQ1.200603.001-V441A_OPN_U_A3_201022-release-keys`)
- Raw dump files used: `vendor/etc/fstab.qcom`, `boot/ramdisk/fstab.qcom`, `system/init.recovery.qcom.rc`, `product/build.prop`, `product/csc/RUS/build.prop`, `product/csc/OPN/build.prop`, `system/system/build.prop`, `vendor/build.prop`, `vendor/odm/etc/build.prop`
- OTA zips: the two `android.googleapis.com` URLs in section 3
- Firmware mirrors: https://xdafirmware.com/vsmart-joy-4/ ; https://firmwaredrive.com/files/66771
- Company exit: VnExpress / VietnamNet URLs in section 4.1
- Vsmart TWRP trees and SM6125 templates: URLs in section 2
- casuarina-exploit: https://github.com/itzfelixv/casuarina-exploit

### Local (NOT public) files referenced above

- `C:\Users\Ignat\Downloads\Experiment\vsmart\fastboot_getvar_all.txt` — getvar capture
- `C:\Users\Ignat\Downloads\Experiment\vsmart\root\abl_dec\agent_abl_vuln_findings.md` — ABL overflow analysis
- `C:\Users\Ignat\Downloads\Experiment\vsmart\root\abl_dec\agent_fastboot_reach_findings.md` — fastboot command reachability / deny lists
- `C:\Users\Ignat\Downloads\Experiment\vsmart\root\abl_dec\agent_vsm_auth_findings.md` — VSM RSA unlock protocol
- `C:\Users\Ignat\Downloads\Experiment\vsmart\device_tree_juniper\{BoardConfig.mk,README_BUILD.md,recovery\root\system\etc\recovery.fstab,recovery\root\system\etc\twrp.flags,recovery\root\init.recovery.qcom.rc,recovery\root\init.recovery.usb.rc}`
- `C:\Users\Ignat\Downloads\Experiment\vsmart\refs\web_research_juniper.md` — prior pass (2026-12-18)
