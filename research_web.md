# Vsmart Joy 4 (juniper) — Bootloader Unlock Web Research Brief (Agent B)

Date: 2026-12-16. Pure web research; no adb / no device commands were run.
Target: Vsmart Joy 4, codename `juniper`, firmware `juniper_rus`, build `V441E_RUS_U_A5_201208`,
Android 10 (VOS 3), Qualcomm Snapdragon 665 (SM6125 / trinket), A-only, dynamic partitions.
Device state: bootloader locked (green verified boot), `ro.oem_unlock_supported=1`, `sys.oem_unlock_allowed=0`.

---

## TL;DR

- **No public, confirmed, Joy 4-specific (juniper / SM6125) bootloader-unlock method exists as of Dec 2026.**
  Every Joy 4 source found (4pda thread, VOZ, Facebook groups) either shows **no working method**, a
  **Loan/borrow of the Vsmart Live (V620A) guide that was never confirmed on Joy 4**, or unanswered questions.
- The **only concrete "no OEM unlock" workaround ever posted in the 4pda Joy 4 thread** is a copy of the
  **Vsmart Live (V620A, Snapdragon 675)** guide ("dũng" / tinhte thread 3040031, April 2022). It relies on
  `fastboot boot testboot.img` (temporary root), then `dd`-ing **Vsmart Live VOS 2.5** `xbl` / `xbl_config` /
  `abl` images over the bootloader partitions, TWRP, GSI, then enabling OEM unlock and flashing vbmeta.
  Its files are Live-specific (its dd targets use the sm6150 `soc/7c4000.sdhci` controller; the Telegram files
  are "boot 2.5" for Vsmart Live). The guide's Google Drive folder link now returns **404**.
- On 4pda the Joy 4 users who tried it never reported success: "судя по отсутствию ответов, рут так и не
  пришёл" (26.04.2022). The thread's last page (Nov 2026) has no unlock/root activity at all; a Aug 2026
  user asking whether any other firmware can be installed on Joy 4 got no solution.
- **Joy 4 shipped with VOS 3 (Android 10) in Dec 2020 — there is no known older Joy 4 firmware with the
  OEM-unlocking toggle.** The "flash older firmware in EDL mode" method documented for **Vsmart Joy 3
  (casuarina)** therefore has no known Joy 4 equivalent.
- **Joy 3 (casuarina) is NOT MediaTek — it is Qualcomm Snapdragon 632 (SDM632, msm8953 family).** The
  "wall of shame" statement that only MediaTek Vsmart models are unlockable (via mtkclient) is therefore
  inaccurate/incomplete for Joy 3; the Nura Wiki documents a Qualcomm EDL old-firmware route for casuarina.
  None of this transfers to Joy 4 (SM6125 trinket).

---

## 1. How Vsmart bootloader unlocking worked (primary sources)

### 1.1 VOS 2.x era (Android 9; Active 1/1+, Joy 1/1+, Live, ...)
- Standard toggle + fastboot command. VOZ post by **greenhope**, 18.04.2022, thread "Không thể flashing / sideload
  vsmart joy 1+ dù đã mở bootloader" (page 2, post #21):
  https://voz.vn/t/khong-the-flashing-sideload-vsmart-joy-1-du-da-mo-bootloader.529976/page-2

  > "Hồi lâu telegram có group Vsmart chuyên nhận unlock bootloader đó, check lại xem có support Joy 1 Plus chưa,
  > nhưng có thu phí unlock chứ ko free.
  > Enable cái OEM unlock trong Developer Mode chỉ là bước đầu để chạy đc lệnh **fastboot oem unlock**
  > (chạy đc lệnh này thì mới chính thức unlock bootloader). Thằng Vsmart chơi trò bỏ lệnh fastboot unlock ra
  > khỏi bootloader ở firmware mới, mấy ông nào có firmware cũ thì mới unlock đc bootloader."

  Translation: enabling OEM unlock in Developer options is only the first step needed to run `fastboot oem
  unlock` (only when that command runs is the bootloader actually unlocked). Vsmart removed the fastboot unlock
  command from the bootloader in newer firmware; only people on old firmware can unlock. He also mentions a
  Telegram group that did paid unlocks.

### 1.2 VOS 3.0+ (Android 10/11; Joy 4 launched on VOS 3)
- Wall of shame (fetched raw, 2026-12-16):
  https://github.com/zenfyrdev/bootloader-unlock-wall-of-shame/blob/main/brands/Vsmart/README.md
  (raw: https://raw.githubusercontent.com/zenfyrdev/bootloader-unlock-wall-of-shame/main/brands/Vsmart/README.md)

  > "# Vsmart
  > - Verdict: **⛔ Avoid at all costs!** (retired)
  > Vsmart (VinSmart) devices are currently unable to be bootloader unlocked officially after the company's exit
  > from the mobile market in May 2021 and the subsequent shutdown of all verification servers. But early models
  > (e.g. Active 1/1+) running VOS 2.5 or lower supported standard fastboot unlocking, the release of VOS 3.0 had
  > removed the "OEM Unlocking" option and started server-dependent restrictions that are now impossible to
  > bypass. So, most modern devices like the Aris, Live 4, and Joy 4 remain permanently locked, with the only
  > way to unlock is to use MTKClient for Mediatek model."

  → Per this source: VOS 3.0 removed the OEM Unlocking option and introduced server-dependent verification
  (servers now dead). Note: this source does not mention the Live/older-abl workaround (section 2) and
  claims "only MediaTek" — see section 4.

### 1.3 Practical symptom of a locked VOS 3+ device
- VOZ thread "Các bác có biết cách nào để mở oem của vsmart joy 3 ko ạ?" (05.11.2022), post #1:
  https://voz.vn/t/cac-bac-co-biet-cach-nao-de-mo-oem-cua-vsmart-joy-3-ko-a.659974/

  > "e dùng lệnh fastboot flashing unlock xong nó ghi là "FAILED (remote: oem unlock is not allowed)""

  Reply #2 points to the vsfan.vn Joy 3 guide:
  https://vsfan.vn/threads/toan-tap-unlock-root-twrp-vsm-joy-3.536/page-2#post-27052 (vsfan.vn timed out when fetched).
  This matches the Joy 4 device state (`sys.oem_unlock_allowed=0`): fastboot refuses the unlock command when the
  OEM-unlock-allowed flag is not set in the bootloader/ROM.

---

## 2. The only "no OEM unlock" workaround posted for Vsmart — the Vsmart Live guide (April 2022)

**Reposted in the 4pda "Vsmart Joy 4 - Обсуждение" thread**, page 244:
https://4pda.to/forum/index.php?showtopic=1012846&st=4860 — post #4864 by `the_garden_fox` (15.04.2022, 22:54),
permalink https://4pda.to/forum/index.php?showtopic=1012846&view=findpost&p=114373215.
Fetched in full via browser (Cloudflare-solved). His framing: "Я тут у вьетнамцев увидел how to, ща скину
Осторожно, многобукав на вьетнамском" ("I saw a how-to from the Vietnamese, posting it. Careful, lots of
Vietnamese text").

Original text (verbatim, typos included):

> Hướng dẫn Unlock bootloader nếu đang ở rom không có OEM unlock
> Link folder chứa twrp , vbmeta , rom ....
> Step 1: root tạm thời máy bằng câu lệnh fastboot boot testboot.img
> Step 2: Vào trong hãy cài đặt magisk manager mới nhất . Trong trường hợp magisk bắt máy khởi động lại thì kệ nó , vào lại bootloader lại root tạm thời
> Step 3: Cài app terminal ở chplay hoặc termux . Sao chép 3 file abl,xbl,xbl config vào bộ nhớ máy ở trong link này : https://drive.google.com/open?id=1-p-ws3eyTI_XnTrmvbNkT5hgoGPLuvOA đổi tên thành lần lượt 3 file thành : xbl.img , xblcf.img , abl.img
> Mở termux copy dán lần lượt các lệnh sau
> su
> dd if=/sdcard/xbl.img of=/dev/block/platform/soc/7c4000.sdhci/by-name/mmcblk0p1
> dd if=/sdcard/xblcf.img of=/dev/block/platform/soc/7c4000.sdhci/by-name/mmcblk0p4
> dd if=/sdcard/abl.img of=/dev/block/platform/soc/7c4000.sdhci/by-name/mmcblk0p29
> dd if=/sdcard/abl.img of=/dev/block/mmcblk0p29
> dd if=/sdcard/xbl.img of=/dev/block/mmcblk0p1
> dd if=/sdcard/xblcf.img of=/dev/block/mmcblk0p4
> reboot bootloader
> Step 4: boot vào twrp với câu lệnh fastboot boot tên file twrp.img
> Step 5: flash rom gsi msm ko wipe gì nhé , reboot máy , nếu hiện logo X quoay quá lâu vào lại recovery gốc wipe sạch sẽ reboot là lên
> Vào setting bật oem unlock lên
> Step 6: tiến hàng UL boot thôi , boot vào rec gốc wipe sạch rồi boot lại bootloader
> Step 6: vào bootloader flash vbmeta với câu lệnh : fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img
> Xong unlock hoàn thành
> Link adb nếu flash vbmeta không được : https://dl.google.com/…ols-latest-windows.zip
> Link tinhte cho anh em đọc hiểu cách unlock và folder download các thứ cần thiết : https://tinhte.vn/thre…t-teamwin-rom.3040031/
> Anh em hãy gửi lời cảm ơn tới bạn dũng trong nhóm vì có công lao dũng cảm ko ngại chết máy để làm nha :)

Translation / mechanics:

1. **Temporary root on a ROM that has no OEM-unlock option:** `fastboot boot testboot.img` (boots a
   patched boot image without flashing; implies the locked bootloader accepts `fastboot boot` of an unsigned
   image — this is the core claim).
2. Inside Android, install the latest Magisk Manager; if Magisk reboots the phone, just re-enter bootloader
   and do the temporary root again.
3. With root (Termux): copy `xbl`, `xbl_config`, `abl` from the linked folder, rename to `xbl.img`,
   `xblcf.img`, `abl.img`, and `dd` them straight onto partitions via
   `/dev/block/platform/soc/7c4000.sdhci/by-name/mmcblk0p1` (xbl), `.../mmcblk0p4` (xbl_config),
   `.../mmcblk0p29` (abl); then `reboot bootloader`.
4. `fastboot boot twrp.img` (temporary TWRP).
5. Flash a GSI (no wipe), reboot; if stuck on the boot logo, boot stock recovery, wipe, reboot; go to
   Settings and enable OEM unlock.
6. Unlock the bootloader ("tiến hành UL boot"), boot stock recovery, wipe, bootloader; then
   `fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img`. Done.

**Why this is Vsmart Live-specific and cannot be applied to Joy 4 as-is:**
- The link at the end points to tinhte thread **"Vsmart live-Hướng dẫn unlock boot - root - teamwin - rom"**
  https://tinhte.vn/thread/vsmart-live-huong-dan-unlock-boot-root-teamwin-rom.3040031/ and credits "dũng in the
  group" — i.e. the author of the Vsmart Live root guide.
- The dd paths use `soc/7c4000.sdhci` — that is the Snapdragon 675 / sm6150 SDHCI controller of the
  **Vsmart Live (V620A, Snapdragon 675)**; SM6125 "trinket" (Joy 4) uses a different controller base.
- The files referenced are Vsmart Live VOS 2.5 (Android 9) bootloader images. The companion Telegram channel
  "Vsmart update" (@vsmartupdate, "Đây Là Channel Vsmart Dev Việt", https://t.me/s/vsmartupdate) lists:
  `testboot.img` (15.6 MB, post /26), `boot.emmc.win` 64 MB "boot2.5 gốc" (/24), "file root dành cho 2.5"
  (/25), "Fix vbmeta ... fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img" (/17),
  TWRP (/3), magisk-phh.zip (/7), GSI ROMs, and notes like "Oxygen os GSI đã boot trên vsmart live" —
  all Vsmart Live / VOS 2.5-era material (channel posts shown go back to "Quà giáng sinh" = Christmas 2019).
  No Joy 4 / juniper / V441E file appears in the channel preview.
- The Google Drive folder `https://drive.google.com/open?id=1-p-ws3eyTI_XnTrmvbNkT5hgoGPLuvOA` that held
  `abl`/`xbl`/`xbl_config`/twrp/vbmeta/rom returns **HTTP 404** today:
  `https://drive.google.com/drive/folders/1-p-ws3eyTI_XnTrmvbNkT5hgoGPLuvOA` → 404 (checked 2026-12-16).

**Reception in the Joy 4 thread — never confirmed:**
- #4865 `alex201094` (16.04.22): "Вьетнамцы рут запили?" ("Did the Vietnamese make root?")
- #4867 `angl1chan1n` (17.04.22): "Видимо у кого-то и вправду получилось... может кто протестирует?"
  ("Apparently someone really succeeded... maybe someone will test?")
- #4868 `Ivandoc02` (17.04.22): "Я попробую , если что отпишусь" ("I'll try, will report back")
- #4878 `Monarx757` (24.04.22): "Я так понимаю что пост о root фэйк, или каму-то все же удалось ?"
  ("As I understand the root post is fake, or did someone succeed after all?")
- #4881 `the_garden_fox` (26.04.22): "судя по отсутствию ответов, рут так и не пришёл."
  ("judging by the lack of replies, root never arrived.")
- #4882 `Monarx757` (26.04.22): "Да печально, а то думал хоть что то с мертвой точки сдвинулось."
  ("Yeah sad, I thought something had moved off dead center.")

**Conclusion on this method for Joy 4:** it is an unverified cross-post of a Vsmart Live (SD675) procedure.
For Joy 4 it would require Joy 4-specific `testboot.img` (Magisk-patched boot for juniper), Joy 4-specific
older `xbl`/`xbl_config`/`abl` images (none public) and confirmation that juniper's locked ABL allows
`fastboot boot` of an unsigned image (unverified). Also note red flags: the Telegram "testboot.img" is a
VOS 2.5 (Android 9) boot image, whereas Joy 4 never shipped VOS 2.5.

---

## 3. Joy 4 (juniper) status — negative evidence timeline

| Date | Source | Content |
|---|---|---|
| 18.12.2020 | 4pda thread #1 (header) https://4pda.to/forum/index.php?showtopic=1012846 | Joy 4 `juniper`, SD665, VOS 3 (Android 10). Header "Полезное" section (last edited 18.09.2022): USB drivers, working Gcam, notification LED mod, partial NFC fix, disassembly (Vietnamese), **manual update to VOS 4 (Vietnamese firmware without NFC)**, engineering menu, FPS test, recovery firmware, launcher fix, mini FAQ. **No root / unlock / TWRP / custom ROM entry.** |
| 15–26.04.2022 | 4pda thread pp. 244–245 (#4864–#4882) | The Live guide reposted; no success reported; #4881 "рут так и не пришёл". |
| 5.11.2022 | VOZ https://voz.vn/t/cac-bac-co-biet-cach-nao-de-mo-oem-cua-vsmart-joy-3-ko-a.659974/ | Joy 3 owner: `fastboot flashing unlock` → "FAILED (remote: oem unlock is not allowed)"; only reply is a link to the vsfan Joy 3 guide. |
| 28.05.2026 – 13.11.2026 | 4pda thread last page (p. 291) https://4pda.to/forum/index.php?showtopic=1012846&st=5800 | Page posts #5802–#5811 are about hardware faults (battery, "отвал чипа" chip delamination, dead phones), Google verifier junk, spare parts. **No unlock/root posts.** #5805 (23.08.2026): "Можно ли на Joy4 поставить другую прошивку? если можно то какую? ... А то воздуху больше не обновляется." — no working answer in the page. |
| 19.10.2026 | VOZ https://voz.vn/t/unlock-boot-loader-vsmart-joy4.1290221/ | Thread "Unlock Boot Loader Vsmart Joy4" by `Menhythien`: "Em có con Vsmart Joy4 hỏng màn, đang vọc vạch chế cháo mà tìm mãi không unlock EOM được, cao nhân nào unlock được rồi chia sẻ với ạ" + screenshot. **0 replies, 160 views** as of fetch (Dec 2026). |
| (undated) | Facebook groups (not fetched — login wall; only DDG snippets) | "Có cách nào unlock bootloader vsmart joy4 k ạ?" https://www.facebook.com/groups/congdongandroidroot/posts/3687332131593811/ ; "Con vsmart joy 4 của e có 3gb ram nên lên vos4 tương đối tệ, mà e nghe nói dòng 4 không unlock bootloader được..." https://www.facebook.com/groups/congdongandroidroot/posts/3089893278004369/ ; "Mấy con Vsmart giờ Unlock Bootloader dễ không các bác" https://www.facebook.com/groups/VsmartVietnam/posts/1626680101573040/ ; "How to unlock Bootloader Vsmart Joy 4" https://www.facebook.com/groups/VsmartVietnam/posts/985398742367849/ (snippet is generic risk text). |

**Interpretation:** Joy 4 launched on VOS 3 (Android 10, Dec 2020) — the very firmware generation in which
Vsmart removed the OEM-unlocking option and (per VOZ / wall of shame) the bootloader-side unlock command.
There is no Joy 4 firmware predating VOS 3 (unlike Vsmart Live, which has VOS 2.5 / Android 9 images and a
VOS 2.5 `testboot.img`), so the "downgrade abl/xbl to an unlock-capable bootloader" trick has no known
source material for juniper. The only publicly listed Joy 4 firmware switch is **VOS 4 (Vietnamese,
NFC-less)** — same locked regime, not older/unlockable.

---

## 4. Model / SoC separation (do not mix methods)

| Model | Codename | SoC | Launch OS | Unlock notes |
|---|---|---|---|---|
| **Vsmart Joy 4** | `juniper` | **Qualcomm Snapdragon 665 (SM6125, trinket)** | VOS 3 / Android 10 (Dec 2020) | No public unlock/root method (this brief). |
| **Vsmart Joy 3** | `casuarina` | **Qualcomm Snapdragon 632 (SDM632, msm8953 family)** — NOT MediaTek | Android 9 (VOS 2.5) | Nura Wiki: flash older firmware in **EDL mode**, then enable OEM Unlocking, then `fastboot flashing unlock` / `fastboot flashing unlock_critical`. |
| **Vsmart Live** | V620A | **Qualcomm Snapdragon 675 (sm6150)** | Android 9 (VOS 2.5) | tinhte thread 3040031 guide: temp root via `fastboot boot testboot.img` → dd older xbl/xbl_config/abl → TWRP → GSI → enable OEM unlock → unlock → flash vbmeta (the method reposted on 4pda Joy 4 thread). |
| Vsmart Star 4 (V341A) | — | (not verified here) | VOS 3/4 | YouTube "Hướng Dẫn Root & Unlock Bootloader Vsmart Star 4 VOS 3.0 VOS 4.0" https://www.youtube.com/watch?v=RqtEPel5rAo (different model; paid root service mentioned in snippet — not evidence for Joy 4). |

**Nura Wiki — Vsmart Joy 3 (vsmart-casuarina)** https://wiki.nura.eco/wiki/Vsmart_Joy_3_(vsmart-casuarina):
- Direct fetch was blocked by **Anubis proof-of-work** (the page only returns the "Making sure you're not a
  bot!" challenge to plain HTTP; headless browser fetches timed out). Text below is from DDG snippets and
  the task brief (page content not independently re-read):
  - "This device is supported as part of a generic port. Refer to **Qualcomm MSM8953 (qcom-msm8953)** for
    installation instructions and more information." (DDG snippet)
  - "There isn't an official way to unlock the bootloader on the latest firmware. However you can flash an
    older firmware version in EDL mode to unlock the bootloader. To unlock the bootloader: Enable OEM
    Unlocking, Reboot into fastboot mode then execute: `fastboot flashing unlock` /
    `fastboot flashing unlock_critical`." (from brief/snippet)
- Joy 3 SoC corroboration: DevCheck device page "VSmart Joy 3 (casuarina) specs — **Snapdragon 632**"
  https://devcheck.app/devices/vsmart/casuarina ; PhoneDady "Qualcomm SDM632 Snapdragon 632 (14 nm)"
  https://phonedady.com/vsmart-Joy-3 ; mobiles4sale "Qualcomm Snapdragon 632".
- So the wall-of-shame's "only MediaTek models unlockable via MTKClient" is wrong for Joy 3 (Qualcomm SDM632,
  old-firmware EDL route documented by Nura Wiki). It remains directionally right that **no such route is
  documented for Joy 4**; the EDL-old-firmware route needs an older official firmware whose bootloader still
  allows unlock, and none is known for juniper.

- tinhte Joy 3 guide https://tinhte.vn/thread/vsmart-joy-3-huong-dan-root-unlock-bootloader-rom-twrp.3113733/
  (not fetchable from here — connection reset/timeouts; DDG snippet):
  > "1 Unlock boot : Chú ý : hướng dẫn ở topic này dành cho máy mở được oem unlock, nếu ko mở được hãy vào
  > telegram mình sẽ hỗ trợ - Đây là việc bắt buộc nếu bạn muốn root hoặc cài ROM cook. Việc unlock khá đơn
  > giản và nhanh."
  ("Guide in this topic is for devices that can enable OEM unlock; if you can't, join Telegram and I'll
  support. Mandatory if you want root/custom ROM. Unlocking is quick and simple.")

---

## 5. Candidate methods for Joy 4 — applicability assessment

| # | Method | Status for Joy 4 (juniper) | Key blocker |
|---|---|---|---|
| i | Enable "OEM unlocking" toggle, then `fastboot flashing unlock` / `fastboot oem unlock` | **Not currently possible.** Device has `sys.oem_unlock_allowed=0`; VOS 3+ removed/hid the toggle (wall of shame; 4pda guide premise "rom không có OEM unlock"). Even on Joy 3 the command fails "oem unlock is not allowed". | Toggle needs `sys.oem_unlock_allowed=1` (set by bootloader/init, requires root to override) AND an ABL that still accepts an unlock command. No evidence juniper ABL accepts it. |
| ii | Flash an older firmware (EDL/fastboot) that still has the toggle (Joy 3 / Nura Wiki route) | **No known Joy 4 candidate firmware.** Joy 4 shipped on VOS 3 (Dec 2020); no Android 9/VOS 2.5 juniper build is known. VOS 4 (Vietnamese, NFC-less) is newer, not older. | No old unlockable juniper firmware; EDL flashing needs the device-specific signed Firehose loader (SM6125 loaders exist for other SD665 phones) and signed firmware; nothing suggests it changes lock state. |
| iii | `fastboot boot testboot.img` temp-root → dd older xbl/xbl_config/abl → TWRP → GSI → enable OEM unlock (Vsmart Live guide, 4pda #4864) | **Unverified and not transferable as posted.** Files are Vsmart Live VOS 2.5-specific; Drive folder 404; dd paths target sm6150 `soc/7c4000.sdhci`; Joy 4 thread replies show zero successes. | Needs (a) juniper ABL accepting unsigned `fastboot boot` while locked — untested/unknown; (b) a Magisk-patched juniper boot image for the exact build (V441E_RUS_U_A5_201208 stock boot.img — obtainable from firmware/OTA if available); (c) older juniper xbl/xbl_config/abl with an unlock-capable ABL — **none public**. |
| iv | EDL / devInfo tricks | **Nothing found.** No public juniper EDL unlock guide, no leaked signed dev images, no devinfo/FRP manipulation writeups for Joy 4. | Lock state lives in signed bootloader/secure storage; EDL alone does not unlock. |
| v | Leaked unlock tool / code / paid service | **Nothing found for Joy 4.** Only historical mention of a paid Telegram Vsmart unlock group in 2022 (VOZ, Joy 1+ context) — no surviving link/handle, no confirmation it ever supported Joy 4. | No artefact found. |

**Also worth noting** (not a method, a reality check): the 4pda Joy 4 thread's 2026 traffic is dominated by
chip-delamination/dead-phone and battery/spare-part posts and "install other firmware?" questions with no
answers — the community does not have a working unlock for juniper.

---

## 6. Link / file availability status (checked 2026-12-16)

| Resource | URL | Status |
|---|---|---|
| 4pda Joy 4 thread p.244 (guide post #4864) | https://4pda.to/forum/index.php?showtopic=1012846&st=4860 | Fetched OK via headless browser (Cloudflare); plain HTTP times out |
| 4pda Joy 4 thread p.245 (#4882) | https://4pda.to/forum/index.php?showtopic=1012846&st=4880 | Fetched OK |
| 4pda Joy 4 thread last page p.291 (2026) | https://4pda.to/forum/index.php?showtopic=1012846&st=5800 | Fetched OK |
| 4pda guide's abl/xbl/xbl_config/twrp/vbmeta/rom Drive folder | https://drive.google.com/open?id=1-p-ws3eyTI_XnTrmvbNkT5hgoGPLuvOA | **404 — dead** |
| Telegram @vsmartupdate (testboot.img /26, boot.emmc.win /24, vbmeta /17, twrp /3, magisk-phh /7) | https://t.me/s/vsmartupdate | Channel page fetchable; files listed (Vsmart Live / VOS 2.5 era). Direct download via t.me link likely needs Telegram client; not verified. |
| tinhte Vsmart Live guide | https://tinhte.vn/thread/vsmart-live-huong-dan-unlock-boot-root-teamwin-rom.3040031/ | **Not fetchable from this host** (curl connection reset; headless browser timeout). Content known via 4pda repost + DDG snippet. |
| tinhte Joy 3 guide | https://tinhte.vn/thread/vsmart-joy-3-huong-dan-root-unlock-bootloader-rom-twrp.3113733/ | Not fetchable (same); DDG snippet quoted. |
| Google Docs "Hướng dẫn chi tiết cách unlock bootloader + root + recovery cho đt Vsmart Live" | https://docs.google.com/document/d/11NBdA-Qamn0D-1JjVfuyySuTXXgLDf8xWKxmj5ouVac/edit | Not fetched (export?format=txt timed out). Likely the detailed Live guide — open lead. |
| XDA "Vsmart live V620A - TUT unlock bootloader-root-rom" | https://xdaforums.com/t/vsmart-live-v620a-tut-unlock-bootloader-root-rom.4005729/ | Not fetched (timeout); title only. |
| Nura Wiki Joy 3 | https://wiki.nura.eco/wiki/Vsmart_Joy_3_(vsmart-casuarina) | Anubis PoW wall; text from snippets only |
| Wall of shame Vsmart | https://github.com/zenfyrdev/bootloader-unlock-wall-of-shame/blob/main/brands/Vsmart/README.md | Fetched OK |
| vsfan.vn Joy 3 "toàn tập unlock-root-twrp" | https://vsfan.vn/threads/toan-tap-unlock-root-twrp-vsm-joy-3.536/page-2 | Timeout (not fetched) |
| VOZ Joy 4 unlock (Oct 2026) | https://voz.vn/t/unlock-boot-loader-vsmart-joy4.1290221/ | Fetched OK — 0 replies |
| VOZ Joy 3 OEM (2022) | https://voz.vn/t/cac-bac-co-biet-cach-nao-de-mo-oem-cua-vsmart-joy-3-ko-a.659974/ | Fetched OK |
| VOZ Joy 1+ (2022) | https://voz.vn/t/khong-the-flashing-sideload-vsmart-joy-1-du-da-mo-bootloader.529976/page-2 | Fetched OK |

Search-engine note: DDG MCP was intermittently bot-blocked ("No results"); Bing/DDG-HTML timed out/challenged;
the built-in WebSearch tool returned no live results in this environment. Several queries could not be run.

---

## 7. Open leads / suggested next steps

1. **Extract and inspect Joy 4 firmware (host-side, no device):** obtain the juniper VOS 3 firmware matching
   `V441E_RUS_U_A5_201208` (4pda thread's "Прошивка для recovery" post p=103141515 and "Ручное обновление до
   VOS 4" post p=107422333; 4pda attachments need login) or the VOS 4 Vietnamese package. Then check with
   strings/binwalk whether the juniper `abl` contains `oem unlock` / `flashing unlock` handlers and whether
   the `boot` (fastboot boot) path checks the unlock state — this would tell whether method (iii) or a
   temp-root + toggle path has any chance without needing to touch the phone.
2. **Check if any Joy 4 boot.img / bootloader dump is already public** (4pda attachments, vsmartupdate
   channel further pages, tinhte threads). A Magisk-patched juniper `boot.img` is the prerequisite for the
   `fastboot boot testboot.img` temporary-root step — but only worth trying if (1) shows ABL allows it.
3. **Try to read the blocked pages from a less filtered network / interactive browser:** tinhte threads
   3040031 and 3113733, the Google Doc, XDA Vsmart Live thread, Nura Wiki (Anubis) and vsfan.vn Joy 3 thread
   — these likely contain the exact Live prerequisites ("which VOS version's abl/xbl", whether `fastboot boot`
   needs anything) and the Joy 3 EDL old-firmware version number.
4. **Nura Wiki:** check whether a Vsmart Joy 4 / juniper page exists (none surfaced in searches) or whether
   the qcom-msm8953 generic-port instructions say anything about Vsmart unlock preconditions.
5. Do **not** apply Vsmart Live (SD675) `abl`/`xbl` or its `testboot.img` to a Joy 4 (SM6125) — different SoC
   and partition layout; the Live guide's own dd paths are for sm6150.
