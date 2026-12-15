"""Capture each native Tk dialog/window when the script says it is mapped."""
import pathlib
import re
import subprocess
import time


def adb(*args):
    return subprocess.check_output(['adb', *args], timeout=12)


stages = ('widgets', 'images-canvas', 'context-menu', 'fonts',
          'messagebox', 'filedialog', 'colorchooser', 'simpledialog')
tapped = []


def tap_dialog_button(log, stage):
    found = re.findall(r'Dialog button geometry: ' + re.escape(stage) + r' (\d+) (\d+) (\d+) (\d+)', log)
    if not found:
        return
    x, y, w, h = map(int, found[-1])
    adb('shell', 'input', 'tap', str(x + w // 2), str(y + h // 2))
    tapped.append(f'{stage} at {x + w // 2},{y + h // 2}')
    time.sleep(1.2)
pending = set(stages)
end = time.monotonic() + 62
while pending and time.monotonic() < end:
    log = adb('logcat', '-d', '-s', 'pyra-tk-parity:V').decode(errors='replace')
    for stage in stages:
        if stage in pending and ('Frame ready: ' + stage) in log:
            time.sleep(.45)
            target = pathlib.Path('shots', f'{65 + stages.index(stage)}_native_{stage}.png')
            target.write_bytes(adb('exec-out', 'screencap', '-p'))
            pending.remove(stage)
            tap_dialog_button(log, stage)
    time.sleep(.3)
for _ in range(26):
    log = adb('logcat', '-d', '-s', 'pyra-tk-parity:V').decode(errors='replace')
    if 'Clean mainloop exit' in log:
        # The console screen has to be up with the run's text before we shoot.
        for _ in range(30):
            adb('shell', 'uiautomator', 'dump', '/sdcard/pyra_console.xml')
            dump = adb('exec-out', 'cat', '/sdcard/pyra_console.xml')
            text = dump.decode(errors='replace')
            if 'callback traceback reached the run output' in text or 'Intentional Tk callback' in text:
                time.sleep(1)
                pathlib.Path('shots', '74_native_callback_and_exit_console.png').write_bytes(adb('exec-out', 'screencap', '-p'))
                pathlib.Path('shots', 'native_console_text.txt').write_bytes(dump)
                break
            time.sleep(1)
        break
    time.sleep(.75)
pathlib.Path('shots', 'native_compat_logcat.txt').write_text(log)
print('Real dialog taps: ' + ('; '.join(tapped) if tapped else 'none'))
assert not pending, f'Missing mapped frames: {sorted(pending)}'
