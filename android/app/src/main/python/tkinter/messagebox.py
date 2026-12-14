"""messagebox as a module, so `from tkinter import messagebox` and
`import tkinter.messagebox` both work."""

from . import (  # noqa: F401
    messagebox_askyesno as askyesno,
    messagebox_error as error,
    messagebox_info as info,
    messagebox_warning as warning,
)

showinfo = info
showerror = error
showwarning = warning
askquestion = askyesno
