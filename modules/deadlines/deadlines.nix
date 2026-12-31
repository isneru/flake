{ inputs, ... }:
{
  flake.modules.homeManager.deadlines =
    { pkgs, utils, ... }:
    let
      quickshell = inputs.quickshell.packages.${pkgs.stdenv.hostPlatform.system}.default;

      board = pkgs.writeShellApplication {
        name = "board";
        runtimeInputs = [
          # keep-sorted start
          pkgs.inotify-tools
          pkgs.python3
          # keep-sorted end
        ];
        text = ''exec python3 ${../../scripts/deadlines/board.py} "$@"'';
      };
      app = pkgs.writeShellApplication {
        name = "deadlines-app";
        runtimeInputs = [
          # keep-sorted start
          quickshell
          # keep-sorted end
        ];
        runtimeEnv.__EGL_VENDOR_LIBRARY_FILENAMES = "/run/opengl-driver/share/glvnd/egl_vendor.d/50_mesa.json";
        text = builtins.readFile ../../scripts/deadlines/deadlines-app.sh;
      };
    in
    {
      system-manager.commands.board = {
        package = board;
        desc = "deadline board: list courses as JSON, tick a checklist line, watch the notes";
      };

      xdg.configFile = {
        "hypr/extra.lua".text = ''
          table.insert(blur, "deadlines")
        '';
        "quickshell/deadlines/shell.qml".source =
          utils.create_symlink "${utils.dotfiles}/deadlines/qml/shell.qml";
        "quickshell/deadlines/data".source = utils.create_symlink "${utils.dotfiles}/deadlines/qml/data";
        "quickshell/deadlines/board".source = utils.create_symlink "${utils.dotfiles}/deadlines/qml/board";
        "quickshell/deadlines/store".source = utils.create_symlink "${utils.dotfiles}/calendar/qml/store";
        "quickshell/deadlines/ui".source = utils.create_symlink "${utils.dotfiles}/calendar/qml/ui";
        "quickshell/deadlines/components".source =
          utils.create_symlink "${utils.dotfiles}/quickshell/components";
        "quickshell/deadlines/singletons".source =
          utils.create_symlink "${utils.dotfiles}/quickshell/singletons";
        "quickshell/deadlines/menus".source = utils.create_symlink "${utils.dotfiles}/quickshell/menus";
      };

      home.packages = [ (utils.appIcon "deadlines-app" ./deadlines.svg.tmpl) ];

      theme-engine.apps.deadlines-icon = {
        target = "~/.local/share/icons/hicolor/scalable/apps/deadlines-app.svg";
        template = builtins.readFile ./deadlines.svg.tmpl;
      };

      xdg.desktopEntries.deadlines = {
        name = "Deadlines";
        genericName = "Course deadlines";
        exec = "${app}/bin/deadlines-app";
        icon = "deadlines-app";
        terminal = false;
        categories = [
          "Education"
          "Office"
        ];
      };
    };
}
