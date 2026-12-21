#!/usr/bin/env bash
# juniper_smoketest.sh — post-boot (READ-ONLY) verification harness for the Vsmart Joy 4
# (juniper, SM6125/trinket). Runs on the host (Git Bash / MSYS2 on Windows, or any bash
# with adb) against a booted juniper. Expected target: crDroid 16 (Android 16) custom ROM
# on stock/A5 vendor; also usable on stock Android 10 (classified against the stock baseline).
#
# Usage:
#   bash juniper_smoketest.sh [--serial <sn>] [--out-dir <dir>] [--no-root] [--timeout <sec>]
#
#   --serial <sn>     adb serial (default: first device in 'device' state)
#   --out-dir <dir>   output dir (default: ./juniper_smoketest_<UTC yyyymmddThhmmssZ>)
#   --no-root         skip `adb root` (also: NO_ROOT=1)
#   --timeout <sec>   per-adb-call timeout (default: 20; also: ADB_TIMEOUT=<sec>)
#   -h, --help        this text
#
# Env:
#   ADB               adb binary (default: C:/Users/Ignat/Downloads/fffffffdf/platform-tools/adb.exe)
#   ADB_TIMEOUT       per-adb-call timeout in seconds (default 20)
#   NO_ROOT=1         same as --no-root
#   SMOKE_AVC_FAIL    avc: denied count that becomes FAIL (default 100)
#   SMOKE_CRASH_FAIL  crash-signature count that becomes FAIL (default 10)
#   SMOKE_DMESG_ERR_WARN  dmesg error-ish line count worth a note (default 30)
#
# Exit codes: 0 = no FAIL; 1 = at least one FAIL (incl. preflight); 2 = usage error.
#
# What it does: read-only probes only. It NEVER reboots, wipes, sets persistent props,
# grants permissions, sideloads, or writes to the device. The single state-changing action
# is `adb root` (restarts adbd; skips with --no-root). It works on ANY attached device, so
# make sure only juniper is connected or pass --serial.
#
# Expected baseline for juniper (from stock A5 dumps + project state; full table in
# agents_out/r3_42_smoketest.md):
#   ro.build.version.release  10 (stock) -> 16 (crDroid 16)      ro.build.version.sdk  29 -> 36
#   ro.vndk.version           29 (stock vendor kept)              ro.hardware          qcom
#   ro.product.device         juniper                             ro.board.platform    trinket
#   ro.boot.verifiedbootstate green (AVB testkey bypass keeps green+locked)
#   ro.boot.flash.locked      1 (bootloader unlock impossible on this unit)
#   ro.boot.vbmeta.digest     stock 9d4be4df...d2b8 (size 9024); testkey boot_new/vbmeta_new
#                             ae9556ac...1f1b; crDroid boot+vbmeta -> new digest (informational)
#   ro.boot.slot_suffix       empty (A-only, dynamic partitions; no system_ext on stock)
#   panel td4320 1080x2340@60 / density 480; touch synaptics_tcm_touch (event3); GPU Adreno
#   USB gadget 4e00000.dwc3 (sys.usb.state=mtp,adb); mounts /system /vendor /product
#   /metadata /data (+/csc on stock); stock has no system.codec2 store (OMX only)
#
# Raw logs: <out-dir>/logs/*.txt (one file per probe) + logs/adb_calls.log; summary in
# <out-dir>/summary.txt and <out-dir>/result.txt.

set -uo pipefail

# MSYS/Git Bash: keep device-side absolute paths (e.g. /config/usb_gadget/...) intact.
export MSYS_NO_PATHCONV=1
export MSYS2_ARG_CONV_EXCL='*'

ADB="${ADB:-C:/Users/Ignat/Downloads/fffffffdf/platform-tools/adb.exe}"
ADB_TIMEOUT="${ADB_TIMEOUT:-20}"
NO_ROOT="${NO_ROOT:-0}"
SERIAL=""
OUT_DIR=""

SMOKE_AVC_FAIL="${SMOKE_AVC_FAIL:-100}"
SMOKE_CRASH_FAIL="${SMOKE_CRASH_FAIL:-10}"
SMOKE_DMESG_ERR_WARN="${SMOKE_DMESG_ERR_WARN:-30}"

# ---------------------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------------------
usage() {
  sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'
}

die() { printf 'ERROR: %s\n' "$*" >&2; exit 2; }

say() { printf '%s\n' "$*" | tee -a "$SUMMARY_FILE"; }

note() { say "       $*"; }

record() {
  # record <PASS|FAIL|WARN|INFO|SKIP> <check-id> <message...>
  local lvl="$1" id="$2"; shift 2
  local msg="$*" line
  case "$lvl" in
    PASS) N_PASS=$((N_PASS + 1)) ;;
    FAIL) N_FAIL=$((N_FAIL + 1)) ;;
    WARN) N_WARN=$((N_WARN + 1)) ;;
    SKIP) N_SKIP=$((N_SKIP + 1)) ;;
    *)    lvl="INFO"; N_INFO=$((N_INFO + 1)) ;;
  esac
  printf -v line '[%-4s] %-30s %s' "$lvl" "$id" "$msg"
  say "$line"
}

section() { say ""; say "=== $* ==="; }

trim() {  # collapse tabs, cut to 200 chars (CR is already stripped from all adb output)
  local s="${1:-}"
  s="${s//$'\t'/ }"
  printf '%s' "${s:0:200}"
}

prop_get() {  # prop_get <getprop-dump-file> <key>
  local file="$1" key="$2" line
  line=$(grep -F -m1 -e "[$key]: [" "$file" 2>/dev/null)
  [ -z "$line" ] && return 0
  line="${line#"[${key}]: ["}"
  line="${line%]}"
  printf '%s' "$line"
}

err_in_file() {  # heuristic: does this probe log look like a failed/missing command?
  grep -qiE "^error: |^adb: |device offline|device unauthorized|no devices/emulators|Can't find service|inaccessible or not found|: not found\$|Unknown command|Unknown option|unrecognized|klogctl" "$1" 2>/dev/null
}

looks_ok() { [ -s "$1" ] && ! err_in_file "$1"; }

fail_reason() {  # fail_reason <rc> <file>
  local rc="$1" f="$2"
  if [ "$rc" -eq 124 ]; then printf 'timeout after %ss' "$ADB_TIMEOUT"; return; fi
  if [ "$rc" -ne 0 ]; then printf 'rc=%s: %s' "$rc" "$(trim "$(head -n 1 "$f" 2>/dev/null)")"; return; fi
  printf '%s' "$(trim "$(head -n 1 "$f" 2>/dev/null)")"
}

section_of() {  # section_of <file> <n> — text of the n-th block split by lines that are exactly "---"
  awk -v n="$2" 'BEGIN { s = 1 } /^---$/ { s++; next } s == n { print }' "$1"
}

pid_of() {  # pid_of <ps-file> <fmt: pidname|alt> <name>
  local f="$1" fmt="$2" n="$3"
  if [ "$fmt" = "pidname" ]; then
    awk -v n="$n" '$2 == n { print $1; exit }' "$f"
  else
    awk -v n="$n" '$NF == n { print $2; exit }' "$f"
  fi
}

finish() {
  local rc="$1" result="FAIL" total
  total=$((N_PASS + N_FAIL + N_WARN + N_INFO + N_SKIP))
  [ "$rc" -eq 0 ] && result="PASS"
  say ""
  say "================================================================"
  say "SUMMARY: PASS=$N_PASS FAIL=$N_FAIL WARN=$N_WARN INFO=$N_INFO SKIP=$N_SKIP TOTAL=$total adb_calls=$ADB_CALLS timeout=${ADB_TIMEOUT}s"
  if [ "$rc" -eq 0 ]; then
    say "RESULT: PASS (no FAIL) — logs: $OUT_DIR"
  else
    say "RESULT: FAIL ($N_FAIL FAIL) — logs: $OUT_DIR"
  fi
  say "================================================================"
  printf 'RESULT=%s PASS=%d FAIL=%d WARN=%d INFO=%d SKIP=%d\n' \
    "$result" "$N_PASS" "$N_FAIL" "$N_WARN" "$N_INFO" "$N_SKIP" > "$OUT_DIR/result.txt"
  exit "$rc"
}

# --- bounded adb runners (every invocation is timeout-bounded and logged) ---------------
run_host_to() {  # run_host_to <outfile> <adb-args...>   (no -s added: use for `devices`/root/wait)
  local outfile="$1"; shift
  ADB_CALLS=$((ADB_CALLS + 1))
  printf 'host: adb %s\n' "$*" >> "$LOGS/adb_calls.log"
  if [ "$HAVE_TIMEOUT" = 1 ]; then
    timeout --kill-after=5 "$ADB_TIMEOUT" "$ADB" "$@" 2>&1 | tr -d '\r' > "$outfile"
    RUN_RC=${PIPESTATUS[0]}
  else
    "$ADB" "$@" 2>&1 | tr -d '\r' > "$outfile"
    RUN_RC=${PIPESTATUS[0]}
  fi
  return 0
}

run_dev_to() {  # run_dev_to <outfile> <device-shell-command>   (always adb -s "$SERIAL")
  local outfile="$1" cmd="$2"
  ADB_CALLS=$((ADB_CALLS + 1))
  printf 'shell: %s\n' "$cmd" >> "$LOGS/adb_calls.log"
  if [ "$HAVE_TIMEOUT" = 1 ]; then
    timeout --kill-after=5 "$ADB_TIMEOUT" "$ADB" -s "$SERIAL" shell "$cmd" 2>&1 | tr -d '\r' > "$outfile"
    RUN_RC=${PIPESTATUS[0]}
  else
    "$ADB" -s "$SERIAL" shell "$cmd" 2>&1 | tr -d '\r' > "$outfile"
    RUN_RC=${PIPESTATUS[0]}
  fi
  return 0
}

# --- HAL family matcher (section 3) -----------------------------------------------------
# HAL_FAMILIES entries: name;tier;ERE-regex;stock-note   (tier: core|vendor -> WARN if
# missing; optional|passthrough -> INFO if missing).  Matched against `lshal` (registered
# HIDL instances) and `service list` (AIDL HALs + legacy services).
HAL_FAMILIES=(
  'display.composer;core;android\.hardware\.graphics\.composer@[0-9]+;stock android.hardware.graphics.composer@2.3::IComposer/default'
  'display.allocator;core;android\.hardware\.graphics\.allocator@[0-9]+|android\.hardware\.graphics\.allocator\.IAllocator;stock android.hardware.graphics.allocator@2.0::IAllocator/default'
  'display.mapper;passthrough;android\.hardware\.graphics\.mapper@[0-9]+;stock android.hardware.graphics.mapper@2.1::IMapper/default (passthrough)'
  'display.color;vendor;vendor\.display\.(color|config|postproc)@[0-9]+;stock vendor.display.color@1.3, config@1.11, postproc@1.0'
  'display.qti_alloc;vendor;vendor\.qti\.hardware\.display\.(allocator|mapper)@[0-9]+;stock vendor.qti.hardware.display.allocator@1.0 + mapper@2.0'
  'graphics.renderscript;optional;android\.hardware\.renderscript@[0-9]+|android\.hardware\.renderscript\.IDevice;stock android.hardware.renderscript@1.0 passthrough'
  'audio;core;android\.hardware\.audio@[0-9]+;stock android.hardware.audio@5.0::IDevicesFactory/default'
  'audio.effect;core;android\.hardware\.audio\.effect@[0-9]+;stock android.hardware.audio.effect@5.0::IEffectsFactory/default'
  'bluetooth;core;android\.hardware\.bluetooth@[0-9]+;stock android.hardware.bluetooth@1.0::IBluetoothHci/default'
  'bluetooth.audio;vendor;android\.hardware\.bluetooth\.audio@[0-9]+|vendor\.qti\.hardware\.bluetooth_audio@[0-9]+;stock android.hardware.bluetooth.audio@2.0 + vendor.qti.hardware.bluetooth_audio@2.0'
  'bluetooth.qti;vendor;vendor\.qti\.hardware\.(btconfigstore|bluetooth_sar)@[0-9]+;stock vendor.qti.hardware.btconfigstore@1.0 + bluetooth_sar@1.0'
  'camera;core;android\.hardware\.camera\.provider@[0-9]+|android\.hardware\.camera\.provider\.ICameraProvider;stock android.hardware.camera.provider@2.4::ICameraProvider/legacy/0'
  'configstore;optional;android\.hardware\.configstore@[0-9]+;stock android.hardware.configstore@1.1::ISurfaceFlingerConfigs/default (deprecated on newer Android)'
  'drm;core;android\.hardware\.drm@[0-9]+|android\.hardware\.drm\.(IDrmFactory|ICryptoFactory);stock android.hardware.drm@1.0 default, 1.1 wfdhdcp, 1.2 clearkey + widevine'
  'drm.widevine;vendor;android\.hardware\.drm@[0-9.]+::(IDrmFactory|ICryptoFactory)/widevine|android\.hardware\.drm\.ICryptoFactory/widevine;stock drm@1.2::IDrmFactory/widevine + ICryptoFactory/widevine'
  'drm.clearkey;vendor;android\.hardware\.drm@[0-9.]+::(IDrmFactory|ICryptoFactory)/clearkey|android\.hardware\.drm\.ICryptoFactory/clearkey;stock drm@1.2::IDrmFactory/clearkey + ICryptoFactory/clearkey'
  'drm.wfdhdcp;optional;android\.hardware\.drm@[0-9.]+::(IDrmFactory|ICryptoFactory)/wfdhdcp;stock drm@1.1 wfdhdcp (wireless display HDCP)'
  'gatekeeper;core;android\.hardware\.gatekeeper@[0-9]+|android\.hardware\.gatekeeper\.IGatekeeper;stock android.hardware.gatekeeper@1.0::IGatekeeper/default'
  'keymaster;core;android\.hardware\.keymaster@[0-9]+|android\.hardware\.security\.keymint\.IKeyMintDevice;stock android.hardware.keymaster@4.0::IKeymasterDevice/default'
  'keystore;core;android\.system\.keystore2\.IKeystoreService|android\.security\.keystore;stock android.security.keystore (A10) / android.system.keystore2 (A16)'
  'gnss;core;android\.hardware\.gnss@[0-9]+|android\.hardware\.gnss\.IGnss;stock gnss@1.0 gnss_vendor, @1.1 default, @2.0 default'
  'gnss.qti;vendor;vendor\.qti\.gnss@[0-9.]+;stock vendor.qti.gnss@1.2/2.1/3.0::ILocHidlGnss/gnss_vendor'
  'health;core;android\.hardware\.health@[0-9]+|android\.hardware\.health\.IHealth;stock android.hardware.health@2.0::IHealth/default'
  'power;core;android\.hardware\.power@[0-9]+|android\.hardware\.power\.IPower;stock android.hardware.power@1.0::IPower/default'
  'thermal;core;android\.hardware\.thermal@[0-9]+|android\.hardware\.thermal\.IThermal;stock android.hardware.thermal@1.0::IThermal/default'
  'vibrator;core;android\.hardware\.vibrator@[0-9]+|android\.hardware\.vibrator\.IVibrator;stock android.hardware.vibrator@1.0::IVibrator/default'
  'light;core;android\.hardware\.light@[0-9]+|android\.hardware\.lights\.ILights;stock android.hardware.light@2.0::ILight/default'
  'radio;core;android\.hardware\.radio@[0-9]+;stock android.hardware.radio@1.4::IRadio/slot1,slot2 + @1.2::ISap/slot1,slot2'
  'radio.config;core;android\.hardware\.radio\.config@[0-9]+|android\.hardware\.radio\.config\.IRadioConfig;stock android.hardware.radio.config@1.1::IRadioConfig/default'
  'radio.qti;vendor;vendor\.qti\.hardware\.radio\.(am|ims|lpa|qcriNvOpt|qcrilhook|qtiradio|uim|uim_remote_client|uim_remote_server)@[0-9]+;stock vendor.qti.hardware.radio.* (qtiradio 1.0/2.4, qcrilhook, uim, uim_remote, lpa, am, ims 1.5, qcriNvOpt)'
  'ims.qti;vendor;com\.qualcomm\.qti\.(imscmservice|uceservice)@[0-9.]+|vendor\.qti\.(ims\.callinfo|imsrtpservice)@[0-9.]+;stock imscmservice@2.2, uceservice@2.1, ims.callinfo@1.0, imsrtpservice@2.1'
  'wifi;core;android\.hardware\.wifi@[0-9]+;stock android.hardware.wifi@1.3::IWifi/default'
  'wifi.hostapd;vendor;android\.hardware\.wifi\.hostapd@[0-9]+;stock android.hardware.wifi.hostapd@1.1::IHostapd/default'
  'wifi.supplicant;vendor;android\.hardware\.wifi\.supplicant@[0-9]+;stock android.hardware.wifi.supplicant@1.2::ISupplicant/default'
  'wifi.qti;vendor;vendor\.qti\.hardware\.wifi\.(hostapd|supplicant|wifilearner|wifidisplaysession|wigig)@[0-9.]+;stock vendor.qti.hardware.wifi.* (hostapd 1.1, supplicant 2.2, wifilearner 1.0, wifidisplaysession 1.0)'
  'nfc;core;android\.hardware\.nfc@[0-9]+|android\.hardware\.nfc\.INfc;stock android.hardware.nfc@1.2::INfc/default (ODM manifest, ro.boot.nfc=true)'
  'cas;vendor;android\.hardware\.cas@[0-9]+|android\.hardware\.cas\.IMediaCasService;stock android.hardware.cas@1.1::IMediaCasService/default'
  'media.omx;core;android\.hardware\.media\.omx@[0-9]+;stock android.hardware.media.omx@1.0::IOmx/default + IOmxStore/default'
  'media.c2;optional;(android\.hardware\.media\.c2@[0-9]+|android\.hardware\.media\.c2\.IComponentStore);stock none (OMX-only, only if QTI Codec2 path adopted)'
  'fingerprint;core;android\.hardware\.biometrics\.fingerprint@[0-9]+|android\.hardware\.biometrics\.fingerprint\.IBiometricsFingerprint;stock android.hardware.biometrics.fingerprint@2.1::IBiometricsFingerprint/default'
  'fingerprint.vendor;vendor;vendor\.fpsensor\.hardware\.fpsensorhidlsvc@[0-9]+;stock vendor.fpsensor.hardware.fpsensorhidlsvc@2.0::IFpsensorHidlSvc/default'
  'usb;core;android\.hardware\.usb@[0-9]+|android\.hardware\.usb\.IUsb;stock android.hardware.usb@1.0::IUsb/default'
  'memtrack;core;android\.hardware\.memtrack@[0-9]+|android\.hardware\.memtrack\.IMemtrack;stock android.hardware.memtrack@1.0::IMemtrack/default'
  'sensors;core;android\.hardware\.sensors@[0-9]+|android\.hardware\.sensors\.ISensors;stock android.hardware.sensors@1.0::ISensors/default'
  'sensors.calibrate;vendor;vendor\.qti\.hardware\.sensorscalibrate@[0-9]+;stock vendor.qti.hardware.sensorscalibrate@1.0::ISensorsCalibrate/default'
  'neuralnetworks;vendor;android\.hardware\.neuralnetworks@[0-9.]+|android\.hardware\.neuralnetworks\.IDevice;stock android.hardware.neuralnetworks@1.2::IDevice/qti-{default,dsp,gpu}'
  'soundtrigger;vendor;android\.hardware\.soundtrigger@[0-9.]+|android\.hardware\.soundtrigger\.ISoundTriggerHw;stock android.hardware.soundtrigger@2.1::ISoundTriggerHw/default'
  'tetheroffload;vendor;android\.hardware\.tetheroffload\.(config|control)@[0-9.]+;stock tetheroffload.config + tetheroffload.control @1.0'
  'secure_element;optional;android\.hardware\.secure_element@[0-9]+|android\.hardware\.secure_element\.ISecureElement;stock android.hardware.secure_element@1.0::ISecureElement/SIM1,SIM2'
  'atrace;optional;android\.hardware\.atrace@[0-9]+;stock android.hardware.atrace@1.0::IAtraceDevice/default (fragment)'
  'hidl.infra;core;android\.hidl\.(allocator|manager|memory|token)@[0-9]+;stock android.hidl.allocator/manager/memory/token'
  'vendor.tee;vendor;vendor\.qti\.hardware\.(qseecom|qteeconnector)@[0-9]+;stock vendor.qti.hardware.qseecom@1.0 + qteeconnector@1.0'
  'vendor.vtz;vendor;vendor\.vin\.vTzService@[0-9]+;stock vendor.vin.vTzService@1.0::IvTzService/default'
  'vendor.misc;vendor;vendor\.qti\.hardware\.(alarm|capabilityconfigstore|cryptfshw|factory|fm|iop|perf|qdutils_disp|scve\.objecttracker|scve\.panorama|servicetracker|soter|tui_comm)@[0-9.]+|vendor\.qti\.(data\.factory|esepowermanager|power\.pasrmanager)@[0-9.]+|com\.qualcomm\.qti\.(ant|dpm\.api)@[0-9.]+;stock QTI misc (alarm, capabilityconfigstore, cryptfshw, factory, fm, iop, perf, qdutils_disp, scve, servicetracker, soter, tui_comm, data.factory, esepowermanager, pasrmanager, ant, dpm)'
  'frameworks.hidl;optional;android\.frameworks\.(schedulerservice|sensorservice)@[0-9]+;compat matrix framework HIDL services'
)

check_hal_family() {
  # check_hal_family <name> <tier> <ere> <note>
  local name="$1" tier="$2" re="$3" note="$4" hit="" src=""
  if [ "$LSHAL_OK" = 1 ]; then
    hit=$(grep -E -m1 -- "$re" "$LOGS/03_lshal.txt" 2>/dev/null)
    [ -n "$hit" ] && src="lshal"
  fi
  if [ -z "$hit" ] && [ -s "$LOGS/03_service_list.txt" ]; then
    hit=$(grep -E -m1 -- "$re" "$LOGS/03_service_list.txt" 2>/dev/null)
    [ -n "$hit" ] && src="service list"
  fi
  if [ -n "$hit" ]; then
    record PASS "hal.$name" "present ($src): $(trim "$hit")"
    return 0
  fi
  if [ "$name" = "display.mapper" ] && grep -qE 'mapper@[0-9.]+-impl' "$LOGS/03_vendor_hw_impl.txt" 2>/dev/null; then
    record PASS "hal.$name" "passthrough impl in /vendor/lib*/hw: $(trim "$(grep -m1 -E 'mapper@[0-9.]+-impl' "$LOGS/03_vendor_hw_impl.txt")")"
    return 0
  fi
  case "$tier" in
    optional|passthrough) record INFO "hal.$name" "not listed (${tier}); stock: ${note}" ;;
    *)                    record WARN "hal.$name" "NOT found in lshal/service list; stock: ${note}" ;;
  esac
}

# ---------------------------------------------------------------------------------------
# argument parsing
# ---------------------------------------------------------------------------------------
while [ $# -gt 0 ]; do
  case "$1" in
    --serial)     [ $# -ge 2 ] || die "--serial requires an argument"; SERIAL="$2"; shift 2 ;;
    --serial=*)   SERIAL="${1#*=}"; shift ;;
    --out-dir)    [ $# -ge 2 ] || die "--out-dir requires an argument"; OUT_DIR="$2"; shift 2 ;;
    --out-dir=*)  OUT_DIR="${1#*=}"; shift ;;
    --timeout)    [ $# -ge 2 ] || die "--timeout requires an argument"; ADB_TIMEOUT="$2"; shift 2 ;;
    --timeout=*)  ADB_TIMEOUT="${1#*=}"; shift ;;
    --no-root)    NO_ROOT=1; shift ;;
    -h|--help)    usage; exit 0 ;;
    *)            printf 'ERROR: unknown option: %s\n\n' "$1" >&2; usage >&2; exit 2 ;;
  esac
done
case "$ADB_TIMEOUT" in
  ''|*[!0-9]*) die "invalid timeout: $ADB_TIMEOUT" ;;
esac

# ---------------------------------------------------------------------------------------
# preflight: adb, out-dir, timeout tool
# ---------------------------------------------------------------------------------------
if ! command -v "$ADB" >/dev/null 2>&1 && [ ! -x "$ADB" ]; then
  printf 'ERROR: adb not found/executable: %s (set ADB=/path/to/adb)\n' "$ADB" >&2
  exit 2
fi

[ -n "$OUT_DIR" ] || OUT_DIR="./juniper_smoketest_$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$OUT_DIR/logs" || die "cannot create out-dir: $OUT_DIR"
LOGS="$OUT_DIR/logs"
SUMMARY_FILE="$OUT_DIR/summary.txt"
: > "$SUMMARY_FILE"
: > "$LOGS/adb_calls.log"

HAVE_TIMEOUT=0
command -v timeout >/dev/null 2>&1 && HAVE_TIMEOUT=1

N_PASS=0; N_FAIL=0; N_WARN=0; N_INFO=0; N_SKIP=0; ADB_CALLS=0; RUN_RC=0

say "juniper_smoketest — $(date -u +%Y-%m-%dT%H:%M:%SZ) — host $(uname -s 2>/dev/null || echo unknown)"
say "target: juniper (Vsmart Joy 4, SM6125) — expected crDroid 16 / Android 16 on stock vendor; stock Android 10 baseline accepted"
say "adb: $ADB — timeout: ${ADB_TIMEOUT}s — out-dir: $OUT_DIR"

section "0. Preflight"
printf 'UTC=%s\nADB=%s\nADB_TIMEOUT=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$ADB" "$ADB_TIMEOUT" > "$OUT_DIR/meta.txt"
if [ "$HAVE_TIMEOUT" = 1 ]; then
  record INFO preflight.timeout "coreutils timeout available; every adb call bounded to ${ADB_TIMEOUT}s"
else
  record WARN preflight.timeout "coreutils 'timeout' not found — adb calls are NOT bounded"
fi

run_host_to "$LOGS/00_devices.txt" devices -l
mapfile -t ONLINE < <(awk '$2 == "device" && $1 !~ /^\*/ { print $1 }' "$LOGS/00_devices.txt")
OTHER=$(awk '$1 !~ /^\*/ && ($2 == "unauthorized" || $2 == "offline" || $2 == "recovery" || $2 == "sideload" || $2 == "bootloader" || $2 == "no") { print $1 "(" $2 ")" }' "$LOGS/00_devices.txt" | tr '\n' ' ')

if [ -n "$SERIAL" ]; then
  if ! printf '%s\n' "${ONLINE[@]:-}" | grep -Fxq -- "$SERIAL"; then
    record FAIL preflight.device "serial '$SERIAL' not in 'device' state (online: ${ONLINE[*]:-none}; other: ${OTHER:-none})"
    finish 1
  fi
  DETECTED="--serial"
else
  if [ "${#ONLINE[@]}" -eq 0 ]; then
    record FAIL preflight.device "no device in 'device' state (other: ${OTHER:-none}); see logs/00_devices.txt"
    finish 1
  fi
  SERIAL="${ONLINE[0]}"
  DETECTED="auto"
fi
if printf '%s\n' "${ONLINE[@]}" | grep -Fxq "recovery" 2>/dev/null; then :; fi
printf 'SERIAL=%s (%s)\n' "$SERIAL" "$DETECTED" >> "$OUT_DIR/meta.txt"
record PASS preflight.device "serial=$SERIAL ($DETECTED; ${#ONLINE[@]} online; other: ${OTHER:-none})"

# adb root (restarts adbd; the only state-changing call in this script)
if [ "$NO_ROOT" = "1" ]; then
  record INFO preflight.root "skipped (--no-root / NO_ROOT=1)"
else
  run_host_to "$LOGS/00_adb_root.txt" -s "$SERIAL" root
  if grep -qi 'already running as root' "$LOGS/00_adb_root.txt"; then
    record PASS preflight.root "adbd already running as root"
  elif grep -qi 'restarting adbd as root' "$LOGS/00_adb_root.txt"; then
    run_host_to "$LOGS/00_adb_wait.txt" -s "$SERIAL" wait-for-device
    record PASS preflight.root "adbd restarted as root (wait-for-device rc=$RUN_RC)"
  elif grep -qi 'cannot run as root' "$LOGS/00_adb_root.txt"; then
    record INFO preflight.root "adb root refused (production build) — continuing as shell uid"
  elif [ "$RUN_RC" -ne 0 ] || grep -qiE '^error:|no devices|not found' "$LOGS/00_adb_root.txt"; then
    record WARN preflight.root "adb root failed: $(fail_reason "$RUN_RC" "$LOGS/00_adb_root.txt")"
  else
    record INFO preflight.root "$(trim "$(head -n 1 "$LOGS/00_adb_root.txt")")"
  fi
fi

# wait until the shell answers after adbd restart
READY=0
for i in 1 2 3 4 5; do
  run_dev_to "$LOGS/00_ready_probe.txt" "getprop sys.boot_completed"
  if [ "$RUN_RC" -eq 0 ]; then READY=1; break; fi
  sleep 2
done
if [ "$READY" -ne 1 ]; then
  record FAIL preflight.ready "device shell not responsive after adb root (rc=$RUN_RC): $(trim "$(head -n 1 "$LOGS/00_ready_probe.txt")")"
  finish 1
fi

run_dev_to "$LOGS/00_id.txt" "id"
ID_OUT=$(head -n 1 "$LOGS/00_id.txt")
if [ "$RUN_RC" -ne 0 ] || [ -z "$ID_OUT" ]; then
  record FAIL preflight.shell_id "adb shell id failed (rc=$RUN_RC): $(trim "$ID_OUT")"
elif printf '%s' "$ID_OUT" | grep -q 'uid=0'; then
  record PASS preflight.shell_id "root shell: $(trim "$ID_OUT")"
  SHELL_ROOT=1
elif printf '%s' "$ID_OUT" | grep -q 'uid=2000'; then
  record INFO preflight.shell_id "non-root shell (uid=2000): $(trim "$ID_OUT") — dmesg may be unreadable"
  SHELL_ROOT=0
else
  record WARN preflight.shell_id "unexpected id: $(trim "$ID_OUT")"
  SHELL_ROOT=0
fi

# ---------------------------------------------------------------------------------------
# 1. Identity & boot state
# ---------------------------------------------------------------------------------------
section "1. Identity & boot state"
PROPS="$LOGS/01_getprop.txt"
run_dev_to "$PROPS" "getprop"
PROPS_RC=$RUN_RC
if [ "$PROPS_RC" -ne 0 ] || [ ! -s "$PROPS" ]; then
  record FAIL id.getprop "getprop failed (rc=$PROPS_RC): $(trim "$(head -n 1 "$PROPS")")"
  NOTE_PROPS=0
else
  record PASS id.getprop "getprop ok ($(wc -l < "$PROPS" | tr -d ' ') props)"
  NOTE_PROPS=1
fi

REL=$(prop_get "$PROPS" ro.build.version.release)
SDK=$(prop_get "$PROPS" ro.build.version.sdk)
MODE="other"
if [ "$REL" = "16" ] || [ "${REL#16.}" != "$REL" ]; then MODE="a16"; elif [ "$REL" = "10" ]; then MODE="stock"; fi

case "$MODE" in
  a16)   record PASS id.release "ro.build.version.release=$REL (Android 16 custom ROM expected)" ;;
  stock) record PASS id.release "ro.build.version.release=$REL (stock Android 10 baseline mode)" ;;
  *)     record WARN id.release "ro.build.version.release='${REL:-<empty>}' (expected 16 for crDroid 16, or 10 for stock)" ;;
esac
case "$SDK" in
  36) record PASS id.sdk "ro.build.version.sdk=$SDK (Android 16)" ;;
  29) record PASS id.sdk "ro.build.version.sdk=$SDK (Android 10 stock)" ;;
  *)  record WARN id.sdk "ro.build.version.sdk='${SDK:-<empty>}' (expected 36 on A16 / 29 on stock)" ;;
esac
if [ "$MODE" = "a16" ] && [ "$SDK" != "36" ]; then
  record WARN id.release_sdk "release=$REL but sdk=$SDK (inconsistent)"
elif [ "$MODE" = "stock" ] && [ "$SDK" != "29" ]; then
  record WARN id.release_sdk "release=$REL but sdk=$SDK (inconsistent)"
fi

VNDK=$(prop_get "$PROPS" ro.vndk.version)
case "$VNDK" in
  29) record PASS id.vndk "ro.vndk.version=29 (stock vendor VNDK)" ;;
  '') record WARN id.vndk "ro.vndk.version empty" ;;
  *)  record WARN id.vndk "ro.vndk.version=$VNDK (stock is 29; differs only if vendor was rebuilt)" ;;
esac

VBSTATE=$(prop_get "$PROPS" ro.boot.verifiedbootstate)
case "$VBSTATE" in
  green)  record PASS id.vbstate "ro.boot.verifiedbootstate=green" ;;
  orange|yellow) record WARN id.vbstate "ro.boot.verifiedbootstate=$VBSTATE (custom key / unlocked boot chain)" ;;
  red)    record FAIL id.vbstate "ro.boot.verifiedbootstate=red (dm-verity/AVB verification failed)" ;;
  *)      record WARN id.vbstate "ro.boot.verifiedbootstate='${VBSTATE:-<empty>}'" ;;
esac

LOCKED=$(prop_get "$PROPS" ro.boot.flash.locked)
case "$LOCKED" in
  1) record PASS id.locked "ro.boot.flash.locked=1 (bootloader locked; expected on this unit)" ;;
  0) record INFO id.locked "ro.boot.flash.locked=0 (bootloader unlocked)" ;;
  *) record WARN id.locked "ro.boot.flash.locked='${LOCKED:-<empty>}'" ;;
esac

DIG=$(prop_get "$PROPS" ro.boot.vbmeta.digest)
case "$DIG" in
  9d4be4df658e9ddd4fc16ca6714f93a97bd20c4caf272a2dc0090cdd7394d2b8) record INFO id.vbmeta_digest "stock A5 vbmeta digest: $DIG" ;;
  ae9556ac2429b592b1d38738c163cf190d9e7d55558a807062e40998f4831f1b) record INFO id.vbmeta_digest "project testkey vbmeta digest (boot_new+vbmeta_new): $DIG" ;;
  '') record WARN id.vbmeta_digest "ro.boot.vbmeta.digest empty" ;;
  *)  if printf '%s' "$DIG" | grep -qE '^[0-9a-f]{64}$'; then
        record PASS id.vbmeta_digest "custom vbmeta digest (new boot/vbmeta): $DIG"
      else
        record WARN id.vbmeta_digest "unexpected digest format: $(trim "$DIG")"
      fi ;;
esac

HW=$(prop_get "$PROPS" ro.hardware)
if [ "$HW" = "qcom" ]; then record PASS id.hardware "ro.hardware=qcom"; else record FAIL id.hardware "ro.hardware='${HW:-<empty>}' (expected qcom)"; fi

DEV=$(prop_get "$PROPS" ro.product.device)
if [ "$DEV" = "juniper" ]; then record PASS id.device "ro.product.device=juniper"; else record FAIL id.device "ro.product.device='${DEV:-<empty>}' (expected juniper)"; fi

PLAT=$(prop_get "$PROPS" ro.board.platform)
if [ "$PLAT" = "trinket" ]; then record PASS id.platform "ro.board.platform=trinket"; else record WARN id.platform "ro.board.platform='${PLAT:-<empty>}' (expected trinket)"; fi

SN=$(prop_get "$PROPS" ro.boot.serialno)
if [ -n "$SN" ]; then
  extra=""
  [ "$SN" = "BKG00129482" ] && extra=" (matches stock juniper serial baseline)"
  [ "$SN" = "$SERIAL" ] && extra="$extra (= adb serial)"
  record PASS id.serialno "ro.boot.serialno=$SN$extra"
else
  record WARN id.serialno "ro.boot.serialno empty"
fi

SLOT=$(prop_get "$PROPS" ro.boot.slot_suffix)
if [ -z "$SLOT" ]; then
  record PASS id.slot_suffix "ro.boot.slot_suffix empty (A-only device, no A/B slots)"
else
  record WARN id.slot_suffix "unexpected slot suffix: $SLOT (juniper is A-only)"
fi

record INFO id.fingerprint "ro.build.fingerprint=$(trim "$(prop_get "$PROPS" ro.build.fingerprint)")"
record INFO id.extras "model=$(prop_get "$PROPS" ro.product.model) name=$(prop_get "$PROPS" ro.product.name) type=$(prop_get "$PROPS" ro.build.type) debuggable=$(prop_get "$PROPS" ro.debuggable) avb=$(prop_get "$PROPS" ro.boot.avb_version) verity=$(prop_get "$PROPS" ro.boot.veritymode) secureboot=$(prop_get "$PROPS" ro.boot.secureboot) vbmeta_size=$(prop_get "$PROPS" ro.boot.vbmeta.size) vbmeta_state=$(prop_get "$PROPS" ro.boot.vbmeta.device_state) zygote=$(prop_get "$PROPS" ro.zygote) egl=$(prop_get "$PROPS" ro.hardware.egl) vulkan=$(prop_get "$PROPS" ro.hardware.vulkan) density=$(prop_get "$PROPS" ro.sf.lcd_density) crypto=$(prop_get "$PROPS" ro.crypto.state)/$(prop_get "$PROPS" ro.crypto.type) treble=$(prop_get "$PROPS" ro.treble.enabled)"

run_dev_to "$LOGS/01_getenforce.txt" "getenforce"
SEL=$(head -n 1 "$LOGS/01_getenforce.txt")
case "$SEL" in
  Enforcing)  record PASS boot.selinux "SELinux: Enforcing" ;;
  Permissive) record WARN boot.selinux "SELinux: Permissive (ok only for a bring-up/userdebug build)" ;;
  Disabled)   record WARN boot.selinux "SELinux: Disabled" ;;
  *)          record WARN boot.selinux "getenforce failed: $(fail_reason "$RUN_RC" "$LOGS/01_getenforce.txt")" ;;
esac

run_dev_to "$LOGS/01_boot_id.txt" "cat /proc/sys/kernel/random/boot_id"
BOOT_ID=$(head -n 1 "$LOGS/01_boot_id.txt")
if printf '%s' "$BOOT_ID" | grep -qE '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'; then
  record PASS boot.boot_id "boot_id=$BOOT_ID"
else
  record WARN boot.boot_id "boot_id unreadable/unexpected: $(trim "$BOOT_ID")"
fi

run_dev_to "$LOGS/01_proc_uptime.txt" "cat /proc/uptime"
UP_SEC=$(awk 'NR == 1 { print int($1) }' "$LOGS/01_proc_uptime.txt" 2>/dev/null)
if printf '%s' "${UP_SEC:-}" | grep -qE '^[0-9]+$'; then
  if [ "$UP_SEC" -lt 60 ]; then
    record PASS boot.uptime "uptime=${UP_SEC}s (fresh boot — re-run in ~1 min if lazy HALs look missing)"
  else
    record PASS boot.uptime "uptime=${UP_SEC}s ($((UP_SEC / 60)) min)"
  fi
else
  record WARN boot.uptime "/proc/uptime unreadable: $(trim "$(head -n 1 "$LOGS/01_proc_uptime.txt")")"
fi

BC=$(prop_get "$PROPS" sys.boot_completed)
DBC=$(prop_get "$PROPS" dev.bootcomplete)
if [ "$BC" = "1" ]; then
  record PASS boot.boot_completed "sys.boot_completed=1 (dev.bootcomplete=${DBC:-<unset>})"
else
  record FAIL boot.boot_completed "sys.boot_completed='${BC:-<empty>}' (system not fully booted)"
fi

# ---------------------------------------------------------------------------------------
# 2. Boot health
# ---------------------------------------------------------------------------------------
section "2. Boot health"

# --- logcat -b all: AVC denials + crash signatures -------------------------------------
LC="$LOGS/02_logcat_all.txt"
run_dev_to "$LC" "logcat -d -b all"
LC_RC=$RUN_RC
LC_LINES=$(wc -l < "$LC" 2>/dev/null | tr -d ' ')
if [ "$LC_RC" -ne 0 ] || [ "${LC_LINES:-0}" -lt 3 ]; then
  record WARN health.logcat "logcat -d -b all failed/empty (rc=$LC_RC, lines=${LC_LINES:-0}): $(trim "$(head -n 1 "$LC")")"
  record SKIP health.avc "no logcat data"
  record SKIP health.crash "no logcat data"
else
  record INFO health.logcat "logcat -d -b all: $LC_LINES lines captured"

  AVC_RE="avc: *denied"
  AVC_N=$(grep -cE "$AVC_RE" "$LC" 2>/dev/null); AVC_N=${AVC_N:-0}
  grep -E "$AVC_RE" "$LC" 2>/dev/null | head -n 10 > "$LOGS/02_avc_sample.txt"
  if [ "$AVC_N" -eq 0 ]; then
    record PASS health.avc "0 avc: denied lines"
  elif [ "$AVC_N" -ge "$SMOKE_AVC_FAIL" ]; then
    record FAIL health.avc "$AVC_N avc: denied lines (>= SMOKE_AVC_FAIL=$SMOKE_AVC_FAIL); top 10 -> logs/02_avc_sample.txt"
  else
    record WARN health.avc "$AVC_N avc: denied lines (< $SMOKE_AVC_FAIL); top 10 -> logs/02_avc_sample.txt"
  fi
  if [ "$AVC_N" -gt 0 ]; then
    i=0
    while IFS= read -r l; do
      i=$((i + 1)); [ "$i" -le 3 ] && note "avc e.g.: $(trim "$l")"
    done < "$LOGS/02_avc_sample.txt"
  fi

  CRASH_RE='FATAL EXCEPTION|Fatal signal [0-9]+|WATCHDOG KILLING SYSTEM PROCESS|\*\*\* \*\*\* \*\*\*'
  CRASH_N=$(grep -cE "$CRASH_RE" "$LC" 2>/dev/null); CRASH_N=${CRASH_N:-0}
  grep -E "$CRASH_RE" "$LC" 2>/dev/null | head -n 10 > "$LOGS/02_crash_sample.txt"
  SYS_CRASH=$(grep -cE 'WATCHDOG KILLING SYSTEM PROCESS|Process: system_server|>>> system_server <<<' "$LC" 2>/dev/null); SYS_CRASH=${SYS_CRASH:-0}
  if [ "$SYS_CRASH" -gt 0 ]; then
    record FAIL health.crash "$SYS_CRASH system_server crash signature(s); $CRASH_N crash lines total; top 10 -> logs/02_crash_sample.txt"
  elif [ "$CRASH_N" -eq 0 ]; then
    record PASS health.crash "0 FATAL EXCEPTION / Fatal signal / tombstone lines"
  elif [ "$CRASH_N" -gt "$SMOKE_CRASH_FAIL" ]; then
    record FAIL health.crash "$CRASH_N crash lines (> SMOKE_CRASH_FAIL=$SMOKE_CRASH_FAIL); top 10 -> logs/02_crash_sample.txt"
  else
    record WARN health.crash "$CRASH_N crash line(s) (<= $SMOKE_CRASH_FAIL); top 10 -> logs/02_crash_sample.txt"
  fi
  if [ "$CRASH_N" -gt 0 ]; then
    i=0
    while IFS= read -r l; do
      i=$((i + 1)); [ "$i" -le 3 ] && note "crash e.g.: $(trim "$l")"
    done < "$LOGS/02_crash_sample.txt"
  fi
  if grep -q -- '--------- beginning of crash' "$LC"; then
    note "note: logcat contains a 'crash' buffer section (see logs/02_logcat_all.txt)"
  fi
fi

# --- dmesg: error/warn count + sample (needs root) -------------------------------------
DM="$LOGS/02_dmesg.txt"
run_dev_to "$DM" "dmesg"
DM_RC=$RUN_RC
if [ "$DM_RC" -ne 0 ] || [ ! -s "$DM" ] || grep -qiE 'Operation not permitted|Permission denied|klogctl|Function not implemented' "$DM"; then
  record SKIP health.dmesg "dmesg unavailable: $(fail_reason "$DM_RC" "$DM")"
  record SKIP health.dmesg_errors "no dmesg data"
  record SKIP health.dmesg_wrapper "no dmesg data"
else
  DM_RE='error|fail|fatal|panic|oops|call trace|denied|timeout|timed out|unable to'
  DM_LINES=$(wc -l < "$DM" | tr -d ' ')
  DM_ERR=$(grep -Eic "$DM_RE" "$DM" 2>/dev/null); DM_ERR=${DM_ERR:-0}
  DM_WARN=$(grep -Eic 'warn' "$DM" 2>/dev/null); DM_WARN=${DM_WARN:-0}
  grep -Ei "$DM_RE" "$DM" 2>/dev/null | head -n 5 > "$LOGS/02_dmesg_err_sample.txt"
  record INFO health.dmesg "dmesg: $DM_LINES lines"
  if [ "$DM_ERR" -eq 0 ]; then
    record PASS health.dmesg_errors "0 error/fail/denied-sounding lines (warn-word lines: $DM_WARN)"
  elif [ "$DM_ERR" -gt "$SMOKE_DMESG_ERR_WARN" ]; then
    record WARN health.dmesg_errors "$DM_ERR error-sounding lines (> $SMOKE_DMESG_ERR_WARN; noisy is normal on a port), $DM_WARN warn lines; sample -> logs/02_dmesg_err_sample.txt"
  else
    record WARN health.dmesg_errors "$DM_ERR error-sounding lines, $DM_WARN warn lines; sample -> logs/02_dmesg_err_sample.txt"
  fi
  if [ "$DM_ERR" -gt 0 ]; then
    i=0
    while IFS= read -r l; do
      i=$((i + 1)); [ "$i" -le 3 ] && note "dmesg e.g.: $(trim "$l")"
    done < "$LOGS/02_dmesg_err_sample.txt"
  fi
  JB=$(grep -c 'juniper_boot' "$DM" 2>/dev/null); JB=${JB:-0}
  if [ "$JB" -gt 0 ]; then
    record INFO health.dmesg_wrapper "juniper_boot wrapper lines: $JB — e.g. $(trim "$(grep -m1 'juniper_boot' "$DM")")"
  else
    record INFO health.dmesg_wrapper "no juniper_boot wrapper lines (expected on stock boot; AVB testkey boot wrapper absent)"
  fi
fi

# --- critical processes ----------------------------------------------------------------
# Accept the list on structure (rows of "<pid> <name>"), NOT on system_server being present:
# a missing system_server must show up as FAIL health.proc.system_server, not as "no list".
PS_OK=0
PS_FILE="$LOGS/02_ps.txt"; PS_FMT="pidname"
run_dev_to "$PS_FILE" "ps -A -o PID,NAME"
if [ "$RUN_RC" -eq 0 ] && ! err_in_file "$PS_FILE" && grep -qE '^[[:space:]]*[0-9]+[[:space:]]+[^[:space:]]' "$PS_FILE"; then
  PS_OK=1
fi
if [ "$PS_OK" -ne 1 ]; then
  PS_FILE="$LOGS/02_ps_alt.txt"; PS_FMT="alt"
  run_dev_to "$PS_FILE" "ps -A"
  if [ "$RUN_RC" -eq 0 ] && ! err_in_file "$PS_FILE" && grep -qE '^[[:space:]]*[^[:space:]]+[[:space:]]+[0-9]+[[:space:]]' "$PS_FILE"; then
    PS_OK=1
  fi
fi
if [ "$PS_OK" -eq 1 ]; then
  if [ "$PS_FMT" = "pidname" ]; then
    awk '$1 ~ /^[0-9]+$/ && NF >= 2 { print $2 }' "$PS_FILE" | sort -u > "$LOGS/02_ps_names.txt"
  else
    awk '$2 ~ /^[0-9]+$/ && NF >= 2 { print $NF }' "$PS_FILE" | sort -u > "$LOGS/02_ps_names.txt"
  fi
  record PASS health.ps "process list captured: $(wc -l < "$LOGS/02_ps_names.txt" | tr -d ' ') names (fmt=$PS_FMT)"
  for p in init system_server servicemanager hwservicemanager vndservicemanager qseecomd; do
    if grep -qx "$p" "$LOGS/02_ps_names.txt"; then
      pid=$(pid_of "$PS_FILE" "$PS_FMT" "$p")
      record PASS "health.proc.$p" "present${pid:+ (pid $pid)}"
    else
      record FAIL "health.proc.$p" "MISSING from process list"
    fi
  done
  ZY=$(grep -E '^(zygote|zygote64|zygote32)$' "$LOGS/02_ps_names.txt" | tr '\n' ' ')
  if [ -n "$ZY" ]; then
    record PASS health.proc.zygote "present: $ZY"
  else
    record FAIL health.proc.zygote "MISSING (no zygote/zygote64/zygote32)"
  fi
  if grep -qx 'zygote_secondary' "$LOGS/02_ps_names.txt"; then
    record INFO health.proc.zygote_secondary "present (32-bit zygote; ro.zygote=$(prop_get "$PROPS" ro.zygote))"
  elif [ "$(prop_get "$PROPS" ro.zygote)" = "zygote64_32" ]; then
    record WARN health.proc.zygote_secondary "ro.zygote=zygote64_32 but zygote_secondary not in ps"
  else
    record INFO health.proc.zygote_secondary "absent (ro.zygote=$(prop_get "$PROPS" ro.zygote))"
  fi
  MISSING_SUP=""
  for p in logd ueventd vold surfaceflinger audioserver cameraserver installd netd lmkd tombstoned; do
    grep -qx "$p" "$LOGS/02_ps_names.txt" || MISSING_SUP="$MISSING_SUP $p"
  done
  grep -qE '^(keystore2|keystore)$' "$LOGS/02_ps_names.txt" || MISSING_SUP="$MISSING_SUP keystore(2)"
  grep -qE '^(media|mediaserver)$' "$LOGS/02_ps_names.txt" || MISSING_SUP="$MISSING_SUP media"
  if [ -z "$MISSING_SUP" ]; then
    record PASS health.proc.support "all supporting daemons present (logd ueventd vold surfaceflinger audioserver cameraserver installd netd lmkd tombstoned keystore media)"
  else
    record WARN health.proc.support "missing:$MISSING_SUP"
  fi
else
  record FAIL health.ps "process list unavailable (rc=$RUN_RC): $(trim "$(head -n 1 "$PS_FILE")")"
  for p in init system_server servicemanager hwservicemanager vndservicemanager qseecomd zygote; do
    record FAIL "health.proc.$p" "no process list"
  done
fi

run_dev_to "$LOGS/02_uptime.txt" "uptime"
record INFO health.uptime "$(trim "$(head -n 1 "$LOGS/02_uptime.txt")")"

# ---------------------------------------------------------------------------------------
# 3. HAL presence vs stock VINTF manifest
# ---------------------------------------------------------------------------------------
section "3. HAL presence (vs stock vendor VINTF manifest)"
SL="$LOGS/03_service_list.txt"
run_dev_to "$SL" "service list"
SL_RC=$RUN_RC
if [ "$SL_RC" -eq 0 ] && grep -q 'services' "$SL"; then
  record PASS hal.service_list "service list: $(trim "$(head -n 1 "$SL")")"
else
  record WARN hal.service_list "service list failed (rc=$SL_RC): $(trim "$(head -n 1 "$SL")")"
fi

run_dev_to "$LOGS/03_dumpsys_list.txt" "dumpsys -l"

LSHAL="$LOGS/03_lshal.txt"
run_dev_to "$LSHAL" "lshal"
LSHAL_RC=$RUN_RC
LSHAL_OK=0
if [ "$LSHAL_RC" -eq 0 ] && [ -s "$LSHAL" ] && ! grep -qiE 'not found|inaccessible|No such file|Unknown command|usage:' "$LSHAL"; then
  LSHAL_OK=1
fi
if [ "$LSHAL_OK" = 1 ]; then
  record PASS hal.lshal "lshal ok ($(wc -l < "$LSHAL" | tr -d ' ') lines of HIDL instances)"
else
  record INFO hal.lshal "lshal unavailable (rc=$LSHAL_RC): $(trim "$(head -n 1 "$LSHAL")") — HIDL families matched via service list only"
fi

run_dev_to "$LOGS/03_vintf_manifest_head.txt" "head -n 3 /vendor/etc/vintf/manifest.xml"
TL=$(grep -oE 'target-level="[0-9]+"' "$LOGS/03_vintf_manifest_head.txt" 2>/dev/null | head -n 1)
if [ -n "$TL" ]; then
  record INFO hal.vintf_manifest "vendor manifest $TL (stock=4; crDroid keep-stock-vendor expected 4 or 5)"
else
  record INFO hal.vintf_manifest "could not read /vendor/etc/vintf/manifest.xml: $(trim "$(head -n 1 "$LOGS/03_vintf_manifest_head.txt")")"
fi
run_dev_to "$LOGS/03_vintf_ls.txt" "ls /vendor/etc/vintf /vendor/etc/vintf/manifest /odm/etc/vintf 2>&1"
run_dev_to "$LOGS/03_vendor_hw_impl.txt" "ls /vendor/lib64/hw /vendor/lib/hw 2>&1"
HW_IMPL_N=$(grep -c '' "$LOGS/03_vendor_hw_impl.txt" 2>/dev/null); HW_IMPL_N=${HW_IMPL_N:-0}

HAL_ENTRY=""
for HAL_ENTRY in "${HAL_FAMILIES[@]}"; do
  IFS=';' read -r H_NAME H_TIER H_RE H_NOTE <<< "$HAL_ENTRY"
  check_hal_family "$H_NAME" "$H_TIER" "$H_RE" "$H_NOTE"
done

# ---------------------------------------------------------------------------------------
# 4. Subsystem probes (read-only)
# ---------------------------------------------------------------------------------------
section "4. Subsystem probes (read-only)"

# --- display ---------------------------------------------------------------------------
run_dev_to "$LOGS/04_display_wm_size.txt" "wm size"
SZ=$(grep -m1 -E 'Physical size:' "$LOGS/04_display_wm_size.txt" | tr -d ' ')
if [ "$RUN_RC" -ne 0 ] || [ -z "$SZ" ]; then
  record WARN subsys.display.size "wm size failed: $(fail_reason "$RUN_RC" "$LOGS/04_display_wm_size.txt")"
elif [ "$SZ" = "Physicalsize:1080x2340" ]; then
  record PASS subsys.display.size "Physical size: 1080x2340 (td4320 panel, expected)"
else
  record FAIL subsys.display.size "unexpected: $(trim "$(grep -m1 'Physical size' "$LOGS/04_display_wm_size.txt")") (expected Physical size: 1080x2340)"
fi
OV=$(grep -m1 -E 'Override size:' "$LOGS/04_display_wm_size.txt")
[ -n "$OV" ] && record INFO subsys.display.size_override "$(trim "$OV")"

run_dev_to "$LOGS/04_display_sf_head.txt" "dumpsys SurfaceFlinger | head -n 80"
if looks_ok "$LOGS/04_display_sf_head.txt"; then
  record PASS subsys.display.surfaceflinger "$(trim "$(grep -m1 -E 'Display identification|Build configuration|HWC display|Display [0-9]' "$LOGS/04_display_sf_head.txt")")"
else
  record WARN subsys.display.surfaceflinger "dumpsys SurfaceFlinger failed: $(fail_reason "$RUN_RC" "$LOGS/04_display_sf_head.txt")"
fi

run_dev_to "$LOGS/04_display_display_head.txt" "dumpsys display | head -n 80"
if looks_ok "$LOGS/04_display_display_head.txt"; then
  record PASS subsys.display.display "$(trim "$(grep -m1 -E 'mViewports|Display Devices|DisplayDeviceInfo|DISPLAY MANAGER' "$LOGS/04_display_display_head.txt")")"
else
  record WARN subsys.display.display "dumpsys display failed: $(fail_reason "$RUN_RC" "$LOGS/04_display_display_head.txt")"
fi

run_dev_to "$LOGS/04_display_gpu.txt" "dumpsys SurfaceFlinger | grep -iE 'GLES|Adreno|Vulkan'"
if looks_ok "$LOGS/04_display_gpu.txt"; then
  if grep -qi 'Adreno' "$LOGS/04_display_gpu.txt"; then
    record PASS subsys.gpu.renderer "$(trim "$(grep -m1 -i 'Adreno' "$LOGS/04_display_gpu.txt")")"
  else
    record WARN subsys.gpu.renderer "renderer strings present but no Adreno: $(trim "$(head -n 1 "$LOGS/04_display_gpu.txt")")"
  fi
else
  record WARN subsys.gpu.renderer "no GLES/Adreno/Vulkan lines from dumpsys SurfaceFlinger: $(fail_reason "$RUN_RC" "$LOGS/04_display_gpu.txt")"
fi

run_dev_to "$LOGS/04_display_sysfs.txt" "cat /sys/class/drm/card0-DSI-1/status 2>/dev/null; echo ---; cat /sys/class/backlight/panel0-backlight/max_brightness 2>/dev/null; echo ---; ls /sys/class/drm 2>/dev/null"
DRM_ST=$(section_of "$LOGS/04_display_sysfs.txt" 1 | head -n 1 | tr -d ' ')
BL_MAX=$(section_of "$LOGS/04_display_sysfs.txt" 2 | head -n 1 | tr -d ' ')
if [ "$DRM_ST" = "connected" ]; then
  record PASS subsys.display.drm "card0-DSI-1 status=connected; backlight max=${BL_MAX:-?}"
else
  record WARN subsys.display.drm "card0-DSI-1 status='${DRM_ST:-<unreadable>}' (expected connected); backlight max=${BL_MAX:-?}"
fi

# --- touch -----------------------------------------------------------------------------
run_dev_to "$LOGS/04_touch_getevent.txt" "getevent -pl"
if looks_ok "$LOGS/04_touch_getevent.txt"; then
  NDEV=$(grep -c '^add device' "$LOGS/04_touch_getevent.txt")
  TDEV=$(grep -m1 -iE 'name:.*(synaptics|touch|novatek|nt36|goodix|fts)' "$LOGS/04_touch_getevent.txt")
  if [ -n "$TDEV" ]; then
    record PASS subsys.touch.devices "$NDEV input devices; touch: $(trim "$TDEV")"
  else
    record WARN subsys.touch.devices "$NDEV input devices but no touch-like name matched"
  fi
else
  record WARN subsys.touch.devices "getevent -pl failed: $(fail_reason "$RUN_RC" "$LOGS/04_touch_getevent.txt")"
fi

run_dev_to "$LOGS/04_touch_input_head.txt" "dumpsys input | head -n 120"
if looks_ok "$LOGS/04_touch_input_head.txt" && grep -qE 'Event Hub State|Input Reader State|Devices:' "$LOGS/04_touch_input_head.txt"; then
  record PASS subsys.touch.input "$(trim "$(grep -m1 -iE 'synaptics|touchpanel|Event Hub State' "$LOGS/04_touch_input_head.txt")")"
else
  record WARN subsys.touch.input "dumpsys input failed: $(fail_reason "$RUN_RC" "$LOGS/04_touch_input_head.txt")"
fi

# --- audio -----------------------------------------------------------------------------
run_dev_to "$LOGS/04_audio_flinger_head.txt" "dumpsys media.audio_flinger | head -n 80"
if looks_ok "$LOGS/04_audio_flinger_head.txt" && grep -qE 'Output thread|AudioFlinger|Hardware status|Audio HAL|Input thread' "$LOGS/04_audio_flinger_head.txt"; then
  record PASS subsys.audio.flinger "$(trim "$(grep -m1 -E 'Output thread|Hardware status|Input thread|AudioFlinger' "$LOGS/04_audio_flinger_head.txt")")"
else
  record WARN subsys.audio.flinger "dumpsys media.audio_flinger failed: $(fail_reason "$RUN_RC" "$LOGS/04_audio_flinger_head.txt")"
fi

# --- camera ----------------------------------------------------------------------------
run_dev_to "$LOGS/04_camera_head.txt" "dumpsys media.camera | head -n 80"
if looks_ok "$LOGS/04_camera_head.txt" && grep -qiE 'camera' "$LOGS/04_camera_head.txt"; then
  record PASS subsys.camera "$(trim "$(grep -m1 -iE 'Number of camera devices|Camera service|Camera module|camera provider' "$LOGS/04_camera_head.txt" | head -n 1)")"
  CCNT=$(grep -m1 -iE 'Number of camera devices' "$LOGS/04_camera_head.txt")
  [ -n "$CCNT" ] && record INFO subsys.camera.count "$(trim "$CCNT")"
else
  record WARN subsys.camera "dumpsys media.camera failed: $(fail_reason "$RUN_RC" "$LOGS/04_camera_head.txt")"
fi

# --- sensors ---------------------------------------------------------------------------
run_dev_to "$LOGS/04_sensors_head.txt" "dumpsys sensorservice | head -n 80"
if looks_ok "$LOGS/04_sensors_head.txt" && grep -qiE 'sensor' "$LOGS/04_sensors_head.txt"; then
  record PASS subsys.sensors "$(trim "$(grep -m1 -iE 'Total .*sensors|Sensor List|sensors' "$LOGS/04_sensors_head.txt")")"
else
  record WARN subsys.sensors "dumpsys sensorservice failed: $(fail_reason "$RUN_RC" "$LOGS/04_sensors_head.txt")"
fi

# --- vibrator --------------------------------------------------------------------------
run_dev_to "$LOGS/04_vibrator_manager.txt" "dumpsys vibrator_manager | head -n 40"
run_dev_to "$LOGS/04_vibrator_cmd.txt" "cmd vibrator"
if looks_ok "$LOGS/04_vibrator_manager.txt" && grep -qi 'vibrat' "$LOGS/04_vibrator_manager.txt"; then
  record PASS subsys.vibrator "$(trim "$(grep -m1 -i 'vibrat' "$LOGS/04_vibrator_manager.txt")")"
elif [ -s "$LOGS/04_vibrator_cmd.txt" ] && ! err_in_file "$LOGS/04_vibrator_cmd.txt"; then
  record PASS subsys.vibrator "cmd vibrator available: $(trim "$(head -n 1 "$LOGS/04_vibrator_cmd.txt")")"
else
  run_dev_to "$LOGS/04_vibrator_dumpsys.txt" "dumpsys vibrator | head -n 40"
  if looks_ok "$LOGS/04_vibrator_dumpsys.txt" && grep -qi 'vibrat' "$LOGS/04_vibrator_dumpsys.txt"; then
    record PASS subsys.vibrator "dumpsys vibrator: $(trim "$(grep -m1 -i 'vibrat' "$LOGS/04_vibrator_dumpsys.txt")")"
  else
    record WARN subsys.vibrator "vibrator_manager/cmd/vibrator all failed: $(fail_reason "$RUN_RC" "$LOGS/04_vibrator_dumpsys.txt")"
  fi
fi

# --- battery / health / power_supply ---------------------------------------------------
run_dev_to "$LOGS/04_battery.txt" "dumpsys battery"
if looks_ok "$LOGS/04_battery.txt" && grep -q 'level:' "$LOGS/04_battery.txt"; then
  B_LEVEL=$(grep -m1 'level:' "$LOGS/04_battery.txt" | awk '{ print $2 }')
  B_STAT=$(grep -m1 'status:' "$LOGS/04_battery.txt" | awk '{ print $2 }')
  case "$B_STAT" in
    1) B_STAT_W="unknown" ;; 2) B_STAT_W="charging" ;; 3) B_STAT_W="discharging" ;;
    4) B_STAT_W="not-charging" ;; 5) B_STAT_W="full" ;; *) B_STAT_W="?" ;;
  esac
  record PASS subsys.battery "level=${B_LEVEL}% status=${B_STAT} (${B_STAT_W})"
else
  record WARN subsys.battery "dumpsys battery failed: $(fail_reason "$RUN_RC" "$LOGS/04_battery.txt")"
fi

run_dev_to "$LOGS/04_power_supply.txt" "ls /sys/class/power_supply/"
if [ -s "$LOGS/04_power_supply.txt" ] && grep -qw 'battery' "$LOGS/04_power_supply.txt"; then
  record PASS subsys.power_supply "battery node present; supplies: $(trim "$(tr '\n' ' ' < "$LOGS/04_power_supply.txt")")"
else
  record WARN subsys.power_supply "/sys/class/power_supply has no battery: $(trim "$(tr '\n' ' ' < "$LOGS/04_power_supply.txt")")"
fi

# --- thermal ---------------------------------------------------------------------------
run_dev_to "$LOGS/04_thermal_head.txt" "dumpsys thermalservice | head -n 60"
if looks_ok "$LOGS/04_thermal_head.txt" && grep -qiE 'thermal|temperature' "$LOGS/04_thermal_head.txt"; then
  record PASS subsys.thermal "$(trim "$(grep -m1 -iE 'mStatus|Current temperatures|Current cooling devices|Thermal' "$LOGS/04_thermal_head.txt")")"
else
  record WARN subsys.thermal "dumpsys thermalservice failed: $(fail_reason "$RUN_RC" "$LOGS/04_thermal_head.txt")"
fi

# --- wifi ------------------------------------------------------------------------------
run_dev_to "$LOGS/04_wifi_status.txt" "cmd wifi status"
if looks_ok "$LOGS/04_wifi_status.txt" && grep -qiE 'wi-?fi' "$LOGS/04_wifi_status.txt"; then
  record PASS subsys.wifi "cmd wifi status: $(trim "$(grep -m1 -iE 'Wifi is|mWifiInfo|SSID|enabled' "$LOGS/04_wifi_status.txt")")"
else
  run_dev_to "$LOGS/04_wifi_dumpsys.txt" "dumpsys wifi | head -n 40"
  if looks_ok "$LOGS/04_wifi_dumpsys.txt" && grep -qiE 'wi-?fi' "$LOGS/04_wifi_dumpsys.txt"; then
    record PASS subsys.wifi "cmd wifi unavailable; dumpsys wifi: $(trim "$(grep -m1 -iE 'wi-?fi' "$LOGS/04_wifi_dumpsys.txt")")"
  else
    record WARN subsys.wifi "cmd wifi and dumpsys wifi both failed: $(fail_reason "$RUN_RC" "$LOGS/04_wifi_dumpsys.txt") [cmd wifi: $(trim "$(head -n 1 "$LOGS/04_wifi_status.txt")")]"
  fi
fi

# --- bluetooth -------------------------------------------------------------------------
run_dev_to "$LOGS/04_bluetooth_head.txt" "dumpsys bluetooth_manager | head -n 60"
if looks_ok "$LOGS/04_bluetooth_head.txt" && grep -qi 'bluetooth' "$LOGS/04_bluetooth_head.txt"; then
  record PASS subsys.bluetooth "$(trim "$(grep -m1 -iE 'enabled:|state:|Bluetooth' "$LOGS/04_bluetooth_head.txt")")"
else
  record WARN subsys.bluetooth "dumpsys bluetooth_manager failed: $(fail_reason "$RUN_RC" "$LOGS/04_bluetooth_head.txt")"
fi

# --- telephony -------------------------------------------------------------------------
run_dev_to "$LOGS/04_telephony_head.txt" "dumpsys telephony.registry | head -n 100"
if looks_ok "$LOGS/04_telephony_head.txt" && grep -qiE 'mServiceState|mCallState|telephony|phone' "$LOGS/04_telephony_head.txt"; then
  record PASS subsys.telephony "$(trim "$(grep -m1 -E 'mServiceState' "$LOGS/04_telephony_head.txt" | head -n 1)")"
else
  record WARN subsys.telephony "dumpsys telephony.registry failed: $(fail_reason "$RUN_RC" "$LOGS/04_telephony_head.txt")"
fi
SIMST=$(prop_get "$PROPS" gsm.sim.state)
BB=$(prop_get "$PROPS" gsm.version.baseband)
if [ -n "$SIMST" ]; then
  record PASS subsys.telephony.sim "gsm.sim.state=$SIMST; baseband=${BB:-<unset>}"
else
  record WARN subsys.telephony.sim "gsm.sim.state empty (radio not up or props missing)"
fi

# --- gnss ------------------------------------------------------------------------------
run_dev_to "$LOGS/04_location_head.txt" "dumpsys location | head -n 60"
if looks_ok "$LOGS/04_location_head.txt" && grep -qiE 'location|gnss' "$LOGS/04_location_head.txt"; then
  record PASS subsys.gnss "$(trim "$(grep -m1 -iE 'gnss|Location Manager|provider|last location' "$LOGS/04_location_head.txt")")"
else
  record WARN subsys.gnss "dumpsys location failed: $(fail_reason "$RUN_RC" "$LOGS/04_location_head.txt")"
fi

# --- nfc -------------------------------------------------------------------------------
run_dev_to "$LOGS/04_nfc_head.txt" "dumpsys nfc | head -n 60"
NFC_RC=$RUN_RC
if looks_ok "$LOGS/04_nfc_head.txt" && grep -qi 'nfc' "$LOGS/04_nfc_head.txt"; then
  record PASS subsys.nfc "$(trim "$(grep -m1 -iE 'nfc|Nfc' "$LOGS/04_nfc_head.txt")")"
else
  run_dev_to "$LOGS/04_nfc_cmd.txt" "cmd -l | grep -i nfc"
  if [ -s "$LOGS/04_nfc_cmd.txt" ] && ! err_in_file "$LOGS/04_nfc_cmd.txt"; then
    record PASS subsys.nfc "dumpsys nfc unavailable; nfc cmd service listed: $(trim "$(head -n 1 "$LOGS/04_nfc_cmd.txt")")"
  else
    record WARN subsys.nfc "dumpsys nfc failed: $(fail_reason "$NFC_RC" "$LOGS/04_nfc_head.txt")"
  fi
fi

# --- fingerprint -----------------------------------------------------------------------
run_dev_to "$LOGS/04_fingerprint_head.txt" "dumpsys fingerprint | head -n 60"
if looks_ok "$LOGS/04_fingerprint_head.txt" && grep -qiE 'fingerprint|biometric' "$LOGS/04_fingerprint_head.txt"; then
  record PASS subsys.fingerprint "$(trim "$(grep -m1 -iE 'fingerprint|biometric' "$LOGS/04_fingerprint_head.txt")")"
else
  run_dev_to "$LOGS/04_biometric_head.txt" "dumpsys biometric | head -n 60"
  if looks_ok "$LOGS/04_biometric_head.txt" && grep -qiE 'fingerprint|biometric' "$LOGS/04_biometric_head.txt"; then
    record PASS subsys.fingerprint "dumpsys biometric: $(trim "$(grep -m1 -iE 'fingerprint|biometric' "$LOGS/04_biometric_head.txt")")"
  else
    record WARN subsys.fingerprint "dumpsys fingerprint and dumpsys biometric failed: $(fail_reason "$RUN_RC" "$LOGS/04_fingerprint_head.txt")"
  fi
fi

# --- usb -------------------------------------------------------------------------------
USB_F="$LOGS/04_usb.txt"
run_dev_to "$USB_F" "getprop sys.usb.state; echo ---; getprop sys.usb.config; echo ---; getprop sys.usb.configfs; echo ---; getprop sys.usb.controller; echo ---; cat /config/usb_gadget/g1/UDC 2>&1; echo ---; ls /config/usb_gadget/g1/functions 2>&1"
USB_STATE=$(section_of "$USB_F" 1 | head -n 1 | tr -d ' ')
USB_CONFIG=$(section_of "$USB_F" 2 | head -n 1 | tr -d ' ')
USB_CFS=$(section_of "$USB_F" 3 | head -n 1 | tr -d ' ')
USB_CTRL=$(section_of "$USB_F" 4 | head -n 1 | tr -d ' ')
USB_UDC=$(section_of "$USB_F" 5 | head -n 1 | tr -d '\r')
USB_FUNCS=$(section_of "$USB_F" 6 | tr '\n' ' ')
if printf '%s' "$USB_STATE" | grep -q 'adb'; then
  record PASS subsys.usb.state "sys.usb.state=$USB_STATE sys.usb.config=${USB_CONFIG:-?} configfs=${USB_CFS:-?} controller=${USB_CTRL:-?}"
else
  record WARN subsys.usb.state "sys.usb.state='${USB_STATE:-<empty>}' lacks adb (config=${USB_CONFIG:-?})"
fi
if printf '%s' "$USB_UDC" | grep -qiE 'Permission denied|No such file|not found'; then
  record INFO subsys.usb.udc "UDC not readable: $(trim "$USB_UDC")"
elif [ -n "$USB_UDC" ]; then
  record PASS subsys.usb.udc "UDC bound: $USB_UDC; functions: $(trim "${USB_FUNCS:-<empty>}")"
else
  record WARN subsys.usb.udc "UDC empty (gadget not bound); functions: $(trim "${USB_FUNCS:-<empty>}")"
fi

# --- mounts / df -----------------------------------------------------------------------
MOUNTS="$LOGS/04_mounts.txt"
run_dev_to "$MOUNTS" "mount | grep -E ' /(vendor|product|system|system_ext|metadata|data|csc) '"
MISSING_MNT=""
PRESENT_MNT=""
for mp in system vendor product data; do
  if grep -qE " /$mp " "$MOUNTS"; then PRESENT_MNT="$PRESENT_MNT /$mp"; else MISSING_MNT="$MISSING_MNT /$mp"; fi
done
if [ -z "$MISSING_MNT" ]; then
  record PASS subsys.mounts "core mounts present:$PRESENT_MNT"
else
  record FAIL subsys.mounts "MISSING core mount(s):$MISSING_MNT (see logs/04_mounts.txt)"
fi
if grep -qE ' /metadata ' "$MOUNTS"; then
  record PASS subsys.mounts.metadata "/metadata mounted"
else
  record WARN subsys.mounts.metadata "/metadata NOT mounted"
fi
if grep -qE ' /system_ext ' "$MOUNTS"; then
  record INFO subsys.mounts.system_ext "/system_ext mounted (optional; stock had none)"
else
  record INFO subsys.mounts.system_ext "/system_ext not mounted (stock had none)"
fi
RO_LINE=$(grep -E ' /(system|vendor|product) ' "$MOUNTS" | awk '{ print $3 "=" $6 }' | tr '\n' ' ')
[ -n "$RO_LINE" ] && record INFO subsys.mounts.options "$(trim "$RO_LINE")"

run_dev_to "$LOGS/04_df.txt" "df -h /data /metadata"
DF_DATA=$(grep -E ' /data$' "$LOGS/04_df.txt")
DF_META=$(grep -E ' /metadata$' "$LOGS/04_df.txt")
if [ -n "$DF_DATA" ]; then
  record PASS subsys.df "/data: $(trim "$DF_DATA")"
else
  record WARN subsys.df "df -h /data failed: $(trim "$(head -n 1 "$LOGS/04_df.txt")")"
fi
if [ -n "$DF_META" ]; then
  record INFO subsys.df.metadata "/metadata: $(trim "$DF_META")"
else
  record INFO subsys.df.metadata "/metadata df unavailable"
fi

# --- keystore / DRM / GPU renderer already covered above -------------------------------
run_dev_to "$LOGS/04_drm_head.txt" "dumpsys media.drm | head -n 60"
if looks_ok "$LOGS/04_drm_head.txt" && grep -qiE 'drm|widevine|clearkey' "$LOGS/04_drm_head.txt"; then
  record PASS subsys.drm.service "$(trim "$(grep -m1 -iE 'widevine|clearkey|drm' "$LOGS/04_drm_head.txt")")"
else
  record WARN subsys.drm.service "dumpsys media.drm failed: $(fail_reason "$RUN_RC" "$LOGS/04_drm_head.txt")"
fi

run_dev_to "$LOGS/04_drm_lshal.txt" "lshal | grep -i drm"
if [ "$LSHAL_OK" = 1 ]; then
  if [ -s "$LOGS/04_drm_lshal.txt" ]; then
    WV=$(grep -ci 'widevine' "$LOGS/04_drm_lshal.txt")
    CL=$(grep -ci 'clearkey' "$LOGS/04_drm_lshal.txt")
    WF=$(grep -ci 'wfdhdcp' "$LOGS/04_drm_lshal.txt")
    if [ "$WV" -gt 0 ] && [ "$CL" -gt 0 ]; then
      record PASS subsys.drm.hal "drm HAL instances: widevine=$WV clearkey=$CL wfdhdcp=$WF (stock expects 1.2 widevine + 1.2 clearkey; L1 loses on unlocked boot, L3 expected)"
    elif [ "$WV" -gt 0 ] || [ "$CL" -gt 0 ]; then
      record WARN subsys.drm.hal "partial drm HAL: widevine=$WV clearkey=$CL wfdhdcp=$WF"
    else
      record WARN subsys.drm.hal "lshal drm lines present but no widevine/clearkey matched"
    fi
  else
    record WARN subsys.drm.hal "no drm instances in lshal"
  fi
else
  record SKIP subsys.drm.hal "lshal unavailable (DRM factories covered by hal.drm.* in section 3)"
fi

KS=$(grep -iE 'keystore|keymint' "$SL" 2>/dev/null | head -n 3 | tr '\n' ';')
if [ -n "$KS" ]; then
  record PASS subsys.keystore "$(trim "$KS")"
else
  record WARN subsys.keystore "no keystore/keymint service in service list"
fi

record INFO subsys.vendor_hw_impl "vendor hw impl listing: $HW_IMPL_N lines (logs/03_vendor_hw_impl.txt)"

# ---------------------------------------------------------------------------------------
# summary / exit
# ---------------------------------------------------------------------------------------
if [ "$N_FAIL" -eq 0 ]; then finish 0; else finish 1; fi
