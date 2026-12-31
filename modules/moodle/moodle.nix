{ inputs, ... }:
{
  flake.modules.homeManager.moodle =
    { pkgs, utils, ... }:
    let
      quickshell = inputs.quickshell.packages.${pkgs.stdenv.hostPlatform.system}.default;

      cli = pkgs.writeShellApplication {
        name = "moodle";
        runtimeInputs = [
          # keep-sorted start
          (pkgs.python3.withPackages (p: [ p.pillow ]))
          pkgs.libnotify
          # keep-sorted end
        ];
        text = ''exec python3 ${./moodle.py} "$@"'';
      };

      app = pkgs.writeShellApplication {
        name = "moodle-app";
        runtimeInputs = [
          # keep-sorted start
          cli
          quickshell
          # keep-sorted end
        ];
        runtimeEnv.__EGL_VENDOR_LIBRARY_FILENAMES = "/run/opengl-driver/share/glvnd/egl_vendor.d/50_mesa.json";
        text = builtins.readFile ../../scripts/moodle/moodle-app.sh;
      };
    in
    {
      system-manager.commands.moodle = {
        package = cli;
        desc = "Moodle login, sync and course mirror";
      };

      driftwm.binds = [
        {
          key = "mod+i";
          action = "spawn ${app}/bin/moodle-app";
          desc = "Moodle";
        }
      ];

      xdg.configFile = {
        "bare/notebooks".text = "isep";
        "hypr/extra.lua".text = ''
          bind(MOD, "I", hl.dsp.exec_cmd("${app}/bin/moodle-app"), { group = "SHELL", desc = "Moodle" })
          table.insert(blur, "moodle")
        '';
        "quickshell/moodle/shell.qml".source =
          utils.create_symlink "${utils.dotfiles}/moodle/qml/shell.qml";
        "quickshell/moodle/store".source = utils.create_symlink "${utils.dotfiles}/moodle/qml/store";
        "quickshell/moodle/ui".source = utils.create_symlink "${utils.dotfiles}/moodle/qml/ui";
        "quickshell/moodle/components".source =
          utils.create_symlink "${utils.dotfiles}/quickshell/components";
        "quickshell/moodle/singletons".source =
          utils.create_symlink "${utils.dotfiles}/quickshell/singletons";
        "quickshell/moodle/menus".source = utils.create_symlink "${utils.dotfiles}/quickshell/menus";
      };

      home.packages = [ (utils.appIcon "moodle-app" ./moodle.svg.tmpl) ];

      theme-engine.apps.moodle-icon = {
        target = "~/.local/share/icons/hicolor/scalable/apps/moodle-app.svg";
        template = builtins.readFile ./moodle.svg.tmpl;
      };

      xdg.desktopEntries.moodle = {
        name = "Moodle";
        genericName = "Course materials";
        exec = "${app}/bin/moodle-app";
        icon = "moodle-app";
        terminal = false;
        categories = [
          "Education"
          "Office"
        ];
      };

      systemd.user.services.moodle-sync = {
        Unit.Description = "Mirror Moodle courses, materials and deadlines";
        Service = {
          Type = "oneshot";
          ExecStart = "${cli}/bin/moodle sync";
        };
      };

      systemd.user.timers.moodle-sync = {
        Unit.Description = "Periodic Moodle sync";
        Timer = {
          OnStartupSec = "2m";
          OnUnitActiveSec = "20m";
        };
        Install.WantedBy = [ "timers.target" ];
      };
    };
}
