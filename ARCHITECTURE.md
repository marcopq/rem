# Architecture

rem is a distro: NixOS with Hyprland and Omarchy's shell and apps. This repo holds only the
distro. Each user keeps their own repo that takes rem as a flake input and holds their settings
and machines; `rem.lib.mkFlake` builds it.

## Folders

rem:

- `flake.nix`: rem's inputs and outputs: `nixosModules.default` (`os/`),
  `homeModules.default` (`home/`), `lib.mkFlake` (`lib/`), the template, and the checks.
- `os/`: the distro's system (NixOS) modules. `os/default.nix` imports all of them.
- `home/`: the distro's Home Manager modules, run standalone (`rem-switch-home`, no password).
  `home/default.nix` imports all of them.
- `rem-desktop/`, in both `os/` and `home/`: the desktop, split into the same pieces on both
  sides (Hyprland, Omarchy's shell, the theme).
- `home/config/`: rem's defaults of the files the desktop rewrites itself, laid out like
  `~/.config` (as Omarchy's own `config/`).
- `pkgs/`: the packages rem builds itself, the `rem-*` commands among them (rules in
  `pkgs/AGENTS.md`).
- `lib/`: `mkFlake`, which turns a user's repo into hosts.
- `template/`: a new user's repo; `nix flake check` evaluates its host.
- `ci/`: the user's repo rem's CI builds before publishing an update: the template's, with every
  switch on.
- `scripts/`: rem's own maintenance (`bump-upstream.sh`) and tools for the test VM (`vm/`).

A user's repo (see `template/`):

- `flake.nix`: only the `rem` input and `rem.lib.mkFlake`.
- `user/`: the user's own settings, the same on every machine (account, git identity, language,
  keyboard, browser): `user/os.nix` and `user/home.nix`.
- `user/config/`: the user's own copies of the files the desktop rewrites itself, laid out like
  `~/.config`; they win over rem's `home/config/`.
- `user/packages.json`: the packages the user installs from the desktop without a password
  (`rem-pkg-add`), a JSON list of nixpkgs names; `hosts/<host>/packages.json` for one machine only.
- `hosts/<host>/`: what only one machine has (hardware, disks, keys, the modules only it uses).
  Each directory is a machine named after it, found by `mkFlake`.

## Where things go

- `os/` is for what needs root: services, drivers, disks, kernel, `/etc`, the agents' policy.
  Packages go there too, except those the user wants to update often without a password.
- `home/` is for settings under `~` (dotfiles, `~/.config`) and the apps updated often without a
  password. Home Manager builds from the same nixpkgs as the system, so packages match as long as
  the system is switched first after an update.
- A topic with a system and a user side has a module of the same name in `os/` and `home/`.
- One topic per module, named by what it does, not where it comes from.
- The distro never names the user or holds their choices: it reads the user from `rem.user` (or
  Home Manager's `home.username`), and personal values go in the user's repo.
- In a user's repo, the same on every machine goes in `user/`; only on one goes in
  `hosts/<host>/`.
- rem's modules take rem's own flake inputs as the `remInputs` argument; `inputs` is the user's.

## Switches and defaults

The user changes the distro from `user/` and `hosts/<host>/` without `lib.mkForce`:

- A module that can be turned off has a switch, `rem.<module>.enable`, and puts its settings under
  `lib.mkIf`. The minimum every system needs (boot, system, network, packages) has none.
- Switches are set on the system side. Home Manager gets the host's system config as `osConfig`
  and the `home/` switch of the same name follows it.
- A setting that holds one value (on/off, a number, a name, a package) and that the user may want
  different is set with `lib.mkDefault`. Lists and attribute sets merge and need nothing.
  Security settings are not defaults.
