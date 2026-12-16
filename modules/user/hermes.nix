{den, ...}: {
  # A server's unprivileged Hermes service user. Its secrets file holds only what Hermes needs, so a
  # worker that reads every file this user can reach still sees nothing else.
  den.aspects.user-hermes = {
    includes = with den.aspects; [
      git
      fish
      rtk
      agent-shared
      hermes
    ];

    homeManager = {
      pkgs,
      osConfig,
      ...
    }: {
      sops = {
        defaultSopsFile = ../hardware/mac-hermes/secrets.yaml;
        defaultSopsFormat = "yaml";
        age.keyFile = osConfig.sops.age.keyFile;
        secrets = {
          github_token = {};
          agent_ssh_key = {};
          coder_token = {};
          ha_webhook_id = {};
        };
      };
      # gh reads the agent token Hermes renders. The rest is what agents' local terminals expect from a user PATH.
      home.packages = with pkgs; [gh ripgrep fd jq yq-go tree python3 moreutils lsof neovim];
      programs.direnv = {
        enable = true;
        nix-direnv.enable = true;
      };
    };
  };
}
