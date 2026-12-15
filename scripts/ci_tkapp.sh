#!/usr/bin/env bash
# Installs the Tk probe and photographs what Tk drew.
# Kept in a file because the emulator action runs its script with sh.
set +e

mkdir -p shots
APK=tkprobe.apk
PKG=com.sasahussein.tkprobe

adb shell settings put global hide_error_dialogs 1
adb install -r "$APK"
echo "install exit $?"

adb logcat -c
adb shell am start -n $PKG/.TkActivity
sleep 6
adb exec-out screencap -p > shots/tk_early.png
sleep 14
adb exec-out screencap -p > shots/tk_real.png
sleep 10
adb exec-out screencap -p > shots/tk_real_2.png

# what Tk and SDL said, in their own words
adb logcat -d -s tkprobe:V libtk:V SDL:V SDL/app:V AndroidRuntime:E DEBUG:V > shots/tk_logcat.txt
grep -aE "tkprobe|Tcl_Init|Tk_Init|SDL_main|FATAL|Exception" shots/tk_logcat.txt | tail -40

adb logcat -d > shots/logcat.txt
exit 0
