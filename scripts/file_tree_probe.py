"""Drive the Flutter file tree through Android accessibility, not launch shortcuts."""
import pathlib
import re
import shlex
import subprocess
import sys
import time
import xml.etree.ElementTree as ET


def adb(*args):
    return subprocess.check_output(['adb', *args], timeout=18)


def tree():
    adb('shell', 'uiautomator', 'dump', '/sdcard/pyra_ui.xml')
    return ET.fromstring(adb('exec-out', 'cat', '/sdcard/pyra_ui.xml'))


def exact(node, label):
    return label.casefold() in [value.strip().casefold() for field in ('text', 'content-desc')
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


def tap_edit(index):
    fields = [n for n in tree().iter('node') if n.get('class') == 'android.widget.EditText']
    if len(fields) > index:
        x1, y1, x2, y2 = map(int, re.findall(r'\d+', fields[index].get('bounds', '')))
        adb('shell', 'input', 'tap', str((x1+x2)//2), str((y1+y2)//2))
    else:
        # The replacement field is fully visible in the emulator's fixed profile.
        if index != 1:
            raise AssertionError('Text field not found')
        adb('shell', 'input', 'tap', '265', '1242')
    time.sleep(1)


def read_workspace(path):
    return adb('shell', 'run-as', 'com.sasahussein.pyra', 'cat', 'files/scripts/' + path).decode()


def enter(value, replace=False):
    if replace:
        adb('shell', 'input', 'keyevent', 'KEYCODE_MOVE_END')
        for _ in range(24):
            adb('shell', 'input', 'keyevent', 'KEYCODE_DEL')
    adb('shell', 'input', 'text', shlex.quote(value))
    time.sleep(.8)


def see(label):
    text = ' '.join((n.get('text') or '') for n in tree().iter('node'))
    assert label.casefold() in text.casefold(), f'Console never showed {label!r}'


def expect(label):
    assert any(exact(n, label) for n in tree().iter('node')), f'Missing {label!r}'


def shot(name):
    pathlib.Path('shots', f'{name}.png').write_bytes(adb('exec-out', 'screencap', '-p'))


def wait_for(path, needle, timeout=15, present=True):
    """The editor saves on a timer, so read the file until the edit lands."""
    deadline = time.time() + timeout
    text = ''
    while time.time() < deadline:
        text = read_workspace(path)
        if (needle in text) == present:
            return text
        time.sleep(.5)
    raise AssertionError(f'{needle!r} present={present} never landed; file ends {text[-160:]!r}')


if sys.argv[1:] == ['about']:
    expect('© 2026 Desha')
    expect('@Mostafa_Desha1')
    shot('44_about_pyra')
    tap('MIT License')
    shot('45_about_license')
    raise SystemExit

if sys.argv[1:] == ['imports']:
    adb('shell', 'input', 'tap', '181', '406')
    time.sleep(2)
    enter('import%s')
    expect('Python imports')
    shot('54_ranked_imports')
    enter('req')
    time.sleep(1.3)
    shot('55_import_filtered')
    tap('requests')
    time.sleep(1.3)
    assert 'import requests' in read_workspace('imports_demo.py')
    shot('56_import_completed')
    adb('shell', 'input', 'keyevent', 'KEYCODE_MOVE_END', 'KEYCODE_ENTER')
    enter('from%sjson%simport%sdu')
    expect('Exports in json')
    shot('57_export_filtered')
    tap('dumps')
    time.sleep(1.3)
    assert 'from json import dumps' in read_workspace('imports_demo.py')
    shot('58_export_completed')
    raise SystemExit

if sys.argv[1:] == ['keyboard']:
    failures = []

    def step(name, fn):
        try:
            fn()
        except Exception as exc:  # keep later cases independent of an early miss
            failures.append(f'{name}: {exc!r}')
            print(f'FAILED {name}: {exc!r}', flush=True)
            shot('keyboard_' + name)
        else:
            print(f'ok {name}', flush=True)

    def focus_blank_line():
        # Tapping opens the keyboard and moves the caret; then move to a fresh
        # blank line at the end of the file so the typed text has no neighbours.
        adb('shell', 'input', 'tap', '200', '300')
        time.sleep(2)
        adb('shell', 'input', 'keyevent', 'KEYCODE_MOVE_END')
        adb('shell', 'input', 'keyevent', 'KEYCODE_ENTER', 'KEYCODE_ENTER')
        time.sleep(1)

    def completion_local():
        focus_blank_line()
        enter('cu')
        time.sleep(1.8)
        shot('46_completion_local')
        expect('custom_greet')
        tap('custom_greet')
        wait_for('editor_keys_demo.py', 'custom_greet')
        shot('46b_completion_applied')

    def pair():
        adb('shell', 'input', 'text', shlex.quote('('))
        wait_for('editor_keys_demo.py', 'custom_greet()')
        shot('47_pair_match')

    def completion_stdlib():
        adb('shell', 'input', 'keyevent', 'KEYCODE_MOVE_END', 'KEYCODE_ENTER')
        enter('import%sjs')
        time.sleep(1.5)
        shot('48_completion_stdlib')
        tap('json')
        time.sleep(1)

    def autoindent():
        adb('shell', 'input', 'keyevent', 'KEYCODE_MOVE_END', 'KEYCODE_ENTER')
        enter('if%sTrue:')
        adb('shell', 'input', 'keyevent', 'KEYCODE_ENTER')
        enter('pass')
        # Wait for the saved file to hold the indented body, not just the if.
        deadline = time.time() + 15
        while time.time() < deadline:
            text = read_workspace('editor_keys_demo.py')
            if re.search(r'\n[ \t]+pass', text):
                break
            time.sleep(.5)
        lines = text.split('\n')
        index = next(i for i, line in enumerate(lines) if line.strip() == 'if True:')
        assert index + 1 < len(lines), text
        indent = len(lines[index]) - len(lines[index].lstrip())
        following = lines[index + 1]
        got = len(following) - len(following.lstrip())
        assert following.strip() == 'pass' and got == indent + 4, (lines[index], following)
        shot('49_indent')

    def undo_redo():
        adb('shell', 'input', 'keyevent', 'KEYCODE_BACK')  # hide the IME, keep the caret
        time.sleep(1.5)
        adb('shell', 'input', 'keycombination', '113', '54')
        wait_for('editor_keys_demo.py', 'if True:', present=False)
        shot('50_undo_typing')
        adb('shell', 'input', 'keycombination', '113', '59', '54')
        wait_for('editor_keys_demo.py', 'if True:')
        shot('51_redo_typing')

    def builtin_name():
        focus_blank_line()
        enter('pri')
        time.sleep(1.8)
        shot('47b_builtin_suggestion')
        expect('print')
        tap('print')
        wait_for('editor_keys_demo.py', 'print')
        shot('52_builtin_applied')

    def selection_menu():
        adb('shell', 'input', 'swipe', '203', '346', '203', '346', '850')
        time.sleep(2)
        shot('52_selection_menu')

    for name, fn in [('completion_local', completion_local), ('pair', pair),
                     ('completion_stdlib', completion_stdlib), ('autoindent', autoindent),
                     ('undo_redo', undo_redo), ('builtin_name', builtin_name),
                     ('selection_menu', selection_menu)]:
        step(name, fn)
    if failures:
        raise SystemExit('; '.join(failures))
    raise SystemExit

if sys.argv[1:] == ['extras']:
    failures = []

    def step(name, fn):
        try:
            fn()
        except Exception as exc:
            failures.append(f'{name}: {exc!r}')
            print(f'FAILED {name}: {exc!r}', flush=True)
            shot('extras_' + name)
        else:
            print(f'ok {name}', flush=True)

    def home(screen='files'):
        # Every case starts from a known screen, so one miss cannot cascade.
        adb('shell', 'am', 'force-stop', 'com.sasahussein.pyra')
        time.sleep(1)
        adb('shell', 'am', 'start', '-n', 'com.sasahussein.pyra/.MainActivity', '--es', 'screen', screen)
        time.sleep(13)

    def start_run():
        tap('Run')
        time.sleep(3.5)

    def pick_template(name):
        tap('New from template')
        expect('Start from a template')
        shot('80_templates_sheet')
        tap(name)
        time.sleep(1.5)
        tap('Save')
        time.sleep(2.5)

    def templates():
        home()
        pick_template('Hello world')
        wait_for('hello.py', 'Hello from Pyra')
        shot('81_template_created')
        start_run()
        see('Hello from Pyra')
        shot('82_template_run')

    def stdin_roundtrip():
        home()
        pick_template('Input and print')
        wait_for('greet.py', 'input(')
        start_run()
        see('Your name:')
        tap_edit(0)
        enter('Mostafa')
        adb('shell', 'input', 'keyevent', 'KEYCODE_ENTER')
        time.sleep(2.5)
        see('Hello, Mostafa!')
        shot('83_stdin_roundtrip')

    def stop_running():
        home()
        tap('busy.py')
        time.sleep(3)
        start_run()
        expect('running')
        shot('84_stop_before')
        tap('Stop')
        for _ in range(20):
            if not any(exact(n, 'running') for n in tree().iter('node')):
                break
            time.sleep(.5)
        assert not any(exact(n, 'running') for n in tree().iter('node')), 'run still marked running'
        shot('85_stop_after')

    def run_selection():
        home()
        tap('select_demo.py')
        time.sleep(3)
        editors = [n for n in tree().iter('node') if n.get('class') == 'android.widget.EditText']
        assert editors, 'editor field missing'
        x1, y1, x2, y2 = map(int, re.findall(r'\d+', editors[0].get('bounds', '')))
        adb('shell', 'input', 'tap', str(x1 + 30), str(y1 + 26))
        time.sleep(1)
        adb('shell', 'input', 'keycombination', '59', '123')  # SHIFT + move to line end
        time.sleep(1)
        shot('86_selection_made')
        # Tapping outside the editor would collapse the selection, and BACK does
        # not close the keyboard here, so scroll the drawer row up above the
        # keyboard instead and keep the selection alive.
        tap('Menu')
        pathlib.Path('shots', 'drawer_rows.txt').write_text('\n'.join(
            f"{(n.get('text') or '')!r} {(n.get('content-desc') or '')!r} {n.get('bounds')}"
            for n in tree().iter('node')))
        # The drawer scrolls; a tap on an off-screen row lands on whatever is
        # under the finger instead.
        # The keyboard covers the bottom of the screen, so a row below it cannot
        # be tapped. Scroll the drawer until the row sits above the keyboard.
        tapped_row = False
        for _ in range(6):
            rows = [n for n in tree().iter('node') if exact(n, 'Run selection')]
            if rows:
                x1, y1, x2, y2 = map(int, re.findall(r'\d+', rows[-1].get('bounds', '')))
                if (y1 + y2) // 2 < 1400:
                    adb('shell', 'input', 'tap', str((x1 + x2) // 2), str((y1 + y2) // 2))
                    tapped_row = True
                    break
            adb('shell', 'input', 'swipe', '360', '1350', '360', '950', '300')
            time.sleep(1)
        if not tapped_row:
            raise AssertionError('Run selection never came above the keyboard')
        time.sleep(1)
        shot('86b_after_run_selection_tap')
        time.sleep(2.5)
        # The console has a Copy all control; the editor does not. Without it
        # the source text itself would satisfy the check below.
        if not any(exact(n, 'Copy all') for n in tree().iter('node')):
            pathlib.Path('shots', 'after_run_selection.txt').write_text('\n'.join(
                f"{(n.get('text') or '')!r} {(n.get('content-desc') or '')!r} {n.get('bounds')}"
                for n in tree().iter('node')))
        expect('Copy all')
        see('alpha only')
        text = ' '.join((n.get('text') or '') for n in tree().iter('node'))
        # The source prints "beta" + " line", so the words only appear together
        # in the console when the whole file ran.
        assert 'beta line' not in text, 'ran more than the selection'
        shot('87_run_selection')

    def saved_font_size():
        saved = adb('shell', 'run-as', 'com.sasahussein.pyra', 'cat', 'files/settings.json').decode()
        match = re.search(r'"fontSize":\s*([\d.]+)', saved)
        return float(match.group(1)) if match else None

    def screen_numbers():
        adb('shell', 'uiautomator', 'dump', '/sdcard/pyra_settings.xml')
        xml = adb('exec-out', 'cat', '/sdcard/pyra_settings.xml').decode(errors='replace')
        pathlib.Path('shots', 'settings_dump.xml').write_text(xml)
        return set(re.findall(r'\b(\d{1,3})\b', xml))

    def settings_persist():
        home('settings')
        expect('Font size')
        sliders = [n for n in tree().iter('node') if n.get('class') == 'android.widget.SeekBar']
        assert sliders, 'no font size slider'
        x1, y1, x2, y2 = map(int, re.findall(r'\d+', sliders[0].get('bounds', '')))
        adb('shell', 'input', 'tap', str(x2 - 24), str((y1 + y2) // 2))
        time.sleep(2.5)
        chosen = saved_font_size()
        assert chosen is not None, 'settings.json has no fontSize'
        shot('88_settings_changed')
        home('settings')
        expect('Font size')
        after = saved_font_size()
        assert after == chosen, (chosen, after)
        numbers = screen_numbers()
        assert str(int(chosen)) in numbers, (chosen, sorted(numbers))
        shot('89_settings_persisted')

    for name, fn in [('templates', templates), ('stdin_roundtrip', stdin_roundtrip),
                     ('stop_running', stop_running), ('run_selection', run_selection),
                     ('settings_persist', settings_persist)]:
        step(name, fn)
    if failures:
        raise SystemExit('; '.join(failures))
    raise SystemExit

if sys.argv[1:] == ['undo']:
    failures = []

    def step(name, fn):
        try:
            fn()
        except Exception as exc:
            failures.append(f'{name}: {exc!r}')
            print(f'FAILED {name}: {exc!r}', flush=True)
            shot('undo_' + name)
        else:
            print(f'ok {name}', flush=True)

    def focus_end():
        adb('shell', 'input', 'tap', '200', '300')
        time.sleep(2)
        adb('shell', 'input', 'keyevent', 'KEYCODE_MOVE_END')
        time.sleep(.5)

    def new_line():
        adb('shell', 'input', 'keyevent', 'KEYCODE_ENTER')
        time.sleep(.5)

    def wait_count(path, needle, count, timeout=15):
        deadline = time.time() + timeout
        text = ''
        while time.time() < deadline:
            text = read_workspace(path)
            if text.count(needle) == count:
                return text
            time.sleep(.5)
        raise AssertionError(f'{needle!r} count {text.count(needle)} != {count}; file {text[-200:]!r}')

    def buttons_visible():
        expect('Undo')
        expect('Redo')
        shot('91_undo_buttons')

    def typing_undo():
        focus_end()
        new_line()
        enter('zzz')
        wait_for('undo_demo.py', 'zzz')
        tap('Undo')
        wait_for('undo_demo.py', 'zzz', present=False)
        shot('92_typing_undone')
        tap('Redo')
        wait_for('undo_demo.py', 'zzz')
        shot('93_typing_redone')

    def completion_undo():
        focus_end()
        new_line()
        enter('tal')
        time.sleep(1.8)
        expect('tally_rows')
        shot('94_completion_offered')
        tap('tally_rows')
        wait_count('undo_demo.py', 'tally_rows', 2)
        shot('95_completion_applied')
        tap('Undo')
        text = wait_count('undo_demo.py', 'tally_rows', 1)
        assert 'tal' in text, 'the undo took back more than the completion'
        shot('96_completion_undone_in_one_step')

    def keyboard_undo():
        focus_end()
        new_line()
        enter('qwe')
        wait_for('undo_demo.py', 'qwe')
        adb('shell', 'input', 'keyevent', 'KEYCODE_BACK')  # hide the IME, keep the caret
        time.sleep(1.5)
        adb('shell', 'input', 'keycombination', '113', '54')
        wait_for('undo_demo.py', 'qwe', present=False)
        shot('97_ctrl_z')
        adb('shell', 'input', 'keycombination', '113', '59', '54')
        wait_for('undo_demo.py', 'qwe')
        shot('98_ctrl_shift_z')

    def replace_undo():
        focus_end()
        tap('Menu')
        tap('Find and replace')
        enter('value')
        tap_edit(1)
        enter('count')
        tap('Replace all')
        time.sleep(1.5)
        text = read_workspace('undo_demo.py')
        assert 'value = 1' not in text, text
        shot('99_replace_applied')
        tap('Done')
        time.sleep(1.5)
        tap('Undo')
        wait_for('undo_demo.py', 'value = 1')
        shot('100_replace_undone')

    for name, fn in [('buttons_visible', buttons_visible), ('typing_undo', typing_undo),
                     ('completion_undo', completion_undo), ('keyboard_undo', keyboard_undo),
                     ('replace_undo', replace_undo)]:
        step(name, fn)
    if failures:
        raise SystemExit('; '.join(failures))
    raise SystemExit

if sys.argv[1:] == ['quickfix']:
    adb('shell', 'input', 'tap', '78', '2123')
    time.sleep(2)
    tap('Preview fix for line 5')
    expect('Preview fix for line 5')
    expect('Before')
    expect('After')
    shot('36_quickfix_preview')
    tap('Fix')
    time.sleep(1.2)
    assert 'greet("Mostafa")' in read_workspace('broken.py')
    shot('37_quickfix_applied')
    tap('Undo')
    time.sleep(1.2)
    assert 'greet("Mostafa"\n' in read_workspace('broken.py')
    shot('38_quickfix_undone')
    raise SystemExit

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
tap_edit(1)
enter('lesson')
tap('Replace all')
time.sleep(1.2)
assert '# lesson.py' in read_workspace('Examples/example.py')
shot('29_replace')
tap('Done')
shot('30_replaced_editor')
tap('Menu')
tap('Scripts')
tap('Examples')
tap('Actions for renamed.py')
tap('Delete')
tap('Delete')
assert not any(exact(n, 'renamed.py') for n in tree().iter('node'))
expect('example.py')
shot('32_workspace_after_delete')
tap('Actions for example.py')
tap('Save as')
shot('33_device_save_picker')
tap('Save')
expect('Workspace / Examples')
tap('Open from device')
shot('34_device_open_picker')
tap('example.py')
enter('imported.py', replace=True)
tap('Save')
expect('imported.py')
shot('35_imported_script')
