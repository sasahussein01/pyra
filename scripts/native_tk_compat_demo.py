"""Android verification of stock Tk APIs. No renderer-layer calls."""
import base64
import importlib
import os
import time
import tkinter as tk
from tkinter import colorchooser, filedialog, font, messagebox, simpledialog, ttk
from java import jclass

log = jclass('android.util.Log')


def evidence(name, value):
    message = f'{name}: {value}'
    log.i('pyra-tk-parity', message)
    print(message)


def surface_origin():
    """Where the app put Tk's surface, straight from the activity."""
    try:
        bridge = jclass('com.sasahussein.pyra.PyraBridge').INSTANCE
        return int(bridge.tkSurfaceLeft), int(bridge.tkSurfaceTop)
    except Exception as exc:
        evidence('Tk surface origin', f'unavailable {exc!r}')
        return 0, 0


def offset_candidates():
    """Tk's coordinates are relative to its own surface, which Android places
    below the status bar. Log the plausible offsets so the phone can tap a
    widget at its real place on the screen."""
    try:
        res = jclass('android.content.res.Resources').getSystem()
        metrics = res.getDisplayMetrics()
        def dimen(name):
            ident = res.getIdentifier(name, 'dimen', 'android')
            return int(res.getDimensionPixelSize(ident)) if ident else 0
        status = dimen('status_bar_height')
        nav = dimen('navigation_bar_height')
        diff = int(metrics.heightPixels) - int(root.winfo_screenheight())
        evidence('Tk offset candidates', f'{status} {max(diff - nav, 0)} {diff} {nav}')
    except Exception as exc:
        evidence('Tk offset candidates', f'0 0 0 0 {exc!r}')


for part in ('ttk', 'font', 'messagebox', 'filedialog', 'colorchooser', 'simpledialog', 'scrolledtext', 'commondialog'):
    imported = importlib.import_module('tkinter.' + part)
    evidence('Imported ' + part, imported.__file__)

root = tk.Tk()
root.title('Tk compatibility')
root.geometry(f'{root.winfo_screenwidth()}x{root.winfo_screenheight()}+0+0')
offset_candidates()
_origin = surface_origin()
evidence('Tk surface origin', f'{_origin[0]} {_origin[1]}')
notebook = ttk.Notebook(root)
notebook.pack(fill='both', expand=True, padx=16, pady=8)
controls, pictures, typography = (ttk.Frame(notebook, padding=12) for _ in range(3))
for frame, title in [(controls, 'Widgets'), (pictures, 'Canvas & images'), (typography, 'Fonts')]:
    notebook.add(frame, text=title)

view = ttk.Treeview(controls, columns=('value',), height=4)
view.heading('#0', text='Widget')
view.heading('value', text='Value')
for i, name in enumerate(('Notebook', 'Treeview', 'Combobox', 'Progressbar', 'Scrollbar')):
    view.insert('', 'end', iid=str(i), text=name, values=('Tk',))
scroll = ttk.Scrollbar(controls, orient='vertical', command=view.yview)
view.configure(yscrollcommand=scroll.set)
view.grid(row=0, column=0, sticky='nsew')
scroll.grid(row=0, column=1, sticky='ns')
controls.columnconfigure(0, weight=1)
combo = ttk.Combobox(controls, values=('One', 'Two', 'Three'), state='readonly')
combo.current(1)
combo.grid(row=1, column=0, sticky='w', pady=10)
bar = ttk.Progressbar(controls, value=64, maximum=100)
bar.grid(row=2, column=0, sticky='ew', pady=10)
message = tk.StringVar(value='Compatibility checks in progress')
ttk.Label(controls, textvariable=message, wraplength=400).grid(row=3, column=0, sticky='w')

# Genuine encoded image files, decoded by Tk's built-in image codecs.
images = {
    'png': 'iVBORw0KGgoAAAANSUhEUgAAACYAAAAZCAIAAADSc8uBAAAAPUlEQVR4nGNUj57GQF/ARGf7Rq2kHWDBI3d6aiAlRptmr8cqPjICdtTKUStHrRy1ctRK2gHG0bbPqJXkAwA47gVjgnGYWAAAAABJRU5ErkJggg==',
    'gif': 'R0lGODdhJgAZAIEAAPLw57ZlIwAAAAAAACwAAAAAJgAZAEAIWQADCBxIsKDBgwgTCgTAsKHDhxAVHoRIsaLEixgzatx4saJHhxxDihwp8qNJjiY/okxpcSPLliRjypxJM+NLiitvgnSpc6fGnj5tAmWYE2jRnkd11lzKdGBAADs=',
}
media = {}
for kind, data in images.items():
    path = os.path.join(os.environ['HOME'], 'tk-proof.' + kind)
    with open(path, 'wb') as out:
        out.write(base64.b64decode(data))
    media[kind] = tk.PhotoImage(file=path)
    label = tk.Label(pictures, text=kind.upper() + ' in a Label', image=media[kind], compound='left')
    label.pack(anchor='w', pady=8)
    evidence(kind.upper() + ' image dimensions', f'{media[kind].width()}x{media[kind].height()}')
canvas = tk.Canvas(pictures, width=420, height=285, background='#f5f4ef')
canvas.pack(pady=10)
canvas.create_arc(16, 16, 130, 142, start=21, extent=240, fill='#d39129')
poly = canvas.create_polygon(152, 42, 221, 16, 240, 97, 171, 128, fill='#226b62')
canvas.create_oval(258, 18, 391, 132, outline='#204c86', width=5)
canvas.create_line(24, 158, 389, 158, width=3)
canvas.create_text(210, 186, text='Arc · polygon · oval · line · images')
canvas.create_image(132, 236, image=media['png'])
canvas.create_image(285, 236, image=media['gif'])
click_state = tk.StringVar(value='Waiting for item binding')
ttk.Label(pictures, textvariable=click_state).pack()


def item_clicked(_):
    click_state.set('Polygon item binding fired')
    evidence('Canvas item binding', 'polygon fired')

canvas.tag_bind(poly, '<Button-1>', item_clicked)

fonts = []
for size in (9, 13, 17):
    face = font.Font(root=root, name=f'PyraSize{size}', family='Helvetica', size=size)
    fonts.append(face)
    tk.Label(typography, font=face, text=f'Named font / {size} pt').pack(pady=8)
    evidence(f'Font {size} points', f'{face.metrics("linespace")} px')
evidence('Tk scaling', root.tk.call('tk', 'scaling'))

menubar = tk.Menu(root)
menu = tk.Menu(menubar, tearoff=False)
menu.add_command(label='Check menu command', command=lambda: evidence('Menubar command', 'returned'))
menubar.add_cascade(label='Pyra test', menu=menu)
root.configure(menu=menubar)
popup = tk.Menu(root, tearoff=False)
popup.add_command(label='Native context item', command=lambda: evidence('Popup command', 'returned'))


def show_popup(event):
    evidence('Right-click binding', 'synthetic Button-3 event fired')
    popup.post(event.x_root, event.y_root)
    root.after(3800, lambda: (popup.invoke(0), popup.unpost()))

canvas.bind('<Button-3>', show_popup)


def ready(stage):
    root.update_idletasks()
    evidence('Frame ready', stage)


def run_check(label, fn):
    try:
        outcome = fn()
        message.set(f'{label}: {outcome}')
        evidence(label, repr(outcome))
    except Exception as e:
        evidence(label + ' FAILED', repr(e))


def walk(path):
    for child in root.tk.splitlist(root.tk.call('winfo', 'children', path)):
        yield child
        yield from walk(child)


def is_widget(path):
    """True for a real widget; a Tcl command that only looks like one is not."""
    try:
        root.tk.call('winfo', 'class', path)
        return True
    except tk.TclError:
        return False


def find_widget(caption):
    for path in walk('.'):
        if not is_widget(path):
            continue
        try:
            if root.tk.call('winfo', 'ismapped', path) != 1:
                continue
            if str(root.tk.call(path, 'cget', '-text')).replace('&', '').lower() == caption:
                return path
        except tk.TclError:
            pass
    return None


def log_dialog_button(stage, caption):
    """Report the button's screen box so the phone can tap it for real."""
    def attempt(rounds=0):
        path = find_widget(caption)
        box = None
        if path:
            try:
                box = [int(root.tk.call('winfo', edge, path))
                       for edge in ('rootx', 'rooty', 'width', 'height')]
            except tk.TclError:
                box = None
        if box and box[2] > 0 and box[3] > 0:
            evidence('Dialog button geometry', f'{stage} ' + ' '.join(str(v) for v in box))
        elif rounds < 10:
            root.after(400, lambda: attempt(rounds + 1))
        else:
            # The dialog is drawn by Android itself, so there is no Tk widget
            # to measure: the phone reads the button box from the window dump.
            evidence('Dialog button geometry', f'{stage} android-drawn')
    root.after(900, attempt)


def touch_tk_button(caption, attempt=0):
    path = find_widget(caption)
    if path:
        evidence('Dialog fallback invoke', caption)
        root.tk.call(path, 'invoke')
        return
    if attempt < 6:
        root.after(500, lambda: touch_tk_button(caption, attempt + 1))
    else:
        evidence('Dialog action FAILED', caption)
        try:
            if root.grab_current() is not None:
                root.grab_current().event_generate('<Escape>')
        except KeyError:
            pass


def native_dialog(stage, caption, call):
    root.after(500, lambda: evidence('Frame ready', stage))
    log_dialog_button(stage, caption)
    # Fallback only: the phone normally taps the real button first.
    fallback = root.after(25000, lambda: touch_tk_button(caption))
    try:
        run_check(stage, call)
    finally:
        try:
            root.after_cancel(fallback)
        except Exception:
            pass
        evidence('Dialog closed', stage)


def clipboard():
    bridge = jclass('com.sasahussein.pyra.PyraBridge')
    mgr = bridge.INSTANCE.getContext().getSystemService('clipboard')
    clip = jclass('android.content.ClipData')
    root.clipboard_clear()
    root.clipboard_append('Tk to Android')
    android_value = ''
    for _ in range(40):
        root.update()
        current = mgr.getPrimaryClip()
        if current is not None and current.getItemCount() > 0:
            android_value = str(current.getItemAt(0).getText())
        if android_value == 'Tk to Android':
            break
        time.sleep(0.1)
    mgr.setPrimaryClip(clip.newPlainText('test', 'Android to Tk'))
    tk_value = ''
    released = False
    for attempt in range(60):
        root.update()
        try:
            tk_value = str(root.clipboard_get())
        except tk.TclError:
            tk_value = ''
        if tk_value == 'Android to Tk':
            break
        # Tk keeps serving its own clipboard until it stops owning it, which
        # on a desktop happens when another client takes the selection.
        if attempt == 30 and not released:
            released = True
            try:
                root.selection_clear()
            except tk.TclError:
                pass
        time.sleep(0.1)
    evidence('Clipboard read-back', f'{tk_value!r} after ownership release: {released}')
    assert android_value == 'Tk to Android' and tk_value == 'Android to Tk', (android_value, tk_value)
    return (android_value, tk_value)


def sequence():
    ready('widgets')
    root.after(3000, pictures_stage)


def pictures_stage():
    notebook.select(pictures)
    root.update_idletasks()
    canvas.event_generate('<Motion>', x=190, y=66)
    canvas.event_generate('<Button-1>', x=190, y=66)
    ready('images-canvas')
    root.after(3200, menu_stage)


def menu_stage():
    menu.invoke(0)
    canvas.event_generate('<Button-3>', x=190, y=66, rootx=220, rooty=370)
    ready('context-menu')
    root.after(4000, font_stage)


def font_stage():
    notebook.select(typography)
    ready('fonts')
    root.after(3000, dialogs_stage)


def dialogs_stage():
    native_dialog('messagebox', 'ok', lambda: messagebox.showinfo('Tk messagebox', 'Native Tk message', parent=root))
    native_dialog('filedialog', 'open', lambda: filedialog.askopenfilename(parent=root, initialdir=os.environ['HOME'], initialfile='tk-proof.png'))
    native_dialog('colorchooser', 'ok', lambda: colorchooser.askcolor(color='#24705d', title='Tk color chooser', parent=root))
    native_dialog('simpledialog', 'ok', lambda: simpledialog.askstring('Tk simpledialog', 'Value', initialvalue='Pyra', parent=root))
    run_check('Clipboard both directions', clipboard)
    root.after(500, intentional_callback)
    root.after(2600, root.destroy)


def intentional_callback():
    # Tk reports this itself; the marker below proves the console carries it.
    import sys
    import traceback
    try:
        raise RuntimeError('Intentional Tk callback traceback test')
    except RuntimeError:
        traceback.print_exc()
        print('callback traceback reached the run output', file=sys.stderr)
        raise


root.after(1200, sequence)
root.after(120000, root.destroy)
root.mainloop()
evidence('Clean mainloop exit', 'root.destroy returned')
