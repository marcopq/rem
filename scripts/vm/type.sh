#!/usr/bin/env bash
# Types text into the test VM's screen (virsh send-key), then presses Enter.
# Supports a-z, 0-9, space, '-' and '.' (US layout by default on the NixOS minimal ISO).
#   scripts/vm/type.sh "text" ["more text" ...]   one Enter after each argument
set -euo pipefail
VM_NAME="${VM_NAME:-nixos-test}"
LAYOUT="${LAYOUT:-us}"
script=$(mktemp)
trap 'rm -f "$script"' EXIT
{
    echo 'k() { virsh -c qemu:///session send-key "$VM" --holdtime 40 "$@" >/dev/null; sleep 0.08; }'
    for text in "$@"; do
        for ((i = 0; i < ${#text}; i++)); do
            c="${text:i:1}"
            case "$c" in
            [a-z]) echo "k KEY_${c^^}" ;;
            [0-9]) echo "k KEY_$c" ;;
            " ") echo "k KEY_SPACE" ;;
            ".") echo "k KEY_DOT" ;;
            "-")
                if [[ "$LAYOUT" == "es" ]]; then
                    echo "k KEY_SLASH"
                else
                    echo "k KEY_MINUS"
                fi
                ;;
            *) echo "unsupported char: $c" >&2; exit 1 ;;
            esac
        done
        echo "k KEY_ENTER; sleep 1"
    done
} >"$script"
VM="$VM_NAME" flatpak run --command=bash --env=VM="$VM_NAME" --filesystem="$script":ro \
    org.virt_manager.virt-manager "$script"
