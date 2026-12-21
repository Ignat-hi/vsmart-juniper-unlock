# juniper prebuilts — exact sources, sizes, sha256

Everything below is staged into `prebuilts/kernel/` by `prebuilts/stage_prebuilts.sh`
(never committed; `prebuilts/kernel/.keep` only). Paths are relative to the workspace
root `C:\Users\Ignat\Downloads\Experiment\vsmart` (WSL: `/mnt/c/Users/Ignat/Downloads/Experiment/vsmart`).

## 1. Kernel — `prebuilts/kernel/Image.gz`

| | |
|---|---|
| source | `agents_out/_r3_103/Image.gz` |
| size | 11,035,191 B |
| sha256 | `94e9d8dfaed9b9f8d6729048a55bae77c44c25ced33db33d8e068e6ee21f69da` |
| format | gzip (1f 8b 08 00) of a 30,843,392 B ARM64 `Image` (`MZ` magic); `kernelrelease` `4.14.117-perf+` |
| build | R3-103 combined v2 = ginkgo-q-oss 4.14.117 `@82e7d595` + R3-53 touch + R3-71 NFC `sec_nfc` + R3-79 MODULE_SIG_FORCE off + R3-55 ABI header repair (`agents_out/_r3_103/evidence.txt`; `sha256sums.txt` lists this hash) |
| BoardConfig | `TARGET_PREBUILT_KERNEL := $(DEVICE_PATH)/prebuilts/kernel/Image.gz`; `BOARD_KERNEL_IMAGE_NAME := Image.gz`; `BOARD_BOOTIMG_HEADER_VERSION := 2` |

Not to be used: `agents_out/r3_79` Image.gz `aaaa56b165e054d65d54542ae1bdcde328bc8975d628f6f64927018222a08cb4`
(superseded); `device_tree_juniper/prebuilt/Image.gz` `d5c73d25…` (stock boot kernel).

## 2. DTBO table — `prebuilts/kernel/dtbo.img`

| | |
|---|---|
| source | `device_tree_juniper/prebuilt/dtbo.img` (byte-identical to `refs/_dtbo_trimmed.img`) |
| size | 117,968 B |
| sha256 | `79b1fa6a6b89c9d962a331894612312fedc73d71130e4489997fbac28a8b4498` |
| format | DTBO table: big-endian header, magic `0xd7b7ab1e`, `total_size` 117,968, 1 entry |
| raw origin | first 117,968 B of stock `dtbo` partition `refs/_dtbo.img` (25,165,824 B = 49,152 sectors = `BOARD_DTBOIMG_PARTITION_SIZE`); stock partition = this table + AVB0 vbmeta footer at 118,784 + zeros. Tree has `BOARD_AVB_ENABLE := false` → trimmed table used |
| BoardConfig | `BOARD_PREBUILT_DTBOIMAGE := $(DEVICE_PATH)/prebuilts/kernel/dtbo.img`; `BOARD_INCLUDE_RECOVERY_DTBO := true` (→ `mkbootimg --recovery_dtbo`); `BOARD_KERNEL_SEPARATED_DTBO := true` (inert in the prebuilt-kernel branch) |

## 3. Boot DTBs — `prebuilts/kernel/dtb/00.dtb` … `08.dtb`

Source: `device_tree_juniper/prebuilt/dtb/` (= `refs/_dtb_split/`); the 9 files
concatenated in name order equal `refs/_dtb.bin` / `agents_out/_keycheck/boot_dtb.bin`:
512,494 B, sha256 `1fd9acf560d9fcee2ec79fdd9f7c747b92d473e8a9fe65afffe61cb3d3eeacc8`
(stock boot.img dtb section). All have FDT magic `d00dfeed`.

| file | size (B) | sha256 |
|---|---:|---|
| 00.dtb | 54,743 | `b9157f69ca534ee022aeab18f00fc61b345c06372189af7cad1c7bf84ece04c1` |
| 01.dtb | 33,269 | `073fb1995bc30c53d9db6f0a702b8c9e61a1bf626cea7e23f33a5d7a29db5c42` |
| 02.dtb | 4,065 | `c870adec605c0109630d34f4f5207655c09bdb58f382278f5891587faa8955c6` |
| 03.dtb | 46,749 | `75df380a33f37803e360c7c25f181ae57a4dacdd6e1e22061470edbef0f76b97` |
| 04.dtb | 5,306 | `daac83fa3cf8e5ca0bc4a387cb830dd3021151197f9d60ea438c53ac546dd640` |
| 05.dtb | 4,753 | `aef4a1c033c98c54dfc3dbe54d18c13babe7573eb6aa04862ee7af1070832151` |
| 06.dtb | 27,379 | `1cb26c9a5b46ce04f4d750f2442770eca00cddf365df96cbe220640e338acc3a` |
| 07.dtb | 336,057 | `360c8521c0e787e732586f335959dc1ee99960fa50b1d9af8e600ef797667142` |
| 08.dtb | 173 | `c3c97b718d3ad95bb97337cde512600530c0b31c550e203972b52371cdcfff38` |

`BOARD_PREBUILT_DTBIMAGE_DIR := $(DEVICE_PATH)/prebuilts/kernel/dtb` +
`BOARD_INCLUDE_DTB_IN_BOOTIMG := true` (AOSP 16 `board_config.mk` requires both).
The Makefile concatenates the **sorted `*.dtb`** → keep the `00`..`08` names.

NOT these: `agents_out/_r3_103/r3_103_dtbs.sha256` — the 14 generic DTBs built by
R3-103 (`trinket-idp/qrd/rumi/usbc-…`, `apq8016`, `apq8096`, `ipq8074`, `msm8916`,
`msm8992`, `msm8994`, `msm8996` = 7 trinket reference boards + 7 unrelated SoCs).
They are kernel `dts` build output, not juniper board DTBs.

## 4. Staging

```sh
# from the workspace root (Git Bash, WSL, or Linux)
device_tree_crdroid16/device/vsmart/juniper/prebuilts/stage_prebuilts.sh          # copy + verify
device_tree_crdroid16/device/vsmart/juniper/prebuilts/stage_prebuilts.sh --check  # verify only
```

The script:
- copies `agents_out/_r3_103/Image.gz` → `prebuilts/kernel/Image.gz`
- copies `device_tree_juniper/prebuilt/dtbo.img` → `prebuilts/kernel/dtbo.img`
- copies `device_tree_juniper/prebuilt/dtb/0[0-8].dtb` → `prebuilts/kernel/dtb/`
- checks every size and sha256 above (and the concatenated dtb hash) and exits non-zero
  on any mismatch. `--check` never writes.

Binaries stay out of the tree/commits: `prebuilts/kernel/` holds only `.keep` in the
repository.

## 5. Stock vendor image (for provenance of the blob list)

`/root/stock/vendor.img` (WSL), 620,224,512 B, sha256
`b4f113877d8bd5c2c0d5732f85514afea9e9758ed669872fc5b134be159314ca`, sha1
`dc0e5ddc08569cfc50d6c6a20f2af4bcb6e12f7a`.
