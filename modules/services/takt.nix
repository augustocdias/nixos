{
  den,
  inputs,
  ...
}: {
  flake-file.inputs.takt = {
    # integration: upstream main plus crmne/takt#28 (join line), #29 (devcontainer option) and #30 (served builds).
    url = "github:augustocdias/takt/integration";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  # mac-hermes places Hermes's heavy commands; the M4 runs them.
  den.aspects.takt-coordinator.nixos = {
    imports = [inputs.takt.nixosModules.takt];
    services.takt = {
      enable = true;
      # The hermes user's CLI reaches the coordinator's socket.
      settings.users = ["hermes"];
      # Repositories without their own image run their jobs here, on the M4's Linux VM (arm64).
      devcontainer = {
        image = "nixos/nix:2.36.1";
        containerEnv.NIX_CONFIG = "experimental-features = nix-command flakes\naccept-flake-config = true";
      };
      coordinator = {
        enable = true;
        # The M4's worker dials in on the link port.
        openFirewall = true;
      };
    };
  };

  den.aspects.takt-worker.darwin = {
    imports = [inputs.takt.darwinModules.takt];
    services.takt = {
      enable = true;
      # From boot, with nobody logged in, as a LaunchDaemon: Linux container jobs only, no macOS VMs.
      wholeMachine = {
        enable = true;
        # Free as both user and group id on the M4; macOS's hidden accounts take 300 and 395-400.
        uid = 394;
      };
      worker.enable = true;
    };
  };
}
