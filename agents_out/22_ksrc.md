# 22 — Kernel source and related kernel artifacts (`root/ksrc`, config, firmware, dump)

Inspection date: 2026-12-20. Read-only; no adb, no phone access, no subagents. All paths relative to
`C:\Users\Ignat\Downloads\Experiment\vsmart` unless absolute.

## TL;DR

* **No extracted Linux kernel source tree for the device (4.14.117-perf+) exists in the workspace.**
  There are no `arch/`, `drivers/`, `Makefile`, `Kbuild`, `*.dts`, `*.dtsi` or `*defconfig*` files from a
  kernel tree on disk (a full workspace search outside `apps/` and the zig toolchain found 0 dts/dtsi files
  and no kernel `Makefile`).
* `root/ksrc` is **not a tree**: 14 flattened files, 221,534 B content (241 KB on disk), 8,726 lines.
  Only **9 are usable** reference copies of Linux 4.14 arm64 / core / SELinux source. The other 5 are
  failed downloads: 4 `a14_*` files are 2 bytes each (`34 e4`), and `include_linux_thread_info.h` (313 B)
  is a GitHub HTTP 429 rate-limit HTML page.
* No README/notes accompany `ksrc`. Content has no Qualcomm/Android/CAF vendor markers; it is generic
  4.14 source (headers/code for `thread_info`, `uaccess`, `memory`, `processor`, `sched`, `kaslr`,
  `selinux`). It was fetched on 2026-12-17 06:10–06:50 during the temp-root exploit work and is cited in
  `root/exploit/cred_refcount_analysis.md:248` (`local ksrc/arch_arm64_include_asm_memory.h`).
* `root/qsee/tree.txt` is a **path listing only** (2,785,443 B, 74,732 lines) of a full 4.14-era
  Qualcomm/OnePlus SM8150 kernel tree (guacamole dts, `OP-fg-batterydata`, `techpack/`, `coretech/`).
  It lists `arch/arm64/configs/vendor/trinket_defconfig` and 84 `trinket*` dts/dtsi entries, **but no
  juniper entries**, and the tree contents are not on disk.
* **No defconfig is present locally.** `config.gz` is the device's running-kernel `/proc/config.gz`
  (IKCONFIG), not a source defconfig. It is duplicated as plain text in `root/dump/dump_config.txt` and
  `root/dump/device_config.txt`.
* **No juniper DTS sources are present locally** — only compiled DTB/DTBO blobs (`07.dtb` is the
  336,057 B `qcom,trinket` DTB; 9-blob order matters because ABL reports `dtb_idx=7`).
* **TWRP does not need kernel sources**: `device_tree_juniper` uses the stock prebuilt kernel
  (`TARGET_PREBUILT_KERNEL := $(DEVICE_PATH)/prebuilt/Image.gz`), prebuilt DTB image dir, and prebuilt
  `dtbo.img`; there is no `TARGET_KERNEL_SOURCE`/`TARGET_KERNEL_CONFIG`. Offline
  `verify_device_tree.py` passes 52/52 checks.
* **Fastboot/ABL exploit does not use kernel source**: ABL is a UEFI PE (`root/firmware/abl_unpacked2/abl_pe.efi`)
  analysed statically in `root/abl_dec/`. Kernel artifacts matter for the boot/AVB image layout (what ABL
  verifies and what an unlocked device will accept) and for the in-kernel KGSL temp-root exploit
  (`root/exploit/vsmart_kgsl_root_v3.c`), which uses the vmlinux symbol tables and `ksrc` reference files.

## 1. `root/ksrc` inventory (14 files, no README, no `.git`)

Usable (9 files, 221,213 B, 8,726 lines total across dir):

| file | bytes | lines | content |
|---|---:|---:|---|
| `arch_arm64_include_asm_memory.h` | 9,405 | 310 | `arch/arm64/include/asm/memory.h` — `VA_BITS`, `PAGE_OFFSET`, `KIMAGE_VADDR`, `VMEMMAP_START`, `__virt_to_pgoff`, `virt_to_page`, `kimage_voffset` |
| `arch_arm64_include_asm_processor.h` | 5,568 | 221 | `arch/arm64/include/asm/processor.h` |
| `arch_arm64_include_asm_thread_info.h` | 3,807 | 119 | `arch/arm64/include/asm/thread_info.h` — `struct thread_info`, `addr_limit`, `TIF_*` flags |
| `arch_arm64_include_asm_uaccess.h` | 9,913 | 365 | `arch/arm64/include/asm/uaccess.h` — `KERNEL_DS`/`USER_DS`, `get_fs`/`set_fs` via `current_thread_info()->addr_limit` |
| `arch_arm64_kernel_kaslr.c` | 5,800 | 189 | `arch/arm64/kernel/kaslr.c` |
| `include_linux_sched.h` | 48,863 | 1,731 | `include/linux/sched.h` — `struct task_struct`, `CONFIG_THREAD_INFO_IN_TASK` branches |
| `selinux_security.h` | 8,522 | 281 | `security/selinux/include/security.h` |
| `selinux_selinuxfs.c` | 44,507 | 1,942 | `security/selinux/selinuxfs.c` (writes `/sys/fs/selinux/enforce`) |
| `selinux_services.c` | 84,828 | 3,567 | `security/selinux/ss/services.c` |

Failed / unusable (5 files, 321 B):

| file | bytes | status |
|---|---:|---|
| `a14_arch_arm64_include_asm_thread_info.h` | 2 | bytes `34 e4`; failed download (mtime 06:14) |
| `a14_arch_arm64_include_asm_uaccess.h` | 2 | same |
| `a14_include_linux_sched.h` | 2 | same |
| `a14_include_linux_thread_info.h` | 2 | same |
| `include_linux_thread_info.h` | 313 | GitHub rate-limit page: `429: This request was rate-limited due to too many requests from your network...` (mtime 06:11) |

Provenance and nature:

* Flattened path names, per-file mtimes 2026-12-17 06:10–06:50 (same session as `root/CVE-2023-33107`,
  `root/OnePlus7P_4.14_Jailbreak` at 05:10 and the KGSL root exploit work).
* The 429 page proves at least one fetch was from GitHub raw/API and was rate-limited; `a14_*` names suggest
  a second (probably Android-14/GKI) fetch attempt that also failed.
* No vendor strings (`Android`, `Qualcomm`, `The Linux Foundation`, `CAF`) in any usable file; content is
  vanilla 4.14 structure (`CONFIG_THREAD_INFO_IN_TASK`, `TIF_FSCHECK`, `addr_limit`, 39-bit `VA_BITS`
  macros in `memory.h` consistent with `CONFIG_ARM64_VA_BITS=39`).
* **Not** an official Vsmart/juniper source drop and **not** extracted from the device; it is reference
  material for struct/macro layouts used by the KGSL UAF temp-root exploit (task_struct reclaim, addr_limit,
  KASLR `kimage_voffset`/`memstart_addr`, SELinux inode/`selinux_enforcing`). It is not a buildable subset:
  no `cred.h`, `fs.h`, `mm.h`, KGSL driver, linker scripts or Makefiles.

## 2. Kernel config artifacts

| artifact | size | sha256 | notes |
|---|---:|---|---|
| `config.gz` | 34,983 B (gz) | `7119636e9d9863f9078980ecdf40116fc9389ceb3346dad639e9d15a8b9e6300` | gzip; 156,165 B plain; gzip header "from Unix" |
| `root/device/config.gz` | 34,983 B | `7119636e...` same | device-dumped copy |
| `root/dump/dump_config.txt` | 156,165 B | `d3118ee9c8f5a6a0fb4590f14a863beb485b9afeea2d17eb3d4d00a15b7160b4` | plain text, byte-identical to `gzip -dc config.gz` |
| `root/dump/device_config.txt` | 156,165 B | `d3118ee9...` same | duplicate of `dump_config.txt` |

Content: `# Linux/arm64 4.14.117 Kernel Configuration`, 5,868 lines, produced by `CONFIG_IKCONFIG=y` +
`CONFIG_IKCONFIG_PROC=y` (the running kernel's config, not a `*_defconfig`). Key options verified:

* Identity/platform: `CONFIG_LOCALVERSION="-perf"`, `CONFIG_LOCALVERSION_AUTO` unset, `CONFIG_ARCH_QCOM=y`,
  `CONFIG_ARCH_TRINKET=y`, `CONFIG_PINCTRL_TRINKET=y`.
* Layout/hardening: `CONFIG_ARM64_VA_BITS=39`, `CONFIG_PGTABLE_LEVELS=3`, `CONFIG_THREAD_INFO_IN_TASK=y`,
  `CONFIG_RANDOMIZE_BASE=y`, `CONFIG_UNMAP_KERNEL_AT_EL0=y`, `CONFIG_ARM64_SW_TTBR0_PAN=y`,
  `CONFIG_ARM64_UAO=y`, `CONFIG_ARM64_PAN` unset, `CONFIG_VMAP_STACK=y`, `CONFIG_SLUB=y`,
  `CONFIG_SLAB_FREELIST_RANDOM=y`, `CONFIG_SLAB_FREELIST_HARDENED=y`, `CONFIG_HARDENED_USERCOPY=y`,
  `CONFIG_STRICT_KERNEL_RWX=y`, `CONFIG_MODULE_SIG=y` + `CONFIG_MODULE_SIG_FORCE=y` (SHA-512),
  `CONFIG_DEBUG_INFO=y`, `CONFIG_KALLSYMS=y` + `CONFIG_KALLSYMS_ALL=y`.
* SELinux: `CONFIG_SECURITY_SELINUX=y`, `CONFIG_SECURITY_SELINUX_DEVELOP=y`,
  `CONFIG_DEFAULT_SECURITY_SELINUX=y`; `CONFIG_SECURITY_SELINUX_DISABLE` unset.
* Ramdisk: `CONFIG_RD_GZIP=y`, `CONFIG_RD_BZIP2=y`, `CONFIG_RD_LZMA=y`, `CONFIG_RD_LZ4` unset
  (TWRP ramdisk must be gzip; matches `BOARD_RAMDISK_USE_LZ4 := false`).
* Drivers: `CONFIG_QSEECOM=y`, `CONFIG_ION=y` (`ION_SYSTEM_HEAP` unset), `CONFIG_MODULES=y`.

## 3. Firmware and dump artifacts (`root/firmware`, `root/dump`)

No kernel source in either directory (`find` for `*.c/*.h/*.dts/Makefile` under them returned nothing);
only images, symbolized vmlinux ELFs, OTA zips and extracted bootloader blobs (ABL/XBL/TZ).

| artifact | size | sha256 / identity |
|---|---:|---|
| `root/firmware/boot.img` | 67,108,864 B | A5 boot image (header v2) |
| `root/firmware/boot_kernel.bin` | 11,394,799 B | gzip kernel; sha `d5c73d254f0236f21d81117724fe5533738f1c1d76d4c881621b10c018ca8767`; identical to `device_tree_juniper/prebuilt/Image.gz` |
| `root/firmware/boot_kernel.raw` | 32,981,504 B | ARM64 `Image` ("4K pages"); sha `e1eb1fccbf3b06649cfda8ffbaa46fb8d80a533a8a39b830984ae397120731ea` |
| `root/dump/kernel.bin` | 11,396,501 B | gzip kernel (A3 build) |
| `root/dump/kernel.raw` | 32,981,504 B | ARM64 `Image`; sha `6b80e645c069f73e2b49596cc99c9cc4651f50ebbe564958cc2c2b33a0ca399c` |
| `root/firmware/vmlinux_a5.elf` | 38,262,185 B | ELF64 aarch64, 111,397 symbols; sha `db9623d0f9d3e9be141131762e8709135301466019e9cf0c3bea778adce37903` |
| `root/dump/vmlinux.elf` | 38,261,930 B | ELF64 aarch64, 111,392 symbols; sha `92763f03f4c555aae714232676b4afbb2fb2682828ac89739f68cde9bee232cf` |

Kernel version strings in the raw Images:

* A5 (`root/firmware/boot_kernel.raw`, device build `V441E_RUS_U_A5_201208`):
  `Linux version 4.14.117-perf+ (vsmart@vsm-build-svr09-pp) (clang version 8.0.12 for Android NDK) #1 SMP PREEMPT Tue Dec 8 18:34:52 +07 2020`
* A3 (`root/dump/kernel.raw`, open build `V441A_OPN_U_A3_201022`):
  `Linux version 4.14.117-perf+ (vsmart@VSM-BUILD-SVR23) (clang version 8.0.12 for Android NDK) #1 SMP PREEMPT Wed Oct 21 21:00:51 +07 2020`

Both `vmlinux*.elf` are reconstructed kernel ELFs (8 sections; entry `0xffffff8009a00538`):
NULL, `.kernel` (27,636,760 B @ `0xffffff8008080000`), `.kernel2` (2,906,320 B @ `0xffffff8009d2e930`),
`.bss` (16,777,216 B @ `0xffffff8009ff4200`), `.symtab`, `.strtab`, `.shstrtab`, `.rela.dyn`.
**They carry a full symbol table but no `.debug_*` sections** — despite `CONFIG_DEBUG_INFO=y` in the config,
there is no DWARF source-level debug info in these ELFs. Symbols match the exploit's hardcoded addresses in
`root/firmware/vmlinux_a5.elf`: `_text=0xffffff8008080000`, `commit_creds=0xffffff80080e5290`,
`prepare_kernel_cred=0xffffff80080e55c8`, `memstart_addr=0xffffff80097dc098`,
`kimage_voffset=0xffffff80097dc0a8`, `init_task=0xffffff8009e1c800`, `init_cred=0xffffff8009e2db00`,
`selinux_enforcing=0xffffff800a92c000` (all match `*_NOKASLR` defines in `root/exploit/vsmart_kgsl_root_v3.c`).

Other files in `root/firmware`: `abl.elf`, `abl_unpacked/`, `abl_unpacked2/`, `xbl.elf`, `xbl_config.elf`,
`xbl_unpack/`, `imagefv.elf`, and OTA zips (`google_ota_673c346d.zip`, `update.zip`,
`Vsmart_Joy_4_Qual_3.0_OTA.zip`) — bootloader/firmware payloads, not kernel source.

## 4. `root/qsee/tree.txt` — full-tree path listing (not a tree)

* Size 2,785,443 B, 74,732 lines; mtime 2026-12-17 09:35; no header or URL. Lists paths only.
* Shape: full Qualcomm msm-4.14-era kernel tree — top-level `AndroidKernel.mk`, `Makefile`, `Kbuild`,
  `build_kernel.sh`, `coretech/`, `techpack/`, `arch`, `drivers`, `include`, `security`, `sound`, `tools`,
  `virt`, `ramdisk`, `verity_dev_keys.x509`, `version`, etc. Includes OnePlus SM8150/vendor content
  (`arch/arm64/boot/dts/qcom/guacamole*.dts*`, `OP-fg-batterydata-*.dtsi`) alongside shared CAF trinket files.
* Trinket-related entries:
  * `arch/arm64/configs/vendor/trinket_defconfig` and `trinket-perf_defconfig` (lines 12679–12680);
    also `arch/arm/configs/vendor/trinket_defconfig` and `trinket-perf_defconfig` (8878–8879).
  * 84 `trinket*` entries under `arch/arm64/boot/dts/qcom/` (e.g. `trinket.dts`, `trinket.dtsi`,
    `trinket-qrd.dts`, `trinket-qrd.dtsi`, `trinket-idp*`, `trinket-ion.dtsi`, `trinket-pinctrl.dtsi`,
    `trinket-sde*.dtsi`, `trinket-usb.dtsi`, `trinket-regulator.dtsi`, `trinket-thermal*.dtsi`,
    `trinket-gpu.dtsi`, `trinket-wcd.dtsi`, `trinket-audio*.dtsi`, plus `sm6150-interposer-trinket*`).
    Total `arch/arm64/boot/dts/qcom/` entries: 829.
  * **No `juniper`, `sm6125`, `xiaomi` or `ginkgo` entries** anywhere in the listing.
* The tree itself is **not** on disk; only seven files pulled from it exist in `root/qsee/`:
  `ion.c`, `ion_heap.c`, `ion_system_heap.c`, `task_mmu.c`, `qcom_scm-64.c`, `scm.c`, `qseecom_8150.c`
  (plus `msm_ion.h`, `qseecom.h`, `qseecom_kernel.h`, `qcom_scm-64.c` etc.) — kernel driver references for
  the QSEE/SCM/ION work, not a source tree.
* No notes in the workspace record the exact repo/tag `tree.txt` was listed from.

## 5. Juniper device-tree sources and blobs

* **DTS sources for juniper: none locally.** 0 `*.dts`/`*.dtsi` files in the entire workspace.
* Compiled artifacts only:
  * `refs/_dtb.bin` — 512,494 B, sha `1fd9acf560d9fcee2ec79fdd9f7c747b92d473e8a9fe65afffe61cb3d3eeacc8`
    (exact boot.img dtb region).
  * `refs/_dtb_split/00.dtb … 08.dtb` — `07.dtb` (336,057 B) is the `qcom,trinket` DTB; order must be kept
    (`androidboot.dtb_idx=7`); concat sha equals `_dtb.bin`.
  * `refs/_dtbo_trimmed.img` — 117,968 B, sha `79b1fa6a6b89c9d962a331894612312fedc73d71130e4489997fbac28a8b4498`;
    `refs/_dtbo.img` — full 25,165,824 B partition image.
  * Byte-identical copies in `device_tree_juniper/prebuilt/dtb/00..08.dtb`, `prebuilt/dtbo.img`,
    `prebuilt/Image.gz` (hashes verified; concat of prebuilt dtbs == `_dtb.bin`).
  * `device_tree_extracted/configs/dt_*` holds runtime DT properties (compatible `qcom,trinket-qrd`,
    `qcom,trinket`, `qcom,qrd`; `msm-id` 394,0; `board-id` 11,0).
* Decompiled DTS text available upstream (per `refs/web_research_juniper.md`, not fetched here):
  `THE-Neutron/vsmart_juniper_dump` has `bootdts/08_dtbdump_Qualcomm_Technologies,_Inc._TRINKET_SoC.dts`
  (425,667 B) and `dtbodts/01_dtbdump_qcom,trinket-qrd.dts` (185,599 B); the same repo has `bootRE/ikconfig`
  (156,165 B) matching `config.gz`. Local `refs/web_research_juniper.md` explicitly concludes no public
  Vsmart trinket/SM6125 kernel source exists; closest upstream base is `LineageOS/android_kernel_xiaomi_sm6125`
  (`lineage-17.1`).

## 6. `device_tree_juniper` kernel references (TWRP)

* `BoardConfig.mk` lines 95–112:
  * `TARGET_PREBUILT_KERNEL := $(DEVICE_PATH)/prebuilt/Image.gz` (comment: stock 4.14.117-perf+ gzip kernel
    from boot.img verbatim; `prebuilt/Image.gz` = `root/firmware/boot_kernel.bin`, sha `d5c73d...`).
  * `BOARD_KERNEL_IMAGE_NAME := Image.gz`, `BOARD_KERNEL_BASE := 0x00000000`,
    `BOARD_KERNEL_PAGESIZE := 4096`, `BOARD_KERNEL_OFFSET := 0x00008000`, `BOARD_RAMDISK_OFFSET := 0x01000000`,
    `BOARD_KERNEL_TAGS_OFFSET := 0x00000100`, `BOARD_DTB_OFFSET := 0x01f00000`,
    `BOARD_BOOTIMG_HEADER_VERSION := 2`, `BOARD_KERNEL_CMDLINE` (console, memcg, swiotlb, earlycon, etc.).
  * `BOARD_INCLUDE_DTB_IN_BOOTIMG := true`, `BOARD_PREBUILT_DTBIMAGE_DIR := $(DEVICE_PATH)/prebuilt/dtb`,
    `BOARD_INCLUDE_RECOVERY_DTBO := true`, `BOARD_PREBUILT_DTBOIMAGE := $(DEVICE_PATH)/prebuilt/dtbo.img`,
    `BOARD_KERNEL_SEPARATED_DTBO := true`, `BOARD_RAMDISK_USE_LZ4 := false`.
  * **No `TARGET_KERNEL_SOURCE`, no `TARGET_KERNEL_CONFIG`, no kernel build** anywhere in the device tree.
* `README_BUILD.md`: documents "Kernel: reuse the stock 4.14.117-perf+ gzip kernel from boot.img verbatim",
  prebuilt provenance/hash table, "DTBs were copied, not regenerated", and manual `mkbootimg.py` repack
  fallback with the same prebuilts. A TWRP 12.1 build only needs the Android/TWRP manifest tree plus this
  device tree and `device/qcom/twrp-common`; kernel sources are not synced or compiled.
* Offline check run read-only: `python -I -B verify_device_tree.py` in `device_tree_juniper` →
  **52 checks, 52 passed, 0 failed, exit 0** (includes prebuilt hashes vs `root/firmware/boot_kernel.bin`,
  `refs/_dtb_split/`, `refs/_dtbo_trimmed.img`, `refs/_dtb.bin`).
* No TWRP source tree or kernel tree exists in WSL either: `agents_out/wsl1_list.txt` (2026-12-20 03:31)
  reports no WSL distributions installed, and `wsl_after_reboot.log` shows repeated
  `WSL_E_DISTRO_NOT_FOUND` probe failures.

## 7. Relevance

### TWRP build

* **No kernel source is required.** The build uses stock prebuilt `Image.gz`, prebuilt 9-blob DTB directory
  and prebuilt dtbo table; the only kernel-side constraints come from the config/stock header:
  `CONFIG_RD_GZIP=y` and no LZ4 ramdisk support → recovery ramdisk must be gzip (`BOARD_RAMDISK_USE_LZ4 := false`,
  gate on `1f 8b 08`); DTB ordering (`07.dtb` = trinket, `dtb_idx=7`) must be preserved; header v2 layout
  (kernel 11,394,799 B @0x1000, ramdisk @0xadf000, recovery_dtbo 117,968 B, dtb 512,494 B @0x01f00000,
  os_version 0x1400014c) must match stock recovery for ABL.
* Kernel source would only matter if compiling a custom kernel; no juniper/trinket Vsmart source exists
  locally or publicly. The generic `root/qsee/tree.txt` listing is only a pointer to where trinket defconfigs
  and DTS files live in a CAF/OnePlus 4.14 tree, not usable source and not juniper-specific.

### Fastboot/ABL exploit

* **The ABL exploit itself does not need kernel source.** It targets `abl_pe.efi` (UEFI/EDK2 PE, unpacked from
  `root/firmware/abl.elf` into `abl_unpacked2/`), analysed in `root/abl_dec/` (e.g.
  `agent_exploit_design.md`: fastboot download-buffer heap overflow → device-info unlock byte `0x6A985`;
  `agent_fastboot_reach_findings.md`: 25-command dispatch/gate matrix). Host tooling is
  `root/tools/fastboot_rawusb.py` and `build_overflow_payload.py`. None of this reads the kernel tree.
* Kernel artifacts are relevant at the boot chain boundary:
  * ABL `continue` runs `LoadImageAndAuth` (AVB) and QSEECom KeyMaster; `vbmeta` carries descriptors for
    `recovery`, `boot`, `dtbo`, `vbmeta_system`, `vendor`. Any TWRP/recovery image to be flashed after unlock
    must match the stock boot format (header v2, gzip kernel, dtb region, dtbo table, cmdline) and/or disable
    verity — values all captured in `BoardConfig.mk` and `refs/stock_recovery_notes.md` from these artifacts,
    not from source.
  * The pre-unlock in-kernel temp root (KGSL UAF, CVE-2023-33107, `root/exploit/vsmart_kgsl_root_v3.c`) is
    what supplies read access to the locked phone (partition backups, `config.gz`, dmesg). It relies on the
    symbolized vmlinux ELFs (`init_task`, `init_cred`, `selinux_enforcing`, `kimage_voffset`, `memstart_addr`
    addresses confirmed in `.symtab`) and on `ksrc` for structure/macro reference (`struct task_struct`,
    `thread_info`/`addr_limit`, `memory.h` `__virt_to_pgoff`/`virt_to_page`, `kaslr.c`, SELinux internals).
    `cred_refcount_analysis.md` explicitly relies on `ksrc/arch_arm64_include_asm_memory.h`.
* Caveats: `ksrc` is generic upstream 4.14 reference material (and 5/14 files failed to download), not the
  vendor source; all runtime offsets were validated against the dumped `vmlinux.elf`/`vmlinux_a5.elf` and
  device dmesg instead. No kernel source tree, defconfig, or DTS source exists locally to build from.
