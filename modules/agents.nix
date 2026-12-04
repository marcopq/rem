# Coding agents on this host: T3 Code + Claude Code from numtide/llm-agents.nix, plus guardrails.
# Agents run as marco with full access to the session (screenshots, D-Bus, GPU, journal).
# The guardrails catch mistakes and keep root a human decision; they are not a sandbox.
{
  lib,
  pkgs,
  inputs,
  ...
}:

let
  agents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};

  # By default the package puts Codex, Cursor Agent, Grok and OpenCode on T3's PATH too.
  # Only the wrappers are rebuilt locally; T3 itself still comes from the cache.
  t3code = agents.t3code.override { providerPackages = [ agents.claude-code ]; };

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

  # PreToolUse hook for Bash: blocks commands that are destructive by mistake and logs every
  # command. Plain text matching, so it is a safety net, not a security boundary.
  # Exit code 2 blocks the call; stderr is shown to the agent.
  claudeGuard = pkgs.writeShellApplication {
    name = "claude-guard";
    runtimeInputs = with pkgs; [
      jq
      gnugrep
      coreutils
    ];
    excludeShellChecks = [ "SC2016" ];
    text = ''
      cmd=$(jq -r '.tool_input.command // empty')
      [ -n "$cmd" ] || exit 0
      log="''${XDG_STATE_HOME:-$HOME/.local/state}/claude-guard.log"
      mkdir -p "$(dirname "$log")"
      printf '%s\t%s\n' "$(date -Is)" "''${cmd//$'\n'/ }" >>"$log"

      block() {
        echo "claude-guard: blocked ($1). Ask the user to run it themselves." >&2
        exit 2
      }
      has() { grep -qiE -- "$1" <<<"$cmd"; }

      has '(^|[^[:alnum:]_.-])(mkfs(\.[[:alnum:]]+)?|wipefs|sgdisk|sfdisk|gdisk|fdisk|parted|blkdiscard|disko|disko-install|cryptsetup|shred)([[:space:]]|$)' &&
        block "disk tool"
      has '(^|[[:space:];&|])dd[[:space:]].*of=/dev/' && block "dd to a device"
      has '>[[:space:]]*/dev/(sd|nvme|disk/)' && block "write to a device"
      # Disks this host must never touch: old Bazzite, Extra, Almacen (by-id and fs UUIDs).
      has 'SKC3000S1024G|CT2000P3SSD8|WD10EZEX|2355ce43-568a|e1fb76ac-1a48' && block "protected disk"
      has '(^|[[:space:];&|])rm[[:space:]]+(-[[:alnum:]-]*[[:space:]]+)*(/|~|\$HOME|/home(/marco)?|/mnt(/[^[:space:]/]+)?|/nix|/etc|/boot)/?\*?([[:space:]]|$)' &&
        block "rm on a top-level path"
      has 'btrfs[[:space:]]+(subvolume|subvol|sub)[[:space:]]+(delete|del)|btrfs[[:space:]]+(rescue|device[[:space:]]+(add|remove|delete))|btrfs[[:space:]]+check[[:space:]].*--repair' &&
        block "destructive btrfs"
      has 'git([[:space:]]+-[cC][[:space:]]+[^[:space:]]+)*[[:space:]]+push([[:space:]].*)?[[:space:]](--force|--force-with-lease|-f|--mirror|--delete|-d)([[:space:]=]|$)|git[[:space:]].*push[[:space:]].*[[:space:]]\+[^[:space:]]' &&
        block "force or delete push"
      has 'gh[[:space:]]+(repo[[:space:]]+(delete|archive|rename)|api[[:space:]].*(-X|--method)[[:space:]]*DELETE|auth[[:space:]]+(token|logout))' &&
        block "dangerous gh command"
      has 'gh[[:space:]]+auth[[:space:]]+status([[:space:]].*)?[[:space:]](--show-token|-[[:alpha:]]*t)' &&
        block "dangerous gh command"
      # CLI tools and the D-Bus names of the keyring, so qdbus/busctl/gdbus/dbus-send/scripts are
      # caught too. gh and git still reach it internally.
      has 'secret-tool|kwallet-query|kwalletcli|org\.kde\.kwalletd|org\.freedesktop\.secrets|org\.freedesktop\.Secret' &&
        block "secret store"
      exit 0
    '';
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
            command = lib.getExe claudeGuard;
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

  # The sandbox (modules/agent-sandbox.nix) runs the same T3 server.
  _module.args.agentT3code = t3code;

  environment.systemPackages = [
    t3code.desktop
    agentAskpass
  ];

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

  # Claude Code registers this handler (claude-cli:// links) in mimeapps.list at login;
  # declared here so Home Manager keeps it.
  home-manager.users.marco.xdg.mimeApps.defaultApplications."x-scheme-handler/claude-cli" = [
    "claude-code-url-handler.desktop"
  ];

  # MCP server for Nix lookups, started by the repo's .mcp.json.
  home-manager.users.marco.home.packages = [ pkgs.mcp-nixos ];

  # Personal preferences (same as on the MacBook). mutableSettings re-applies these keys on
  # every rebuild but keeps anything else changed from inside Claude Code.
  home-manager.users.marco.programs.claude-code = {
    enable = true;
    package = agents.claude-code;
    mutableSettings = true;
    settings = {
      permissions = {
        deny = [
          "NotebookEdit"
          "DesignSync"
          "CronCreate"
          "CronDelete"
          "CronList"
          "EnterPlanMode"
          "ExitPlanMode"
          "PushNotification"
          "RemoteTrigger"
          "ReportFindings"
          "ScheduleWakeup"
          "SendFeedback"
        ];
        defaultMode = "auto";
      };
      model = "opus";
      disableClaudeAiConnectors = true;
      # Plugins enabled on the claude.ai account (e.g. Matt Pocock's skills) are not loaded here.
      syncClaudeAiPlugins = false;
      skillOverrides = lib.genAttrs [
        "anthropic-skills:artifact-emulator"
        "anthropic-skills:built-in-browser"
        "anthropic-skills:chrome-browser"
        "anthropic-skills:computer-use"
        "anthropic-skills:deep-research"
        "anthropic-skills:docs"
        "anthropic-skills:docx"
        "anthropic-skills:google-workspace"
        "anthropic-skills:import-memory"
        "anthropic-skills:morning"
        "anthropic-skills:pdf"
        "anthropic-skills:pptx"
        "anthropic-skills:skill-creator"
        "anthropic-skills:xlsx"
      ] (_: "off");
      disableBundledSkills = true;
      worktree.baseRef = "fresh";
      disableRemoteControl = true;
      enableArtifact = false;
      enabledPlugins = {
        "cc-plugin-telemetry@builtin" = false;
        "cc-plugin-plugin-authoring@builtin" = false;
      };
      feedbackDrafts = "notify";
      spinnerTipsEnabled = false;
      modelSettings = {
        claude-sonnet-5-5.effortLevel = "high";
        claude-haiku-5-5.effortLevel = "high";
      };
      promptSuggestionEnabled = false;
      awaySummaryEnabled = false;
      theme = "dark";
      editorMode = "normal";
      verbose = false;
      autoCompactEnabled = true;
      autoCompactWindow = 450000;
    };
  };
}
