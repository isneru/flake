{ ... }:
{
  flake.modules.homeManager.music =
    { lib, pkgs, ... }:
    let
      ytm = pkgs.writeShellApplication {
        name = "ytm";
        runtimeInputs = [
          (pkgs.python3.withPackages (p: [
            p.yt-dlp
            p.ytmusicapi
          ]))
        ];
        text = ''
          exec python3 ${./ytm.py} ${lib.getExe pkgs.mpv} \
            --no-config --idle=yes --vid=no --no-terminal \
            --ytdl-format=bestaudio --prefetch-playlist=yes \
            --audio-client-name=ytmusic \
            --script=${pkgs.mpvScripts.mpris}/share/mpv/scripts/mpris.so \
            --script=${./ytm.lua}
        '';
      };
      ytmLogin = pkgs.stdenv.mkDerivation {
        name = "ytm-login";
        dontUnpack = true;
        nativeBuildInputs = [ pkgs.qt6Packages.wrapQtAppsHook ];
        buildInputs = with pkgs.qt6Packages; [
          qtbase
          qtwayland
          qtwebengine
        ];
        installPhase = ''
          makeQtWrapper ${
            pkgs.python3.withPackages (p: [
              p.pyqt6
              p.pyqt6-webengine
            ])
          }/bin/python3 $out/bin/ytm-login --add-flags "-I ${./ytm_login.py}"
        '';
        meta.mainProgram = "ytm-login";
      };
    in
    {
      system-manager.commands.ytm-login = {
        package = ytmLogin;
        desc = "sign the YouTube Music player in to your account";
      };

      systemd.user.services.ytm = {
        Unit = {
          Description = "YouTube Music player for the shell";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = "${ytm}/bin/ytm";
          Restart = "on-failure";
          RestartSec = 2;
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
    };
}
