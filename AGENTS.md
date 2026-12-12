# AGENTS.md

This repo is rem, the distro. The user's own settings and machines live in their repo
(`~/nixos-config`), which takes rem as a flake input; it has its own `AGENTS.md`.

- Write code comments, commit messages and docs in English.
- Before committing or applying, run `REM_REPO=~/rem rem-build`: it formats and checks rem
  (`nix fmt`, `nix flake check`, which also evaluates the template's and `ci/`'s hosts) and
  builds the user's repo with this checkout (`nh os build`, `nh home build`).
- Test system changes in the VM before applying them to the real host (`REM_REPO=~/rem rem-vm-start`,
  `REM_REPO=~/rem rem-vm-apply`, `rem-vm-run`, `rem-vm-screenshot`, `rem-vm-stop`; or
  `REM_REPO=~/rem rem-vm-open` for a window).
- Before adding or moving a module, read `ARCHITECTURE.md`: what each folder is for and what goes
  in `os/`, `home/`, and in a user's `user/` and `hosts/`.
- Packages and the user's commands (`rem-*`) are built in `pkgs/`; follow `pkgs/AGENTS.md`.
- Work on a branch in this checkout, started from the published rem (`git pull` first). The
  `rem-*` commands build the rem the user's `flake.lock` pins; build and apply this checkout by
  naming it: `REM_REPO=~/rem rem-build`, `REM_REPO=~/rem rem-switch-home` (Home Manager, no
  password) and `REM_REPO=~/rem rem-switch` (the system, then Home Manager). It must contain the
  published rem: rebase the branch when rem's CI published a newer lock. Run these yourself;
  never ask the user to run them.
- Publishing is commit, `git pull --rebase` (rem's CI commits `flake.lock` daily) and push rem,
  then `rem-update` in the user's repo (it applies the new `flake.lock`, the system from the next
  boot, and commits it). A change that also needs the user's repo is two commits, rem first: the
  user's repo never points at an unpublished rem.
- Files the desktop rewrites itself (Omarchy's panels and menus) are only seeded with
  `remLib.seedFile` (copied once when missing), so the user's changes survive a
  rebuild. Never link them from the store.
- Wrap every remote command run over SSH in `bash -c '…'`, so it works whatever the login shell is.
- Pass secrets (passwords, tokens) only as the stdin of the single command that consumes them,
  kept apart from any script sent over the same channel.
- Root needs the user's password: run `rem-switch` or `pkexec …` and the user types it in
  Omarchy's password prompt. `sudo` cannot ask for it. Never ask for the password in chat.
- For Nix lookups use the mcp-nixos server from `.mcp.json`. Its `flake-inputs` action reads the
  source of pinned inputs (Omarchy, llm-agents, …) at the version locked in `flake.lock`.
  Always check every option, package and function you write.
- `README.md` documents only what cannot be learned by reading the code.
