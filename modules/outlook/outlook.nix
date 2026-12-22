{ inputs, ... }:
{
  flake.modules.homeManager.outlook =
    { pkgs, utils, ... }:
    let
      upstream = inputs.quickshell.packages.${pkgs.stdenv.hostPlatform.system}.default;

      core = upstream.unwrapped.overrideAttrs (o: {
        postPatch = (o.postPatch or "") + ''
          substituteInPlace src/launch/launch.cpp --replace-fail "auto qArgC = 0;" "auto qArgC = 1;"
        '';
      });

      quickshell = (upstream.withModules [ pkgs.qt6.qtwebengine ]).overrideAttrs {
        installPhase = ''
          mkdir -p $out
          cp -r ${core}/* $out
        '';
      };

      cli = pkgs.writeShellApplication {
        name = "outlook";
        runtimeInputs = [
          # keep-sorted start
          pkgs.libnotify
          pkgs.python3
          # keep-sorted end
        ];
        text = ''exec python3 ${./outlook.py} "$@"'';
      };

      app = pkgs.writeShellApplication {
        name = "outlook-app";
        runtimeInputs = [
          # keep-sorted start
          cli
          pkgs.hyprland
          pkgs.wl-clipboard
          pkgs.xdg-user-dirs
          pkgs.xdg-utils
          quickshell
          # keep-sorted end
        ];
        text = builtins.readFile ../../scripts/outlook/outlook-app.sh;
      };
    in
    {
      system-manager.commands.outlook = {
        package = cli;
        desc = "ISEP mail login, sync and send";
      };

      xdg.configFile = {
        "hypr/extra.lua".text = ''
          bind({ MOD, "SHIFT" }, "I", hl.dsp.exec_cmd("${app}/bin/outlook-app"), { group = "SHELL", desc = "ISEP mail" })
          table.insert(blur, "outlook")
        '';
        "quickshell/outlook/shell.qml".source =
          utils.create_symlink "${utils.dotfiles}/outlook/qml/shell.qml";
        "quickshell/outlook/store".source = utils.create_symlink "${utils.dotfiles}/outlook/qml/store";
        "quickshell/outlook/ui".source = utils.create_symlink "${utils.dotfiles}/outlook/qml/ui";
        "quickshell/outlook/components".source =
          utils.create_symlink "${utils.dotfiles}/quickshell/components";
        "quickshell/outlook/singletons".source =
          utils.create_symlink "${utils.dotfiles}/quickshell/singletons";
        "quickshell/outlook/menus".source = utils.create_symlink "${utils.dotfiles}/quickshell/menus";
      };

      home.packages = [ (utils.appIcon "outlook-app" ./outlook.svg.tmpl) ];

      theme-engine.apps.outlook-icon = {
        target = "~/.local/share/icons/hicolor/scalable/apps/outlook-app.svg";
        template = builtins.readFile ./outlook.svg.tmpl;
      };

      xdg.desktopEntries.outlook = {
        name = "Mail";
        genericName = "ISEP mail";
        settings.Keywords = "outlook;email;isep;inbox;";
        exec = "${app}/bin/outlook-app";
        icon = "outlook-app";
        terminal = false;
        categories = [
          "Network"
          "Email"
        ];
      };

      systemd.user.services.outlook = {
        Unit = {
          Description = "Keep ISEP mail in sync and notify on new mail";
          After = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = "${cli}/bin/outlook watch";
          Restart = "always";
          RestartSec = 30;
        };
        Install.WantedBy = [ "default.target" ];
      };
    };
}
