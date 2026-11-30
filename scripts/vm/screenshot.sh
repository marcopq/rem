#!/usr/bin/env bash
# Captures a PNG screenshot of the test VM's screen via libvirt (virsh screenshot).
#   scripts/vm/screenshot.sh [output.png]   (default: /tmp/nixos-vm-screenshot.png)
set -euo pipefail

VM_NAME="${VM_NAME:-nixos-test}"
OUT="${1:-/tmp/nixos-vm-screenshot.png}"
TMP_DIR="$(xdg-user-dir DOWNLOAD)"
TMP_IMG="$TMP_DIR/.${VM_NAME}-screenshot-$$.img"
trap 'rm -f "$TMP_IMG"' EXIT

flatpak run --command=virsh org.virt_manager.virt-manager \
    -c qemu:///session screenshot "$VM_NAME" "$TMP_IMG" >/dev/null

# QEMU/libvirt outputs PNG directly on modern versions (and PPM P6 on older ones).
if head -c 8 "$TMP_IMG" | grep -q $'\x89PNG'; then
    mv "$TMP_IMG" "$OUT"
else
    python3 - "$TMP_IMG" "$OUT" <<'PY'
import struct, sys, zlib

src, dst = sys.argv[1], sys.argv[2]
with open(src, "rb") as f:
    magic = f.readline().strip()
    if magic != b"P6":
        raise SystemExit(f"Unsupported image format: {magic!r}")
    tokens = []
    while len(tokens) < 3:
        line = f.readline()
        if not line:
            raise SystemExit("Unexpected EOF in PPM header")
        line = line.split(b"#", 1)[0]
        tokens.extend(line.split())
    w, h, maxval = map(int, tokens)
    rgb = f.read(w * h * 3)

stride = w * 3
raw = b"".join(b"\x00" + rgb[y * stride : (y + 1) * stride] for y in range(h))
def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

with open(dst, "wb") as f:
    f.write(
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw, 6))
        + chunk(b"IEND", b"")
    )
PY
fi

echo "$OUT"
