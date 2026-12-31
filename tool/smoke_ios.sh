#!/bin/bash
# Runs the simulator build: first start, Today, the tabs opened by link, and every live scene.
set -x
P=app.smriti.flutter; mkdir -p smoke; U=$1
xcrun simctl install $U build/ios/iphonesimulator/Runner.app || exit 1
shot() { xcrun simctl io $U screenshot "smoke/ios-$1.png"; }
start() { xcrun simctl launch --terminate-running-process $U $P; }
seed() {
  xcrun simctl terminate $U $P; D="$(xcrun simctl get_app_container $U $P data)/Library/Application Support"; mkdir -p "$D"
  python3 tool/smoke_state.py "$D/smriti.json" "$1"
}
start; sleep 25; shot 00-first-start
seed ""; start; sleep 12; shot 01-today
for s in supremesoul paramdham panch panch2 3swaroop sakash farishta; do seed $s; start; sleep 30; shot "10-scene-$s"; done
xcrun simctl spawn $U log show --last 8m --style compact --predicate 'process == "Runner" AND (eventMessage CONTAINS "SMRITI scene" OR eventMessage CONTAINS "flutter: scene")' | tee smoke/ios-scenes.txt
G="$(xcrun simctl get_app_container $U $P groups | awk '{print $2}')"; ls -la "$G"; head -c 1500 "$G/widget.json" > smoke/ios-widget.json
D="$(xcrun simctl get_app_container $U $P data)/Library"; ls -la "$D/Sounds" "$D/Application Support" > smoke/ios-files.txt; cat smoke/ios-files.txt
xcrun simctl spawn $U launchctl list | grep $P > smoke/ios-running.txt || { echo "app is not running"; exit 1; }
ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i runner && exit 1
exit 0
