# "desktop-aislado": a bubblewrap sandbox for coding agents, used as a second T3 Code environment.
# The agent runs as marco but sees a private $HOME plus ~/nixos-config and ~/Descargas (rw) and
# ~/.config (ro); no sudo (no_new_privs), filtered D-Bus. Builds go through the shared nix-daemon.
#
# T3 connects to 127.0.0.1:3774 (socket activation): the first connection starts the T3 server
# inside the sandbox, and it stops 10 minutes after the last connection closes.
# Pair the T3 app once with `t3 pair` run inside the sandbox (port 3775 -> 3774 in the link).
#
# Applying a NixOS change from the sandbox: `nixos-apply` starts the user service of the same name
# (the only systemd call the D-Bus filter lets through). It builds the configuration inside the
# sandbox, shows the package diff in Konsole and asks the user, then switches with sudo (password
# in the KDE dialog).
{
  config,
  pkgs,
  agentT3code, # from modules/agents.nix
  ...
}:

let
  serverPort = 3775; # inside, behind the socket on 3774
  applyUnitPath = "/org/freedesktop/systemd1/unit/nixos_2dapply_2eservice";

  # Prepares the system generation without applying it. Used on the host and in the sandbox.
  nixosBuild = pkgs.writeShellApplication {
    name = "nixos-build";
    runtimeInputs = [ pkgs.nh ];
    text = ''
      cd "''${NH_FLAKE:-$HOME/nixos-config}"
      echo ">>> nix fmt" && nix fmt
      echo ">>> nix flake check" && nix flake check
      echo ">>> nh os build" && nh os build
    '';
  };

  # Instructions only the sandboxed Claude reads (user-level CLAUDE.md in the sandbox $HOME).
  sandboxInstructions = pkgs.writeText "CLAUDE.md" ''
    # Sandbox environment (`desktop-aislado`)

    You run inside a bubblewrap sandbox on the user's NixOS PC `desktop`, defined in
    `~/nixos-config/modules/agent-sandbox.nix`.

    - `$HOME` is private. The only real user files are `~/nixos-config` and `~/Descargas`
      (read-write) and `~/.config` (read-only).
    - There is no root: `sudo` and `nh os switch` cannot work here. Don't try them.
    - Links you open (`xdg-open`) open in the user's browser outside the sandbox.
    - If these limits stop you from finishing a task, tell the user what is blocked and why. Don't
      look for a way around them.

    ## Applying NixOS changes

    1. Run `nixos-build` (formats, checks and builds the configuration).
    2. Summarize for the user what changes and why.
    3. Run `nixos-apply`. The user reviews the package diff in a Konsole window and types the
       password; the command waits and prints the result. If the user cancels, ask what to change
       instead of retrying.
  '';

  # Same Claude Code preferences as on the host (programs.claude-code in modules/agents.nix).
  claudeSettings = pkgs.writeText "claude-settings.json" (
    builtins.toJSON config.home-manager.users.marco.programs.claude-code.settings
  );

  # Inside the sandbox: ask the host to apply the configuration and wait for the result.
  nixosApplyClient = pkgs.writeShellApplication {
    name = "nixos-apply";
    runtimeInputs = [
      pkgs.systemd
      pkgs.gawk
    ];
    text = ''
      since=$(date '+%Y-%m-%d %H:%M:%S')
      busctl --user call org.freedesktop.systemd1 ${applyUnitPath} \
        org.freedesktop.systemd1.Unit Start s replace >/dev/null
      echo "Waiting for the user to review and approve the change in Konsole..."
      journalctl --user -u nixos-apply.service --since "$since" -f -o cat |
        awk '{ print } /^nixos-apply: RESULT=/ { exit }'
    '';
  };

  sandboxBin = pkgs.symlinkJoin {
    name = "agent-sandbox-bin";
    paths = [
      nixosBuild
      nixosApplyClient
      agentT3code
    ];
  };

  # Runs a command inside the sandbox: agent-sandbox <command> [args...]
  agentSandbox = pkgs.writeShellApplication {
    name = "agent-sandbox";
    runtimeInputs = with pkgs; [
      bubblewrap
      xdg-dbus-proxy
      coreutils
    ];
    text = ''
      U=$HOME
      R=''${XDG_RUNTIME_DIR:?}
      SBX_HOME=$U/.local/share/agent-sandbox/home
      mkdir -p "$SBX_HOME" "$R/agent-sandbox"
      bus="$R/agent-sandbox/bus-$$"

      # Filtered session bus. Calls are allowed one method at a time.
      xdg-dbus-proxy "''${DBUS_SESSION_BUS_ADDRESS:-unix:path=$R/bus}" "$bus" --filter \
        --talk=org.kde.KWin \
        --talk=org.kde.KWin.ScreenShot2 \
        --talk=org.kde.plasmashell \
        --talk=org.freedesktop.Notifications \
        --call='org.freedesktop.systemd1=org.freedesktop.systemd1.Unit.Start@${applyUnitPath}' \
        --call='org.freedesktop.portal.Desktop=org.freedesktop.portal.OpenURI.OpenURI@/org/freedesktop/portal/desktop' \
        --call='org.freedesktop.portal.Desktop=org.freedesktop.DBus.Introspectable.Introspect@/org/freedesktop/portal/desktop' \
        --own=org.kde.spectacle \
        --own='org.kde.spectacle.*' &
      proxy_pid=$!
      trap 'kill $proxy_pid 2>/dev/null; rm -f "$bus"' EXIT
      for _ in $(seq 50); do [ -S "$bus" ] && break; sleep 0.1; done

      args=(
        --unshare-all --share-net --die-with-parent
        --proc /proc --dev /dev --tmpfs /tmp
        --ro-bind /nix/store /nix/store
        --ro-bind /nix/var/nix/daemon-socket /nix/var/nix/daemon-socket
        --ro-bind /nix/var/nix/profiles /nix/var/nix/profiles
        --symlink /nix/var/nix/profiles/system /run/current-system
        --ro-bind /etc /etc
        --ro-bind /sys /sys
        --ro-bind /bin /bin --ro-bind /usr /usr --ro-bind /lib64 /lib64
        --ro-bind-try /run/opengl-driver /run/opengl-driver
        --ro-bind-try /run/opengl-driver-32 /run/opengl-driver-32
        --ro-bind /var/log/journal /var/log/journal
        --dev-bind /dev/dri /dev/dri
      )
      for d in /dev/nvidia*; do args+=(--dev-bind "$d" "$d"); done
      args+=(
        # Home: private dir, plus the repo and Descargas (rw) and ~/.config (ro, Brave hidden).
        --bind "$SBX_HOME" "$U"
        --bind "$U/nixos-config" "$U/nixos-config"
        --bind "$U/Descargas" "$U/Descargas"
        --ro-bind "$U/.config" "$U/.config"
        --tmpfs "$U/.config/BraveSoftware"
        # Runtime dir: only Wayland, PipeWire and the filtered bus.
        --tmpfs "$R" --chmod 0700 "$R"
        --ro-bind-try "$R/''${WAYLAND_DISPLAY:-wayland-0}" "$R/''${WAYLAND_DISPLAY:-wayland-0}"
        --ro-bind-try "$R/pipewire-0" "$R/pipewire-0"
        --ro-bind-try "$R/pulse" "$R/pulse"
        --ro-bind "$bus" "$R/bus"
        --clearenv
        --setenv HOME "$U" --setenv USER "$USER" --setenv LOGNAME "$USER"
        --setenv PATH "${sandboxBin}/bin:/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin"
        --setenv XDG_RUNTIME_DIR "$R"
        --setenv WAYLAND_DISPLAY "''${WAYLAND_DISPLAY:-wayland-0}"
        --setenv XDG_SESSION_TYPE wayland --setenv QT_QPA_PLATFORM wayland
        --setenv DBUS_SESSION_BUS_ADDRESS "unix:path=$R/bus"
        --setenv NIXOS_XDG_OPEN_USE_PORTAL 1
        --setenv NIX_REMOTE daemon
        --setenv NIX_PATH "''${NIX_PATH:-nixpkgs=flake:nixpkgs}"
        --setenv NH_FLAKE "$U/nixos-config"
        --setenv T3CODE_ENVIRONMENT_LABEL desktop-aislado
        --setenv LANG "''${LANG:-C.UTF-8}"
        --setenv TERM "''${TERM:-xterm-256color}"
        --chdir "$U/nixos-config"
      )
      bwrap "''${args[@]}" "$@"
    '';
  };

  # Before the server starts: apply the host's Claude preferences (keeping keys changed inside)
  # and the sandbox instructions.
  seedSandbox = pkgs.writeShellApplication {
    name = "agent-sandbox-seed";
    runtimeInputs = [
      pkgs.jq
      pkgs.coreutils
    ];
    text = ''
      dir=$HOME/.local/share/agent-sandbox/home/.claude
      mkdir -p "$dir"
      [ -s "$dir/settings.json" ] || echo '{}' >"$dir/settings.json"
      jq -s '.[0] * .[1]' "$dir/settings.json" ${claudeSettings} >"$dir/settings.json.new"
      mv "$dir/settings.json.new" "$dir/settings.json"
      install -m 644 ${sandboxInstructions} "$dir/CLAUDE.md"
    '';
  };

  # Host side of nixos-apply, shown in Konsole: build in the sandbox, show the diff, ask, switch.
  applyUi = pkgs.writeShellApplication {
    name = "nixos-apply-ui";
    runtimeInputs = with pkgs; [
      git
      coreutils
      systemd
    ];
    text = ''
      result_file=$1
      repo=$HOME/nixos-config
      echo cancelled >"$result_file"

      echo "Building the configuration inside the sandbox..."
      # Same package diff as nixos-build; the generation shown is the one that gets applied.
      if ! ${agentSandbox}/bin/agent-sandbox nh os build --out-link "$repo/result"; then
        echo failed >"$result_file"
        read -rp "Build failed. Press Enter to close." _
        exit 1
      fi
      out=$(readlink -f "$repo/result")
      case "$out" in
        /nix/store/*-nixos-system-*) ;;
        *) echo failed >"$result_file"; read -rp "Unexpected build output. Press Enter." _; exit 1 ;;
      esac

      echo
      echo "Uncommitted changes in ~/nixos-config:"
      git -C "$repo" --no-pager diff --stat HEAD

      while true; do
        echo
        read -rn1 -p "[a] Apply   [z] Review in Zed   [c] Cancel: " choice
        echo
        case "$choice" in
          a | A)
            # One sudo call, so the password dialog shows the whole command.
            if sudo -A ${pkgs.bash}/bin/bash -c \
              '${config.nix.package}/bin/nix-env -p /nix/var/nix/profiles/system --set "$1" && "$1"/bin/switch-to-configuration switch' \
              nixos-apply "$out"; then
              echo applied >"$result_file"
            else
              echo failed >"$result_file"
            fi
            read -rp "Done. Press Enter to close." _
            exit 0
            ;;
          # Own scope: processes left in this service are killed when it ends. Without
          # --foreground, zeditor reuses a running Zed instead of refusing to start.
          z | Z)
            systemd-run --user --scope --collect --quiet \
              ${pkgs.zed-editor}/bin/zeditor "$repo" >/dev/null 2>&1 || true
            ;;
          c | C) exit 0 ;;
        esac
      done
    '';
  };

  applyService = pkgs.writeShellApplication {
    name = "nixos-apply-service";
    runtimeInputs = [
      pkgs.kdePackages.konsole
      pkgs.coreutils
    ];
    text = ''
      result_file=$(mktemp)
      trap 'rm -f "$result_file"' EXIT
      echo "nixos-apply: waiting for the user in Konsole"
      konsole --separate -e ${applyUi}/bin/nixos-apply-ui "$result_file" || true
      echo "nixos-apply: RESULT=$(cat "$result_file")"
    '';
  };
in
{
  environment.systemPackages = [
    agentSandbox
    nixosBuild
  ];

  home-manager.users.marco.home.packages = [ pkgs.zed-editor ];

  systemd.user.sockets.agent-sandbox = {
    description = "T3 Code sandbox environment (desktop-aislado)";
    unitConfig.ConditionUser = "marco";
    wantedBy = [ "sockets.target" ];
    listenStreams = [ "127.0.0.1:3774" ];
    socketConfig.Service = "agent-sandbox-proxy.service";
  };

  systemd.user.services.agent-sandbox-proxy = {
    description = "Forward T3 connections to the sandboxed server; exit when idle";
    requires = [ "agent-sandbox-server.service" ];
    after = [ "agent-sandbox-server.service" ];
    serviceConfig.ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd --exit-idle-time=10min 127.0.0.1:${toString serverPort}";
  };

  systemd.user.services.agent-sandbox-server = {
    description = "T3 Code server inside the agent sandbox";
    # Stops together with the proxy, its only user.
    unitConfig.StopWhenUnneeded = true;
    serviceConfig = {
      ExecStartPre = "${seedSandbox}/bin/agent-sandbox-seed";
      ExecStart = "${agentSandbox}/bin/agent-sandbox t3 serve --host 127.0.0.1 --port ${toString serverPort} --no-browser";
      # Ready once the port accepts connections, so the proxy's first connection succeeds.
      ExecStartPost = "${pkgs.bash}/bin/bash -c 'for i in $(seq 300); do (exec 3<>/dev/tcp/127.0.0.1/${toString serverPort}) 2>/dev/null && exit 0; sleep 0.2; done; exit 1'";
      # The server prints pairing details on stdout; keep them out of the journal.
      StandardOutput = "null";
    };
  };

  systemd.user.services.nixos-apply = {
    description = "Build ~/nixos-config in the sandbox and switch to it after the user approves";
    # The switch it runs may change this unit; restarting it would kill the run in progress.
    restartIfChanged = false;
    path = [ "/run/wrappers" ]; # sudo
    environment.SUDO_ASKPASS = "/run/current-system/sw/bin/agent-askpass"; # modules/agents.nix
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${applyService}/bin/nixos-apply-service";
      TimeoutStartSec = "1h";
    };
  };
}
