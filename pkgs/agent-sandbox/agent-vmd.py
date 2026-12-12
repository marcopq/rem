# agent-vmd: host-side VM control daemon for the agent sandbox. Listens on a systemd-activated
# Unix socket (or a socket path passed as argv[1] for tests). The sandbox never runs QEMU, never
# touches /dev/kvm, and never gets direct access to qmp.sock; the host always boots the VM from
# the user's trusted repo, and the agent applies its own changes live inside the VM via SSH.
#
# Protocol (one line request, max 64 bytes):
#   start       -> streams "log: ...\n", then "ok\n" or "error: ...\n"
#   stop        -> streams "log: ...\n", then "ok\n" or "error: ...\n"
#   key         -> "ok <port>\n" + ed25519 private key bytes, or "error: ...\n"
#   screenshot  -> "ok\n" + PNG bytes, or "error: ...\n"
#   logs        -> "ok\n" + sanitized tail of run.log/serial.log, or "error: ...\n"
#
# Ownership: start writes .agent-owned inside the VM state dir; stop/key/screenshot/logs refuse
# to touch a VM that lacks .agent-owned (e.g. a user's interactive rem-vm-open session).
import fcntl
import os
import re
import socket
import socketserver
import subprocess
import sys
import tempfile
import threading

VM_PORT = os.environ.get("AGENT_VMD_VM_PORT", "2223")
SAFE_ENV_KEYS = (
    "HOME",
    "USER",
    "LOGNAME",
    "XDG_RUNTIME_DIR",
    "XDG_CACHE_HOME",
    "DBUS_SESSION_BUS_ADDRESS",
    "PATH",
    "LANG",
    "NIX_REMOTE",
)
qmp_lock = threading.Lock()


def state_dir():
    cache = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    return os.path.join(cache, "rem-vm")


def lock_path():
    return os.path.join(os.path.dirname(state_dir()), "rem-vm.lock")


def clean(text):
    return re.sub(r"[^ -~]", " ", text).strip()


def clean_env():
    return {k: os.environ[k] for k in SAFE_ENV_KEYS if k in os.environ}


def vm_pid():
    pid_file = os.path.join(state_dir(), "pid")
    try:
        raw = open(pid_file, encoding="utf-8").read().strip()
    except OSError:
        return None
    if not re.fullmatch(r"[1-9][0-9]*", raw):
        return None
    pid = int(raw)
    try:
        os.kill(pid, 0)
    except OSError:
        return None
    return pid


def is_agent_owned():
    return os.path.isfile(os.path.join(state_dir(), ".agent-owned"))


def send_line(sock, line):
    try:
        sock.sendall((line + "\n").encode("utf-8", errors="replace"))
    except OSError:
        pass


def stream_command(sock, argv):
    try:
        proc = subprocess.Popen(
            argv,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            env=clean_env(),
        )
    except OSError as e:
        send_line(sock, f"log: failed to run {argv[0]}: {clean(str(e))}")
        return 127
    assert proc.stdout is not None
    for raw in proc.stdout:
        line = clean(raw.decode("utf-8", errors="replace"))
        if line:
            send_line(sock, f"log: {line}")
    return proc.wait()


def acquire_lock():
    path = lock_path()
    os.makedirs(os.path.dirname(path), exist_ok=True)
    f = open(path, "w", encoding="utf-8")
    fcntl.flock(f.fileno(), fcntl.LOCK_EX)
    return f


def handle_start(sock):
    with acquire_lock():
        if vm_pid() is not None:
            if is_agent_owned():
                send_line(sock, "error: a VM is already running. Use rem-vm-apply or rem-vm-stop.")
            else:
                send_line(sock, "error: a user VM is already running on the host.")
            return
        rc = stream_command(sock, ["rem-vm-start"])
        if rc != 0:
            for name in ("run.log", "serial.log"):
                path = os.path.join(state_dir(), name)
                if not os.path.isfile(path):
                    continue
                try:
                    tail = open(path, encoding="utf-8", errors="replace").readlines()[-20:]
                except OSError:
                    continue
                if tail:
                    send_line(sock, f"log: --- {name} (tail) ---")
                    for line in tail:
                        cleaned = clean(line)
                        if cleaned:
                            send_line(sock, f"log: {cleaned}")
            send_line(sock, f"error: rem-vm-start failed (exit {rc})")
            return
        marker = os.path.join(state_dir(), ".agent-owned")
        fd = os.open(marker, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        os.close(fd)
        try:
            subprocess.run(
                [
                    "notify-send",
                    "--urgency=low",
                    "--app-name=Agente aislado",
                    "El agente del contenedor arrancó la VM",
                    f"SSH en 127.0.0.1:{VM_PORT}",
                ],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                env=clean_env(),
            )
        except OSError:
            pass
        send_line(sock, "ok")


def handle_stop(sock):
    with acquire_lock():
        if vm_pid() is not None and not is_agent_owned():
            send_line(sock, "error: running VM was not started by the sandbox.")
            return
        rc = stream_command(sock, ["rem-vm-stop"])
        if rc != 0:
            send_line(sock, f"error: rem-vm-stop failed (exit {rc})")
            return
        send_line(sock, "ok")


def handle_key(sock):
    if vm_pid() is None:
        send_line(sock, "error: no VM is running. Start one with rem-vm-start.")
        return
    if not is_agent_owned():
        send_line(sock, "error: running VM was not started by the sandbox.")
        return
    key_file = os.path.join(state_dir(), "key")
    try:
        key_bytes = open(key_file, "rb").read()
    except OSError:
        send_line(sock, "error: missing VM SSH key.")
        return
    if not key_bytes:
        send_line(sock, "error: empty VM SSH key.")
        return
    sock.sendall(f"ok {VM_PORT}\n".encode("utf-8") + key_bytes)


def handle_screenshot(sock):
    if vm_pid() is None:
        send_line(sock, "error: no VM is running. Start one with rem-vm-start.")
        return
    if not is_agent_owned():
        send_line(sock, "error: running VM was not started by the sandbox.")
        return
    with qmp_lock:
        with tempfile.TemporaryDirectory(prefix="agent-vmd-shot-") as tmpdir:
            out_path = os.path.join(tmpdir, "shot.png")
            res = subprocess.run(
                ["rem-vm-screenshot", out_path],
                stdin=subprocess.DEVNULL,
                capture_output=True,
                env=clean_env(),
            )
            if res.returncode != 0 or not os.path.isfile(out_path):
                err = clean((res.stderr or res.stdout).decode("utf-8", errors="replace")[:200])
                send_line(sock, f"error: {err or 'rem-vm-screenshot failed'}")
                return
            data = open(out_path, "rb").read()
    if not data:
        send_line(sock, "error: empty screenshot.")
        return
    sock.sendall(b"ok\n" + data)


def handle_logs(sock):
    if not is_agent_owned():
        send_line(sock, "error: no sandbox-owned VM logs available.")
        return
    chunks = []
    for name in ("run.log", "serial.log"):
        path = os.path.join(state_dir(), name)
        if not os.path.isfile(path):
            continue
        try:
            lines = open(path, encoding="utf-8", errors="replace").readlines()[-80:]
        except OSError:
            continue
        chunks.append(f"=== {name} ===")
        chunks.extend(clean(line) for line in lines)
    body = ("\n".join(chunks) + "\n").encode("utf-8")
    sock.sendall(b"ok\n" + body)


class Handler(socketserver.BaseRequestHandler):
    def handle(self):
        self.request.settimeout(5.0)
        try:
            cmd = self.request.recv(64).decode("utf-8", errors="replace").strip()
        except OSError:
            return
        self.request.settimeout(None)
        if cmd == "start":
            handle_start(self.request)
        elif cmd == "stop":
            handle_stop(self.request)
        elif cmd == "key":
            handle_key(self.request)
        elif cmd == "screenshot":
            handle_screenshot(self.request)
        elif cmd == "logs":
            handle_logs(self.request)
        else:
            send_line(self.request, "error: unknown command")


class SystemdUnixStreamServer(socketserver.ThreadingUnixStreamServer):
    daemon_threads = True

    def __init__(self, fd, handler_cls):
        self.server_address = ""
        self.RequestHandlerClass = handler_cls
        socketserver.BaseServer.__init__(self, "", handler_cls)
        self.socket = socket.fromfd(fd, socket.AF_UNIX, socket.SOCK_STREAM)
        os.close(fd)


class PathUnixStreamServer(socketserver.ThreadingUnixStreamServer):
    daemon_threads = True


def main():
    if len(sys.argv) == 2:
        sock_path = sys.argv[1]
        if os.path.exists(sock_path):
            os.unlink(sock_path)
        PathUnixStreamServer(sock_path, Handler).serve_forever()
    elif len(sys.argv) == 1:
        if int(os.environ.get("LISTEN_FDS", "0")) < 1:
            sys.stderr.write("Usage: agent-vmd <socket> (or run via systemd socket activation)\n")
            sys.exit(2)
        SystemdUnixStreamServer(3, Handler).serve_forever()
    else:
        sys.stderr.write("Usage: agent-vmd [socket]\n")
        sys.exit(2)


if __name__ == "__main__":
    main()
