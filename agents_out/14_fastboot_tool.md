# 14 — Audit: `vsmart\root\tools\fastboot_rawusb.py`

Audit date: 2026-12-20. Scope: full read of `C:\Users\Ignat\Downloads\Experiment\vsmart\root\tools\fastboot_rawusb.py`
(903 lines, 40,297 bytes) and its test file
`C:\Users\Ignat\Downloads\Experiment\vsmart\root\tools\test_fastboot_rawusb.py` (807 lines), offline execution only.
**No adb, no phone, no live USB calls were made** (`list` / device enumeration was deliberately not run).
No source files were modified; the `__pycache__` timestamps are unchanged (pre-existing from 01:07).

## 1. Verification evidence (offline)

Venv: `C:\Users\Ignat\Downloads\Experiment\vsmart\root\tools\rawusb_venv` (Python 3.13.15, based on
`C:\Program Files\Python313`).

`rawusb_venv\Scripts\python.exe -m pip list`:

```
Package             Version
------------------- --------
importlib_resources 7.1.0
libusb-package      1.0.30.1
pip                 26.2.1
pyusb               1.3.1
```

No pytest is installed in the venv, so the unittest suite was used:

```
$ cd root/tools && ./rawusb_venv/Scripts/python.exe -m unittest -v test_fastboot_rawusb
...
Ran 76 tests in 0.065s

OK
exit=0
```

`fastboot_rawusb.py --help` (exit 0) lists the five subcommands: `list`, `getvar`, `cmd`, `dump`, `overflow`.

Offline CLI guard checks (all exit before any USB access):

| command | result |
|---|---|
| `overflow` (no `--i-understand-risk`) | exit 3, `refusing: overflow overwrites ABL heap above RX; pass --i-understand-risk ...` |
| `overflow --size 0x100200 --i-understand-risk` | exit 2, `size 0x100200 is a multiple of MPS (512) ...` |
| `overflow --size 0x100000 --i-understand-risk` | exit 2, `size must be in (0x100000, 0x1000000], got 0x100000` |
| `overflow --payload-file x.bin --fill 0 --i-understand-risk` | exit 2 (argparse), `use either --payload-file or --fill, not both` |
| system `python fastboot_rawusb.py list` (pyusb absent) | exit 2, `missing dependency (No module named 'usb'); use the venv: ...` |
| venv python backend probe (no device open) | `USB_AVAILABLE True`; backend `usb.backend.libusb1._LibUSB`; DLL `...\rawusb_venv\Lib\site-packages\libusb_package\libusb-1.0.dll` |

## 2. USB backend

- **pyusb 1.3.1 + libusb 1.0 via `libusb-package` 1.0.30.1** — pyusb's libusb1 backend is a ctypes binding
  (`usb.backend.libusb1._LibUSB`) loading the bundled `libusb-1.0.dll` from the venv.
  `get_backend()` (line 109) returns `libusb_package.get_libusb1_backend()`.
- Module import is guarded (`try: import usb.core, usb.util, libusb_package`); without pyusb the pure
  protocol helpers still import and work, while hardware commands call `_fail_missing_usb()` → stderr hint +
  `SystemExit(2)`.
- `list_devices()` (line 123): `usb.core.find(find_all=True, backend=backend)` and prints
  `vid=%04x pid=%04x bus=%s addr=%s class=%s cfg=%s` for every USB device (no VID filter, no product/serial string).
- `FastbootRaw` (line 722): `find_fastboot()` uses `usb.core.find(idVendor=0x18D1, idProduct=0x4EE7, backend=...)`.
  Then `set_configuration()` (USBError swallowed, since WinUSB rejects/ignores it), `get_active_configuration()`,
  `cfg[(0,0)]`, `usb.util.claim_interface(dev, 0)` (USBError only warns and continues), then scans endpoints of
  interface 0 / alt 0 — preferring address `0x01` (OUT) and `0x81` (IN), otherwise first OUT and first IN
  endpoint on that interface (no `bmAttributes` bulk-type check). Sets `ep.wTimeout = timeout_ms` and hands the
  endpoints to `FastbootProtocol`.

### VID/PID in fastboot mode

- **Hard-coded single pair: VID `0x18D1`, PID `0x4EE7`** (lines 75–76). It does **not** match `18d1:4ee0`
  (standard fastboot) nor `18d1:2e04` (generic Android PID). `NEXT_STEPS.md` says adb mode is
  `18d1:4ee2` and "fastboot mode VID/PID per `fastboot_rawusb.py`". The docstring claims it was seen in the
  Windows registry as instance `BKG00129482` (the phone serial) with driver service **WinUSB**, and the
  endpoints EP1 OUT `0x01` / EP1 IN `0x81` come from static analysis of ABL `UsbfnDwc3Dxe`/`UsbDeviceDxe`.
  Note: `agent_exploit_design.md` line 755 records the ABL USB descriptor template at `0x5BDB0` as
  `0x18d1/0xd00d`; the runtime fastboot PID `0x4ee7` comes only from the earlier live enumeration recorded in
  this file's docstring. If the device enumerates with any other PID, `find_fastboot()` returns `None` and
  `FastbootRaw` exits with `fastboot device 18d1:4ee7 not found (phone must be in fastboot)` (exit 1).
  **First live check must be `list` with the phone in fastboot mode** to confirm `vid=18d1 pid=4ee7` and
  (optionally) endpoint layout.

## 3. Endpoint / transfer sizes and constants

| constant | value | meaning |
|---|---|---|
| `FASTBOOT_VID` / `FASTBOOT_PID` | `0x18D1` / `0x4EE7` | matched device |
| `MPS` | 512 | high-speed bulk max packet size |
| `RX_BUFFER_SIZE` | `0x100000` (1 MiB) | ABL `qword_6B378` RX buffer |
| `REARM_SIZE` | `0x1000000` (16 MiB) | ABL `sub_381F4()` re-armed bulk-OUT length |
| `MAX_COMMAND_LEN` | 4096 | `encode_command()` upper bound |
| `EMBEDDED_CMD_WINDOW` | 64 | `sub_395D0` parses `RX[min(N,64)]` with `RX[64]=0` |
| `DEFAULT_CHUNK` | `0x10000` (64 KiB) | overflow bulk-OUT write chunk (rounded down to MPS multiple) |
| `DEFAULT_DUMP_CHUNK` | `0x8000` (32 KiB) | per-`Send()` chunk of `oem get_bk_log` upload |
| `DEFAULT_OVERFLOW_SIZE` | `0x100010` (1 MiB + 16 B) | default overflow `N` (design Phase 1 shape) |
| `DEFAULT_DUMP_MAX_BYTES` | `0x10000000` (256 MiB) | dump cap |

Other transfer sizes:
- normal command reply read: `read_packet(256)` in `read_response()` — a single bulk-IN read requesting 256 bytes
  (ABL reply packets are ≤ 64 B except `DATA`+8 hex = 12 B, so 256 does not fragment them in practice, but a
  >256 B reply would be split across two reads and desync the tag stream);
- dump header read: `read_packet(64)`;
- `download()` data phase: `min(1<<18, remaining)` = 256 KiB chunks, final chunk may be short;
- overflow chunks: `chunk_plan(N, chunk)` — all non-final chunks are a multiple of 512, final chunk is the
  short terminator (`N % 512 != 0` enforced except for `N == 0x1000000`, which completes by length).

## 4. How commands are sent

`encode_command(cmd)` (line 138): ASCII string or bytes → bytes; rejects empty, > 4096, or containing NUL.
No trailing NUL is appended (the device NUL-terminates at `min(len,64)`).

`FastbootProtocol` (line 414) is transport-agnostic over `ep_out.write(data, timeout=)` /
`ep_in.read(size, timeout=)`:

- `send_command(cmd)`: one bulk-OUT of the raw command bytes; short write → `IOError`; then
  `read_response()` loops reading packets, echoes `INFO`/`TEXT` payloads as `(bootloader) ...`, and returns
  the first `OKAY`/`FAIL`/`DATA` (or other tag) as `(tag, payload)`. Timeout → `(b"", b"<timeout>")`.
- `getvar(name)`: sends `getvar:<name>`; on `OKAY` returns the payload string (NUL-stripped), otherwise a
  tuple `(None, tag, payload)`.
- `getvar_all()`: sends `getvar:all`, collects every `INFO` payload, parses each with `parse_info_line`
  (strips NUL, `.strip()`, splits at the **last** colon so `partition-size:fsg: 0xA00000` →
  `("partition-size:fsg", "0xA00000")`), returns `(variables, final_tag, final_payload)`. ABL sends one INFO
  packet per variable and a final OKAY. `main` prints `key: value` (or `key:` if empty) and exits 1 if the
  final tag is not `OKAY`.
- `download(data)` (library only, no CLI subcommand): sends `download:%08x` (lower-case 8-hex length), requires
  `DATA` reply, writes data in 256 KiB chunks (10 s minimum write timeout), expects final `OKAY`/`FAIL`.
  **No ZLP is sent** if `len(data) % 512 == 0` (device would stay waiting for the short packet).
- `cmd` CLI: sends the exact command string (`--raw-log FILE` logs every packet with timestamp, direction,
  length and 48-byte hex/ASCII preview). Warns if command > 64 bytes (ABL truncation point).
- `dump` CLI: default command `oem get_bk_log`; handles two framings:
  1. raw 64-byte `UPLOAD_DATA_<hexsize>_<filename>` header then `ceil(size/0x8000)` raw IN chunks of 0x8000
     (declared size authoritative; last chunk may be padded), repeated for `bl_log.bin`/`kern_log.bin`, end OKAY;
  2. fallback tagged `DATA` + 8 hex digits header, body read up to declared size, then OKAY.
  Device-supplied filenames sanitized to one path component; max-bytes cap; `--out FILE` concatenates all streams.
- `overflow`: first (unless `--no-arm-first`) sends `getvar:max-download-size` and prints the reply — its reply
  IN-completion triggers ABL's 16 MiB bulk-OUT re-arm — then writes the oversized buffer per `chunk_plan`,
  each write with `timeout=max(timeout_ms, 15000)`, then `read_response()` for the resulting reply.

## 5. Overflow shot parameterization

CLI: `fastboot_rawusb.py overflow [--size N] [--cmd CMD] [--fill BYTE] [--payload-file FILE]
[--patch OFF:HEXBYTES ...] [--chunk N] [--no-arm-first] [--timeout-ms MS] [-v] --i-understand-risk`

- **Risk gate**: without `--i-understand-risk`, exits 3 before any USB access.
- **N (`--size`)**: `int(x, 0)`; default `0x100010` (or payload length when `--payload-file` is used; if both
  are given they must match). Must satisfy `validate_overflow_transfer`:
  - `0x100000 < N <= 0x1000000` (must exceed the 1 MiB RX buffer, at most the 16 MiB arm length);
  - `N % 512 != 0` **unless** `N == 0x1000000` (exact arm length completes by consumption; otherwise a
    multiple-of-512 total would not end in a short packet and ABL would stay armed).
- **Inline form (`--cmd` / `--fill`)**:
  - `--cmd` default `getvar:max-download-size`; must encode to ≤ 64 bytes (`EMBEDDED_CMD_WINDOW`); placed at
    buffer offset 0; may be empty for an all-fill buffer.
  - `--fill` default `0x41` (`'A'`); repeated to `N` after the command. **The default 0x41 pads the parsed
    command string with 'A's up to 64 bytes** because `sub_395D0` parses `RX[min(N,64)]` and writes
    `RX[64]=0`; getvar's variable match (`sub_2A47C`) is exact `strcmp`, so a default-fill shot with
    `getvar:max-download-size` yields `GetVar Variable Not found` rather than the OKAY reply. **Use
    `--fill 0` for a clean command** (the docstring itself says this; the CLI default is still 0x41).
- **Prebuilt payload (`--payload-file FILE`)**: raw bytes sent as-is; mutually exclusive with `--cmd` and
  `--fill`; `--size` optional (must equal file length if given); still must pass the size bounds/short-packet
  guard. The companion builder `build_overflow_payload.py` writes such payloads and validates them.
- **`--patch OFF:HEXBYTES`** (repeatable): offset parsed `int(...,0)` (0x allowed, must be ≥ 0); hex may
  contain spaces or a leading `0x`; applied **after** the base image in command-line order (later wins);
  must fit inside the buffer. Out-of-range → error exit 2 before any USB access.
- **`--chunk`**: default `0x10000`, floored to a multiple of 512 (must be ≥ 512); non-final chunks are exactly
  that; final chunk is the remainder (short).
- **`--no-arm-first`**: skip the initial `getvar:max-download-size`; send the buffer immediately (device is
  already armed after a previous reply).
- `-v` prints per-chunk progress (offset, length, elapsed) and total time.

Note vs `agent_exploit_design.md`: the design doc says "if N % 512 == 0 send a ZLP right after"; the tool has
no ZLP code path (`ep_out.write(b"")` is never issued) and instead **refuses** multiples of 512 (except
0x1000000). For design shots such as Phase 1 (`N=0x100010`) and Oracle A (`N=0x10002C+0x80*i`, never ≡0 mod
512) this is fine; any future shot whose `N` lands on a multiple of 512 needs a different size or a ZLP-capable
client.

## 6. Timeouts and error handling

- Default timeout `5000 ms` (CLI `--timeout-ms`, `FastbootProtocol` constructor); passed to every pyusb
  read/write (`timeout_ms or self.timeout_ms`; endpoint `wTimeout` also set).
- Longer per-call floor: `download` data writes `max(timeout_ms, 10000)`; overflow chunks
  `max(timeout_ms, 15000)`. Timeouts are per call/chunk, not a total deadline (16 MiB at 64 KiB/chunk = 256 writes).
- `read_packet` catches only `usb.core.USBTimeoutError` and built-in `TimeoutError`, returning `b""`.
  `read_response` maps that to `(b"", b"<timeout>")`; `dump` raises `IOError("timeout ...")`.
- **All other `usb.core.USBError`s propagate uncaught** (device disconnect/reset, pipe error, access denied,
  interface busy, unsupported on Windows) → Python traceback. CLI handlers only catch `ValueError/IOError/OSError`
  (`cmd` catches `ValueError, IOError`; `dump` catches `IOError, OSError, ValueError`; `overflow` catches
  nothing around `send_overflow_buffer`; `getvar` catches nothing). `send_overflow_buffer`'s final
  `read_response()` also does not treat `<timeout>` as failure: `overflow` prints `reply -> (b'', b'<timeout>')`
  and exits **0** (scripts should inspect the printed tag). `getvar <name>` on FAIL likewise prints the tuple
  and exits 0.
- Short bulk writes raise `IOError` with offset/chunk context (all paths check `written == len`).
- `dump`: `FAIL` packet → `IOError("device FAIL: ...")`; unexpected packet/timeout/short non-final chunk/
  incomplete body/`max_bytes` exceeded → `IOError`; partial file closed in `finally`.
- Missing dependency → `SystemExit(2)`; device not found → `SystemExit(message)` (exit 1); overflow guard
  violations → exit 2; `cmd` FAIL → exit 1; `getvar all` non-OKAY → exit 1.
- `claim_interface` failure is only warned to stderr and execution continues (subsequent I/O then raises raw
  USBError).

## 7. `reset` / `reboot` handling

- **There is no `reset`/`reboot` subcommand and no call to `dev.reset()`, `usb.util.dispose_resources()`, or any
  close/reconnect logic anywhere in the file.** "Reset" is just a raw fastboot command sent with `cmd`, e.g.
  `cmd reboot`, `cmd reboot-bootloader`, `cmd reboot-recovery`, `cmd reboot-fastboot`, `cmd continue`.
- The ABL `reboot` handlers reply OKAY and then reset the SoC; the device disconnects and re-enumerates
  (possibly with a different VID/PID). In `main` `cmd`: `send_command` reads until OKAY/FAIL; if the device
  vanished before/while the reply was read, libusb raises a non-timeout `USBError` that is **not caught**
  (traceback, exit 1); if the read simply times out (e.g., device went away silently) it prints
  `reply -> (b'', b'<timeout>')` and exits 0. Either outcome can occur depending on timing.
- Because each CLI invocation is a fresh process, the handle is closed at exit and the next command re-opens /
  re-enumerates cleanly once the phone is back (wait for re-enumeration, then `list` / `getvar version`).
  Within one process (library use), a `FastbootRaw` instance is stale after a reset/re-enumeration — there is
  no retry, no reconnect, and no explicit `close()`; construct a new `FastbootRaw()` after reset.
- `FastbootRaw` does not use a persistent handle across commands anyway; there is no device-handle reuse issue
  in CLI usage beyond the process-lifetime claimed interface (released by OS on exit).

## 8. Test coverage of framing / overflow math

76 tests, all passing offline with the venv (and designed to also run on system Python without pyusb; the one
`test_read_packet_swallows_pyusb_timeout` is skipped unless pyusb is present — it ran here).

Covered:
- Packet helpers: `encode_packet`/`decode_packet` round-trip, bad tags, short packets, `encode_command`
  (empty, NUL, exact 4096 limit, over-limit), `parse_info_line` (last-colon split, NUL strip, empty value),
  `parse_getvar_lines` (skip empty), `parse_upload_header` (`UPLOAD_DATA_<hex>_<name>` incl. 64-byte padded
  headers, tagged `DATA`+8 hex, rejection of OKAY/FAIL/INFO/`DATAxyz`/too-short, blank filename ValueError),
  `_safe_filename` path-traversal sanitization.
- Patch helpers: `parse_patch_spec` (hex/decimal offsets, spaces, 0x hex, bad inputs), `apply_patches`
  (in-order/later-wins, overlap, out-of-range, negative, exact end, None no-op).
- Overflow buffer: fill + cmd placement, default fill, size bound checks (`0x100000` exclusive,
  `0x1000000` inclusive), fill bounds, 64-byte command window (exactly 64 allowed, 65 rejected), empty cmd
  all-fill, payload path (+ size mismatch, out-of-range), payload+cmd conflict, patches applied after fill,
  patch out-of-range.
- Chunk plan / transfer math: short final (`[0x10000]*16 + [0x10]`), exact multiple, final below chunk but
  MPS-aligned, chunk rounded down to MPS, invariants across sizes/chunks (sum == N; non-final all % 512 == 0;
  final short iff N % 512 != 0), errors, `validate_overflow_transfer` good/bad sizes.
- Protocol over fake endpoints: `send_command` write bytes + INFO collection + echo control, timeout →
  `(b"", b"<timeout>")`, short garbage, TEXT skipped, short write raises, `getvar` OKAY/FAIL, `getvar:all`
  parsing & FAIL, `download` (command `download:%08x`, data write, refused), None endpoints rejected.
- Overflow fake sequence: arm command first, chunk lengths equal `chunk_plan`, non-final % 512 == 0, final 16 B
  short, joined bytes equal `build_overflow_buffer`, `--no-arm-first`, payload+patches, size derived from
  payload, guard rails refuse **before any write**, short write raises.
- Dump fake: UPLOAD_DATA two streams (declared size authoritative, 0x8000 chunks padded, truncation to
  declared size) + raw log content/line count, `--out` single file, tagged `DATA` framing, INFO before header
  and OKAY message, FAIL/unexpected/timeout/max_bytes/short non-final chunk errors, PacketLogger standalone.
- `build_overflow_payload.py`: spec dict, CLI flags, text/JSON spec files, file/byte patches, CLI overrides,
  error cases, int/hex parsing.

Gaps (not covered by tests; manually spot-checked offline where possible):
- `fastboot_rawusb.main()` CLI is untested (risk gate exit 3, payload/fill/cmd conflicts, size validation exit 2,
  `getvar all` output/exit codes, `cmd` FAIL exit 1) — I verified the overflow gate/validation paths by running them.
- `FastbootRaw` hardware class (endpoint selection 0x01/0x81 fallback, interface 0 alt 0, `set_configuration`,
  `claim_interface` warning path) is untested.
- `download()` has no test for a multiple-of-512 length / ZLP behavior; no test for non-timeout `USBError`
  propagation; no test for reset/reconnect behavior (there is no reconnect code).
- The `--cmd`/`getvar` >64-byte truncation warning path in CLI is untested.

## 9. Live-use risks on Windows + libusb

1. **Driver binding (WinUSB/libusbK)**: libusb on Windows can enumerate USB devices without a driver, but
   opening/handling requires the interface to be bound to **WinUSB** or **libusbK** (Zadig / custom INF).
   The docstring says the registry instance for `BKG00129482`/`18d1:4ee7` has driver service `WinUSB`, which
   would be sufficient (plus user access). If not bound (e.g. Windows generic driver, or an Android
   bootloader/adb driver), `usb.core.find` still sees the device, `set_configuration()` swallows the open
   error, and then `get_active_configuration()` raises an uncaught `USBError` traceback (or claim/write fails
   with EACCES/ENODEV/EBUSY). Installing a WinUSB/libusbK driver requires admin (Zadig run as admin);
   day-to-day use with an already-installed WinUSB INF normally does not.
2. **Hard-coded VID:PID 18d1:4ee7** — verify with `list` first. The design doc's descriptor template value
   is 18d1:d00d, so if the device actually enumerates as 4ee0/d00d/other, the client exits "not found"; there
   is no PID auto-scan or override flag.
3. **Default overflow fill 0x41**: pads the embedded command with 'A' to 64 bytes; getvar exact-match fails.
   Always pass `--fill 0` (or `--payload-file` with a proper NUL-terminated command) for the design shots.
4. **No ZLP**: `N % 512 == 0` (except `N == 0x1000000`) is refused; `download()` also lacks ZLP. Choose sizes
   with `N % 512 != 0`, or use `0x1000000`.
5. **Uncaught USBError / reset disconnect**: any libusb error other than a timeout raises a Python traceback
   out of the CLI (notably after `reboot*`/`continue`, or transient bus errors). `claim_interface` failure
   only warns. `overflow` timeout prints `<timeout>` and exits 0. There is no retry loop; for the live exploit
   run each shot as its own CLI call or wrap `FastbootProtocol` calls in try/except `usb.core.USBError`.
6. **Handle reuse after reset**: no `dev.reset()`, no dispose/close, no auto re-enumerate. In-process library
   use must drop the `FastbootRaw` object and construct a new one after a reset/re-enumeration; CLI use is
   safe because each invocation is a new process.
7. **Reply read size 256** (`read_response`) and 64-byte header read in `dump`: fine for ABL's ≤64-byte
   fastboot packets and 64-byte `UPLOAD_DATA` header, but a larger or fragmented transfer would desync.
8. **Sequence/timing on the overflow**: the arm (`getvar:max-download-size` reply) must complete before the
   oversized OUT is queued; `arm_first` is on by default. Each chunk write has a 15 s timeout; a 16 MiB shot is
   256 writes. If a short write occurs mid-shot the CLI raises `IOError` (traceback; device may remain armed).
9. **Endpoint selection** ignores `bmAttributes` (bulk vs interrupt) and requires interface 0/alt 0; fine for
   the known ABL descriptor (2 bulk EPs) but will pick wrong endpoints on a composite/multi-interface device.
10. **`dump` framing assumptions** (raw `UPLOAD_DATA` header + 0x8000 chunks, fallback `DATA` tag) are
    statically derived; use `--raw-log` for the first live dump to capture the actual packet stream.
11. **`getvar` failure exit code**: `getvar <name>` prints `(None, b'FAIL', ...)` and still exits 0;
    `getvar all` exits 1 on non-OKAY. `overflow` always exits 0 after the send if `read_response` returns.

## 10. Copy-paste CLI commands

From Git Bash on this host (run from the tools directory; venv python is required because pyusb/libusb are
only installed there):

```bash
cd /c/Users/Ignat/Downloads/Experiment/vsmart/root/tools
PY=./rawusb_venv/Scripts/python.exe

# 1. List USB devices (confirm vid=18d1 pid=4ee7 while the phone is in fastboot; no device is opened)
$PY fastboot_rawusb.py list

# 2. getvar all (INFO lines parsed, final OKAY required)
$PY fastboot_rawusb.py getvar all

# 3. getvar:version
$PY fastboot_rawusb.py getvar version

# 4. Raw overflow shot with explicit N and inline payload (N = 0x100010, command at offset 0, zero-filled,
#    64 KiB chunks; REQUIRES --i-understand-risk; prints arm reply + final reply). Use --fill 0, not 0x41.
$PY fastboot_rawusb.py overflow --size 0x100010 --cmd "getvar:version" --fill 0 --chunk 0x10000 -v --i-understand-risk

# 4b. Same with a prebuilt payload file (size derived from file length; optional --size must match; patches
#     are OFFSET:HEXBYTES applied after the file bytes; N must be in (0x100000,0x1000000] and N % 512 != 0
#     unless N == 0x1000000)
$PY fastboot_rawusb.py overflow --payload-file payload.bin -v --i-understand-risk
$PY fastboot_rawusb.py overflow --payload-file payload.bin --patch 0x100000:deadbeef -v --i-understand-risk

# 4c. No initial arm command (device already re-armed after a preceding reply)
$PY fastboot_rawusb.py overflow --size 0x100010 --cmd "getvar:version" --fill 0 --no-arm-first -v --i-understand-risk

# 5. Reset / reboot (raw command; the device disconnects right after OKAY — expect a possible USBError
#    traceback or a '<timeout>' reply depending on timing; then wait for re-enumeration and run list/getvar)
$PY fastboot_rawusb.py cmd reboot
$PY fastboot_rawusb.py cmd reboot-bootloader
$PY fastboot_rawusb.py cmd continue
```

PowerShell equivalent (same commands):

```powershell
cd C:\Users\Ignat\Downloads\Experiment\vsmart\root\tools
.\rawusb_venv\Scripts\python.exe fastboot_rawusb.py list
.\rawusb_venv\Scripts\python.exe fastboot_rawusb.py getvar all
.\rawusb_venv\Scripts\python.exe fastboot_rawusb.py getvar version
.\rawusb_venv\Scripts\python.exe fastboot_rawusb.py overflow --size 0x100010 --cmd "getvar:version" --fill 0 --chunk 0x10000 -v --i-understand-risk
.\rawusb_venv\Scripts\python.exe fastboot_rawusb.py overflow --payload-file payload.bin -v --i-understand-risk
.\rawusb_venv\Scripts\python.exe fastboot_rawusb.py cmd reboot
```

Notes for the operator: `cmd` is a raw command sender, so `reboot`/`reset` are simply `cmd reboot` (there is
no dedicated `reset` verb); the `overflow` subcommand refuses to run without `--i-understand-risk`; pass
`--fill 0` with `--cmd` for a clean command string; and run `list` first to confirm the enumerated VID/PID is
`18d1:4ee7`.
