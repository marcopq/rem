#!/usr/bin/env bash
# Creates a throwaway VM that rehearses the real desktop install (README) end to end.
# Its SATA disks report the same model/serial as the real PC, so /dev/disk/by-id matches:
#   ata-CT240BX500SSD1_1911E178BDA5          target disk (wiped by disko)
#   ata-WDC_WD10EZEX-08WN4A0_WD-WCC6Y1RPFYZF decoy "Almacen" data disk (must survive untouched)
# Boot order: target disk first, ISO second. While the disk is empty OVMF falls through to the ISO;
# after install it boots the disk via the fallback EFI/BOOT/BOOTX64.EFI (no NVRAM entry), like the PC.
#   scripts/vm/create-install-test.sh          create + start
#   scripts/vm/create-install-test.sh destroy  delete VM and its disks
set -euo pipefail

VM_NAME="${VM_NAME:-nixos-install-test}"
ISO="${ISO:-$(xdg-user-dir DOWNLOAD)/nixos-minimal-unstable-x86_64-linux.iso}"
RAM_MB="${RAM_MB:-8192}"
VCPUS="${VCPUS:-6}"
SSH_PORT="${SSH_PORT:-2224}"
APP="$HOME/.var/app/org.virt_manager.virt-manager"
IMAGES="$APP/data/images"
TARGET="$IMAGES/$VM_NAME-target.qcow2"
DECOY="$IMAGES/$VM_NAME-almacen.qcow2"
XML="$APP/data/$VM_NAME.xml"

fp() { flatpak run --command="$1" org.virt_manager.virt-manager "${@:2}"; }
virsh() { fp virsh -c qemu:///session "$@"; }

if [[ ${1:-} == destroy ]]; then
    virsh destroy "$VM_NAME" 2>/dev/null || true
    virsh undefine --nvram "$VM_NAME" 2>/dev/null || true
    rm -f "$TARGET" "$DECOY" "$XML"
    echo "Destroyed $VM_NAME"
    exit 0
fi

[[ -f $ISO ]] || { echo "ISO not found: $ISO" >&2; exit 1; }
mkdir -p "$IMAGES"
fp qemu-img create -q -f qcow2 "$TARGET" 240G
fp qemu-img create -q -f qcow2 "$DECOY" 4G

fp virt-install --connect qemu:///session --print-xml \
  --name "$VM_NAME" \
  --osinfo nixos-unknown \
  --memory "$RAM_MB" \
  --vcpus "$VCPUS" \
  --cpu host-passthrough \
  --boot firmware=efi,firmware.feature0.name=secure-boot,firmware.feature0.enabled=no \
  --disk "path=$TARGET,format=qcow2,bus=sata,serial=1911E178BDA5,alias.name=ua-target,boot.order=1,discard=unmap" \
  --disk "path=$DECOY,format=qcow2,bus=sata,serial=WD-WCC6Y1RPFYZF,alias.name=ua-almacen" \
  --disk "path=$ISO,device=cdrom,bus=sata,readonly=on,boot.order=2" \
  --network user,model=virtio \
  --qemu-commandline="-netdev user,id=sshfwd,hostfwd=tcp:127.0.0.1:${SSH_PORT}-:22 -device virtio-net-pci,netdev=sshfwd,bus=pcie.0,addr=0x10" \
  --video virtio \
  --graphics spice \
  --noautoconsole \
  >"$XML"

# Give the SATA disks the real drive models (libvirt has no XML knob for it; qemu:override does).
python3 - "$XML" <<'EOF'
import sys, xml.etree.ElementTree as ET
Q = "http://libvirt.org/schemas/domain/qemu/1.0"
ET.register_namespace("qemu", Q)
path = sys.argv[1]
tree = ET.parse(path)
root = tree.getroot()
override = ET.SubElement(root, f"{{{Q}}}override")
for alias, model in [("ua-target", "CT240BX500SSD1"), ("ua-almacen", "WDC WD10EZEX-08WN4A0")]:
    dev = ET.SubElement(override, f"{{{Q}}}device", alias=alias)
    fe = ET.SubElement(dev, f"{{{Q}}}frontend")
    ET.SubElement(fe, f"{{{Q}}}property", name="model", type="string", value=model)
tree.write(path)
EOF

virsh define "$XML" >/dev/null
setsid -f flatpak run --command=virsh org.virt_manager.virt-manager -c qemu:///session start "$VM_NAME" \
    >/dev/null 2>&1 </dev/null
echo "Started $VM_NAME (SSH fwd: 127.0.0.1:$SSH_PORT -> :22)."
