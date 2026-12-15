#!/usr/bin/env bash
# Captures Pyra's screens on the emulator and proves the MCP loop.
# Kept in a file rather than inline in the workflow: the runner executes the
# action script with sh, and a heredoc inside YAML is fragile there.
set +e

mkdir -p shots
APK=build/app/outputs/flutter-apk/app-debug.apk
PKG=com.sasahussein.pyra

# Under software rendering the emulator's launcher occasionally ANRs and its
# dialog lands on top of every capture. Hide system error dialogs so the frames
# show the app; the app's own failures still reach logcat, which is captured.
adb shell settings put global hide_error_dialogs 1

adb install -r "$APK"
adb shell am start -n $PKG/.MainActivity
sleep 45
adb exec-out screencap -p > shots/01_editor_light.png

# run the sample through the FAB
adb shell input tap 950 2050
sleep 12
adb exec-out screencap -p > shots/02_console.png
adb shell input keyevent KEYCODE_BACK
sleep 3

# drawer
adb shell input tap 90 150
sleep 3
adb exec-out screencap -p > shots/03_drawer.png
adb shell input keyevent KEYCODE_BACK
sleep 2

# dark theme
adb shell cmd uimode night yes
sleep 6
adb exec-out screencap -p > shots/04_editor_dark.png
adb shell cmd uimode night no
sleep 4

# packages, with a real install
adb shell am force-stop $PKG
adb shell am start -n $PKG/.MainActivity --es screen packages --es demo pyfiglet
sleep 40
adb exec-out screencap -p > shots/05_packages_install.png

# the remaining screens, opened by name
i=6
for screen in settings repl files; do
  adb shell am force-stop $PKG
  adb shell am start -n $PKG/.MainActivity --es screen "$screen"
  sleep 16
  adb exec-out screencap -p > "shots/0${i}_${screen}.png"
  i=$((i+1))
done

# ---- MCP: pair over the relay and drive the app with plain HTTPS
CODE="qa$(date +%s)"
echo "mcp code: $CODE"
adb shell am force-stop $PKG
adb shell am start -n $PKG/.MainActivity --es screen mcp --es mcpcode "$CODE"
sleep 25
adb exec-out screencap -p > shots/10_mcp.png

python3 scripts/mcp_probe.py "$CODE" > shots/mcp_transcript.txt 2>&1
cat shots/mcp_transcript.txt

adb exec-out screencap -p > shots/11_mcp_after.png

# ---- tkinter: run the demo the agent wrote over MCP
adb shell am force-stop $PKG
adb shell am start -n $PKG/.MainActivity --es screen console --es demo tk_demo.py
sleep 45
adb exec-out screencap -p > shots/12_tk_window.png
# close the Tk page and capture the console log behind it, so the frame set
# shows both the window and the lines the script printed
adb shell input keyevent KEYCODE_BACK
sleep 5
adb exec-out screencap -p > shots/13_tk_console.png

# ---- the same tkinter script, drawn by real Tk instead of the app
adb shell am force-stop $PKG
adb shell am start -n $PKG/.MainActivity --es screen console --es demo tk_demo.py --es tkrenderer 1
sleep 45
adb exec-out screencap -p > shots/14_tk_real_renderer.png
adb logcat -d -s pyra-tk:V pyra:V AndroidRuntime:E > shots/tk_renderer_logcat.txt
grep -aE "pyra-tk|Tk_Init|tcl error" shots/tk_renderer_logcat.txt | tail -20

# ---- the editor's error badge: a real syntax error, then the same script fixed
adb shell am force-stop $PKG
adb shell am start -n $PKG/.MainActivity --es file broken.py
sleep 30
adb exec-out screencap -p > shots/15_editor_error.png

# the badge is tappable; tap it and capture what it opens
adb shell input tap 78 2123
sleep 5
adb exec-out screencap -p > shots/18_problems_sheet.png

# and the same sheet reached through the code the tap runs, in case a tap
# misses on another screen size
adb shell am force-stop $PKG
adb shell am start -n $PKG/.MainActivity --es file broken.py --es sheet 1
sleep 30
adb exec-out screencap -p > shots/19_problems_sheet_launch.png

adb shell am force-stop $PKG
adb shell am start -n $PKG/.MainActivity --es file fixed.py
sleep 30
adb exec-out screencap -p > shots/16_editor_clean.png

# ---- pyflakes, not just the parser: an undefined name and an unused import
adb shell am force-stop $PKG
adb shell am start -n $PKG/.MainActivity --es file warn.py
sleep 30
adb exec-out screencap -p > shots/17_editor_pyflakes.png
adb shell input tap 78 2123
sleep 5
adb exec-out screencap -p > shots/20_pyflakes_sheet.png

# ---- on-device self test
adb shell am force-stop $PKG
adb shell am start -n $PKG/.MainActivity --es screen selftest
sleep 55
adb exec-out screencap -p > shots/09_selftest.png

# Run a normal saved script via the editor's visible Run action.
adb shell am force-stop $PKG
adb shell run-as $PKG mkdir -p files/scripts
adb shell run-as $PKG sh -c '"cat > files/scripts/native_editor_demo.py"' < scripts/native_tk_editor_demo.py
adb shell am start -n $PKG/.MainActivity --es file native_editor_demo.py --es tkrenderer 1
sleep 18
adb exec-out screencap -p > shots/41_native_editor_source.png
adb shell input tap 988 203
sleep 16
adb exec-out screencap -p > shots/42_native_editor_run.png
adb shell input tap 58 171
sleep 5
adb exec-out screencap -p > shots/60_native_back_to_console.png

# Force only the native loader refusal in debug; a normal Tk script must still
# run via its compatibility renderer through the editor's same Run button.
adb shell am force-stop $PKG
adb shell am start -n $PKG/.MainActivity --es file tk_demo.py --es tkrenderer 1 --es nativefail 1
sleep 17
adb shell input tap 988 203
sleep 15
adb exec-out screencap -p > shots/43_native_fallback.png

# Highest-priority Android Tk compatibility check: keyboard taps into Tk Entry.
adb shell am force-stop $PKG
adb shell run-as $PKG sh -c '"cat > files/scripts/native_tk_entry_demo.py"' < scripts/native_tk_entry_demo.py
adb shell am start -n $PKG/.MainActivity --es file native_tk_entry_demo.py --es tkrenderer 1
sleep 15
adb shell input tap 988 203
sleep 10
python3 scripts/native_entry_ime_probe.py > shots/native_ime_probe.txt 2>&1
if [ $? -ne 0 ]; then adb exec-out screencap -p > shots/64_native_ime_probe_stopped.png; fi
adb logcat -d -s pyra-tk-parity:V > shots/native_parity_logcat.txt

# Native toolkit checklist, separate from (and after) the real soft-keyboard gate.
adb shell am force-stop $PKG
adb shell run-as $PKG sh -c '"cat > files/scripts/native_tk_compat_demo.py"' < scripts/native_tk_compat_demo.py
adb shell am start -n $PKG/.MainActivity --es file native_tk_compat_demo.py --es tkrenderer 1
sleep 14
adb shell input tap 988 203
python3 scripts/native_tk_compat_capture.py > shots/native_compat_probe.txt 2>&1
if [ $? -ne 0 ]; then adb exec-out screencap -p > shots/75_native_compat_stopped.png; fi

# Item 8: the same toolkit measured at two screen densities.
adb shell wm density reset
adb shell am force-stop $PKG
adb shell run-as $PKG sh -c '"cat > files/scripts/native_tk_density_demo.py"' < scripts/native_tk_density_demo.py
adb logcat -c
adb shell am start -n $PKG/.MainActivity --es file native_tk_density_demo.py --es tkrenderer 1
sleep 12
python3 scripts/native_density_probe.py 76_native_density_default shots/native_density_default_logcat.txt > shots/native_density_default_probe.txt 2>&1
adb shell wm density 560
adb shell am force-stop $PKG
adb logcat -c
adb shell am start -n $PKG/.MainActivity --es file native_tk_density_demo.py --es tkrenderer 1
sleep 14
python3 scripts/native_density_probe.py 77_native_density_560 shots/native_density_560_logcat.txt > shots/native_density_560_probe.txt 2>&1
adb shell wm density reset

# Separate debug-only activity with native CPython/Tk. No shim drawing.
adb shell am force-stop $PKG
adb shell am start -n $PKG/.MainActivity --es screen nativeprobe
sleep 28
adb exec-out screencap -p > shots/40_native_tk_window.png
adb logcat -d -s pyra-native-tk:V pyra-tk:V AndroidRuntime:E > shots/native_tk_abi_logcat.txt
adb logcat -d > shots/logcat.txt
exit 0
