# Guardrails for the coding agents on this host (T3 Code with Claude Code and Antigravity, installed
# by home/agents.nix), root-owned so agents cannot change them without the password.
# Root goes through pkexec: Omarchy's polkit agent asks the user for the password and shows the
# command and which agent asked, so the password never passes through the agent.
# Agents run as marco with full access to the session (screenshots, D-Bus, GPU, journal).
# The guardrails catch mistakes and keep root a human decision; they are not a sandbox.
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  ownPkgs = import ../pkgs {
    inherit pkgs inputs;
    inherit (config.networking) hostName;
  };
  agentGuard = ownPkgs.agent-guard;

  # System-wide Claude Code policy: highest precedence, cannot be overridden by user or
  # project settings, and only root can change it.
  claudeManagedSettings = {
    # User/project hooks cannot auto-approve what this policy wants asked or blocked.
    allowManagedHooksOnly = true;
    permissions = {
      deny = [
        "Read(~/.ssh/**)"
        "Read(~/.local/share/keyrings/**)"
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

  # pkexec for the agents (and nh, below): Omarchy's polkit agent shows the prompt.
  security.polkit.enablePkexecWrapper = true;
  # nh's default order would pick sudo, which prompts on a terminal the agents don't have.
  environment.sessionVariables.NH_ELEVATION_STRATEGY = "/run/wrappers/bin/pkexec";

  # Runtimes that T3 Code downloads itself (e.g. Antigravity) are generic Linux binaries.
  programs.nix-ld.enable = true;

  # Expose agent-guard on the system PATH (/run/current-system/sw/bin/agent-guard) so workspace
  # .agents/hooks.json works identically on the host and inside desktop-aislado.
  environment.systemPackages = [ agentGuard ];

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
