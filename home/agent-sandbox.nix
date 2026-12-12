# The agent sandbox: a bubblewrap sandbox for coding agents, used as a second T3 Code environment.
# The agent runs as the user but sees a private $HOME and ~/.config (ro, minus app data); no sudo
# (no_new_privs), filtered D-Bus and Wayland, read-only hyprctl. Builds go through the shared
# nix-daemon.
#
# ~/nixos-config and ~/rem inside are the agent's own clones (in its private $HOME) of the user's
# config and of their rem checkout; the user's repos are mounted read-only as their `origin`.
# Nothing on the host ever runs in a tree the agent can write.
#
# T3 connects to 127.0.0.1:3774 (socket activation): the first connection starts the T3 server
# inside the sandbox, and it stops 10 minutes after the last connection closes.
# Pair the T3 app once with `t3 pair` run inside the sandbox (port 3775 -> 3774 in the link).
#
# Applying a change: `rem-apply` (inside) starts the user service of the same name. On the host it
# copies the agent's last commits into the user's repos as branch `agente` (git bundle), builds
# exactly those commits (system and Home Manager, the config with that rem) in a minimal sandbox and
# asks the user in an Omarchy notification (review in Zed with a summary of installed programs,
# apply, cancel). Applying a system change needs the password (Omarchy's polkit prompt), a Home
# Manager change does not; afterwards each repo's `main` fast-forwards to its `agente`.
#
# The programs are in pkgs/agent-sandbox; this module says what the sandbox allows (a JSON file
# passed with --config) and runs the services. A Home Manager module, so the sandbox and its T3 and
# agents update without the password.
{
  config,
  lib,
  pkgs,
  osConfig,
  ownPkgs, # from home/default.nix
  antigravitySettingsFile, # from home/agents.nix
  antigravityHooks, # from home/agents.nix
  ...
}:

let
  cfg = config.rem.agents.sandbox;
  serverPort = 3775; # inside, behind the socket on 3774
  inherit (ownPkgs) agent-sandbox rem-cli;
  # The user's config and rem checkout, read-only, inside the sandbox.
  inherit (rem-cli) hostRepoInside hostRemInside;

  # hyprctl queries the sandbox may run (read-only ones only: dispatch can run anything on the
  # host); "getoption" allows `getoption <option>`.
  hyprctlQueries = [
    "clients"
    "monitors"
    "workspaces"
    "activewindow"
    "activeworkspace"
    "layers"
    "binds"
    "devices"
    "version"
    "systeminfo"
    "configerrors"
    "getoption"
  ];

  # Instructions for the sandboxed agents: Claude reads ~/.claude/CLAUDE.md, Gemini (Antigravity,
  # through T3) ~/.gemini/AGENTS.md, both in the sandbox $HOME.
  sandboxInstructions = pkgs.writeText "AGENTS.md" ''
    # Sandbox environment (`${cfg.name}`)

    You run inside a bubblewrap sandbox on the user's NixOS PC `${osConfig.networking.hostName}`. What it allows is in
    `~/rem/home/agent-sandbox.nix`, its programs in `~/rem/pkgs/agent-sandbox/`.

    - `$HOME` is private. `~/rem` is your own clone of rem, the distro (its `origin` is the user's
      checkout, read-only, `${hostRemInside}`), and `~/nixos-config` your own clone of the user's
      config on top of it (its `origin` is the user's repo, read-only, `${hostRepoInside}`). Each
      has an `AGENTS.md` with its rules: read the one of the repo you change.
    - The only other real user files are `~/.config` (read-only). The user sends you files as
      attachments in T3; files you leave in your `$HOME` the user can open from the host (tell
      them the path).
    - There is no root and `$HOME` is private: `sudo`, `rem-switch`, `rem-switch-boot`,
      `rem-switch-home`, `rem-update` and `nh` switches cannot work here. Don't try them.
    - Links you open (`xdg-open`) open in the user's browser outside the sandbox.
    - `screenshot [all|<monitor>]` takes a screenshot of the user's screen and prints where it
      saved it (`~/tmp/…`); the user gets a notification each time. Take one only when you need
      to see the screen. Screenshots older than a day are deleted when you take a new one.
    - Testing system changes in a VM: `rem-vm-start` boots a headless VM on the host from the
      user's current trusted config (the user gets a notification), then `rem-vm-apply` builds
      your `~/nixos-config` (and `~/rem`) and switches the running VM live (`os/` and `home/`
      changes, except kernel/boot/`os/vm.nix` changes). Use `rem-vm-run [cmd...]` to run commands
      inside the VM, `rem-vm-screenshot [path]` to capture its screen, and always run
      `rem-vm-stop` when done. `rem-vm-open` is not available inside the sandbox.
    - `hyprctl` is read-only here: queries (${
      lib.concatMapStringsSep ", " (q: "`${q}`") hyprctlQueries
    }) work; actions (`dispatch`, `keyword`, `reload`, ...) are refused. Ask the user to do those.
    - `systemctl --user list-units` and `systemctl --user status <unit>` show the user's services;
      starting, stopping or editing them is refused. The journal (`journalctl`) is readable.
    - Graphical apps open as windows on the user's screen, with the GPU. Antigravity Desktop is
      here (`antigravity`); the user opens it from the menu ("${cfg.menuName}").
    - If these limits stop you from finishing a task, tell the user what is blocked and why. Don't
      look for a way around them.

    ## Changing the NixOS configuration

    The distro's changes go in `~/rem` (`os/` is applied to the system, with root; `home/` with
    Home Manager), the user's own settings in `~/nixos-config`. When the user has a rem
    checkout on the host, `agent-sandbox-seed` exports `REM_REPO=~/rem`, so `rem-build` and
    `rem-vm-apply` automatically build with your `~/rem` (and `rem-apply` applies both repos).

    1. Start with `git pull --rebase` in each repo you will change, so you work on the user's
       latest.
    2. Make the change and run `rem-build` (formats, checks and builds the configuration).
    3. Commit it, in each repo you changed. `rem-apply` only applies committed changes.
    4. Summarize for the user what changes and why.
    5. Run `rem-apply`. The user reviews the change in a notification (and in Zed if they open
       it), may edit it, and types the password if the system changes (not for `home/`-only
       changes); the command waits and prints the result. If the user cancels, ask what to change
       instead of retrying. If it was applied, run `git pull --rebase` (it picks up any edits the
       user made).
    6. Applying restarts this sandbox's server when the change touches the sandbox (often: a new
       agent version), which interrupts your turn. If `rem-apply` was interrupted, don't run it
       again: read its result with
       `journalctl --user -q -o cat SYSLOG_IDENTIFIER=rem-apply-ui --since -1h`.

    Pushing to GitHub is done by the user outside the sandbox.
  '';

  # Same Claude Code preferences as on the host (programs.claude-code.settings).
  claudeSettings = pkgs.writeText "claude-settings.json" (
    builtins.toJSON config.programs.claude-code.settings
  );

  # What the sandbox allows, read by agent-sandbox (pkgs/agent-sandbox). Paths starting with ~ are
  # the user's home on the host; inside, ~ is the sandbox's private home.
  sandboxConfig = pkgs.writeText "agent-sandbox.json" (
    builtins.toJSON {
      label = cfg.name; # the environment's name in T3
      # Before Home Manager's and the system's programs.
      path = map (p: "${p}/bin") [
        agent-sandbox.inside
        (rem-cli.override { defaultRepo = "nixos-config"; }) # inside, the clone is always ~/nixos-config
        ownPkgs.t3code
      ];
      mounts = {
        readOnly = [
          "~/.config"
          {
            from = antigravityHooks;
            to = "~/.gemini/config/hooks.json";
          }
        ];
        readWrite = [ ];
        # App data the agent has no use for: the browsers' (cookies, saved passwords) and T3 Desktop's
        # backend state.
        # Only those under ~/.config: nothing else of the host's home is mounted.
        hide =
          map (dir: "~/${dir}") (lib.filter (lib.hasPrefix ".config/") osConfig.rem.agents.browserData)
          ++ [
            "~/.config/t3code-v2"
            "~/.config/t3code-backend-recovery"
          ];
      };
      # Session bus methods it may call (xdg-dbus-proxy --call rules); starting rem-apply is
      # always allowed.
      dbus.calls = [
        "org.freedesktop.Notifications=org.freedesktop.Notifications.*@/org/freedesktop/Notifications"
        "org.freedesktop.portal.Desktop=org.freedesktop.portal.OpenURI.OpenURI@/org/freedesktop/portal/desktop"
        "org.freedesktop.portal.Desktop=org.freedesktop.DBus.Introspectable.Introspect@/org/freedesktop/portal/desktop"
        # The desktop's appearance (dark or light, accent color) and the portals' versions, for
        # apps like Antigravity Desktop.
        "org.freedesktop.portal.Desktop=org.freedesktop.portal.Settings.*@/org/freedesktop/portal/desktop"
        "org.freedesktop.portal.Desktop=org.freedesktop.DBus.Properties.Get@/org/freedesktop/portal/desktop"
        # `systemctl --user list-units` and `status <unit>`: list units and read a unit's state.
        # Not Properties.GetAll on /org/freedesktop/systemd1 itself (what plain `status` asks):
        # the manager's properties include the whole session environment.
        "org.freedesktop.systemd1=org.freedesktop.systemd1.Manager.ListUnits@/org/freedesktop/systemd1"
        "org.freedesktop.systemd1=org.freedesktop.systemd1.Manager.ListUnitsFiltered@/org/freedesktop/systemd1"
        "org.freedesktop.systemd1=org.freedesktop.systemd1.Manager.ListUnitsByPatterns@/org/freedesktop/systemd1"
        "org.freedesktop.systemd1=org.freedesktop.systemd1.Manager.ListUnitsByNames@/org/freedesktop/systemd1"
        "org.freedesktop.systemd1=org.freedesktop.systemd1.Manager.GetUnit@/org/freedesktop/systemd1"
        "org.freedesktop.systemd1=org.freedesktop.systemd1.Manager.LoadUnit@/org/freedesktop/systemd1"
        "org.freedesktop.systemd1=org.freedesktop.DBus.Properties.Get@/org/freedesktop/systemd1/unit/*"
        "org.freedesktop.systemd1=org.freedesktop.DBus.Properties.GetAll@/org/freedesktop/systemd1/unit/*"
      ];
      hyprctl.queries = hyprctlQueries;
      # Files agent-sandbox-seed installs or merges into the sandbox's home.
      seed = {
        inherit claudeSettings;
        instructions = sandboxInstructions;
        antigravitySettings = antigravitySettingsFile;
      };
    }
  );
in
{
  options.rem.agents.sandbox = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = config.rem.agents.enable;
      defaultText = lib.literalExpression "config.rem.agents.enable";
      description = "Whether to set up the agent sandbox, a second T3 Code environment. On with the coding agents.";
    };
    name = lib.mkOption {
      type = lib.types.str;
      default = "${osConfig.networking.hostName}-sandbox";
      defaultText = lib.literalExpression ''"''${osConfig.networking.hostName}-sandbox"'';
      description = "The sandbox's name: its environment in T3 Code and its services' descriptions.";
    };
    menuName = lib.mkOption {
      type = lib.types.str;
      default = "Antigravity (sandbox)";
      description = "The app menu's name for Antigravity Desktop, which only runs inside the sandbox.";
    };
    menuComment = lib.mkOption {
      type = lib.types.str;
      default = "Antigravity Desktop inside the agent sandbox";
      description = "The app menu's description for Antigravity Desktop.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [
      agent-sandbox
      rem-cli # also in home/base.nix; listed so this module stands alone
      pkgs.zed-editor
    ];

    # Antigravity Desktop, always inside the sandbox (it is not installed on the host). Also opens
    # its antigravity:// login links: a second copy hands them to the running one.
    xdg.desktopEntries.antigravity-sandbox = {
      name = cfg.menuName;
      comment = cfg.menuComment;
      exec = "${lib.getExe agent-sandbox} --config ${sandboxConfig} agent-sandbox-seed antigravity %U";
      icon = "${agent-sandbox.antigravity-hub}/share/icons/hicolor/512x512/apps/antigravity.png";
      categories = [ "Development" ];
      mimeType = [ "x-scheme-handler/antigravity" ];
      settings.StartupWMClass = "Antigravity";
    };
    xdg.mimeApps.defaultApplications."x-scheme-handler/antigravity" = [
      "antigravity-sandbox.desktop"
    ];

    # Home Manager's activation (sd-switch) restarts the user units that changed, so a new sandbox
    # takes effect on switch.
    systemd.user.sockets.agent-sandbox = {
      Unit.Description = "T3 Code sandbox environment (${cfg.name})";
      Socket = {
        ListenStream = "127.0.0.1:3774";
        Service = "agent-sandbox-proxy.service";
      };
      Install.WantedBy = [ "sockets.target" ];
    };

    systemd.user.services.agent-sandbox-proxy = {
      Unit = {
        Description = "Forward T3 connections to the sandboxed server; exit when idle";
        Requires = [ "agent-sandbox-server.service" ];
        After = [ "agent-sandbox-server.service" ];
      };
      Service.ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd --exit-idle-time=10min 127.0.0.1:${toString serverPort}";
    };

    systemd.user.services.agent-sandbox-server = {
      Unit = {
        Description = "T3 Code server inside the agent sandbox";
        Documentation = [
          "file://${osConfig.rem.paths.resolved.rem}/home/agent-sandbox.nix"
        ];
        Wants = [ "agent-vm.socket" ];
        After = [ "agent-vm.socket" ];
        # Stops together with the proxy, its only user.
        StopWhenUnneeded = true;
      };
      Service = {
        ExecStart = "${lib.getExe agent-sandbox} --config ${sandboxConfig} agent-sandbox-seed t3 serve --host 127.0.0.1 --port ${toString serverPort} --no-browser";
        # Ready once the port accepts connections, so the proxy's first connection succeeds.
        ExecStartPost = "${pkgs.bash}/bin/bash -c 'for i in $(${pkgs.coreutils}/bin/seq 300); do (exec 3<>/dev/tcp/127.0.0.1/${toString serverPort}) 2>/dev/null && exit 0; ${pkgs.coreutils}/bin/sleep 0.2; done; exit 1'";
        # The server prints pairing details on stdout; keep them out of the journal.
        StandardOutput = "null";
      };
    };

    systemd.user.services.rem-apply = {
      Unit = {
        Description = "Review the agent's last commit and switch to it after the user approves";
        # The switch and Home Manager activation it runs may change this unit; restarting it would kill
        # the run in progress.
        X-RestartIfChanged = false;
      };
      Service = {
        Type = "oneshot";
        ExecStart = "${agent-sandbox}/bin/rem-apply-ui";
        TimeoutStartSec = "1h";
      };
    };

    systemd.user.sockets.agent-vm = {
      Unit.Description = "VM control socket for the agent sandbox";
      Socket = {
        ListenStream = "%t/agent-vm/vm.sock";
        DirectoryMode = "0700";
        SocketMode = "0600";
      };
      Install.WantedBy = [ "sockets.target" ];
    };

    systemd.user.services.agent-vm = {
      Unit = {
        Description = "VM control daemon for the agent sandbox";
        Requires = [ "agent-vm.socket" ];
        After = [ "agent-vm.socket" ];
      };
      Service = {
        ExecStart = "${agent-sandbox}/bin/agent-vmd";
        Environment = [
          "AGENT_VMD_VM_PORT=${rem-cli.vmPort}"
          "PATH=${
            lib.makeBinPath [
              rem-cli
              pkgs.libnotify
            ]
          }:/run/current-system/sw/bin"
        ];
      };
    };
  };
}
