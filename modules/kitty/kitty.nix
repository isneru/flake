{ ... }:
{
  flake.previews.kitty.build =
    {
      pkgs,
      lib,
      hm,
      render,
      argParser,
      fontsConf,
      mkApp,
      ...
    }:
    let
      template = pkgs.writeText "kitty-theme.tmpl" hm.theme-engine.apps.kitty.template;
      kittyConf = pkgs.writeText "kitty.conf" (
        lib.removeSuffix "include theme.conf\n" hm.xdg.configFile."kitty/kitty.conf".text
      );
    in
    mkApp {
      name = "kitty";
      text = ''
        ${argParser}
        themeConf=$(mktemp)
        trap 'rm -f "$themeConf"' EXIT
        ${render} "$theme" ${template} "$themeConf"
        export FONTCONFIG_FILE=${fontsConf [ pkgs.nerd-fonts.caskaydia-cove ]}
        exec ${pkgs.kitty}/bin/kitty --config ${kittyConf} --config "$themeConf" "''${args[@]}"
      '';
    };

  flake.modules.homeManager.kitty = {
    programs.kitty = {
      enable = true;
      shellIntegration.mode = "no-rc no-title";
      settings = {
        confirm_os_window_close = 0;
        enable_audio_bell = false;
        background_opacity = "1.0";
        dynamic_background_opacity = "yes";
        hide_window_decorations = "yes";
        remember_window_size = false;
        initial_window_width = "120c";
        initial_window_height = "30c";
        window_padding_width = "0 0 0 0";
        allow_remote_control = "socket-only";
        listen_on = "unix:/tmp/kitty-{kitty_pid}";
        symbol_map = "U+100000-U+1006FF Lucide Term";
      };
      extraConfig = ''
        globinclude look.conf
        include theme.conf'';
    };

    theme-engine.apps.kitty.target = "~/.config/kitty/theme.conf";
    theme-engine.apps.kitty.template = ''
      font_family {{mono}}
      font_size {{sizePt}}

      background {{bg}}
      transparent_background_colors {{bgDim}} {{bgAlt}}
      foreground {{fg}}
      dim_opacity {{dimOpacity}}
      cursor {{accent}}
      cursor_text_color {{bg}}
      selection_background {{bgAlt}}
      selection_foreground {{fg}}
      url_color {{accent}}
      active_border_color {{accent}}
      inactive_border_color {{border}}

      color0  {{black}}
      color1  {{red}}
      color2  {{green}}
      color3  {{yellow}}
      color4  {{blue}}
      color5  {{magenta}}
      color6  {{cyan}}
      color7  {{white}}
      color8  {{brightBlack}}
      color9  {{brightRed}}
      color10 {{brightGreen}}
      color11 {{brightYellow}}
      color12 {{brightBlue}}
      color13 {{brightMagenta}}
      color14 {{brightCyan}}
      color15 {{brightWhite}}

      color17 {{accent}}
      color18 {{success}}
      color19 {{error}}
      color20 {{warning}}
      color21 {{info}}
      color24 {{headingInk}}
      color25 {{codeInk}}
      color234 {{bgDim}}
      color237 {{bgAlt}}
      color240 {{border}}
      color245 {{fgMuted}}
      color250 {{fgDim}}
      color253 {{fg}}
    '';
  };
}
