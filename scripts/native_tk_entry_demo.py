import tkinter as tk
from java import jclass

log = jclass('android.util.Log')
root = tk.Tk()
root.title('Tk Entry / phone keyboard')
root.geometry(f'{root.winfo_screenwidth()}x{root.winfo_screenheight()}+0+0')
tk.Label(root, text='Type with the phone keyboard').pack(pady=(26, 12))
value = tk.StringVar()
entry = tk.Entry(root, textvariable=value, width=22)
entry.pack(ipady=10, pady=12)
result = tk.StringVar(value='Waiting for typing')
tk.Label(root, textvariable=result).pack(pady=12)

def changed(*_):
    result.set('Entry received: ' + value.get())
    log.i('pyra-tk-parity', 'Entry received: ' + value.get())

value.trace_add('write', changed)
root.update_idletasks()
log.i('pyra-tk-parity', f'Entry geometry: {entry.winfo_rootx()} {entry.winfo_rooty()} {entry.winfo_width()} {entry.winfo_height()}')
root.after(120000, root.destroy)
root.mainloop()
