#!/usr/bin/env bash
# Runs tools/emulator/script.txt on the emulator. Lines: tap X Y | wait S |
# shot NAME | rotate land|port | swipe X1 Y1 X2 Y2 | swipef (fractions) | text WORD
# Usage: run_script.sh [script file]
mkdir -p /tmp/shots
SCRIPT=${1:-tools/emulator/script.txt}
PKG=com.zdmgold.gevurah
adb install -r app/build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am force-stop $PKG
adb shell am start -W -n $PKG/.MainActivity | tee /tmp/shots/start_time.txt
adb shell settings put system accelerometer_rotation 0 < /dev/null
W=0; H=0
probe() {
  adb exec-out screencap -p < /dev/null > /tmp/probe.png
  read -r W H < <(python3 -c "import struct;d=open('/tmp/probe.png','rb').read(24);print(*struct.unpack('>II',d[16:24]))")
  echo "screen $W x $H" | tee -a /tmp/shots/start_time.txt
}
frac() { python3 -c "print(int($1*$W), int($2*$H))"; }
while read -r cmd a b c d <&3; do
  case "$cmd" in
    tap) adb shell input tap "$a" "$b" < /dev/null ;;
    tapf) read -r x y < <(frac "$a" "$b"); adb shell input tap "$x" "$y" < /dev/null ;;
    burst) for i in $(seq 1 "$a"); do if [ $((i % 2)) = 0 ]; then fx=0.3; else fx=0.7; fi; read -r x y < <(frac $fx 0.5); adb shell input tap "$x" "$y" < /dev/null; done ;;
    hold) read -r x y < <(frac "$a" "$b"); adb shell input swipe "$x" "$y" "$x" "$y" "$c" < /dev/null ;;
    taptext) for i in $(seq 1 30); do adb shell uiautomator dump /sdcard/ui.xml < /dev/null >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; if python3 - "$a $b" <<'PY'
import re,sys
w=sys.argv[1].strip().lower()
x=open('/tmp/ui.xml',encoding='utf8').read()
for m in re.finditer(r'<node[^>]*>',x):
    n=m.group(0)
    t=(re.search(r' text="([^"]*)"',n) or [0,''])[1]+' '+(re.search(r'content-desc="([^"]*)"',n) or [0,''])[1]
    if w in t.lower():
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
        if b:
            a=list(map(int,b.groups()))
            open('/tmp/tap.txt','w').write('%d %d'%((a[0]+a[2])//2,(a[1]+a[3])//2)); sys.exit(0)
sys.exit(1)
PY
then read -r x y < /tmp/tap.txt; adb shell input tap "$x" "$y" < /dev/null; echo "taptext $a $b -> $x $y" >> /tmp/shots/start_time.txt; break; fi; sleep 1; done ;;
    probe) probe ;;
    swipef) read -r x1 y1 < <(frac "$a" "$b"); read -r x2 y2 < <(frac "$c" "$d"); adb shell input swipe "$x1" "$y1" "$x2" "$y2" 200 < /dev/null ;;
    swipe) adb shell input swipe "$a" "$b" "$c" "$d" 200 < /dev/null ;;
    back) adb shell input keyevent 4 < /dev/null ;;
    swipeup) read -r x y < <(frac 0.5 0.7); read -r x2 y2 < <(frac 0.5 0.25); adb shell input swipe "$x" "$y" "$x2" "$y2" 300 < /dev/null ;;
    dump) adb shell "kill -3 \$(pidof $PKG)" < /dev/null ;;
    home) adb shell input keyevent 3 < /dev/null ;;
    audio) { echo "== $(date +%T)"; adb shell dumpsys audio < /dev/null | grep -E -i "players:|AudioPlaybackConfiguration|state:|u/pid|pid:|started|paused|stopped" | head -40; adb shell dumpsys media.audio_flinger < /dev/null | grep -E -i "Output thread|standby|Standby|Active|active tracks|Track" | head -30; } > "/tmp/shots/audio_$a.txt" 2>&1 ;;
    wait) sleep "$a" ;;
    shot) adb exec-out screencap -p < /dev/null > "/tmp/shots/$a.png" ;;
    rotate) if [ "$a" = land ]; then adb shell settings put system user_rotation 1 < /dev/null; else adb shell settings put system user_rotation 0 < /dev/null; fi ;;
    ''|\#*) ;;
  esac
done 3< "$SCRIPT"
adb shell pidof $PKG || echo "NOT RUNNING" | tee -a /tmp/shots/start_time.txt
adb logcat -d | grep -E -i 'zdmgold|Fatal signal|SIGSEGV|SIGABRT|am_crash|am_proc_died|am_anr|DEBUG  ' | cut -c1-260 | head -80 > /tmp/shots/native_lines.txt || true
adb logcat -d | grep -E -A30 "FATAL EXCEPTION|E/flutter|GevurahAudio|GevurahResult" | head -120 > /tmp/shots/crash_lines.txt || true
adb logcat -d | grep -E -i 'ANR in|am_anr|unresponsive|Input dispatching|Davey|Skipped [0-9]+ frames|Long monitor|ART.*Thread suspend|SIGQUIT' | cut -c1-300 | head -120 > /tmp/shots/anr_lines.txt || true
adb root >/dev/null 2>&1 || true; sleep 3
adb shell 'ls -la /data/anr 2>&1; for f in /data/anr/*; do echo "== $f"; grep -A25 "^\"main\"" "$f" 2>/dev/null | head -60; done' > /tmp/shots/anr_traces.txt 2>&1 || true
adb logcat -d | grep -E -i 'flutter|dart|scene|gpu|impeller|vulkan' | grep -v -i 'Long monitor' | cut -c1-400 | tail -60 > /tmp/shots/flutter_lines.txt || true
# Why the app left the screen: process-death reasons and lifecycle lines, uncapped by the 80-line limit above.
adb shell dumpsys activity exit-info $PKG > /tmp/shots/exit_info.txt 2>&1 || true
adb logcat -d | grep -E -i 'am_proc_died|am_kill|am_crash|am_finish_activity|am_destroy_activity|am_pause_activity|am_resume_activity|Process .*com.zdmgold.gevurah.*has died|Killing .*zdmgold|lowmemorykiller|lmkd|SystemNavigator|moveTaskToBack|onTrimMemory' | cut -c1-300 | head -150 > /tmp/shots/lifecycle_lines.txt || true
