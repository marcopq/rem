# screenshot: inside the agent sandbox, ask the host for a screenshot (agent-screenshotd) and
# print where it was saved.
# Usage: screenshot [all|<monitor>]
import os
import socket
import sys

target = sys.argv[1] if len(sys.argv) > 1 else "all"
with socket.socket(socket.AF_UNIX) as s:
    s.connect(os.environ["XDG_RUNTIME_DIR"] + "/screenshot.sock")
    s.sendall(target.encode())
    reply = s.recv(4096).decode()
print(reply)
sys.exit(1 if reply.startswith("error") else 0)
