{ lib, ... }:
let
  outfit =
    pkgs:
    pkgs.runCommand "outfit-font" { } (
      lib.concatStrings (
        lib.mapAttrsToList
          (weight: hash: ''
            install -Dm444 ${
              pkgs.fetchurl {
                url = "https://raw.githubusercontent.com/Outfitio/Outfit-Fonts/902773808eb372f70fb34e8946dd1ffe604efc79/fonts/ttf/Outfit-${weight}.ttf";
                inherit hash;
              }
            } $out/share/fonts/truetype/Outfit-${weight}.ttf
          '')
          {
            Regular = "sha256-O2SsT2q2qO693UsLwDyBHENgLhHhdjgqsO5r5hWrhhs=";
            Medium = "sha256-3I2SEvxXVWpV0B6GMHH3J81iZLdI4oiF2FOAeusYYUI=";
            SemiBold = "sha256-vy4dKm7CpnlS6LNu3SsrufNAwM3RCwrVFFtNu8Ezlgg=";
            Bold = "sha256-9iC2lYLgbX4bO73nTtjFh26tq7A4OQeA2yo0FKFJAZc=";
          }
      )
    );
  obel-mono =
    pkgs:
    pkgs.runCommand "obel-mono-nerd-font" { nativeBuildInputs = [ pkgs.nerd-font-patcher ]; } ''
      mkdir -p $out/share/fonts/truetype
      for font in ${
        pkgs.fetchzip {
          url = "https://typographic.systems/download/ObelMono-1.004-ttf.zip";
          hash = "sha256-9rnpFs9QKpBF9BpItYAEoGqXSlTSBOGx/w3Co3zT9yg=";
        }
      }/static/*.ttf; do
        nerd-font-patcher --complete --mono --careful --quiet --no-progressbars \
          --outputdir $out/share/fonts/truetype "$font"
      done
    '';
  lucide-term =
    pkgs:
    pkgs.runCommand "lucide-term"
      { nativeBuildInputs = [ (pkgs.python3.withPackages (p: [ p.fonttools ])) ]; }
      ''
        python3 ${../../scripts/appearance/lucide_term.py} ${pkgs.lucide}/share/fonts/truetype/Lucide.ttf $out
      '';
in
{
  flake.lib.lucide-term = lucide-term;
  flake.lib.obel-mono = obel-mono;
  flake.lib.outfit = outfit;

  flake.modules.nixos.appearance =
    { pkgs, ... }:
    {
      fonts.packages = with pkgs; [
        # keep-sorted start
        nerd-fonts.blex-mono
        nerd-fonts.caskaydia-cove
        nerd-fonts.commit-mono
        nerd-fonts.departure-mono
        nerd-fonts.fira-code
        nerd-fonts.geist-mono
        nerd-fonts.go-mono
        nerd-fonts.googlesanscode
        nerd-fonts.iosevka-term
        nerd-fonts.jetbrains-mono
        nerd-fonts.martian-mono
        nerd-fonts.victor-mono
        # keep-sorted end
        (lucide-term pkgs)
        (obel-mono pkgs)
        (outfit pkgs)
      ];
    };

  flake.modules.homeManager.appearance =
    { pkgs, ... }:
    {
      home.pointerCursor = {
        enable = true;
        name = "Bibata-Modern-Ice";
        package = pkgs.bibata-cursors;
        size = 20;
        dotIcons.enable = false;
        gtk.enable = true;
        x11.enable = true;
      };
    };
}
