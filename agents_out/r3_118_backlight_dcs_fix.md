# R3-118 kernel boot test (backlight DCS fix) - FAILED, rolled back 2026-12-24

## What was flashed

- Pair built in `agents_out/_r3_boottest/out_r3_118/`:
  - `boot_r3_118.img` 12,460,032 B (`11,100,368` kernel + ramdisk/AVB), sha256 `b73b4e14e5af8c841543ddbea0c4537aac72ea3ae81b8886230e6e70195f89b6`
  - `vbmeta_r3_118.img` 65,536 B, sha256 `066c5b629fe651d97b969278afcdb2ff9ac848fc5a8521f674439f42594152b9`
  - expected `ro.boot.vbmeta.digest` = `1386268a17328e8cb4b74b47af9fbb1a095a04ca051ce7cc209afe0d92d4e75b`
- Kernel: `/root/r3_118/src` = `/root/r3_108/src` (ginkgo 4.14.117 + R3-103 + KernelSU + vsm) + backlight fix `agents_out/_r3_118/backlight_dcs_fix.patch` (`Image.gz` 11,100,368 B sha256 `2d291c560211e26f3a4bd8ea05a80586628966ab833d0037d2c9248cda6f9c89`).
- Flashed from TWRP `1387a80d0013`: boot prefix readback `b73b4e14...`, vbmeta `066c5b62...`, misc first 4096 B zeroed, `adb reboot`.

## Result on device (user report + TWRP evidence)

- Phone did not reach Android: it shut down during boot and showed the off-mode battery-overheat warning (Vietnamese + English: battery temperature too high, charging temporarily stopped). No charge percentage was shown.
- TWRP still worked when entered with keys (`powerkey` bootreason). TWRP cmdline proved R3-118 was the accepted boot: `androidboot.vbmeta.digest=1386268a...`, `androidboot.vbmeta.size=9024`, `verifiedbootstate=green`, `serialno=1387a80d0013`.
- Battery in TWRP: `95%`, `STATUS=Charging`, `TEMP=30.9 C` (bms 31.0 C), `HEALTH=Good`; TWRP UI showed `37 C` - i.e. no physical overheating by the time of TWRP.
- `boot` prefix hash on device before rollback = `b73b4e14...` (R3-118 intact); whole-partition hash differs only because bytes after the image remain from earlier images - always hash `count=<image_size/4096>`.

## Logs / why it failed

- `/sys/fs/pstore` was **empty** in TWRP after the failed R3-118 boot (`ls -la /sys/fs/pstore/` = 0 files); ramoops parameters readable (`mem_address=0x62100000`, `console_size=524288`, `pmsg_size=131072`, `record_size=131072`) but no records survived. `/proc/last_kmsg` absent.
- Pulled `/cache/recovery/last_kmsg{,.1,.2,.3}` to `agents_out/_r3_phone/r3_118_pstore/` are stale TWRP/stock 2020 logs (Dec 8 2020 `vsm-build-svr09-pp` and Nov 2 2020 `VSM-BUILD-SVR25`, battery profile K89441, healthd 24% / 35.4 C charging) - **not** from R3-118. `last_log`/`last_log.gz` are TWRP's own.
- Conclusion: R3-118 passed the R3-103 `lm3697_brightness_set` NULL crash (no pstore panic record and boot got far enough to power off), but the boot ends in a shutdown/charging fault whose root cause is **not captured**. Working hypothesis (unverified): charger/battery-thermal misconfiguration from the ginkgo base vs juniper DTS/config leaves a bogus battery-temperature state visible to the bootloader charger UI (or a kernel thermal shutdown), and the absence of pstore is consistent with an orderly shutdown rather than a panic.
- Next test needs a log channel before flashing: keep charger unplugged, have TWRP pstore watcher ready, and pre-stage an instrumented build (e.g. ramoops/console always-on, charger/thermal prints) or check ginkgo vs juniper charger/thermal DTS + defconfig (`qpnp-smb5` / `pmi632` battery temp ADC channel, `thermal` shutdown) first.

## Rollback (2026-12-24 ~23:48 local; verified)

From TWRP via adb:

```
dd if=/data/local/tmp/boot_new.img of=/dev/block/by-name/boot bs=4096        # 3113 blocks
dd if=/data/local/tmp/vbmeta_new.img of=/dev/block/by-name/vbmeta bs=4096   # 16 blocks
dd if=/dev/zero of=/dev/block/by-name/misc bs=4096 count=1
sync
```

- Readback: boot prefix `8c5962951651d35fc481d9c521f4337d9d23aded2bf2e1e90d7b706d5371358d`, vbmeta `d4f0e03a6421c8af460e0379df4c0a71c65d9bcb8ec2532b3ef914f9d9d19731`, misc first 4096 B all zero; recovery still TWRP `ed3580d5e4b5779f0e0fe4b0e13457950f5a63fead98b587e5eff873eab4ef07`.
- `adb reboot` -> Android up inside ~130 s poll: `BKG00129482 device product:juniper_rus model:Joy_4 device:juniper`, boot_id `611156b6-2adc-40db-b048-c7f7892d64ae`, `ro.boot.verifiedbootstate=green`, `ro.boot.vbmeta.digest=31487b68ca6843ef9a295ae21ac17527f88ab6ddf3bba1d26e2290c95c452580`, `ro.boot.vbmeta.size=9024`, `ro.boot.flash.locked=1`, fingerprint `vsmart/juniper_rus/juniper:10/QKQ1.200603.001/V441E_RUS_U_A5_201208:user/release-keys`. Thermal zones normal (pmi632-tz 37 C, skin-therm 34.9 C, cpu 50-54 C). Temporary root daemon not running after reboot (v4 needs re-run).
- User confirmed: "Он заработал".
- Phone is back on the known-good custom boot (`boot_new` + `vbmeta_new`, AVB testkey bypass + BLKROSET wrapper, TWRP intact).
