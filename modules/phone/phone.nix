{ config, ... }:
let
  inherit (config.flake.lib) obel-mono;
in
{
  flake.modules.nixos.phone =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      sync-up = pkgs.writeShellApplication {
        name = "phone-sync-up";
        runtimeInputs = [ config.systemd.package ];
        text = builtins.readFile ../../scripts/phone/phone-sync-up.sh;
      };
      link = pkgs.writeShellApplication {
        name = "phone-link";
        runtimeInputs = [
          # keep-sorted start
          (pkgs.python3.withPackages (ps: [ ps.evdev ]))
          config.systemd.package
          pkgs.libnotify
          pkgs.wireplumber
          pkgs.wl-clipboard
          pkgs.wtype
          # keep-sorted end
        ];
        text = "exec python3 -I ${../../scripts/phone/link.py} ${../../scripts/deadlines/board.py}";
      };
      push = pkgs.writeShellApplication {
        name = "phone-approve-push";
        runtimeInputs = [
          # keep-sorted start
          pkgs.coreutils
          pkgs.gawk
          pkgs.iproute2
          pkgs.openssh
          pkgs.python3
          pkgs.tailscale
          # keep-sorted end
        ];
        text = ''
          known_hosts=${./known_hosts}
        ''
        + builtins.readFile ../../scripts/phone/phone-ssh.sh
        + builtins.readFile ../../scripts/phone/phone-approve-push.sh;
      };
      approve = pkgs.writeShellApplication {
        name = "phone-approve";
        runtimeInputs = [
          # keep-sorted start
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.jq
          pkgs.openssl
          # keep-sorted end
        ];
        text = ''
          user=neru
          pem=${./approve.pem}
        ''
        + builtins.readFile ../../scripts/phone/phone-approve.sh;
      };
    in
    {
      nixpkgs.config.android_sdk.accept_license = true;

      boot.extraModulePackages = [ config.boot.kernelPackages.v4l2loopback ];
      boot.kernelModules = [ "v4l2loopback" ];
      boot.extraModprobeConfig = ''
        options v4l2loopback devices=1 video_nr=10 card_label=Phone exclusive_caps=1
      '';

      systemd.tmpfiles.rules = [ "d /run/phone-approve 0700 neru root -" ];

      systemd.services."polkit-agent-helper@".serviceConfig.ReadWritePaths = [ "/run/phone-approve" ];

      systemd.user.services.phone-approve = {
        description = "Ask the phone to approve pending polkit requests";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = lib.getExe push;
        };
      };

      systemd.user.paths.phone-approve = {
        description = "Watch for polkit requests the phone can approve";
        wantedBy = [ "default.target" ];
        pathConfig.PathChanged = "/run/phone-approve";
      };

      security.pam.services = lib.genAttrs [ "polkit-1" "sudo" ] (service: {
        rules.auth.phone = {
          enable = builtins.readFile ./approve.pem != "";
          order = config.security.pam.services.${service}.rules.auth.unix.order - 10;
          control = "sufficient";
          modulePath = "${config.security.pam.package}/lib/security/pam_exec.so";
          args = [
            "quiet"
            "stdout"
            "seteuid"
            (lib.getExe approve)
          ];
        };
      });

      services.udev.extraRules = ''
        ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="04e8", TAG+="systemd", ENV{SYSTEMD_USER_WANTS}+="phone-tether.service"
        ACTION=="add", SUBSYSTEM=="video4linux", ATTR{name}=="Phone", RUN+="${pkgs.coreutils}/bin/chown neru /sys%p/uevent"
      '';

      networking.networkmanager.ensureProfiles.profiles.phone-tether = {
        connection = {
          id = "phone-tether";
          type = "ethernet";
          autoconnect-priority = 10;
        };
        match.interface-name = "enp0s20f0u*";
        ipv4 = {
          method = "auto";
          route-metric = 700;
        };
        ipv6 = {
          method = "auto";
          route-metric = 700;
        };
      };

      services.openssh = {
        enable = true;
        openFirewall = false;
        startWhenNeeded = true;
        settings = {
          AllowUsers = [ "neru" ];
          KbdInteractiveAuthentication = false;
          PasswordAuthentication = false;
          PermitRootLogin = "no";
        };
      };
      hardware.uinput.enable = true;
      users.users.neru.extraGroups = [ "uinput" ];
      users.users.neru.openssh.authorizedKeys.keyFiles = [ ./authorized_keys ];
      users.users.neru.openssh.authorizedKeys.keys = map (
        key: ''command="${lib.getExe link}",restrict ${key}''
      ) (lib.filter (line: line != "") (lib.splitString "\n" (builtins.readFile ./launcher_keys)));
      networking.firewall.interfaces."enp0s20f0u+".allowedTCPPorts = [ 22 ];

      services.tailscale = {
        enable = true;
        interfaceName = "userspace-networking";
      };

      networking.networkmanager.dispatcherScripts = [
        {
          source = "${sync-up}/bin/phone-sync-up";
        }
      ];
    };

  flake.modules.homeManager.phone =
    {
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      sdk =
        (pkgs.androidenv.composeAndroidPackages { platformVersions = [ "36" ]; }).androidsdk
        + "/libexec/android-sdk";
      palettes = pkgs.writeText "themes.json" (
        builtins.toJSON (
          lib.sort (a: b: a.name < b.name) (
            map (
              file:
              let
                theme = lib.importTOML file;
              in
              theme.colors
              // {
                name = lib.removeSuffix ".toml" (baseNameOf file);
                font = lib.replaceStrings [ " " ] [ "" ] theme.fonts.mono;
              }
            ) (lib.filesystem.listFilesRecursive ../theme-engine/themes)
          )
        )
      );
      jsch = pkgs.fetchurl {
        url = "https://repo1.maven.org/maven2/com/github/mwiede/jsch/2.28.9/jsch-2.28.9.jar";
        hash = "sha256-xHTS6uvIt9n/AZ2b7Dft5djZoQLOrl/Ow5t5zuBALJg=";
      };
      bouncycastle = pkgs.fetchurl {
        url = "https://repo1.maven.org/maven2/org/bouncycastle/bcprov-jdk18on/1.87/bcprov-jdk18on-1.87.jar";
        hash = "sha256-EtLT3YKp7BXpLsfHlD7mT2CXxtwSwH6YTxaTt3Vluao=";
      };
      launcher =
        pkgs.runCommand "bare-launcher.apk"
          {
            __structuredAttrs = true;
            nativeBuildInputs = [
              pkgs.kotlin
              pkgs.zip
            ];
            src = ./launcher;
            fonts = [
              pkgs.nerd-fonts.geist-mono
              pkgs.nerd-fonts.go-mono
              (obel-mono pkgs)
            ];
            families = lib.unique (
              map (
                file:
                let
                  fonts = (lib.importTOML file).fonts;
                in
                fonts.mono
              ) (lib.filesystem.listFilesRecursive ../theme-engine/themes)
            );
          }
          ''
            tools=$(echo ${sdk}/build-tools/*)
            platform=${sdk}/platforms/android-36
            mkdir -p assets/fonts dex libs
            sed 's/^/victus /' ${../sessions/host_key} > assets/known_hosts
            for jar in ${jsch} ${bouncycastle}; do
              cp $jar libs/$(stripHash $jar)
              chmod u+w libs/$(stripHash $jar)
              zip -q -d libs/$(stripHash $jar) 'META-INF/versions/*' 'module-info.class' || true
            done
            cp ${./termux/bin/pc} assets/pc
            cp ${./termux/bin/serve} assets/serve
            cp ${palettes} assets/themes.json
            cp ${./localsend.json} assets/localsend.json
            cp ${pkgs.lucide}/share/fonts/truetype/Lucide.ttf assets/icons.ttf
            for family in "''${families[@]}"; do
              name=''${family// /}
              cp "$(find "''${fonts[@]}" -name "$name-Regular.*" -print -quit)" "assets/fonts/$name.ttf"
            done
            kotlinc -no-reflect -include-runtime -cp $platform/android.jar:libs/jsch-2.28.9.jar -d classes.jar $src/*.kt
            $tools/d8 --lib $platform/android.jar --min-api 34 --output dex classes.jar libs/*.jar
            $tools/aapt2 compile --dir $src/res -o res.zip
            $tools/aapt2 link -o base.apk -I $platform/android.jar --manifest $src/AndroidManifest.xml res.zip \
              -A assets --min-sdk-version 34 --target-sdk-version 36 --version-code 1 --version-name 1
            touch -d 1980-01-01 dex/*.dex
            (cd dex && zip -X ../base.apk *.dex)
            $tools/zipalign -f 4 base.apk $out
          '';
      stickersDex = pkgs.runCommand "stickers-dex" { nativeBuildInputs = [ pkgs.kotlin ]; } ''
        tools=$(echo ${sdk}/build-tools/*)
        platform=${sdk}/platforms/android-36
        kotlinc -no-reflect -include-runtime -cp $platform/android.jar -d classes.jar ${./stickers}/*.kt ${./launcher/Icons.kt}
        mkdir $out
        $tools/d8 --lib $platform/android.jar --min-api 34 --output $out classes.jar
      '';
      stickersRes = pkgs.runCommand "stickers-res.zip" { } ''
        $(echo ${sdk}/build-tools/*)/aapt2 compile --dir ${./stickers/res} -o $out
      '';
      stickers = pkgs.writeShellApplication {
        name = "phone-stickers";
        runtimeInputs = [
          # keep-sorted start
          pkgs.android-tools
          pkgs.apksigner
          pkgs.coreutils
          pkgs.curl
          pkgs.ffmpeg-headless
          pkgs.imagemagick
          pkgs.jdk
          pkgs.openssh
          pkgs.python3
          pkgs.tailscale
          pkgs.unzip
          pkgs.zip
          # keep-sorted end
        ];
        text = ''
          tools=$(echo ${sdk}/build-tools/*)
          platform=${sdk}/platforms/android-36
          manifest=${./stickers/AndroidManifest.xml}
          dex=${stickersDex}/classes.dex
          res=${stickersRes}
          link=${../../scripts/phone/sticker-link.sh}
          known_hosts=${./known_hosts}
        ''
        + builtins.readFile ../../scripts/phone/phone-ssh.sh
        + builtins.readFile ../../scripts/phone/phone-stickers.sh;
      };
      tailscaled =
        pkgs.runCommand "tailscaled-android-${pkgs.tailscale.version}"
          { nativeBuildInputs = [ pkgs.tailscale.go ]; }
          ''
            cp -r ${pkgs.tailscale.src} src
            chmod -R u+w src
            cd src
            cp -r ${pkgs.tailscale.goModules} vendor
            cp ${./android_ifaces.go} cmd/tailscaled/android_ifaces.go
            export HOME=$TMPDIR GOCACHE=$TMPDIR/cache GOFLAGS=-mod=vendor GOOS=linux GOARCH=arm64 CGO_ENABLED=0
            go build -trimpath -tags ts_include_cli -o $out \
              -ldflags "-s -w -X tailscale.com/version.longStamp=${pkgs.tailscale.version} -X tailscale.com/version.shortStamp=${pkgs.tailscale.version}" \
              ./cmd/tailscaled
          '';
      install = pkgs.writeShellApplication {
        name = "phone-install";
        runtimeInputs = [
          # keep-sorted start
          pkgs.android-tools
          pkgs.apksigner
          pkgs.coreutils
          pkgs.jdk
          pkgs.openssh
          pkgs.python3
          pkgs.tailscale
          # keep-sorted end
        ];
        text = ''
          apk=${launcher}
          keys=${utils.dotfiles}/phone/launcher_keys
          pem=${utils.dotfiles}/phone/approve.pem
          known_hosts=${./known_hosts}
        ''
        + builtins.readFile ../../scripts/phone/phone-ssh.sh
        + builtins.readFile ../../scripts/phone/phone-install.sh;
      };
      tether = pkgs.writeShellApplication {
        name = "phone-tether";
        runtimeInputs = [
          # keep-sorted start
          pkgs.android-tools
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.iproute2
          # keep-sorted end
        ];
        text = builtins.readFile ../../scripts/phone/phone-tether.sh;
      };
      calls = pkgs.writeShellApplication {
        name = "phone-calls";
        runtimeInputs = [
          (pkgs.python3.withPackages (ps: [
            ps.dbus-python
            ps.pygobject3
          ]))
        ];
        text = "exec python3 -I ${../../scripts/phone/calls.py}";
      };
      clip = pkgs.writeShellApplication {
        name = "phone-clip";
        runtimeInputs = [
          # keep-sorted start
          pkgs.coreutils
          pkgs.gawk
          pkgs.iproute2
          pkgs.libnotify
          pkgs.openssh
          pkgs.python3
          pkgs.tailscale
          pkgs.wl-clipboard
          # keep-sorted end
        ];
        text = ''
          known_hosts=${./known_hosts}
        ''
        + builtins.readFile ../../scripts/phone/phone-ssh.sh
        + builtins.readFile ../../scripts/phone/phone-clip.sh;
      };
      screen = pkgs.writeShellApplication {
        name = "phone-screen";
        runtimeInputs = [
          # keep-sorted start
          pkgs.android-tools
          pkgs.coreutils
          pkgs.libnotify
          pkgs.scrcpy
          # keep-sorted end
        ];
        text = builtins.readFile ../../scripts/phone/phone-screen.sh;
      };
      camera = pkgs.writeShellApplication {
        name = "phone-camera";
        runtimeInputs = [
          # keep-sorted start
          pkgs.android-tools
          pkgs.coreutils
          pkgs.libnotify
          pkgs.scrcpy
          pkgs.systemd
          # keep-sorted end
        ];
        text = builtins.readFile ../../scripts/phone/phone-camera.sh;
      };
      walls = pkgs.writeShellApplication {
        name = "phone-walls";
        runtimeInputs = [
          (pkgs.python3.withPackages (ps: [ ps.pillow ]))
          pkgs.systemd
        ];
        text = ''exec python3 ${../../scripts/phone/phone-walls.py} "$@"'';
      };
      themepark = pkgs.writeShellApplication {
        name = "phone-themepark";
        runtimeInputs = [
          pkgs.android-tools
          pkgs.python3
        ];
        text = ''exec python3 -I ${../../scripts/phone/phone-themepark.py} ${../theme-engine/themes} "$@"'';
      };
      icon-res = pkgs.linkFarm "phone-icon-res" {
        "dev.neru.bare" = ./launcher/res/drawable;
        "dev.neru.sessions" = ../sessions/app/res/drawable;
        "dev.neru.stickers" = ./stickers/res/drawable;
        "dev.neru.vela" = ../vela-phone/app/res/drawable;
      };
      sync = pkgs.writeShellApplication {
        name = "phone-sync";
        runtimeInputs = [
          # keep-sorted start
          (pkgs.python3.withPackages (ps: [ ps.pillow ]))
          pkgs.android-tools
          pkgs.apksigner
          pkgs.coreutils
          pkgs.fontconfig
          pkgs.gawk
          pkgs.gnugrep
          pkgs.gnused
          pkgs.iproute2
          pkgs.openssh
          pkgs.tailscale
          # keep-sorted end
        ];
        text = ''
          known_hosts=${./known_hosts}
          tools=$(echo ${sdk}/build-tools/*)
          platform=${sdk}/platforms/android-36
          icon_res=${icon-res}
        ''
        + builtins.readFile ../../scripts/phone/phone-ssh.sh
        + builtins.readFile ../../scripts/phone/phone-sync.sh;
      };
    in
    {
      home.packages = [ pkgs.tmux ];

      system-manager.commands = {
        "phone calls" = {
          package = calls;
          desc = "the phone's calls and contacts over Bluetooth, as JSON lines (run by the shell)";
        };
        "phone clip" = {
          package = clip;
          desc = "send the clipboard's text to the phone";
        };
        "phone screen" = {
          package = screen;
          desc = "mirror the phone (screen), or use its camera as a webcam (camera [back|front|off], the same again to stop)";
        };
        "phone tether" = {
          package = tether;
          desc = "turn on USB tethering on the plugged-in phone (adb; runs on every plug-in)";
        };
        "phone install" = {
          package = install;
          desc = "install the launcher on the phone";
        };
        "phone stickers" = {
          package = stickers;
          desc = "build and install a WhatsApp sticker pack";
        };
        "phone sync" = {
          package = sync;
          desc = "push the wallpaper and theme to the phone";
        };
        "phone themepark" = {
          package = themepark;
          desc = "push the phone's quick panel, keyboard and volume themes for Theme Park (adb)";
        };
        "phone walls" = {
          package = walls;
          desc = "list or set wallpapers (called by the phone's pc)";
        };
      };

      xdg.dataFile."phone/tailscaled".source = tailscaled;

      theme-engine.apps.phone = {
        target = "~/.local/share/theme-engine/phone.json";
        template = builtins.readFile ./phone.json.tmpl;
      };

      theme-engine.apps.phone-termux = {
        target = "~/.local/share/theme-engine/phone-termux.properties";
        template = builtins.readFile ./colors.properties.tmpl;
      };

      systemd.user.services."phone-camera@" = {
        Unit.Description = "Phone %i camera as the Phone webcam";
        Service = {
          ExecStart = "${camera}/bin/phone-camera %i";
          ExecStopPost = "${camera}/bin/phone-camera done";
        };
      };

      systemd.user.services.phone-tether = {
        Unit = {
          Description = "Turn on USB tethering on the plugged-in phone";
          Wants = [ "phone-sync.service" ];
        };
        Service = {
          Type = "oneshot";
          ExecStart = "${tether}/bin/phone-tether";
        };
      };

      systemd.user.services.phone-sync = {
        Unit = {
          Description = "Push the wallpaper and theme to the phone";
          After = [ "phone-tether.service" ];
        };
        Service = {
          Type = "oneshot";
          ExecStart = "${sync}/bin/phone-sync";
        };
        Install.WantedBy = [ "default.target" ];
      };

      systemd.user.paths.phone-sync = {
        Unit.Description = "Watch the wallpaper and theme for the phone";
        Path.PathChanged = [
          "%h/.local/state/quickshell/wallpaper"
          "%h/.local/share/theme-engine/phone.json"
          "%h/.local/share/theme-engine/phone-termux.properties"
        ];
        Install.WantedBy = [ "default.target" ];
      };

      systemd.user.timers.phone-sync = {
        Unit.Description = "Retry pushes the phone missed";
        Timer = {
          OnBootSec = "15min";
          OnUnitActiveSec = "15min";
        };
        Install.WantedBy = [ "timers.target" ];
      };
    };
}
