# Coding agents, the parts that update without a password: T3 Code + Claude Code + Antigravity from
# numtide/llm-agents.nix and Claude's personal preferences. The guardrails (managed policy,
# askpass, guard hook) are root-owned in os/agents.nix.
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
  # T3 finds Antigravity's `agy` on its PATH; a runtime installed from T3's provider settings
  # would take precedence over this one, so don't install it there.
  t3code = agents.t3code.override {
    providerPackages = [
      agents.claude-code
      agents.antigravity-cli
    ];
  };
in
{
  # The sandbox (home/agent-sandbox.nix) runs the same T3 server.
  _module.args.agentT3code = t3code;

  home.packages = [
    t3code.desktop
    # MCP server for Nix lookups, started by the repo's .mcp.json.
    pkgs.mcp-nixos
  ];

  # Claude Code registers this handler (claude-cli:// links) in mimeapps.list at login;
  # declared here so Home Manager keeps it.
  xdg.mimeApps.defaultApplications."x-scheme-handler/claude-cli" = [
    "claude-code-url-handler.desktop"
  ];

  # Personal preferences (same as on the MacBook). mutableSettings re-applies these keys on
  # every rebuild but keeps anything else changed from inside Claude Code.
  programs.claude-code = {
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
