# AGENTS.md

- Write code comments, commit messages and docs in English.
- Before committing or applying, run `rem-build` (`nix fmt`, `nix flake check`, `nh os build`,
  `nh home build`). `os/` and `home/` are shared by every host; `nix flake check` evaluates
  every NixOS host.
- Packages and the user's commands (`rem-*`) are built in `pkgs/`; follow `pkgs/AGENTS.md`.
- `os/` (NixOS) is for what needs root: services, drivers, disks, kernel, `/etc`, the agents'
  policy. Packages go there too, except those the user wants to update often without a password.
- `home/` (standalone Home Manager) is for the user's own settings (anything under `~/.config`,
  dotfiles) and those frequently updated apps. Never put Qt/KDE apps there: they must match the
  system's Qt. Each host picks its parts in `hosts/<host>/home.nix`.
- Apply `home/` changes with `nh home switch` (no password) and `os/` changes with
  `nh os switch`. A flake update needs both, `nh os switch` first. Run these yourself; never ask
  the user to run them.
- Settings the user may change in System Settings go in `kdeDefaults` (`home/plasma.nix`): KDE
  reads them from `~/.nix-profile/etc/xdg`, below `~/.config`. Don't put them in `/etc/xdg`, which
  outranks them. `programs.plasma` (plasma-manager) rewrites its keys on every rebuild, so use it
  only for values that must be enforced.
- Wrap every remote command run over SSH in `bash -c '…'`, so it works whatever the login shell is.
- Pass secrets (passwords, tokens) only as the stdin of the single command that consumes them,
  kept apart from any script sent over the same channel.
- On `desktop`, root needs the user's password: run `nh os switch` or `pkexec …` and the user
  types it in Omarchy's password prompt. `sudo` cannot ask for it. Never ask for the password in
  chat.
- For Nix lookups use the mcp-nixos server from `.mcp.json`. Its `flake-inputs` action reads the
  source of pinned inputs (plasma-manager, Konveyor, …) at the version locked in `flake.lock`.
  Always check every option, package and function you write.
- `README.md` documents only what cannot be learned by reading the code.
