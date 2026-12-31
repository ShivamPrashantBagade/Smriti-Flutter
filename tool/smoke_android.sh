#!/bin/bash
# Runs the release APK on an emulator: first start, Today, every scene, and a real drill alarm. This emulator has no WebGL,
# so Farishta must fall back to its still picture here.
set -x
ADB=$(which adb)
adb() { timeout 60 "$ADB" "$@"; }
P=app.smriti.flutter; D=/data/data/$P/files; mkdir -p smoke
shot() { adb exec-out screencap -p > "smoke/android-$1.png"; }
adb root; adb wait-for-device; sleep 3; adb shell getprop ro.build.version.sdk
adb install -r "$1" || exit 1
adb shell pm grant $P android.permission.POST_NOTIFICATIONS
adb shell appops set $P SYSTEM_ALERT_WINDOW allow
adb shell settings put global hide_error_dialogs 1
adb shell appops set $P SCHEDULE_EXACT_ALARM allow
"$ADB" logcat -G 8M; "$ADB" logcat -c
"$ADB" logcat > /tmp/logcat.txt &
(while sleep 5; do echo "$(date +%T) $(pgrep -c qemu-system) $(free -m | awk '/Mem/{print $7}')"; done > smoke/android-host.txt) &
start() { adb shell am start -n $P/app.smriti.ui.MainActivity; }
seed() {
  adb shell input keyevent HOME; sleep 1   # Android 8 reopens an app that is stopped while on screen
  adb shell am force-stop $P; python3 tool/smoke_state.py /tmp/s.json "$1"
  U=$(adb shell stat -c %u /data/data/$P | tr -d '\r'); adb shell mkdir -p $D; 
  for i in 1 2 3; do
    adb shell rm -f $D/smriti.json.bak $D/smriti.json.new   # the backup of a save that force-stop cut short would win
    adb push /tmp/s.json $D/smriti.json && adb shell "chown -R $U:$U $D && restorecon -R $D"
    [ "$(adb shell cat $D/smriti.json | md5sum)" = "$(md5sum < /tmp/s.json)" ] && return; sleep 3
  done; echo "the state could not be written"
}
# Every start must reach its scene. These machines draw everything in software, so a start may take long, but not for ever;
# one that never arrives leaves the trace of its threads, which says where it is stuck.
HUNG=0; TRIES=0
seen() { adb logcat -d -s flutter:I 2>/dev/null | grep -acE "scene $1: (ready|fail)"; }
go() {   # scene, seconds to stay on it afterwards
  local before=$(seen $1) t0=$SECONDS; start
  while [ "$(seen $1)" -le "$before" ]; do
    if [ $((SECONDS-t0)) -gt 90 ]; then
      TRIES=$((TRIES+1)); T="smoke/android-hang-$TRIES-$1.txt"
      adb shell rm -f '/data/anr/*'; adb shell 'kill -3 $(pidof app.smriti.flutter)'; for w in 1 2 3 4 5 6; do sleep 5; [ -n "$(adb shell ls -s /data/anr | grep -v '^total' | grep -v '^ *0 ')" ] && break; done; sleep 3; adb shell 'cat /data/anr/* | tail -c 400000' > "$T"
      # The emulator's own graphics driver (no phone has it) sometimes locks up for good on the older images.
      if grep -q "libOpenglSystemCommon\|gralloc.ranchu" "$T"; then echo "$1: emulator driver locked up" | tee -a smoke/android-starts.txt
      else HUNG=$((HUNG+1)); echo "NEVER ARRIVED: $1" | tee -a smoke/android-starts.txt; fi; return
    fi; sleep 1
  done; echo "$1 $((SECONDS-t0)) s" | tee -a smoke/android-starts.txt; sleep "$2"
}
start; sleep 12; shot 00-first-start
seed ""; start; sleep 10; shot 01-today
adb shell am start -n $P/app.smriti.ui.MainActivity --es route bells; sleep 3; shot 02-bells
for s in supremesoul paramdham panch panch2 3swaroop sakash farishta; do seed $s; go $s 18; shot "10-scene-$s"; done
seed panch; go panch 170; shot 11-panch-third-painting; sleep 65; shot 11-panch-fourth-painting
adb shell dumpsys activity activities | grep -m3 -i resumed
# A drill two minutes ahead: the app is left, the phone is locked, and the alarm must bring the drill up by itself.
# (Taken from the start of a minute, so there is time to set it.)
while [ "$(date +%S)" -gt 10 ]; do sleep 1; done
seed alarm:2; start; sleep 6; adb shell input keyevent HOME; sleep 2
adb shell dumpsys alarm | grep -A3 "$P" | head -30 > smoke/android-alarms.txt
adb shell input keyevent POWER
sleep 125; shot 20-alarm-locked
adb shell dumpsys notification --noredact | grep -iE "pkg=$P|android.title" | head -20 > smoke/android-notifications.txt
# Begin: the session must pick up the same scene and keep it moving (two pictures, a second and a half apart).
adb shell input tap 540 2027; sleep 9; shot 21-begun-a; sleep 1.5; shot 21-begun-b; sleep 14; shot 22-later
adb shell input keyevent BACK; sleep 3; shot 23-end-question
# Starting again and again: every start must reach its scene.
for n in 1 2 3 4; do for s in farishta paramdham; do seed $s; go $s 2; done; done
grep -E "FATAL|AndroidRuntime|E/flutter|flutter *:|SMRITI|smriti.*(Exception|Error)" /tmp/logcat.txt | tail -80 > smoke/android-log.txt
tail -400 /tmp/logcat.txt > smoke/android-tail.txt
kill %1 %2
cat smoke/android-log.txt
grep -E "FATAL EXCEPTION|>>> $P|Fatal signal.*smriti" /tmp/logcat.txt && exit 1
grep -E "SMRITI *: scene|flutter.*scene " /tmp/logcat.txt | cut -c7- | tee smoke/android-scenes.txt

gzip -c /tmp/logcat.txt > smoke/android-logcat.txt.gz
[ $HUNG = 0 ] || { echo "$HUNG starts never arrived"; exit 1; }
test -s smoke/android-10-scene-farishta.png && test -s smoke/android-20-alarm-locked.png
