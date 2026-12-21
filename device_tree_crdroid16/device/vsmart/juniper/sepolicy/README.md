# juniper sepolicy — R3-06 Option B (prebuilt stock vendor policy)

Design (`agents_out/r3_06_sepolicy.md`):

- The stock vendor image ships Android-10 vendor CIL (`vendor_sepolicy.cil`,
  `plat_pub_versioned.cil`, versioned `_29_0` attributes). Android 16 (platform
  sepolicy 202504) still ships `mapping/29.0.cil` + `29.0.compat.cil`, so the
  stock vendor policy compiles on-device with the A16 plat policy (R3-06 Test A:
  exit 0, 1,048,746 B policy v30). The stock `precompiled_sepolicy` is rejected
  (plat sha mismatch) and init falls back to on-device secilc automatically.
- Therefore: `TARGET_USES_PREBUILT_VENDOR_SEPOLICY := true` in BoardConfig.mk,
  **never** add `BOARD_VENDOR_SEPOLICY_DIRS` unless the vendor image is rebuilt
  from source (which it is not here).
- New rules, if any are ever needed, go only into:
  - `$(DEVICE_PATH)/sepolicy/private`  -> `SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS`
  - `$(DEVICE_PATH)/sepolicy/product`  -> `PRODUCT_PRIVATE_SEPOLICY_DIRS`
- The stock A10 `product_sepolicy.cil` must NOT be reused (19 removed platform
  types — R3-06 Test B); the crDroid 16 product image is built fresh from A16.

## Certain vs pending (only what is certain is written; the rest is a note)

Certain from R3-06 / R3-50:
- `ro.csc.carrier`, `ro.product.name`, `ro.product.locale`, `persist.sys.timezone`
  are platform-labeled (`exported_default_prop` / build-generated) — no new
  property_contexts needed. `ro.product.property_source_order` is not set.
- `ro.boot.hardware.nfc` is labeled by the stock **vendor** `vendor_property_contexts`
  (`vendor_nfcHW_prop`) — vendor side, not ours.
- NFC SKU gating (`ro.boot.product.hardware.sku=nfc`) is done by the stock vendor
  `init.nfc.sec.rc` blob — vendor side, no system rule needed.
- `/odm/*` -> `/vendor/odm/*` symlinks and `/odm/etc/vintf/manifest_nfc.xml`:
  recreated by AOSP-16 `create_root_structure.mk` (R3-50 §4.2) — no rule needed.

Pending (needs on-device `dmesg | grep avc` or a compile check — do NOT guess):
- AIDL light / vibrator / health / thermal / power / camera-provider service
  labels for the new system-side HALs (lineage/soong default labels usually
  suffice; add per-file rules only after a denial).
- ChipOne fingerprint TA (`fngap64`), `aw882xx`, `sec_nfc`, touch/TID sysfs,
  `vsm` sysfs nodes: stock vendor policy already covers the stock vendor
  services that touch them.
