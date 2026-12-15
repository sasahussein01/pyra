"""Capture each native Tk dialog/window when the script says it is mapped."""
import pathlib
import subprocess
import time


def adb(*args):
    return subprocess.check_output(['adb', *args], timeout=12)


stages = ('widgets', 'images-canvas', 'context-menu', 'fonts',
          'messagebox', 'filedialog', 'colorchooser', 'simpledialog')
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
    time.sleep(.3)
for _ in range(26):
    log = adb('logcat', '-d', '-s', 'pyra-tk-parity:V').decode(errors='replace')
    if 'Clean mainloop exit' in log:
        time.sleep(2)
        pathlib.Path('shots', '74_native_callback_and_exit_console.png').write_bytes(adb('exec-out', 'screencap', '-p'))
        break
    time.sleep(.75)
pathlib.Path('shots', 'native_compat_logcat.txt').write_text(log)
assert not pending, f'Missing mapped frames: {sorted(pending)}'
