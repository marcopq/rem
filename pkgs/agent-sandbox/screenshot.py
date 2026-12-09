# screenshot: inside the agent sandbox, ask the host for a screenshot (agent-screenshotd), save
# it in ~/tmp and print its path. Screenshots older than a day are deleted first.
# Usage: screenshot [all|<monitor>]
import os
import re
import socket
import sys
import tempfile
import time

target = sys.argv[1] if len(sys.argv) > 1 else "all"
with socket.socket(socket.AF_UNIX) as s:
    s.connect(os.environ["XDG_RUNTIME_DIR"] + "/screenshot.sock")
    s.sendall(target.encode())
    reply = s.makefile("rb")
    status = reply.readline().decode(errors="replace").strip()
    data = reply.read() if status.startswith("ok ") else b""

name = status[3:]
if not re.fullmatch(r"captura-\d{8}-\d{6}\.png", name) or not data:
    print(status if status.startswith("error") else "error: bad reply from the host")
    sys.exit(1)

directory = os.path.expanduser("~/tmp")
os.makedirs(directory, exist_ok=True)
for old in os.listdir(directory):
    file = os.path.join(directory, old)
    if re.fullmatch(r"captura-.*\.png", old) and os.path.isfile(file) and \
            time.time() - os.path.getmtime(file) > 86400:
        os.remove(file)
# A new file renamed over the name: whatever was there (even a symlink) is replaced, not followed.
fd, tmp = tempfile.mkstemp(dir=directory, suffix=".tmp")
with os.fdopen(fd, "wb") as f:
    f.write(data)
os.chmod(tmp, 0o644)
os.replace(tmp, os.path.join(directory, name))
print(f"~/tmp/{name}")
