{ inputs, ... }:
{
  flake.modules.nixos.calendar = {
    sops.secrets.gcal-service-account.owner = "neru";
  };

  flake.modules.homeManager.calendar =
    { pkgs, utils, ... }:
    let
      quickshell = inputs.quickshell.packages.${pkgs.stdenv.hostPlatform.system}.default;

      gcal = pkgs.writeShellApplication {
        name = "gcal";
        runtimeInputs = [
          pkgs.openssl
          pkgs.python3
        ];
        text = ''exec python3 ${../../scripts/calendar/gcal.py} "$@"'';
      };
      deadline = pkgs.writeShellApplication {
        name = "deadline";
        runtimeInputs = with pkgs; [
          coreutils
          gnused
        ];
        text = builtins.readFile ../../scripts/calendar/deadline.sh;
      };
      watch = pkgs.writeShellApplication {
        name = "gcal-watch";
        runtimeInputs = [
          gcal
          pkgs.inotify-tools
        ];
        text = builtins.readFile ../../scripts/calendar/watch.sh;
      };
      app = pkgs.writeShellApplication {
        name = "calendar-app";
        runtimeInputs = [
          # keep-sorted start
          quickshell
          # keep-sorted end
        ];
        runtimeEnv.__EGL_VENDOR_LIBRARY_FILENAMES = "/run/opengl-driver/share/glvnd/egl_vendor.d/50_mesa.json";
        text = builtins.readFile ../../scripts/calendar/calendar-app.sh;
      };
    in
    {
      system-manager.commands.cal = {
        package = gcal;
        desc = "Google Calendar sync, add and remove";
      };

      system-manager.commands.deadline = {
        package = deadline;
        desc = "course deadlines: add from a template, open in Emacs";
      };

      driftwm.binds = [
        {
          key = "mod+c";
          action = "spawn ${app}/bin/calendar-app";
          desc = "Calendar";
        }
      ];

      xdg.configFile = {
        "hypr/extra.lua".text = ''
          bind(MOD, "C", hl.dsp.exec_cmd("${app}/bin/calendar-app"), { group = "SHELL", desc = "Calendar" })
          table.insert(blur, "calendar")
        '';
        "quickshell/calendar/shell.qml".source =
          utils.create_symlink "${utils.dotfiles}/calendar/qml/shell.qml";
        "quickshell/calendar/store".source = utils.create_symlink "${utils.dotfiles}/calendar/qml/store";
        "quickshell/calendar/ui".source = utils.create_symlink "${utils.dotfiles}/calendar/qml/ui";
        "quickshell/calendar/components".source =
          utils.create_symlink "${utils.dotfiles}/quickshell/components";
        "quickshell/calendar/singletons".source =
          utils.create_symlink "${utils.dotfiles}/quickshell/singletons";
        "quickshell/calendar/menus".source = utils.create_symlink "${utils.dotfiles}/quickshell/menus";
      };

      home.packages = [ (utils.appIcon "calendar-app" ./calendar.svg.tmpl) ];

      theme-engine.apps.calendar-icon = {
        target = "~/.local/share/icons/hicolor/scalable/apps/calendar-app.svg";
        template = builtins.readFile ./calendar.svg.tmpl;
      };

      xdg.desktopEntries.calendar = {
        name = "Calendar";
        genericName = "Google Calendar";
        exec = "${app}/bin/calendar-app";
        icon = "calendar-app";
        terminal = false;
        categories = [
          "Office"
          "Calendar"
        ];
      };

      systemd.user.services.gcal-sync = {
        Unit.Description = "Sync Google Calendar into the bare shell agenda";
        Service = {
          Type = "oneshot";
          ExecStart = [
            "-${gcal}/bin/gcal push"
            "${gcal}/bin/gcal sync"
          ];
        };
      };

      systemd.user.services.gcal-watch = {
        Unit.Description = "Push deadline notes to Google Calendar on save";
        Service = {
          ExecStart = "${watch}/bin/gcal-watch";
          Restart = "on-failure";
          RestartSec = 10;
        };
        Install.WantedBy = [ "default.target" ];
      };

      systemd.user.services.deadline-sweep = {
        Unit.Description = "Move deadline notes whose time has passed to done";
        Service = {
          Type = "oneshot";
          ExecStart = "${gcal}/bin/gcal sweep";
        };
      };

      systemd.user.timers.deadline-sweep = {
        Unit.Description = "Move passed deadlines to done every minute";
        Timer = {
          OnCalendar = "minutely";
          AccuracySec = "1s";
        };
        Install.WantedBy = [ "timers.target" ];
      };

      systemd.user.timers.gcal-sync = {
        Unit.Description = "Periodic Google Calendar sync";
        Timer = {
          OnStartupSec = "30s";
          OnUnitActiveSec = "5m";
        };
        Install.WantedBy = [ "timers.target" ];
      };
    };
}
