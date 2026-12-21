# R3-95 (replacement for R3-66) — Host-only diagnosis: k37 (ginkgo-q-oss) kernel never brought up USB/adb

Date: 2026-12-21. Host-only static analysis; phone untouched (no adb); no commit; `/root/*` read-only.
My scratch: `agents_out/_r3_95/` (`verify_avb.py`, `verify_avb.log`, `stock_syms.txt`, `k37_syms.txt`,
`stock_only_syms.txt`, `k37_only_syms.txt`, `stock_initcalls.txt`, `k37_initcalls.txt`).

**FIELD UPDATE (coordinator, after the first 104 s poll):** with k37test on the phone it was **continuously
rebooting (bootloop)**, not silently hung; the phone was then rolled back to `boot_new.img` + `vbmeta_new.img`
and Android booted green. §4 is written with that fact.

## 1. Scope & inputs

Test pair (flashed from TWRP 2026-12-21 ~10:25 local, readback sha matched, misc first 4096 B zeroed, `adb reboot`):

| file | bytes | sha256 | verified |
|---|---:|---|---|
| `agents_out/_r3_boottest/boot_k37test.img` | 12,378,112 (3022×4096) | `bab3318fda882ef2b5b6a24e62c82246c877c1e71a9f4d9fec1e229cb7388c79` | sha256 on host by me; parse below |
| `agents_out/_r3_boottest/vbmeta_k37test.img` | 65,536 (16×4096) | `a33ab031e94ca6d2d5f8e054441ff2a189accd122f252f1c0848b2da68e24830` | sha256 + crypto re-verify by me |
| known-good `agents_out/_keycheck/newavb/boot_new.img` | 12,750,848 (3113×4096) | `8c5962951651d35fc481d9c521f4337d9d23aded2bf2e1e90d7b706d5371358d` | sha256 by me |
| known-good `agents_out/_keycheck/newavb/vbmeta_new.img` | 65,536 | `d4f0e03a6421c8af460e0379df4c0a71c65d9bcb8ec2532b3ef914f9d9d19731` | sha256 by me |

What the pair is (FLASH_MANIFEST, `r3_44_boottest_image.md`): stock-juniper boot header + R3-37 kernel
(`/root/k37/out/arch/arm64/boot/Image.gz`, ginkgo-q-oss `82e7d595…` 4.14.117, stock juniper `.config` +
`olddefconfig` + `CONFIG_BACKLIGHT_KTD3136=y`, clang 12.0.5) + unchanged boot_new ramdisk wrapper + unchanged
stock 9-FDT DTB blob + unchanged 322-B cmdline; vbmeta derived from `vbmeta_new` with only HASH "boot" patched.

Note: the boot partition is 64 MiB; both `boot_new.img` (12.75 MB) and `boot_k37test.img` (12.38 MB) cover
only `image_size` bytes, the trailing partition bytes are ignored by ABL (same convention as boot_new, which booted).

Other inputs used: `agents_out/_r3_boottest/*` logs, `agents_out/r3_37_juniper_olddefconfig.diff`,
`agents_out/r3_19_kernel_config.md`, `agents_out/r3_20_dtb_diff.md`, `agents_out/_r3_dtb/juniper.dts`
(decompiled stock DT + dtbo merge), `agents_out/_r3_phone/juniper_proc.txt` (stock /proc/cmdline),
`root/dump/vmlinux.elf` + `_r3_drvmatrix/vmlinux_a5.nm`, `_r3_66/System.map.k37`, WSL `/root/k35/src`
(ginkgo source), `/root/k37/out/.config` + `System.map`, `debug_state.md`, `RECOVERY_AND_BOOTTEST_RUNBOOK.md`,
`agents_out/_r3_dtb/juniper.dts` (chosen node @15648, ramoops @15928).

## 2. What the k37 image actually contains

### 2.1 boot_k37test.img (my parse, `verify_avb.log`)

Header v2, magic `ANDROID!`, `header_version=2`, `header_size=1660`, `page_size=4096`,
`kernel_addr=0x8000`, `ramdisk_addr=0x01000000`, `second_addr=0x00f00000`, `tags_addr=0x100`,
`dtb_addr=0x01f00000`, `os_version=0x1400014c`, `second_size=0`, `recovery_dtbo_size=0`.
`kernel_size=11,020,897`, `ramdisk_size=833,898`, `dtb_size=512,494`, cmdline **322 B, sha256 `ce66186d…`**
(identical to boot_new), extra_cmdline empty, mkbootimg `id` = `34906ac7…` (hash of sections; only other
header diff vs boot_new is `kernel_size` at 8..12).

Layout: header 0x0 | kernel @0x1000 (11,020,897) | ramdisk @0xa84000 | dtb @0xb50000 | end 0xbce000 =
12,378,112 exact (no pad, no AVB footer).

- kernel blob sha256 `a06c4fff4c199c3b245fab783aedb9a9af1b427a10e10c92df3a47e6fa4ddc86` (gzip `1f8b0800 00000000 0203`;
  same header class as stock: XFL=2, OS=3, mtime 0) → gunzip OK **30,843,392 B**, sha256 `758f3780…`.
  arm64 Image header: `ARMd`, code0 `0x91005a4d`, text_offset `0x80000`, `image_size=0x26a5000`
  (40,521,728 = data + BSS), flags `0xa`.
  Stock (boot_new): gzip 11,394,799 B `d5c73d25…` → 32,981,504 B `e1eb1fcc…`, image_size `0x28b4000`
  (42,680,320), text_offset `0x80000`, flags `0xa`. k37 is **smaller** compressed and decompressed.
- ramdisk blob sha256 `dc033f746da346e0ce97dbea3862e32c73787aa1316bcf67e0fbc4f3371eac00` — **byte-identical to boot_new**
  (wrapper `/init` ec7b4f0e… + `/init.real` = stock init).
- dtb blob sha256 `1fd9acf560d9fcee2ec79fdd9f7c747b92d473e8a9fe65afffe61cb3d3eeacc8` — **byte-identical to boot_new**
  (512,494 B, 9 FDTs; ABL picks dtb_idx=7 + dtbo overlay as for the stock/boot_new pair).

### 2.2 vbmeta_k37test.img — independent re-verification (my own `verify_avb.py`, not the builder's)

Blob 4800 B (256 hdr + 576 auth + 3968 aux), magic `AVB0`, ver 1.0, alg 2 = SHA256_RSA4096,
hash_off 0/hash_sz 32, sig_off 32/sig_sz 512, pk_off 2896/pk_sz 1032, desc_off 0/desc_sz 2896,
rollback_index 0, flags 0, rollback_index_location 0, release `avbtool 1.1.0`, top blob sha256 `a575f536…`.

- stored auth hash `de6541234f223f086e5cc323a2f6117e4190ef66aeb3c3e460a06e5c7d2890be` == sha256(hdr‖aux) **MATCH**.
- RSA-4096 PKCS#1 v1.5 SHA-256 signature over hdr‖aux verified with `root/avb_unlock/testkey_rsa4096.pem`: **VALID**;
  embedded pk blob (1032 B, sha256 `7728e30f50bfa5cea165f473175a08803f6a8346642b5aa10913e9d9e6defef6`) ==
  testkey-derived AVB pubkey blob: **True**.
- 11 descriptors in order: CHAIN `recovery` (ril 1, pk_len 1032, pk_sha `7728e30f…`), CHAIN `vbmeta_system`
  (ril 2, pk_len 520, pk_sha `22de3994…`), 6 PROPERTY, HASH `boot` (image_size 12,378,112, alg sha256,
  salt `dc82a720…`, digest `cce0aefe…`), HASH `dtbo` (117,968, `791769bc…`), HASHTREE `vendor` (610,353,152,
  sha1 root `e9d13ac2…`).
- HASH `boot`: image_size == file length (12,378,112) and digest `cce0aefebeff3ded11428e37375c3665cd2d053bab96fe5a4782a4356a5c8452`
  == sha256(salt‖boot_k37test.img) **MATCH**.
- byte diff vs `vbmeta_new.img`: **575 bytes** = auth hash+sig (0x100–0x320, 541 bytes differ) + HASH boot
  `image_size` (0xc2d–0xc2f, 2 bytes: 0x00c29000→0x00bce000) + HASH boot digest (0xcc0–0xce0, 32 bytes).
  Everything else is byte-identical (CHAINs, PROPERTYs, dtbo HASH, vendor HASHTREE, rollback/flags/release).
- chain digest sha256(top4800‖recovery_blob2112‖vbmeta_system_blob2112):
  k37test pair = `e8d935de…` with the *old* TWRP blob `ebf87129` (bb96ba68); **with the TWRP actually on the
  phone at flash time ed3580d5 (blob `387292e4…`, flashed 10:05–10:15) it is
  `c73dea58e853218d40b99b5acddcafb3469325e20d8f674ce57ec75d84dc750e`** (recomputed by me from
  `C:\Users\Ignat\wsl_reloc\twrp_mtpfix2_signed.img`; vbmeta_new+ed3580d5 = `31487b68…`).
  ⇒ the FLASH_MANIFEST "expected digest e8d935de" was stale (bb96ba68-era). Bookkeeping only: AVB never
  compares `ro.boot.vbmeta.digest` against a constant.

**§2 conclusion:** the boot/vbmeta pair is cryptographically and structurally valid. The vbmeta is identical
in every verified field to the one that booted green with boot_new, the only changed data being the HASH of the
boot image itself (correctly recomputed). **AVB verification failure is ruled out as a cause.**

## 3. Boot-critical config delta vs stock juniper (k37 .config)

`r3_37_juniper_olddefconfig.diff` (stock juniper .config → olddefconfig + `BACKLIGHT_KTD3136=y`):
only 31 dropped Vsmart-only symbols and 17 added defaults.

- **Dropped (Vsmart-only):** `SEC_NFC*`, `SYSFS_VSM_CLASS`, `OEM_NEW_STANDARD`, `NT36672_HOSTDL_SPI`, `TID_*`,
  `INPUT_ABOV`, `FINGERPRINT`, `CHIPONE_FINGERPRINT`, `PRESS_KEY_TRIGGER_PANIC`, `DISABLE_TEMP_PROTECT`,
  `CNSS_TIMESYNC`, `PWM_QCOM`, `SENSORS`, `WT_SYSTEM/WT_BOOTLOADER_LOG/WT_BOOT_REASON`, `VSM_OEMINFO`.
  (WT_* were `is not set` in stock anyway.)
- **Added:** `CONFIG_BOOT_INFO=y` (Xiaomi `arch/arm64/kernel/bootinfo.c`: sysfs kobject + `/proc/cpumaxfreq`;
  its `early_init_dt_check_for_powerup_reason()` hook returns immediately when /chosen lacks `pureason` —
  stock `juniper.dts:15648` chosen has only `bootargs`; no `pureason` → path not even executed),
  `CONFIG_PSTORE_LAST_KMSG=y` (adds `/proc/last_kmsg` only), `CONFIG_BACKLIGHT_KTD3136=y` (i2c backlight,
  probes only if DT matches), rest are `is not set` defaults (ANT_CHECK, SIMTRAY_STATUS, FM_INSIDE_LAN,
  TOUCHSCREEN_*_C3J/C3X, SYNAPTICS_TCM_TOUCH, FINGERPRINT_FPC1020/GF3208).
- **Identical to stock (quote from `/root/k37/out/.config`):** `SCSI_UFSHCD=y`, `SCSI_UFS_QCOM=y`, `USB_DWC3=y`,
  `USB_DWC3_MSM=y`, `USB_DWC3_DUAL_ROLE=y`, `MSM_QUSB_PHY=y`, `QCOM_EUD=y`, `SPMI_MSM_PMIC_ARB=y`,
  `SERIAL_MSM_GENI=y`, `# CONFIG_SERIAL_MSM_GENI_CONSOLE is not set`, `USB_CONFIGFS=y`, `USB_CONFIGFS_F_FS=y`,
  `USB_CONFIGFS_F_MTP=y`, `PSTORE_RAM=y`, `PSTORE_CONSOLE=y`, `RANDOMIZE_BASE=y`, `ARM64_VA_BITS=39`,
  `ARM64_4K_PAGES=y`, `CMDLINE=""` (no override/append), `QCOM_WATCHDOG_V2=y`, `PANIC_TIMEOUT=5`,
  `QCOM_FORCE_WDOG_BITE_ON_PANIC=y`, `PANIC_ON_SSR_NOTIF_TIMEOUT=y`, `MSM_SUBSYSTEM_RESTART=y`,
  `QCOM_MINIDUMP=y`, `MEMCG=y`, `MODULE_SIG_FORCE=y` (unchanged).
- `=m` in k37: 10 modules (BRIDGE_NETFILTER, WIL6210, MSM_RDBG, IR_MSM_GENI, DVB_MPQ, DVB_MPQ_DEMUX,
  LCD_CLASS_DEVICE, MMC_TEST, MSM_11AD, EFIVAR_FS) — none boot-critical.
- Symbol/initcall parity (my diffs of stock vmlinux nm vs k37 System.map): stock-only initcalls are only
  Vsmart extras (`dp_sim_register6`, `fpsensor_init7`, `hardwareinfo_init_module6`, `nvt_driver_init6`,
  `proinfo_init6`, `sec_nfc_init6`, `secboot_fuse_init3`, `touch_info_dev_init4`, `trigger_panic_init6`,
  `vsm_class_create3s`, `vsm_devinfo_init6`); k37-only initcalls: `bootinfo_init1`, `sgm_i2c_driver_init6`.
  No stock-only boot-critical driver was dropped.
- **Defect (not the cause):** `MODULE_SIG_FORCE=y` with the ginkgo (Xiaomi/test) built-in key ⇒ all 39 stock
  vendor `.ko` cannot load (33 audio + qca_cld3_wlan; R3-106). None is needed for UFS/USB/adb bring-up —
  USB gadget (`f_fs`/configfs) and adbd are built in. Fixed in R3-61/R3-79/R3-103 (`MODULE_SIG_FORCE` off).

**§3 conclusion:** no boot-critical config regression vs stock; the config delta does not explain a boot failure.
What differs from the stock kernel is the **source tree** (Xiaomi ginkgo-q-oss vs Vsmart juniper BSP) and the
**compiler** (clang 12.0.5 + GNU 4.9 binutils vs stock clang 8.0.12).

## 4. Ranked hypotheses for no-USB / no-adb

Given the bootloop field observation, plus AVB/ramdisk/DTB/cmdline being proven-good:

**H1 — HIGH (~80%): the k37 kernel panics (or hard-hangs and the QCOM watchdog bites) during early boot, before
userspace/USB, and the configured reset turns it into a loop.** `CONFIG_PANIC_TIMEOUT=5` →
"Rebooting in 5 seconds.." → `emergency_restart()` → `do_msm_restart()` at `drivers/power/reset/msm-poweroff.c:403`:
`in_panic=1` (panic notifier) → `msm_restart_prepare`: sets restart reason PANIC + `PON_POWER_OFF_WARM_RESET`
(warm reset), then with `QCOM_DLOAD_MODE=y` + `QCOM_FORCE_WDOG_BITE_ON_PANIC=y` → `msm_trigger_wdog_bite()`
(`WDT0_BITE_TIME=1`, mdelay 10 s); if the bite does not fire, `deassert_ps_hold()`. A hang is reset by
`QCOM_WATCHDOG_V2=y` (bark → bite → reset). The reset is warm, so DDR (ramoops) survives. Each cycle is dead
before adbd/configfs USB, so Windows never sees VID_18D1/05C6 and adb never appears. This is the only hypothesis
that explains a *reset loop* with a verified-good vbmeta and a known-good ramdisk/DTB/cmdline. The specific
panicking site is **not** identifiable statically from the host; candidates (in the ginkgo tree on the juniper
DT/firmware, none proven):
  a. a ginkgo-tree driver probing against a juniper DT/binding difference (mdss/DSI panel, clk/pinctrl/regulator,
     ufs, dwc3-msm/extcon/smb5, thermal, minidump/ssr) — the two trees are same-SoC but different BSP code;
  b. `PANIC_ON_SSR_NOTIF_TIMEOUT=y` path if a remote subsystem (adsp/modem/wlan) bring-up fails;
  c. clang 12.0.5 miscompile of 4.14.117 code (stock was built with clang 8.0.12);
  d. a userspace init abort/reboot (init.real is stock, so less likely than a kernel panic).
**Decisive datum available now:** the ramoops kmsg_dump record zone. The kernel calls
`kmsg_dump(KMSG_DUMP_PANIC)` (`kernel/panic.c:226`) → `ramoops_pstore_write` → record zone `record-size=0x40000`
at `0x62100000` (stock DT `ramoops@62100000`: console-size 0x80000, record-size 0x40000, ftrace 0x20000, pmsg
0x20000, ecc-size 0x10; ginkgo `fs/pstore/ram.c` parses `ecc-size` too). That zone is **only** written by
kmsg_dump (panic/oops), so a TWRP boot and the stock Android boot do not overwrite it; the old log is saved at
probe (`persistent_ram_save_old`) and exposed as `/sys/fs/pstore/dmesg-ramoops-0`. The phone is now on stock
Android with temp root available → read `/sys/fs/pstore/dmesg-ramoops-0` (+ `console-ramoops-0`,
`pmsg-ramoops-0`). If it holds "Kernel panic - not syncing: …" / a stack trace → H1 confirmed and the site is
named. If `/sys/fs/pstore` is empty → panic happened before pstore/ramoops registration (~device_initcall) or
H2.

**H2 — LOW (~12%): ABL never started the kernel (decompress/load/header check) and resets in a loop.**
Against: gzip header/flags identical to stock, k37 is smaller than stock in both compressed and decompressed
size, Image magic/text_offset/flags identical, only kernel_size + mkbootimg id changed, AVB valid (above).
Would give no kmsg_dump record. `oem get_bk_log` (ABL BLLG at PA 0x62000000, R3-92) from fastboot may hold the
ABL log of the failed boot (persistence across reset unproven) — worth dumping if fastboot is reached.

**H3 — VERY LOW: kernel boots to Android, USB gadget merely fails to enumerate** (dwc3-msm probe defer on
extcon smb5/eud, qusb init-seq, etc.). *Eliminated by the bootloop:* a booted Android would stay up (screen on);
it would not reset by itself. (Before the field update this was a live branch; it no longer is.)

**H4 — VERY LOW: AVB rejection (red "device is corrupt" → bootloader reset loop).** Ruled out: independent
signature/hash/descriptor verification in §2.

**H5 — VERY LOW: ramdisk/wrapper/corrupted flash.** ramdisk and DTB byte-identical to the pair that booted;
readback sha matched on device; misc zeroed (rollback confirmed working afterwards: Android on boot_new green).

## 5. Minimal next-kernel-build checklist (Track A)

0. **Before any new flash — harvest the postmortem from the phone now in Android (stock kernel, temp root):**
   - re-run temp-root v4, then `su -c 'ls -l /sys/fs/pstore/; cat /sys/fs/pstore/dmesg-ramoops-0;
     cat /sys/fs/pstore/console-ramoops-0; cat /sys/fs/pstore/pmsg-ramoops-0'` → pull to host
     (`/data/local/tmp/k37_pstore_*`). If a file header ends `-C` it is zlib-compressed.
   - also check `/data` for any pstore copy an init script may have moved, and `dmesg | grep -i pstore`.
   - record `getprop ro.boot.vbmeta.digest` → expect `31487b68ca6843ef9a295ae21ac17527f88ab6ddf3bba1d26e2290c95c452580`
     (vbmeta_new + TWRP ed3580d5) as proof the AVB path was sane.
   - (if fastboot is used on the way: `oem get_bk_log` → `bl_log.bin`, look for ABL-side boot errors.)
1. **Do not re-flash the k37 `Image.gz` (`a06c4fff…`).** Next test kernel = **R3-103 combined v2**
   `agents_out/_r3_103/Image.gz` (`94e9d8df…`, 11,035,191 B; touch + NFC + `MODULE_SIG_FORCE=n` + R3-55 ABI
   repair, gate 938/938) or, if you want the minimal delta from the failed test, R3-61 `91c14d20…`.
   Rebuild the pair with `agents_out/_r3_boottest/build_boot_k37test.py` into a **fresh** out-dir; require
   `ALL CHECKS PASSED`; recompute HASH boot size/digest, auth hash, RSA sig; confirm diff vs vbmeta_new confined
   to HASH boot + auth; recompute expected `ro.boot.vbmeta.digest` with the **current** TWRP recovery blob
   (not e8d935de; c73dea58 for k37test+ed3580d5 is only for the old pair).
2. **Capture protocol for the next failed boot (mandatory, before Android):** after `adb reboot` and a bounded
   adb/PnP poll (e.g. 120 s), go key combo → fastboot → `reboot-recovery` → **TWRP (stock kernel)** and FIRST
   copy `/sys/fs/pstore/*` to host (that boot is the one that reads the k37 panic record), THEN roll back if
   needed. Never boot Android over a failed test before reading pstore (a normal boot does not write the dmesg
   zone, but an init-script cleanup could).
3. **Make the next kernel's failure self-diagnosing (cheap, config only):** keep `PSTORE_RAM/CONSOLE`,
   `PANIC_TIMEOUT=5`, `QCOM_WATCHDOG_V2`. Optional for a debug build: `initcall_debug ignore_loglevel` in the
   boot header extra_cmdline (the kmsg_dump record dumps the whole ring) — note the 4.14 tree has
   `# CONFIG_SERIAL_MSM_GENI_CONSOLE is not set` and no UART access anyway, so pstore is the only channel.
4. Fixes the next build must carry regardless of this failure: `MODULE_SIG_FORCE=n`, R3-55 ABI patch (R3-103),
   touch R3-53 + NFC R3-71.
5. If R3-103 also bootloops: the cause is in the ginkgo tree/DT/toolchain, not the Vsmart config delta.
   Discriminate with the pstore record first; then try a second compiler (clang 11.0.1 `clang-r383902` or
   12.0.7) on the same tree/config, and/or `maxcpus=1` + `initcall_debug` via extra_cmdline.

## 6. Evidence commands

- hashes: `sha256sum agents_out/_r3_boottest/{boot_k37test.img,vbmeta_k37test.img} agents_out/_keycheck/newavb/{boot_new.img,vbmeta_new.img}`
- independent AVB/boot re-verification (mine): `python agents_out/_r3_95/verify_avb.py` → `agents_out/_r3_95/verify_avb.log`
  (hash MATCH, RSA VALID, pk blob == testkey, HASH boot MATCH, 575-byte diff, chain digest incl. ed3580d5).
- boot header/Image parse: embedded in `verify_avb.log`.
- config delta: `agents_out/r3_37_juniper_olddefconfig.diff`; quoted values from WSL `/root/k37/out/.config`
  (`grep -E "^CONFIG_(…)" /root/k37/out/.config`).
- initcall/symbol diffs: `agents_out/_r3_95/{stock,k37}_initcalls.txt`, `stock_only_syms.txt`, `k37_only_syms.txt`
  (from `agents_out/_r3_drvmatrix/vmlinux_a5.nm` and `agents_out/_r3_66/System.map.k37`).
- ginkgo source checks (WSL `/root/k35/src`): `arch/arm64/kernel/bootinfo.c`, `drivers/of/fdt.c:1000-1012,1268`,
  `fs/pstore/ram.c` (`ecc-size`, `persistent_ram_save_old`, `ramoops_pstore_read`, erase at 489-490),
  `fs/pstore/ram_core.c:283-330,483-510`, `kernel/panic.c:226` (kmsg_dump), `drivers/soc/qcom/watchdog_v2.c:507-542`,
  `drivers/power/reset/msm-poweroff.c:400-420`, `drivers/tty/serial/msm_geni_serial.c:2287-2388`.
- stock DT facts: `agents_out/_r3_dtb/juniper.dts` (chosen @15648 no `pureason`; ramoops @15928
  console 0x80000 / record 0x40000 / ftrace 0x20000 / pmsg 0x20000 / ecc 0x10, reg 0x62100000+0x100000).
- digest recalibration with current TWRP: `sha256(blob 0x387292e4… from C:\Users\Ignat\wsl_reloc\twrp_mtpfix2_signed.img @36,106,240)`.
