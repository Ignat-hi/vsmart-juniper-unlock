# R3-104 — pstore/ramoops post-mortem for the failed k37 boot (+ capture protocol)

Status: COMPLETE (host-only analysis + field facts relayed by main thread). No commit, no phone touched by this agent.
Date: 2026-12-21.

## 0. TL;DR

1. **Stock juniper base DTB `07.dtb` already has a ramoops node**: `/reserved-memory/ramoops@62100000`, `compatible="ramoops"`, 1 MiB, `ecc-size=0x10`, `console-size=0x80000`, `record-size=0x40000`, `ftrace-size=0x20000`, `pmsg-size=0x20000` (no `mem-type`, no `flags`, no `no-map`, no `no-dump-oops`). `boot_k37test.img` carried the unchanged stock 9-FDT blob (512,494 B), and ABL picks idx 7 (`ro.boot.dtb_idx=7`) = that base DTB. No ginkgo DT (`ramoops@61600000`, 4 MiB) is involved.
2. **The k37 config has pstore fully built in**: `CONFIG_PSTORE=y`, `PSTORE_RAM=y`, `PSTORE_CONSOLE=y`, `PSTORE_PMSG=y`, `PSTORE_ZLIB_COMPRESS=y`, `PSTORE_LAST_KMSG=y`, `REED_SOLOMON=y` — identical to stock juniper except `PSTORE_LAST_KMSG` (ginkgo-only). Same for R3-61 / R3-79 / R3-100 / **R3-103** (`_r3_103/resolved.config:5255-5262`). **No extra config symbols are needed.** There is no `CONFIG_PSTORE_ECC` in 4.14 — ECC is built into `PSTORE_RAM` and driven by the DT `ecc-size` property.
3. **Activation needs nothing on the cmdline** when the DT node exists (`ramoops.mem_address=` is only the module-param fallback when `mem_size != 0`); do NOT add `ramoops.*` to cmdline.
4. **Where the log goes on failure**: console output → `console-ramoops-0` (raw text, `<N>[ ts] ...`); a panic or oops → `kmsg_dump` → `dmesg-ramoops-0.enc.z` (zlib, written at `KMSG_DUMP_PANIC`); the k37 config has `CONFIG_PANIC_TIMEOUT=5` + `CONFIG_QCOM_FORCE_WDOG_BITE_ON_PANIC=y`, so a panic resets the SoC (boot loop), and a hard hang is reset by the AP watchdog (`QCOM_WATCHDOG_V2`, bark 11 s).
5. **Verified capture path (field, 2026-12-21)**: after ANY reboot into TWRP, `/sys/fs/pstore/` shows `console-ramoops-0` (previous boot's console) and `pmsg-ramoops-0`. TWRP does NOT consume or erase pstore; its kernel (stock juniper) snapshots the previous boot's ramoops into `old_log` before zapping the live ring, and TWRP's init.rc mounts pstore (`on fs: mount pstore pstore /sys/fs/pstore`).
6. **Why the k37 record is lost**: after the k37 bootloop → TWRP rollback → **Android boot**, `/sys/fs/pstore` was EMPTY on Android (field fact); `/cache/recovery/last_kmsg*` are TWRP's own dmesg logs (no clang-12/k37 record). An Android-side consumer at boot deletes the pstore files; `unlink` on pstore calls `psi->erase` → `ramoops_pstore_erase()` → `persistent_ram_free_old()` + `persistent_ram_zap()` (fs/pstore/ram.c:463-498, inode.c:190-203) → the record is erased from RAM, not just hidden. It is NOT recoverable now.
7. **Rule for every next test**: on a failed boot → press **Vol Up + Power → TWRP** → FIRST `cp -a /sys/fs/pstore /data/local/tmp/pstore_cap` and pull to host → ONLY THEN rollback / boot Android. Never boot Android before capturing.
8. **R3-103 test (boot `5268e251…`, vbmeta `57eb253c…`)**: 180 s poll, no adb/USB — same failure mode as k37; operator entering TWRP; main thread capturing `/sys/fs/pstore/*` to `/data/local/tmp/pstore_cap`. R3-103 Image.gz `94e9d8df…` has the same pstore config (`_r3_103/resolved.config`), so if the kernel reached `arch_initcall_sync` its console log (and panic dump, if it panicked) is in ramoops and readable from TWRP right now.

## 1. Stock juniper DT: ramoops node(s)

Source: `agents_out/_r3_dtb/split_dts/07.dts` (decompiled `refs/_dtb_split/07.dtb`, model "Qualcomm Technologies, Inc. TRINKET SoC", `qcom,msm-id = <0x18a 0x10000>` (=394), `qcom,board-id = <0x00 0x00>`), lines 15921-15937:

```
wt_share_mem: wt_region@62000000 {
    compatible = "wt_share_mem";
    no-map;
    reg = <0x00 0x62000000 0x00 0x100000>;
    phandle = <0x3f3>;
};

pstore: ramoops@62100000 {
    compatible = "ramoops";
    reg = <0x00 0x62100000 0x00 0x100000>;
    ecc-size = <0x10>;
    console-size = <0x80000>;
    record-size = <0x40000>;
    ftrace-size = <0x20000>;
    pmsg-size = <0x20000>;
    phandle = <0x3f4>;
};
```

- Both are children of `/reserved-memory` (07.dts:16988-16989 `__symbols__`: `wt_share_mem = "/reserved-memory/wt_region@62000000"; pstore = "/reserved-memory/ramoops@62100000";`). The ramoops node has **no** `no-map`, `reusable`, `unbuffered`/`mem-type`, `flags`, `no-dump-oops` or `status`; `ecc-size=16`, no `block-size` (kernel default 128).
- Zone arithmetic in the ginkgo 4.14 driver (`fs/pstore/ram.c`): sizes sum exactly to 1 MiB → `dump_mem_sz = 0x100000-0x80000-0x20000-0x20000 = 0x40000` → zones `dump@0x62100000 0x40000`, `console@0x62140000 0x80000`, `ftrace@0x621c0000 0x20000`, `pmsg@0x621e0000 0x20000`, end `0x62200000`. With 12-B `persistent_ram_buffer` header + Reed-Solomon ECC 16/128 per zone, the usable sizes are: dump 232,980 B, console 466,004 B, ftrace/pmsg 116,468 B each. `ramoops_init_prz` zaps the console/ftrace/pmsg live rings after snapshotting the old data; `ramoops_probe` logs `attached 0x100000@0x62100000, ecc: 16/128`.
- `ftrace-size` is present in DT even though `CONFIG_PSTORE_FTRACE` is not set: `ramoops_init_przs("ftrace", …)` is still called with that size (the zone is initialised; the ftrace frontend is compiled out).
- **Other DTBs in the same blob**: `00.dts` is APQ8016 SBC (msm8916) with its own `ramoops@bff00000` — irrelevant (never selected for trinket). `dtbo_0.dts` (overlay, board-id 11) has no ramoops/62000000/62100000 references (grep over `split_dts/`).
- **Ginkgo's own DTS is NOT in the flashed image**: `/root/k35/src/arch/arm64/boot/dts/qcom/trinket.dtsi:600-609` has `ramoops@61600000`, 4 MiB (`record-size 0x80000`, `pmsg-size 0x200000`, `console-size 0x100000`, no ECC). Different address, no conflict — the kernel uses the DT that ABL passes (stock 07.dtb); the ginkgo-built `*.dtb` files in `/root/k37/out/...` were never packaged into `boot_k37test.img`.

## 2. Which DTBs were actually in boot_k37test.img

- `agents_out/_r3_boottest/build_boot_k37test.py` docstring (lines 4-18) and `agents_out/_r3_boottest/sections_k37test.txt`: kernel off 4096 len 11,020,897 sha256 `a06c4fff…` (= `/root/k37/out/arch/arm64/boot/Image.gz`), ramdisk off 11,026,432 len 833,898 sha256 `dc033f74…` (= `boot_new` wrapper ramdisk), **dtb off 11,862,016 len 512,494 sha256 `1fd9acf5…` = the stock 9-FDT blob, unchanged**.
- Verified directly on `boot_k37test.img`: the DTB section contains `refs/_dtb_split/07.dtb` (336,057 B) at offset 176,264 inside the blob; identical to `device_tree_juniper/prebuilt/dtb/07.dtb` (TWRP's prebuilt DTBs); header fields `dtb_size=512494`, `dtb_addr=0x1f00000`, `header_version=2`.
- Bootloader selection: `ro.boot.dtb_idx=7`, `ro.boot.dtbo_idx=0` (FLASH_MANIFEST expected values) → 07.dtb + dtbo_0.dtbo → the juniper ramoops node above is the one the k37 kernel sees.
- Stock cmdline (322 B, unchanged in boot_k37test.img):
  `console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=1 earlycon=msm_geni_serial,0x4a90000 loop.max_part=7 cgroup.memory=nokmem,nosocket buildvariant=user`
  → contains **no** `ramoops.*`, no `panic=`, no `oops=`, no `ignore_loglevel`. 07.dts `chosen/bootargs = "rcupdate.rcu_expedited=1 rcu_nocbs=0-7"` (no console/ramoops either).
- k37 kernel banner (from the Image): `Linux version 4.14.117-perf+ (root@DESKTOP-3S2KROU) (Android (7284624, based on r416183b) clang version 12.0.5` → marker for "did the custom kernel write this record".

## 3. Kernel config comparison (stock vs k37 / R3-61 / R3-79 / R3-100 / R3-103)

Sources: stock `agents_out/_r3_phone/juniper_config.txt`; k37 `/root/k37/out/.config` (sha256 `de316be0…`, in WSL; same as `agents_out/r3_37_juniper_defconfig_draft.txt`); `agents_out/_r3_61/resolved.config`; `agents_out/_r3_79/resolved.config`; `agents_out/_r3_100/resolved.config`; `agents_out/_r3_103/resolved.config`.

| symbol | stock juniper | k37 | R3-61 | R3-79 | R3-100 | R3-103 |
|---|---|---|---|---|---|---|
| `CONFIG_PSTORE` | y (5260) | y (5245) | y | y | y (5299) | y (5255) |
| `CONFIG_PSTORE_ZLIB_COMPRESS` | y (5261) | y (5246) | y | y | y | y |
| `CONFIG_PSTORE_LZO/LZ4_COMPRESS` | n | n | n | n | n | n |
| `CONFIG_PSTORE_CONSOLE` | y (5264) | y (5249) | y | y | y (5303) | y (5259) |
| `CONFIG_PSTORE_PMSG` | y (5265) | y (5250) | y | y | y (5304) | y (5260) |
| `CONFIG_PSTORE_RAM` | y (5266) | y (5251) | y | y | y (5305) | y (5261) |
| `CONFIG_PSTORE_LAST_KMSG` | **absent** (stock tree has no such symbol) | y (5252) | y | y | y (5306) | y (5262) |
| `CONFIG_PSTORE_FTRACE` | not set | not set | not set | not set | not set | not set |
| `CONFIG_PSTORE_ECC` | does not exist in 4.14 Kconfig | — | — | — | — | — |
| `CONFIG_REED_SOLOMON(_ENC8/_DEC8)` | y (5836-5838) | y (5822-5824) | y | y | y | y |
| `CONFIG_PANIC_TIMEOUT` | 5 (5402) | 5 (5388) | 5 | 5 | 5 (5442) | 5 |
| `CONFIG_PANIC_ON_OOPS` | not set (5400-5401) | not set (5386-5387) | not set | not set | not set (5440-5441) | not set |
| `CONFIG_QCOM_WATCHDOG_V2` | y (4571) | y (4563) | y | y | y | y |
| `CONFIG_QCOM_FORCE_WDOG_BITE_ON_PANIC` | y (4572) | y (4564) | y | y | y (4574) | y |
| `CONFIG_QCOM_WDOG_IPI_ENABLE` | not set (4573) | not set (4565) | not set | not set | not set | not set |

Conclusion: **the pstore/ramoops config is already complete in k37 and in every later build (R3-79/R3-100/R3-103); nothing was missing.** Note: the newer-kernel symbol name `CONFIG_PSTORE_DEFLATE_COMPRESS` does not exist in this 4.14 tree — the equivalent is `CONFIG_PSTORE_ZLIB_COMPRESS=y` (already on).

## 4. Cmdline & pstore/ramoops activation requirements (fs/pstore, 4.14)

Source: kernel tree `/root/k35/src/fs/pstore/{Kconfig,ram.c,ram_core.c,platform.c,inode.c}` (ginkgo-q-oss 4.14.117, same fs/pstore family as the stock kernel — stock `root/dump/vmlinux.elf` (`agents_out/_r3_drvmatrix/vmlinux_a5.nm`) has `ramoops_probe`, `ramoops_init_przs`, `ramoops_console_write_buf`, `persistent_ram_save_old`, `persistent_ram_new`, `pstore_*`).

- **DT node is sufficient.** `ramoops` is a platform driver matched by `compatible = "ramoops"` (ram.c:889); `ramoops_parse_dt()` takes `reg` (mem_address/mem_size) and the `record-size`, `console-size`, `ftrace-size`, `pmsg-size`, `ecc-size`, `flags` properties (ram.c:669-711). It needs `CONFIG_PSTORE_RAM=y` built in (not `=m`; stock ramdisk/TWRP do not modprobe `ramoops.ko`). `PSTORE_RAM` selects `REED_SOLOMON*`.
- **Cmdline: nothing required.** `ramoops.mem_address=`/`ramoops.mem_size=` are module params consumed only by `ramoops_register_dummy()` when `mem_size != 0` (ram.c:905-940); with the DT node present and `mem_size=0`, the DT path is used. Do NOT add `ramoops.*` params — they would register a second dummy device and one probe fails with `ramoops: already initialized` (ram.c:741-746). Stock cmdline has no ramoops params (see §2).
- **When it starts** (important for interpreting an empty log): `postcore_initcall(ramoops_init)` registers the driver (ram.c:944); devices are created much later by `of_platform_default_populate_init` at `arch_initcall_sync` (drivers/of/platform.c:502-525). So `ramoops_probe()` runs at the `arch_initcall_sync` boundary — after all `subsys_initcall` drivers, before `device_initcall` drivers. A hang/panic **before that point** leaves nothing written by that kernel.
- **Console path**: `pstore_register()` (platform.c:678-753) → `pstore_register_console()` → `register_console(&pstore_console)` with `CON_PRINTBUFFER` (platform.c:598-644). In `register_console()`, `CON_PRINTBUFFER` sets `console_seq = syslog_seq` (kernel/printk/printk.c:2696-2712); since nothing has read `/dev/kmsg` yet, `syslog_seq=0` → the **whole printk ring (128 KiB, `LOG_BUF_SHIFT=17`) is replayed into the console ramoops zone**, then every later console message is appended (subject to `console_loglevel`, default 7 → KERN_DEBUG is dropped unless `ignore_loglevel`).
- **Panic/oops path**: `panic()` runs `atomic_notifier_call_chain(&panic_notifier_list)` then `kmsg_dump(KMSG_DUMP_PANIC)` (kernel/panic.c:218-226); `oops_exit()` runs `kmsg_dump(KMSG_DUMP_OOPS)` (kernel/panic.c:517-522). `pstore_dump()` (platform.c:501-570) writes a `dmesg-…` record with `PSTORE_TYPE_DMESG` via `ramoops_pstore_write()` — ramoops only accepts `KMSG_DUMP_OOPS`/`KMSG_DUMP_PANIC` (ram.c:397-406); `dump_oops` is enabled because the DT has no `no-dump-oops` (ram.c:693). With `CONFIG_PSTORE_ZLIB_COMPRESS=y`, the dump is zlib-compressed when `big_oops_buf` is available (`record.compressed = true`) → file name gets `.enc.z`.
- **Snapshots & persistence across reboot**: `persistent_ram_post_init()` checks the persisted header signature/size; if valid it calls `persistent_ram_save_old()` (copies the old ring into `old_log` in kmalloc, ram_core.c:283-304, 487-510). Then for console/ftrace/pmsg zones `ramoops_init_prz()` calls `persistent_ram_zap()` (ram.c:632-634) — the live ring is cleared so the NEW boot's console writes start at offset 0 and do not overwrite the snapshot. The dump zone (`ramoops_init_przs`) is NOT zapped: panic dumps accumulate across boots (circular in its 232,980-B usable ring). The pstore filesystem is populated on mount (`pstore_fill_super → pstore_get_records`), reading `old_log`.
- **pstore file names** (inode.c:352-378, `psi->name = "ramoops"`): `console-ramoops-0`, `dmesg-ramoops-0` or `dmesg-ramoops-0.enc.z`, `ftrace-ramoops-0`, `pmsg-ramoops-0`.
- **Readonly**: pstore files are created mode `0444` (inode.c:349); on stock Android init.rc `chown system log` + `chmod 0440` (see §8).
- **`/proc/last_kmsg`**: ginkgo adds `CONFIG_PSTORE_LAST_KMSG` (`fs/pstore/inode.c:40,301-315,517-538`: proc file `last_kmsg` filled from `console_buffer = record->buf` of the console record when pstore records are created). It exists in k37/R3-61/R3-79/R3-100/R3-103 kernels, **not in the stock juniper kernel** (symbol absent from stock config and stock vmlinux `vmlinux_a5.nm`/`strings` — no `last_kmsg` hit). So under TWRP (stock kernel) `/proc/last_kmsg` does NOT exist; only `/sys/fs/pstore`. Under a custom kernel that boots to Android it would exist — but note it is filled only when the pstore filesystem creates the console record.

## 5. Capture protocol after a failed boot (TWRP FIRST) — verified live

**Field-verified facts (2026-12-21, main thread):**
- After **any** reboot into TWRP, `/sys/fs/pstore/` shows `console-ramoops-0` (previous boot's console; live test: 218,470 B after `adb reboot recovery` from Android, containing the previous Android boot's log) and `pmsg-ramoops-0`. TWRP's own kernel does not consume or erase pstore.
- After the k37 bootloop → TWRP rollback → **Android boot**, `/sys/fs/pstore` was **empty** on Android. `/cache/recovery/last_kmsg*` are TWRP's own dmesg logs only (no clang-12/k37 record). The k37 record is lost (an Android-side consumer erases pstore at boot — see §8).

**Protocol (mandatory order for every custom-kernel test):**
1. Failed boot observed (no adb/USB after ~2–3 min, or bootloop) → do **NOT** let Android boot, do **NOT** roll back yet, do **NOT** power off / let the battery die (DDR holds the ramoops region; a cold power cycle loses it).
2. Press **Vol Up + Power** → TWRP (this reset is fine: TWRP's stock kernel snapshots the previous boot's ramoops at probe, before zapping its live console ring).
3. As soon as adb is up in TWRP (serial `1387a80d0013`), **FIRST** copy pstore to `/data/local/tmp/pstore_cap` and pull it to the host:

```
ADB="/c/Users/Ignat/Downloads/fffffffdf/platform-tools/adb.exe"; export MSYS_NO_PATHCONV=1
"$ADB" -s 1387a80d0013 shell '
  id; cat /proc/mounts | grep -E "pstore|sysfs"; ls -la /sys/fs/pstore;
  dmesg | grep -i -E "ramoops|persistent_ram|pstore";
  rmdir /data/local/tmp/pstore_cap 2>/dev/null;
  cp -a /sys/fs/pstore /data/local/tmp/pstore_cap;
  ls -la /data/local/tmp/pstore_cap; sync'
mkdir -p agents_out/_pstore_cap && "$ADB" -s 1387a80d0013 pull /data/local/tmp/pstore_cap ./agents_out/_pstore_cap
```
   - In TWRP `/sys/fs/pstore` is already mounted by init.rc (`on fs: mount pstore pstore /sys/fs/pstore` — `agents_out/_r3_twrpaudit/ramdisk/init.rc:148`). If it is missing: `mount -t pstore pstore /sys/fs/pstore` (check `cat /proc/filesystems | grep pstore`; `/sys` is sysfs; the `fs_kobj` mount point exists via `init_pstore_fs`).
   - `dmesg | grep ramoops` on the TWRP kernel should show `ramoops: attached 0x100000@0x62100000, ecc: 16/128` and `Registered ramoops as persistent store backend` — proof the DT node bound (the TWRP kernel is the stock juniper kernel, prebuilt `device_tree_juniper/prebuilt/Image.gz` sha256 `d5c73d25…` = `root/firmware/boot_kernel.bin` = `agents_out/_keycheck/boot_kernel.bin`; stock config has `PSTORE_RAM/CONSOLE/PMSG=y`).
   - Note: TWRP `cp -a` snapshots the pstore files as created at TWRP's own mount; their contents are the previous boot's snapshots. Do this BEFORE anything else (TWRP's own boot is harmless, but a later Android boot is not).
4. Only after the pull: rollback `boot_new.img`/`vbmeta_new.img` (hashes in `_r3_boottest/FLASH_MANIFEST.txt`: `8c596295…` / `d4f0e03a…`), zero misc, reboot.
5. Alternative if the custom kernel is expected to boot into Android (future working kernel): capture via TWRP only when you must; once Android boots, any pstore record is destroyed (see §8) — so for a *successful* boot there is nothing to capture; for a failed one, stay in TWRP.

## 6. Decoding the pstore files

**`console-ramoops-0`** (raw text — the pstore console stream as written by printk):
- Content = printk text with `<N>` loglevel prefix and kernel timestamps, e.g. `<6>[    0.000000] Booting Linux on physical CPU 0x0 ...`, `<4>[   12.345678] ...`. It starts with the replay of the printk ring from `syslog_seq=0` (the earliest messages still in the 128 KiB ring) — so it can be **truncated at the start** if the ring wrapped before pstore registration; it may begin mid-line/mid-record. It ends with the last console message before the hang/panic/reset (or the whole boot if bootloop: the snapshot is from the most recent failed boot, the console ring was zapped at each ramoops probe).
- Search for: `Linux version` — custom kernel = `... (root@DESKTOP-3S2KROU) ... clang version 12.0.5`; stock/TWRP kernel = stock banner (clang 8.0.12). `Kernel panic`, `Unable to handle`, `Internal error`, `Call trace`, `Rebooting in`, `Unable to mount root`, `juniper_boot`, `Watchdog bark`, `Failed to cause a watchdog bite`, `random: crng init`, last driver probe lines before silence.
- Just `strings console-ramoops-0 | less` or `cat`; the file is plain text (may contain NULs/garbage at ring boundaries).

**`dmesg-ramoops-0` / `dmesg-ramoops-0.enc.z`** (present only if the kernel panicked or oopsed — `kmsg_dump()`):
- Layout per record: `====<sec>.<usec>-C\n` (compressed) or `====<sec>.<usec>-D\n` (not compressed) — header from `ramoops_write_kmsg_hdr()` (ram.c:362-376) — followed by the payload. Compressed payload is a zlib stream whose plaintext starts with `Panic#1 Part1\n` (or `Oops#1 Part1\n`) then the dmesg dump (kmsg_dump text with timestamps).
- Because the dump zone is not zapped, **several bootloop panics accumulate in the same zone**: the file can be a concatenation of several `====…-C\n` headers + zlib streams; decode them sequentially (loop: match header, inflate one stream, continue with `unused_data`).
- Decoder (host python):

```
python -I -X utf8 - dmesg-ramoops-0.enc.z <<'EOF'
import sys, re, zlib
d = open(sys.argv[1], 'rb').read(); pos = 0
while pos < len(d):
    m = re.match(rb'====(\d+)\.(\d+)-([CD])\n', d[pos:pos+64])
    if not m:
        print('non-record bytes @%d:' % pos, d[pos:pos+40]); break
    pos += m.end()
    if m.group(3) == b'C':
        z = zlib.decompressobj(); txt = z.decompress(d[pos:])
        pos = len(d) - len(z.unused_data)
    else:
        nxt = d.find(b'====', pos); nxt = len(d) if nxt < 0 else nxt
        txt = d[pos:nxt]; pos = nxt
    sys.stdout.write('----- record -----\n' + txt.decode('utf-8', 'replace'))
EOF
```
- If the file has no `.enc.z` suffix it is plain text (`====…-D` header + text). `dmesg-ramoops-0.enc.z` is world-readable 0444.
- `pmsg-ramoops-0`: user-space pmsg writes (`/dev/pmsg0`); in the field it appears after every boot; normally unrelated to kernel boot logs, but a custom kernel/diagnostic could deliberately write markers there (see §9).

## 7. Panic / hard-hang / watchdog behaviour and cmdline knobs

- **k37 config**: `CONFIG_PANIC_TIMEOUT=5`, `CONFIG_PANIC_ON_OOPS` not set (`PANIC_ON_OOPS_VALUE=0`), `CONFIG_QCOM_WATCHDOG_V2=y`, `CONFIG_QCOM_FORCE_WDOG_BITE_ON_PANIC=y`, `CONFIG_QCOM_WDOG_IPI_ENABLE` not set (`# CONFIG_WATCHDOG is not set` — generic wdog core).
- **DT watchdog** (07.dts:3952-3961): `wdog: qcom,wdt@f017000`, `compatible = "qcom,msm-watchdog"`, `qcom,bark-time = <0x2af8>` (11000 ms), `qcom,pet-time = <0x2490>` (9360 ms), `qcom,ipi-ping`, `qcom,wakeup-enable`, `qcom,scandump-sizes = <0x40000>`.
- **Hard hang**: the kernel pet task (`kthread`/timer) pings WDT0 every pet-time (~9.36 s). If the CPU/IRQs/scheduler stop (spin with IRQs off, deadlock in irq-disabled code, smp stall), the pet stops → **bark at 11 s** → `wdog_bark_handler()` → `msm_trigger_wdog_bite()` (NoC `WDT0_BITE_TIME=1`, `WDT0_RST=1`, mdelay(10000)) → watchdog reset (drivers/soc/qcom/watchdog_v2.c:507-543). The bark path does **not** call `panic()`/`kmsg_dump` unless the bite fails to occur — so a hard-hang reset has NO `dmesg-ramoops-0`, only whatever reached `console-ramoops-0` through the pstore console (plus the register trace buffer, not covered here). If the hang leaves timers/scheduler alive (e.g. a driver probe waiting on a completion with IRQs on), the watchdog is petted forever → the phone just sits there until the key combo (no reset, no dump) — this matches the earlier "stuck, no adb/USB" observation for k37.
- **Panic** (`kernel/panic.c:206-285`): notifiers (the QCOM watchdog's `panic_wdog_handler` reprograms bark/bite to `panic_timeout+10` = 15 s and pets WDT0, watchdog_v2.c:195-211) → `kmsg_dump(KMSG_DUMP_PANIC)` writes the full dmesg ring into the dump zone as `dmesg-ramoops-0.enc.z` → `pr_emerg("Rebooting in 5 seconds..")` → 5 s `mdelay` → `emergency_restart()` → `do_msm_restart()`: with `WDOG_BITE_ON_PANIC && in_panic` calls `msm_trigger_wdog_bite()` (drivers/power/reset/msm-poweroff.c:414-415) → watchdog bite → **SoC reset**. A panic therefore always ends in an automatic reset (bootloop with the same failed boot image until the key combo), never a permanent hang.
- **Oops** without panic: `panic_on_oops=0`; arm64 traps.c:244 only calls `panic()` when `panic_on_oops` is set; otherwise the oops kills the task, prints the backtrace and `oops_exit()` still calls `kmsg_dump(KMSG_DUMP_OOPS)` → ramoops writes an `Oops#…` dmesg record (dump_oops is on) **provided ramoops is registered**. The system may then continue, hang, or die later.
- **What the k37 "bootloop" (field fact) implies**: k37 did **not** sit hung forever — each cycle ended in a reset. That is either (a) a panic (→ `dmesg-ramoops-0` written each cycle + console record), or (b) a hard-hang bark (watchdog bite after ~11 s → only `console-ramoops-0`). Both would have been readable from TWRP; the k37 record was lost only because Android booted before capture (§8).
- **Cmdline knobs for the next test** (append to the 322-B stock cmdline; rebuild + re-sign as in R3-44; all are `early_param`/core_param):
  - `oops=panic` — `early_param("oops", oops_setup)` (kernel/panic.c:634-642) sets `panic_on_oops=1` → any oops becomes a panic → guaranteed `kmsg_dump` dump + reset. **Recommended** (equivalent to building with `CONFIG_PANIC_ON_OOPS=y`).
  - `ignore_loglevel` — sets console loglevel to 8 so KERN_DEBUG messages are also fed to the pstore console (otherwise level-7 messages never reach `console-ramoops-0`). Recommended.
  - `panic=10` (optional; the config default 5 already reboots; the kmsg dump happens before the delay, so 5 is enough; a larger value only widens the window of `Rebooting in N seconds..`).
  - `panic=0` would hang after panic (no reset) — not wanted.
  - Do **NOT** add `ramoops.mem_address=…` / `ramoops.mem_size=…` (DT node is authoritative; adding them creates a conflicting dummy device, ram.c:741-746, 905-940).
  - `androidboot.*` params do not affect pstore. `console=ttyMSM0,115200n8` + `earlycon=msm_geni_serial,0x4a90000` are already in the stock cmdline (no exposed UART on juniper; irrelevant for pstore).
  - Optional: enable `CONFIG_PSTORE_FTRACE=y` (ftrace-size 0x20000 is already in DT) and use `ftrace_dump_on_oops` for last-function tracing — not verified here, not needed.

## 8. Field results and why the k37 record is lost

Field timeline (main thread, 2026-12-21):
- k37 (`boot_k37test.img` `bab3318f…`) → **bootloop (reset loop)**, not a steady hang → the reset path of §7 (panic or watchdog bite) fired repeatedly.
- Rollback through TWRP to `boot_new`/`vbmeta_new`, then **Android booted**. After Android boot: `/sys/fs/pstore` was **empty**; `/cache/recovery/last_kmsg*` contain only TWRP's own dmesg (no clang-12/k37 record). → **the k37 ramoops record is gone, not recoverable.**
- Live control test: from Android, `adb reboot recovery` → TWRP → `/sys/fs/pstore/console-ramoops-0` (218,470 B = the previous Android boot's console) + `pmsg-ramoops-0` appear. → **TWRP-first capture works**; TWRP neither consumes nor erases anything.
- R3-103 pair (boot `5268e251…`, vbmeta `57eb253c…`) flashed → 180 s poll: no adb/USB, same as k37; operator entering TWRP, main thread capturing `/sys/fs/pstore/*` to `/data/local/tmp/pstore_cap`. R3-103 kernel: `agents_out/_r3_103/Image.gz` sha256 `94e9d8df…`, config `_r3_103/resolved.config:5255-5262` has `PSTORE/PSTORE_RAM/PSTORE_CONSOLE/PSTORE_PMSG/PSTORE_ZLIB_COMPRESS/PSTORE_LAST_KMSG=y`, `PANIC_TIMEOUT=5` → if R3-103 reached `arch_initcall_sync`, its console log and (if it panicked) its `dmesg-ramoops-0.enc.z` are in ramoops at 0x62100000 and should be in this capture.

**Why Android's boot erased it (mechanism):**
- Android 10's `init.rc` (`on init` block starting line 118; pstore block at lines 372-381 of the stock system copy `agents_out/_r3_b8/b8_tree/system/system/etc/init/hw/init.rc`) does `mount pstore pstore /sys/fs/pstore nodev noexec nosuid`, then `chown system log` / `chmod 0550` on the dir and `chmod 0440` on `console-ramoops`, `console-ramoops-0`, `pmsg-ramoops-0`. So Android userspace sees the files early; a userspace consumer there (which binary was not pinned down in this pass — **not verified**; the observed result is the empty dir) deletes the records.
- Deleting a pstore file is not cosmetic: `pstore_unlink()` (inode.c:190-203) calls `record->psi->erase(record)`; `ramoops_pstore_erase()` (ram.c:463-498) calls `persistent_ram_free_old(prz)` and `persistent_ram_zap(prz)` for the corresponding zone (dump/console/ftrace/pmsg). That **frees the old_log snapshot and zaps the persistent ring in RAM** → the record is erased from 0x62100000, which is why nothing remained for a later TWRP visit.
- Also note: every reboot of the failed custom kernel re-runs ramoops probe → snapshots the previous `old_log` then zaps the live console ring; so after a bootloop only the **last** failed boot's console is in the console zone snapshot (the panic dump zone accumulates because it is not zapped). Any Android boot in between resets this chain and (via erase) wipes even the dump zone.

## 9. Could pstore/ramoops be made to survive an Android boot?

Observed: today it does not — Android erases the records (unlink → `ramoops_pstore_erase` → free_old + zap, §8). Options, cheapest first:

1. **Process (works today, verified): never boot Android before capture.** Failed boot → Vol Up + Power → TWRP → `cp -a /sys/fs/pstore /data/local/tmp/pstore_cap` + pull → then rollback. TWRP's stock kernel and init.rc already give you `console-ramoops-0` (previous boot) every time. This is the recommended protocol; no code change required.
2. **Kernel-side hardening for future custom kernels (not implemented, design only):**
   - Make `ramoops_pstore_erase()` a no-op for `PSTORE_TYPE_CONSOLE`/`PSTORE_TYPE_DMESG` (skip `persistent_ram_free_old` + `persistent_ram_zap`) — prevents Android's unlink from wiping RAM, but the file still disappears from `/sys/fs/pstore` (and after unlink, a remount's `pstore_get_records` would re-snapshot the *current* live ring, not the old boot's). So this alone is not enough.
   - Copy the snapshot early: add an early initcall (before any Android userspace) that reads the persistent zones (the `old_log` snapshot made in `persistent_ram_save_old` at probe, or a raw copy of `0x62100000..0x62200000`) into a second reserved-memory region or a `/proc` node that Android does not know about (e.g. extend the existing `PSTORE_LAST_KMSG` idea: populate `/proc/last_kmsg` at probe time from the old snapshot, not at pstore-mount time). Then Android may erase pstore while the copy survives.
   - Write diagnostic breadcrumbs to **pmsg** (`/dev/pmsg0` → `pmsg-ramoops-0`): field evidence shows `pmsg-ramoops-0` still present in TWRP after Android boots; if the Android consumer only deletes the console/dmesg files, a custom kernel that writes its early log (or stage markers) to `/dev/pmsg0` (pmsg frontend `pstore_register_pmsg`, `PSTORE_FLAGS_PMSG`) would survive Android boot. Not verified whether Android's consumer also deletes pmsg-ramoops-0 (the init.rc chowns it, so it is visible to Android; the live test showed it after rebooting from Android — likely written by the last boot itself). Treat as a promising experiment, not a certainty.
   - Keep the ramoops region out of Android's reach entirely by having TWRP/stock recovery read a dedicated, non-pstore reserved region (e.g. a second copy written by the custom kernel on panic) — effectively option 2b.
3. **Android-side suppression (not practical on stock):** stop the Android consumer (patch init/service or the specific binary) — needs system modification; out of scope. Temp root at runtime is too late (init acts at boot).

Bottom line: **for the current test series, rely on the TWRP-first capture protocol; making the kernel keep a copy outside pstore is a nice-to-have for a future custom kernel, not a prerequisite.**

## 10. Checklist for the next custom-kernel boot test

Config (already present in k37/R3-61/R3-79/R3-100/R3-103 — verify with grep after `olddefconfig`, add nothing):
- [ ] `CONFIG_PSTORE=y`, `CONFIG_PSTORE_RAM=y`, `CONFIG_PSTORE_CONSOLE=y`, `CONFIG_PSTORE_PMSG=y`, `CONFIG_PSTORE_ZLIB_COMPRESS=y`, `CONFIG_REED_SOLOMON=y` (+ENC8/DEC8), `CONFIG_PSTORE_LAST_KMSG=y` (optional), `CONFIG_PRINTK=y`, `CONFIG_LOG_BUF_SHIFT=17`.
- [ ] `CONFIG_PANIC_TIMEOUT=5` (or >=5), `CONFIG_PANIC_ON_OOPS=y` (belt-and-braces) or cmdline `oops=panic`, `CONFIG_QCOM_WATCHDOG_V2=y`, `CONFIG_QCOM_FORCE_WDOG_BITE_ON_PANIC=y`.
- [ ] Kernel Image.gz contains the ramoops strings (`zcat Image.gz | strings | grep -m3 "ramoops_pstore_write\|attached 0x"`).

DT / image:
- [ ] Keep the stock 9-FDT DTB blob (512,494 B, sha `1fd9acf5…`) and stock cmdline; do NOT package ginkgo's dtbs / the 0x61600000 ramoops node. `07.dtb` carries `ramoops@62100000`.
- [ ] Cmdline: append `oops=panic ignore_loglevel` (optionally `panic=10`); never add `ramoops.*`. Recompute HASH/signature/vbmeta as in R3-44 (`_r3_boottest/build_boot_k37test.py`, FLASH_MANIFEST).

Before reboot:
- [ ] Phone charged; do not plan any power-off. Remember recovery sequence: failed boot → **Vol Up + Power → TWRP** (for fastboot: Vol Down + Power → host `root/tools/fastboot_rawusb.py` / `fastboot_live.py`).
- [ ] Rollback assets in `/data/local/tmp` (`boot_new.img` `8c596295…`, `vbmeta_new.img` `d4f0e03a…`) verified.
- [ ] `adb` host ready; `mkdir -p agents_out/_pstore_cap`.

After the test:
- [ ] 180 s adb/USB poll. If nothing → Vol Up + Power → TWRP → **FIRST** `cp -a /sys/fs/pstore /data/local/tmp/pstore_cap` + `adb pull` → then decode `console-ramoops-0` (grep `Linux version|Kernel panic|Unable to handle|Call trace|Rebooting in|juniper_boot|Watchdog`) and, if present, `dmesg-ramoops-0(.enc.z)` (§6 decoder).
- [ ] Only then rollback to `boot_new`/`vbmeta_new`, zero misc, reboot to Android.
- [ ] What success looks like in TWRP: `/sys/fs/pstore/console-ramoops-0` whose tail ends at the last custom-kernel message (banner `clang version 12.0.5`), or `dmesg-ramoops-0.enc.z` with `Panic#1 Part1` + trace if the kernel panicked.

## 11. Sources / cited files

Local workspace (`C:\Users\Ignat\Downloads\Experiment\vsmart\`):
- `agents_out/_r3_dtb/split_dts/07.dts` lines 15921-15937 (ramoops@62100000, wt_region@62000000), 16988-16989 (`__symbols__`), 3952-3961 (qcom,wdt), 15648-15649 (chosen bootargs); `00.dts` lines 97-103 (APQ8016 ramoops@bff00000); `dtbo_0.dts` (no ramoops).
- `agents_out/_r3_dtb/split_dts/07.dts` header (msm-id 0x18a 0x10000, board-id 0).
- `agents_out/_r3_boottest/build_boot_k37test.py` (lines 4-18, 271-284, 316-343); `sections_k37test.txt`; `FLASH_MANIFEST.txt` (rollback hashes, expected `ro.boot.dtb_idx=7`, `dtbo_idx=0`, cmdline).
- `agents_out/r3_44_boottest_image.md` §1 (kernel/ramdisk/dtb shas, 322-B cmdline).
- `agents_out/_r3_phone/juniper_config.txt` lines 4571-4573, 5260-5266, 5400-5402, 5836-5838 (stock config).
- `agents_out/r3_37_juniper_defconfig_draft.txt` lines 5245-5252, 5386-5388; `agents_out/r3_37_juniper_defconfig_build.md` §2 (PSTORE_LAST_KMSG default y).
- `agents_out/r3_19_kernel_config.md` TL;DR + §1.2 (PSTORE deltas; PSTORE_LAST_KMSG ginkgo-only).
- `agents_out/_r3_61/resolved.config`, `_r3_79/resolved.config`, `_r3_100/resolved.config`, `_r3_103/resolved.config` lines 5255-5262 (pstore symbols; identical).
- `agents_out/r3_79_combined_kernel_build.md` (R3-79 Image.gz `aaaa56b1…`, same config).
- `agents_out/_r3_twrpaudit/ramdisk/init.rc:148` (TWRP `on fs: mount pstore pstore /sys/fs/pstore`).
- `agents_out/_r3_b8/b8_tree/system/system/etc/init/hw/init.rc:118,372-381` (Android `on init` pstore mount/chown/chmod).
- `device_tree_juniper/BoardConfig.mk:95-97` (TWRP kernel = stock prebuilt Image.gz), `device_tree_juniper/prebuilt/Image.gz` sha256 `d5c73d25…` = `root/firmware/boot_kernel.bin` = `agents_out/_keycheck/boot_kernel.bin`.
- `root/dump/vmlinux.elf` symbols via `agents_out/_r3_drvmatrix/vmlinux_a5.nm` (`ramoops_probe`, `ramoops_init_przs`, `ramoops_console_write_buf`, `persistent_ram_save_old`, `persistent_ram_new`, `pstore_*`; no `last_kmsg`).
- `debug_state.md` lines 37, 164, 166 (k37 failure, stuck state), line 79 (TWRP live).
- Field facts from coordinator (2026-12-21 ~16:15-16:35): TWRP shows `console-ramoops-0` + `pmsg-ramoops-0` after any boot; Android empties `/sys/fs/pstore`; k37 record lost; R3-103 (boot `5268e251…`, vbmeta `57eb253c…`) flashed, 180 s no adb/USB; TWRP capture to `/data/local/tmp/pstore_cap`.
- `agents_out/_r3_103/Image.gz` sha256 `94e9d8df…`; `_r3_103/resolved.config`.

Kernel source (WSL `/root/k35/src`, ginkgo-q-oss 4.14.117, read-only) and k37 build (`/root/k37/out`):
- `fs/pstore/Kconfig` (PSTORE, PSTORE_ZLIB_COMPRESS, PSTORE_CONSOLE, PSTORE_PMSG, PSTORE_FTRACE, PSTORE_RAM selects REED_SOLOMON, PSTORE_LAST_KMSG default y; **no PSTORE_ECC**).
- `fs/pstore/ram.c`: `RAMOOPS_KERNMSG_HDR "===="` (40), `ramoops_get_next_prz` (142-166), `ramoops_pstore_read` (238-330), `ramoops_write_kmsg_hdr` (362-376), `ramoops_pstore_write` (378-440), `ramoops_pstore_erase` (463-498), `ramoops_parse_dt` (669-711), `ramoops_probe` (714-860, dump_mem_sz/zones, `attached 0x%lx@0x%llx, ecc: %d/%d`), `ramoops_init_przs` (533-607), `ramoops_init_prz` (609-640: `persistent_ram_zap`), dt_match `"ramoops"` (888-891), `ramoops_register_dummy` (905-940), `postcore_initcall(ramoops_init)` (944).
- `fs/pstore/ram_core.c`: `persistent_ram_save_old` (283-304), `persistent_ram_write` (306-336), `persistent_ram_zap` (384-391), `persistent_ram_post_init` (479-517), `persistent_ram_init_ecc` (188-225, block_size default 128).
- `fs/pstore/platform.c`: `pstore_console_write` (598-621), `pstore_console` flags `CON_PRINTBUFFER|CON_ENABLED|CON_ANYTIME` (623-630), `pstore_register` (678-753), `pstore_dump` (494-575, zlib compression → `record.compressed`), `pstore_dump` reason gating.
- `fs/pstore/inode.c`: `PSTORE_LAST_KMSG` (40, 301-315, 425-431, 517-538), `pstore_unlink` (190-203), `pstore_mkfile` filename formats (352-378), `init_pstore_fs` (517-538).
- `kernel/panic.c`: panic() flow (206-285: notifiers → `kmsg_dump(KMSG_DUMP_PANIC)` → `Rebooting in %d seconds..` → `emergency_restart()`), `oops=panic` early_param (634-642), `oops_exit` kmsg_dump (517-522).
- `kernel/printk/printk.c:2696-2712` (register_console `CON_PRINTBUFFER` → `console_seq = syslog_seq`).
- `drivers/of/platform.c:502-525` (`arch_initcall_sync(of_platform_default_populate_init)`).
- `drivers/soc/qcom/watchdog_v2.c`: `panic_wdog_handler` (195-211), `msm_trigger_wdog_bite` (507-524), `wdog_bark_handler` (526-543), DT parse `qcom,bark-time`/`pet-time`/`ipi-ping` (835-858).
- `drivers/power/reset/msm-poweroff.c:409-423` (`WDOG_BITE_ON_PANIC && in_panic → msm_trigger_wdog_bite()`), `include/soc/qcom/watchdog.h:17-23`.
- `arch/arm64/kernel/traps.c:244` (`if (panic_on_oops) panic(...)`).
- `arch/arm64/boot/dts/qcom/trinket.dtsi:600-609` (ginkgo's own ramoops@61600000 — not flashed).
- `/root/k37/out/.config` (pstore/panic/watchdog symbols, §3); `/root/k37/out/arch/arm64/boot/Image.gz` sha256 `a06c4fff…`, banner `clang version 12.0.5`.

