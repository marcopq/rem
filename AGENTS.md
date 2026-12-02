# AGENTS.md

- Write code comments, commit messages and docs in English.
- Before committing, run `nix fmt` and then `nix flake check`. `modules/` and `home/` are shared by
  every host; `nix flake check` evaluates all of them.
- Build with `nh os build` before applying with `nh os switch`.
- Plasma settings the user may change in System Settings belong in `/etc/xdg` (see
  `modules/plasma.nix`). `programs.plasma` (plasma-manager) rewrites its keys on every rebuild, so
  use it only for values that must be enforced.
- Wrap every remote command run over SSH in `bash -c '…'`, so it works whatever the login shell is.
- Pass secrets (passwords, tokens) only as the stdin of the single command that consumes them,
  kept apart from any script sent over the same channel.
- On `desktop`, root needs the user's password: run `nh os switch` or `sudo -A …` and the user
  types it in the KDE dialog that appears. Never ask for the password in chat.
- For Nix lookups use the mcp-nixos server from `.mcp.json`. Its `flake-inputs` action reads the
  source of pinned inputs (plasma-manager, Konveyor, …) at the version locked in `flake.lock`.
- `README.md` documents only what cannot be learned by reading the code.
