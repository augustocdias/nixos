{inputs, ...}: {
  flake-file.inputs.unifi-desktop-nix = {
    url = "github:KristijanZic/unifi-desktop-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  den.aspects.wifiman = {
    nixos = {
      lib,
      pkgs,
      ...
    }: {
      imports = [inputs.unifi-desktop-nix.nixosModules.wifiman-desktop];
      services.wifiman-desktop.enable = true;

      nixpkgs.overlays = [
        (final: prev: {
          wifiman-desktop = prev.wifiman-desktop.overrideAttrs (old: {
            # WebKitGTK showed an empty window without this on Hyprland.
            preFixup =
              old.preFixup
              + ''
                gappsWrapperArgs+=(--set WEBKIT_DISABLE_DMABUF_RENDERER 1)
              '';
            # The vendor entry omits %u, so the SSO deep link never reaches the app.
            postFixup =
              old.postFixup
              + ''
                substituteInPlace $out/share/applications/wifiman-desktop.desktop \
                  --replace-fail 'Exec=wifiman-desktop' 'Exec=wifiman-desktop %u'
              '';
          });
        })
      ];

      # Upstream puts openresolv on PATH; with systemd-resolved it would overwrite /etc/resolv.conf.
      # systemd's resolvconf talks to resolved instead. mkForce drops the NixOS defaults, so restate them.
      systemd.services.wifiman-desktop.path = lib.mkForce (with pkgs; [
        coreutils
        findutils
        gnugrep
        gnused
        systemd
        bash
        gawk
        nettools
        iw
        wirelesstools
        networkmanager
        iproute2
        wireguard-tools
        procps
      ]);
    };

    homeManager = {
      xdg.mimeApps.defaultApplications."x-scheme-handler/wifiman-desktop-dl" = "wifiman-desktop.desktop";
    };
  };
}
