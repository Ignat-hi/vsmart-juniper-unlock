# R3-93 — Vsmart/Wingtech `vsm` sysfs stub driver for ginkgo-q-oss 4.14.117

**Agent:** R3-93 (replacement for R3-62, which was stalled on context overflow without writing a report).
**Scope:** host-only (no adb/phone), no commit/push. Target: inventory stock `/sys/class/vsm/*` ABI →
minimal ginkgo driver `drivers/misc/vsm_oeminfo.c` → compile object + full Image → ABI gate → export.

**Status:** DONE — stock ABI inventoried, driver written, object + full `Image.gz` built (rc=0), ABI gate passed (no regression), artifacts exported, `out/` deleted. Full evidence: `agents_out/_r3_93/evidence_wsl.txt` (218 lines).

---

## 1. Inventory — stock userspace references to `/sys/class/vsm/*` (and similar Wingtech/Vsmart custom nodes)

Sources scanned (all read-only; WSL Debian root):
- Stock A5 OPN images `/root/stock/{vendor,system,product,csc}.img` (mounted ro at `/mnt/sv,/mnt/ss,/mnt/sp,/mnt/sc`) —
  `V441A_OPN_U_A5_201208` (Android 10). `grep -rla "class/vsm"` over all four images → 5 files.
- Text tree `E:\wsl\stock\tree` + `device_tree_extracted/` (phone RUS capture).
- Stock vmlinux with symbols: `/root/r3_62/rev/vmlinux_a5.elf` (= `root/firmware/vmlinux_a5.elf`,
  sha256 `db9623d0f9d3e9be141131762e8709135301466019e9cf0c3bea778adce37903`, OPN A5 kernel 4.14.117-perf+,
  build `vsmart@VSM-BUILD-SVR23` 2020-10-21) — symbols + `.rela.dyn` + disassembly.
- RUS A5 kernel raw Image `root/firmware/boot_kernel.raw` (`vsm-build-svr09-pp`, 2020-12-08) — string cross-check.
- Phone capture `device_tree_extracted/` (RUS): `fstab/init_hw/init.target.rc`, `props/getprop_root.txt`,
  `partitions/proc_cmdline.txt`, `root/device/oeminfo.bin`.

### 1.1 Userspace consumers found

| Node / path | Consumer (evidence) | What stock kernel provides behind it |
|---|---|---|
| `/sys/class/vsm/oeminfo/buyer_code` | `vendor/etc/init/hw/init.target.rc` L171-172 (`chown system system`, `chmod 0664`); `system/bin/init` strings: `Failed to read buyer code file '/sys/class/vsm/oeminfo/buyer_code'`, `/sys/class/vsm/oeminfo/buyer_code`, `Value of buyer code is empty`, `ro.boot.buyercode`; SELinux `vendor_sepolicy.cil` L99 `genfscon sysfs /devices/virtual/vsm/oeminfo/buyer_code u:object_r:oeminfo_sysfs`; `vendor_file_contexts` L483 `/sys/devices/virtual/vsm/oeminfo(/.*)? oeminfo_sysfs` | `vsm_devinfo` platform driver (`vsm,oem-devinfo`): device `oeminfo` (class `vsm`), attr `buyer_code` **0644**, rw; value = 3 chars at offset 21 of the 31-byte oeminfo partition header; bootloader cmdline `androidboot.buyercode=RUS` via `__setup("androidboot.buyercode=", get_buyer_code_bl)` |
| `/sys/class/vsm/oeminfo/sku` | not referenced by found userspace text/bins (kernel ABI still part of the same group; factory/AT tools use it) | attr `sku` **0644**, rw; 6 chars at offset 8 of the 31-byte oeminfo partition header; store writes the 31-byte header back to the partition |
| `/sys/class/vsm/tsp/doubletap_enable` | `system/framework/services.jar` (string `/sys/class/vsm/tsp/doubletap_enable`); `init.target.rc` L159-160 (`chown system system`, `chmod 0660`); SELinux `vendor_file_contexts` L369 `/sys/devices/virtual/vsm/tsp(/.*) vsm_tsp_sysfs` | stock `synaptics_tcm` driver `vsm_sysfs_init()`: device `tsp` (class `vsm`), attr `doubletap_enable` **0660**, rw; show `"Gesture Mode:%s\n"` with `On`/`Off`; store accepts `1`/`on` and `0`/`off` |
| `/sys/class/vsm/tsp/get_fw_ver_ic`, `get_fw_ver_bin`, `get_ic_name`, `get_ic_vendor` | `system/priv-app/VinSupportTool/VinSupportTool.apk` (strings `/sys/class/vsm/tsp/get_fw_ver_bin`, `get_fw_ver_ic`, `get_ic_name`, `get_ic_vendor`); `init.target.rc` L161-164 (`chown system system`) | stock `vsm_tsp_attr_group`: 4 read-only attrs mode **0440**, show = `"%02x\n"` fw versions / `"IC:td4320\n"` / `"synaptics_tcm\n"` |
| `/sys/class/vsm/tsp/power_mode`, `/sys/class/vsm/lcm/doze`, `/sys/class/vsm/lcm/display/hbm`, `/sys/class/vsm/lcm/panel_info` | `services.jar` (`tsp/power_mode`, `lcm/doze`), `VinSupportTool.apk` (`lcm/panel_info`), `VinStorageManager.apk` (`lcm/display/hbm`) | **Not provided by stock kernel** — no symbols, no `dev_attr_*`, no strings (checked OPN `vmlinux_a5.elf` and RUS `boot_kernel.raw`), stock SELinux has no `vsm_lcm`/`power_mode` label. Userspace probes optional nodes; stock has them absent. Deliberately not invented by the stub. |
| `/sys/class/vsm` (class dir, `/sys/devices/virtual/vsm/*`) | class symlinks used by all of the above; SELinux paths under `/sys/devices/virtual/vsm/` | `vsm_class_create` (`arch_initcall_sync`): `__class_create(NULL, "vsm", &key)` → class name `"vsm"`, devices created via `device_create(class, NULL, id, dev, name)` → `/sys/devices/virtual/vsm/<name>` |
| `/dev/block/platform/soc/4804000.ufshc/by-name/oeminfo` | `vendor/ueventd.rc` L341 (`0660 system system`) | ginkgo UFS node name (stock juniper used `1d84000.ufshc`); the driver's default DT path is `/dev/block/platform/soc/1d84000.ufshc/by-name/oeminfo`, property `vsm,oeminfo-path` overrides it |
| **Exported kernel symbols** `vsm_device_create`, `vsm_device_find`, `vsm_device_destroy` | `root/dump/Module.symvers.juniper` (`EXPORT_SYMBOL`, CRCs `0x8c3d2c26`, `0x12872df6`, `0xe1d33643`); 39 stock vendor `.ko` in `/mnt/sv/lib/modules` do **not** reference them | stock `vsm_class.c` exports these three (class lookup/create/destroy); no stock module imports them, kept for ABI parity |

RUS phone capture confirms runtime state: `ro.boot.buyercode=RUS`, cmdline contains
`androidboot.buyercode=RUS`, `root/device/oeminfo.bin` (1 MiB) has `RUS` at byte offset 21 and zeros elsewhere
(sku bytes 8..13 are zero on this device).

### 1.2 Stock kernel config / symbols

- Stock kernel config (`agents_out/_r3_phone/juniper_config.txt`, `/proc/config.gz` from phone):
  `CONFIG_SYSFS_VSM_CLASS=y` (L1528), `CONFIG_VSM_OEMINFO=y` (L5105).
- Stock `vmlinux_a5.elf` symbols (nm): `vsm_device_create`, `vsm_device_find`, `vsm_device_destroy` (T, exported),
  `vsm_class_create` (`__initcall_vsm_class_create3s` = arch_initcall_sync), `vsm_devinfo_probe`,
  `vsm_devinfo_sku_show/store`, `vsm_devinfo_buyer_code_show/store`, `oem_partition_operation`,
  `get_buyer_code_bl` (`__setup_get_buyer_code_bl`), `vsm_devinfo_init` (`__initcall_vsm_devinfo_init6`),
  `vsm_devinfo_driver` (name `vsm_devinfo`), `vsm_devinfo_of_match` (`vsm,oem-devinfo`),
  `oem_devinfo_attr_group` → `oem_devinfo_attributes` (`dev_attr_sku`, `dev_attr_buyer_code`),
  and in the touch driver: `vsm_sysfs_init/remove`, `vsm_gesture_show/store`, `get_fw_ver_ic_show`,
  `get_fw_ver_bin_show`, `get_ic_name_show`, `get_ic_vendor_show`, `vsm_tsp_attr_group` → `vsm_tsp_attrs`.
- Reverse-engineering artifacts saved in `agents_out/_r3_93/`: `stock_vsm_class.dis`, `stock_vsm_devinfo.dis`,
  `stock_vsm_structs.txt`, `dump_stock_vsm.py`, `rev_ref_d_syna_vsm.txt` (R3-62's touch decompile).

### 1.3 Exact stock behaviour decoded from disassembly

- **Class**: `vsm_class_create()` → `class_create(NULL /*owner*/, "vsm")`, stores pointer; `arch_initcall_sync`.
- **Device API** (exported):
  - `struct device *vsm_device_create(struct device *dev, const char *name)`:
    `atomic_inc(&vsm_dev_t)` → `device_create(vsm_class, NULL, id, dev /*drvdata*/, name)`; returns device/ERR_PTR.
  - `struct device *vsm_device_find(const char *name)`: `class_find_device(vsm_class, NULL, name, match_name)`
    with `match_name()` = `sysfs_streq(dev_name(dev), name)`.
  - `void vsm_device_destroy(int id)`: `device_destroy(vsm_class, id)`.
- **oeminfo**: platform driver `vsm_devinfo`, `of_match = "vsm,oem-devinfo"`, probe reads DT string
  property `vsm,oeminfo-path` (fallback `/dev/block/platform/soc/1d84000.ufshc/by-name/oeminfo`), calls
  `vsm_device_create(&pdev->dev, "oeminfo")` and `sysfs_create_group(&dev->kobj, &oem_devinfo_attr_group)`.
  Workqueue reads/writes 31 bytes at offset 0 of the partition (`filp_open` + `vfs_llseek/read/write`):
  - `sku`: buffer `hdr+8`, 6 bytes (`strncpy(..., buf, 6)` on store, whole 31-byte header written back).
  - `buyer_code`: buffer `hdr+21` (data+0x15), 3 bytes (`strncpy(..., buf, 3)`).
  - `show` returns `snprintf(buf, 4096, "%s", value)`.
  - `get_buyer_code_bl(char *str)` (`__setup("androidboot.buyercode=")`): `strncpy(buf, str, 3)`, prints
    `devinfo:get_buyer_code_bl() buyer_code: %s`.
  - probe sets a "first show" flag: first `buyer_code` read after probe returns the cmdline-populated buffer
    without touching the partition (and clears the flag); later reads go to the partition.
- **tsp** (stock `synaptics_tcm`): `vsm_sysfs_init()` → `vsm_device_create(dev, "tsp")` →
  `sysfs_create_group(&vsm_dev->kobj, &vsm_tsp_attr_group)`; attrs from `.rela.dyn`-resolved structs:
  - `doubletap_enable` mode **0660**, show `vsm_gesture_show` (`snprintf(buf, 4096, "Gesture Mode:%s\n",
    mode ? "On" : "Off")`), store `vsm_gesture_store` (`buf[0]=='1'` or `strncmp(buf,"on",2)==0` → on;
    `'0'` or `strncmp(buf,"off",3)==0` → off).
  - `get_fw_ver_ic` **0440** (`scnprintf(buf, 4096, "%02x\n", info->fw_ver_ic)`), `get_fw_ver_bin` **0440**
    (`%02x\n`, info->fw_ver_bin), `get_ic_name` **0440** (`"IC:td4320\n"`), `get_ic_vendor` **0440**
    (`"synaptics_tcm\n"`).
- Stock attr C-level permissions: `sku` 0644, `buyer_code` 0644; `doubletap_enable` 0660; the 4 TSP
  read-only attrs 0440. `init.target.rc` then chowns `system:system` and chmods `buyer_code` to 0664 /
  `doubletap_enable` to 0660.

---

## 2. Driver implementation (ginkgo tree)

- New file `drivers/misc/vsm_oeminfo.c` (copy in `agents_out/_r3_93/vsm_oeminfo.c`).
- Kconfig (`drivers/misc/Kconfig`, appended):
  - `config SYSFS_VSM_CLASS` (bool, default n) — class `vsm` + exported `vsm_device_create/find/destroy`
    (`arch_initcall_sync`), same symbol names as stock.
  - `config VSM_OEMINFO` (bool, depends on SYSFS_VSM_CLASS, default n) — creates `oeminfo` (`sku`,
    `buyer_code`) and `tsp` (`doubletap_enable`, `get_fw_ver_ic`, `get_fw_ver_bin`, `get_ic_name`,
    `get_ic_vendor`) devices in `device_initcall`.
- Makefile: `obj-$(CONFIG_SYSFS_VSM_CLASS) += vsm_oeminfo.o` (whole file guarded internally by
  `#ifdef CONFIG_VSM_OEMINFO` for the device part).
- Defconfig fragment `agents_out/_r3_93/juniper_vsm_fragment.config`:
  `CONFIG_SYSFS_VSM_CLASS=y`, `CONFIG_VSM_OEMINFO=y` (same option names as stock config).

Behaviour:
- `buyer_code`: `__setup("androidboot.buyercode=", vsm_buyer_code_setup)` (same as stock); fallback reads
  bytes 21..23 of the oeminfo partition header if a partition node exists; built-in default `"RUS"` so stock
  init always gets a valid buyer code even on ginkgo where the bootloader has no `androidboot.buyercode`.
- `sku`: read from bytes 8..13 of the partition header (empty on current phone data, as stock), rw.
- Partition paths tried (first openable): `/dev/block/by-name/oeminfo`,
  `/dev/block/bootdevice/by-name/oeminfo`, `/dev/block/platform/soc/4804000.ufshc/by-name/oeminfo` (ginkgo UFS),
  `/dev/block/platform/soc/1d84000.ufshc/by-name/oeminfo` (stock juniper). Missing partition → RAM-only state,
  stores still succeed; writes go to the 31-byte header only when the header was successfully read.
- `tsp` attrs reproduce stock strings/modes: `Gesture Mode:On|Off\n`, `on/off/1/0` store,
  `%02x\n` (default value 0), `IC:td4320\n`, `synaptics_tcm\n`.
- Not implemented (absent from stock kernels): `vsm/tsp/power_mode`, `vsm/lcm/{doze,panel_info,display/hbm}`.

---

## 3. Build / ABI gate evidence

Build on a hardlink copy `/root/r3_93/src` of `/root/r3_79/src` (touch+NFC base, 24 R3-79 changes) with
its own `.git`; env `/root/r3_93/env_clang12_android.sh` (copied from R3-79, paths rewritten),
script `/root/r3_93/build.sh`, defconfig `/root/r3_93/juniper_defconfig` = R3-79 defconfig + fragment.
`/root/r3_79` verified untouched afterwards (24 changed files; `keep/Image.gz aaaa56b1…`, `Module.symvers 760391ff…`, `System.map 61b77eac…` unchanged).

| Step | Result |
|---|---|
| `olddefconfig` | rc=0, `olddefconfig.log` 894 B; `CONFIG_SYSFS_VSM_CLASS=y`, `CONFIG_VSM_OEMINFO=y` in resolved config |
| Object build (`drivers/misc/vsm_oeminfo.o`) | rc=0; 165,744 B, sha256 `e04c565824960a4b71562fda9db4e306b5f78ba455454b29ebad808bfd8046d7`; `obj_build.log` 99 lines, 0 vsm lines (no warnings) |
| Full build | rc=0; start `2026-12-21T09:39:30Z`, end `09:43:10Z` (220 s); `build.log` 310 lines, errors=0, warnings=26, dtc_warn=174; 0 mentions of `vsm_oeminfo` in `build.log` (no warnings from driver) |
| `Image.gz` | 11,036,469 B, sha256 `b09366d304084db597138db70632b75ccee7a93088cd0ca0c4fced72483f477f`; `gzip -t` OK; `zcat` = `Image` 30,843,392 B sha256 `5fd4366f9bca891b3a5779a35f4e38cee1d64f38c5106a4dbb00d4a4eaf29700`; file: `Linux kernel ARM64 boot executable Image, little-endian, 4K pages`; banner `Linux version 4.14.117-perf+ (root@DESKTOP-3S2KROU) (Android (7284624, based on r416183b) clang version 12.0.5 …) #1 SMP PREEMPT Mon Dec 21 14:42:53 +05 2026`; `kernelrelease=4.14.117-perf+` |
| `System.map` | 4,771,941 B, sha256 `807041c81c53c4b728ae247203c90bb83b651c110cb8517135c7916d562df027`; all driver symbols present (`vsm_device_create/find/destroy` T at `0xffffff8008801e28/1ea0/1f08`, `vsm_class_create` init, `__setup_vsm_buyer_code_setup`, `__initcall_vsm_class_create3s`, `__initcall_vsm_stub_init6`, 7 `dev_attr_vsm_*`, 2 attr groups) |
| `Module.symvers` | 632,289 B, 11,488 lines, sha256 `3ee5873c14b94e31f1b5f5bc05aae2365bcefd6c03ae39912cb16a2d081810ed`; `0x28758ded module_layout vmlinux EXPORT_SYMBOL` |
| Patch | `vsm_oeminfo.patch` 16,421 B, 538 lines, sha256 `64b12b58a07a0fe869c0fd0e7117348cea24acee1e0061525be935127b9ab854`; 3 files, +514/−1; `git apply --reverse --check` on built tree OK; `git apply --check` on R3-79 base tree OK |

ABI gate (`python -I -X utf8 agents_out/_r3_modabi/compare_symvers.py …/Module.symvers`, full output `symvers_gate.txt`):
- stock symbols 11459, new 11488, common 11433, match 10560, mismatch 873; only_in_stock 26, only_in_new 55
- **`module_layout`: stock `0x28758ded`, new `0x28758ded` → MATCH**
- **critical (938 symbols imported by stock vendor modules): match=905 mismatch=33 missing=0 — identical to R3-79 (no regression)**
- delta vs R3-79: +3 new exports `vsm_device_create` `0x64fb824a`, `vsm_device_destroy` `0xb9214283`, `vsm_device_find` `0x9664fa53`; common mismatch 870→873, only_in_stock 29→26, only_in_new 55 (unchanged). The 3 CRCs differ from stock (`0x8c3d2c26`, `0xe1d33643`, `0x12872df6`) because ginkgo's struct/API layout differs — no stock vendor `.ko` imports any of them (checked all 39 in `/mnt/sv/lib/modules`), so this is harmless; stock/compat modules loading against the stock CRCs would need the stock kernel, not ours.

Checks inside the built `Image`: strings present (`Gesture Mode:%s` ×1, `IC:td4320` ×1, `synaptics_tcm` ×6, `buyer_code` ×5, `doubletap_enable`, `get_fw_ver_ic`, `get_fw_ver_bin`, `get_ic_name`, `get_ic_vendor`, `androidboot.buyercode=`, `vsm class created`, `devinfo:get_buyer_code_bl()` each ×1); `vsm,oem-devinfo` ×0 as expected (stub creates devices from initcall, ginkgo has no DT node). Raw 0x18-byte `device_attribute` dumps in the Image confirm modes: `sku` 0x1a4=0644, `buyer_code` 0x1a4=0644, `doubletap_enable` 0x1b0=0660, 4 TSP read-only attrs 0x120=0440 — match stock. After export `/root/r3_93/out` was deleted (kept `keep/`, `logs/`, `src/`, patch; WSL `/` 859 GB free).

---

## 4. Files & hashes

All under `agents_out/_r3_93/` (checksum manifest: `sha256sums.txt`, verified `sha256sum -c` → all OK):

| File | Size | sha256 |
|---|---|---|
| `vsm_oeminfo.c` (= `vsm_oeminfo.c.tree`, == file in built tree) | 14,265 B | `1b47dd2413e5c8c15b8653791a4152b4d87f4cfdba1adf007a3b95ccc5a1bd2b` |
| `vsm_oeminfo.patch` (Kconfig + Makefile + driver) | 16,421 B | `64b12b58a07a0fe869c0fd0e7117348cea24acee1e0061525be935127b9ab854` |
| `juniper_vsm_fragment.config` | 46 B | `ff09551e58aa126bbe69ac1b2b2b2db54c504f15e67dd2fa5233028f09b24b63` |
| `juniper_defconfig` (full, R3-79 base + fragment) | 156,212 B | `065137ab08fb84ac121eb3a6cc90ef20da08ab421b02de946fa07a363fc88b01` |
| `resolved.config` (final `.config` of build) | 156,118 B | `12687f449354cb0662928c5f9ccad31f4c86d8cd986a4ad81340518ccfaec9ac` |
| `kernel.release` | 15 B | `6b82964d04846beb03f3c407d4d48f54bb904a0ed37bf0d3da1b9ebc0c9ef957` |
| `Image.gz` | 11,036,469 B | `b09366d304084db597138db70632b75ccee7a93088cd0ca0c4fced72483f477f` |
| `System.map` | 4,771,941 B | `807041c81c53c4b728ae247203c90bb83b651c110cb8517135c7916d562df027` |
| `Module.symvers` | 632,289 B | `3ee5873c14b94e31f1b5f5bc05aae2365bcefd6c03ae39912cb16a2d081810ed` |
| `evidence_wsl.txt` | 11,156 B | `129937a8949e9597c93a5b38bdfe804dbedeb036a28d7911f2517da1e550436d` |
| `symvers_gate.txt` | 2,541 B | `3bba5d1fc8377023b4492529f9bb598c421e8edb3b3b02f9406262592418b786` |
| `build.log` / `obj_build.log` / `olddefconfig.log` | 46,102 / 6,742 / 894 B | `8fcef603…` / `5b53c1df…` / `ad47a8f9…` (full in `sha256sums.txt`) |
| `build.start`, `build.end`, `build.rc`, `build.sh`, `env_clang12_android.sh`, `collect_evidence.sh` | small | — |
| Stock-RE artifacts: `stock_vsm_class.dis`, `stock_vsm_devinfo.dis`, `stock_vsm_structs.txt`, `dump_stock_vsm.py`, `reloc_dump.py`, `xref.py`, `rev_ref_d_syna_vsm.txt` | — | — |

WSL side: `/root/r3_93/{src,keep,logs,vsm_oeminfo.patch,juniper_defconfig,build.sh,env_clang12_android.sh}`; `/root/r3_93/out` removed; `/root/r3_79` untouched. No commit/push performed.
