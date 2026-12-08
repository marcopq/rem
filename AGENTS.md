# AGENTS.md

- Write code comments, commit messages and docs in English.
- Before committing or applying, run `rem-build` (`nix fmt`, `nix flake check`, `nh os build`,
  `nh home build`). `os/` and `home/` are shared by every host; `nix flake check` evaluates
  every NixOS host.
- Packages and the user's commands (`rem-*`) are built in `pkgs/`; follow `pkgs/AGENTS.md`.
- `os/` (NixOS) is for what needs root: services, drivers, disks, kernel, `/etc`, the agents'
  policy. Packages go there too, except those the user wants to update often without a password.
- `home/` (standalone Home Manager) is for the user's own settings (anything under `~/.config`,
  dotfiles) and those frequently updated apps. Never put Qt apps there: they must match the
  system's Qt. `home/default.nix` and `os/default.nix` hold what every host
  shares; `hosts/<host>/` holds only what differs.
- Apply `home/` changes with `nh home switch` (no password) and `os/` changes with
  `nh os switch`. A flake update needs both, `nh os switch` first. Run these yourself; never ask
  the user to run them.
- Files the desktop rewrites itself (Omarchy's panels and menus) are only seeded with
  `remLib.seedFile` (`home/lib.nix`: copied once when missing), so the user's changes survive a
  rebuild. Never link them from the store.
- Wrap every remote command run over SSH in `bash -c '…'`, so it works whatever the login shell is.
- Pass secrets (passwords, tokens) only as the stdin of the single command that consumes them,
  kept apart from any script sent over the same channel.
- On `desktop`, root needs the user's password: run `nh os switch` or `pkexec …` and the user
  types it in Omarchy's password prompt. `sudo` cannot ask for it. Never ask for the password in
  chat.
- For Nix lookups use the mcp-nixos server from `.mcp.json`. Its `flake-inputs` action reads the
  source of pinned inputs (Omarchy, llm-agents, …) at the version locked in `flake.lock`.
  Always check every option, package and function you write.
- `README.md` documents only what cannot be learned by reading the code.
