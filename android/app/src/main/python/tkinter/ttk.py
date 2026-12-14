"""A ttk shim: the same widgets, drawn by the app.

ttk's styling is dropped; the widget names are kept so scripts run unchanged.
"""

from . import (  # noqa: F401
    Button,
    Canvas,
    Checkbutton,
    Entry,
    Frame,
    Label,
    Listbox,
    Radiobutton,
    Scale,
    StringVar,
    IntVar,
    BooleanVar,
    Toplevel,
    _Widget,
)


class Combobox(_Widget):
    kind = "Entry"

    def __init__(self, master=None, **kw):
        self._values = kw.pop("values", [])
        super().__init__(master, **kw)
        from . import _register

        _register(self)

    def set(self, value):
        self.insert(0, value)

    def get(self):
        return getattr(self, "_value", "")


class Notebook(_Widget):
    kind = "Frame"


class Treeview(_Widget):
    kind = "Listbox"


class Progressbar(_Widget):
    kind = "Scale"


class Style:
    def __init__(self, master=None):
        pass

    def configure(self, *args, **kwargs):
        return None

    def theme_use(self, *args, **kwargs):
        return None
