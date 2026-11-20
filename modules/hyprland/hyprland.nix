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
          # keep-sorted end
        ];
        text = builtins.readFile ../../scripts/hyprland/wallpaper-output.sh;
      };
    in
    {
      home.packages = [ pkgs.awww ];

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
