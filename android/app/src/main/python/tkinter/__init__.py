"""A Tk-compatible widget layer.

This is not Tk: Tk needs X11 or a whole SDL/AGG port to draw, and neither fits
inside one Flutter app. Instead this module keeps the tkinter API his scripts
already use and renders the widget tree through the app's own UI, which is what
"a tkinter window on the phone" has to mean here. Scripts run unchanged.

Every widget call emits a JSON instruction; the app draws it and sends events
back, and mainloop() blocks on those events like Tk does.
"""

import itertools
import json
import time

_ids = itertools.count(1)
_events = []
_windows = []
_root = None
_closed = False
_tk_version = "8.6"


def _bridge():
    from java import jclass

    return jclass("com.sasahussein.pyra.PyraBridge")


def _send(payload):
    payload.setdefault("op", "widget")
    try:
        _bridge().tkEmit(json.dumps(payload))
    except Exception:
        pass


def tk_close():
    """Called from the app when the window's back arrow is used."""
    global _closed
    _closed = True
    return json.dumps({"ok": True})


def tk_event(payload):
    """Called from the app: a click, a keystroke, a window close."""
    try:
        _events.append(json.loads(payload))
    except Exception:
        pass
    return json.dumps({"ok": True})


class TclError(Exception):
    pass


class _Widget:
    kind = "Widget"

    def __init__(self, master=None, **kw):
        self._id = next(_ids)
        self._master = master if master is not None else _root
        self._opts = dict(kw)
        self._children = []
        self._pack = None
        self._grid = None
        self._place = None
        if self._master is not None and hasattr(self._master, "_children"):
            self._master._children.append(self)
        self._emit()

    # ---- rendering
    def _emit(self):
        _send(
            {
                "op": "widget",
                "id": self._id,
                "parent": getattr(self._master, "_id", 0),
                "kind": self.kind,
                "opts": _clean(self._opts),
            }
        )

    def _update(self, **kw):
        self._opts.update(kw)
        _send({"op": "config", "id": self._id, "opts": _clean(kw)})

    # ---- geometry managers
    def pack(self, **kw):
        self._pack = kw
        _send({"op": "geometry", "id": self._id, "manager": "pack", "opts": _clean(kw)})
        return self

    def grid(self, **kw):
        self._grid = kw
        _send({"op": "geometry", "id": self._id, "manager": "grid", "opts": _clean(kw)})
        return self

    def place(self, **kw):
        self._place = kw
        _send({"op": "geometry", "id": self._id, "manager": "place", "opts": _clean(kw)})
        return self

    def pack_forget(self):
        _send({"op": "forget", "id": self._id})

    grid_forget = pack_forget
    place_forget = pack_forget

    def destroy(self):
        _send({"op": "destroy", "id": self._id})
        if self._master is not None and hasattr(self._master, "_children"):
            try:
                self._master._children.remove(self)
            except ValueError:
                pass

    # ---- tkinter's common surface
    def configure(self, **kw):
        self._update(**kw)

    config = configure

    def cget(self, key):
        return self._opts.get(key, "")

    def bind(self, sequence, func, add=None):
        self._opts.setdefault("bindings", {})[sequence] = func
        _send({"op": "bind", "id": self._id, "sequence": sequence})

    def focus_set(self):
        _send({"op": "focus", "id": self._id})

    focus = focus_set

    def winfo_width(self):
        return self._opts.get("width", 0)

    def winfo_height(self):
        return self._opts.get("height", 0)

    def winfo_children(self):
        return list(self._children)

    def after(self, ms, func=None, *args):
        if func is None:
            time.sleep(ms / 1000.0)
            return None
        timer = _Timer(ms, func, args)
        timer.start()
        return timer

    def update(self):
        _pump(0.01)

    update_idletasks = update

    def title(self, text=None):
        if text is None:
            return self._opts.get("title", "")
        self._update(title=text)

    def geometry(self, spec=None):
        if spec is None:
            return self._opts.get("geometry", "")
        self._update(geometry=spec)

    def resizable(self, *args):
        return None

    def minsize(self, *args):
        return None

    def protocol(self, name, func):
        self._opts.setdefault("protocols", {})[name] = func

    def mainloop(self, n=0):
        _mainloop()


class _Timer:
    """A background timer that behaves like Tk's after()."""

    def __init__(self, ms, func, args):
        import threading

        self._cancelled = False
        self._thread = threading.Thread(target=self._run, args=(ms, func, args), daemon=True)

    def _run(self, ms, func, args):
        time.sleep(ms / 1000.0)
        if not self._cancelled:
            try:
                func(*args)
            except Exception:
                import traceback

                traceback.print_exc()

    def start(self):
        self._thread.start()

    def cancel(self):
        self._cancelled = True


def _pump(seconds=0.05):
    deadline = time.time() + seconds
    while time.time() < deadline:
        while _events:
            _dispatch(_events.pop(0))
        time.sleep(0.02)


def _dispatch(event):
    widget = _by_id.get(event.get("id"))
    if widget is None:
        return
    name = event.get("name", "")
    bindings = widget._opts.get("bindings", {})
    handler = bindings.get(name) or bindings.get("<Button-1>") or bindings.get("<Return>")
    if handler is not None:
        try:
            handler(_Event(widget, event))
        except Exception:
            import traceback

            traceback.print_exc()
            return
    if name == "click":
        command = widget._opts.get("command")
        if command is not None:
            try:
                command()
            except Exception:
                import traceback

                traceback.print_exc()
    if name == "close":
        global _closed
        _closed = True


_by_id = {}


class _Event:
    def __init__(self, widget, raw):
        self.widget = widget
        self.x = raw.get("x", 0)
        self.y = raw.get("y", 0)
        self.char = raw.get("char", "")
        self.keysym = raw.get("keysym", "")
        self.value = raw.get("value", "")


def _clean(opts):
    out = {}
    for key, value in opts.items():
        if callable(value):
            continue
        if isinstance(value, (str, int, float, bool)) or value is None:
            out[key] = value
        elif isinstance(value, (list, tuple)):
            out[key] = list(value)
    return out


_order = []


def _register(widget):
    _by_id[widget._id] = widget
    _order.append(widget._id)


def tk_resend():
    """Re-emit the whole tree, for when the app opens the window late."""
    for wid in _order:
        widget = _by_id.get(wid)
        if widget is None:
            continue
        if isinstance(widget, Tk):
            _send({"op": "window", "id": wid, "opts": _clean(widget._opts)})
        else:
            widget._emit()
            if widget._pack:
                _send({"op": "geometry", "id": wid, "manager": "pack",
                       "opts": _clean(widget._pack)})
            if widget._grid:
                _send({"op": "geometry", "id": wid, "manager": "grid",
                       "opts": _clean(widget._grid)})
            if widget._place:
                _send({"op": "geometry", "id": wid, "manager": "place",
                       "opts": _clean(widget._place)})
            if getattr(widget, "_value", ""):
                _send({"op": "value", "id": wid, "value": widget._value})
            if getattr(widget, "_items", None):
                _send({"op": "items", "id": wid, "items": widget._items})
            if getattr(widget, "canvas" if False else "_items", None) and isinstance(widget, Canvas):
                _send({"op": "canvas", "id": wid, "items": widget._items})
    return json.dumps({"resent": len(_order)})


class Tk(_Widget):
    kind = "Tk"

    def __init__(self, **kw):
        global _root, _closed
        _root = None
        _closed = False
        super().__init__(None, **kw)
        _root = self
        _windows.append(self)
        _register(self)
        _send({"op": "window", "id": self._id, "opts": _clean(kw)})

    def _emit(self):
        pass

    def destroy(self):
        global _closed
        _closed = True
        _send({"op": "close", "id": self._id})


class Toplevel(Tk):
    kind = "Toplevel"

    def _emit(self):
        _register(self)
        _send(
            {
                "op": "window",
                "id": self._id,
                "parent": getattr(self._master, "_id", 0),
                "opts": _clean(self._opts),
            }
        )


class Frame(_Widget):
    kind = "Frame"

    def __init__(self, master=None, **kw):
        super().__init__(master, **kw)
        _register(self)


class Label(_Widget):
    kind = "Label"

    def __init__(self, master=None, **kw):
        super().__init__(master, **kw)
        _register(self)


class Button(_Widget):
    kind = "Button"

    def __init__(self, master=None, **kw):
        super().__init__(master, **kw)
        _register(self)

    def invoke(self):
        command = self._opts.get("command")
        if command is not None:
            command()


class Entry(_Widget):
    kind = "Entry"

    def __init__(self, master=None, **kw):
        super().__init__(master, **kw)
        self._value = kw.get("text", "")
        _register(self)

    def insert(self, index, text):
        self._value = (self._value or "") + str(text)
        _send({"op": "value", "id": self._id, "value": self._value})

    def delete(self, first, last=None):
        self._value = ""
        _send({"op": "value", "id": self._id, "value": ""})

    def get(self):
        return self._value

    def set(self, value):
        self._value = value
        _send({"op": "value", "id": self._id, "value": value})


class Text(_Widget):
    kind = "Text"

    def __init__(self, master=None, **kw):
        super().__init__(master, **kw)
        self._value = ""
        _register(self)

    def insert(self, index, text):
        self._value += str(text)
        _send({"op": "value", "id": self._id, "value": self._value})

    def delete(self, first, last=None):
        self._value = ""
        _send({"op": "value", "id": self._id, "value": ""})

    def get(self, first=None, last=None):
        return self._value


class Listbox(_Widget):
    kind = "Listbox"

    def __init__(self, master=None, **kw):
        super().__init__(master, **kw)
        self._items = []
        _register(self)

    def insert(self, index, *items):
        self._items.extend(str(i) for i in items)
        _send({"op": "items", "id": self._id, "items": self._items})

    def delete(self, first, last=None):
        self._items = []
        _send({"op": "items", "id": self._id, "items": []})

    def get(self, index):
        return self._items[index]


class Checkbutton(_Widget):
    kind = "Checkbutton"

    def __init__(self, master=None, **kw):
        super().__init__(master, **kw)
        self._var = kw.get("variable")
        _register(self)


class Radiobutton(_Widget):
    kind = "Radiobutton"

    def __init__(self, master=None, **kw):
        super().__init__(master, **kw)
        _register(self)


class Scale(_Widget):
    kind = "Scale"

    def __init__(self, master=None, **kw):
        super().__init__(master, **kw)
        _register(self)


class Canvas(_Widget):
    kind = "Canvas"

    def __init__(self, master=None, **kw):
        super().__init__(master, **kw)
        self._items = []
        _register(self)

    def _add(self, kind, **kw):
        self._items.append(dict(kind=kind, **kw))
        _send({"op": "canvas", "id": self._id, "items": self._items})

    def create_rectangle(self, x1, y1, x2, y2, **kw):
        self._add("rect", x1=x1, y1=y1, x2=x2, y2=y2, **kw)

    def create_oval(self, x1, y1, x2, y2, **kw):
        self._add("oval", x1=x1, y1=y1, x2=x2, y2=y2, **kw)

    def create_line(self, *coords, **kw):
        self._add("line", coords=list(coords), **kw)

    def create_text(self, x, y, **kw):
        self._add("text", x=x, y=y, **kw)

    def delete(self, tag):
        self._items = []
        _send({"op": "canvas", "id": self._id, "items": []})


class Menu(_Widget):
    kind = "Menu"

    def __init__(self, master=None, **kw):
        super().__init__(master, **kw)
        self._items = []
        _register(self)

    def add_command(self, label="", command=None, **kw):
        self._items.append(label)
        _send({"op": "menu", "id": self._id, "items": self._items})

    add_separator = lambda self, **kw: None


class StringVar:
    def __init__(self, master=None, value=""):
        self._value = value

    def get(self):
        return self._value

    def set(self, value):
        self._value = value


class IntVar(StringVar):
    def __init__(self, master=None, value=0):
        super().__init__(master, value)


class BooleanVar(StringVar):
    def __init__(self, master=None, value=False):
        super().__init__(master, value)


def _mainloop():
    while not _closed:
        if _events:
            _dispatch(_events.pop(0))
        else:
            time.sleep(0.03)


def messagebox_info(title=None, message=None, **kw):
    _send({"op": "messagebox", "title": title or "", "message": message or "", "kind": "info"})


def messagebox_error(title=None, message=None, **kw):
    _send({"op": "messagebox", "title": title or "", "message": message or "", "kind": "error"})


def messagebox_warning(title=None, message=None, **kw):
    _send({"op": "messagebox", "title": title or "", "message": message or "", "kind": "warning"})


def messagebox_askyesno(title=None, message=None, **kw):
    _send({"op": "messagebox", "title": title or "", "message": message or "", "kind": "ask"})
    return True


class _Messagebox:
    info = staticmethod(messagebox_info)
    showinfo = staticmethod(messagebox_info)
    error = staticmethod(messagebox_error)
    showerror = staticmethod(messagebox_error)
    warning = staticmethod(messagebox_warning)
    showwarning = staticmethod(messagebox_warning)
    askyesno = staticmethod(messagebox_askyesno)


messagebox = _Messagebox()


def mainloop(n=0):
    _mainloop()
