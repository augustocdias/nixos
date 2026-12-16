# System reference

[AGENTS.md](../AGENTS.md) owns the module conventions and the host table.

## Composition

Each host in `modules/hosts.nix` names a host aspect, plus a user aspect for `augusto` on laptop (`user-linux`), macmini (`user-macos`) and mac-hermes (`user-server`). `user-linux` and `user-macos` include `user-base`; `user-server` takes only the shell, editor, Git, gpg and fonts. mac-hermes adds a second user, `hermes` (`user-hermes`). raspi has a host aspect only.

`modules/defaults.nix` explicitly lets hosts receive their users' OS content through `den.batteries.user-aspects`. This preserves system settings carried by the user aspects without relying on Den's transition default. Keep `user-shell` in `den.schema.user.includes`, not `den.default.includes`: the default runs in both host and user scopes and duplicates the shell provider.

All Neovim plugin inputs carry the `nvim-` prefix, so `nix flake update nvim-*` updates them alone. Keep the prefix on new plugin inputs.

To inspect built outputs, use the `nixos` MCP store interface: `{"action":"store","type":"ls","query":"/nix/store/..."}` lists a directory and `{"action":"store","type":"read","query":"/nix/store/..."}` reads a file, such as a wrapper, generated config, or `nix-support/` metadata.

<a id="macos-nix-darwin-host--macmini"></a>

## macOS (nix-darwin) host: `macmini`

`modules/hardware/macmini/macmini.nix` defines the host and includes the voice service aspects. Put Darwin config in a `darwin = { ... }` aspect block.

- **Homebrew** runs with `cleanup = "zap"`, so activation uninstalls any cask not declared in `macmini.nix`. Declare every cask there.
- **EurKEY-Next** is built from the `eurkey-next` input and copied into `/Library/Keyboard Layouts/` by a post-activation script.
- **SSH**: `services.openssh.enable` starts sshd through `launchctl`, which avoids the Full Disk Access that `systemsetup -setremotelogin` needs. nix-darwin renders the authorized key to `/etc/ssh/nix_authorized_keys.d/augusto` and points sshd's `AuthorizedKeysCommand` at it. `~/.ssh/authorized_keys` is unmanaged.
- **Power**: the host never sleeps and restarts after power failure, because the voice stack depends on it.
- **Window management**: see [Desktop](desktop.md#window-management--omniwm).

### launchd services

launchd system daemons inherit only `PATH`, with no `HOME`. Each daemon that needs a home sets one (Ollama uses `/var/lib/ollama`). Each daemon logs stdout and stderr to `/var/log/<name>.log`. Each service aspect owns its own state-directory activation.

### Ollama

`modules/services/ollama/ollama.nix` owns the server and the model loader.

- **Generation models**: `ollamaModels` in `ollama.nix` lists what the loader pulls: the models Open WebUI offers and the ones every mac-hermes profile names in `hermes-agent/_models.nix` and `_fallbacks.nix`. Keep the two in step. The daemon listens on every interface (`OLLAMA_HOST=[::]:11434`), so mac-hermes reaches it as `macmini.home:11434`, a name the router's DNS serves. Use the router name, not mDNS `.local`: Go programs such as the static `coder` CLI resolve only through resolved's DNS stub, which never consults Avahi. Ollama has no auth: anything on the LAN can spend the cloud subscription.
- **Cloud models**: `:cloud` tags run on ollama.com through the local server, so consumers keep using the daemon. The daemon signs requests with `/var/lib/ollama/.ollama/id_ed25519` (its `HOME`), not your user key. Register that key once with `sudo HOME=/var/lib/ollama ollama signin`, or paste its `.pub` at ollama.com → Settings → Keys. Until then, cloud pulls fail and the loader keeps retrying. Setting `OLLAMA_NO_CLOUD` would refuse every cloud request.
- **Model loader**: models are declared in Nix but not hash-pinned. `ollama-model-loader` polls `127.0.0.1:11434/api/version`, because launchd has no ordering, then pulls each model. It retries only on failure, and re-pulling an existing model is a no-op. Keep it this way. True pinning would need a live server for `ollama create`, double the disk use, and lose the model's chat and tool-call template.
- **Package**: `_package.nix` installs the official Darwin release archive intact under `libexec/ollama`. Leave it without fixup, stripping, or re-signing. `packages.<system>.ollama-darwin-source` builds on Linux and Darwin; `ollama-bin` exists only on Darwin.
- **MLX scheduling**: the Ollama MLX runner runs each request's full pipeline before accepting the next one (see the [runner source](https://github.com/ollama/ollama/blob/v0.40.11/mlxrunner/runner.go)). `OLLAMA_NUM_PARALLEL` adds no generation slots on this path, so long background calls queue foreground chat. Raising parallelism or lowering the context cap does not change that. Apply llama.cpp concurrency assumptions only to llama.cpp runners. Compare another model or backend only during a planned interruption of the shared service. Cloud models skip the local runner.
- **Metal**: a root daemon uses Metal (`library=Metal name=MTL0 description="Apple M4"`). A one-off `llama-server GPU discovery watchdog timed out` on a cold start is harmless and does not mean a CPU fallback.

### Coder and Podman

The M4 gives mac-hermes's programmer, QA and reviewer their build capacity (see [Coder workspaces](coding-agents.md#coder-workspaces)).

- **Coder** (`modules/services/coder/coder.nix`): `coder server` as a launchd daemon running as `augusto`, because its built-in PostgreSQL refuses root and the Podman socket is his. State lives in `/var/lib/coder`, logs in `/var/log/coder.log`. It serves plain HTTP on port 3000, with access URL `http://macmini.home:3000`; nothing exposes it publicly. Until `/var/lib/coder/owner-created` exists, the start script binds `127.0.0.1:3000` only, so nobody else on the LAN can claim the first owner account; afterwards it binds `0.0.0.0:3000`. Server settings and their reasons:
  - `CODER_MAX_TOKEN_LIFETIME=8760h`: caps member tokens at a year (Coder's default cap is 100 years). Tokens still default to 168h unless created with `--lifetime`, and admins' tokens cap at 168h (`--max-admin-token-lifetime`), so `hermes` must be a member and its token created with `--lifetime 8760h`.
  - STUN disabled and direct connections blocked: workspaces sit behind the Podman VM's NAT on a LAN-only server, so every connection relays through Coder's built-in DERP.
  - Path-based apps off, GitHub default external auth off (Git authenticates with the agent key forwarded from mac-hermes), update check and telemetry off, connection logs kept 30 days.
- **Podman machine** (`podman` aspect, darwin class): a launchd daemon starts the VM at boot as `augusto`, one-shot with `AbandonProcessGroup` so launchd leaves the VM running when the start command exits. Before starting, it sets the stopped machine to all CPUs, 16 GiB memory, a 300 GiB disk (it can only grow) and rootful; each `machine set` that fails is logged and the start goes on. Podman puts the API socket at `$TMPDIR/podman/podman-machine-default-api.sock` (`pkg/machine/env/dir.go`), and a launchd daemon has no `TMPDIR`. Both the daemon and Coder's start script therefore use `getconf DARWIN_USER_TEMP_DIR`, augusto's login-session `TMPDIR`, so Coder's `DOCKER_HOST` finds the socket whether the daemon or augusto's shell started the VM. Rootful changes only the socket's target inside the VM, not this host path (podman `pkg/machine/shim/networking.go`). Whether the VM starts before anyone logs in is unverified; check `/var/log/podman-machine.log` after a reboot.
  - **Why rootful**: Docker-API clients (compose, Testcontainers) create containers with `OomScoreAdj: 0`. Podman 6.1.4 clamps that to the caller's value at container start but not in `exec` specs, so crun's write of 0 fails (`write to /proc/self/oom_score_adj: Permission denied`) wherever the caller runs above 0 without `CAP_SYS_RESOURCE`. A rootless machine runs Podman under `user@.service`, which sets `OOMScoreAdjust=100`, so `docker exec`, healthchecks and Testcontainers exec waits would all fail inside a workspace. Rootful workspaces hold real root in the VM.
  - Switching an existing rootless machine to rootful leaves earlier workspace volumes in the rootless store, invisible to Coder; rebuilt workspaces start with empty volumes.
- **Template**: `modules/services/coder/templates/nix/main.tf` is the generic `nix` template (Docker provider). The workspace container runs `nixos/nix` as root with `HOME=/home/hermes`, the same home path as the `hermes` user on mac-hermes, so a card's checkout path means the same on both sides. `nix profile add` installs into `/home/hermes/.nix-profile`, which the container's `PATH` lists first. The startup script installs direnv, Podman, the Docker CLI and Compose, clones the `repo` parameter at `branch` into `/home/hermes/dev/<name>`, runs `direnv allow` when the repository has an `.envrc`, and warms `nix develop`. Named volumes keep `/home/hermes`, `/nix` and `/var/lib/containers` across rebuilds; deleting the workspace removes them. Containers cannot resolve `macmini.home`, so the agent's init script dials `host.containers.internal` in place of the access URL's host. The `nixos/nix` image has no `/etc/os-release`, and the agent's resource monitor exits the agent without one (`no valid /etc/<distrib>-release file found`, then `agent has lost connection`), so the entrypoint writes a minimal one first. The `nixos/nix` image is kept on workspace deletion (`keep_locally`): other workspaces share it, and removing it while one runs fails the delete. A private repository fails the startup clone; workers clone it over SSH with the forwarded agent key.
  - **Nested Podman**: the container runs privileged and the startup script starts `podman system service` on `/run/podman/podman.sock`, which the agent exports as `DOCKER_HOST`. `docker compose`, `podman compose` (it delegates to `docker-compose`) and Testcontainers work unchanged: bind mounts such as `./src` resolve inside the workspace, published ports land on the workspace's `localhost`, and images and volumes persist in the `/var/lib/containers` volume. The container runs no systemd, so Podman uses `cgroupfs`, file events, and a startup-script loop that runs `podman healthcheck run` on every container each 5 seconds; without it `depends_on: service_healthy` waits forever. The startup script waits for the Podman socket before it exits, because Coder reports the workspace ready when the script ends.
  - **Security**: privileged workspaces can reach the VM's kernel and devices, so one workspace can reach the others and the Podman machine. The VM is the boundary to macOS.
  - Check nested Podman inside a workspace with `docker info` (server is Podman, driver `overlay`) and a compose stack with a healthcheck.
- **Bootstrap by hand**, once, as `augusto` unless noted:
  1. `podman machine init`, then switch so the launchd daemon sizes it and makes it rootful.
  2. Create the first owner while Coder listens on loopback only: open `http://127.0.0.1:3000` on the M4 (or through `ssh -L 3000:127.0.0.1:3000 macmini` from the laptop) and sign up. Then open it to the LAN: `touch /var/lib/coder/owner-created` and `sudo launchctl kickstart -k system/org.nixos.coder`.
  3. Create the `hermes` Coder user as a member, log in as it and run `coder tokens create --lifetime 8760h`; store the token as `coder_token` in `modules/hardware/mac-hermes/secrets.yaml`.
  4. Push the template with `coder templates push nix -d modules/services/coder/templates/nix`, then `coder templates edit nix --default-ttl 4h --activity-bump 1h`. Template autostop is template metadata, which the template's Terraform cannot set.

### Other macmini services

Open WebUI and Laya are described in [Open WebUI](voice-services.md#open-webui) and [Laya](voice-services.md#laya). LibreTranslate listens on port 5001 because AirPlay holds port 5000.

<a id="raspberry-pi-host--raspi"></a>

## Raspberry Pi host: `raspi`

Headless Home Assistant appliance, reachable as `home.local`. Defined by `modules/hardware/raspi/raspi.nix`, which includes the `home-assistant` and `mosquitto` aspects.

- **No Home Manager user**, because the `user-*` aspects pull in nightly Neovim and its plugins. `augusto` is a plain OS user with passwordless sudo, so `--target-host` deploys run unattended.
- **Host-local basics**: timezone, locale, console, users, and networking are set inline in `raspi.nix`. The shared `networking`, `boot`, `locale`, and `users` aspects are laptop-shaped (Bluetooth audio profiles, GRUB/Plymouth/LUKS, hunspell, a `hashedPasswordFile`), so raspi leaves them out.
- **Boot**: nixos-raspberrypi with `boot.loader.raspberry-pi.bootloader = "kernel"`. The GPU firmware loads the kernel directly, without u-boot or `extlinux.conf`. `raspberry-pi-4.base` already sets `enable`, `arm_64bit`, `enable_uart`, `avoid_warnings`, and `hardware.enableRedistributableFirmware`.
- **Vendor kernel**: `linuxPackages_rpi4` comes from the nixos-raspberrypi flake, built against its own nixpkgs, so `nixos-raspberrypi.cachix.org` serves it prebuilt. The laptop needs that cache in `modules/defaults.nix` because it builds the closure. The kernel lacks the `target` and `buildDTBs` passthru attributes that current nixpkgs reads, so `vendorLinuxPackages` adds them with `overrideAttrs`. Passthru does not change `drvPath`, so the cache still hits. `hardware.deviceTree.enable` is set explicitly because its default reads `buildDTBs`, and the bootloader installer copies the generation's `dtbs` to the firmware partition.
- **Bluetooth** needs the vendor kernel plus `raspberry-pi-4.bluetooth`, which sets `krnbt=on` so `hci0` binds without `btattach`. Generic `pkgs.linuxPackages` does not bring BLE up on this board.
- **GPIO and PWM**: the `gpio` group, `iomem=relaxed`, and udev rules are inlined in `raspi.nix`. To enable `pwm0`, add a `dtoverlay` through `hardware.raspberry-pi.config`, not through `hardware.deviceTree.overlays`.
- **Install disk**: `installDisk` in `raspi.nix` only affects the disko format step. Confirm it names the card reader with `lsblk -o NAME,SIZE,TRAN,FSTYPE` before running disko. Runtime `fileSystems` resolve through `/dev/disk/by-partlabel/disk-main-*`.
- **Networking**: systemd-networkd with DHCP, resolved, and avahi publishing `home.local`. The router holds a static DHCP reservation, because the HomeKit bridge (port 21064) is IP-sensitive. The board has no RTC, so the clock is wrong until timesyncd syncs a few seconds into boot.
- **Secrets**: the `secrets` aspect is Home Manager only, so `raspi.nix` imports sops-nix at NixOS level with `sops.age.keyFile = /var/lib/sops-nix/key.txt`. The host's age key is a recipient of `env.yaml`, so the Pi never needs the YubiKey. Re-keying needs the YubiKey on the laptop. `sops-install-secrets` validates declared secrets against `env.yaml` at build time, so a missing key fails on the laptop, not during activation on the Pi.
- **journald** is capped in `raspi.nix` to limit flash wear.

### MQTT broker

The `mosquitto` aspect (`modules/services/mosquitto.nix`) runs mosquitto on port 1883, reachable on the LAN without TLS and not port-forwarded. Every client authenticates.

- **Add a consumer** with one entry in the `consumers` attrset and a matching `mqtt_<name>_password` secret in `env.yaml`. Each consumer gets its own password and ACL.
- `passwordFile` takes the plaintext; `mosquitto_passwd -U` hashes it at activation. The password file and ACL reach the service through systemd `LoadCredential`, read as root before privileges drop, so a default root-owned `0400` secret needs no `owner` or `mode`.
- Changing the consumer set restarts the broker, because `preStart` regenerates the password and ACL files. `persistence` keeps subscriptions and retained messages across restarts.

<a id="mac-hermes-host--mac-hermes"></a>

## Hermes host: `mac-hermes`

An Intel Mac mini (Mid-2011, Macmini5,x, 16 GB) running NixOS and the always-on Hermes (see [Work Hermes](coding-agents.md#work-hermes)). `modules/hardware/mac-hermes/mac-hermes.nix` holds the disk, boot, hardware and network; `server-base` (`modules/core/server-base.nix`) holds the hardening any server reuses. It is too slow for large builds, so programmer, QA and reviewer build in Coder workspaces on the M4.

- **Users**: `augusto` administers the machine with passwordless sudo, for unattended deploys. Hermes runs unsandboxed, so it runs as `hermes` (uid 1001, lingering), which `mac-hermes.nix` keeps out of `wheel` (den's `primary-user` battery adds it to every user) and out of Nix's trusted users. A compromised worker reaches `hermes`'s files, its secrets, the agent Git key and the Coder token, but not root or `augusto`. Manage it from `augusto` with `sudo -iu hermes`, `systemctl --user -M hermes@ restart hermes-gateway` and `journalctl --user -M hermes@ -u hermes-gateway`, or log in as `hermes@` directly.
- **Login**: only the YubiKey key in `server-base` logs in, as `augusto` or `hermes`; `authorizedKeysInHomedir` is off, so a key dropped into `~/.ssh/authorized_keys` is ignored. The agent key signs and pushes Git but never logs in. Port 22 is the only open TCP port, plus mDNS; there is no Hermes listener.
- **Clients**: the `security` aspect gives laptop and macmini an `ssh mac-hermes` match block (`mac-hermes.local`) that forwards the local gpg-agent extra socket (the supervised agent's socket-unit path, not `gpg-agent.conf`'s `extra-socket`) to mac-hermes's `/run/user/1000/gnupg/S.gpg-agent`, where `user-server`'s `gpg` uses it; mac-hermes runs no gpg-agent. `user-server` creates that directory, and `StreamLocalBindUnlink` replaces a stale socket. Home Manager owns `~/.ssh/config` on both clients; an unmanaged file found at activation moves to `config.hm-bak`.
- **Hermes Desktop** reaches the gateway through its native SSH connection as `hermes@mac-hermes.local`, added by hand in the app on the laptop and on the macmini (Homebrew cask `hermes-desktop`, which tracks upstream releases rather than the pinned Hermes); that user gets no gpg forwarding. It connects only while the YubiKey is plugged in.
- **Boot and disk**: systemd-boot with EFI variables on the Mac's 64-bit EFI. Disko lays out a GPT disk with an ESP and an ext4 root on `/dev/sda`; confirm the internal drive with `lsblk` in the installer before running disko.
- **Hardware**: Intel microcode and redistributable firmware. The `power-on-after-failure` unit clears bit 0 (`AFTERG3_EN`) of the PCH's `GEN_PMCON_3` register at every boot (`setpci -s 00:1f.0 0xa4.b=0:1`), so the machine powers on when power returns. Test it once by pulling the plug.
- **Networking**: wired only, networkd with DHCP on Ethernet (`en*`); resolved; Avahi publishes `mac-hermes.local`. The Broadcom BCM4331 Wi-Fi is left without a driver: its only full driver, `broadcom_sta`, is marked insecure in nixpkgs.
- **Secrets**: `modules/hardware/mac-hermes/secrets.yaml` holds `github_token`, `agent_ssh_key` and `coder_token` for `hermes`, never the shared `env.yaml`. sops-nix checks declared keys at build time, so mac-hermes does not build until every key exists; edit them with the YubiKey (`sops modules/hardware/mac-hermes/secrets.yaml`). One age key at `/var/lib/sops-nix/key.txt` serves NixOS and `hermes`'s Home Manager sops, owned by `hermes` (uid 1001, gid 100). Generate it on the laptop before installing, add its public key to the file's `.sops.yaml` rule, run `sops updatekeys` on the file, and pass the key to nixos-anywhere with `--extra-files <dir> --chown /var/lib/sops-nix 1001:100`, where `<dir>` holds `var/lib/sops-nix/key.txt`. Without the key the Hermes Git agent, wiki sync, Coder and the `gh` token fail.
- **gpg as augusto** uses the forwarded YubiKey but needs the public key once: `gpg --fetch-keys https://keys.openpgp.org/vks/v1/by-fingerprint/7D8396F74725A208D835CE3730E62A1E4F078650`.
- **Runtime setup by hand**, as `hermes`: chat channels (`hermes gateway setup`), WhatsApp pairing for Livia (`hermes -p livia whatsapp`), the Home Assistant MCP logins (see [Coding agents](coding-agents.md#household-profiles)), and repository checkouts in `~/dev` for the local profiles.
- **Cutover**: deploy mac-hermes and pair Livia's WhatsApp there before switching the M4, which drops its Hermes.

## Security

- **Disk**: the laptop root is LUKS (`modules/hardware/laptop/laptop.nix`) with TPM2 auto-unlock.
- **PAM**: fingerprint and U2F (YubiKey) are `sufficient` alternatives for sudo, polkit, and login. U2F config applies only when `modules/security/_u2f_keys` exists.
- **Secrets**: sops-nix with a per-machine age key plus the YubiKey GPG master key. The YubiKey GPG key also handles git signing, SSH auth through gpg-agent, and the password store.
- **Users**: `users.mutableUsers = false`. The laptop password comes from `/etc/nixos/secrets/augusto-password`.
- **Agent sandbox (Linux)**: `claude` and `omp` run inside the shared bubblewrap jail. See [Agent sandbox](coding-agents.md#agent-sandbox-linux-only).

## Common operations

```bash
# Rebuild the laptop
sudo nixos-rebuild switch --flake .

# Rebuild the macmini
darwin-rebuild switch --flake .

# Install mac-hermes from the NixOS USB installer (root login there; confirm the disk first)
nix run github:nix-community/nixos-anywhere -- --flake .#mac-hermes root@<installer address>

# Deploy mac-hermes, built on the laptop
nixos-rebuild switch --flake .#mac-hermes --target-host augusto@mac-hermes.local --sudo

# Deploy the Pi: built on the laptop through aarch64 binfmt, closure pushed over SSH
nixos-rebuild switch --flake .#raspi --target-host augusto@home.local --sudo

# Partition and install the Pi's card from the laptop's reader (confirm installDisk first)
sudo nix run github:nix-community/disko -- --mode destroy,format,mount --flake .#raspi
sudo nixos-install --root /mnt --flake .#raspi --no-root-password
sudo umount -R /mnt

# Regenerate flake.nix after changing module inputs
nix run .#write-flake

# Update Neovim plugins
update-nvim                      # or: nix flake update nvim-*

# Update flake inputs, HA and Ollama pins, Firefox and Thunderbird extensions
update-system
update-system --skip-pins        # skip the HA and Ollama pins

# Bump one hand-pinned Home Assistant source (needs the dev shell)
nix-update -f ~/nixos -F --build --version=stable hass-status-card

# Update Firefox or Thunderbird extensions alone
update-firefox
update-thunderbird

# Dev shell (nix tooling, sops, linters); direnv enters it through `.envrc`
nix develop
nix fmt                          # alejandra

# Dev shell for Neovim plugin development
nix develop .#nvim-dev

# Update herdr plugin sources (herdr itself follows nixpkgs)
nix flake update herdr-plugin-browser

# Update omp, terminal-browser and Herdr together
nix flake update llm-agents
```

`update-system` pin handling needs `nix-update` from the dev shell and reports per-pin failures in its final summary. HA pins are built after updating. The Ollama pin updates only its source; on Darwin it also builds `ollama-bin`, and on Linux Darwin build and runtime verification remain outstanding. Pin updates neither activate services nor change model tags.
