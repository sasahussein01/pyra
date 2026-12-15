import tkinter as tk
from tkinter import font, ttk


class Drawing(ttk.Frame):
    def __init__(self, master):
        super().__init__(master, padding=20)
        proof_font = font.Font(root=master, name='EditorProof', family='Helvetica', size=14, weight='bold')
        self.proof_font = proof_font
        tk.Label(self, text='Tk from the editor', font=proof_font).pack(pady=10)
        self.result = tk.StringVar(value='Waiting for canvas binding')
        ttk.Label(self, textvariable=self.result).pack(pady=8)
        self.canvas = tk.Canvas(self, width=320, height=180, background='#f5f4ef')
        self.canvas.pack(pady=8)
        self.canvas.create_arc(15, 16, 140, 135, start=20, extent=225, fill='#d19b48')
        self.shape = self.canvas.create_polygon(162, 55, 231, 18, 290, 80, 221, 129, fill='#29716a')
        self.photo = tk.PhotoImage(width=30, height=20)
        self.photo.put('#27598a', to=(0, 0, 30, 20))
        self.canvas.create_image(155, 154, image=self.photo)
        self.canvas.bind('<Button-1>', self.tap_canvas)
        ttk.Button(self, text='Close', command=master.destroy).pack(pady=10)
        self.after(100, self.animate, 0)
        self.after(1200, lambda: self.canvas.event_generate('<Button-1>', x=130, y=75))

    def tap_canvas(self, event):
        self.result.set('Canvas binding fired')
        print('Canvas binding fired')

    def animate(self, frame):
        if frame == 16:
            print('after() animation: 16 frames')
            return
        self.canvas.move(self.shape, 0, 1 if frame < 8 else -1)
        self.after(100, self.animate, frame + 1)


root = tk.Tk()
root.title('Native Tk from Run')
root.geometry(f'{root.winfo_screenwidth()}x{root.winfo_screenheight()}+0+0')
Drawing(root).pack(fill='both', expand=True)
print('tkinter loaded from', tk.__file__)
root.after(60000, root.destroy)
root.mainloop()
print('Native mainloop returned')
