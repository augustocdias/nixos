{den, ...}: {
  den.aspects.podman = {
    nixos = {pkgs, ...}: {
      virtualisation.podman = {
        enable = true;
        dockerCompat = true;
        defaultNetwork.settings.dns_enabled = true;
      };
      virtualisation.containers.containersConf.settings.containers.oom_score_adj = 200;

      environment.systemPackages = [pkgs.podman-compose];
      environment.variables.PODMAN_COMPOSE_WARNING_LOGS = "false";
    };
    # Coder's workspaces run in augusto's Podman machine (created once with `podman machine init`).
    darwin = {
      lib,
      pkgs,
      ...
    }: {
      environment.systemPackages = [pkgs.podman];
      launchd.daemons.podman-machine = {
        # `machine set` applies only to a stopped machine, which it is at boot; the disk can only grow.
        command = toString (pkgs.writeShellScript "podman-machine-start" ''
          # The API socket lands in $TMPDIR/podman. Use augusto's login-session TMPDIR, so the socket path is the same whether this daemon or his shell starts the VM.
          export TMPDIR="$(/usr/bin/getconf DARWIN_USER_TEMP_DIR)"
          podman=${lib.getExe pkgs.podman}
          $podman machine set --cpus "$(/usr/sbin/sysctl -n hw.ncpu)" --memory 16384 || echo "podman machine set cpus/memory failed"
          # Fails harmlessly once the disk is 300 GiB: Podman only accepts a larger size.
          $podman machine set --disk-size 300 || echo "podman machine set disk-size failed"
          # Rootless Podman cannot `exec` into Docker-API containers nested in a workspace (see docs/system.md).
          $podman machine set --rootful || echo "podman machine set rootful failed"
          exec $podman machine start
        '');
        environment.HOME = "/Users/augusto";
        serviceConfig = {
          UserName = "augusto";
          RunAtLoad = true;
          # `machine start` exits once the VM is up; launchd would otherwise kill the VM's processes with it.
          AbandonProcessGroup = true;
          StandardOutPath = "/var/log/podman-machine.log";
          StandardErrorPath = "/var/log/podman-machine.log";
        };
      };
      system.activationScripts.postActivation.text = ''
        touch /var/log/podman-machine.log
        chown augusto:staff /var/log/podman-machine.log
      '';
    };
  };
}
