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


def dialog_closed(stage):
    for _ in range(6):
        log = adb('logcat', '-d', '-s', 'pyra-tk-parity:V').decode(errors='replace')
        if ('Dialog closed: ' + stage) in log:
            return True
        time.sleep(.4)
    return False


def tap_dialog_button(log, stage):
    origin = re.findall(r'Tk surface origin: (\d+) (\d+)', log)
    candidates = [int(origin[-1][1])] if origin else []
    offsets = re.findall(r'Tk offset candidates: (\d+) (\d+) (\d+)', log)
    if offsets:
        candidates += [int(v) for v in offsets[-1]]
    found = re.findall(r'Dialog button geometry: ' + re.escape(stage) + r' (\d+) (\d+) (\d+) (\d+)', log)
    if found:
        x, y, w, h = map(int, found[-1])
        tried = []
        for dy in candidates:
            if dy in tried:
                continue
            tried.append(dy)
            adb('shell', 'input', 'tap', str(x + w // 2), str(y + dy + h // 2))
            time.sleep(1.2)
            if dialog_closed(stage):
                tapped.append(f'{stage} Tk widget at {x + w // 2},{y + dy + h // 2} (offset {dy})')
                return
        tapped.append(f'{stage} Tk widget tapped at offsets {tried}, still open')
        return
    # Android draws this dialog itself, so its buttons only exist in the
    # window dump. Tap the real button's own box, not a programmatic invoke.
    for _ in range(3):
        try:
            adb('shell', 'uiautomator', 'dump', '/sdcard/pyra_dialog.xml')
            xml = adb('exec-out', 'cat', '/sdcard/pyra_dialog.xml').decode(errors='replace')
        except subprocess.SubprocessError:
            continue
        for label, cx, cy, box in android_buttons(xml):
            adb('shell', 'input', 'tap', str(cx), str(cy))
            tapped.append(f'{stage} android {label!r} at {cx},{cy} box {box}')
            time.sleep(1.2)
            return
        time.sleep(0.6)


BUTTON_TEXTS = ('ok', 'cancel', 'open', 'save', 'select', 'done', 'yes', 'no', 'apply', 'create')


def android_buttons(xml):
    buttons = []
    for node in re.findall(r'<node[^>]*>', xml):
        text = re.search(r'text="([^"]*)"', node)
        bounds = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node)
        cls = re.search(r'class="([^"]*)"', node)
        if not (text and bounds):
            continue
        label = text.group(1).strip()
        if label.lower() not in BUTTON_TEXTS:
            continue
        if cls and 'Button' not in cls.group(1):
            continue
        x1, y1, x2, y2 = map(int, bounds.groups())
        buttons.append((label, (x1 + x2) // 2, (y1 + y2) // 2, bounds.group(0)[9:-1]))
    return buttons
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
