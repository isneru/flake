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
          findutils
          gawk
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
          pkgs.hyprland
          quickshell
          # keep-sorted end
        ];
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
        desc = "course deadlines: list, parse a due date, add, open";
      };

      xdg.configFile = {
        "hypr/extra.lua".text = ''
          bind({ MOD, "SHIFT" }, "D", hl.dsp.exec_cmd("quickshell ipc call palette open deadlines"), { group = "SHELL", desc = "Course deadlines" })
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
      };

      xdg.desktopEntries.calendar = {
        name = "Calendar";
        genericName = "Google Calendar";
        exec = "${app}/bin/calendar-app";
        icon = "x-office-calendar";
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
