# agent-screenshotd: screenshots for the agent sandbox, taken on the host. The sandbox's Wayland
# has no screen capture, and the screenshot portal saves into the host's runtime dir, next to
# Hyprland's sockets. A request names the whole screen ("all") or one monitor; the PNG goes to the
# agent's ~/tmp and a notification tells the user. grim and notify-send come from agent-sandbox's
# PATH.
# Usage: agent-screenshotd <socket> <dir>
import re
import socketserver
import subprocess
import sys
import time

path, directory = sys.argv[1], sys.argv[2]
MONITOR = re.compile(rb"[A-Za-z0-9-]{1,32}")


class Handler(socketserver.BaseRequestHandler):
    def handle(self):
        target = self.request.recv(64).strip()
        if target != b"all" and not MONITOR.fullmatch(target):
            self.request.sendall(b"error: name a monitor or 'all'")
            return
        name = time.strftime("captura-%Y%m%d-%H%M%S.png")
        output = [] if target == b"all" else ["-o", target.decode()]
        grim = subprocess.run(
            ["grim", *output, f"{directory}/{name}"],
            capture_output=True,
        )
        if grim.returncode != 0:
            self.request.sendall(b"error: " + grim.stderr[:200])
            return
        subprocess.run([
            "notify-send", "--urgency=low",
            "--app-name=Agente aislado",
            "El agente del contenedor hizo una captura", name,
        ])
        self.request.sendall(f"~/tmp/{name}".encode())


socketserver.UnixStreamServer(path, Handler).serve_forever()
