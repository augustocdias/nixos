{
  den.aspects.coder.darwin = {
    lib,
    pkgs,
    ...
  }: let
    stateDir = "/var/lib/coder";
  in {
    environment.systemPackages = [pkgs.coder];
    # Built-in PostgreSQL refuses to run as root, and the Podman machine's socket belongs to augusto.
    launchd.daemons.coder = {
      # Loopback until the first owner exists, so nobody else on the LAN can claim it (docs/system.md).
      command = toString (pkgs.writeShellScript "coder-server" ''
        if [ -e ${stateDir}/owner-created ]; then
          export CODER_HTTP_ADDRESS=0.0.0.0:3000
        else
          export CODER_HTTP_ADDRESS=127.0.0.1:3000
        fi
        # Same socket path as the podman-machine daemon (podman.nix) and augusto's shell.
        export DOCKER_HOST="unix://$(/usr/bin/getconf DARWIN_USER_TEMP_DIR)podman/podman-machine-default-api.sock"
        # A flag, not CODER_EXTERNAL_AUTH_GITHUB_DEFAULT_PROVIDER_ENABLE: Coder parses every CODER_EXTERNAL_AUTH_<n>_* variable as a numbered provider and fails on it.
        # Git authenticates with the agent key forwarded from mac-hermes.
        exec ${lib.getExe pkgs.coder} server --external-auth-github-default-provider-enable=false
      '');
      environment = {
        HOME = stateDir;
        CODER_CONFIG_DIR = "${stateDir}/config";
        CODER_CACHE_DIRECTORY = "${stateDir}/cache";
        CODER_ACCESS_URL = "http://macmini.home:3000";
        CODER_TELEMETRY_ENABLE = "false";
        CODER_UPDATE_CHECK = "false";
        # Caps member tokens, Hermes's included, at a year; tokens still default to 168h unless created with --lifetime.
        CODER_MAX_TOKEN_LIFETIME = "8760h";
        # LAN only: workspaces sit behind the Podman VM's NAT, so traffic relays through this server.
        CODER_DERP_SERVER_STUN_ADDRESSES = "disable";
        CODER_BLOCK_DIRECT = "true";
        CODER_DISABLE_PATH_APPS = "true";
        CODER_CONNECTION_LOGS_RETENTION = "30d";
      };
      serviceConfig = {
        UserName = "augusto";
        KeepAlive = true;
        RunAtLoad = true;
        WorkingDirectory = stateDir;
        StandardOutPath = "/var/log/coder.log";
        StandardErrorPath = "/var/log/coder.log";
      };
    };
    system.activationScripts.postActivation.text = ''
      install -d -m 0700 -o augusto -g staff ${stateDir}
      touch /var/log/coder.log
      chown augusto:staff /var/log/coder.log
    '';
  };
}
