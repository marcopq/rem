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
import contextlib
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
MAX_CONCURRENT_CLIENTS = 16
TAIL_MAX_BYTES = 65536
MAX_LINE_CHARS = 500
qmp_lock = threading.Lock()
client_sem = threading.BoundedSemaphore(MAX_CONCURRENT_CLIENTS)


def state_dir():
    cache = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    return os.path.join(cache, "rem-vm")


def lock_path():
    return os.path.join(os.path.dirname(state_dir()), "rem-vm.lock")


def dir_identity(path):
    try:
        st = os.stat(path)
        return (st.st_dev, st.st_ino)
    except OSError:
        return None


def clean(text):
    return re.sub(r"[^ -~]", " ", text[:MAX_LINE_CHARS]).strip()


def clean_env():
    return {k: os.environ[k] for k in SAFE_ENV_KEYS if k in os.environ}


def vm_pid():
    pid_file = os.path.join(state_dir(), "pid")
    try:
        with open(pid_file, encoding="utf-8") as f:
            raw = f.read().strip()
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


def vm_unit_active():
    try:
        res = subprocess.run(
            ["systemctl", "--user", "is-active", "--quiet", "rem-vm.service"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            env=clean_env(),
            timeout=5,
        )
        return res.returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def vm_running():
    return vm_pid() is not None or vm_unit_active()


def is_agent_owned():
    return os.path.isfile(os.path.join(state_dir(), ".agent-owned"))


def send_bytes(sock, data):
    try:
        sock.sendall(data)
        return True
    except OSError:
        return False


def send_line(sock, line):
    return send_bytes(sock, (line + "\n").encode("utf-8", errors="replace"))


def read_tail(path, max_lines):
    try:
        with open(path, "rb") as f:
            f.seek(0, os.SEEK_END)
            size = f.tell()
            f.seek(max(0, size - TAIL_MAX_BYTES))
            chunk = f.read(TAIL_MAX_BYTES)
    except OSError:
        return []
    lines = chunk.decode("utf-8", errors="replace").splitlines()
    return [clean(line) for line in lines[-max_lines:] if clean(line)]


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
    # Stop writing if the client disconnects or stalls, but keep draining stdout so the child
    # finishes cleanly and releases any host state.
    client_alive = True
    for raw in proc.stdout:
        if not client_alive:
            continue
        line = clean(raw.decode("utf-8", errors="replace"))
        if line:
            client_alive = send_line(sock, f"log: {line}")
    return proc.wait()


@contextlib.contextmanager
def acquire_lock(shared=False):
    path = lock_path()
    os.makedirs(os.path.dirname(path), exist_ok=True)
    f = open(path, "a", encoding="utf-8")
    try:
        fcntl.flock(f.fileno(), fcntl.LOCK_SH if shared else fcntl.LOCK_EX)
        yield f
    finally:
        f.close()


def handle_start(sock):
    with acquire_lock():
        if vm_running():
            if is_agent_owned():
                send_line(sock, "error: a VM is already running. Use rem-vm-apply or rem-vm-stop.")
            else:
                send_line(sock, "error: a user VM is already running on the host.")
            return
        before_id = dir_identity(state_dir())
        rc = stream_command(sock, ["rem-vm-start"])
        if rc != 0:
            recreated = dir_identity(state_dir()) not in (None, before_id)
            if recreated:
                for name in ("run.log", "serial.log"):
                    tail = read_tail(os.path.join(state_dir(), name), 20)
                    if tail:
                        send_line(sock, f"log: --- {name} (tail) ---")
                        for line in tail:
                            if not send_line(sock, f"log: {line}"):
                                break
                if vm_running():
                    send_line(sock, "log: >>> Cleaning up failed VM start...")
                    stream_command(sock, ["rem-vm-stop"])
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
                timeout=5,
            )
        except (OSError, subprocess.TimeoutExpired):
            pass
        send_line(sock, "ok")


def handle_stop(sock):
    with acquire_lock():
        if not is_agent_owned():
            if vm_running():
                send_line(sock, "error: running VM was not started by the sandbox.")
            else:
                send_line(sock, "log: >>> No VM is running.")
                send_line(sock, "ok")
            return
        rc = stream_command(sock, ["rem-vm-stop"])
        if rc != 0:
            send_line(sock, f"error: rem-vm-stop failed (exit {rc})")
            return
        send_line(sock, "ok")


def handle_key(sock):
    with acquire_lock(shared=True):
        if vm_pid() is None:
            send_line(sock, "error: no VM is running. Start one with rem-vm-start.")
            return
        if not is_agent_owned():
            send_line(sock, "error: running VM was not started by the sandbox.")
            return
        key_file = os.path.join(state_dir(), "key")
        try:
            with open(key_file, "rb") as f:
                key_bytes = f.read()
        except OSError:
            send_line(sock, "error: missing VM SSH key.")
            return
    if not key_bytes:
        send_line(sock, "error: empty VM SSH key.")
        return
    send_bytes(sock, f"ok {VM_PORT}\n".encode("utf-8") + key_bytes)


def handle_screenshot(sock):
    with acquire_lock(shared=True):
        with qmp_lock:
            if vm_pid() is None:
                send_line(sock, "error: no VM is running. Start one with rem-vm-start.")
                return
            if not is_agent_owned():
                send_line(sock, "error: running VM was not started by the sandbox.")
                return
            with tempfile.TemporaryDirectory(prefix="agent-vmd-shot-") as tmpdir:
                out_path = os.path.join(tmpdir, "shot.png")
                try:
                    res = subprocess.run(
                        ["rem-vm-screenshot", out_path],
                        stdin=subprocess.DEVNULL,
                        capture_output=True,
                        env=clean_env(),
                        timeout=30,
                    )
                except (OSError, subprocess.TimeoutExpired) as e:
                    send_line(sock, f"error: rem-vm-screenshot failed: {clean(str(e))}")
                    return
                if res.returncode != 0 or not os.path.isfile(out_path):
                    err = clean((res.stderr or res.stdout).decode("utf-8", errors="replace")[:200])
                    send_line(sock, f"error: {err or 'rem-vm-screenshot failed'}")
                    return
                with open(out_path, "rb") as f:
                    data = f.read()
    if not data:
        send_line(sock, "error: empty screenshot.")
        return
    send_bytes(sock, b"ok\n" + data)


def handle_logs(sock):
    with acquire_lock(shared=True):
        if not is_agent_owned():
            send_line(sock, "error: no sandbox-owned VM logs available.")
            return
        chunks = []
        for name in ("run.log", "serial.log"):
            tail = read_tail(os.path.join(state_dir(), name), 80)
            if not tail:
                continue
            chunks.append(f"=== {name} ===")
            chunks.extend(tail)
    body = ("\n".join(chunks) + "\n").encode("utf-8")
    send_bytes(sock, b"ok\n" + body)


class Handler(socketserver.BaseRequestHandler):
    def handle(self):
        if not client_sem.acquire(blocking=False):
            self.request.settimeout(2.0)
            send_line(self.request, "error: too many concurrent VM requests.")
            return
        try:
            self.request.settimeout(5.0)
            try:
                raw = self.request.makefile("rb").readline(65)
            except OSError:
                return
            cmd = raw.decode("utf-8", errors="replace").strip()
            self.request.settimeout(10.0)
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
        finally:
            client_sem.release()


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
