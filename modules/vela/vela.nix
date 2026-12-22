{ ... }:
let
  mkVela =
    {
      pkgs,
      src,
      widevine ? false,
    }:
    let
      qt = pkgs.qt6Packages;
      python = pkgs.python3.withPackages (ps: [
        ps.adblock
        ps.pyqt6
        ps.pyqt6-webengine
      ]);
      resources = pkgs.runCommand "vela-qtwebengine-resources" { } ''
        ${pkgs.python3.interpreter} ${./cell-cursor.py} ${qt.qtwebengine}/resources $out
      '';
      readability = pkgs.fetchurl {
        url = "https://cdn.jsdelivr.net/npm/@mozilla/readability@0.6.0/Readability.js";
        hash = "sha256-NNyrPQgy0AGfApkO7WthJOAp6MMrnwxvJVBUT/jf8XQ=";
      };
      icon = pkgs.writeText "vela.svg" (
        builtins.replaceStrings
          [
            "{{fg}}"
            "{{accent}}"
            "{{bgDim}}"
          ]
          [
            "#cdd6f4"
            "#cba6f7"
            "#181825"
          ]
          (builtins.readFile ./vela.svg.tmpl)
      );
      widevinePath = "${pkgs.widevine-cdm}/share/google/chrome/WidevineCdm/_platform_specific/linux_x64/libwidevinecdm.so";
    in
    pkgs.stdenv.mkDerivation {
      name = "vela";
      dontUnpack = true;
      nativeBuildInputs = [ qt.wrapQtAppsHook ];
      buildInputs = [
        qt.qtbase
        qt.qtdeclarative
        qt.qtsvg
        qt.qtwayland
        qt.qtwebengine
      ];
      installPhase = ''
        mkdir -p $out/bin
        install -Dm644 ${icon} $out/share/icons/hicolor/scalable/apps/vela.svg
        makeQtWrapper ${python.interpreter} $out/bin/vela \
          --add-flags "-I ${src}/vela.py" \
          --set QTWEBENGINE_RESOURCES_PATH ${resources} \
          --set VELA_READABILITY ${readability} \
          --set QT_QPA_PLATFORMTHEME xdgdesktopportal \
          --set QT_QUICK_CONTROLS_STYLE Fusion \
          --prefix LD_LIBRARY_PATH : ${pkgs.lib.makeLibraryPath [ pkgs.pipewire ]} \
          --prefix PATH : ${
            pkgs.lib.makeBinPath [
              pkgs.libnotify
              pkgs.xdg-user-dirs
              pkgs.xdg-utils
            ]
          } ${pkgs.lib.optionalString widevine "--set VELA_WIDEVINE ${widevinePath}"}
      '';
      meta.mainProgram = "vela";
    };
in
{
  flake.previews.vela = {
    aspects = [ "vela" ];
    build =
      { pkgs, ... }:
      mkVela {
        inherit pkgs;
        src = ./app;
      };
  };

  flake.modules.homeManager.vela =
    {
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      vela = mkVela {
        inherit pkgs;
        src = "${utils.dotfiles}/vela/app";
        widevine = true;
      };

      mkUserscript =
        name: runtimeInputs:
        pkgs.writeShellApplication {
          inherit name runtimeInputs;
          text = builtins.readFile (../../scripts/vela/userscripts + "/${name}.sh");
        };

      userscripts = {
        qute-clone = mkUserscript "qute-clone" (
          with pkgs;
          [
            git
            libnotify
            util-linux
          ]
        );
        qute-mpv = mkUserscript "qute-mpv" (
          with pkgs;
          [
            systemd
            util-linux
          ]
        );
        qute-ytdl = mkUserscript "qute-ytdl" (
          with pkgs;
          [
            libnotify
            util-linux
            yt-dlp
          ]
        );
      };

      isep-login = pkgs.writeShellApplication {
        name = "isep-login";
        runtimeInputs = [ pkgs.libsecret ];
        text = builtins.readFile ../../scripts/vela/isep-login.sh;
      };

      mcp = pkgs.writeShellApplication {
        name = "vela-mcp";
        runtimeInputs = [
          (pkgs.python3.withPackages (p: [
            p.mcp
          ]))
          pkgs.systemd
          vela
        ];
        text = ''exec python3 ${../../scripts/vela/vela_mcp.py} "$@"'';
      };
    in
    {
      home.packages = [ vela ];

      system-manager.commands."isep login" = {
        package = isep-login;
        desc = "store the ISEP login in the keyring";
      };

      system-manager.commands."vela mcp" = {
        package = mcp;
        desc = "MCP server that lets Claude Code drive Vela's tabs";
      };
      xdg.configFile."hypr/extra.lua".text = ''
        table.insert(blur, "vela")
        hl.window_rule({ match = { class = "^vela$" }, idle_inhibit = "fullscreen" })
      '';

      xdg.dataFile =
        lib.mapAttrs' (name: drv: {
          name = "vela/userscripts/${name}";
          value.source = "${drv}/bin/${name}";
        }) userscripts
        // {
          "vela/greasemonkey/gh-wide.js".source =
            utils.create_symlink "${utils.dotfiles}/vela/greasemonkey/gh-wide.js";
          "vela/greasemonkey/x-fixup.js".source =
            utils.create_symlink "${utils.dotfiles}/vela/greasemonkey/x-fixup.js";
          "vela/greasemonkey/x-minimal.js".source =
            utils.create_symlink "${utils.dotfiles}/vela/greasemonkey/x-minimal.js";
          "vela/greasemonkey/yt-tweaks.js".source =
            utils.create_symlink "${utils.dotfiles}/vela/greasemonkey/yt-tweaks.js";
        };

      theme-engine.apps.vela-icon = {
        target = "~/.local/share/icons/hicolor/scalable/apps/vela.svg";
        template = builtins.readFile ./vela.svg.tmpl;
      };

      theme-engine.apps.vela-sites = {
        target = "~/.local/share/vela/greasemonkey/site-theme.js";
        template = builtins.readFile ./sites.js.tmpl;
      };

      xdg.desktopEntries.vela = {
        name = "Vela";
        genericName = "Web Browser";
        exec = "vela %U";
        icon = "vela";
        terminal = false;
        categories = [
          "Network"
          "WebBrowser"
        ];
        mimeType = [
          "text/html"
          "x-scheme-handler/http"
          "x-scheme-handler/https"
        ];
      };
    };
}
