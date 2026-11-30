#!/usr/bin/env bash
# Creates the NixOS test VM used to test the flake/config before real hardware.
# Uses the virt-manager flatpak in QEMU/KVM *user session* mode (qemu:///session):
# this Bazzite image doesn't ship a system libvirtd, and session mode needs no host changes.
#
# The flatpak can only read some folders, so the ISO must be in ~/Descargas (xdg-download).
# Disk and NVRAM live in the flatpak's data dir (default session storage pool).
set -euo pipefail

VM_NAME="${VM_NAME:-nixos-test}"
ISO="${ISO:-$(xdg-user-dir DOWNLOAD)/nixos-minimal-unstable-x86_64-linux.iso}"
RAM_MB="${RAM_MB:-8192}"
VCPUS="${VCPUS:-6}"
DISK_GB="${DISK_GB:-60}"
SSH_PORT="${SSH_PORT:-2223}"
LOG="${XDG_STATE_HOME:-$HOME/.local/state}/nixos-vm-create.log"

[[ -f $ISO ]] || { echo "ISO not found: $ISO" >&2; exit 1; }
mkdir -p "$(dirname "$LOG")"

# UEFI without Secure Boot, same as the real machine.
# Plain virtio-gpu, no 3D: SPICE GL/virgl fails in the flatpak with the NVIDIA host
# ("egl: eglInitialize failed: EGL_NOT_INITIALIZED").
# Extra user-mode NIC forwards host 127.0.0.1:$SSH_PORT -> guest :22 for `ssh nixos-vm`.
# `flatpak run` stays attached to the session daemon while the VM runs, so detach it.
setsid -f flatpak run --command=virt-install org.virt_manager.virt-manager \
  --connect qemu:///session \
  --name "$VM_NAME" \
  --osinfo nixos-unknown \
  --memory "$RAM_MB" \
  --vcpus "$VCPUS" \
  --cpu host-passthrough \
  --boot firmware=efi,firmware.feature0.name=secure-boot,firmware.feature0.enabled=no \
  --disk "size=$DISK_GB,format=qcow2,bus=virtio,discard=unmap" \
  --cdrom "$ISO" \
  --network user,model=virtio \
  --qemu-commandline="-netdev user,id=sshfwd,hostfwd=tcp:127.0.0.1:${SSH_PORT}-:22 -device virtio-net-pci,netdev=sshfwd,bus=pcie.0,addr=0x10" \
  --video virtio \
  --graphics spice \
  --sound ich9 \
  --channel spicevmc \
  --noautoconsole \
  >"$LOG" 2>&1 </dev/null
echo "Creating $VM_NAME (log: $LOG, SSH fwd: 127.0.0.1:$SSH_PORT -> :22). Open virt-manager → 'QEMU/KVM User session' to see it."
