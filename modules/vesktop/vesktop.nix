{ ... }:
{
  flake.modules.nixos.vesktop =
    { pkgs, ... }:
    {
      services.udev.packages = [
        (pkgs.writeTextDir "lib/udev/rules.d/70-razer-headset.rules" ''
          SUBSYSTEM=="hidraw", ATTRS{idVendor}=="1532", ATTRS{idProduct}=="0555", TAG+="uaccess"
        '')
      ];

      services.pipewire.wireplumber.extraConfig."51-vesktop-voice"."stream.rules" = [
        {
          matches = [
            {
              "application.name" = "Chromium";
              "target.object" = "~.+";
            }
          ];
          actions.update-props."application.id" = "vesktop.voice";
        }
      ];
    };

  flake.modules.homeManager.vesktop =
    {
      config,
      pkgs,
      lib,
      inputs,
      ...
    }:
    let
      customVencord = pkgs.vencord.overrideAttrs (
        finalAttrs: old: {
          version = "1.15.22-unstable-2026-12-11";

          src = pkgs.fetchFromGitHub {
            owner = "Vendicated";
            repo = "Vencord";
            rev = "15b9696859ef125ac2c005086cb4e50a44640f4b";
            hash = "sha256-f3MKm/lWp5Ck/ydh4Uwr8Qf2RH2n2mfCbQZ7Q6psjkk=";
          };

          patches = [ ];

          pnpmDeps = pkgs.fetchPnpmDeps {
            inherit (finalAttrs)
              pname
              src
              patches
              postPatch
              ;
            pnpm = pkgs.pnpm_11;
            fetcherVersion = 4;
            hash = "sha256-/BoLLeKsftWv1bjWuND8967YGhqWEaCZZU6z/oa+0oM=";
          };

          preBuild = (old.preBuild or "") + ''
            mkdir -p src/userplugins
            for dir in ${inputs.vesktop-plugins}/*/; do
              cp -r "$dir" src/userplugins/
            done
          '';

          postPatch = ''
            substituteInPlace src/main/ipcMain.ts \
              --replace-fail \
                'sender.postMessage(IpcEvents.QUICK_CSS_UPDATE, await readCss());' \
                'try { sender.postMessage(IpcEvents.QUICK_CSS_UPDATE, await readCss()); } catch { }' \
              --replace-fail \
                'sender.postMessage(IpcEvents.THEME_UPDATE, void 0);' \
                'try { sender.postMessage(IpcEvents.THEME_UPDATE, void 0); } catch { }'
          '';
        }
      );

      customVesktop = pkgs.vesktop.overrideAttrs (old: {
        postPatch = (old.postPatch or "") + ''
          substituteInPlace src/main/vencordFilesDir.ts \
            --replace-fail 'State.store.vencordDir || ' ""
          substituteInPlace src/preload/index.ts \
            --replace-fail 'Promise.all([checkDiscordStartup()' \
              'if (location.protocol !== "chrome-error:") Promise.all([checkDiscordStartup()'
        '';

        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.makeWrapper ];

        postFixup = (old.postFixup or "") + ''
          mv $out/bin/vesktop $out/bin/.vesktop-unlogged
          makeWrapper ${lib.getExe' pkgs.systemd "systemd-cat"} $out/bin/vesktop \
            --add-flags "--identifier=vesktop" \
            --add-flags "--stderr-priority=warning" \
            --add-flags "$out/bin/.vesktop-unlogged" \
            --add-flags "--enable-logging=stderr" \
            --add-flags "--log-level=2" \
            --add-flags "--disable-gpu-memory-buffer-video-frames" \
            --add-flags "--enable-features=VaapiVideoEncoder,VaapiVideoDecodeLinuxGL" \
            --set-default ELECTRON_ENABLE_STACK_DUMPING 1 \
            --set-default __EGL_VENDOR_LIBRARY_FILENAMES \
              /run/opengl-driver/share/glvnd/egl_vendor.d/50_mesa.json
        '';
      });

    in
    {
      xdg.configFile = {
        "vesktop/theme-looks/flat.css".source = ./flat.css;
        "vesktop/theme-looks/solid.css".source = ./solid.css;
      };

      home.activation.vesktopLook = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        look=$(cat ${lib.escapeShellArg "${config.xdg.stateHome}/quickshell/look"} 2>/dev/null || echo flat)
        [ "$look" = solid ] || look=flat
        $DRY_RUN_CMD mkdir -p ${lib.escapeShellArg "${config.xdg.configHome}/vesktop/themes"}
        $DRY_RUN_CMD install -m 644 \
          ${lib.escapeShellArg "${config.xdg.configHome}/vesktop/theme-looks"}/"$look".css \
          ${lib.escapeShellArg "${config.xdg.configHome}/vesktop/themes/look.css"}
      '';

      systemd.user.services.headset-mute = {
        Unit.Description = "Follow the headset's mic mute button for Vesktop";
        Service = {
          ExecStart = "${pkgs.python3}/bin/python3 ${../../scripts/vesktop/headset-mute.py}";
          Restart = "always";
          RestartSec = 5;
        };
        Install.WantedBy = [ "default.target" ];
      };

      theme-engine.apps.vesktop = {
        template = builtins.readFile ./theme.css.tmpl;
        target = "~/.config/vesktop/themes/theme.css";
      };

      programs.vesktop = {
        enable = true;
        package = customVesktop.override { vencord = customVencord; };
        vencord.useSystem = true;
        mutableSettings = true;
        settings = {
          discordBranch = "stable";
          firstLaunch = false;
          arRPC = false;
          minimizeToTray = "on";
          closeToTray = "on";
          hardwareAcceleration = true;
          hardwareVideoAcceleration = true;
          customTitleBar = false;
          appBadge = true;
          transparentWindow = false;
        };
        vencord.settings = {
          notifyAboutUpdates = false;
          autoUpdate = true;
          autoUpdateNotification = false;
          useQuickCss = true;
          themeLinks = [ ];
          enabledThemes = [
            "theme.css"
            "look.css"
          ];
          enableReactDevtools = false;
          frameless = true;
          transparent = true;
          winCtrlQ = false;
          macosTranslucency = false;
          disableMinSize = false;
          winNativeTitleBar = false;
          plugins = {
            # keep-sorted start
            BypassDnD.enabled = true;
            ClearURLs.enabled = true;
            CrashHandler.enabled = true;
            FakeNitro.enabled = true;
            FavoriteGifs.enabled = true;
            FixCodeblockGap.enabled = true;
            HeadsetMute.enabled = true;
            MarkdownPreview.enabled = true;
            MessageLogger.enabled = true;
            NotchVoice.enabled = true;
            PhoneDeafen.enabled = true;
            ShikiCodeblocks.enabled = true;
            ShowHiddenChannels.enabled = true;
            SupportHelper.dismissedOutdatedVesktopWarning = true;
            TypingTweaks.enabled = true;
            Unindent.enabled = true;
            VimNav.enabled = true;
            WebScreenShareFixes.enabled = true;
            WindowTitle.enabled = true;
            YoutubeAdblock.enabled = true;
            # keep-sorted end
          };
        };
      };
    };
}
