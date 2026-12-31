{ config, inputs, ... }:
let
  inherit (config.flake.lib) outfit;
  shader =
    pkgs: name:
    pkgs.runCommand "${name}.frag.qsb" { nativeBuildInputs = [ pkgs.qt6.qtshadertools ]; } ''
      qsb --qt6 -o $out ${./shaders/${name}.frag}
    '';
in
{
  flake.previews.quickshell.build =
    {
      pkgs,
      hm,
      render,
      argParser,
      fontsConf,
      mkApp,
      ...
    }:
    let
      template = pkgs.writeText "bare-theme.tmpl" hm.theme-engine.apps.bare.template;
      fonts = fontsConf [
        (outfit pkgs)
        pkgs.lucide
        pkgs.nerd-fonts.geist-mono
        pkgs.nerd-fonts.go-mono
      ];
    in
    mkApp {
      name = "quickshell";
      runtimeInputs = with pkgs; [
        # keep-sorted start
        brightnessctl
        cliphist
        hyprsunset
        libqalculate
        qrencode
        wl-clipboard
        # keep-sorted end
      ];
      text = ''
        ${argParser}
        tmp=$(mktemp -d)
        trap 'rm -rf "$tmp"' EXIT
        export XDG_DATA_HOME="$tmp/share"
        ${render} "$theme" ${template} "$XDG_DATA_HOME/theme-engine/bare-colors.json"
        mkdir -p "$XDG_DATA_HOME/quickshell"
        ln -s ${shader pkgs "recolor"} "$XDG_DATA_HOME/quickshell/recolor.frag.qsb"
        ln -s ${shader pkgs "dither"} "$XDG_DATA_HOME/quickshell/dither.frag.qsb"
        ln -s ${shader pkgs "portal"} "$XDG_DATA_HOME/quickshell/portal.frag.qsb"
        ln -s ${shader pkgs "wave"} "$XDG_DATA_HOME/quickshell/wave.frag.qsb"
        ln -s ${shader pkgs "led"} "$XDG_DATA_HOME/quickshell/led.frag.qsb"
        export FONTCONFIG_FILE=${fonts}
        export QS_NO_RELOAD_POPUP=1
        exec ${
          inputs.quickshell.packages.${pkgs.stdenv.hostPlatform.system}.default
        }/bin/quickshell --path ${./.} "''${args[@]}"
      '';
    };

  flake.modules.nixos.quickshell = {
    services.gnome.gnome-keyring.enable = true;

    security.pam.services.quickshell = {
      enableGnomeKeyring = true;
    };
  };

  flake.modules.homeManager.quickshell =
    {
      pkgs,
      utils,
      ...
    }:
    {
      services.hypridle = {
        enable = true;
        settings = {
          general = {
            lock_cmd = "quickshell ipc call lock lock";
            before_sleep_cmd = "quickshell ipc call lock snap";
            after_sleep_cmd = "system-manager screens on";
            ignore_dbus_inhibit = false;
          };
          listener = [
            {
              timeout = 300;
              ignore_inhibit = true;
              on-timeout = "touch $XDG_RUNTIME_DIR/headset-mute/idle";
              on-resume = "rm -f $XDG_RUNTIME_DIR/headset-mute/idle";
            }
            {
              timeout = 590;
              on-timeout = "quickshell ipc call lock dim";
              on-resume = "quickshell ipc call lock undim";
            }
            {
              timeout = 600;
              on-timeout = "quickshell ipc call lock lock";
            }
            {
              timeout = 900;
              on-timeout = "system-manager screens off";
              on-resume = "system-manager screens on";
            }
          ];
        };
      };

      home.packages = [
        inputs.quickshell.packages.${pkgs.stdenv.hostPlatform.system}.default
        pkgs.brightnessctl
        pkgs.cliphist
        pkgs.hyprsunset
        pkgs.libqalculate
        pkgs.qrencode
        pkgs.lucide
      ];

      systemd.user.services.quickshell = {
        Unit = {
          Description = "The bare shell";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = "${
            inputs.quickshell.packages.${pkgs.stdenv.hostPlatform.system}.default
          }/bin/quickshell";
          Restart = "on-failure";
          RestartSec = 2;
          OOMPolicy = "continue";
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      systemd.user.services.cliphist = {
        Unit = {
          Description = "Clipboard history for the bare shell";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = "${pkgs.wl-clipboard}/bin/wl-paste --type text --watch ${pkgs.cliphist}/bin/cliphist store";
          Restart = "on-failure";
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      systemd.user.services.cliphist-images = {
        Unit = {
          Description = "Clipboard history of copied images for the bare shell";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = "${pkgs.wl-clipboard}/bin/wl-paste --type image --watch ${pkgs.cliphist}/bin/cliphist store";
          Restart = "on-failure";
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      theme-engine.apps.bare = {
        target = "~/.local/share/theme-engine/bare-colors.json";
        template = ''
          {
            "theme": "{{theme}}",
            "scheme": "{{scheme}}",
            "escape": "{{escape}}",
            "accent": "{{accent}}",
            "success": "{{success}}",
            "warning": "{{warning}}",
            "error": "{{error}}",
            "info": "{{info}}",
            "bg": "{{bg}}",
            "bgDim": "{{bgDim}}",
            "bgAlt": "{{bgAlt}}",
            "border": "{{border}}",
            "line": "{{line}}",
            "fg": "{{fg}}",
            "fgDim": "{{fgDim}}",
            "fgMuted": "{{fgMuted}}",
            "black": "{{black}}",
            "red": "{{red}}",
            "green": "{{green}}",
            "yellow": "{{yellow}}",
            "blue": "{{blue}}",
            "magenta": "{{magenta}}",
            "cyan": "{{cyan}}",
            "white": "{{white}}",
            "brightBlack": "{{brightBlack}}",
            "brightRed": "{{brightRed}}",
            "brightGreen": "{{brightGreen}}",
            "brightYellow": "{{brightYellow}}",
            "brightBlue": "{{brightBlue}}",
            "brightMagenta": "{{brightMagenta}}",
            "brightCyan": "{{brightCyan}}",
            "brightWhite": "{{brightWhite}}",
            "mono": "{{mono}}",
            "sans": "{{sans}}",
            "size": "{{size}}",
            "sizeSmall": "{{sizeSmall}}"
          }
        '';
      };

      home.sessionVariables.QS_NO_RELOAD_POPUP = "1";

      xdg.dataFile."quickshell/recolor.frag.qsb".source = shader pkgs "recolor";
      xdg.dataFile."quickshell/dither.frag.qsb".source = shader pkgs "dither";
      xdg.dataFile."quickshell/portal.frag.qsb".source = shader pkgs "portal";
      xdg.dataFile."quickshell/wave.frag.qsb".source = shader pkgs "wave";
      xdg.dataFile."quickshell/led.frag.qsb".source = shader pkgs "led";

      xdg.configFile."quickshell/default".source = utils.create_symlink "${utils.dotfiles}/quickshell";
    };
}
