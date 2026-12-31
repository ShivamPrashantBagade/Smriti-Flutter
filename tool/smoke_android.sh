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
"$ADB" logcat -c
"$ADB" logcat > /tmp/logcat.txt &
(while sleep 5; do echo "$(date +%T) $(pgrep -c qemu-system) $(free -m | awk '/Mem/{print $7}')"; done > smoke/android-host.txt) &
start() { adb shell am start -n $P/app.smriti.ui.MainActivity; }
seed() {
  adb shell am force-stop $P; python3 tool/smoke_state.py /tmp/s.json "$1"
  U=$(adb shell stat -c %u /data/data/$P | tr -d '\r'); adb shell mkdir -p $D; 
  for i in 1 2 3; do
    adb push /tmp/s.json $D/smriti.json && adb shell "chown -R $U:$U $D && restorecon -R $D"
    [ "$(adb shell cat $D/smriti.json | md5sum)" = "$(md5sum < /tmp/s.json)" ] && return; sleep 3
  done; echo "the state could not be written"
}
# A start that shows nothing is a failure: the main thread's trace says where it is stuck.
HUNG=0
check() {
  sleep "$2"; grep -q "scene $1: \(ready\|fail\)" <(tail -c +$FROM /tmp/logcat.txt) && return
  HUNG=$((HUNG+1)); echo "HUNG: $1 (start $HUNG)"; adb shell 'kill -3 $(pidof app.smriti.flutter)'; sleep 4
  adb shell 'cat /data/anr/* | head -c 400000' > "smoke/android-hang-$HUNG-$1.txt"; adb shell dumpsys activity top | head -c 20000 > "smoke/android-hang-$HUNG-top.txt"
}
start; sleep 12; shot 00-first-start
seed ""; start; sleep 10; shot 01-today
adb shell am start -n $P/app.smriti.ui.MainActivity --es route bells; sleep 3; shot 02-bells
for s in supremesoul paramdham panch panch2 3swaroop sakash farishta; do seed $s; FROM=$(stat -c %s /tmp/logcat.txt); start; check $s 20; shot "10-scene-$s"; done
# Starting again and again: every start must reach its scene.
for n in 1 2 3 4 5 6 7 8 9 10; do for s in farishta paramdham; do seed $s; FROM=$(stat -c %s /tmp/logcat.txt); start; check $s 7; done; done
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
grep -E "FATAL|AndroidRuntime|E/flutter|flutter *:|SMRITI|smriti.*(Exception|Error)" /tmp/logcat.txt | tail -80 > smoke/android-log.txt
tail -400 /tmp/logcat.txt > smoke/android-tail.txt
kill %1 %2
cat smoke/android-log.txt
grep -E "FATAL EXCEPTION|>>> $P|Fatal signal.*smriti" /tmp/logcat.txt && exit 1
grep -E "SMRITI *: scene|flutter.*scene " /tmp/logcat.txt | cut -c7- | tee smoke/android-scenes.txt

gzip -c /tmp/logcat.txt > smoke/android-logcat.txt.gz
[ $HUNG = 0 ] || { echo "$HUNG starts hung"; exit 1; }
test -s smoke/android-10-scene-farishta.png && test -s smoke/android-20-alarm-locked.png
