{
  flake.modules.homeManager.bare =
    { pkgs, ... }:
    let
      bare-look = pkgs.writeShellApplication {
        name = "bare-look";
        runtimeInputs = [ ];
        text = builtins.readFile ../../scripts/bare/bare-look.sh;
      };

      wall-thumbs = pkgs.writeShellApplication {
        name = "wall-thumbs";
        runtimeInputs = with pkgs; [
          coreutils
          findutils
          gdk-pixbuf
        ];
        text = builtins.readFile ../../scripts/bare/wall-thumbs.sh;
      };

      wallhaven = pkgs.writeShellApplication {
        name = "wallhaven";
        runtimeInputs = with pkgs; [
          coreutils
          curl
          findutils
          gawk
          imagemagick
        ];
        text = builtins.readFile ../../scripts/bare/wallhaven.sh;
      };

      note = pkgs.writeShellApplication {
        name = "note";
        runtimeInputs = with pkgs; [
          coreutils
          findutils
          glibc.bin
        ];
        text = builtins.readFile ../../scripts/bare/note.sh;
      };
    in
    {
      system-manager.commands = {
        look = {
          package = bare-look;
          desc = "switch the look (flat or solid)";
        };
        note = {
          package = note;
          desc = "open a note";
        };
        wallhaven = {
          package = wallhaven;
          desc = "save a Wallhaven wallpaper at 1920x1080, or read the hues of some";
        };
        wall-thumbs = {
          package = wall-thumbs;
          desc = "make the palette's wallpaper thumbnails";
        };
      };
    };
}
