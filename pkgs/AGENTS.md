# pkgs/AGENTS.md

Rules for this folder, which holds every package the flake builds itself.

- Every package is a folder `pkgs/<name>/default.nix`, listed in `pkgs/default.nix`.
- `os/` and `home/` never define packages or command code; they only install and configure what
  `pkgs/` builds, through the `ownPkgs` module argument (defined once in `os/default.nix` and
  `home/default.nix`).
- The user's commands live in `pkgs/rem-cli/rem-<name>.sh`: plain bash that starts with two header
  lines, `# rem-<name>: <what it does, one line>.` and `# Usage: rem-<name> <args>`. Each one is
  registered with one entry (name + dependencies) in `pkgs/rem-cli/default.nix`; values that come
  from Nix (like the host name) are passed there as `vars`, not written into the script. Commands
  that build the user's repo start with `lib/repos.sh` (`repos = true`): the user's repo, built
  with the rem its `flake.lock` pins or the checkout `$REM_REPO` names (`rem-vm-start` and
  `rem-vm-open` also share `lib/vm-launch.sh` in the same way). As in Omarchy, every command is its own script: one command calls another by its
  `rem-*` name to reuse it, and a few lines two scripts need are copied, not shared. Every `rem-*`
  is a command the user runs; no helpers under that name. Menus, keybindings and agents call
  commands by their `rem-*` name. Exception: `rem-apply`, the sandbox `rem-vm-*` wrappers and
  their helpers (`agent-vmd`, …) belong to the agent sandbox and live in `pkgs/agent-sandbox/`.
- A package with code keeps its tests in `pkgs/<name>/tests/` (built by its `default.nix`) and
  exposes them as `passthru.tests`; `nix flake check` runs them under the package's name when
  they or the code they test change. Each new test guards a failure that really happened, and
  says which. Before keeping it, run it against the code before the fix: it must fail with that
  failure's error, not for another reason. Older exception: `rem-plugins` runs its tests inside
  each plugin's build (a failing plugin is not installed), and rem.taskbar's check the behaviour
  asked for.
- Prefer Omarchy's existing scripts and shell pieces (e.g. `omarchy-notification-send`,
  `omarchy-menu-select`) over writing our own; write a `rem-*` only when Omarchy has nothing, or
  when a new script is a better solution on Nix.
  Non-Arch Omarchy scripts are packaged automatically in `pkgs/omarchy/default.nix` via its
  exclusion filter, and upstream app recipes from `inputs.nixarchy` are wired in
  `pkgs/default.nix`. Never modify Omarchy's scripts to change their behaviour; write a `rem-*`
  instead.
- `pkgs/omarchy` is Omarchy adapted to NixOS only (store paths, NixOS breakage, nixarchy's
  fixes); rem's own behaviour never goes there. To change the shell, take the first step that
  works: its config (`shell.json`, `shell.toml`), an own plugin (`rem.<name>`), a clone of the
  built-in (`omarchy plugin clone`) kept in `pkgs/rem-plugins` as `rem.<name>`, and last a pull
  request upstream (Omarchy's `omarchy-contribute` skill).
