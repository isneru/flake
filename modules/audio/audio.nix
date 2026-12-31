{ ... }:
{
  flake.modules.nixos.audio = {
    security.rtkit.enable = true;

    services.pipewire = {
      enable = true;
      alsa.enable = true;
      pulse.enable = true;
      wireplumber.extraConfig."51-easyeffects-source"."monitor.alsa.rules" = [
        {
          matches = [ { "node.name" = "~alsa_input.*"; } ];
          actions.update-props."priority.session" = -1;
        }
      ];
    };
  };

  flake.modules.homeManager.audio =
    { pkgs, ... }:
    {
      services.easyeffects = {
        enable = true;
        package = pkgs.symlinkJoin {
          inherit (pkgs.easyeffects) pname version meta;
          paths = [ pkgs.easyeffects ];
          nativeBuildInputs = [ pkgs.makeBinaryWrapper ];
          postBuild = ''
            wrapProgram $out/bin/easyeffects \
              --set QT_QPA_PLATFORMTHEME kde \
              --set PLASMA_INTEGRATION_USE_PORTAL 1 \
              --prefix QT_PLUGIN_PATH : ${pkgs.kdePackages.plasma-integration}/lib/qt-6/plugins
          '';
        };
      };

      systemd.user.services.easyeffects.Service.ExecStartPre = [
        "${pkgs.python3}/bin/python3 ${../../scripts/audio/output-passthrough.py}"
        "${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file %E/easyeffects/db/graphrc --group Graph --key colorScheme automatic"
      ];
    };
}
