# Guardrails for the coding agents (T3 Code with Claude Code and Antigravity, installed by
# home/agents.nix), root-owned so agents cannot change them without the password.
# Root goes through pkexec: Omarchy's polkit agent asks the user for the password and shows the
# command and which agent asked, so the password never passes through the agent.
# Agents run as the user, with full access to the session (screenshots, D-Bus, GPU, journal).
# The guardrails catch mistakes and keep root a human decision; they are not a sandbox.
{
  config,
  lib,
  ownPkgs,
  ...
}:

let
  cfg = config.rem.agents;

  # agent-guard also refuses commands that touch the browsers' data.
  agentGuard = ownPkgs.agent-guard.override { extraSensitivePaths = cfg.browserData; };

  # System-wide Claude Code policy: highest precedence, cannot be overridden by user or
  # project settings, and only root can change it.
  claudeManagedSettings = {
    # User/project hooks cannot auto-approve what this policy wants asked or blocked.
    allowManagedHooksOnly = true;
    permissions = {
      deny = [
        "Read(~/.ssh/**)"
        "Read(~/.local/share/keyrings/**)"
      ]
      ++ map (dir: "Read(~/${dir}/**)") cfg.browserData;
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
  options.rem.agents = {
    enable = lib.mkEnableOption "the coding agents (T3 Code, Claude Code, Antigravity) and their guardrails";

    browserData = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = ''
        The browsers' data folders, relative to the home folder, that agents must not read
        (cookies, saved passwords, history). A missing folder is ignored. rem lists the common
        browsers; a list set elsewhere adds to it.
      '';
    };
  };

  config = lib.mkMerge [
    {
      # Set, not the option's default, so a browser the user adds joins these instead of
      # replacing them. Outside mkIf: Home Manager reads it through osConfig.
      rem.agents.browserData = [
        ".config/BraveSoftware"
        ".config/chromium"
        ".config/google-chrome"
        ".mozilla"
        ".config/mozilla"
      ];
    }

    (lib.mkIf cfg.enable {
      nix.settings = {
        extra-substituters = [ "https://cache.numtide.com" ];
        extra-trusted-public-keys = [ "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=" ];
      };

      # pkexec for the agents (and nh, below): Omarchy's polkit agent shows the prompt.
      security.polkit.enablePkexecWrapper = true;
      # nh's default order would pick sudo, which prompts on a terminal the agents don't have.
      environment.sessionVariables.NH_ELEVATION_STRATEGY = "/run/wrappers/bin/pkexec";

      # Runtimes that T3 Code downloads itself (e.g. Antigravity) are generic Linux binaries.
      programs.nix-ld.enable = true;

      # Expose agent-guard on the system PATH (/run/current-system/sw/bin/agent-guard) so workspace
      # .agents/hooks.json works identically on the host and inside the agent sandbox.
      environment.systemPackages = [ agentGuard ];

      environment.etc."claude-code/managed-settings.json".text = builtins.toJSON claudeManagedSettings;

      # T3 Code policy (loaded at startup): no "Full access" threads, updates come from Nix.
      environment.etc."t3code/policy.json".text = builtins.toJSON {
        schemaVersion = 1;
        organization = config.rem.user;
        limits = {
          maxRuntimeMode = "auto";
          updates.mode = "off";
        };
      };
    })
  ];
}
