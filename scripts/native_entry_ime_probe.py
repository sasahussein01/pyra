"""Tap the Tk Entry and the visible Android keyboard, never inject text."""
import pathlib
import re
import subprocess
import time
import xml.etree.ElementTree as ET


def adb(*args):
    return subprocess.check_output(['adb', *args], timeout=16)


def shot(name):
    pathlib.Path('shots', name + '.png').write_bytes(adb('exec-out', 'screencap', '-p'))


def tap(x, y):
    adb('shell', 'input', 'tap', str(x), str(y))
    time.sleep(.8)


def displayed_key(key):
    adb('shell', 'uiautomator', 'dump', '/sdcard/pyra_ime.xml')
    root = ET.fromstring(adb('exec-out', 'cat', '/sdcard/pyra_ime.xml'))
    for node in root.iter('node'):
        if node.get('package', '').endswith('inputmethod.latin') and any(node.get(k, '').lower() == key for k in ('text', 'content-desc')):
            x1,y1,x2,y2 = map(int,re.findall(r'\d+',node.get('bounds','')))
            return (x1+x2)//2,(y1+y2)//2
    return None


shot('61_native_entry_before')
logs = adb('logcat', '-d', '-s', 'pyra-tk-parity:V').decode(errors='replace')
x,y,w,h = map(int, re.findall(r'Entry geometry: (\d+) (\d+) (\d+) (\d+)', logs)[-1])
tap(x+w//2, y+h//2)
time.sleep(2)
state = adb('shell', 'dumpsys', 'input_method').decode(errors='replace')
if not any(marker in state for marker in ('mInputShown=true','mIsInputViewShown=true','isInputViewShown=true')):
    tap(x+w//2, y+h//2+100)
    time.sleep(2)
    state = adb('shell','dumpsys','input_method').decode(errors='replace')
assert any(marker in state for marker in ('mInputShown=true','mIsInputViewShown=true','isInputViewShown=true')), 'Android soft keyboard did not open'
shot('62_native_entry_keyboard')
for key, fallback in [('q',(55,1735)), ('w',(161,1735))]:
    try:
        point = displayed_key(key)
    except Exception:
        point = None
    tap(*(point or fallback))
shot('63_native_entry_typed')
logs = adb('logcat', '-d', '-s', 'pyra-tk-parity:V').decode(errors='replace')
assert re.search(r'Entry received: qw\b',logs,re.I), logs[-1700:]
print('Typed qw with taps on the Android soft keyboard.')
