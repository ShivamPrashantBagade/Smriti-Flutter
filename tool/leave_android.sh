#!/bin/bash
# Leaving a running drill must stop its music and its clock; a locked screen must not. A scheduled Master Off must show on time.
ADB=$(which adb); adb() { timeout 60 "$ADB" "$@"; }
P=app.smriti.flutter; D=/data/data/$P/files; FAIL=0; mkdir -p smoke
adb root; adb wait-for-device; sleep 3; adb install -r "$1" || exit 1
adb shell pm grant $P android.permission.POST_NOTIFICATIONS; adb shell appops set $P SYSTEM_ALERT_WINDOW allow; adb shell appops set $P SCHEDULE_EXACT_ALARM allow
"$ADB" logcat -G 8M; "$ADB" logcat -c; adb shell am start -n $P/app.smriti.ui.MainActivity; sleep 12
seed() {
  adb shell input keyevent HOME; sleep 1; adb shell am force-stop $P; python3 tool/smoke_state.py /tmp/s.json "$1"
  U=$(adb shell stat -c %u /data/data/$P | tr -d '\r'); adb shell rm -f $D/smriti.json.bak $D/smriti.json.new; adb push /tmp/s.json $D/smriti.json; adb shell "chown -R $U:$U $D && restorecon -R $D"
  adb shell am start -n $P/app.smriti.ui.MainActivity
}
music() { adb shell dumpsys audio | grep "AudioPlaybackConfiguration" | grep "u/pid:$(adb shell stat -c %u /data/data/$P | tr -d '\r')/" | grep -q "state:started" && echo playing || echo silent; }
paused() { adb shell cat $D/smriti.json | python3 -c "import json,sys; a=json.load(sys.stdin).get('active'); print('ended' if not a else 'paused' if a['pausedAt'] else 'running')"; }
is() { if [ "$2" = "$3" ]; then echo "RESULT ok: $1 ($2)"; else echo "RESULT WRONG: $1: $2, not $3"; FAIL=1; fi; }
seed ${SCENE:-sakash}
# No black moments: a picture every second while the scene starts, and while it is loaded again in a lighter form.
sleep 4; for k in $(seq 10 33); do adb exec-out screencap -p > smoke/start-$k.png; sleep .4; done
is "in the drill, music" "$(music)" playing; is "in the drill, clock" "$(paused)" running; adb exec-out screencap -p > smoke/1-drill.png
adb shell input keyevent POWER; sleep 6
is "screen locked, music" "$(music)" playing; is "screen locked, clock" "$(paused)" running
adb shell input keyevent POWER; sleep 6; adb exec-out screencap -p > smoke/1b-unlocked.png
adb shell input keyevent HOME; sleep 3
is "another app in front, music" "$(music)" silent; is "another app in front, clock" "$(paused)" paused
sleep 20; adb shell am start -a android.settings.SETTINGS; sleep 5; is "later, music" "$(music)" silent; is "later, clock" "$(paused)" paused
adb shell input keyevent APP_SWITCH; sleep 3; adb exec-out screencap -p > smoke/2-recents.png
adb shell am start -n $P/app.smriti.ui.drill.DrillActivity --es drill_id t --ei stage 2; sleep 8
is "back in the drill, music" "$(music)" silent; adb exec-out screencap -p > smoke/3-back.png
adb shell input tap 540 2117; sleep 9; is "resumed, music" "$(music)" playing; is "resumed, clock" "$(paused)" running; adb exec-out screencap -p > smoke/3b-resumed.png
while [ "$(date +%S)" -lt 5 ] || [ "$(date +%S)" -gt 15 ]; do sleep 1; done
seed off:1; sleep 22; adb exec-out screencap -p > smoke/4-before-off.png
while [ "$(date +%S)" -gt 5 ]; do sleep .2; done; sleep 2; date; adb exec-out screencap -p > smoke/5-two-seconds-after-off.png
sleep 20; adb exec-out screencap -p > smoke/6-later.png
adb logcat -d | gzip > smoke/leave-logcat.txt.gz; exit $FAIL
