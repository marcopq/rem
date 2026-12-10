# Architecture

rem is the distro this repo builds: NixOS with Hyprland and Omarchy's shell and apps. The repo
holds both the distro and its user's own settings, kept apart so they can later live in two
repos (the user's taking the distro as an input).

## Folders

- `flake.nix`: builds each host's system from `os/`, `user/` and `hosts/<host>/`, and its Home
  Manager from `home/`, `user/` and `hosts/<host>/home.nix`.
- `os/`: the distro's system (NixOS) modules. `os/default.nix` imports them for every host (keyd,
  for now, only the host that uses it).
- `home/`: the distro's Home Manager modules, run standalone (`nh home switch`, no password).
  `home/default.nix` imports all of them.
- `rem-desktop/`, in both `os/` and `home/`: the desktop, split into the same pieces on both
  sides (Hyprland, Omarchy's shell, the theme).
- `user/`: the user's own settings, the same on every host (account, git identity, language,
  keyboard, browser).
- `hosts/<host>/`: what only one machine has (hardware, disks, keys, the modules only it uses).
- `pkgs/`: the packages the flake builds itself, the `rem-*` commands among them (rules in
  `pkgs/AGENTS.md`).
- `scripts/vm/`: tools for the test VM.

## Where things go

- `os/` is for what needs root: services, drivers, disks, kernel, `/etc`, the agents' policy.
  Packages go there too, except those the user wants to update often without a password.
- `home/` is for settings under `~` (dotfiles, `~/.config`) and the apps updated often without a
  password. Home Manager builds from the same nixpkgs as the system, so packages match as long as
  the system is switched first after an update.
- A topic with a system and a user side has a module of the same name in `os/` and `home/`.
- One topic per module, named by what it does, not where it comes from.
- The distro never names the user or holds their choices: it reads the user from `rem.user` (or
  Home Manager's `home.username`), and personal values go in `user/`.
- The same on every machine goes in `user/`; only on one goes in `hosts/<host>/`.

## Switches and defaults

The user changes the distro from `user/` and `hosts/<host>/` without `lib.mkForce`:

- A module that can be turned off has a switch, `rem.<module>.enable`, and puts its settings under
  `lib.mkIf`. The minimum every system needs (boot, system, network, packages) has none.
- Switches are set on the system side. Home Manager gets the host's system config as `osConfig`
  and the `home/` switch of the same name follows it.
- A setting that holds one value (on/off, a number, a name, a package) and that the user may want
  different is set with `lib.mkDefault`. Lists and attribute sets merge and need nothing.
  Security settings are not defaults.
