#!/bin/bash
# Plays the finished app on an Android phone simulated by GitHub: menu, story, skip, fight.
set -x
mkdir -p shots
adb shell wm size 360x640; adb shell wm density 160
adb shell settings put secure immersive_mode_confirmations confirmed
adb install -r JianVsTariq-test.apk || exit 1
adb logcat -G 16M; adb logcat -c
adb shell monkey -p com.plaethos99.brokenform -c android.intent.category.LAUNCHER 1
# This phone has no graphics card, so a frame can take seconds. Never tap before the app says what it is showing.
log() { adb logcat -d -v brief > shots/log.txt; }
count() { grep -c "touch: showing $1" shots/log.txt; }
showing() { for i in $(seq 75); do calm; log; [ "$(count "$1")" -ge "$2" ] && return 0; sleep 4; done; echo "never saw: $1"; ok=1; return 1; }
# Android itself can stall on this slow machine and cover the game with its own box: press Wait. Ours freezing still fails.
calm() { for i in 1 2 3 4 5; do adb shell dumpsys window windows | grep -q "Application Not Responding: system" || return 0; echo "Android itself stalled, pressing Wait"; adb shell input tap 230 229; sleep 5; done; }
shot() { calm; adb exec-out screencap -p > "shots/$1.png"; }
ok=0
showing menu 1; sleep 3; shot 1_menu
adb shell input tap 178 153
showing scene 1; sleep 3
adb shell input tap 320 120; sleep 20; shot 2_story
calm; adb shell input tap 584 23
showing fight 1; sleep 15; shot 3_fight
adb shell input swipe 84 281 125 281 3000
adb shell input swipe 515 314 515 314 400
sleep 5; shot 4_punch
sleep 15; shot 5_later
log
adb shell dumpsys meminfo com.plaethos99.brokenform | head -40 | tee shots/memory.txt
pid=$(adb shell pidof com.plaethos99.brokenform); [ -n "$pid" ] || { echo "the app is not running any more"; ok=1; }
grep -E "godot|FATAL|AndroidRuntime" shots/log.txt | cut -c1-240 | head -60
grep -q "version $(cat VERSION_ID)" shots/log.txt || { echo "the version id is not the PC game's"; ok=1; }
grep -qE "SCRIPT ERROR|SHADER ERROR|linking failed|failed to compile|FATAL EXCEPTION|Fatal signal" shots/log.txt && { echo "errors in the log"; ok=1; }
# A blank or frozen screen must not pass: a real picture of the dockyard is a big file, and no two are alike
ls -l shots
for p in 1_menu:20000 2_story:40000 3_fight:100000 4_punch:100000 5_later:100000; do
  n=$(stat -c %s "shots/${p%%:*}.png"); [ "$n" -ge "${p##*:}" ] || { echo "${p%%:*} looks blank ($n bytes)"; ok=1; }
done
[ "$(md5sum shots/*.png | cut -d' ' -f1 | sort -u | wc -l)" = 5 ] || { echo "the picture does not change"; ok=1; }
adb root > /dev/null 2>&1; sleep 2; adb pull /data/anr shots/anr > /dev/null 2>&1
adb shell dumpsys window windows | grep "Application Not Responding: com.plaethos99" && { echo "the app froze"; ok=1; }
exit $ok
