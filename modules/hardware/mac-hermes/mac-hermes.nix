{den, ...}: {
  den.aspects.mac-hermes = {
    includes = with den.aspects; [
      disko
      server-base
      podman
      takt-coordinator
    ];

    nixos = {
      config,
      lib,
      pkgs,
      ...
    }: {
      # Hermes runs unsandboxed, so its user gets no sudo, no Nix trust and no login password.
      users.users.hermes = {
        uid = 1001;
        # den's primary-user battery adds wheel to every user.
        extraGroups = lib.mkForce [];
        linger = true;
        openssh.authorizedKeys.keys = config.users.users.augusto.openssh.authorizedKeys.keys;
      };

      # Hermes's package manager runs only its own generic-Linux Node (WhatsApp bridge), never PATH's.
      programs.nix-ld.enable = true;

      # The gateway's Webapp (webappPort in hermes-agent/_hosts.nix).
      networking.firewall.allowedTCPPorts = [9120];

      boot.loader = {
        systemd-boot.enable = true;
        efi.canTouchEfiVariables = true;
      };

      hardware = {
        cpu.intel.updateMicrocode = true;
        enableRedistributableFirmware = true;
      };

      # Intel PCH GEN_PMCON_3 (LPC 00:1f.0, 0xa4) bit 0 AFTERG3_EN: cleared, the machine powers on when power returns.
      systemd.services.power-on-after-failure = {
        description = "Power on after a power failure";
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.pciutils}/bin/setpci -s 00:1f.0 0xa4.b=0:1";
        };
      };

      disko.devices.disk.main = {
        # limit: assumes the internal drive is sda; confirm with lsblk in the installer before running disko.
        device = "/dev/sda";
        type = "disk";
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              size = "512M";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = "/boot";
                mountOptions = ["umask=0077"];
              };
            };
            root = {
              size = "100%";
              content = {
                type = "filesystem";
                format = "ext4";
                mountpoint = "/";
              };
            };
          };
        };
      };

      networking = {
        useDHCP = false;
        useNetworkd = true;
      };
      systemd.network.networks."10-lan" = {
        matchConfig.Name = "en* eth*";
        networkConfig.DHCP = "ipv4";
      };
      services.resolved.enable = true;
      services.avahi = {
        enable = true;
        settings.publish = {
          disable-publishing = false;
          publish-addresses = true;
        };
        nssmdns4 = true;
      };
    };
  };
}
