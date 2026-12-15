"""Tap Run, wait for the density frame, capture it with its log lines."""
import pathlib
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET


def adb(*args):
    return subprocess.check_output(['adb', *args], timeout=16)


name, log_path = sys.argv[1], sys.argv[2]


def run_point():
    adb('shell', 'uiautomator', 'dump', '/sdcard/pyra_run.xml')
    root = ET.fromstring(adb('exec-out', 'cat', '/sdcard/pyra_run.xml'))
    for node in root.iter('node'):
        label = (node.get('content-desc', '') + node.get('text', '')).strip().lower()
        if label == 'run':
            x1, y1, x2, y2 = map(int, re.findall(r'\d+', node.get('bounds', '')))
            return (x1 + x2) // 2, (y1 + y2) // 2
    return 988, 203


x, y = run_point()
adb('shell', 'input', 'tap', str(x), str(y))
log = ''
deadline = time.monotonic() + 45
while time.monotonic() < deadline:
    log = adb('logcat', '-d', '-s', 'pyra-tk-parity:V').decode(errors='replace')
    if 'Frame ready: density' in log:
        time.sleep(1)
        pathlib.Path('shots', name + '.png').write_bytes(adb('exec-out', 'screencap', '-p'))
        break
    time.sleep(1)
pathlib.Path(log_path).write_text(log)
lines = [line for line in log.splitlines() if 'pyra-tk-parity' in line]
print(f'Run button tapped at {x},{y}')
print('\n'.join(lines[-14:]))
assert 'Frame ready: density' in log, log[-1500:]
