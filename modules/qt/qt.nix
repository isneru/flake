{ ... }:
{
  flake.modules.homeManager.qt =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      active = [
        "fg"
        "bgAlt"
        "border"
        "border"
        "bgDim"
        "border"
        "fg"
        "fg"
        "fg"
        "bg"
        "bg"
        "bgDim"
        "accent"
        "bg"
        "accent"
        "accent"
        "bgAlt"
        "fg"
        "bgDim"
        "fg"
        "fgMuted"
      ];
      disabled = [
        "fgMuted"
        "bgAlt"
        "border"
        "border"
        "bgDim"
        "border"
        "fgMuted"
        "fgMuted"
        "fgMuted"
        "bg"
        "bg"
        "bgDim"
        "accent"
        "fgMuted"
        "accent"
        "accent"
        "bgAlt"
        "fgMuted"
        "bgDim"
        "fgMuted"
        "fgMuted"
      ];
      kdeColors = background: alternate: foreground: {
        BackgroundNormal = "{{${background}}}";
        BackgroundAlternate = "{{${alternate}}}";
        DecorationFocus = "{{accent}}";
        DecorationHover = "{{accent}}";
        ForegroundNormal = "{{${foreground}}}";
        ForegroundActive = "{{accent}}";
        ForegroundInactive = "{{fgMuted}}";
        ForegroundLink = "{{accent}}";
        ForegroundVisited = "{{fgDim}}";
        ForegroundNegative = "{{error}}";
        ForegroundNeutral = "{{warning}}";
        ForegroundPositive = "{{success}}";
      };
      palette = roles: builtins.concatStringsSep ", " (map (role: "#{{${role}Argb}}") roles);
    in
    {
      qt = {
        enable = true;
        platformTheme.name = "qtct";
        style.name = "Fusion";
        qt5ctSettings.Appearance = {
          style = "Fusion";
          custom_palette = true;
          color_scheme_path = "${config.xdg.configHome}/theme-engine/qt-colors.conf";
          icon_theme = config.gtk.iconTheme.name;
          standard_dialogs = "xdgdesktopportal";
        };
        qt6ctSettings.Appearance = {
          style = "Fusion";
          custom_palette = true;
          color_scheme_path = "${config.xdg.configHome}/theme-engine/qt-colors.conf";
          icon_theme = config.gtk.iconTheme.name;
          standard_dialogs = "xdgdesktopportal";
        };
      };

      theme-engine.apps.qt-colors = {
        target = "~/.config/theme-engine/qt-colors.conf";
        template = ''
          [ColorScheme]
          active_colors=${palette active}
          disabled_colors=${palette disabled}
          inactive_colors=${palette active}
        '';
      };

      theme-engine.apps.kdeglobals = {
        target = "~/.config/kdeglobals";
        template = lib.generators.toINI { } {
          "Colors:Window" = kdeColors "bg" "bgDim" "fg";
          "Colors:View" = kdeColors "bg" "bgDim" "fg";
          "Colors:Button" = kdeColors "bgAlt" "bgDim" "fg";
          "Colors:Header" = kdeColors "bgDim" "bgDim" "fg";
          "Colors:Tooltip" = kdeColors "bgAlt" "bgDim" "fg";
          "Colors:Complementary" = kdeColors "bgDim" "bg" "fg";
          "Colors:Selection" = kdeColors "accent" "accent" "bg" // {
            ForegroundActive = "{{bg}}";
            ForegroundInactive = "{{bg}}";
            ForegroundLink = "{{bg}}";
          };
          General = {
            font = "{{sans}},{{sizeUi}}";
            menuFont = "{{sans}},{{sizeUi}}";
            toolBarFont = "{{sans}},{{sizeUi}}";
            smallestReadableFont = "{{sans}},9";
            fixed = "{{mono}},{{sizeUi}}";
          };
          Icons.Theme = config.gtk.iconTheme.name;
        };
        reload = [
          "${pkgs.dbus}/bin/dbus-send"
          "--session"
          "--type=signal"
          "/KGlobalSettings"
          "org.kde.KGlobalSettings.notifyChange"
          "int32:0"
          "int32:0"
        ];
      };
    };
}
