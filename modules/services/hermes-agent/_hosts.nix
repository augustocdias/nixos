# What differs between the Hermes hosts. _work.nix builds the same profiles on every host and reads the
# host's entry here, as it reads _models.nix and _fallbacks.nix.
{
  inputs,
  lib,
  pkgs,
}: let
  # limit: assumes the Hermes user's uid (1000, 1001 for mac-hermes's hermes user); derive it if a uid changes.
  runtimeDir = "/run/user/1000";
  # pnpm reads registry auth from this file instead of ~/.npmrc, which the sandbox hides.
  npmrcAuth = pkgs.writeText "npmrc" "//npm.pkg.github.com/:_authToken=\${NELLY_GH_REGISTRY_TOKEN}\n";
in rec {
  laptop = {
    # Terminal commands and file tools run in the bubblewrap sandbox; _work.nix sets its binds and limits.
    terminal = "bubblewrap";
    executionSoul = ./souls/_linux.md;
    # Workers use the agent Git identity through the sandbox; the user's own Git stays on the YubiKey.
    agentGit = false;
    desktop = true;
    # LAN port of the gateway's Webapp; null leaves it off.
    webappPort = null;
    # Official plugins linked into every profile; each profile enables only the ones it uses.
    plugins = ["advanced-delegation" "bubblewrap" "hermes-security" "rea"];
    provider = "${inputs.hermes-official-plugins}/claude-subscription-directsdk";
    whatsappBridge = false;
    # Linear, Notion and Datadog for the coordinator (full) and the roles (read tools).
    workMcp = true;
    # People profiles besides augusto, who is the root (default) profile.
    persons = [];
    homeassistant = [];
    # Profiles that share one bankmcp data directory (~/.bankmcp), so they see the same bank accounts.
    bank = [];
    inherit runtimeDir;
    gitAgentDir = "${runtimeDir}/hermes-git";
    # Exported by the hermes wrapper, so the gateway and every sandbox see them.
    wrapperEnv = {
      CLAUDE_SUBSCRIPTION_DIRECTSDK_COMMAND = lib.getExe pkgs.claude-code;
      HERMES_SECURITY_OSV_SCANNER = lib.getExe pkgs.osv-scanner;
      NIX_REMOTE = "daemon";
      DOCKER_HOST = "unix://${runtimeDir}/podman/podman.sock";
      CONTAINER_HOST = "unix://${runtimeDir}/podman/podman.sock";
      PNPM_CONFIG_NPMRC_AUTH_FILE = "${npmrcAuth}";
    };
    # The sandbox refuses a missing bind source; these sockets appear only once their services start.
    wrapperDirs = ["${runtimeDir}/podman"];
  };
  # The laptop's Hermes plus Livia's profiles on the Intel Mac mini, run locally by the unprivileged hermes user,
  # without the bubblewrap sandbox or the work MCPs. Programmer, QA and reviewer run their terminals in Coder
  # workspaces on the M4 macmini.
  mac-hermes = let
    runtimeDir = "/run/user/1001";
    podman = "unix://${runtimeDir}/podman/podman.sock";
  in
    laptop
    // {
      inherit runtimeDir;
      gitAgentDir = "${runtimeDir}/hermes-git";
      wrapperDirs = ["${runtimeDir}/podman"];
      terminal = "local";
      executionSoul = ./souls/_server.md;
      plugins = lib.remove "bubblewrap" laptop.plugins;
      workMcp = false;
      # No Claude subscription: every mac-hermes model runs on the M4's Ollama (_models.nix).
      provider = null;
      # Headless: Desktop connects from the clients over SSH.
      desktop = false;
      # mac-hermes.nix opens this port in the firewall.
      webappPort = 9120;
      # pnpm's work registry auth exists for the sandbox, which hides ~/.npmrc.
      wrapperEnv =
        builtins.removeAttrs laptop.wrapperEnv ["PNPM_CONFIG_NPMRC_AUTH_FILE" "CLAUDE_SUBSCRIPTION_DIRECTSDK_COMMAND"]
        // {
          DOCKER_HOST = podman;
          CONTAINER_HOST = podman;
        };
      # No YubiKey on the server: the user's own Git signs and pushes with the agent key.
      agentGit = true;
      whatsappBridge = true;
      persons = ["livia"];
      # These profiles get Home Assistant core's MCP server at homeAssistant.assist: Device control only, the
      # entities exposed to Assist. home-automator alone gets ha-mcp's administration MCP at homeAssistant.admin.
      homeassistant = ["default" "coordinator" "livia"];
      bank = ["default" "livia"];
      homeAssistant = {
        assist = "https://ha.bordias.de/api/mcp/assist";
        # The webhook id comes from the sops ha_webhook_id through home-automator's .env.
        admin = "https://ha.bordias.de/api/webhook/\${HA_WEBHOOK_ID}";
      };
      coder = {
        url = "http://macmini.home:3000";
        profiles = ["programmer" "qa" "reviewer"];
        executionSoul = ./souls/_coder.md;
      };
    };
}
