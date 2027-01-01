#!/bin/bash
# Plays the finished app on an Android phone simulated by GitHub: menu, story, skip, fight.
set -x
mkdir -p shots
adb shell wm size 720x1280; adb shell wm density 320
adb shell settings put secure immersive_mode_confirmations confirmed
adb install -r JianVsTariq.apk || exit 1
adb logcat -c
adb shell monkey -p com.plaethos99.brokenform -c android.intent.category.LAUNCHER 1
log() { adb logcat -d -v brief > shots/log.txt; }
until_log() { for i in $(seq "$2"); do log; grep -q "$1" shots/log.txt && return 0; sleep 5; done; echo "never saw: $1"; return 1; }
shot() { adb exec-out screencap -p > "shots/$1.png"; }
ok=0
until_log "touch: ready" 60 || ok=1
sleep 5; shot 1_menu
adb shell input tap 356 307
until_log "touch: story" 60 || ok=1
sleep 30; shot 2_story
adb shell input tap 1169 46
sleep 25; shot 3_fight
adb shell input swipe 168 562 250 562 3000
adb shell input swipe 1030 628 1030 628 400
sleep 2; shot 4_punch
sleep 10; shot 5_later
log
adb shell dumpsys meminfo com.plaethos99.brokenform | head -40 | tee shots/memory.txt
pid=$(adb shell pidof com.plaethos99.brokenform); [ -n "$pid" ] || { echo "the app is not running any more"; ok=1; }
grep -E "godot|FATAL|AndroidRuntime|lowmemory" shots/log.txt | tail -80
grep -q "version $(cat VERSION_ID)" shots/log.txt || { echo "the version id is not the PC game's"; ok=1; }
grep -qE "SCRIPT ERROR|SHADER ERROR|FATAL EXCEPTION|Fatal signal" shots/log.txt && { echo "errors in the log"; ok=1; }
exit $ok
