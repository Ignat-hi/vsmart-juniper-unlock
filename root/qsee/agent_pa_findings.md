# Agent 3 findings — QSEECom shared-buffer physical address + non-TZ root paths

Workdir: `C:/Users/Ignat/Downloads/Experiment/vsmart`. Read-only device work; no block-device
writes, no reboot, no KGSL race re-run. Tracefs state restored after tests
(`scm_call_start/enable=0`, `tracing_on=0`).

## TL;DR

1. **Working PA leak (tested):** the kernel's `scm:scm_call_start` tracepoint prints the SCM
   call arguments. The QSEECom SEND_DATA SCM call carries the physical address of the
   command buffer as `args[1]` (`req_ptr`), computed by `__qseecom_uvirt_to_kphys()`.
   With the command at offset 0 of the ION sb, `args[1] == sb_phys`.
   Tested end-to-end in-process: `sb_phys = 0x5e454000`, `data_phys = sb_phys + 0x1000 =
   0x5e455000`. Identical `sb_phys` in 3 runs.
2. ION QSECOM heap (heap id 27) is a device-tree `DMA` heap backed by reserved-memory
   `qseecom_region@5e400000` (0x5e400000, size 0x1400000 → `[0x5e400000, 0x5f800000)`), so
   every sb PA is inside that carveout. Trace gives the exact address.
3. **KGSL primitive is NOT usable from a fresh process.** It exists only inside the process
   that won the race; the root daemon was forked before `gpu_setup` and closes the kgsl fd
   (fd 3..256). Using KGSL would mean re-running the race in a modified payload — unnecessary
   now, and it carries panic/reboot risk.
4. **Non-TZ root path survey:** `/dev/block/by-name/devinfo` → `/dev/block/sde39`,
   `brw------- root root`, `ro=0`, 4096 B (all zeros), SELinux Permissive, su context
   uid 0 / `u:r:kernel:s0` with full `init_cred` caps → root can open/write it (not tested
   for write). ABL fastboot command list captured (below).

---

## A. Physical address of the QSEECom shared buffer

### A.1 Recommended method: SCM tracepoint leak (verified)

Mechanism (msm-4.14 qseecom, `root/qsee/qseecom_8150.c`):

* `__qseecom_send_cmd()` builds `qseecom_client_send_data_64bit_ireq`:
  `args[0]=app_id`, `args[1]=req_ptr=__qseecom_uvirt_to_kphys(cmd_req_buf)`,
  `args[2]=req_len`, `args[3]=rsp_ptr=__qseecom_uvirt_to_kphys(resp_buf)`,
  `args[4]=rsp_len`, `args[5]=sglistinfo_ptr`, `args[6]=sglistinfo_len`; it calls
  `qseecom_scm_call2(SCM_SVC_TZSCHEDULER, 1, ...)` → `scm_call2_noretry()` →
  `trace_scm_call_start(x0, desc)` (drivers/soc/qcom/scm.c: `x0 = fn_id | SCM64_MASK`,
  `trace_scm_call_start(x0, desc)`).
* Trace event `scm/scm_call_start` (`include/trace/events/scm.h`) stores
  `x0`, `arginfo`, `args[10]`, `x5`, and prints:
  `func id=%#llx (args: %#x, %#llx, %#llx, %#llx, %#llx)` =
  `(x0, arginfo, args[0], args[1], args[2], x5)`.
  Third value after `(args:` is **args[1] = req_ptr (physical)**.
  (`x5` is the phys of the kzalloc'ed extra-arg buffer because arglen=7 > register args;
  that is why the printed 5th value is not rsp_ptr. args[3] is only in the raw record; not
  needed.)
* `__qseecom_uvirt_to_kphys(data, virt) = data->client.sb_phys + (virt -
  data->client.user_virt_sb_base)`. `sb_phys = sg_dma_address(new_sgt->sgl)` (first sg
  entry), `user_virt_sb_base = req.virt_sb_base` from SET_MEM_PARAM.
  With `cmd_req_buf == virt_sb_base` (offset 0), `req_ptr == sb_phys`.
* On this device `qseecom.whitelist_support` is true → SEND_DATA takes the 7-arg
  `QSEOS_CLIENT_SEND_DATA_COMMAND_WHITELIST` path (`arginfo=0x8887`, fn id `0x70000006`);
  arg layout for args[0..2] is identical.

Procedure (implemented in `root/qsee/pa_trace_test.c`, works in-process):

1. Normal QSEECom flow: open `/dev/qseecom`, GET_QSEOS_VERSION, APP_LOADED_QUERY
   (`keymaster64` → app_id=1, app_arch=0), ION_IOC_ALLOC heap `1<<27` len 0x4000, mmap,
   DMA_BUF_IOCTL_SYNC, SET_MEM_PARAM_REQ{virt_sb_base = mmap base, sb_len=0x4000}.
2. Save state, then `echo 1 > /sys/kernel/debug/tracing/events/scm/scm_call_start/enable`,
   `echo 1 > /sys/kernel/debug/tracing/tracing_on`, clear `trace`
   (`echo > /sys/kernel/debug/tracing/trace`). Note: on this device `tracing_on` was 0 by
   default — must be set to 1 or the ring buffer records nothing.
3. Send a first SEND_CMD_REQ (12-byte cmd `{0x202, addr=0, len=0x1000}`; the TA returns
   -15 at the sw-fuse gate anyway; addr=0 would be rejected harmlessly by the TA).
4. Read `/sys/kernel/debug/tracing/trace`, locate the `scm_call_start:` line whose
   TASK-PID column contains `-<getpid()> `, parse
   `(args: arginfo, a0, a1, a2, x5)`; validate `a0 == app_id (1)` and `a2 == cmd_req_len
   (12)`. `req_ptr = a1`, so `sb_phys = a1`, `data_phys = sb_phys + 0x1000`,
   `rsp_phys = sb_phys + 0x40`.
5. Put the 4KB payload in `base+0x1000`, set `cmd[1] = data_phys`, send the real
   SEND_CMD_REQ (0x202/0x203).
6. Restore `enable`/`tracing_on` to their previous values.

Observed (device run, pid 30634):

```
trace state before: enable=0 tracing_on=0
PHASE1 SEND_CMD r=0 errno=0 resp=00000000 00000000 fffffff1
TRACE_LINE:    pa_trace_test-30634 [003] .... 42538.838715: scm_call_start: func id=0x70000006 (args: 0x8887, 0x1, 0x5e454000, 0xc, 0xe8afd000)
PA_LEAK req_ptr(sb_phys)=0x5e454000 arginfo=0x8887 x5(extra_argbuf)=0xe8afd000
data_phys=0x5e455000 rsp_phys_expect=0x5e454040
sb_phys in qseecom carveout [0x5e400000..0x5f800000): yes
PHASE2 SEND_CMD addr=0x5e455000 r=0 errno=0 resp=00000000 00000000 fffffff1
```

Earlier runs: `qsee_test` (via `trace_scm_test.sh`) gave the same `0x5e454000` twice; the
keymaster HAL's own SEND_DATA call appeared alongside with `req_ptr=0x5e440000`
(`args: 0x8887, 0x1, 0x5e440000, 0x243, 0xc9cbb000`).

Why `data_phys = sb_phys + 0x1000` is exact:

* `qseecom_set_client_mem_param()` calls `qseecom_vaddr_map()` which sets
  `*sb_length = new_sgt->sgl->length` (first sg entry length) and rejects
  `if (len < req.sb_len)`. Our SET_MEM_PARAM with `sb_len=0x4000` returned 0 → the first
  sg entry covers ≥ 0x4000 contiguous physical bytes.
* The ION heap 27 is a `DMA` heap on reserved `shared-dma-pool` memory
  (`qseecom_region@5e400000`, `no-map`, size 0x1400000): the allocation is physically
  contiguous and the dmabuf mmap follows the sg in order; pages 0..3 are
  `sb_phys + 0*0x1000 .. +3*0x1000`.
* Consistency check: response written by TZ to `rsp_ptr = sb_phys + 0x40` showed up in
  user VA `base+0x40` → page 0 mapping agrees.

Integration into `qsee_test.c` (minimal): keep the existing flow; add the trace
enable/clear before the first SEND_CMD, send 0x202 with addr 0, parse trace for
`sb_phys`, set `cmd[1] = sb_phys + 0x1000`, then re-send. `pa_trace_test.c` in the same
directory is a ready reference implementation (compiled with
`../tools/zig-x86_64-windows-0.14.1/zig.exe cc -target aarch64-linux-musl -static -O2`).

### A.2 Leak channels checked (negative unless noted)

* `/proc/self/pagemap`: works for stack/anon pages as root (PFN visible, e.g.
  `810000000007a450`), but the ION `anon_inode:dmabuf` VMA gives **entry 0** (page not
  present) → unusable for the sb.
* `/sys/kernel/debug/dma_buf/bufinfo`: size/flags/mode/count/exp_name/attached devices
  only, no addresses. `dma_buf/dmaprocs`: names/sizes only.
* `/sys/kernel/debug/ion`: only `secure_heap_shrink`, `system_shrink`; no heap listings.
* dmesg: no PA prints from qseecom/ion (`pr_debug` compiled out: CONFIG_DYNAMIC_DEBUG not
  set). One `pr_err` prints phys req/rsp (`"32bit app %s PA exceeds 4G: req_ptr=%llx..."`)
  but requires `app_arch == ELFCLASS32`; keymaster64 reports app_arch=0 → not triggerable.
* `/proc/kallsyms` zeroed (`kptr_restrict=2`); no `/proc/kcore` (CONFIG_PROC_KCORE not
  set), no `/dev/mem`, no `/dev/kmem`.
* Kernel config (pulled from `/proc/config.gz`, saved to `root/device/config.gz`):
  `CONFIG_KPROBES` not set (no kprobe_events), `CONFIG_DYNAMIC_DEBUG` not set,
  `CONFIG_MODULE_SIG_FORCE=y` + `MODULE_SIG_ALL` (unsigned modules refused → no
  module route), no FUNCTION_TRACER (`CONFIG_FTRACE=y` but tracepoints only),
  `CONFIG_PAGE_OWNER=y` but no `/sys/kernel/debug/page_owner` file at runtime.
* tracefs events available: `scm`, `iommu`, `cma`, `kgsl`, `ion`, `kmem`, …:
  - `iommu:map` prints `iova`, `paddr`, `size` (SMMU devices only; ION not SMMU-mapped).
  - `cma:cma_alloc` prints `pfn` (only for CMA allocations; sb heap is a shared-dma-pool
    DMA heap, not CMA).
  - `kgsl:kgsl_mem_alloc/mem_map` print **gpuaddr** (GPU VA/IOVA, not phys).
  - `scm:scm_call_start` → the working leak.
* Heap / carveout facts from device tree:
  `/proc/device-tree/soc/qcom,ion/qcom,ion-heap@27`: `qcom,ion-heap-type = "DMA"`,
  `memory-region` phandle 0x89 = `/proc/device-tree/reserved-memory/qseecom_region@5e400000`
  `reg = 0x5e400000, 0x1400000` (compatible `shared-dma-pool`, `no-map`).
  Heap 25 = SYSTEM; heap 19 = DMA → `qseecom_ta_region`.
  `sb_phys` observed consistently 0x5e454000 for the 16KB qsee_test alloc; the HAL's
  buffer lives at 0x5e440000.

### A.3 Does the TA want the kernel phys address? Could a non-ION buffer be used?

* TA handler 0x202/0x203 passes `cmd[1]` (LE u32 at req+4) unchanged to
  `km_register_shared_buffer(addr, 0x1000)` → imported `qsee_register_shared_buffer(addr,
  0x1000)`, then `qsee_stor_read/write_sectors(addr, 0x1000, ...)` and
  `qsee_prepare_shared_buf_for_nosecure_read`. XBL uses the same command with its own
  shared-buffer pointer (XBL runs identity-mapped, VA == PA, 32-bit value), i.e. the TA
  expects a **physical/bus address** — exactly the value form the kernel passes to TZ as
  `req_ptr`/`rsp_ptr` (verified: TZ read our cmd from `0x5e454000`).
* Whether TZ validates that the registered range lies inside a region known to it
  (qseecom_region) cannot be observed until the sw-fuse gate is bypassed. The ION heap 27
  buffer is inside `qseecom_region` (the TZ-facing qseecom reserved carveout), so it is
  the correct region regardless.
* Non-ION buffer via SET_MEM_PARAM: the driver needs an fd accepted by `dma_buf_get()`
  (ION/dma-buf fd), so a plain anonymous buffer cannot be attached. `virt_sb_base` is
  only `access_ok()`-checked and stored (`user_virt_sb_base`); the kernel does not verify
  it is the dmabuf's mmap, and computes `sb_phys + (virt - user_virt_sb_base)` — so the
  VA↔phys relation is purely arithmetic. Not needed with the trace leak.
* Note: we did NOT verify TZ acceptance of `0x5e455000` — cmd 0x202/0x203 never reach
  `km_register_shared_buffer` because the sw-fuse check returns -15 first (agent 1 scope).

### A.4 KGSL primitive from a fresh process — assessment: not usable

* `gpu_read_page`/`gpu_read64`/`gpu_write64` in `root/exploit/vsmart_kgsl_root.c` operate
  on **GPU VA** (kgsl SMMU/iommu space, e.g. `UAF_START=0x7001ff000`) via CP_MEM_TO_MEM /
  CP_MEM_WRITE. They do not take physical addresses.
* Arbitrary-physical access only exists inside the race-winning process: the race leaves
  a dangling GPU mapping; after task spray/mmap spray the freed GPU page-table page is
  reclaimed as a PTE page (`pt_candidate`), reachable at GPU VA `candidate->gpu_va`
  (detected by scanning the UAF range for the mmap-spray PTE pattern). Then
  `gpu_write64(gpu, candidate->gpu_va + 8, (original & ~pfn_mask) | (phys & pfn_mask) |
  0x400)` rewrites a PTE; `mprotect(target, PAGE_SIZE, PROT_READ|PROT_WRITE)` + memcpy
  reads/writes the mapped physical page (`disable_selinux_via_pagetables()`).
* The surviving root daemon (pid 14354, `vsmart_rootd`) cannot use it: `spray_tasks()`
  forks all spray children (line ~1243) **before** `gpu_setup()` (~1247) and
  `create_mmap_spray()` (~1263), so the daemon never had the GPU state; `selected_child`/
  `run_root_daemon` close fds 3..256 (kgsl fd `kept_fd` included). The exploit parent
  exits (closes kgsl → context/MMU torn down) and restores the PTE it used.
* A fresh process opening `/dev/kgsl-3d0` gets its own fresh kgsl context/page table
  containing only its own gpuobjs (SMMU-enforced) — no arbitrary phys read/write.
* To use KGSL anyway one would have to re-run the race in a modified `vsmart_kgsl_root.c`
  in a new process: after a `pt_candidate` is found, rewrite its PTE to map pages of the
  qseecom carveout and scan for a marker placed in the sb (`20 MB / 4 KB = 5120 pages`,
  or walk page tables from a known phys anchor via the same PTE mapping), then perform the
  QSEECom flow inside that process. Risk: failed race can wedge KGSL / panic / reboot
  (root lost until re-exploited via adb). Not recommended — the tracepoint leak is exact
  and needs no kernel bug.

---

## B. Non-TZ root paths survey

### B.1 Block devices / devinfo

* `/dev/block/by-name/devinfo` → `/dev/block/sde39`: `brw------- root root`, 259:25,
  `/sys/class/block/sde39/ro = 0`, `size = 8` (8 × 512 = 4096 bytes).
* Read as root via `juniper_root su -c 'dd if=/dev/block/by-name/devinfo bs=4096 count=1'`
  → 4096 zero bytes (confirms prior finding).
* SELinux is Permissive; the su broker/daemon runs uid 0 in context `u:r:kernel:s0` with
  `init_cred` caps (`0000003fffffffff`, includes CAP_SYS_ADMIN/CAP_SYS_RAWIO). So a write
  open of sde39 is permitted in principle; **not written** (read-only survey).
* Other by-name nodes present: `misc→sda3`, `frp→sda5`, `persist→sda2`, `oeminfo→sda10`.

### B.2 ABL fastboot commands (strings in `root/firmware/abl_unpacked2/abl_pe.efi`)

Command strings (offsets): `flashing get_unlock_ability` 0x51fe6, `flashing unlock`
0x52009, `flashing lock` 0x52019, `set_active` 0x51fdb, `erase:` 0x51fd2, `flash:` 0x52002,
`getvar:` 0x5298d, `download:` 0x52995, `continue` 0x52952, `reboot-recovery` 0x5295b,
`reboot-fastboot` 0x5296b, `reboot-bootloader` (0x5297b/0x52980 overlap), `vsm getinfo`
0x52861, `vsm get-session` 0x5286d, `vsm get-session-status` 0x5287d, `vsm unlock`
0x52894, `vsm lock` 0x5289f, `vsm disable-verity` 0x528a8, `vsm get-log` 0x528bb,
`vsm erase` 0x528c7, `oem enable-charger-screen` 0x528d1, `oem disable-charger-screen`
0x528eb, `oem off-mode-charge` 0x52906, `oem select-display-panel` 0x5291a,
`oem device-info` 0x52933, `oem get_bk_log` 0x52943. Also OEM repair routines
(`oem_repair_read_mmc`, `oem_repair_write_mmc` strings at 0x4f346/0x4f378/0x4f3aa).

Notable messages near the dispatch strings: `permission denied, auth needed.` (0x5281c),
`unknown command` 0x52851, `IsAllowUnlock is %d` 0x52acc, `Flashing is not allowed in
Lock State` 0x52b30, `Flashing is not allowed for Critical Partitions` 0x52b56,
`Erase is not allowed in Lock State` 0x520eb, `Slot Change is not allowed in Lock State`
0x521a3, `Device unlocked: %a` 0x538c2, `Device critical unlocked: %a` 0x538d6,
`Unable set the unlock value: %r`, `Unable set the unlock critical value: %r`.

getvar subkeys: `partition-type`, `max-download-size`, `is-userspace`, `product`,
`serialno`, `secure`, `variant`, `logical-block-size`, `erase-block-size`,
`version-bootloader`, `version-baseband`, `battery-voltage`, `battery-soc-ok`,
`charger-screen-enabled`, `hw-revision`, `parallel-download-flash`, `model-name`,
`support-erase-frp`.

No `oem unlock` command exists in the table; nothing in the list bypasses the
`vsm unlock` auth requirement (agent 2 scope: vsm protocol / XBL devinfo path).

---

## Files produced / touched

* `root/qsee/agent_pa_findings.md` — this report.
* `root/qsee/pa_trace_test.c` — standalone in-process PA-leak test (tracepoint parse).
  Built binary `root/qsee/pa_trace_test`, pushed to `/data/local/tmp/pa_trace_test`.
* `root/qsee/trace_scm_test.sh` — shell demo (enable trace → run qsee_test → dump trace),
  pushed to `/data/local/tmp/trace_scm_test.sh`.
* `root/device/config.gz` — device `/proc/config.gz` (34983 bytes) pulled via root.
* Existing files (`qsee_test.c`, exploit, etc.) not modified. Device state restored
  (tracepoint disabled, tracing_on=0); no block device written; no reboot.
