#!/usr/bin/env bash
# Runs tools/emulator/script.txt on the emulator. Lines: tap X Y | wait S |
# shot NAME | rotate land|port | swipe X1 Y1 X2 Y2 | text WORD
mkdir -p /tmp/shots
PKG=com.zdmgold.gevurah
adb install -r app/build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am force-stop $PKG
adb shell am start -W -n $PKG/.MainActivity | tee /tmp/shots/start_time.txt
adb shell settings put system accelerometer_rotation 0
n=0
while read -r cmd a b c d; do
  case "$cmd" in
    tap) adb shell input tap "$a" "$b" ;;
    swipe) adb shell input swipe "$a" "$b" "$c" "$d" 200 ;;
    wait) sleep "$a" ;;
    shot) adb exec-out screencap -p > "/tmp/shots/$a.png" ;;
    rotate) if [ "$a" = land ]; then adb shell settings put system user_rotation 1; else adb shell settings put system user_rotation 0; fi ;;
    ''|\#*) ;;
  esac
done < tools/emulator/script.txt
adb shell pidof $PKG || echo "NOT RUNNING" | tee -a /tmp/shots/start_time.txt
adb logcat -d | grep -E "FATAL EXCEPTION|E/flutter|GevurahAudio" | head -40 > /tmp/shots/crash_lines.txt || true
