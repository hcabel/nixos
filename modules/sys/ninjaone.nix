{ config, lib, ... }:

# Everping manages Linux boxes with NinjaOne, whose agent ships only as a .deb
# and .rpm and self-updates by having a systemd timer overwrite its own binaries
# in place. A repackaged Nix derivation therefore breaks on every vendor agent
# update — freshly downloaded ELFs have no Nix interpreter or RPATH — and those
# updates are not ours to schedule. So the stock RPM runs untouched inside a
# privileged Fedora container with systemd as PID 1, the approach DTC-Inc built
# for rpm-ostree hosts (github.com/DTC-Inc/ninjaone-fedora-container). The agent,
# its patcher timer and the Lockhart backup daemon get the ordinary FHS and
# service manager they expect, and nothing is ever written into the host's /opt.
#
# What NinjaOne genuinely sees this way: real hostname, hardware, disks and
# SMART. What it does not: installed software and patch compliance describe the
# container's rpmdb and dnf rather than this machine, and process monitoring only
# ever sees container processes, because systemd as PID 1 needs its own PID
# namespace and so rules out --pid=host.
{
  virtualisation.podman.enable = true;
  virtualisation.oci-containers.backend = "podman";

  # The URL carries the org installer token, so it lives in secrets.yaml. Podman
  # consumes it through --env-file, which means the secret's value has to be the
  # whole `NINJA_AGENT_URL=https://...` line and not just the URL.
  sops.secrets."ninjaone_agent_url".mode = "0400";

  virtualisation.oci-containers.containers.ninjarmm-agent = {
    # Pinned by digest rather than :latest so a rebuild can never swap a
    # privileged image with host root under us. Currently also tagged 0.7.0.
    image = "ghcr.io/dtc-inc/ninjaone-fedora-container@sha256:aac5ffe4d84ebcf8284940088ae6d8ee94f0989e0e2bffedc3f1293f9622a632";
    pull = "missing";

    hostname = config.networking.hostName;
    privileged = true;
    networks = [ "host" ];

    # Boots the image's systemd as PID 1 and gives it the tmpfs /run and /tmp it
    # needs; the container's own units are how the agent supervises itself.
    extraOptions = [ "--systemd=always" ];
    environment.container = "podman";
    environmentFiles = [ config.sops.secrets."ninjaone_agent_url".path ];

    volumes = [
      # The agent's identity (its NodeUid) and self-updates live here. Persisting
      # it across container recreation is what keeps the box checking in as the
      # same device instead of piling up duplicates in the console.
      "ninjarmm-agent:/opt/NinjaRMMAgent"

      "/dev:/dev"

      # Host / read-write at /host, with /proc pinned separately for the nsenter
      # handoff the image's `in-host` wrapper uses to run host binaries. rslave
      # so host mounts propagate in but container mounts never leak back out.
      "/:/host:rw,rslave"
      "/proc:/host/proc:ro,rslave"

      # Not in upstream, and needed only here: nearly all of /etc on NixOS is a
      # symlink into /etc/static and on into /nix/store. Those targets are
      # absolute, so without the store mounted at the same path everything under
      # /host/etc reads as a dangling symlink from inside the container.
      "/nix:/nix:ro"

      # Deliberately absent: upstream also mounts the host's /etc/os-release over
      # /usr/lib/os-release so the console reports the real OS. Left off, the
      # device reports Fedora — which is what the agent is actually running on,
      # is indistinguishable from the Fedora box it replaces, and keeps patch
      # scans pointed at a dnf that exists. Mounting it would surface NixOS in
      # the console and show patching as broken.
    ];
  };

  # The oci-containers module defaults to Restart=on-failure; an endpoint agent
  # that stops checking in gets someone chasing us about it, so match upstream's
  # quadlet and always bring it back.
  systemd.services.podman-ninjarmm-agent.serviceConfig.Restart = lib.mkForce "always";
}
