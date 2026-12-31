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

      mcp = pkgs.writeShellApplication {
        name = "outlook-mcp";
        runtimeInputs = [
          cli
          (pkgs.python3.withPackages (p: [ p.mcp ]))
        ];
        text = ''exec python3 ${../../scripts/outlook/outlook_mcp.py} "$@"'';
      };

      app = pkgs.writeShellApplication {
        name = "outlook-app";
        runtimeInputs = [
          # keep-sorted start
          cli
          pkgs.wl-clipboard
          pkgs.xdg-user-dirs
          pkgs.xdg-utils
          quickshell
          # keep-sorted end
        ];
        runtimeEnv = {
          __EGL_VENDOR_LIBRARY_FILENAMES = "/run/opengl-driver/share/glvnd/egl_vendor.d/50_mesa.json";
          VK_DRIVER_FILES = "/run/opengl-driver/share/vulkan/icd.d/intel_icd.x86_64.json";
        };
        text = builtins.readFile ../../scripts/outlook/outlook-app.sh;
      };
    in
    {
      system-manager.commands.outlook = {
        package = cli;
        desc = "ISEP mail login, sync and send";
      };

      system-manager.commands."outlook mcp" = {
        package = mcp;
        desc = "MCP server that lets Claude Code read ISEP mail and save drafts";
      };

      driftwm.binds = [
        {
          key = "mod+shift+i";
          action = "spawn ${app}/bin/outlook-app";
          desc = "ISEP mail";
        }
      ];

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
