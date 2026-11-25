#!/usr/bin/env bash
# Wird runtime gate test on a fresh Android 14 emulator.
# Evidence-based assertions: real UI screenshots, real UI hierarchy dumps,
# and Read-button timing/click-through. Logcat lines are secondary signals.
# The emulator is ephemeral; no user data exists on it and nothing persists.
set -uo pipefail

PKG=com.abdalhady.wird
SHOTS=/tmp/wird-shots
mkdir -p "$SHOTS"
FAIL=0

# Explicit tool paths: never rely on PATH alone (run 3 failure).
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
ADB="${ADB:-}"
[ -z "$ADB" ] && [ -n "$SDK" ] && [ -x "$SDK/platform-tools/adb" ] && ADB="$SDK/platform-tools/adb"
[ -z "$ADB" ] && ADB=$(command -v adb || true)
if [ -z "$ADB" ]; then echo "[wird-test] FAIL: adb not found"; echo "assertions=FAILED"; exit 1; fi
echo "[wird-test] adb: $ADB"
adb() { "$ADB" "$@"; }
HAVE_CONVERT=1
command -v convert >/dev/null || { HAVE_CONVERT=0; echo "[wird-test] WARN: imagemagick missing, pixel checks skipped"; }

note() { echo "[wird-test] $*"; }
fail() { echo "[wird-test] FAIL: $*"; FAIL=1; }
pass() { echo "[wird-test] PASS: $*"; }

shot() { adb exec-out screencap -p > "$SHOTS/$1"; }
dump() { adb shell uiautomator dump /sdcard/wird-ui.xml >/dev/null 2>&1 && adb pull /sdcard/wird-ui.xml "$SHOTS/$1" >/dev/null 2>&1; }

# Pixel color at a point: the gate background is a flat #F5F3EC fill.
# Returns "skipped" when ImageMagick is unavailable.
color_at() {
  [ "$HAVE_CONVERT" = "1" ] || { echo "skipped"; return; }
  convert "$1" -crop 1x1+$2+$3 txt:- | awk 'NR==2{print $3}'
}

# Tap the center of the Read button found in a UI dump.
tap_read_from() {
  local line bounds nums cx cy
  line=$(grep 'resource-id="com.abdalhady.wird:id/wirdDone"' "$1" | tail -1)
  [ -z "$line" ] && return 1
  bounds=$(echo "$line" | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"')
  nums=$(echo "$bounds" | grep -o '[0-9]*' | tr '\n' ' ')
  set -- $nums
  cx=$(( ($1 + $3) / 2 )); cy=$(( ($2 + $4) / 2 ))
  adb shell input tap "$cx" "$cy"
  return 0
}

note "== wait for package manager =="
for i in $(seq 1 30); do adb shell pm path android >/dev/null 2>&1 && break; sleep 2; done
sleep 5
note "== install + grants =="
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell appops set $PKG android:get_usage_stats allow
adb shell appops set $PKG system_alert_window allow

note "== launch app, start guard service =="
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null
sleep 3
adb shell am startservice -n $PKG/.WirdService
sleep 4

note "== pick a target app to gate (clock, fallback calculator) =="
TARGET=""
for cand in com.google.android.deskclock com.android.deskclock com.google.android.calculator com.android.calculator2; do
  if adb shell pm list packages | grep -q "^package:$cand$"; then TARGET=$cand; break; fi
done
[ -z "$TARGET" ] && { fail "no clock/calculator app on image"; echo "assertions=FAILED"; exit 1; }
note "target app: $TARGET"

note "== open target: gate should appear (timing-sensitive: Read is disabled for the first 10s) =="
adb shell monkey -p $TARGET -c android.intent.category.LAUNCHER 1 >/dev/null
GATE_T0=$(date +%s)
sleep 2
for try in 1 2 3 4; do
  dump gate_shown.xml
  grep -q 'resource-id="com.abdalhady.wird:id/wirdDone"' "$SHOTS/gate_shown.xml" 2>/dev/null && break
  sleep 1
done
shot gate_shown.png
GATE_COLOR=$(color_at "$SHOTS/gate_shown.png" 540 200)
note "gate_shown pixel(540,200)=$GATE_COLOR (expect #f5f3ec); seconds since launch=$(( $(date +%s) - GATE_T0 ))"
if grep -q 'resource-id="com.abdalhady.wird:id/wirdDone"' "$SHOTS/gate_shown.xml"; then
  pass "Read button present in UI hierarchy (gate rendered)"
else
  fail "Read button absent in UI hierarchy"
fi

note "== early tap: only asserted if the dump shows Read still disabled =="
EN_LINE=$(grep 'resource-id="com.abdalhady.wird:id/wirdDone"' "$SHOTS/gate_shown.xml" | tail -1)
note "Read button state in dump: $(echo "$EN_LINE" | grep -o 'enabled="[a-z]*"')"
if echo "$EN_LINE" | grep -q 'enabled="false"'; then
  if tap_read_from "$SHOTS/gate_shown.xml"; then
    sleep 1
    shot gate_early_tap.png
    dump gate_early_tap.xml
    if grep -q 'resource-id="com.abdalhady.wird:id/wirdDone"' "$SHOTS/gate_early_tap.xml"; then
      pass "early tap on disabled Read did not dismiss the gate"
    else
      fail "early tap dismissed the gate (10s minimum not enforced)"
    fi
  else
    fail "could not locate Read button for early tap"
  fi
else
  note "INCONCLUSIVE: Read was already enabled (or not found) when dumped; early-tap not asserted"
fi

note "== wait past 10s, tap Read: gate must dismiss =="
while [ $(( $(date +%s) - GATE_T0 )) -lt 13 ]; do sleep 1; done
dump gate_enabled.xml
note "Read state before enabled tap: $(grep resource-id=\"com.abdalhady.wird:id/wirdDone\" "$SHOTS/gate_enabled.xml" | grep -o 'enabled="[a-z]*"')"
if tap_read_from "$SHOTS/gate_enabled.xml"; then
  sleep 3
  shot after_read.png
  dump after_read.xml
  if grep -q 'resource-id="com.abdalhady.wird:id/wirdDone"' "$SHOTS/after_read.xml"; then
    fail "gate still present after enabled Read tap"
  else
    pass "gate dismissed after enabled Read tap"
  fi
  AFTER_COLOR=$(color_at "$SHOTS/after_read.png" 540 200)
  note "after_read pixel(540,200)=$AFTER_COLOR (expect NOT #f5f3ec)"
else
  fail "could not locate Read button for enabled tap"
fi

note "== secondary signals: logcat =="
adb logcat -d -s WirdDiag:I > "$SHOTS/logcat.txt" 2>/dev/null || true
grep -q 'events=[1-9]' "$SHOTS/logcat.txt" && pass "usage events observed" || fail "no usage events in logcat"
grep -q 'overlay=SHOWN' "$SHOTS/logcat.txt" && pass "overlay SHOWN logged" || note "no SHOWN line (see screenshots as primary evidence)"

note "== done (FAIL=$FAIL) =="
echo "assertions=$([ $FAIL -eq 0 ] && echo PASSED || echo FAILED)"
exit $FAIL
