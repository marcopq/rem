# AGENTS.md

This repo is the user's own settings and machines on top of rem, the distro (its flake input
`rem`). rem's own code is not here: distro changes (`os/`, `home/`, `pkgs/`) are made in the rem
checkout, `~/rem`; read its `AGENTS.md` and `ARCHITECTURE.md` before touching it.

- `user/`: the user's settings on every machine (`os.nix` for the system, `home.nix` for Home
  Manager). `user/config/`: their own copies of the desktop's files, laid out like `~/.config`
  (written by `rem-config-sync`). `user/packages.json`: the packages installed from the desktop
  without a password (`rem-pkg-add`, `rem-pkg-drop`). `hosts/<host>/`: what only that machine has
  (its own `packages.json` too); each directory is a machine.
- Write code comments, commit messages and docs in English.
- Before committing or applying, run `rem-build`.
- Apply with `rem-switch-home` (Home Manager, no password) and `rem-switch` (the system, then
  Home Manager). Run these yourself; never ask the user to run them. They build the rem this
  repo's `flake.lock` pins; with rem changes not published yet, name the checkout:
  `REM_REPO=~/rem rem-switch`.
- A change that needs rem too is two commits, rem first (commit and push it), then `rem-update`
  here: this repo never points at an unpublished rem.
- Root needs the user's password: `rem-switch` and `pkexec …` show Omarchy's password prompt.
  `sudo` cannot ask for it. Never ask for the password in chat.
- Wrap every remote command run over SSH in `bash -c '…'`, so it works whatever the login shell is.
- Pass secrets (passwords, tokens) only as the stdin of the single command that consumes them,
  kept apart from any script sent over the same channel.
- For Nix lookups use the mcp-nixos server from `.mcp.json`. Always check every option, package
  and function you write.
- `README.md` documents only what cannot be learned by reading the code.
