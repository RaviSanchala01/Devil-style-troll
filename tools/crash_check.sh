#!/usr/bin/env bash
# Used by .github/workflows/crash-check.yml inside the emulator runner.
# Installs universal.apk, runs the game, taps randomly, and reports crashes to the job summary.
set -u
MIN=${1:-6}
PKG=com.snugpuzzle.trickdoor
SUM=${GITHUB_STEP_SUMMARY:-/dev/stdout}

adb install -r universal.apk || { echo "## ❌ install failed" >> "$SUM"; exit 1; }
adb logcat -c
adb logcat -b all -v time > logcat.txt 2>&1 &
LOGPID=$!

launch() { adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; }
launch
sleep 25
adb shell screencap -p /sdcard/s.png >/dev/null 2>&1

END=$(( $(date +%s) + MIN * 60 ))
RESTARTS=0
while [ "$(date +%s)" -lt "$END" ]; do
  # random taps/drags only: no system keys, no app switching, ignore its own "crash" exits
  adb shell monkey -p $PKG --throttle 120 --pct-touch 70 --pct-motion 25 --pct-nav 0 \
    --pct-majornav 0 --pct-syskeys 0 --pct-appswitch 0 --pct-anyevent 0 --pct-trackball 0 \
    --pct-flip 0 --pct-pinchzoom 5 -s $RANDOM 400 >/dev/null 2>&1
  if ! adb shell pidof $PKG >/dev/null 2>&1; then
    RESTARTS=$((RESTARTS + 1))
    echo "game process gone at $(date +%T) (restart $RESTARTS)" | tee -a gone.txt
    echo "--- why (last ActivityManager / ad / crash lines) ---"
    tail -n 4000 logcat.txt | grep -E "trickdoor|uzzle\.trickdoor|lowmemorykiller|lmkd|Kill '|am_kill|Fatal signal|FATAL EXCEPTION|ANR|signal 9|Out of memory" | grep -vE "GMA Debug|GoogleMobileAdsNetwork|ConnectivityService" | tail -45 | cut -c1-240
    launch; sleep 15
  fi
done
sleep 3
kill $LOGPID 2>/dev/null

{
  echo "## Trick Door crash check (${MIN} min of random taps)"
  echo
  # only OUR crashes (the emulator's own apps crash too)
  CRASHES=$(( $(grep -cE "Fatal signal.*uzzle\.trickdoor" logcat.txt) + $(grep -A2 "FATAL EXCEPTION" logcat.txt | grep -c "Process: $PKG") ))
  echo "Crash signatures in the log: $CRASHES · closures: $RESTARTS"
  echo
  EXTERNAL=$(grep -cE "am_kill.*$PKG.*(depends on provider|dying proc)" logcat.txt)
  echo "Closures caused by the emulator killing Google Play services (not our bug): $EXTERNAL"
  echo
  if [ "$CRASHES" -eq 0 ] && [ "$RESTARTS" -le "$EXTERNAL" ]; then
    echo "### ✅ No crash. The game stayed open the whole time."
  else
    echo "### ❌ The game closed $RESTARTS time(s)"
    echo '```'
    grep -nE "FATAL EXCEPTION|Fatal signal|>>> $PKG <<<|AndroidRuntime|DEBUG   \(|libc    \(|backtrace|#[0-9]{2} pc|Caused by|at com\.|at org\.godot|SCRIPT ERROR|USER ERROR|ANR in" logcat.txt | head -150
    echo '```'
  fi
  echo
  echo "### Ads (should say READY / loaded)"
  echo '```'
  grep -iE "godot.*admob|PoingGodotAdMob|UnityMediationAdapter|UnityAds|Ads *:|mediation" logcat.txt | grep -viE "chatty" | tail -40
  echo '```'
  echo "### Godot errors"
  echo '```'
  grep -E "godot" logcat.txt | grep -iE "error|warn" | sort | uniq -c | sort -rn | head -30
  echo '```'
} > report.md
cat report.md                      # in the job log (readable via the API)
cat report.md >> "$SUM"            # on the run's summary page
echo "=== context around each death ==="
grep -nE "Process $PKG .*has died|Fatal signal|FATAL EXCEPTION|am_proc_died|am_crash|Force finishing|lowmemorykiller|onTrimMemory|Killing .*$PKG" logcat.txt | head -40
for ln in $(grep -nE "Fatal signal|FATAL EXCEPTION|has died: |am_crash" logcat.txt | cut -d: -f1 | head -3); do
  echo "----- line $ln -----"; sed -n "$((ln-60)),$((ln+40))p" logcat.txt | grep -vE "chatty|netsim|EGL_emulation|gralloc" | cut -c1-260
done
[ "$CRASHES" -eq 0 ] && [ "$RESTARTS" -le "$EXTERNAL" ]
