{ inputs, ... }:
{
  flake.modules.nixos.driftwm =
    { lib, pkgs, ... }:
    {
      imports = [ inputs.driftwm.nixosModules.default ];

      programs.driftwm = {
        enable = true;
        package = (pkgs.callPackage "${inputs.driftwm}/nix/package.nix" { }).overrideAttrs {
          patches = [
            ./fill-and-blur.patch
            ./start-locked.patch
            ./remember-places.patch
            ./keep-game-size.patch
            ./frozen-veil.patch
            ./undrawn-window.patch
            ./game-focus.patch
            ./undrawn-target.patch
            ./step-event.patch
            ./confirm-drag.patch
            ./drag-pan.patch
            ./reload-cursor.patch
            ./float.patch
            ./center-focus.patch
            ./blur-brightness.patch
          ];
        };
      };

      systemd.user.services.driftwm.serviceConfig.ExecStartPre =
        "-"
        + lib.getExe (
          pkgs.writeShellApplication {
            name = "driftwm-login";
            runtimeInputs = [
              pkgs.coreutils
              pkgs.systemd
            ];
            text = builtins.readFile ../../scripts/driftwm/login.sh;
          }
        );

      xdg.portal.config.driftwm = {
        default = [ "gtk" ];
        "org.freedesktop.impl.portal.FileChooser" = [ "termfilechooser" ];
        "org.freedesktop.impl.portal.ScreenCast" = [ "wlr" ];
        "org.freedesktop.impl.portal.Screenshot" = [ "wlr" ];
        "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
        "org.freedesktop.impl.portal.Inhibit" = [ "none" ];
      };
    };

  flake.modules.homeManager.driftwm =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.driftwm;

      ipc = call: "spawn quickshell ipc call ${call}";
      locked = command: "spawn-locked ${command}";

      app =
        name: runtimeInputs: desc:
        lib.nameValuePair name {
          package = pkgs.writeShellApplication {
            name = "wm-${name}";
            inherit runtimeInputs;
            text = builtins.readFile ../../scripts/driftwm/${name}.sh;
          };
          inherit desc;
        };

      directions = {
        up = "k";
        down = "j";
        left = "h";
        right = "l";
      };

      each =
        mods: action: group: desc:
        lib.concatLists (
          lib.mapAttrsToList (
            dir: key:
            map
              (k: {
                key = "${mods}+${k}";
                action = "${action} ${dir}";
                inherit group desc;
              })
              [
                dir
                key
              ]
          ) directions
        );

      group =
        name:
        map (
          b:
          {
            group = name;
          }
          // b
        );

      shell = group "SHELL" [
        {
          key = "mod+space";
          action = ipc "palette toggle";
          desc = "Apps and every menu";
        }
        {
          key = "mod+b";
          action = ipc "palette open apps";
          desc = "Launcher, or search the web";
        }
        {
          key = "XF86Calculator";
          action = ipc "palette open calc";
          desc = "Calculator";
          label = "CALC";
        }
        {
          key = "mod+v";
          action = ipc "palette open clip";
          desc = "Clipboard history";
        }
        {
          key = "mod+a";
          action = ipc "palette open wall";
          desc = "Wallpaper";
        }
        {
          key = "mod+tab";
          action = ipc "palette open windows";
          desc = "Windows";
        }
        {
          key = "mod+escape";
          action = ipc "palette open power";
          desc = "Power menu";
        }
        {
          key = "mod+m";
          action = ipc "palette open music";
          desc = "Music";
        }
        {
          key = "mod+s";
          action = ipc "palette open share";
          desc = "Shelf, and send with LocalSend";
        }
        {
          key = "mod+g";
          action = ipc "palette open repos";
          desc = "Open a repository";
        }
        {
          key = "mod+n";
          action = ipc "palette open notes";
          desc = "Notes";
        }
        {
          key = "mod+t";
          action = ipc "palette open timer";
          desc = "Timer";
        }
        {
          key = "mod+shift+apostrophe";
          action = ipc "bare keys";
          desc = "This cheatsheet";
          label = "SUPER+?";
        }
        {
          key = "mod+alt+escape";
          action = ipc "lock lock";
          desc = "Lock the session";
        }
        {
          key = "XF86Launch2";
          action = ipc "look toggle";
          desc = "Switch between the flat and the solid look";
          label = "OMEN";
        }
      ];

      apps = group "APPS" [
        {
          key = "mod+return";
          action = "exec kitty";
          desc = "Terminal";
        }
        {
          key = "mod+e";
          action = "exec env YAZI_BAR=1 kitty --class yazi yazi";
          desc = "Files";
        }
        {
          key = "mod+d";
          action = ipc "wm pad";
          desc = "Discord, and back";
        }
      ];

      windows =
        group "WINDOWS" [
          {
            key = "mod+q";
            action = "close-window";
            desc = "Close the window";
          }
          {
            key = "mod+f";
            action = "maximize-window";
            desc = "Maximise / restore";
          }
          {
            key = "mod+shift+f";
            action = "spawn quickshell ipc call wm full";
            desc = "Fullscreen";
          }
          {
            key = "mod+p";
            action = ipc "wm pin";
            desc = "Pin small in the corner, on top / unpin";
          }
          {
            key = "alt+tab";
            action = "cycle-windows forward";
            desc = "Go through the windows, the last used first";
          }
          {
            key = "alt+shift+tab";
            action = "cycle-windows backward";
            desc = "Go through the windows the other way";
          }
        ]
        ++ each "mod" "center-nearest" "WINDOWS" "Go to the window that way"
        ++ each "mod+shift" "move-to-snap" "WINDOWS" "Move the window until it snaps"
        ++ each "mod+ctrl" "resize-to-snap" "WINDOWS" "Resize the window until it snaps"
        ++ group "WINDOWS" [
          {
            key = "mod+comma";
            action = "send-cursor-to-output left";
            desc = "Go to the monitor left / right";
          }
          {
            key = "mod+period";
            action = "send-cursor-to-output right";
            desc = "Go to the monitor left / right";
          }
          {
            key = "mod+shift+comma";
            action = "send-to-output left";
            desc = "Window to the monitor left / right";
          }
          {
            key = "mod+shift+period";
            action = "send-to-output right";
            desc = "Window to the monitor left / right";
          }
        ];

      canvas = group "CANVAS" [
        {
          key = "mod+o";
          action = "zoom-to-fit";
          desc = "See every window, and back";
        }
        {
          key = "mod+w";
          action = "zoom-to-fit-snapped";
          desc = "See the windows snapped to this one, and back";
        }
        {
          key = "mod+plus";
          action = "zoom-in";
          desc = "Zoom in / out";
        }
        {
          key = "mod+minus";
          action = "zoom-out";
          desc = "Zoom in / out";
        }
        {
          key = "mod+0";
          action = "zoom-reset";
          desc = "Back to full size";
        }
        {
          key = "mod+x";
          action = "center-window";
          desc = "Centre the window";
        }
        {
          key = "mod+home";
          action = "home-toggle";
          desc = "The middle of the canvas, and back";
        }
      ];

      pointer =
        map
          (p: {
            group = "CANVAS";
            label = lib.elemAt p 0;
            desc = lib.elemAt p 1;
          })
          [
            [
              "SUPER+left-drag"
              "Move a window, or the canvas"
            ]
            [
              "SUPER+right-drag"
              "Resize a window"
            ]
            [
              "SUPER+wheel"
              "Zoom"
            ]
            [
              "3 fingers"
              "Swipe to move the canvas, pinch to zoom"
            ]
            [
              "4 fingers"
              "Swipe to the next window, pinch to see every window"
            ]
          ];

      capture = group "CAPTURE" [
        {
          key = "print";
          action = "spawn system-manager shot full";
          desc = "Screenshot everything";
        }
        {
          key = "shift+print";
          action = "spawn system-manager shot select";
          desc = "Select and edit a screenshot";
        }
        {
          key = "mod+print";
          action = "spawn system-manager clip 30";
          desc = "Save the last 30 seconds";
        }
      ];

      system = group "SYSTEM" [
        {
          key = "XF86MonBrightnessUp";
          action = locked "quickshell ipc call bare brightnessUp";
          desc = "Screen brightness";
          label = "Brightness keys";
        }
        {
          key = "XF86MonBrightnessDown";
          action = locked "quickshell ipc call bare brightnessDown";
          desc = "Screen brightness";
          label = "Brightness keys";
        }
        {
          key = "XF86AudioRaiseVolume";
          action = locked "wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+";
          desc = "Volume up, down, mute";
          label = "Volume keys";
        }
        {
          key = "XF86AudioLowerVolume";
          action = locked "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-";
          desc = "Volume up, down, mute";
          label = "Volume keys";
        }
        {
          key = "XF86AudioMute";
          action = locked "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
          desc = "Volume up, down, mute";
          label = "Volume keys";
        }
        {
          key = "XF86AudioMicMute";
          action = locked "quickshell ipc call bare micMute";
          desc = "Mute - unmute the microphone";
          label = "Mic mute";
        }
        {
          desc = "Caps Lock";
          label = "Shift+NumLock";
        }
        {
          key = "XF86AudioPlay";
          action = locked "quickshell ipc call bare playPause";
          desc = "Play-pause, next, previous";
          label = "Media keys";
        }
        {
          key = "XF86AudioNext";
          action = locked "quickshell ipc call bare next";
          desc = "Play-pause, next, previous";
          label = "Media keys";
        }
        {
          key = "XF86AudioPrev";
          action = locked "quickshell ipc call bare previous";
          desc = "Play-pause, next, previous";
          label = "Media keys";
        }
      ];

      binds =
        shell
        ++ map (b: b // { group = "SHELL"; }) cfg.binds
        ++ apps
        ++ windows
        ++ canvas
        ++ pointer
        ++ capture
        ++ system;

      modmask = {
        mod = 64;
        ctrl = 4;
        alt = 8;
        shift = 1;
      };

      cheat =
        b:
        let
          parts = lib.splitString "+" (b.key or "");
        in
        {
          has_description = true;
          description = lib.concatStringsSep "\t" [
            b.group
            b.desc
            (b.label or "")
          ];
          modmask = lib.foldl' (sum: m: sum + modmask.${m}) 0 (lib.init parts);
          key = lib.last parts;
        };
    in
    {
      options.driftwm.binds = lib.mkOption {
        type = lib.types.listOf (lib.types.attrsOf lib.types.str);
        default = [ ];
        description = "Extra driftwm keys: key, action and desc, listed under SHELL in the cheatsheet.";
      };

      config = {
        home.packages = [
          pkgs.glib
          pkgs.wl-gammarelay-rs
          pkgs.wlr-randr
        ];

        system-manager.commands = lib.listToAttrs [
          (app "focus" [ pkgs.hyprland pkgs.jq ] "focus the window of an app, or fail when it has none")
          (app "game" [ pkgs.gnugrep ] "freeze or thaw a running Steam game")
          (app "monitors" [
            pkgs.coreutils
            pkgs.diffutils
            pkgs.gawk
            pkgs.jq
            pkgs.util-linux
            pkgs.wlr-randr
          ] "apply the saved monitor settings on the canvas")
          (app "output" [ pkgs.hyprland pkgs.jq ] "name, width and height of the focused monitor")
          (app "screens" [ pkgs.hyprland pkgs.wlopm ] "turn every monitor on or off")
        ];

        systemd.user.services.quickshell.Service = {
          ExecStartPre = "-${
            lib.getExe (
              pkgs.writeShellApplication {
                name = "wait-display";
                runtimeInputs = [
                  pkgs.coreutils
                  pkgs.gnugrep
                  pkgs.systemd
                ];
                text = builtins.readFile ../../scripts/driftwm/wait-display.sh;
              }
            )
          }";
          ExecStopPost = "-${lib.getExe config.system-manager.commands.game.package} thaw";
        };

        xdg.configFile."driftwm/start.sh".source = lib.getExe (
          pkgs.writeShellApplication {
            name = "driftwm-start";
            runtimeInputs = [
              pkgs.awww
              pkgs.coreutils
              pkgs.gnugrep
            ];
            text = builtins.readFile ../../scripts/driftwm/start.sh;
          }
        );

        xdg.configFile."driftwm/cheats.json".text = builtins.toJSON (map cheat binds);

        theme-engine.apps.driftwm = {
          target = "~/.config/driftwm/base.toml";
          reload = [ (lib.getExe config.system-manager.commands.monitors.package) ];
          template = builtins.readFile ./config.toml.tmpl + ''

            [keybindings]
            ${lib.concatMapStringsSep "\n" (b: "${builtins.toJSON b.key} = ${builtins.toJSON b.action}") (
              lib.filter (b: b ? key) binds
            )}
          '';
        };
      };
    };
}
