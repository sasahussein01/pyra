"""Drives Pyra's MCP endpoint over the relay with plain HTTPS.

Usage: mcp_probe.py <pairing code>
"""
import hashlib
import hmac
import json
import sys
import time
import urllib.request

code = sys.argv[1]
tag = hashlib.sha256(code.encode()).hexdigest()[:12]
cmd = "https://ntfy.sh/pyra-%s-c" % tag
res = "https://ntfy.sh/pyra-%s-r" % tag


def post(payload, signed=True):
    body = json.dumps(payload)
    if signed:
        sig = hmac.new(code.encode(), body.encode(), hashlib.sha256).hexdigest()
        data = json.dumps({"body": body, "sig": sig})
    else:
        data = body
    request = urllib.request.Request(cmd, data=data.encode())
    urllib.request.urlopen(request, timeout=20).read()
    time.sleep(2)


print("pairing code:", code)
print("topics:", tag)
post({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {}})
post({"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
post({"jsonrpc": "2.0", "id": 3, "method": "tools/call",
      "params": {"name": "file_write",
                 "arguments": {"name": "mcp_demo.py",
                               "content": "total = 6*7\nprint('answer', total)\n"}}})
post({"jsonrpc": "2.0", "id": 4, "method": "tools/call",
      "params": {"name": "run_code",
                 "arguments": {"code": "total = 6*7\nprint('answer', total)\n",
                               "name": "mcp_demo.py"}}})
BROKEN = """def greet(name):
    message = "Hello " + name
    print(message)

greet("Mostafa"
"""

FIXED = """def greet(name):
    message = "Hello " + name
    print(message)

greet("Mostafa")
"""

WARN = """import os

total = 6 * 7
print(totl)
"""

post({"jsonrpc": "2.0", "id": 7, "method": "tools/call",
      "params": {"name": "file_write",
                 "arguments": {"name": "warn.py", "content": WARN}}})

post({"jsonrpc": "2.0", "id": 5, "method": "tools/call",
      "params": {"name": "file_write",
                 "arguments": {"name": "broken.py", "content": BROKEN}}})
post({"jsonrpc": "2.0", "id": 6, "method": "tools/call",
      "params": {"name": "file_write",
                 "arguments": {"name": "fixed.py", "content": FIXED}}})

TK_DEMO = """import tkinter as tk

root = tk.Tk()
root.title("Tk on Pyra")
root.geometry("360x420")
print("tk: window created, geometry 360x420")

tk.Label(root, text="Hello from tkinter", font=("", 16, "bold")).pack(pady=10)
tk.Label(root, text="Running inside the app, no X server.").pack()

frame = tk.Frame(root)
frame.pack(pady=8)
name = tk.Entry(frame)
name.insert(0, "Mostafa")
name.pack(pady=4)
tk.Button(frame, text="Greet", command=lambda: result.config(text="Hello " + name.get())).pack()

result = tk.Label(root, text="press the button")
result.pack(pady=6)

canvas = tk.Canvas(root, width=300, height=170)
canvas.pack(pady=8)
canvas.create_rectangle(10, 10, 150, 90)
canvas.create_oval(170, 20, 280, 110)
canvas.create_line(10, 130, 280, 130)
canvas.create_text(20, 145, text="canvas", anchor="w")

tk.Button(root, text="Close", command=root.destroy).pack(pady=6)
print("tk: 9 widgets packed, entering mainloop")
root.mainloop()
print("tk: mainloop returned, window closed")
"""

post({"jsonrpc": "2.0", "id": 5, "method": "tools/call",
      "params": {"name": "file_write",
                 "arguments": {"name": "tk_demo.py", "content": TK_DEMO}}})

# unsigned probe: the app must refuse this one
urllib.request.urlopen(urllib.request.Request(
    cmd,
    data=json.dumps({"jsonrpc": "2.0", "id": 99, "method": "tools/call",
                     "params": {"name": "file_delete",
                                "arguments": {"name": "main.py"}}}).encode(),
), timeout=20).read()

time.sleep(14)
print("---- replies ----")
print(urllib.request.urlopen(res + "/json?poll=1&since=all", timeout=20).read().decode())
