# agent-screenshotd: screenshots for the agent sandbox, taken on the host. The sandbox's Wayland
# has no screen capture, and the screenshot portal saves into the host's runtime dir, next to
# Hyprland's sockets. A request names the whole screen ("all") or one monitor. The reply is one
# status line, "ok <file name>" or "error: <reason>", and after "ok" the PNG itself: `screenshot`
# saves it inside the sandbox, so the host never writes into a directory the agent controls.
# A notification tells the user. grim and notify-send come from agent-sandbox's PATH.
# Usage: agent-screenshotd <socket>
import re
import socketserver
import subprocess
import sys
import time

path = sys.argv[1]
MONITOR = re.compile(rb"[A-Za-z0-9-]{1,32}")


def clean(text):
    return re.sub(rb"[^ -~]", b" ", text)


class Handler(socketserver.BaseRequestHandler):
    def handle(self):
        target = self.request.recv(64).strip()
        if target != b"all" and not MONITOR.fullmatch(target):
            self.request.sendall(b"error: name a monitor or 'all'\n")
            return
        name = time.strftime("captura-%Y%m%d-%H%M%S.png")
        output = [] if target == b"all" else ["-o", target.decode()]
        grim = subprocess.run(["grim", *output, "-"], capture_output=True)
        if grim.returncode != 0 or not grim.stdout:
            self.request.sendall(b"error: " + clean(grim.stderr[:200]) + b"\n")
            return
        subprocess.run([
            "notify-send", "--urgency=low",
            "--app-name=Agente aislado",
            "El agente del contenedor hizo una captura", name,
        ])
        self.request.sendall(f"ok {name}\n".encode() + grim.stdout)


socketserver.UnixStreamServer(path, Handler).serve_forever()
