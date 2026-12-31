{ ... }:
{
  flake.modules.nixos.virtualisation = {
    # docker is root-equivalent: any process of neru can mount / in a container
    users.users.neru.extraGroups = [
      "libvirtd"
      "docker"
    ];
    virtualisation.libvirtd = {
      enable = true;
      onBoot = "ignore";
      onShutdown = "shutdown";
    };
    programs.virt-manager.enable = true;
    # Rootful, as in the SIDIS group's CI: a privileged k3s node container (deploy/config.laptop.sh)
    # does not start in rootless Docker. Replaced rootless on 24 December 2026; the daemon starts on
    # first use, not at boot
    virtualisation.docker = {
      enable = true;
      enableOnBoot = false;
    };
    networking.firewall.trustedInterfaces = [ "virbr0" ];
  };
}
