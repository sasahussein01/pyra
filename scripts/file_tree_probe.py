"""Drive the Flutter file tree through Android accessibility, not launch shortcuts."""
import pathlib
import re
import subprocess
import time
import xml.etree.ElementTree as ET


def adb(*args):
    return subprocess.check_output(['adb', *args], timeout=18)


def tree():
    adb('shell', 'uiautomator', 'dump', '/sdcard/pyra_ui.xml')
    return ET.fromstring(adb('exec-out', 'cat', '/sdcard/pyra_ui.xml'))


def exact(node, label):
    return label in [value.strip() for field in ('text', 'content-desc')
                     for value in node.get(field, '').splitlines()]


def tap(label):
    for retry in range(4):
        root = tree()
        candidates = [n for n in root.iter('node') if exact(n, label)]
        if candidates:
            x1, y1, x2, y2 = map(int, re.findall(r'\d+', candidates[-1].get('bounds', '')))
            adb('shell', 'input', 'tap', str((x1+x2)//2), str((y1+y2)//2))
            time.sleep(1)
            return
        time.sleep(1)
    raise AssertionError(f'No UI element named {label!r}')


def enter(value, replace=False):
    if replace:
        adb('shell', 'input', 'keyevent', 'KEYCODE_MOVE_END')
        for _ in range(24):
            adb('shell', 'input', 'keyevent', 'KEYCODE_DEL')
    adb('shell', 'input', 'text', value)
    time.sleep(.8)


def expect(label):
    assert any(exact(n, label) for n in tree().iter('node')), f'Missing {label!r}'


def shot(name):
    pathlib.Path('shots', f'{name}.png').write_bytes(adb('exec-out', 'screencap', '-p'))


tap('New folder')
enter('Examples')
tap('Save')
expect('Examples')
shot('25_workspace_folder')
tap('Examples')
tap('New script')
enter('example.py', replace=True)
tap('Save')
expect('example.py')
tap('Actions for example.py')
tap('Duplicate')
tap('Save')
expect('copy_example.py')
tap('Actions for copy_example.py')
tap('Rename')
enter('renamed.py', replace=True)
tap('Save')
expect('renamed.py')
shot('26_workspace_two_files')
tap('renamed.py')
expect('example.py')
expect('renamed.py')
shot('27_editor_tabs')
tap('example.py')
expect('Examples/example.py')
shot('28_tab_switch')
tap('Menu')
tap('Find and replace')
enter('example')
tap('Replace with')
enter('lesson')
tap('Replace all')
expect('Replaced 1 match.')
shot('29_replace')
tap('Done')
shot('30_replaced_editor')
