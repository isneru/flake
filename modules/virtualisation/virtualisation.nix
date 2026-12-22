{ ... }:
{
  flake.modules.nixos.virtualisation = {
    users.users.neru.extraGroups = [ "libvirtd" ];
    virtualisation.libvirtd = {
      enable = true;
      onBoot = "ignore";
      onShutdown = "shutdown";
    };
    programs.virt-manager.enable = true;
    # Rootless: no root-equivalent docker group, and no docker0 bridge on the host
    virtualisation.docker.rootless = {
      enable = true;
      setSocketVariable = true;
    };
    networking.firewall.trustedInterfaces = [ "virbr0" ];
  };
}
