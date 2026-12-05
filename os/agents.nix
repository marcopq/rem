# Guardrails for the coding agents on this host (T3 Code + Claude Code, installed by home/agents.nix),
# root-owned so agents cannot change them without the password.
# Agents run as marco with full access to the session (screenshots, D-Bus, GPU, journal).
# The guardrails catch mistakes and keep root a human decision; they are not a sandbox.
{
  lib,
  pkgs,
  ...
}:

let
  # sudo -A / nh run this; the password goes from a KDE dialog straight to sudo, never through
  # the agent. The dialog shows the command that asked for root.
  agentAskpass = pkgs.writeShellScriptBin "agent-askpass" ''
    # The command that asked for root: sudo (the parent, shown by name) and its arguments.
    mapfile -d "" -t args < /proc/$PPID/cmdline
    request="sudo ''${args[*]:1}"
    # nh passes its whole environment plus a JSON request: show only what the request asks for.
    for i in "''${!args[@]}"; do
      if [ "''${args[$i]}" = __privileged ]; then
        op=$(${pkgs.jq}/bin/jq -er '.op | to_entries[0] | "\(.value.action // .key) \(.value.system // "")"' \
          <<<"''${args[$((i + 1))]:-}" 2>/dev/null) && request="nh: $op"
      fi
    done
    # Store paths without their hashes. Very long commands show their start and end, so nothing
    # at the end is hidden.
    request=$(${pkgs.gnused}/bin/sed -E 's#/nix/store/[a-z0-9]{32}-##g' <<<"$request")
    if [ ''${#request} -gt 800 ]; then
      request="''${request:0:400} [… $((''${#request} - 800)) characters omitted …] ''${request: -400}"
    fi
    request=$(${pkgs.gnused}/bin/sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' <<<"$request")
    # kdialog prints an empty line on Cancel, which sudo takes as a wrong password (and asks
    # twice more). Printing nothing makes sudo stop.
    password=$(${pkgs.kdePackages.kdialog}/bin/kdialog --title "sudo" --password \
      "<html>Run as root:<br><br><b>$request</b></html>") || exit 1
    printf '%s\n' "$password"
  '';

  # PreToolUse hook for Bash: blocks commands that are destructive by mistake and logs what it
  # blocks to $XDG_STATE_HOME/agent-guard.log. Plain text matching, so it is a safety net, not a
  # security boundary. Exit code 2 blocks the call; stderr is shown to the agent.
  # The script moves to pkgs/ when the hyprland branch merges.
  agentGuard = pkgs.writeShellApplication {
    name = "agent-guard";
    runtimeInputs = with pkgs; [
      jq
      shfmt
      gnugrep
      coreutils
    ];
    excludeShellChecks = [ "SC2016" ];
    text = builtins.readFile ./agent-guard.sh;
  };

  # System-wide Claude Code policy: highest precedence, cannot be overridden by user or
  # project settings, and only root can change it.
  claudeManagedSettings = {
    # User/project hooks cannot auto-approve what this policy wants asked or blocked.
    allowManagedHooksOnly = true;
    env = {
      NH_SUDO_ASKPASS = lib.getExe agentAskpass;
      SUDO_ASKPASS = lib.getExe agentAskpass;
    };
    permissions = {
      deny = [
        "Read(~/.ssh/**)"
        "Read(~/.local/share/kwalletd/**)"
        "Read(~/.config/BraveSoftware/**)"
      ];
      # No "bypass permissions" mode (--dangerously-skip-permissions) for any Claude.
      disableBypassPermissionsMode = "disable";
    };
    hooks.PreToolUse = [
      {
        matcher = "Bash";
        hooks = [
          {
            type = "command";
            command = lib.getExe agentGuard;
            timeout = 10;
          }
        ];
      }
    ];
  };
in
{
  nix.settings = {
    extra-substituters = [ "https://cache.numtide.com" ];
    extra-trusted-public-keys = [ "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=" ];
  };

  environment.systemPackages = [ agentAskpass ];

  # Runtimes that T3 Code downloads itself (e.g. Antigravity) are generic Linux binaries.
  programs.nix-ld.enable = true;

  environment.etc."claude-code/managed-settings.json".text = builtins.toJSON claudeManagedSettings;

  # T3 Code policy (loaded at startup): no "Full access" threads, updates come from Nix.
  environment.etc."t3code/policy.json".text = builtins.toJSON {
    schemaVersion = 1;
    organization = "marco";
    limits = {
      maxRuntimeMode = "auto";
      updates.mode = "off";
    };
  };
}
