{ ... }:
{
  flake.modules.nixos.nix = {
    programs.nix-ld.enable = true;

    programs.nh = {
      enable = true;
      flake = "/home/neru/flake";
    };

    nixpkgs.config.allowUnfree = true;

    nix.settings.warn-dirty = false;
    nix.settings.experimental-features = [
      "nix-command"
      "flakes"
    ];
    nix.gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 7d";
    };
    nix.optimise.automatic = true;
  };
}
