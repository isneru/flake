{ ... }:
{
  flake.modules.nixos.hyprland =
    { ... }:
    {
      programs.hyprland.enable = true;
      programs.uwsm.enable = true;
    };

  flake.modules.homeManager.hyprland =
    {
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      wallpaper-output = pkgs.writeShellApplication {
        name = "wallpaper-output";
        runtimeInputs = [
          # keep-sorted start
          pkgs.awww
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.hyprland
          pkgs.jq
          # keep-sorted end
        ];
        text = builtins.readFile ../../scripts/hyprland/wallpaper-output.sh;
      };
      lost-windows = pkgs.writeShellApplication {
        name = "lost-windows";
        runtimeInputs = [
          # keep-sorted start
          pkgs.coreutils
          pkgs.gawk
          pkgs.gnugrep
          pkgs.gnused
          pkgs.hyprland
          pkgs.jq
          pkgs.xdotool
          pkgs.xorg.xprop
          pkgs.xorg.xwininfo
          # keep-sorted end
        ];
        text = builtins.readFile ../../scripts/hyprland/lost-windows.sh;
      };
    in
    {
      home.packages = [ pkgs.awww ];

      system-manager.commands.lost = {
        package = lost-windows;
        desc = "list X11 windows lost off-screen, or bring one back by id";
      };

      system-manager.commands."wallpaper output" = {
        package = wallpaper-output;
        desc = "paint the shown wallpaper on one output";
      };

      xdg.configFile."hypr/extra.lua".text = lib.mkMerge [
        (lib.mkBefore "return function(bind, MOD, blur)")
        (lib.mkAfter "end")
      ];

      xdg.configFile."hypr/hyprland.lua".source =
        utils.create_symlink "${utils.dotfiles}/hyprland/hyprland.lua";

      xdg.configFile."xkb/rules/evdev".source =
        utils.create_symlink "${utils.dotfiles}/hyprland/xkb/rules/evdev";
      xdg.configFile."xkb/symbols/custom".source =
        utils.create_symlink "${utils.dotfiles}/hyprland/xkb/symbols/custom";

      theme-engine.apps.hyprland = {
        target = "~/.config/hypr/theme-colors.lua";
        template = builtins.readFile ./theme-colors.lua.tmpl;
        reload = [
          "hyprctl"
          "reload"
        ];
      };
    };
}
