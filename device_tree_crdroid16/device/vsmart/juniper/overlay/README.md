# juniper overlays — pending (R3-88 P2-01 / P2-03)

No overlay XML is authored yet on purpose: inventing values would be worse than
omitting them. The juniper facts to encode when the phone is back:

- Screen: 1080x2340, 480 dpi (`ro.sf.lcd_density=480` in stock vendor.prop),
  `TARGET_SCREEN_DENSITY := 480` belongs in BoardConfig/device.mk.
- Auto-brightness: `config_autoBrightnessLevels` / `...LcdBacklightValues`
  should come from the stock TD4320 Tianma panel behaviour (stock
  `/system/etc/...` overlay or live `settings`), not from ginkgo's arrays.
- `power_profile.xml`: juniper battery (Joy 4 = 5000 mAh — verify from stock
  `/system/frameworks/framework-res.apk` or `dumpsys batterystats`), not ginkgo 4000.
- Light capabilities RRO for `android.hardware.light-service.lineage`
  (panel0-backlight max 255, RGB tri-LED: red/green/blue; no button-backlight).
- `powerhint.json` for libperfmgr: convert stock `/vendor/etc/powerhint.xml`
  (shipped as blob) — R3-88 P2-01.
- Aperture overlay: juniper sensor list (s5k2p6sq main, s5k3l6 front,
  gc8034_helitai, gc2375h_jsl_depth, gc2375h_jsl_macro) — R3-88 P2-03.

Reference examples (read-only): `agents_out/_r3_78/clones/los_ginkgo_23.2/overlay/`
and `agents_out/_r3_78/clones/los_sm6125-common_23.2/overlay{,-lineage}/`.
