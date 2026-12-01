<img src="assets/icon.svg" width="64" height="64" alt="">

# nixos-config

Declarative NixOS configuration (`nixos-unstable`) with flakes: Plasma 6 + Konveyor (tiling),
CachyOS kernel (LTO, x86-64-v3), Home Manager + plasma-manager, Steam with Proton-CachyOS.

## Structure

```text
flake.nix                 mkHost: each output = hostname = folder in hosts/
modules/                  shared system modules (each host picks which ones it imports)
  base.nix                  boot, locale, nix, audio, user marco, Home Manager
  cachyos.nix               CachyOS kernel + lantian binary cache + ananicy-cpp
  plasma.nix                Plasma 6 + plasma-login-manager + Konveyor
  gaming.nix                Steam + proton-cachyos + MangoHud
  nvidia.nix                NVIDIA driver (open kernel modules)
  ssh.nix                   OpenSSH, key-only
home/                     Home Manager for marco (the same on every machine)
dotfiles/                 colors, Konsole, Konveyor, wallpaper
hosts/
  nixos-vm/                 test VM (passwordless sudo, initial password, the VM's key)
  desktop/                  PC: i5-13400F + RTX 4060
    disko.nix                 partitioning (DESTRUCTIVE when installing)
    hardware-configuration.nix
scripts/vm/               tools for the test VM (not used on the PC)
```

To apply changes on an already installed machine:

```sh
sudo nixos-rebuild switch --flake ~/nixos-config
```

> Flakes inside a git repo **only see files tracked by git**. If you create a new file,
> `git add` it before rebuilding (otherwise it fails with "path does not exist").

## Installing on the PC (`desktop`)

Target disk: **Crucial BX500 240 GB SATA** →
`/dev/disk/by-id/ata-CT240BX500SSD1_1911E178BDA5`. It is wiped entirely.
**Left untouched:** `nvme0n1` (Kingston, Bazzite), `nvme1n1` (Crucial P3, Extra) and `sda` (WD, Almacen);
Extra and Almacen are mounted later at `/mnt/Extra` and `/mnt/Almacen` without formatting them.

### 0. Before you start

1. Write the minimal ISO to a USB stick (`nixos-minimal-unstable-x86_64-linux.iso`).
2. BIOS (ASUS, `Del` key at power-on) → **Boot → Secure Boot → OS Type: Other OS**
   (disables Secure Boot; the ISO and systemd-boot are not signed. Bazzite still boots the same).

### 1. Boot the ISO and open SSH (on the PC)

Power on the PC, press `F8` (ASUS boot menu) and pick the USB stick (UEFI entry). In the console:

```sh
sudo loadkeys es                # Spanish keyboard
nmtui                           # "Activate a connection" → your Wi-Fi → password
passwd                          # temporary password for the ISO's "nixos" user
ip -4 addr                      # note the IP (e.g. 192.168.1.50)
```

### 2. From the laptop

```sh
ssh nixos@192.168.1.50
sudo -i
```

### 3. Check the disk (do not continue if it does not match)

```sh
lsblk -o NAME,SIZE,MODEL,SERIAL
ls -l /dev/disk/by-id/ata-CT240BX500SSD1_1911E178BDA5   # must point to the 240 GB SSD
```

### 4. Clone the repo, partition and mount

```sh
git clone https://github.com/marcopq/nixos-config /root/nixos-config
cd /root/nixos-config

# Wipes ONLY the disk in disko.nix, creates EFI + btrfs (@, @home, @nix, @log) and mounts it at /mnt.
# It asks before wiping and shows the disk: it must be ...CT240BX500SSD1_1911E178BDA5 → answer "y".
nix --experimental-features 'nix-command flakes' run github:nix-community/disko/latest -- \
  --mode destroy,format,mount --flake .#desktop

lsblk -o NAME,SIZE,MODEL,MOUNTPOINTS   # only the 240 GB SSD must have anything under /mnt
```

### 5. Review the detected hardware

The file in the repo was written from what Bazzite showed; replace it with what the ISO detects
(file systems come from `disko`, hence `--no-filesystems`):

```sh
nixos-generate-config --no-filesystems --root /mnt --show-hardware-config \
  > hosts/desktop/hardware-configuration.nix
git diff --stat      # see whether anything changed (commit it to the repo later, from NixOS)
```

### 6. Install

The lantian cache avoids compiling the CachyOS kernel (hours). The ISO does not know it, so it is passed by hand:

```sh
nixos-install --flake .#desktop --no-root-passwd \
  --option extra-substituters 'https://cache.lantian.pub/lantian' \
  --option extra-trusted-public-keys 'lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ='

# If it stops with "Killed" (out of RAM while compiling the NVIDIA module with clang),
# repeat the same command adding: --max-jobs 1 --cores 4   (what was already downloaded is kept)

nixos-enter --root /mnt -c 'passwd marco'     # your password (sudo and login)

# Leave the repo in your home and the Wi-Fi configured
cp -a /root/nixos-config /mnt/home/marco/nixos-config
chown -R 1000:100 /mnt/home/marco/nixos-config
cp /etc/NetworkManager/system-connections/*.nmconnection /mnt/etc/NetworkManager/system-connections/
chmod 600 /mnt/etc/NetworkManager/system-connections/*.nmconnection
```

### 7. First boot

```sh
reboot
```

Remove the USB stick, press `F8` and pick the **CT240BX500SSD1** SSD (the PC still boots Bazzite by
default: NixOS does not change the boot order while `canTouchEfiVariables = false`).
From the laptop you can now log in with `ssh marco@<ip>` (key only).

Once NixOS becomes the main system: set `canTouchEfiVariables = true` in
`hosts/desktop/default.nix`, change the `device` in `disko.nix` to the final disk and reinstall.

### 8. Post-installation

#### GitHub CLI (`gh`) and `git push`

Home Manager installs `gh` and configures it as git's credential helper for github.com, so
`git push` works once you are logged in. Do this **in Konsole inside the Plasma session**, not
over SSH: only there can `gh` reach KWallet and store the token encrypted. Over SSH it falls back
to plain text in `~/.config/gh/hosts.yml`.

```sh
gh auth login      # GitHub.com → HTTPS → Login with a web browser (open the URL, enter the code)
gh auth status     # must say: Logged in to github.com account <user> (keyring)
cd ~/nixos-config && git push
```

If KWallet asks to create a wallet, use the same password as your user account so it unlocks
automatically at login. No `gh auth setup-git` is needed: Home Manager already set up the
credential helper.

## Test VM

- `scripts/vm/create-vm.sh` — creates the `nixos-test` VM (`ssh nixos-vm`).
- `scripts/vm/deploy.sh` — copies the repo to the VM and applies `#nixos-vm`.
- `scripts/vm/create-install-test.sh` — throwaway VM that rehearses this guide with disks that mimic
  the PC's (same `by-id`).
- `scripts/vm/{snapshot,screenshot,type,run-in-session}.sh` — utilities.
