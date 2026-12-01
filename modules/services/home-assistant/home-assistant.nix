{den, ...}: {
  den.aspects.home-assistant = {
    nixos = {pkgs, ...}: let
      cards = pkgs.callPackage ./_lovelace-modules.nix {};
      # nixpkgs installs only dist/clock-weather-card.js, but v3 imports hashed chunks and icons beside it.
      # limit: drop this override once nixpkgs installs the whole dist/.
      clock-weather-card = pkgs.home-assistant-custom-lovelace-modules.clock-weather-card.overrideAttrs {
        installPhase = ''
          runHook preInstall
          mkdir $out
          find dist -maxdepth 1 -type f ! -name '*.gz' -exec cp -t $out {} +
          runHook postInstall
        '';
      };
      extraThemes = pkgs.callPackage ./_themes.nix {};
      berlin-transport = pkgs.callPackage ./_berlin-transport.nix {
        inherit (pkgs.home-assistant.python3Packages) async-timeout;
      };
      ha-mcp-tools = pkgs.callPackage ./_ha-mcp.nix {
        python3Packages = pkgs.home-assistant.python3Packages;
      };
      gruenbeck-softliq = pkgs.callPackage ./_gruenbeck-softliq.nix {};
      laya = pkgs.callPackage ./_laya.nix {};
      snapmaker-u1 = pkgs.callPackage ./_snapmaker-u1.nix {};
    in {
      services.home-assistant = {
        enable = true;

        extraComponents = import ./_components.nix;

        extraPackages = ps: with ps; [zlib-ng isal];

        customComponents = [
          berlin-transport
          gruenbeck-softliq
          pkgs.home-assistant-custom-components.uix
          ha-mcp-tools
          laya
          snapmaker-u1
        ];

        customLovelaceModules =
          (with pkgs.home-assistant-custom-lovelace-modules; [
            advanced-camera-card
            apexcharts-card
            atomic-calendar-revive
            auto-entities
            battery-state-card
            bubble-card
            button-card
            decluttering-card
            fold-entity-row
            mini-graph-card
            multiple-entity-row
            mushroom
            navbar-card
            sankey-chart
            swipe-navigation
            template-entity-row
            vacuum-card
            weather-card
          ])
          ++ [clock-weather-card]
          ++ (with cards; [
            berlin-transport-card
            birthday-reminder-card
            hui-element
            more-info-card
            slider-entity-row
            status-card
          ]);

        themes =
          [pkgs.home-assistant-themes.catppuccin]
          ++ (with extraThemes; [
            frosted-glass-themes
            ios-themes
            macos-theme
          ]);

        config = {
          default_config = {};
          bluetooth = {};

          recorder.exclude = {
            domains = [
              "button"
              "image"
              "notify"
              "update"
            ];
            entities = [
              "sensor.date"
              "sensor.date_time"
              "sensor.date_time_iso"
              "sensor.processor_use_percent"
              "sensor.time"
            ];
            entity_globs = [
              "sensor.load_*"
              "sensor.memory_*"
              "sensor.swap_*"
              "sensor.system_monitor_network_*"
              "sensor.system_monitor_packets_*"
            ];
          };

          group = "!include groups.yaml";
          automation = "!include automations.yaml";
          script = "!include scripts.yaml";
          scene = "!include scenes.yaml";
          template = "!include templates.yaml";
        };
      };

      services.matterjs-server = {
        enable = true;
        extraArgs = ["--ble-proxy"];
      };

      services.openthread-border-router = {
        enable = true;
        radio.device = "/dev/serial/by-id/usb-SONOFF_SONOFF_Dongle_Plus_MG24_50ac8739e5a2ef11801e966661ce3355-if00-port0";
        radio.baudRate = 460800; # per sonoff's firmware
        radio.flowControl = false;
        backboneInterfaces = ["end0"];
        rest.listenAddress = "127.0.0.1";
      };
      services.dbus.packages = [pkgs.openthread-border-router];
      networking.firewall.trustedInterfaces = ["wpan0"];

      services.music-assistant = {
        enable = true;
        openFirewall = true;
        providers = ["airplay" "apple_music" "dlna"];
        # flaky tests :(
        package = pkgs.music-assistant.overrideAttrs {
          doInstallCheck = false;
        };
      };
      systemd.services.music-assistant.environment.MASS_APP_VARS_FILE = "/etc/music-assistant/app_vars.json";
    };
  };
}
