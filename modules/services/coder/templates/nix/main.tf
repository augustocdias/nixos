# Generic Nix workspace: clones `repo` at `branch` into /home/hermes/dev and warms its flake devshell.
# /home/hermes mirrors mac-hermes's hermes home, so card paths mean the same on both sides.
terraform {
  required_providers {
    coder  = { source = "coder/coder" }
    docker = { source = "kreuzwerker/docker" }
  }
}

# DOCKER_HOST, set on the coder daemon, points at the Podman machine's API socket.
provider "docker" {}

data "coder_provisioner" "me" {}
data "coder_workspace" "me" {}
data "coder_workspace_owner" "me" {}

data "coder_parameter" "repo" {
  name         = "repo"
  display_name = "Repository"
  description  = "Git URL to clone; empty for a blank workspace."
  type         = "string"
  default      = ""
  mutable      = false
}

data "coder_parameter" "branch" {
  name         = "branch"
  display_name = "Branch"
  description  = "Branch to check out; empty for the default branch."
  type         = "string"
  default      = ""
  mutable      = false
}

locals {
  name = "coder-${data.coder_workspace_owner.me.name}-${lower(data.coder_workspace.me.name)}"
}

resource "coder_agent" "main" {
  arch = data.coder_provisioner.me.arch
  os   = "linux"
  dir  = "/home/hermes"
  env = {
    HOME        = "/home/hermes"
    REPO        = data.coder_parameter.repo.value
    BRANCH      = data.coder_parameter.branch.value
    DOCKER_HOST = "unix:///run/podman/podman.sock"
  }
  startup_script = <<-EOT
    set -u
    mkdir -p /home/hermes/dev
    command -v direnv >/dev/null || nix profile add nixpkgs#direnv nixpkgs#nix-direnv
    # Hermes's rtk-rewrite plugin rewrites commands to `rtk …` before they reach this workspace.
    command -v rtk >/dev/null || nix profile add nixpkgs#rtk
    mkdir -p ~/.config/direnv
    echo 'source $HOME/.nix-profile/share/nix-direnv/direnvrc' > ~/.config/direnv/direnvrc
    # Nested Podman serves the Docker API on DOCKER_HOST for compose and Testcontainers.
    command -v podman >/dev/null || nix profile add nixpkgs#podman nixpkgs#docker-client nixpkgs#docker-compose
    mkdir -p /etc/containers /run/podman ~/.docker/cli-plugins
    ln -sf "$(readlink -f "$(command -v docker-compose)")" ~/.docker/cli-plugins/docker-compose
    echo '{"default":[{"type":"insecureAcceptAnything"}]}' > /etc/containers/policy.json
    echo 'unqualified-search-registries = ["docker.io"]' > /etc/containers/registries.conf
    # The container runs no systemd.
    printf '[engine]\ncgroup_manager = "cgroupfs"\nevents_logger = "file"\n' > /etc/containers/containers.conf
    nohup podman system service --time=0 unix:///run/podman/podman.sock >/tmp/podman-service.log 2>&1 &
    # The agent reports ready when this script exits, so a worker's first docker call needs the socket up.
    for _ in $(seq 100); do [ -S /run/podman/podman.sock ] && break; sleep 0.1; done
    # Podman schedules healthchecks with systemd timers, so without systemd none run and `service_healthy` waits forever.
    # limit: polls every 5s, ignoring each check's own interval; revisit if Podman gains timers without systemd.
    nohup sh -c 'while sleep 5; do podman ps -q | xargs -r -n1 podman healthcheck run; done' >/dev/null 2>&1 &
    [ -n "$REPO" ] || exit 0
    dest=/home/hermes/dev/$(basename "$REPO" .git)
    if [ ! -d "$dest/.git" ]; then
      # A private repository fails here without credentials; workers clone it over SSH with the forwarded agent.
      git clone $${BRANCH:+--branch "$BRANCH"} "$REPO" "$dest" || exit 0
    fi
    cd "$dest"
    [ -f .envrc ] && direnv allow
    [ -f flake.nix ] && nix develop --command true
    exit 0
  EOT
}

# Volumes outlive the container, so a reused workspace keeps its clones, caches and Nix store.
resource "docker_volume" "home" {
  name = "${local.name}-home"
  lifecycle {
    ignore_changes = all
  }
}

resource "docker_volume" "nix" {
  name = "${local.name}-nix"
  lifecycle {
    ignore_changes = all
  }
}

resource "docker_volume" "containers" {
  name = "${local.name}-containers"
  lifecycle {
    ignore_changes = all
  }
}

resource "docker_image" "nix" {
  name = "docker.io/nixos/nix:latest"
  # Other workspaces share the image; removing it on destroy fails while one of them runs.
  keep_locally = true
}

resource "docker_container" "workspace" {
  count    = data.coder_workspace.me.start_count
  image    = docker_image.nix.image_id
  name     = local.name
  hostname = data.coder_workspace.me.name
  # Nested Podman needs it; the Podman machine VM is the boundary to macOS.
  privileged = true
  # The agent dials host.containers.internal, Podman's name for the host, in place of the access URL's host.
  # nixos/nix has no /etc/os-release, and the agent's resource monitor exits the agent without one.
  entrypoint = ["sh", "-c", join("\n", [
    "[ -e /etc/os-release ] || printf 'ID=nixos\\nNAME=NixOS\\n' > /etc/os-release",
    replace(coder_agent.main.init_script, regex("//([^:/]+)", data.coder_workspace.me.access_url)[0], "host.containers.internal"),
  ])]
  env = [
    "CODER_AGENT_TOKEN=${coder_agent.main.token}",
    "HOME=/home/hermes",
    # The image's PATH names root's profile; `nix profile add` installs into $HOME's.
    "PATH=/home/hermes/.nix-profile/bin:/root/.nix-profile/bin:/nix/var/nix/profiles/default/bin:/nix/var/nix/profiles/default/sbin",
    "NIX_CONFIG=experimental-features = nix-command flakes",
  ]
  volumes {
    container_path = "/home/hermes"
    volume_name    = docker_volume.home.name
  }
  volumes {
    container_path = "/nix"
    volume_name    = docker_volume.nix.name
  }
  volumes {
    container_path = "/var/lib/containers"
    volume_name    = docker_volume.containers.name
  }
}
