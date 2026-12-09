<img src="assets/icon.svg" width="64" height="64" alt="">

# nixos-config

Declarative NixOS configuration (`nixos-unstable`) with flakes: Hyprland with Omarchy's shell and
apps, CachyOS kernel (LTO, x86-64-v3), standalone Home Manager, Steam with Proton-CachyOS, and coding
agents (T3 Code with Claude Code and Antigravity) on the host and in a sandbox.

## Structure

```text
flake.nix                 mkHost / mkHome: output = hostname (marco@hostname for Home Manager)
os/                       system modules
  default.nix               what every host shares (imports the modules all hosts use)
  base.nix                  boot, locale, nix, audio, user marco, git + gh
  cachyos.nix               CachyOS kernel + lantian binary cache + ananicy-cpp
  hyprland.nix              Hyprland + Omarchy's shell, login screen and apps
  gaming.nix                Steam + proton-cachyos + MangoHud
  nvidia.nix                NVIDIA driver (open kernel modules)
  ssh.nix                   OpenSSH, key-only
  agents.nix                guardrails for coding agents (pkexec, Claude policy, guard hook)
  keyd.nix                  key remapping (Caps Lock = Esc/Super, ç = /) (desktop)
home/                     Home Manager for marco: own settings + apps updated without a password
  default.nix               what every host shares (imports the modules all hosts use)
  lib.nix                   activation helpers (seedFile, …) for the other modules
  base.nix                  user, browser, default apps, fish
  rem-desktop.nix           the desktop: imports the four below, plus Omarchy's apps
  hyprland.nix, hyprland/   Hyprland config on top of Omarchy's, files the desktop reads
  rem-shell.nix, rem-shell/ Omarchy's shell: saved layout, plugins and their settings, menu
  rem-sync.nix              the desktop files kept in the repo with rem-sync
  rem-theme.nix             theme (Navy), Qt and GTK settings
  gaming.nix                MangoHud settings
  agents.nix                T3 Code + Claude Code + Antigravity (desktop)
  agent-sandbox.nix         sandboxed T3 environment + rem-apply (desktop): what it allows
pkgs/                     the flake's own packages (Omarchy, Folio, Omasnap)
  agent-sandbox/            the sandbox's programs (launcher, rem-apply, helpers) and tests
  rem-cli/                  the user's rem-* commands and their tests
  rem-plugins/              rem's shell plugins (rem.*) and their tests
hosts/                    per host, only what differs from os/default.nix and home/default.nix
  nixos-vm/                 test VM (passwordless sudo, initial password, the VM's key)
  desktop/                  PC: i5-13400F + RTX 4060
    disko.nix                 partitioning (DESTRUCTIVE when installing)
    hardware-configuration.nix
    home.nix                  what its Home Manager adds to home/ (nixos-vm has one too)
scripts/vm/               tools for the test VM (not used on the PC)
```

## Day-to-day use

```sh
nh os switch              # apply os/ changes (system, asks for the password)
nh home switch            # apply home/ changes (no password)
rem-update                # nix flake update + rem-build, listing Omarchy patches nixarchy added or
                          # removed and merging Omarchy's changes into the saved desktop files
                          # (rem-sync upstream); then nh os switch + nh home switch; commit
                          # flake.lock (with the merged files) on its own so it is easy to revert
rem-sync                  # what changed on the desktop since the last save; `rem-sync save` then
                          # commit; `rem-sync restore` drops unsaved changes
nix flake check           # run before committing
```

> Flakes inside a git repo **only see files tracked by git**. If you create a new file,
> `git add` it before rebuilding (otherwise it fails with "path does not exist").

- Files the desktop rewrites itself are only seeded: changes made in the desktop survive a
  rebuild. Those listed in `home/rem-sync.nix` (the shell's layout and text size, the keyboard
  layout, foot's config) are configured from the desktop and saved in the repo with `rem-sync`;
  to go back to the saved copy use `rem-sync restore`, never delete `shell.json` while the shell
  runs (it writes Omarchy's defaults over the new seed). For the others (qtengine's config),
  delete the file to get the default back.
- Root for coding agents goes through `pkexec`: Omarchy's password prompt shows the command and
  which agent asked.

## Installing on the PC (`desktop`)

Target disk: **Crucial BX500 240 GB SATA** →
`/dev/disk/by-id/ata-CT240BX500SSD1_1911E178BDA5`. It is wiped entirely.
**Left untouched:** the Kingston SKC3000S1024G NVMe (Bazzite), the Crucial CT2000P3SSD8 2 TB NVMe
(label `Extra`) and the WDC WD10EZEX 1 TB HDD (label `Almacen`), plus the USB stick.
Extra and Almacen are mounted later at `/mnt/Extra` and `/mnt/Almacen` (by UUID) without formatting them.

> **Never identify disks by `/dev/sdX` or `/dev/nvmeXn1`**: those names change between boots (the
> two NVMe drives swapped names on the first boot, and the target SSD has shown up as both `sda` and
> `sdb`). Always go by model/serial or `/dev/disk/by-id/`.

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
# --yes-wipe-all-disks skips disko's confirmation prompt: step 3 is the confirmation, so only run
# this after checking that the by-id link points to the 240 GB SSD.
nix --experimental-features 'nix-command flakes' run github:nix-community/disko/latest -- \
  --mode destroy,format,mount --yes-wipe-all-disks --flake .#desktop

lsblk -o NAME,SIZE,MODEL,MOUNTPOINTS   # only the 240 GB SSD must have anything under /mnt
```

### 5. Review the detected hardware

The file in the repo was written from what Bazzite showed; replace it with what the ISO detects
(file systems come from `disko`, hence `--no-filesystems`):

```sh
nixos-generate-config --no-filesystems --root /mnt --show-hardware-config \
  > hosts/desktop/hardware-configuration.nix
git diff             # see what changed; format and commit it after the first boot (Post-installation)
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

#### Home Manager

`nixos-install` only installs the system. Log in as marco and apply the home once:

```sh
nh home switch
```

#### GitHub CLI (`gh`) and `git push`

Log in **in a terminal inside the Hyprland session**, not over SSH: only there can `gh` reach
gnome-keyring and store the token encrypted. Over SSH it falls back to plain text in
`~/.config/gh/hosts.yml`.

```sh
gh auth login      # GitHub.com → HTTPS → Login with a web browser (open the URL, enter the code)
gh auth status     # must say: Logged in to github.com account <user> (keyring)
cd ~/nixos-config && git push
```

#### Commit the detected hardware

If step 5 changed `hosts/desktop/hardware-configuration.nix`:

```sh
cd ~/nixos-config
nix fmt
nix flake check
git commit -am "desktop: use hardware-configuration generated at install time"
git push
```

## Test VM

- `scripts/vm/create-vm.sh` — creates the `nixos-test` VM (`ssh nixos-vm`).
- `scripts/vm/deploy.sh` — copies the repo to the VM and applies `#nixos-vm` (system and
  `nh home switch`; the VM needs both, like the PC).
- `scripts/vm/create-install-test.sh` — throwaway VM that rehearses this guide with disks that mimic
  the PC's (same `by-id`).
- `scripts/vm/{snapshot,screenshot,type,run-in-session}.sh` — utilities.
