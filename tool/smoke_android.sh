#!/bin/bash
# Runs the release APK on an emulator: first start, Today, every live scene, and a real drill alarm.
set -x
ADB=$(which adb)
adb() { timeout 60 "$ADB" "$@"; }
P=app.smriti.flutter; D=/data/data/$P/files; mkdir -p smoke
shot() { adb exec-out screencap -p > "smoke/android-$1.png"; }
adb root; adb wait-for-device; sleep 3; adb shell getprop ro.build.version.sdk
[ -n "$2" ] && adb shell "echo 'webview $2' > /data/local/tmp/webview-command-line && chmod 644 /data/local/tmp/webview-command-line"
adb install -r "$1" || exit 1
adb shell pm grant $P android.permission.POST_NOTIFICATIONS
adb shell appops set $P SYSTEM_ALERT_WINDOW allow
adb shell appops set $P SCHEDULE_EXACT_ALARM allow
"$ADB" logcat -c
"$ADB" logcat > /tmp/logcat.txt &
(while sleep 5; do echo "$(date +%T) $(pgrep -c qemu-system) $(free -m | awk '/Mem/{print $7}')"; done > smoke/android-host.txt) &
start() { adb shell am start -n $P/app.smriti.ui.MainActivity; }
seed() {
  adb shell am force-stop $P; python3 tool/smoke_state.py /tmp/s.json "$1"
  U=$(adb shell stat -c %u /data/data/$P | tr -d '\r'); adb shell mkdir -p $D; adb push /tmp/s.json $D/smriti.json; adb shell "chown -R $U:$U $D && restorecon -R $D"
}
start; sleep 12; shot 00-first-start
seed ""; start; sleep 10; shot 01-today
adb shell am start -n $P/app.smriti.ui.MainActivity --es route bells; sleep 3; shot 02-bells
for s in supremesoul paramdham panch panch2 3swaroop sakash farishta; do seed $s; start; sleep 14; shot "10-scene-$s"; done
adb shell dumpsys activity activities | grep -m3 -i resumed
# A drill two minutes ahead: the app is left, the phone is locked, and the alarm must bring the drill up by itself.
# (Taken from the start of a minute, so there is time to set it.)
while [ "$(date +%S)" -gt 10 ]; do sleep 1; done
seed alarm:2; start; sleep 6; adb shell input keyevent HOME; sleep 2
adb shell dumpsys alarm | grep -A3 "$P" | head -30 > smoke/android-alarms.txt
adb shell input keyevent POWER
sleep 125; shot 20-alarm-locked
adb shell dumpsys notification --noredact | grep -iE "pkg=$P|android.title" | head -20 > smoke/android-notifications.txt
adb shell input keyevent BACK; sleep 3
grep -E "FATAL|AndroidRuntime|E/flutter|flutter *:|SMRITI|smriti.*(Exception|Error)" /tmp/logcat.txt | tail -80 > smoke/android-log.txt
tail -400 /tmp/logcat.txt > smoke/android-tail.txt
kill %1 %2
cat smoke/android-log.txt
grep -q "FATAL EXCEPTION" smoke/android-log.txt && exit 1

test -s smoke/android-10-scene-farishta.png && test -s smoke/android-20-alarm-locked.png
