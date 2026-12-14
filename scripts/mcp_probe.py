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
