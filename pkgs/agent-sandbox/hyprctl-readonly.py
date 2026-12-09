# hyprctl-readonly: read-only hyprctl for the agent sandbox, run on the host. Listens on its own
# socket and passes a request to Hyprland's only if it is one of the allowed queries. Anything
# else (dispatch, keyword, reload, batches) never reaches Hyprland: dispatch can run any program
# outside the sandbox.
# Usage: hyprctl-readonly <hyprland socket> <socket to create> <query>...
# A query is a hyprctl command without arguments (e.g. clients); "getoption" allows
# `getoption <option>`.
import re
import socket
import socketserver
import sys

real, path, queries = sys.argv[1], sys.argv[2], sys.argv[3:]

# hyprctl sends one request per connection: "<flags>/<command> [arg]",
# e.g. "j/clients" or "/getoption misc:vrr". Only the j (JSON) flag.
plain = [re.escape(q) for q in queries if q != "getoption"]
alternatives = list(plain)
if "getoption" in queries:
    alternatives.append(r"getoption [A-Za-z0-9:._-]{1,100}")
ALLOWED = re.compile(
    rb"j?/(?:" + "|".join(alternatives).encode() + rb")"
) if alternatives else None


class Handler(socketserver.BaseRequestHandler):
    def handle(self):
        request = self.request.recv(8192)
        if ALLOWED is None or not ALLOWED.fullmatch(request):
            self.request.sendall(b"agent-sandbox: hyprctl is read-only here")
            return
        with socket.socket(socket.AF_UNIX) as hyprland:
            hyprland.connect(real)
            hyprland.sendall(request)
            while chunk := hyprland.recv(65536):
                self.request.sendall(chunk)


socketserver.ThreadingUnixStreamServer(path, Handler).serve_forever()
