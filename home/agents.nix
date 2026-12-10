# Coding agents, the parts that update without a password: T3 Code (pkgs/default.nix), Claude Code
# and Antigravity from numtide/llm-agents.nix. The guardrails
# (managed policy, askpass, guard hook) are root-owned in os/agents.nix.
{
  config,
  lib,
  pkgs,
  inputs,
  osConfig,
  ownPkgs,
  remLib,
  ...
}:

let
  cfg = config.rem.agents;

  # Omarchy's skill for writing shell plugins (pkgs/rem-plugins), from its light source.
  makePluginSkill = "${ownPkgs.omarchySrc}/default/agents/skills/omarchy-make-plugin";

  agents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};

  # Shared Antigravity defaults for standalone `agy` on the host and inside the agent sandbox.
  # T3 Code overwrites its own profile settings.json, so T3 gets these guards via
  # .agents/hooks.json in the workspace.
  antigravitySettings = {
    "$schema" = "https://antigravity.google/schemas/v1/settings.json";
    enableTerminalSandbox = false;
    permissions = {
      allow = [
        "mcp(nixos_nixos/*)"
      ];
      deny = map (dir: "read_file(${config.home.homeDirectory}/${dir})") (
        [
          ".ssh"
          ".local/share/keyrings"
        ]
        ++ cfg.browserData
      );
    };
  };
  antigravitySettingsFile = pkgs.writeText "antigravity-settings.json" (
    builtins.toJSON antigravitySettings
  );
  antigravityHooks = ../.agents/hooks.json;
in
{
  options.rem.agents = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = osConfig.rem.agents.enable;
      defaultText = lib.literalExpression "osConfig.rem.agents.enable";
      description = "Whether to install the coding agents. Follows the system's switch.";
    };

    browserData = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = osConfig.rem.agents.browserData;
      defaultText = lib.literalExpression "osConfig.rem.agents.browserData";
      description = "The browsers' data folders agents must not read. Follows the system's list.";
    };
  };

  config = lib.mkMerge [
    {
      # The sandbox (home/agent-sandbox.nix) runs the same Antigravity defaults.
      _module.args.antigravitySettingsFile = antigravitySettingsFile;
      _module.args.antigravityHooks = antigravityHooks;
    }

    (lib.mkIf cfg.enable {
      home.packages = [
        ownPkgs.t3code.desktop
        # MCP server for Nix lookups, started by the repo's .mcp.json.
        pkgs.mcp-nixos
      ];

      # Omarchy's plugin-writing skill for Claude Code and Antigravity (agy's global skills dir is
      # ~/.gemini/config/skills). Omarchy's other skill, `omarchy`, is about Arch and is left out.
      home.file.".claude/skills/omarchy-make-plugin".source = makePluginSkill;
      home.file.".gemini/config/skills/omarchy-make-plugin".source = makePluginSkill;

      # Standalone `agy` CLI reads ~/.gemini/config/hooks.json outside workspaces.
      home.file.".gemini/config/hooks.json".source = antigravityHooks;

      # Merge Antigravity's standalone CLI settings while keeping agy's own runtime state writable.
      home.activation.mergeAntigravitySettings = lib.hm.dag.entryAfter [ "writeBoundary" ] (
        remLib.mergeJsonFile {
          target = "${config.home.homeDirectory}/.gemini/antigravity-cli/settings.json";
          source = antigravitySettingsFile;
          mode = "600";
        }
      );

      # Claude Code registers this handler (claude-cli:// links) in mimeapps.list at login;
      # declared here so Home Manager keeps it.
      xdg.mimeApps.defaultApplications."x-scheme-handler/claude-cli" = [
        "claude-code-url-handler.desktop"
      ];

      # The user's preferences (programs.claude-code.settings) are theirs, in user/home.nix.
      # mutableSettings re-applies those keys on every rebuild but keeps anything else changed from
      # inside Claude Code.
      programs.claude-code = {
        enable = true;
        package = agents.claude-code;
        mutableSettings = true;
      };
    })
  ];
}
