# R3-70 — juniper stock WLAN/BT MAC provisioning + crDroid-16 device tree / vendor / kernel needs

Date 2026-12-21 · host-only (no adb, no phone) · workspace `C:\Users\Ignat\Downloads\Experiment\vsmart` · **Status: FINAL**

Evidence base: stock A5 `vendor.img`/`system.img` text tree (`E:\wsl\stock\tree\...`, WSL `/mnt/e/wsl/stock/tree/`), stock boot-ramdisk init (`device_tree_extracted/fstab/init_hw/`), stock root getprop dump (`device_tree_extracted/props/getprop_root.txt`), persist backup (`refs/backup/persist.img.gz` → WSL `/root/r3_48/persist.img` + `/root/r3_48/persist_root`), stock `qca_cld3_wlan.ko`, `android.hardware.bluetooth@1.0-impl-qti.so`, `libbtnv.so`, `cnss-daemon` (WSL `/root/r3_48/v/`, `/root/r3_70/x/`, disassembly `/root/r3_48/*.dis`, `/root/r3_70/cnss-daemon.dis`), R3-14 (`agents_out/r3_14_wifi_bt.md`), R3-05 blob list, R3-19 kernel config, LOS 23.2 sm6125-common snapshot (`agents_out/_r3_wifi/los/`), and the in-progress crDroid-16 tree skeleton (`device_tree_crdroid16/`, state of 15:26 today).

Note: `qca_cld3_wlan.ko` is a relocatable module — addresses below are objdump section-relative (`.text` vaddr 0), string offsets are within `.rodata.str1.1`.

---

## TL;DR (answers to the 4 questions)

1. **Where the MACs come from on stock** — not persist, not androidboot props: **both MACs are factory-provisioned in modem NV and read over QMI DMS message `0x5c` ("Get MAC Address")**:
   - **WLAN**: `cnss-daemon` (`/vendor/bin/cnss-daemon -n -l`; stock `init.qcom.rc:747`; stock getprop `[init.svc.cnss-daemon]: [running]`) sends DMS `0x5c` with 4-byte selector **0**, gets the 6-byte MAC (valid flag + len==6 checks), then pushes it to the WLAN firmware over QMI WLFW ("Sending MAC address to FW" → `wlfw_send_mac_addr_req`).
   - **BT**: stock `android.hardware.bluetooth@1.0-impl-qti.so` (`BluetoothAddress::GetLocalAddress`) tries `/mnt/vendor/persist/bluetooth/.bt_nv.bin` (libbtnv) → `ro.vendor.bt.bdaddr_path` file → `ro.vendor.bt.boot.macaddr` prop — **none exist on juniper** → then, because `persist.vendor.bluetooth.modem_nv_support=true` (stock `system/system/build.prop:138`), calls DMS `0x5c` with selector **1**, gets BD_ADDR, writes `persist.vendor.service.bdroid.bdaddr`, sends HCI_WRITE_BD_ADDRESS; else prop fallback → random.
   - **Persist backup of this phone has NO `wlan_mac.bin`, NO `WCNSS_qcom_wlan_nv.bin`, NO `bluetooth/.bt_nv.bin`**; `/persist` is not mounted on stock (only `/mnt/vendor/persist`; no symlink), so stock init lines that use `/persist/...` are dead leftovers. No `androidboot.macaddr`/qemu prop exists; stock vmlinux has **no callers** of `cnss_utils_set_wlan_mac_address`; the `/vendor/firmware/wlan/qca_cld/wlan_mac.bin → /mnt/vendor/persist/wlan_mac.bin` symlink **dangles**.
   - Host driver `hdd_initialize_mac_address` (inlined in `hdd_wlan_startup`): `cnss_utils_get_wlan_mac_address()` (0 MACs → "No mac configured from platform driver") → `hdd_update_mac_config` `request_firmware("wlan/qca_cld/wlan_mac.bin")` (text file; missing → error) → logs **"using default MAC address"**: if the driver's MAC slot is non-zero use it; else derive **`00:0a:f5:<serial[23:16]>:<serial[15:8]>:<serial[7:0]>`** from `pld_socinfo_get_serial_number()`; if serial read fails → **random locally-administered MAC** (`cds_rand_get_bytes`, first byte 0x02). Remaining interface MACs are filled by `hdd_populate_random_mac_addr`.
2. **Chip / driver / firmware**: **WCN3990 (cherokee)** combo — WLAN via **ICNSS**, BT via **SLIMbus** `btfm_slim_wcn3990`. WLAN driver = out-of-tree signed `vendor/lib/modules/qca_cld3_wlan.ko` (12,913,158 B, vermagic `4.14.117-perf+`), config `vendor/etc/wifi/WCNSS_qcom_cfg.ini`; firmware on **modem** partition (`wlanmdsp.mbn`, 31 × `bdwlan.*`) and **bluetooth** partition (`crbtfw11/20/21.tlv`, `crnv11/20/21.bin`, `ap*`). `cnss-daemon`, `cnss_cli`, `cnss_diag` and the BT HIDL service/impl/libbtnv are stock vendor blobs (r3_05 lines listed in §3).
3. **Device tree / vendor / kernel needs**: keep the stock persist/modem/bluetooth fstab lines; inherit the sm6125-common Wi-Fi AIDL stack flags/packages; **ship stock `cnss-daemon`** (+ `wcnss_service` sepolicy from the stock prebuilt policy, already kept) and make sure the legacy `/system/vendor → /vendor` path works (stock had a symlink in the system image); BT must get **`persist.vendor.bluetooth.modem_nv_support=true`** and keep stock HIDL BT blobs/VINTF @1.0; kernel `juniper_defconfig` already has ICNSS/ICNSS_QMI/CNSS_UTILS/CNSS_GENL/WCNSS_MEM_PRE_ALLOC/CFG80211/RFKILL/BT/BTFM_SLIM/BTFM_SLIM_WCN3990/SLIMBUS/SLIMBUS_MSM_NGD/IPA3 — needs **Track A**: `CONFIG_MODULE_SIG_FORCE=n` + vermagic/CRC match for stock `qca_cld3_wlan.ko` (or Track B: LOS 4.14.357 in-tree `CONFIG_QCA_CLD_WLAN=y`).
4. **Clean crDroid install / empty `/persist`**: persist is never touched by fastboot/TWRP/OTA (stock OTA `updater-script` L82-83 writes only `NON-HLOS.bin`→modem and `BTFM.bin`→bluetooth). On a phone that came from stock, persist stays populated → nothing to do. If persist *is* erased: if still an ext4 fs it mounts and init recreates directory skeletons (loss of sensor/display/vpp/hvdcp/time/secnvm/iar_db calibration data); a blank partition would fail ext4 mount (stock fstab line has no `formattable`). **MACs are not stored there** → both still come from modem NV (modemst1/2 untouched). A data wipe loses `persist.vendor.service.bdroid.bdaddr`; BT re-reads NV when `modem_nv_support=true`. If `cnss-daemon` is absent, WLAN falls back to the `00:0a:f5:<soc-serial>` default (not the factory MAC).

---

## 1. Method

- Text sources read directly: stock fstab/init/ueventd/build.prop, stock root getprop dump, persist ext4 image (debugfs listing + string scan), the crDroid-16 tree skeleton, LOS 23.2 sm6125-common snapshot.
- Binaries: `objdump -d -r` disassembly of stock `qca_cld3_wlan.ko` (`hdd_wlan_startup`, `hdd_update_mac_config`), `android.hardware.bluetooth@1.0-impl-qti.so` (`GetLocalAddress`, `QmiDmsGetAddress`), `cnss-daemon` (stripped; DMS and WLFW paths), plus string tables (`libbtnv.so`).
- No phone access (phone stuck) → runtime MAC values are **not verified**; everything runtime is marked as unknown in §6.

## 2. Stock MAC provisioning

### 2.1 Storage map (what exists, what does not)

| store | size / fs | mount on stock | MAC-relevant content | evidence |
|---|---|---|---|---|
| `persist` | 0x2000000 (32 MiB), ext4 | `/mnt/vendor/persist` (`noatime,nosuid,nodev,barrier=1 wait`) | **no** `wlan_mac.bin`, **no** `WCNSS_qcom_wlan_nv.bin`, **no** `bluetooth/.bt_nv.bin` | stock `vendor/etc/fstab.qcom:48`; persist backup listing (§2.2) |
| `modem` | FAT16 (NON-HLOS.bin) | `/vendor/firmware_mnt` (vfat ro, `firmware_file`) | `image/wlanmdsp.mbn`, `image/bdwlan.*` (31), `verinfo/ver_info.txt` | fstab.qcom:46; R3-14 §1.4 |
| `bluetooth` | FAT16 (BTFM.bin, 765,952 B) | `/vendor/bt_firmware` (vfat ro, uid 1002 gid 3002) | `image/crbtfw11/20/21.tlv`, `crnv11/20/21.bin`, `ap*` | fstab.qcom:52; R3-14 §1.4 |
| `modemst1`, `modemst2` | 0x200000 each | (modem NV, not mounted) | **modem NV — actual holder of both MACs (QMI DMS 0x5c)**; not dumped (no phone) | fastboot getvar sizes; §2.3/§2.4 |
| boot props | — | — | no `androidboot.macaddr`-derived prop; `ro.boot.*` = 31 props only (serialno `BKG00129482`, board_id, baseband, …) | `getprop_root.txt` L411-436 |
| Android props | — | — | `persist.vendor.bluetooth.modem_nv_support=true` (stock `system/system/build.prop:138`); `vendor.qcom.bluetooth.soc=cherokee` (stock `vendor/build.prop:145`); runtime dump: `persist.vendor.service.bdroid.bdaddr=71:52:73:79:d2:00`, `wifi.interface=wlan0` | `getprop_root.txt` L327/383/919/938 |

`/persist` on stock: the persist root contains only the dirs that init creates under `/mnt/vendor/persist` (`time`, `secnvm`, `iar_db`, `audio`, `display`, `vpp`, `hvdcp_opti`, `sensors`, `rfs`, `hlos_rfs`, `coresight`, `factory`, `data`); it has **none** of the dirs that stock init creates under `/persist/...` (`bluetooth`, `drm`, `misc`, `alarm` are absent). No `/persist` symlink exists in init. Hence `mkdir /persist/bluetooth` (init.qcom.rc:150) and `chown system system /persist/WCNSS_qcom_wlan_nv.bin` (init.qcom.rc:336) fail silently on stock; they are Qualcomm-reference leftovers (along with the disabled `pronto_wlan.ko` service at init.qcom.rc:745).

### 2.2 Persist backup evidence (`persist.img`, 33,554,432 B, ext4)

- `persist_root/` = 250 entries, no hidden files: `audio coresight data display factory hlos_rfs hvdcp_opti iar_db lost+found rfs secnvm sensors time vpp`.
- No `wlan_mac.bin`, no `WCNSS_qcom_wlan_nv.bin`, no `bluetooth/` dir, no `.bt_nv.bin`.
- Whole-image byte scan: `wlan_mac` 0 hits, `WCNSS` 0, `bt_nv` 0, `MacAddress` 0.
- `data/` holds only opaque hashed files (4 hash-named dirs + `data/persist/data/fpdata`), no MAC-related names; the earlier `find -iname "*bt*"` hit `mRBTd5s…` is a random filename false positive.
- `sensors/registry/…`, `time/ats_*`, `display/` exist (populated on the phone before backup).

### 2.3 Bluetooth MAC chain (stock `android.hardware.bluetooth@1.0-impl-qti.so`)

`BluetoothAddress::GetLocalAddress` @ `0x2351c` (order established from the call graph + strings; exact branch order re-checked around `0x23590`):
1. `bt_nv_cmd(0)` via `libbtnv.so` → `/mnt/vendor/persist/bluetooth/.bt_nv.bin` (libbtnv strings: `/mnt/vendor/persist/bluetooth`, `.bt_nv.bin`, `bt_nv_init/read/write/deinit/cmd`, `bt_nv_is_random_addr`, `nvItems`). File absent on juniper.
2. file at `ro.vendor.bt.bdaddr_path` (property @ `0x1be11`, handler `0x23590`: `property_get` → `open` → `read(0x11)` → `sscanf` 6× hex → `memcmp`) — prop unset on stock.
3. `ro.vendor.bt.boot.macaddr` (string @ `0x1be2a`) — prop unset on stock.
4. `persist.vendor.bluetooth.modem_nv_support` (string @ `0x19505`) == `true` → **`QmiDmsGetAddress` @ `0x231cc`**:
   - `qmi_client_send_msg_sync(msg_id=0x5c, req=sp+8, req_len=4, resp=sp+0x10, resp_len=0x18, timeout=2000 ms)`; `mov w8,#1; str w8,[sp,#8]` @ `0x23220/0x23234` → **request selector = 1 (BT, NV_BD_ADDR_I)**.
   - Response: `result@+0` (sp+0x10), `mac_address_valid` byte @ resp+8 (sp+0x18), `mac_address_len` u32 @ resp+12 (sp+0x1c, must be == 6), 6-byte `mac_address` @ resp+16 (sp+0x20); copies to out ptr (`str w9,[x19]; strh w8,[x19,#4]`).
   - Logs "Read MODEM_NV_BD_ADDR 0x%x…" / "BD address read for NV_BD_ADDR_I: %.2x:…".
5. writes `persist.vendor.service.bdroid.bdaddr` (string @ `0x1be44`) and issues HCI_WRITE_BD_ADDRESS to the SoC.
6. fallback: parse `persist.vendor.service.bdroid.bdaddr` (`GetBdaddrFromProperty` @ `0x2ea88`) → else random BD_ADDR + `property_set`.

Stock runtime dump shows `[persist.vendor.service.bdroid.bdaddr]: [71:52:73:79:d2:00]`. **Caveat**: first octet `0x71` has the multicast bit (LSB) set and the OUI is not a Qualcomm one — this does not look like a valid factory unicast BD_ADDR; its provenance (modem NV vs random fallback) cannot be decided without the phone (§6).

### 2.4 WLAN MAC chain

#### Host driver `qca_cld3_wlan.ko` — `hdd_wlan_startup` @ `0x6b0b0` (function `hdd_initialize_mac_address` inlined)

Strings (`.rodata.str1.1` offsets) and code:

| offset | string | where |
|---|---|---|
| 0x2948e | `%s: %d: using MAC address from platform driver` | 0x6cb20 |
| 0x29579 | `%s: %d: No mac configured from platform driver` | 0x6c7ec (w23 = -EINVAL) |
| 0x294d8 | `%s: %d: using MAC address from wlan_mac.bin` | 0x6cb74 |
| 0x29504 | `%s: %d: using default MAC address` | 0x6cab0 |
| 0x29526 | `%s: %d: MAC failure from device serial no.` | 0x6cd38 |
| 0x29551 | `%s: %d: MAC address out-of-sync, ret:%d` | 0x6cdb8 |
| 0x295be / 0x2962d | `provisioned MAC Addr [%d]…` / `derived MAC Addr [%d]…` | copy loop 0x6c9e8 |
| 0x295fd | `%s: %d: No derived address from platform driver` | derived list |
| 0x897c / 0x89f0 / 0x8a2b / 0x8a2f / 0x8ab2 | `wlan/qca_cld/wlan_mac.bin` / `wlan_mac.bin size %zu` / `END` / `%d Mac addresses provided` / `Populating remaining %d Mac addresses` | `hdd_update_mac_config` |
| 0x8ae0 | `wlan/qca_cld/WCNSS_qcom_cfg.ini` | `hdd_parse_config_ini` |

Flow:
1. `cnss_utils_get_wlan_mac_address(dev,&num)` (call @ `0x6c550`). In stock kernel nothing calls the setters: `cnss_utils.c` has only debugfs `/sys/kernel/debug/cnss_utils/mac_address` (0600, write-only setter) + exported `cnss_utils_set_wlan_mac_address` / `..._derived_mac_address`; stock vmlinux has no call sites; stock init scripts never write it; `qca_cld3_wlan.ko` imports only the **getters** (setter strings: 0 hits). → num==0 → "No mac configured from platform driver".
2. `hdd_update_mac_config` @ `0xd2e8`: `request_firmware(&fw,"wlan/qca_cld/wlan_mac.bin",…)` (failure logs `%s: %d: request_firmware failed; status:%d`). Parses the file as **text**:
   - `size` logged (`wlan_mac.bin size %zu`); `'#'` lines ignored; line endings stripped; **stop line `END`** (`strncmp(line,"END",3)`);
   - each MAC line = **12 hex chars, no separators** (6 × `hex2bin` per line, e.g. `001122334455`);
   - counts MACs (`%d Mac addresses provided`, validates count and format), fills unused interfaces with `hdd_populate_random_mac_addr` (log "Populating remaining %d Mac addresses").
3. On failure → "using default MAC address" (0x6cab0) → 0x6cae4: `memcmp(hdd_ctx+0xb70, zeros, 6)`:
   - non-zero → `hdd_update_macaddr(ctx, *(6 bytes at hdd_ctx+0xb70), 0)`. *Inference:* this slot is the MAC already supplied/reported by the WLAN FW (e.g. via WMI ready; field name not verified) — if FW got a MAC from `cnss-daemon`'s WLFW request, it lands here (§6).
   - zero → `pld_socinfo_get_serial_number()` @ `0x3468b8`: if non-zero, builds a MAC from the low 24 bits of the serial with Qualcomm OUI **`00:0a:f5`** (0x6cc64-0x6cc80: `mov w9,#0xa00; movk w9,#0xf5,lsl#16; orr x1,x8,x9` → for serial `0x12345678` the 6 bytes are `00 0a f5 34 56 78` = `s>>16, s>>8, s`), `hdd_update_macaddr(...,1)`, copies to `hdd_ctx+0xb9a`/`0xb76`, `sme_set_custom_mac_addr`.
   - serial read fails (returns 0) → "MAC failure from device serial no." → `cds_rand_get_bytes(0, buf, 6)` + first byte forced to `0x02` (locally administered) → `hdd_update_macaddr(...,1)` → `sme_set_custom_mac_addr`.
4. `hdd_populate_random_mac_addr` @ `0x6a898` fills remaining interfaces (total slots = 6; if count ≤ 5, n=6−count random MACs) and `sme_set_custom_mac_addr` @ `0x134a58` applies them; `hdd_update_macaddr` @ `0x59160`.

#### `WCNSS_qcom_cfg.ini` defaults

Stock `vendor/etc/wifi/WCNSS_qcom_cfg.ini` (13,502 B):
- L16-21: `# Assigned MAC Addresses - This will be used until NV items are in place`; `Intf0MacAddress=000AF58989FF`, `Intf1..3 = …89FE/FD/FC`.
- L357 `gEnableMacAddrSpoof=1` (scan/random MAC spoofing, not provisioning); L473 `enable_rtt_mac_randomization=1`.
- The literal `Intf0MacAddress` (and `Intf0`, `MacAddress`) is **absent** from `qca_cld3_wlan.ko` and from `cnss-daemon` → this build of qcacld does not parse those keys (legacy placeholder from older qca_cld), so they are not the provisioning source. (LOS's WCNSS_qcom_cfg.ini carries the same lines.)

#### `cnss-daemon` (stock `vendor/bin/cnss-daemon`, 102,256 B, stripped, deps libqmi_cci/libqmi_common_so/libqmiservices/libnl/libcld80211/libperipheral_client/libmdmdetect)

- DMS request path @ `0xf178`: `qmi_client_send_msg_sync(msg_id=0x5c, req=sp+8, req_len=4, resp=sp+0x10, resp_len=0x18, timeout=0x2710 = 10000 ms)`; `str wzr,[sp,#8]` @ `0xf1cc` → **selector = 0 (WLAN)**.
- Response: valid byte @ resp+8 (`ldrb w2,[sp,#24]`), len u32 @ resp+12 (`ldr w3,[sp,#28]`), checks valid≠0 and len==6 (`0xf228-0xf238`); copies 4 bytes @ resp+16 and 2 bytes @ resp+20 into globals `+0x1f9..+0x1fe` and sets valid flag `+0x1f8` (`0xf23c-0xf270`).
- Strings: "Sending DMS get mac address", "Read MAC address: valid %u, len %u", "Failed to get WLAN MAC address", "Invalid mac address", "Send DMS get mac address failed", "Sending MAC address to FW"; @ `0xf610` → `wlfw_send_mac_addr_req` (QMI WLFW `QMI_WLFW_MAC_ADDR_REQ_V01` path).
- Also has `bdwlan.bin` / `bdwlan.b%02x` board-data selection strings, `cnss-genl`, WLFW calibration dump `/data/vendor/wifi/wlfw_cal_%02d.bin`.
- **Inference**: cnss-daemon → WLFW → FW MAC → host driver's `hdd_ctx+0xb70` slot → netdev. The local code proves each step except the FW→host hand-back (field name not verified). Without cnss-daemon the FW gets no modem-NV MAC and the host path ends at the `00:0a:f5:<soc-serial>` default.

Selector semantics: locally the immediates are 0 (cnss-daemon) and 1 (impl-qti, logs `NV_BD_ADDR_I`); consistent with QMI DMS "Get MAC Address" TLV 0x10 address type (0=WLAN, 1=BT) — marked as high-confidence inference.

### 2.5 Stock boot order (deduced)

1. `init.target.rc` `on fs` (L58-63): `mount_all /vendor/etc/fstab.qcom --early` → mounts `persist` at `/mnt/vendor/persist`, `chown root system`, `chmod 0771`, `restorecon_recursive`, `mkdir /mnt/vendor/persist/data 0700`.
2. `on boot` (L103) → `insmod /vendor/lib/modules/qca_cld3_wlan.ko` (L168) → `hdd_wlan_startup`/`hdd_initialize_mac_address`.
3. `cnss-daemon` (service L747-752: `class late_start`, `user system`, `group system inet net_admin wifi`, `capabilities NET_ADMIN`; `on property:sys.shutdown.requested=*` writes `/sys/kernel/shutdown_wlan/shutdown 1` and stops it) — DMS 0x5c(0) → WLFW MAC to FW.
4. `android.hardware.bluetooth@1.0-service-qti` (rc: `service vendor.bluetooth-1-0-qti …`, class hal, user bluetooth, group bluetooth system wakelock oem_2901, caps BLOCK_SUSPEND NET_ADMIN) → impl `GetLocalAddress` → DMS 0x5c(1) → prop + HCI_WRITE_BD_ADDRESS.
5. `vendor.cnss_diag` (`init.target.rc:436-443`, started on `vold.decrypt=trigger_restart_framework`, `/system/vendor/bin/cnss_diag -q -f -t HELIUM`, oneshot; stock getprop `[init.svc.vendor.cnss_diag]: [stopped]`).

### 2.6 Source table (per candidate input)

| candidate | present on stock juniper? | used for MAC? | evidence |
|---|---|---|---|
| `/mnt/vendor/persist/wlan_mac.bin` | no (dangling symlink `/vendor/firmware/wlan/qca_cld/wlan_mac.bin` → it) | no; would be read by driver if present (text: 12-hex lines, `END`) | persist backup; `links_vendor.txt:179`; `hdd_update_mac_config` |
| `/persist/WCNSS_qcom_wlan_nv.bin` | no (`/persist` path dead) | no (pronto leftover; WCN3990 doesn't use it) | init.qcom.rc:336; persist listing |
| `/mnt/vendor/persist/bluetooth/.bt_nv.bin` | no | no (checked first by libbtnv, fails) | persist listing; `libbtnv.so` strings |
| modem NV (QMI DMS 0x5c) | yes (modemst1/2 intact) | **yes — WLAN (req 0 via cnss-daemon) and BT (req 1 via BT HAL)** | §2.3/§2.4 |
| `androidboot.macaddr` / qemu props | no | no | `getprop_root.txt` (31 `ro.boot.*`, none MAC); no init handler |
| `cnss_utils` debugfs/platform | empty (no setter caller) | no | `cnss_utils.c`; vmlinux xrefs |
| `WCNSS_qcom_cfg.ini` Intf*MacAddress | yes (text) | no (keys not parsed by this .ko) | §2.4; string scan 0 hits |
| driver default | — | **fallback**: `00:0a:f5:<soc serial low 24>` (or FW slot / random `0x02:…`) | `hdd_wlan_startup` 0x6cc58 |

---

## 3. Chip, driver, firmware, vendor files

### 3.1 Chip and DT (summary; full detail in R3-14 §1.2)

- `vendor.qcom.bluetooth.soc=cherokee` → **WCN3990** combo; firmware build IDs (`verinfo/ver_info.txt`): `WLAN.HL.3.0.2-00542-QCAHLSWMTPLZ-1`, `BTFM.CHE.2.1.4-00571-QCACHROMZ-1`.
- WLAN: ICNSS DT node `qcom,icnss@C800000` (`compatible="qcom,icnss"`, iommus, `qcom,wlan-msa-memory=<0x100000>`, `qcom,wlan-msa-fixed-region` → `wlan_msa_region@53300000` 2 MB, supplies `vdd-cx-mx`, `vdd-1.8-xo`, `vdd-1.3-rfa`, `vdd-3.3-ch0`, smp2p map).
- BT/FM: `slim@a340000` (`qcom,slim-ngd`) → child `btfmslim_codec: wcn3990` (`qcom,btfmslim_slave`, `elemental-addr=[00 01 20 02 17 02]`); `bluetooth: bt_wcn3990` (`qca,wcn3990` + vdd supplies); `sm6150_snd` `qcom,wcn-btfm=<1>`.
- Juniper's DT already contains all of them (stock `07.dts`); no FM iris node.

### 3.2 WLAN host driver and config

- Driver: `vendor/lib/modules/qca_cld3_wlan.ko` (12,913,158 B; module name `wlan`; vermagic `4.14.117-perf+ SMP preempt mod_unload modversions aarch64`; signed PKCS#7 sha512; depends empty; 415 undefined symbols: `cfg80211_*`, `icnss_*`, `cnss_utils_*`, `wcnss_prealloc_*`, `smp2p_*`).
- Loaded by stock ramdisk `init.target.rc:168` (`insmod /vendor/lib/modules/qca_cld3_wlan.ko`, inside `on boot` at L103).
- Requests two firmware files (via `/vendor/firmware/wlan/qca_cld/` symlinks): `WCNSS_qcom_cfg.ini` and `wlan_mac.bin` (see §2.4); config in `vendor/etc/wifi/WCNSS_qcom_cfg.ini` (13,502 B, Vsmart/WT edits; `gEnableMacAddrSpoof=1`, `gEnableImps=1`, `gEnableBmps=1`, `gChannelBondingMode5GHz=1`, `gEnablePowerSaveOffload=2`, hostscan…).
- Stock firmware-path symlinks (`E:\wsl\stock\links_vendor.txt` L177-179):
  `firmware/wlan/qca_cld/grippower.info → /vendor/etc/wifi/grippower.info`,
  `firmware/wlan/qca_cld/WCNSS_qcom_cfg.ini → /vendor/etc/wifi/WCNSS_qcom_cfg.ini`,
  `firmware/wlan/qca_cld/wlan_mac.bin → /mnt/vendor/persist/wlan_mac.bin` (dangles on juniper).
- Stock uboot/ueventd bits: `vendor/ueventd.rc` `firmware_directories /vendor/firmware_mnt/image/`, `/dev/wlan 0660 wifi wifi`, `/dev/smd7 smd2 smd3 0660 bluetooth bluetooth`, `/dev/btpower 0660 bluetooth system`.

### 3.3 Firmware partitions (never in vendor.img; sources: R3-14 §1.4)

- **modem / NON-HLOS.bin** (111,767,552 B, FAT16) → `/vendor/firmware_mnt/`: `image/wlanmdsp.mbn` (3,701,736 B), `image/bdwlan.*` (31 files: `bdwlan.bin`; `b04 b07 b09 b0a b0b b0d b0e b0f b14 b15 b30–b38`; `102 104 105 106 107 108 109 10e 10f 202 203`), `image/modem_pr/…`, `verinfo/ver_info.txt`.
- **bluetooth / BTFM.bin** (765,952 B, FAT16) → `/vendor/bt_firmware/`: `image/crbtfw11.tlv` (29,368), `crbtfw20.tlv` (56,180), `crbtfw21.tlv` (225,620), `crnv11.bin` (2,798), `crnv20.bin` (3,936), `crnv21.bin` (4,591), `apbtfw10/11.tlv`, `apnv10/11.bin`.

### 3.4 Stock vendor files relevant to WLAN/BT/MAC (line numbers in `agents_out/r3_05_proprietary-files.txt`)

| file | line | role |
|---|---|---|
| `vendor/lib/modules/qca_cld3_wlan.ko` | 248 | WLAN host driver (Track A) |
| `vendor/etc/wifi/WCNSS_qcom_cfg.ini;SYMLINK=vendor/firmware/wlan/qca_cld/WCNSS_qcom_cfg.ini` | 3333 | WLAN config + firmware symlink |
| `vendor/etc/wifi/grippower.info;SYMLINK=…` | 3335 | symlink target |
| `vendor/etc/wifi/wpa_supplicant.conf`, `wpa_supplicant_overlay.conf`, `p2p_supplicant_overlay.conf` | 3338/3339/3337 | configs (usable by AIDL wpa_supplicant) |
| `# SYMLINK firmware/wlan/qca_cld/wlan_mac.bin -> /mnt/vendor/persist/wlan_mac.bin` | 3670 | commented (external symlink) |
| `vendor/bin/cnss-daemon` | 3054 | **WLAN MAC reader** (DMS 0x5c req 0 → WLFW) |
| `vendor/bin/cnss_cli`, `vendor/bin/cnss_diag` | 3055-3056 | tools; cnss_diag service `init.target.rc:439` |
| `vendor/etc/init/android.hardware.bluetooth@1.0-service-qti.rc`, `vendor/bin/hw/android.hardware.bluetooth@1.0-service-qti` | 36, 2993 | BT HIDL service (also registers FM/SAR/btconfigstore/audio) |
| `vendor/lib(64)/hw/android.hardware.bluetooth@1.0-impl-qti.so` | 261, 322 | BT HAL impl (contains `GetLocalAddress`/QMI DMS MAC chain, `crbtfw`) |
| `vendor/lib(64)/libbtnv.so` | 595, 2598 | `.bt_nv.bin` reader/writer |
| `vendor.qti.hardware.bluetooth_sar@1.0(.so,-impl)`, `btconfigstore@1.0(.so,-impl)` | 300/301/359/360/2405/2406/2898/2899 | stocks are **1.0** (sm6125-common declares 1.1 / 2.0 — must match juniper) |
| BT audio 2.0 / wipower props, `vendor.qcom.bluetooth.soc=cherokee` | stock `vendor/build.prop:85-87,145,153-156` | |
| WLAN HIDL (stock): `android.hardware.wifi@1.0-service` + rc, `wpa_supplicant`, `hostapd`, `wifilearner`, `fstman` | stock only | **not reused on A16** (AIDL stack; see R3-14 §4.1) |

### 3.5 Android 16 stack choices (from R3-14)

- Wi-Fi: AIDL `android.hardware.wifi-service` (IWifi/default v4) + AIDL `wpa_supplicant`/`hostapd` + `hardware_qcom_wlan` qcwcn (`libwifi-hal-qcom`, `libwifi-hal-ctrl`, `lib_driver_cmd_qcwcn`) + WifiOverlay; do not carry stock HIDL wifi service/wpa_supplicant/hostapd/wifilearner.
- BT: A16 falls back to HIDL `android.hardware.bluetooth@1.0::IBluetoothHci/default` — keep stock QTI HIDL blobs; VINTF must declare juniper's 1.0 versions (stock vendor manifest already kept as blob).

---

## 4. What the juniper crDroid-16 device tree / vendor / kernel must carry

### 4.1 fstab + init (exact requirements)

- `fstab.qcom` must contain (stock `vendor/etc/fstab.qcom` L46/48/52):
  - `/dev/block/bootdevice/by-name/modem /vendor/firmware_mnt vfat ro,shortname=lower,uid=1000,gid=1000,dmask=227,fmask=337,context=u:object_r:firmware_file:s0 wait`
  - `/dev/block/bootdevice/by-name/persist /mnt/vendor/persist ext4 noatime,nosuid,nodev,barrier=1 wait`  ← **`/mnt/vendor/persist`, not `/persist`**; no `formattable` flag on stock
  - `/dev/block/bootdevice/by-name/bluetooth /vendor/bt_firmware vfat ro,shortname=lower,uid=1002,gid=3002,dmask=227,fmask=337,context=u:object_r:bt_firmware_file:s0 wait`
  - TWRP tree `device_tree_juniper/recovery.fstab` mounts persist at `/persist` — TWRP-only, do not copy to the ROM fstab.
- init (`stock init.target.rc` L58-63): `mount_all /vendor/etc/fstab.qcom --early`, `chown root system /mnt/vendor/persist`, `chmod 0771`, `restorecon_recursive /mnt/vendor/persist`, `mkdir /mnt/vendor/persist/data 0700 system system`.
- init (`stock init.qcom.rc`): L39-40 `symlink /vendor/firmware_mnt /firmware`, `symlink /vendor/bt_firmware /bt_firmware`; L161 `setprop wifi.interface wlan0`; L298-309 `/data/vendor/bluetooth` and `/data/vendor/wifi/{,sockets,hostapd,hostapd/ctrl,wpa_supplicant,wpa,wpa/sockets}`; L153-155 `mkdir /mnt/vendor/persist/{time,secnvm,iar_db}`; L254-261 `display/vpp/hvdcp_opti`; L747-752 `service cnss-daemon /system/vendor/bin/cnss-daemon -n -l`.
- init (`stock init.target.rc`): L167-168 `insmod /vendor/lib/modules/qca_cld3_wlan.ko` (Track A needed; harmless no-op on Track B if blob absent); L436-443 `service vendor.cnss_diag /system/vendor/bin/cnss_diag -q -f -t HELIUM`.
- ueventd: `firmware_directories /vendor/firmware_mnt/image/`, `/dev/wlan 0660 wifi wifi`, `/dev/smd7 0660 bluetooth bluetooth`, `/dev/btpower 0660 bluetooth system`.

### 4.2 Wi-Fi stack flags / packages (copy sm6125-common LOS 23.2 — verified identical family)

`BoardConfigCommon.mk` L113-126 → `BOARD_WLAN_DEVICE := qcwcn`, `BOARD_HOSTAPD_DRIVER := NL80211`, `BOARD_HOSTAPD_PRIVATE_LIB := lib_driver_cmd_qcwcn`, `BOARD_WPA_SUPPLICANT_DRIVER := NL80211`, `BOARD_WPA_SUPPLICANT_PRIVATE_LIB := lib_driver_cmd_qcwcn`, `WIFI_DRIVER_DEFAULT := qca_cld3`, `WIFI_DRIVER_STATE_CTRL_PARAM := "/dev/wlan"`, `_OFF := "OFF"`, `_ON := "ON"`, `WIFI_HIDL_FEATURE_AWARE := true`, `WIFI_HIDL_FEATURE_DUAL_INTERFACE := true`, `WIFI_HIDL_UNIFIED_SUPPLICANT_SERVICE_RC_ENTRY := true`, `WPA_SUPPLICANT_VERSION := VER_0_8_X`.

`common.mk` L271-288 → `PRODUCT_PACKAGES += android.hardware.wifi-service hostapd libwifi-hal-ctrl libwifi-hal-qcom WifiOverlay wpa_supplicant wpa_supplicant.conf firmware_WCNSS_qcom_cfg.ini_symlink firmware_wlan_mac.bin_symlink`; `PRODUCT_COPY_FILES` of `configs/wifi/{p2p_supplicant_overlay.conf, wpa_supplicant_overlay.conf, WCNSS_qcom_cfg.ini}` → `/vendor/etc/wifi/` (for juniper use juniper's stock WCNSS_qcom_cfg.ini; it is already in the stock vendor blob list).

### 4.3 MAC provisioning requirements (new vs R3-14)

1. **Ship `vendor/bin/cnss-daemon`** (stock blob) and run its service. Without it the factory WLAN MAC never reaches the FW and the host driver falls to `00:0a:f5:<serial low 24>` (or an FW default). Note: LOS common's `rootdir/etc/init.qcom.rc` has the service at L484 but its `proprietary-files.txt` does **not** list cnss-daemon (Xiaomi blob list) — juniper's own blob list must (and does, line 3054 in r3_05 / skeleton).
2. **`/system/vendor → /vendor` path**: stock system image had symlink `system/vendor -> /vendor` (`links_system.txt:283`) and stock init services (incl. `cnss-daemon` L747, `vendor.cnss_diag` init.target.rc:439, 21 references in init.qcom.rc) use `/system/vendor/bin/...`. The stock vendor init qcom.rc is shipped as blob, so on A16 the system image must provide that symlink (or the service path must be `/vendor/bin/cnss-daemon`). Whichever — verify; if missing add `symlink /vendor /system/vendor` in device init (e.g. init.juniper.rc).
3. **SELinux**: stock prebuilt vendor policy already labels `/vendor/bin/cnss-daemon` and `/vendor/bin/cnss_diag` as `wcnss_service_exec` (`vendor_file_contexts:651/636`), defines `wcnss_service` + `typetransition init_29_0 wcnss_service_exec process wcnss_service` (`vendor_sepolicy.cil:1436-1439, 4708-4713`) and netdomain/QMI rules (L4714+). Keeping the stock prebuilt vendor sepolicy (Option B, as the skeleton does) covers cnss-daemon; no new system_ext rules expected (verify `dmesg | grep avc` on device).
4. **Props** (must exist after a clean data wipe):
   - `persist.vendor.bluetooth.modem_nv_support=true` — **required** for the BT HAL's QMI DMS path; stock has it in `system/system/build.prop:138`, LOS sm6125-common `vendor.prop:85` has it. (Currently **missing** in the crDroid16 skeleton, see §4.6.)
   - `vendor.qcom.bluetooth.soc=cherokee` (stock vendor build.prop; LOS also adds `persist.vendor.qcom.bluetooth.soc=cherokee`).
   - `wifi.interface=wlan0` (init.qcom.rc L161 setprop; stock getprop L938).
   - no `ro.vendor.bt.bdaddr_path` / `ro.vendor.bt.boot.macaddr` / `androidboot.macaddr` needed (absent on stock).
5. **BT HIDL/VINTF**: keep stock `android.hardware.bluetooth@1.0-service-qti` + `-impl-qti.so` + `libbt-hidlclient.so` + `libbtnv.so` + `bluetooth_sar@1.0` + `btconfigstore@1.0` + BT audio 2.0. Stock vendor manifest declares these 1.0 versions (R3-14 §1.6); sm6125-common's manifest declares 1.1/2.0 — do not mix.
6. **wlan_mac.bin symlink**: optional. Stock symlink `vendor/firmware/wlan/qca_cld/wlan_mac.bin → /mnt/vendor/persist/wlan_mac.bin` dangles (no file on juniper persist). Keeping/recreating it is harmless; `firmware_wlan_mac.bin_symlink` package name must exist (or be dropped). If someone wants to pre-seed a MAC file on persist, the driver format is text: 12-hex-digit lines (no separators), `#` comments, terminated by `END` (`hdd_update_mac_config` §2.4) — but this would override modem NV only if cnss-daemon does not supply FW MAC, and is not needed for stock parity.

### 4.4 Kernel config (`kernel_juniper/arch/arm64/configs/juniper_defconfig`, ginkgo-q-oss 4.14.117)

Already set (line numbers in defconfig):
`CONFIG_BT=y` (1220), `BT_BREDR` (1221), `BT_HS` (1225), `BT_LE` (1226), `BT_DEBUGFS` (1229), `MSM_BT_POWER=y` (R3-14), `CONFIG_BTFM_SLIM=y` (1242), `BTFM_SLIM_WCN3990=y` (1243), `CONFIG_CFG80211=y` (1254, +`CERTIFICATION_ONUS` 1257, `REG_CELLULAR_HINTS` 1258, `DEFAULT_PS` 1260, `INTERNAL_REGDB` 1262), `# CONFIG_MAC80211 is not set`, `CONFIG_RFKILL=y` (1269, +PM/LEDS), `CONFIG_WLAN=y` (1969), `CONFIG_WIL6210=m` (1977), `CONFIG_WCNSS_MEM_PRE_ALLOC=y` (2009), `CONFIG_CNSS_UTILS=y` (2022), `CONFIG_CNSS_GENL=y` (2023), `CONFIG_SLIMBUS=y` (2425), `SLIMBUS_MSM_NGD=y` (2427), `CONFIG_IPA3=y` (4347), `IPA_WDI_UNIFIED_API=y`, `RMNET_IPA3=y` (4351), `CONFIG_ICNSS=y` (4590), `ICNSS_QMI=y` (4592); also `# CONFIG_CNSS is not set`, `# CONFIG_CNSS2 is not set`.
Missing / blocking:
- `CONFIG_MODULE_SIG_FORCE=y` (330) + `MODULE_SIG=y` (329), `MODULE_SIG_ALL=y` (331), `MODULE_SIG_SHA512` (336), key `certs/signing_key.pem` (5760) — **must be off for Track A** (stock `.ko` is signed with Qualcomm's key; with FORCE any differently-signed module is rejected).
- `CONFIG_QCA_CLD_WLAN` — **absent from ginkgo Kconfig**; only exists in LOS 4.14.357 (`arch/arm64/configs/vendor/xiaomi-trinket.config:31 CONFIG_QCA_CLD_WLAN=y`, in-tree `drivers/staging/qcacld-3.0` + `qca-wifi-host-cmn` + `fw-api`).
- Track A also needs vermagic `4.14.117-perf+` + CRC match for the 415 undefined symbols vs `root/dump/Module.symvers.juniper` (R3-02; R3-79 built the combined kernel with MODULE_SIG_FORCE off).

### 4.5 Track A vs Track B

| | Track A (ginkgo-q-oss + stock `qca_cld3_wlan.ko`) | Track B (LOS 4.14.357 kernel with in-tree qcacld) |
|---|---|---|
| WLAN driver | stock blob, `insmod` init.target.rc:168 | built-in `CONFIG_QCA_CLD_WLAN=y`, no blob |
| needs | `MODULE_SIG_FORCE=n`, vermagic, symbol CRC match | none of those; remove stock `qca_cld3_wlan.ko` blob from vendor blobs to avoid duplicate |
| MAC provisioning | cnss-daemon still required for factory MAC (same QMI/WLFW path, in-tree hdd code is same family) | same — cnss-daemon required (or `wlan_mac.bin` text file / default) |
| status in skeleton | **this is what `device_tree_crdroid16` is set up for** (prebuilt kernel README + stock `.ko` blob) | — |

### 4.6 Audit of the current `device_tree_crdroid16` skeleton (state 15:26 today)

| item | skeleton state | verdict |
|---|---|---|
| `rootdir/etc/fstab.qcom` | L29 modem→`/vendor/firmware_mnt`, L31 persist→`/mnt/vendor/persist` (ext4, stock flags), L32 bluetooth→`/vendor/bt_firmware` | OK |
| `BoardConfig.mk` | L189-201 all qcwcn Wi-Fi flags incl. `WIFI_DRIVER_STATE_CTRL_PARAM "/dev/wlan"` | OK |
| `device-common.mk` L101-119 | packages `android.hardware.wifi-service hostapd libwifi-hal-ctrl libwifi-hal-qcom wpa_supplicant wpa_supplicant.conf` + mountpoints; **missing `WifiOverlay`**; lists `firmware_WCNSS_qcom_cfg.ini_symlink` and `firmware_wlan_mac.bin_symlink` — **these module names do not exist**: generated `vendor/vsmart/juniper/Android.bp` defines `vendor_firmware_wlan_qca_cld_WCNSS_qcom_cfg_ini` (L74810-74815), `vendor_firmware_wlan_qca_cld_grippower_info` (L74817-74822); no wlan_mac.bin module (proprietary-files.txt L3667-3670 keeps it commented) | **fix names / add WifiOverlay / decide wlan_mac symlink** |
| `proprietary-files.txt` | L3054 `vendor/bin/cnss-daemon`, L3055 `cnss_cli`, L3056 `cnss_diag`, L248 `vendor/lib/modules/qca_cld3_wlan.ko`, L3333 WCNSS_qcom_cfg.ini;SYMLINK, L3335 grippower;SYMLINK, L3337-3339 overlays, L36/2993/261/322/595/2598/300/301/359/360/2405/2406/2898/2899 BT blobs | OK (cnss-daemon packaged; vendor bp has `cc_prebuilt_binary` cnss-daemon/cnss_diag L69255/L69312) |
| `vendor.prop` | has `vendor.qcom.bluetooth.soc=cherokee` (L99), A2DP props, `persist.sys.cnss_diag.enable=false` (L146); **NO `persist.vendor.bluetooth.modem_nv_support=true`**; no `persist.vendor.qcom.bluetooth.soc`; no wifi props | **add `persist.vendor.bluetooth.modem_nv_support=true`** (else BT MAC skips modem NV → likely random/garbage) |
| sepolicy | `TARGET_USES_PREBUILT_VENDOR_SEPOLICY := true` (BoardConfig L138), stock vendor policy kept → `wcnss_service` domain & labels for cnss-daemon present | OK (verify AVC on device) |
| stock vendor init | kept as stock blobs (per `init.juniper.rc` header, R3-88 option (a)) → `cnss-daemon /system/vendor/bin/cnss-daemon -n -l` | **needs `/system/vendor` → `/vendor` to resolve** on A16 — see §4.3.2; not handled in skeleton |
| kernel/Track A | prebuilt 4.14.117 kernel with MODULE_SIG_FORCE off (R3-79/R3-103); stock `qca_cld3_wlan.ko` blob in vendor bp (L68845-68852) | OK for Track A; verify CRC/vermagic + module dependencies |
| `init.juniper.rc` | only NFC SKU prop + comment; no wifi/bt/persist additions | add `/system/vendor` symlink if needed; rest is in stock blobs |

---

## 5. Clean crDroid install and empty `/persist`

### 5.1 Does persist survive?

- Stock OTA `ota_meta/updater-script` L82-83 flashes only `firmware-update/NON-HLOS.bin` → modem and `firmware-update/BTFM.bin` → bluetooth; nothing writes persist/modemst.
- fastboot partition sizes (from `fastboot getvar`): persist `0x2000000`, bluetooth `0x100000`, bluetoothbak `0x100000`, modemst1 `0x200000`, modemst2 `0x200000`; no fastboot variable links persist to MAC.
- A crDroid install writes boot/dtbo/vendor/system/product and (optionally) wipes userdata/cache/metadata. TWRP's `recovery.fstab` mounts persist at `/persist` only inside TWRP; the ROM fstab mounts it at `/mnt/vendor/persist`. Neither formats it. → **persist survives**; on a phone that ran stock, `/mnt/vendor/persist` retains the stock content (same as backup).

### 5.2 If `/persist` were empty

- Blank partition: stock fstab persist line has **no `formattable`** flag → `mount_all` would fail for persist (ext4 mount error); boot continues (init logs "Failed to mount /mnt/vendor/persist" and the subsequent `chown`/`mkdir`/`restorecon` lines on `/mnt/vendor/persist/...` fail).
- Empty ext4 filesystem: mounts; init recreates directory skeletons only:
  - stock init.target.rc L63 `mkdir /mnt/vendor/persist/data 0700`; init.qcom.rc L153-155 `time/secnvm/iar_db`, L254 `display`, L257 `vpp`, L261 `hvdcp_opti`; LOS rootdir adds `audio` (L127), `stability`, `misys`, `camera/*`, etc.
  - **Lost content**: `sensors/registry` calibration (sensor HAL needs it — sensors may misbehave/need recalibration), `display/` (display calibration), `vpp`, `hvdcp_opti`, `time/`, `secnvm`, `iar_db`, `audio`, `factory`, `rfs`/`hlos_rfs`, `coresight`.
  - `chown /mnt/vendor/persist/sensors/*` (init.qcom.rc L95-105) fails silently when the dirs do not exist yet.
- LOS/common init also does `mkdir /persist/bluetooth 0770 bluetooth bluetooth` and `chown /persist/WCNSS_qcom_wlan_nv.bin` (rootdir init.qcom.rc L120/L265) — dead paths on this device (no `/persist` mount), harmless.
- **MACs**: not affected — both come from modem NV (modemst1/2 are not in persist and are not touched by ROM install). After a wipe, `persist.vendor.service.bdroid.bdaddr` (a `/data/property` persist prop) is gone: with `persist.vendor.bluetooth.modem_nv_support=true` in the ROM props the BT HAL re-reads modem NV and repopulates the prop; WLAN is re-read by cnss-daemon at every boot anyway.
- If `cnss-daemon` is missing/not running (e.g. a tree that inherits only LOS sm6125-common blobs) → WLAN MAC = driver default `00:0a:f5:<soc serial low 24 bits>` (deterministic per SoC, or FW default / random 0x02:… if serial read fails); BT still gets NV MAC if `modem_nv_support=true`.

---

## 6. Unknowns / not verified (no phone)

1. **Runtime MAC values** of the actual phone (`ip link show wlan0`, `settings`/`dumpsys bluetooth_manager`, HCI BD_ADDR) — not read; phone stuck. The stock root getprop dump has `persist.vendor.service.bdroid.bdaddr=71:52:73:79:d2:00` (first octet 0x71 = multicast bit set, non-Qualcomm OUI) — provenance unknown (NV value vs random fallback); treat as unreliable.
2. Whether `hdd_ctx+0xb70` (checked before the `00:0a:f5:<serial>` default) is the MAC reported by FW via WMI ready — inferred from the flow, field name not verified in symbols.
3. QMI DMS 0x5c selector semantics 0=WLAN / 1=BT — immediates verified locally (0 in cnss-daemon, 1 in impl-qti + "NV_BD_ADDR_I" log); TLV mapping is from the QMI DMS spec.
4. In-tree LOS 4.14.357 qcacld MAC behavior (does it contain the same `hdd_initialize_mac_address` default logic; does it need cnss-daemon) — not checked (LOS kernel source not downloaded here; only ginkgo-q-oss 4.14.117 was disassembled).
5. Whether the crDroid 16 build system creates `/system/vendor` symlink (AOSP 12 Makefile `create-partition-compat-symlink` did; A16 not checked) — and whether stock vendor init blob paths `/system/vendor/bin/cnss-daemon` resolve.
6. Whether `libbtnv` writes `.bt_nv.bin` when `modem_nv_support=false` — not disassembled.
7. Actual modem NV item values (modemst1/2 not dumped).
8. Actual selection of BT firmware file (`crbtfw11` vs `crbtfw20/21`) and FM behavior — not runtime-verified (R3-14 too).

---

## 7. Evidence index

- Stock text tree (WSL `/mnt/e/wsl/stock/tree/`): `vendor/etc/fstab.qcom` (L46/48/52), `vendor/ueventd.rc`, `vendor/build.prop` (L85-87,145,153-156), `vendor/etc/init/hw/init.qcom.rc`, `vendor/etc/init/hw/init.target.rc` (L58-63,103,167-168,436-443), `vendor/etc/init/android.hardware.wifi@1.0-service.rc`, `vendor/etc/init/android.hardware.bluetooth@1.0-service-qti.rc`, `vendor/etc/init/init.qti.fm.rc`, `vendor/etc/wifi/WCNSS_qcom_cfg.ini` (L16-21,357,473), `vendor/etc/selinux/vendor_file_contexts` (L636,651), `vendor/etc/selinux/vendor_sepolicy.cil` (L1436-1439,4708-4733), `system/system/build.prop` (L138), `system/init.rc` (L54-55).
- Stock image symlinks: `E:\wsl\stock\links_vendor.txt` L177-179 (`firmware/wlan/qca_cld/*`), `links_system.txt` L283 (`system/vendor -> /vendor`).
- Boot ramdisk init: `device_tree_extracted/fstab/init_hw/init.qcom.rc` (L39-40,149-155,161,253-261,298-309,334-336,563-565,745,747-752), `init.target.rc` (L58-63,103,167-168,436-443).
- Stock props dump: `device_tree_extracted/props/getprop_root.txt` L86/157/162/206 (`init.svc.*`), L327/383/919/938, L411-436 (`ro.boot.*`), persist props.
- Persist backup: WSL `/root/r3_48/persist.img` + `/root/r3_48/persist_root/` (dirs, missing MAC files, string scan 0 hits); host `refs/backup/persist.img.gz`.
- `qca_cld3_wlan.ko`: WSL `/root/r3_48/v/qca_cld3_wlan.ko`, `/root/r3_48/hdd_wlan_startup.dis`, `/root/r3_48/v/wlan.dis` (hdd_wlan_startup @0x6b0b0, hdd_update_mac_config @0xd2e8, hdd_populate_random_mac_addr @0x6a898, sme_set_custom_mac_addr @0x134a58, hdd_update_macaddr @0x59160, pld_socinfo_get_serial_number @0x3468b8, cds_rand_get_bytes @0x1dc418; strings §2.4).
- `android.hardware.bluetooth@1.0-impl-qti.so`: WSL `/root/r3_48/v/…`, `/root/r3_48/impl.dis` (GetLocalAddress @0x2351c, QmiDmsGetAddress @0x231cc, GetBdaddrFromProperty @0x2ea88; property strings @0x1be11/0x1be2a/0x1be44/0x19505/0x169eb).
- `libbtnv.so`: WSL `/root/r3_48/v/libbtnv.so` strings.
- `cnss-daemon`: WSL `/root/r3_70/x/cnss-daemon`, `/root/r3_70/cnss-daemon.dis` (DMS @0xf178, WLFW send @0xf610, globals +0x1f8..+0x1fe, strings).
- `cnss_utils` source: WSL `/root/k35/src/drivers/net/wireless/cnss_utils/cnss_utils.c` (debugfs "mac_address", exported setters, no DT).
- Kernel: `kernel_juniper/arch/arm64/configs/juniper_defconfig` (lines §4.4), `kernel_juniper/README.md`, `agents_out/r3_19_kernel_config.md`, `agents_out/r3_19_config_diff.txt` (QCA_CLD_WLAN absent in ginkgo).
- LOS 23.2 sm6125-common snapshot: `agents_out/_r3_wifi/los/{BoardConfigCommon.mk,common.mk,vendor.prop,proprietary-files.txt,manifest.xml,rootdir/*}` (cnss service L484, cnss_diag start L633, persist mkdirs, insmod L270, sepolicy_vendor_hal_wifi_default.te, configs/wifi).
- crDroid-16 skeleton: `device_tree_crdroid16/device/vsmart/juniper/{BoardConfig.mk,device-common.mk,vendor.prop,proprietary-files.txt,rootdir/etc/fstab.qcom,rootdir/etc/init.juniper.rc,rootdir/Android.bp,sepolicy/README.md}` and `device_tree_crdroid16/vendor/vsmart/juniper/{Android.bp,juniper-vendor.mk}`.
- Prior reports: `agents_out/r3_14_wifi_bt.md` (chip/DT/firmware/HAL/A16), `agents_out/r3_05_proprietary-files.txt` (blob line numbers), `agents_out/r3_05_vendor_inventory.txt` L896 (wlan_mac symlink), `agents_out/r3_26_crdroid16_build.md` / `r3_41_crdroid_prep.md`, `r3_79_combined_kernel_build.md` (MODULE_SIG_FORCE off).
- Stock OTA `ota_meta/updater-script` L82-83; fastboot `getvar` partition sizes (R3-48).

