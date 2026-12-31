{ inputs, ... }:
{
  flake.modules.homeManager.screencast =
    { pkgs, ... }:
    let
      picker = pkgs.writeShellApplication {
        name = "bare-share-picker";
        runtimeInputs = [
          # keep-sorted start
          inputs.quickshell.packages.${pkgs.stdenv.hostPlatform.system}.default
          pkgs.coreutils
          pkgs.jq
          pkgs.lswt
          pkgs.slurp
          pkgs.xdg-desktop-portal-hyprland
          # keep-sorted end
        ];
        text = builtins.readFile ../../scripts/screencast/share-picker.sh;
      };
    in
    {
      xdg.configFile."hypr/xdph.conf".text = ''
        screencopy {
            custom_picker_binary = ${picker}/bin/bare-share-picker
            max_fps = 60
        }
      '';

      xdg.configFile."xdg-desktop-portal-wlr/config".text = ''
        [screencast]
        chooser_type=simple
        chooser_cmd=${picker}/bin/bare-share-picker
        max_fps=60
      '';
    };
}
