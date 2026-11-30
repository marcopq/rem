#!/usr/bin/env bash
# Save / restore / list offline snapshots of the test VM.
# Disk: qcow2 internal snapshots via qemu-img (instant, space-efficient).
# UEFI NVRAM: copied alongside (libvirt snapshots don't support pflash NVRAM).
# The images dir is nodatacow (+C), so btrfs reflinks are not an option.
#   scripts/vm/snapshot.sh save <name>      (VM must be shut off)
#   scripts/vm/snapshot.sh restore <name>   (VM must be shut off)
#   scripts/vm/snapshot.sh list
set -euo pipefail

VM_NAME="${VM_NAME:-nixos-test}"
APP="$HOME/.var/app/org.virt_manager.virt-manager"
DISK="$APP/data/images/$VM_NAME.qcow2"
NVRAM="$APP/config/libvirt/qemu/nvram/${VM_NAME}_VARS.fd"
NVRAM_SNAPS="$APP/data/nvram-snapshots/$VM_NAME"

qemu_img() { flatpak run --command=qemu-img org.virt_manager.virt-manager "$@"; }
vm_running() { pgrep -f "[q]emu-system-x86_64 -name guest=$VM_NAME," >/dev/null; }
require_off() { ! vm_running || { echo "Shut down $VM_NAME first" >&2; exit 1; }; }

case "${1:-}" in
save)
    name="${2:?snapshot name required}"
    require_off
    qemu_img snapshot -c "$name" "$DISK"
    mkdir -p "$NVRAM_SNAPS"
    cp "$NVRAM" "$NVRAM_SNAPS/$name.fd"
    echo "Saved '$name'"
    ;;
restore)
    name="${2:?snapshot name required}"
    require_off
    [[ -f $NVRAM_SNAPS/$name.fd ]] || { echo "No snapshot '$name'" >&2; exit 1; }
    qemu_img snapshot -a "$name" "$DISK"
    cp "$NVRAM_SNAPS/$name.fd" "$NVRAM"
    echo "Restored '$name'"
    ;;
list) qemu_img snapshot -l "$DISK" ;;
*) sed -n '2,9p' "$0"; exit 1 ;;
esac
