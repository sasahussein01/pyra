#!/usr/bin/env bash
# Installs AndroWish's released build and photographs what Tk draws.
set +e

mkdir -p shots
adb shell settings put global hide_error_dialogs 1

curl -sSL --max-time 200 -o /tmp/androwish.apk https://androwish.org/download/AndroWish64-8e9d986cd1-debug.apk
ls -la /tmp/androwish.apk
adb install -r /tmp/androwish.apk
echo "install exit $?"

adb logcat -c
adb shell am start -n tk.tcl.wish/.AndroWishLauncher
sleep 50
adb exec-out screencap -p > shots/androwish_1.png
sleep 10
adb exec-out screencap -p > shots/androwish_2.png

# if a first-run screen is in the way, dismiss it and shoot again
adb shell input keyevent KEYCODE_BACK
sleep 5
adb exec-out screencap -p > shots/androwish_3.png

adb logcat -d > shots/logcat.txt
grep -aE "libtk|tcl|Tk|SDL" shots/logcat.txt | tail -30
exit 0
