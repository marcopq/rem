# "desktop-aislado": a bubblewrap sandbox for coding agents, used as a second T3 Code environment.
# The agent runs as marco but sees a private $HOME and ~/.config (ro, minus app data); no sudo
# (no_new_privs), filtered D-Bus and Wayland, read-only hyprctl. Builds go through the shared
# nix-daemon.
#
# ~/nixos-config inside is the agent's own clone (in its private $HOME); the user's repo is
# mounted read-only as its `origin`. Nothing on the host ever runs in a tree the agent can write.
#
# T3 connects to 127.0.0.1:3774 (socket activation): the first connection starts the T3 server
# inside the sandbox, and it stops 10 minutes after the last connection closes.
# Pair the T3 app once with `t3 pair` run inside the sandbox (port 3775 -> 3774 in the link).
#
# Applying a config change: `nixos-apply` (inside) starts the user service of the same name. On the
# host it copies the agent's last commit into the user's repo as branch `agente` (git bundle),
# builds exactly that commit (system and Home Manager) in a minimal sandbox and asks the user in an
# Omarchy notification (review in Zed with a summary of installed programs, apply, cancel).
# Applying a system change needs the password (Omarchy's polkit prompt), a Home Manager change does
# not; afterwards `main` fast-forwards to `agente`.
#
# A Home Manager module, so the sandbox and its T3 and agents update without the password.
{
  config,
  pkgs,
  inputs,
  hostName, # from flake.nix
  agentT3code, # from home/agents.nix
  antigravitySettingsFile, # from home/agents.nix
  antigravityHooks, # from home/agents.nix
  ...
}:

let
  serverPort = 3775; # inside, behind the socket on 3774
  applyUnitPath = "/org/freedesktop/systemd1/unit/nixos_2dapply_2eservice";
  # The user's commands; rem-build runs on the host and in the sandbox.
  rem-cli = (import ../pkgs { inherit pkgs inputs hostName; }).rem-cli;
  hostRepoInside = rem-cli.hostRepoInside; # the user's repo, read-only, inside the sandbox
  agentRepoInBuild = "/run/agent-repo"; # the agent's clone, read-only, inside the build sandbox

  # Instructions for the sandboxed agents: Claude reads ~/.claude/CLAUDE.md, Gemini (Antigravity,
  # through T3) ~/.gemini/AGENTS.md, both in the sandbox $HOME.
  sandboxInstructions = pkgs.writeText "AGENTS.md" ''
    # Sandbox environment (`desktop-aislado`)

    You run inside a bubblewrap sandbox on the user's NixOS PC `desktop`, defined in
    `~/nixos-config/home/agent-sandbox.nix`.

    - `$HOME` is private. `~/nixos-config` is your own clone of the user's config; its `origin` is
      the user's real repo (read-only, `${hostRepoInside}`).
    - The only other real user files are `~/.config` (read-only). The user sends you files as
      attachments in T3; files you leave in your `$HOME` the user can open from the host (tell
      them the path).
    - There is no root and `$HOME` is private: `sudo`, `nh os switch` and `nh home switch` cannot
      work here. Don't try them.
    - Links you open (`xdg-open`) open in the user's browser outside the sandbox.
    - `screenshot [all|<monitor>]` takes a screenshot of the user's screen and prints where it
      saved it (`~/tmp/…`); the user gets a notification each time. Take one only when you need
      to see the screen. `~/tmp` is cleared of files older than a day when the sandbox starts.
    - `hyprctl` is read-only here: queries (`clients`, `monitors`, `workspaces`, `activewindow`,
      `activeworkspace`, `configerrors`, `getoption`) work; actions (`dispatch`, `keyword`,
      `reload`, ...) are refused. Ask the user to do those.
    - If these limits stop you from finishing a task, tell the user what is blocked and why. Don't
      look for a way around them.

    ## Changing the NixOS configuration

    Changes in `os/` are applied to the system (root), changes in `home/` with Home Manager.

    1. Start with `git pull --rebase`, so you work on the user's latest config.
    2. Make the change and run `rem-build` (formats, checks and builds the configuration).
    3. Commit it. `nixos-apply` only applies committed changes.
    4. Summarize for the user what changes and why.
    5. Run `nixos-apply`. The user reviews the change (a notification, then Zed), may edit it, and
       types the password if the system changes (not for `home/`-only changes); the command waits
       and prints the result. If the user cancels, ask what to change instead of retrying. If it was
       applied, run `git pull --rebase` (it picks up any edits the user made).
    6. Applying restarts this sandbox's server when the change touches the sandbox (often: a new
       agent version), which interrupts your turn. If `nixos-apply` was interrupted, don't run it
       again: read its result with
       `journalctl --user -q -o cat SYSLOG_IDENTIFIER=nixos-apply-ui --since -1h`.

    Pushing to GitHub is done by the user outside the sandbox.
  '';

  # Same Claude Code preferences as on the host (programs.claude-code in home/agents.nix).
  claudeSettings = pkgs.writeText "claude-settings.json" (
    builtins.toJSON config.programs.claude-code.settings
  );

  # Inside the sandbox, before the T3 server: apply the host's Claude preferences (keeping keys
  # changed inside), the sandbox instructions for Claude and Gemini, and clone the repo the first
  # time.
  # Usage: agent-sandbox-seed <command> [args...]
  seedSandbox = pkgs.writeShellApplication {
    name = "agent-sandbox-seed";
    runtimeInputs = with pkgs; [
      jq
      coreutils
      git
    ];
    text = ''
      dir=$HOME/.claude
      mkdir -p "$dir"
      [ -s "$dir/settings.json" ] || echo '{}' >"$dir/settings.json"
      if jq -s '.[0] * .[1]' "$dir/settings.json" ${claudeSettings} >"$dir/settings.json.new"; then
        mv "$dir/settings.json.new" "$dir/settings.json"
      else
        echo "agent-sandbox-seed: invalid ~/.claude/settings.json, left as is" >&2
      fi
      install -m 644 ${sandboxInstructions} "$dir/CLAUDE.md"
      install -D -m 644 ${sandboxInstructions} "$HOME/.gemini/AGENTS.md"

      agy_dir=$HOME/.gemini/antigravity-cli
      mkdir -p "$agy_dir"
      [ -s "$agy_dir/settings.json" ] || echo '{}' >"$agy_dir/settings.json"
      if jq -s '.[0] * .[1]' "$agy_dir/settings.json" ${antigravitySettingsFile} >"$agy_dir/settings.json.new"; then
        chmod 600 "$agy_dir/settings.json.new"
        mv -f "$agy_dir/settings.json.new" "$agy_dir/settings.json"
      else
        rm -f "$agy_dir/settings.json.new"
        echo "agent-sandbox-seed: invalid ~/.gemini/antigravity-cli/settings.json, left as is" >&2
      fi

      # --no-hardlinks: hard-linked objects would let the clone write into the user's repo.
      if [ ! -e "$HOME/nixos-config/.git" ]; then
        git clone --quiet --no-hardlinks ${hostRepoInside} "$HOME/nixos-config"
      fi
      exec "$@"
    '';
  };

  # Inside the sandbox: ask the host to apply the last commit and wait for the result.
  # Exit status: 0 applied, 1 failed, 2 cancelled by the user.
  nixosApplyClient = pkgs.writeShellApplication {
    name = "nixos-apply";
    runtimeInputs = with pkgs; [
      systemd
      git
      coreutils
    ];
    text = ''
      cd "$HOME/nixos-config"
      if [ -n "$(git status --porcelain)" ]; then
        echo "Uncommitted changes: commit them first; nixos-apply applies the last commit." >&2
        exit 1
      fi
      # Put the agent's commits on top of the user's latest main, in case it did not pull.
      git fetch --quiet origin
      if ! git merge-base --is-ancestor origin/main HEAD; then
        if git rebase --quiet origin/main; then
          echo "Rebased your commits onto the user's new commits in main."
        else
          git rebase --abort
          echo "Your commits conflict with new commits in the user's main:" \
            "run 'git pull --rebase', resolve the conflicts and rem-build again." >&2
          exit 1
        fi
      fi

      # The start job ends when the service does, even if it is killed, so this cannot hang.
      # (The unit's own properties are lost when systemd unloads it after a successful run.)
      since=$(date +%s)
      job=$(busctl --user call org.freedesktop.systemd1 ${applyUnitPath} \
        org.freedesktop.systemd1.Unit Start s replace | cut -d'"' -f2)
      echo "Waiting for the user to review and approve the change..."
      while busctl --user get-property org.freedesktop.systemd1 "$job" \
        org.freedesktop.systemd1.Job State >/dev/null 2>&1; do
        sleep 2
      done
      sleep 1 # let the journal catch up

      output=$(journalctl --user -q -o cat SYSLOG_IDENTIFIER=nixos-apply-ui --since "@$since" || true)
      grep -v '^RESULT=' <<<"$output" || true
      case "$(grep '^RESULT=' <<<"$output" | tail -n 1)" in
        RESULT=applied) echo "Applied." ;;
        RESULT=cancelled) echo "The user cancelled." && exit 2 ;;
        *) echo "Failed (details above)." && exit 1 ;;
      esac
    '';
  };

  # Screenshots for the sandbox, taken on the host: the sandbox's Wayland proxy has no screen
  # capture, and the screenshot portal saves into the host's runtime dir, next to Hyprland's
  # sockets. A request names the whole screen ("all") or one monitor; the PNG goes to the agent's
  # ~/tmp and a notification tells the user. Usage: agent-screenshotd <socket> <dir>
  # E501: the store paths below are longer than a line.
  screenshotDaemon =
    pkgs.writers.writePython3Bin "agent-screenshotd"
      {
        flakeIgnore = [ "E501" ];
      }
      ''
        import re
        import socketserver
        import subprocess
        import sys
        import time

        path, directory = sys.argv[1], sys.argv[2]
        GRIM = "${pkgs.grim}/bin/grim"
        NOTIFY = "${pkgs.libnotify}/bin/notify-send"
        MONITOR = re.compile(rb"[A-Za-z0-9-]{1,32}")


        class Handler(socketserver.BaseRequestHandler):
            def handle(self):
                target = self.request.recv(64).strip()
                if target != b"all" and not MONITOR.fullmatch(target):
                    self.request.sendall(b"error: name a monitor or 'all'")
                    return
                name = time.strftime("captura-%Y%m%d-%H%M%S.png")
                output = [] if target == b"all" else ["-o", target.decode()]
                grim = subprocess.run(
                    [GRIM, *output, f"{directory}/{name}"],
                    capture_output=True,
                )
                if grim.returncode != 0:
                    self.request.sendall(b"error: " + grim.stderr[:200])
                    return
                subprocess.run([
                    NOTIFY, "--urgency=low",
                    "--app-name=Agente aislado",
                    "El agente del contenedor hizo una captura", name,
                ])
                self.request.sendall(f"~/tmp/{name}".encode())


        socketserver.UnixStreamServer(path, Handler).serve_forever()
      '';

  # Inside the sandbox: screenshot [all|<monitor>] prints the file it saved.
  screenshotClient = pkgs.writers.writePython3Bin "screenshot" { } ''
    import os
    import socket
    import sys

    target = sys.argv[1] if len(sys.argv) > 1 else "all"
    with socket.socket(socket.AF_UNIX) as s:
        s.connect(os.environ["XDG_RUNTIME_DIR"] + "/screenshot.sock")
        s.sendall(target.encode())
        reply = s.recv(4096).decode()
    print(reply)
    sys.exit(1 if reply.startswith("error") else 0)
  '';

  sandboxBin = pkgs.symlinkJoin {
    name = "agent-sandbox-bin";
    paths = [
      rem-cli
      nixosApplyClient
      seedSandbox
      agentT3code
      screenshotClient
    ];
  };

  # Read-only hyprctl for the sandbox, run on the host: listens on its own socket and passes a
  # request to Hyprland's only if it is one of a few queries. Anything else (dispatch, keyword,
  # reload, batches) never reaches Hyprland: dispatch can run any program outside the sandbox.
  # Usage: hyprctl-readonly <hyprland socket> <socket to create>
  hyprctlReadonly = pkgs.writers.writePython3Bin "hyprctl-readonly" { } ''
    import re
    import socket
    import socketserver
    import sys

    real, path = sys.argv[1], sys.argv[2]

    # hyprctl sends one request per connection: "<flags>/<command> [arg]",
    # e.g. "j/clients" or "/getoption misc:vrr". Only the j (JSON) flag.
    QUERIES = "clients|monitors|workspaces|activewindow|activeworkspace"
    ALLOWED = re.compile(
        rb"j?/(?:(?:" + QUERIES.encode() + rb"|configerrors)"
        rb"|getoption [A-Za-z0-9:._-]{1,100})"
    )


    class Handler(socketserver.BaseRequestHandler):
        def handle(self):
            request = self.request.recv(8192)
            if not ALLOWED.fullmatch(request):
                self.request.sendall(b"agent-sandbox: hyprctl is read-only here")
                return
            with socket.socket(socket.AF_UNIX) as hyprland:
                hyprland.connect(real)
                hyprland.sendall(request)
                while chunk := hyprland.recv(65536):
                    self.request.sendall(chunk)


    socketserver.ThreadingUnixStreamServer(path, Handler).serve_forever()
  '';

  # Runs a command inside the sandbox: agent-sandbox [--build] <command> [args...]
  # --build: minimal sandbox used by nixos-apply on the host: no D-Bus, display or GPU, an empty
  # $HOME (plus a build cache), the user's repo and the agent's clone read-only.
  agentSandbox = pkgs.writeShellApplication {
    name = "agent-sandbox";
    runtimeInputs = with pkgs; [
      bubblewrap
      xdg-dbus-proxy
      wayland-proxy-virtwl
      coreutils
    ];
    text = ''
      U=$HOME
      R=''${XDG_RUNTIME_DIR:?}
      SBX_HOME=$U/.local/share/agent-sandbox/home

      args=(
        --unshare-all --share-net --die-with-parent
        --proc /proc --dev /dev --tmpfs /tmp
        --ro-bind /nix/store /nix/store
        --ro-bind /nix/var/nix/daemon-socket /nix/var/nix/daemon-socket
        --ro-bind /nix/var/nix/profiles /nix/var/nix/profiles
        --symlink /nix/var/nix/profiles/system /run/current-system
        --ro-bind /etc /etc
        --ro-bind /bin /bin --ro-bind /usr /usr --ro-bind /lib64 /lib64
        --clearenv
        --setenv HOME "$U" --setenv USER "$USER" --setenv LOGNAME "$USER"
        --setenv NIX_REMOTE daemon
        --setenv LANG "''${LANG:-C.UTF-8}"
      )

      if [ "''${1:-}" = --build ]; then
        shift
        mkdir -p "$U/.cache/nixos-apply"
        args+=(
          --new-session
          --tmpfs "$U"
          --bind "$U/.cache/nixos-apply" "$U/.cache"
          --ro-bind "$U/nixos-config" "$U/nixos-config"
          --ro-bind-try "$SBX_HOME/nixos-config" ${agentRepoInBuild}
          --setenv PATH "${pkgs.git}/bin:/run/current-system/sw/bin"
          --chdir /
        )
        exec bwrap "''${args[@]}" "$@"
      fi

      # Home Manager's packages (claude, mcp-nixos, ...) are in the real $HOME's profile, hidden
      # inside: use the current generation's store path instead.
      hm_path=$(readlink -f "$U/.local/state/home-manager/gcroots/current-home")/home-path

      mkdir -p "$SBX_HOME/.gemini/config" "$R/agent-sandbox"
      bus="$R/agent-sandbox/bus-$$"

      # Filtered session bus, one method at a time. No --talk: talking to a name opens every
      # object of the process that owns it (e.g. the shell's own interfaces).
      xdg-dbus-proxy "''${DBUS_SESSION_BUS_ADDRESS:-unix:path=$R/bus}" "$bus" --filter \
        --call='org.freedesktop.Notifications=org.freedesktop.Notifications.*@/org/freedesktop/Notifications' \
        --call='org.freedesktop.systemd1=org.freedesktop.systemd1.Unit.Start@${applyUnitPath}' \
        --call='org.freedesktop.systemd1=org.freedesktop.DBus.Properties.Get@/org/freedesktop/systemd1/job/*' \
        --call='org.freedesktop.portal.Desktop=org.freedesktop.portal.OpenURI.OpenURI@/org/freedesktop/portal/desktop' \
        --call='org.freedesktop.portal.Desktop=org.freedesktop.DBus.Introspectable.Introspect@/org/freedesktop/portal/desktop' &
      proxy_pid=$!

      # Wayland through a proxy that passes only the basic protocols (windows, clipboard, the
      # user's input). Hyprland offers any directly connected client privileged ones too (virtual
      # keyboard and pointer, screen capture), which would let the agent type into the user's
      # windows or read the screen. No GPU buffers (dmabuf) through it.
      wl="$R/agent-sandbox/wayland-$$"
      wayland-proxy-virtwl --wayland-display="$wl" &
      wl_pid=$!

      # hyprctl through hyprctl-readonly (queries only), when running under Hyprland.
      sig=''${HYPRLAND_INSTANCE_SIGNATURE:-}
      hypr="$R/agent-sandbox/hypr-$$"
      hypr_pid=
      if [ -n "$sig" ] && [ -S "$R/hypr/$sig/.socket.sock" ]; then
        ${hyprctlReadonly}/bin/hyprctl-readonly "$R/hypr/$sig/.socket.sock" "$hypr" &
        hypr_pid=$!
      fi
      # ~/tmp inside: what the host leaves for the agent (screenshots). Files older than a day
      # go, so a second sandbox started meanwhile doesn't delete the first one's.
      mkdir -p "$SBX_HOME/tmp"
      find "$SBX_HOME/tmp" -mindepth 1 -mtime +0 -delete
      shot="$R/agent-sandbox/screenshot-$$"
      ${screenshotDaemon}/bin/agent-screenshotd "$shot" "$SBX_HOME/tmp" &
      shot_pid=$!

      trap 'kill $proxy_pid $wl_pid $hypr_pid $shot_pid 2>/dev/null; rm -f "$bus" "$wl" "$hypr" "$shot"' EXIT
      for _ in $(seq 50); do
        [ -S "$bus" ] && [ -S "$wl" ] && [ -S "$shot" ] && { [ -z "$hypr_pid" ] || [ -S "$hypr" ]; } && break
        sleep 0.1
      done

      args+=(
        --ro-bind /sys /sys
        --ro-bind-try /run/opengl-driver /run/opengl-driver
        --ro-bind-try /run/opengl-driver-32 /run/opengl-driver-32
        --ro-bind /var/log/journal /var/log/journal
        --dev-bind /dev/dri /dev/dri
      )
      for d in /dev/nvidia*; do args+=(--dev-bind "$d" "$d"); done
      args+=(
        # Home: private dir with the agent's clone, the user's repo as its origin (ro) and
        # ~/.config (ro). The user reaches this home from the host at $SBX_HOME.
        --bind "$SBX_HOME" "$U"
        --ro-bind "$U/nixos-config" ${hostRepoInside}
        --ro-bind "$U/.config" "$U/.config"
        --ro-bind ${antigravityHooks} "$U/.gemini/config/hooks.json"
      )
      # App data in ~/.config the agent has no use for (cookies, T3 Desktop's backend state).
      for d in BraveSoftware t3code-v2 t3code-backend-recovery; do
        if [ -d "$U/.config/$d" ]; then args+=(--tmpfs "$U/.config/$d"); fi
      done
      args+=(
        # Runtime dir: only the filtered Wayland, session bus and hyprctl, the screenshot socket,
        # and PipeWire.
        --tmpfs "$R" --chmod 0700 "$R"
        --ro-bind "$wl" "$R/wayland-0"
        --ro-bind-try "$R/pipewire-0" "$R/pipewire-0"
        --ro-bind-try "$R/pulse" "$R/pulse"
        --ro-bind "$bus" "$R/bus"
        --ro-bind "$shot" "$R/screenshot.sock"
      )
      if [ -n "$hypr_pid" ]; then
        args+=(
          --ro-bind "$hypr" "$R/hypr/$sig/.socket.sock"
          --setenv HYPRLAND_INSTANCE_SIGNATURE "$sig"
        )
      fi
      args+=(
        --setenv PATH "${sandboxBin}/bin:$hm_path/bin:/run/current-system/sw/bin"
        --setenv XDG_RUNTIME_DIR "$R"
        --setenv WAYLAND_DISPLAY wayland-0
        --setenv XDG_SESSION_TYPE wayland --setenv QT_QPA_PLATFORM wayland
        --setenv DBUS_SESSION_BUS_ADDRESS "unix:path=$R/bus"
        --setenv NIXOS_XDG_OPEN_USE_PORTAL 1
        --setenv NIX_PATH "''${NIX_PATH:-nixpkgs=flake:nixpkgs}"
        --setenv NH_FLAKE "$U/nixos-config"
        --setenv T3CODE_ENVIRONMENT_LABEL desktop-aislado
        --setenv TERM "''${TERM:-xterm-256color}"
        --chdir "$U"
      )
      bwrap "''${args[@]}" "$@"
    '';
  };

  # Root part of nixos-apply, run with pkexec: the same two steps nixos-rebuild switch ends with
  # (register the generation, activate it), with the running system's nix. systemd-run keeps it
  # going if the prompt or the session goes away. pkexec clears the environment: absolute paths.
  applySwitch = pkgs.writeShellScript "nixos-apply-switch" ''
    exec ${pkgs.systemd}/bin/systemd-run --collect --quiet --pipe --wait --service-type=exec \
      --unit=nixos-apply-switch ${pkgs.bash}/bin/bash -c \
      '/run/current-system/sw/bin/nix-env -p /nix/var/nix/profiles/system --set "$1" && exec "$1"/bin/switch-to-configuration switch' \
      nixos-apply-switch "$1"
  '';

  # Host side of nixos-apply (user service). Asks through Omarchy's notifications (buttons), shows
  # the summary and the change in Zed, and gets root through pkexec (Omarchy's polkit prompt). Ends
  # with a RESULT= line in the journal, where the client reads it with the rest of the output.
  applyUi = pkgs.writeShellApplication {
    name = "nixos-apply-ui";
    excludeShellChecks = [
      "SC2024" # the log is the user's, written by the user
      "SC2016" # the error notification's script expands its own arguments
    ];
    runtimeInputs = with pkgs; [
      git
      coreutils
      gnused
      gnugrep
      gawk
      systemd
      nix
      libnotify
    ];
    text = ''
      repo=$HOME/nixos-config
      state=$HOME/.local/state/nixos-apply
      wt=$state/review # the user's review checkout (git worktree of the user's repo)
      log=$state/log
      title="Cambios del agente"
      summary_file=$state/RESUMEN.md
      toplevel="nixosConfigurations.${hostName}.config.system.build.toplevel"
      activation="homeConfigurations.\"marco@${hostName}\".activationPackage"
      # Home Manager's current generation (the link its activation updates).
      home_current=$HOME/.local/state/home-manager/gcroots/current-home
      mkdir -p "$state"
      : >"$log"

      # Omarchy's notifications. Progress replaces the previous progress notification.
      notify_id=0
      notify() {
        notify_id=$(notify-send --app-name="$title" --print-id --replace-id="$notify_id" \
          "$@" "$title" "$body" 2>/dev/null) || notify_id=0
      }
      busy() { body=$1 notify --urgency=low; }
      # Opens Zed in its own scope: processes left in this service are killed when it ends.
      zed() { systemd-run --user --scope --collect --quiet ${pkgs.zed-editor}/bin/zeditor "$@" >/dev/null 2>&1 || true; }
      # Text from the agent's commits and the build: no control characters (terminal escapes).
      clean() { LC_ALL=C tr -d '\000-\010\013-\037\177'; }
      fail() {
        printf '%s\n' "$1"
        tail -n 40 "$log" | clean
        echo "RESULT=failed"
        # The log outlives the run; the button opens it, without keeping the agent waiting.
        cp "$log" "$state/error.log"
        systemd-run --user --collect --quiet ${pkgs.bash}/bin/bash -c '
          [ "$(notify-send --app-name="$1" --urgency=critical --wait --action=log="Ver registro" "$1" "$2")" = log ] &&
            exec ${pkgs.zed-editor}/bin/zeditor "$3"' nixos-apply-error "$title" "$1" "$state/error.log" || true
        exit 1
      }
      cleanup() {
        git -C "$repo" worktree remove --force "$wt" 2>/dev/null || true
        rm -f "$state/agente.bundle"
      }
      trap cleanup EXIT

      # Installed programs of a profile (the system's sw or Home Manager's home-path), as
      # "name version" lines.
      programs() {
        [ -e "$1" ] || return 0
        nix-store -q --references "$(readlink -f "$1")" | sed -E 's|^/nix/store/[a-z0-9]{32}-||' | awk '
          { name = $0; ver = ""
            if (match($0, /-[0-9]/)) { name = substr($0, 1, RSTART - 1); ver = substr($0, RSTART + 1) }
            sub(/-(bin|out|man|dev|lib|doc|info|data)$/, "", ver)
            print name, ver }' | sort -u
      }
      # Added, removed and changed programs between two profiles, at most 15 lines.
      program_changes() {
        awk '
          NR == FNR { old[$1] = $2; next }
          { new[$1] = $2 }
          END {
            for (p in new) if (!(p in old)) print "+ " p " " new[p]
            for (p in old) if (!(p in new)) print "− " p " " old[p]
            for (p in new) if ((p in old) && old[p] != new[p]) print "↻ " p " " old[p] " → " new[p]
          }' <(programs "$1") <(programs "$2") | sort -k2 | awk '
          NR <= 15 { print } END { if (NR > 15) print "… y " NR - 15 " más" }'
      }

      # Builds the system ($out) and Home Manager ($home_out) generations of the agent's commit.
      build() {
        local flake outs
        sha=$(git -C "$repo" rev-parse agente)
        flake="git+file://$repo?rev=$sha"
        busy "Construyendo el sistema…"
        outs=$(${agentSandbox}/bin/agent-sandbox --build nix build --no-link --print-out-paths \
          "$flake#$toplevel" "$flake#$activation" 2>>"$log") ||
          fail "La configuración del agente no se pudo construir."
        out=$(grep -E '^/nix/store/[a-z0-9]{32}-nixos-system-[^/]+$' <<<"$outs") ||
          fail "La construcción no devolvió una generación del sistema."
        home_out=$(grep -E '^/nix/store/[a-z0-9]{32}-home-manager-generation$' <<<"$outs") ||
          fail "La construcción no devolvió una generación de Home Manager."
      }

      # Writes the full summary to $summary_file (opened in Zed with the change) and a short one
      # to $body (the notification). $1: a note for the top of both, or empty.
      summary() {
        local commits files sensitive kernel_old kernel_new home_old changes system apps
        commits=$(git -C "$repo" log --format=%s main..agente | head -n 8 | cut -c1-100 | clean)
        files=$(git -C "$repo" diff --name-only main agente)
        sensitive=$(grep -E '^(\.mcp\.json|\.agents/|\.claude/|\.zed/|AGENTS\.md|CLAUDE\.md|home/agent-sandbox\.nix|home/agents\.nix|os/agents\.nix|pkgs/agent-guard/)' <<<"$files" | clean || true)
        home_old=$(readlink -f "$home_current" || true)
        {
          echo "# $title"
          echo
          [ -z "$1" ] || printf '_%s_\n\n' "$1"
          if [ -n "$sensitive" ]; then
            echo "**⚠ Cambia la configuración de agentes o de Zed:**"
            echo
            awk '{ print "- " $0 }' <<<"$sensitive"
            echo
          fi
          echo "## Commits"
          echo
          if [ -n "$commits" ]; then awk '{ print "- " $0 }' <<<"$commits"; else echo "(ninguno nuevo)"; fi
          echo
          echo "Archivos cambiados: $(grep -c . <<<"$files" || true)"
          echo
          echo "## Sistema"
          echo
          if [ "$out" = "$(readlink -f /run/current-system)" ]; then
            system="sin cambios"
            echo "Sin cambios."
          else
            system="cambia (pide contraseña)"
            changes=$(program_changes /run/current-system/sw "$out/sw" | clean)
            echo "''${changes:-Sin cambios de programas.}" | awk '{ print "    " $0 }'
            kernel_old=$(basename "$(dirname "$(readlink -f /run/current-system/kernel)")" | cut -d- -f2-)
            kernel_new=$(basename "$(dirname "$(readlink -f "$out/kernel")")" | cut -d- -f2-)
            if [ "$kernel_old" != "$kernel_new" ]; then
              echo
              echo "**Kernel:** ''${kernel_old#*-} → ''${kernel_new#*-}"
            fi
          fi
          echo
          echo "## Apps"
          echo
          if [ "$home_out" = "$home_old" ]; then
            apps="sin cambios"
            echo "Sin cambios."
          else
            apps="cambian"
            changes=$(program_changes "$home_old/home-path" "$home_out/home-path" | clean)
            echo "''${changes:-Sin cambios de programas.}" | awk '{ print "    " $0 }'
          fi
        } >"$summary_file"
        body="Sistema: $system. Apps: $apps."
        [ -z "$sensitive" ] || body+=" ⚠ Cambia la configuración de agentes."
        [ -z "$1" ] || body="$1 $body"
      }

      # Bring the agent's last commit into the user's repo (data only, through a bundle).
      ${agentSandbox}/bin/agent-sandbox --build \
        git -C ${agentRepoInBuild} bundle create - HEAD >"$state/agente.bundle" 2>>"$log" ||
        fail "No se pudo leer el repo del agente."
      git -C "$repo" -c transfer.fsckObjects=true fetch --quiet --no-tags --no-write-fetch-head \
        "$state/agente.bundle" +HEAD:refs/heads/agente 2>>"$log" ||
        fail "No se pudieron traer los cambios del agente."
      git -C "$repo" merge-base --is-ancestor main agente ||
        fail "El agente no partió de tu main actual: tiene que hacer 'git pull --rebase'."

      # Review checkout: main plus the agent's changes, uncommitted, so Zed shows them as changes.
      git -C "$repo" worktree remove --force "$wt" 2>/dev/null || true
      git -C "$repo" worktree prune
      git -C "$repo" worktree add --quiet --detach "$wt" main 2>>"$log"
      git -C "$wt" restore --source=agente --worktree -- .

      build
      summary ""
      while true; do
        # A notification that stays until answered. No default: applying needs the click on
        # "Aplicar"; closing the notification cancels.
        choice=$(notify-send --app-name="$title" --urgency=critical --wait \
          --action=review="Revisar en Zed" --action=apply="Aplicar" --action=cancel="Cancelar" \
          "$title" "$body" 2>>"$log") || choice=
        case "$choice" in
          apply)
            # Edits made in Zed become a commit on top of the agent's, then rebuild and ask again.
            git -C "$wt" add -A
            tree=$(git -C "$wt" write-tree)
            if [ "$tree" != "$(git -C "$repo" rev-parse 'agente^{tree}')" ]; then
              edit=$(git -C "$repo" commit-tree "$tree" -p agente -m "Edits made while reviewing the agent's change")
              git -C "$repo" update-ref refs/heads/agente "$edit"
              build
              summary "Incluye tus cambios hechos en Zed."
              continue
            fi
            break
            ;;
          review)
            # Project settings in .zed/ can make Zed run commands: then show only the diff.
            if git -C "$repo" diff --name-only main agente | grep -q '^\.zed/'; then
              git -C "$repo" diff main agente >"$state/cambios.diff"
              zed "$summary_file" "$state/cambios.diff"
            else
              zed "$wt" "$summary_file"
            fi
            ;;
          *)
            echo "RESULT=cancelled"
            body="Cancelado." notify --urgency=low --expire-time=5000
            exit 0
            ;;
        esac
      done

      # Only what changed: the system needs the password, Home Manager runs as the user. Its
      # activation keeps this service running (X-RestartIfChanged=false below).
      done_msg="Sin cambios que aplicar."
      if [ "$out" != "$(readlink -f /run/current-system)" ]; then
        busy "Aplicando…"
        # The label Omarchy's prompt shows for this command (its next pkexec prompt, within 60 s).
        /run/current-system/sw/bin/omarchy-shell -q omarchy.polkit expect \
          "${applySwitch} $out" "Aplicar los cambios del agente al sistema" >/dev/null 2>&1 || true
        /run/wrappers/bin/pkexec ${applySwitch} "$out" >>"$log" 2>&1 ||
          fail "No se pudo aplicar la configuración del sistema."
        done_msg="Configuración aplicada."
      fi
      if [ "$home_out" != "$(readlink -f "$home_current" || true)" ]; then
        "$home_out/activate" >>"$log" 2>&1 ||
          fail "No se pudo aplicar la configuración de las apps."
        done_msg="Configuración aplicada."
      fi

      echo "Applied $(git -C "$repo" rev-parse --short agente): $out $home_out"
      echo "RESULT=applied"

      # main follows what is now running. The checkout only moves if it is on main.
      if [ "$(git -C "$repo" symbolic-ref --short -q HEAD)" != main ]; then
        git -C "$repo" update-ref refs/heads/main agente
      elif ! git -C "$repo" merge --ff-only --quiet agente 2>>"$log"; then
        body="Aplicado, pero no pude avanzar main a 'agente' (¿cambios sin commitear en ~/nixos-config?)." \
          notify --urgency=critical
        exit 0
      fi
      body=$done_msg notify --urgency=normal --expire-time=5000
    '';
  };
in
{
  home.packages = [
    agentSandbox
    rem-cli # also in home/default.nix; listed so this module stands alone
    pkgs.zed-editor
  ];

  # Home Manager's activation (sd-switch) restarts the user units that changed, so a new sandbox
  # takes effect on switch.
  systemd.user.sockets.agent-sandbox = {
    Unit.Description = "T3 Code sandbox environment (desktop-aislado)";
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
        "file://${config.home.homeDirectory}/nixos-config/home/agent-sandbox.nix"
      ];
      # Stops together with the proxy, its only user.
      StopWhenUnneeded = true;
    };
    Service = {
      ExecStart = "${agentSandbox}/bin/agent-sandbox agent-sandbox-seed t3 serve --host 127.0.0.1 --port ${toString serverPort} --no-browser";
      # Ready once the port accepts connections, so the proxy's first connection succeeds.
      ExecStartPost = "${pkgs.bash}/bin/bash -c 'for i in $(${pkgs.coreutils}/bin/seq 300); do (exec 3<>/dev/tcp/127.0.0.1/${toString serverPort}) 2>/dev/null && exit 0; ${pkgs.coreutils}/bin/sleep 0.2; done; exit 1'";
      # The server prints pairing details on stdout; keep them out of the journal.
      StandardOutput = "null";
    };
  };

  systemd.user.services.nixos-apply = {
    Unit = {
      Description = "Review the agent's last commit and switch to it after the user approves";
      # The switch and Home Manager activation it runs may change this unit; restarting it would kill
      # the run in progress.
      X-RestartIfChanged = false;
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${applyUi}/bin/nixos-apply-ui";
      TimeoutStartSec = "1h";
    };
  };
}
