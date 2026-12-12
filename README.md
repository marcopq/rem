<img src="assets/icon.svg" width="64" height="64" alt="">

# rem

A NixOS distro (`nixos-unstable`, flakes): Hyprland with Omarchy's shell and apps, CachyOS kernel
(LTO, x86-64-v3), standalone Home Manager, Steam with Proton-CachyOS, and coding agents (T3 Code
with Claude Code and Antigravity) on the host and in a sandbox.

rem holds only the distro. Each user keeps their own repo (their account, settings and machines)
that takes rem as a flake input; [template/](template) is where one starts. What goes where:
[ARCHITECTURE.md](ARCHITECTURE.md).

## Day-to-day use

The commands work on the user's repo (`~/nixos-config`) and build the rem its `flake.lock` pins,
the published one. To build with a rem checkout instead (changes not published yet), name it:
`REM_REPO=~/rem rem-build`, `REM_REPO=~/rem rem-switch`; it must contain the published rem.

```sh
rem-build                 # format, check and build (rem too, with REM_REPO)
rem-switch                # apply now: the system (asks for the password if it changed), then
                          # the home config
rem-switch-boot           # the same, but the new system runs from the next boot: nothing
                          # running restarts (a live switch can drop Bluetooth audio, rem#14)
rem-switch-home           # apply only the home config (no password; sets the system for the
                          # next boot first when it is older than the repo's)
rem-update                # update the user's repo to the published rem, show what rem changed
                          # in the desktop files the user keeps copies of, build, apply with
                          # rem-switch-boot (asks for the password if the system changed),
                          # commit flake.lock
rem-config-sync           # save the desktop's changed files into user/config/ (then commit)
rem-config-restore        # put the saved copies back on the desktop
rem-pkg-add <packages>    # install packages from nixpkgs into user/packages.json (no password)
rem-pkg-drop <packages>   # remove them again
```

> Flakes inside a git repo **only see files tracked by git**. If you create a new file,
> `git add` it before rebuilding (otherwise it fails with "path does not exist").

- Files the desktop rewrites itself are only seeded: changes made in the desktop survive a
  rebuild. Those rem-config-sync handles (the shell's layout and text size, foot's config) are
  configured from the desktop and saved with `rem-config-sync`; to go back to the saved copy use
  `rem-config-restore`, never delete `shell.json` while the shell runs (it writes Omarchy's defaults
  over the new seed). For the others, delete the file to get the default back.
- Root for coding agents goes through `pkexec`: Omarchy's password prompt shows the command and
  which agent asked.

## Developing rem

1. On a branch of `~/rem` started from the published rem (`git pull`), change it;
   `REM_REPO=~/rem rem-build` and `REM_REPO=~/rem rem-switch` use it as it is, committed or not.
2. Publish: commit, `git pull --rebase` (CI may have published a new `flake.lock`) and push rem.
3. `rem-update` in the user's repo moves its `flake.lock` to the published rem, applies it (the
   system from the next boot) and commits it.

A change that needs the user's repo too is two commits, rem first: the user's repo never points
at an unpublished rem.

rem's inputs except nixarchy (nixpkgs, Home Manager, the kernel, the agents…) are updated every
day by CI (`.github/workflows/update.yml`): it publishes the new `flake.lock` only when the checks
pass, a full system with every switch on (`ci/`) builds, and the kernel and the agents still come
from their caches. A failed run publishes nothing and GitHub emails it. Scheduled runs only start
from `main`.

Updating Omarchy (the release nixarchy pins) is by hand: `scripts/bump-upstream.sh` updates the
inputs, lists the Omarchy patches nixarchy added or removed, merges Omarchy's changes into rem's
defaults of the desktop's files (`home/config/`) and builds. Commit `flake.lock` and
`home/config/` together.

## Installing

From the NixOS minimal ISO, with the user's repo (made from [template/](template), its machine in
`hosts/<host>/`):

1. Boot the ISO, connect (`nmtui`) and, to work from another computer, set a password (`passwd`)
   and `ssh nixos@<ip>`, then `sudo -i`.
2. Identify the target disk by model and serial (`lsblk -o NAME,SIZE,MODEL,SERIAL`), never by
   `/dev/sdX` or `/dev/nvmeXn1` (those names change between boots), and write its
   `/dev/disk/by-id/` path in the host's `disko.nix`.
3. Clone the user's repo, then partition and mount with disko (it wipes only the disk in
   `disko.nix`):

   ```sh
   nix --experimental-features 'nix-command flakes' run github:nix-community/disko/latest -- \
     --mode destroy,format,mount --flake .#<host>
   ```

4. Write the detected hardware (file systems come from disko):
   `nixos-generate-config --no-filesystems --root /mnt --show-hardware-config > hosts/<host>/hardware-configuration.nix`.
5. Install. The lantian cache avoids compiling the CachyOS kernel (hours); the ISO does not know
   it:

   ```sh
   nixos-install --flake .#<host> --no-root-passwd \
     --option extra-substituters 'https://cache.lantian.pub/lantian' \
     --option extra-trusted-public-keys 'lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ='
   nixos-enter --root /mnt -c 'passwd <user>'
   ```

   If it stops with "Killed" (out of RAM while compiling), repeat it adding
   `--max-jobs 1 --cores 4`.
6. Copy the repo to the user's home (`/mnt/home/<user>/nixos-config`, owned by them) and the
   Wi-Fi connection (`/etc/NetworkManager/system-connections/`, mode 600), then reboot.
7. Log in and apply the home config once: `rem-switch-home`.
8. Log in to GitHub in a terminal inside the desktop session, not over SSH (only there can `gh`
   store the token in the keyring): `gh auth login`.

## Test VM

- `scripts/vm/create-vm.sh` — creates the `nixos-test` VM (`ssh nixos-vm`).
- `scripts/vm/deploy.sh` — copies the user's repo and this checkout to the VM and applies its host
  (system and home; the VM needs both).
- `scripts/vm/{snapshot,screenshot,type,run-in-session}.sh` — utilities.
