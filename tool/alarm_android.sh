#!/bin/bash
# Only the drill alarm on a locked phone, several times over, with the threads' traces when it does not stay on screen.
ADB=$(which adb); adb() { timeout 60 "$ADB" "$@"; }
P=app.smriti.flutter; D=/data/data/$P/files; mkdir -p smoke
adb root; adb wait-for-device; sleep 3; adb install -r "$1" || exit 1
adb shell pm grant $P android.permission.POST_NOTIFICATIONS; adb shell appops set $P SYSTEM_ALERT_WINDOW allow; adb shell appops set $P SCHEDULE_EXACT_ALARM allow
adb shell settings put global hide_error_dialogs 1; "$ADB" logcat -G 8M; "$ADB" logcat -c
adb shell am start -n $P/app.smriti.ui.MainActivity; sleep 12
for n in 1 2 3 4; do
  while [ "$(date +%S)" -gt 10 ]; do sleep 1; done
  adb shell input keyevent HOME; sleep 1; adb shell am force-stop $P; python3 tool/smoke_state.py /tmp/s.json alarm:1; rm -f /tmp/x
  U=$(adb shell stat -c %u /data/data/$P | tr -d '\r'); adb shell rm -f $D/smriti.json.bak $D/smriti.json.new; adb push /tmp/s.json $D/smriti.json; adb shell "chown -R $U:$U $D && restorecon -R $D"
  adb shell rm -rf '/data/anr/*'; adb shell am start -n $P/app.smriti.ui.MainActivity; sleep 8; adb shell input keyevent HOME; sleep 2; adb shell input keyevent POWER
  while [ "$(date +%S)" -gt 5 ]; do sleep 1; done; sleep 22
  adb exec-out screencap -p > smoke/alarm-$n.png
  if adb shell dumpsys activity activities | grep -i "resumed" | grep -q DrillActivity; then echo "RESULT $n: the drill is on screen"; else
    echo "RESULT $n: GONE"; adb shell 'ls -la /data/anr'; adb shell 'cat $(ls -t /data/anr/anr_* | head -1) | head -c 300000' > smoke/alarm-$n-trace.txt; fi
  adb shell input keyevent BACK; sleep 1; adb shell input keyevent HOME
done
"$ADB" logcat -d | gzip > smoke/alarm-logcat.txt.gz
