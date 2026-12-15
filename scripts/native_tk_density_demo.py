"""Show that Tk font sizes and scaling follow the phone's screen density."""
import tkinter as tk
from tkinter import font
from java import jclass

log = jclass('android.util.Log')


def evidence(name, value):
    message = f'{name}: {value}'
    log.i('pyra-tk-parity', message)
    print(message)


root = tk.Tk()
root.title('Tk density')
root.geometry(f'{root.winfo_screenwidth()}x{root.winfo_screenheight()}+0+0')
metrics = jclass('android.content.res.Resources').getSystem().getDisplayMetrics()
evidence('Android density dpi', metrics.densityDpi)
evidence('Android density scale', metrics.density)
evidence('Tk screen size', f'{root.winfo_screenwidth()}x{root.winfo_screenheight()}')
evidence('Tk pixels per inch', root.winfo_fpixels('1i'))
evidence('Tk scaling', root.tk.call('tk', 'scaling'))
for size in (9, 13, 17):
    face = font.Font(root=root, family='Helvetica', size=size)
    evidence(f'Density font {size}', f'{face.metrics("linespace")} px')
    tk.Label(root, font=face, text=f'{size} point at this density').pack(pady=6)
root.after(600, lambda: evidence('Frame ready', 'density'))
root.after(9000, root.destroy)
root.mainloop()
evidence('Density probe exit', 'returned')
