{ ... }:
let
  serve =
    pkgs:
    pkgs.writeShellApplication {
      name = "sessions-serve";
      runtimeInputs = [
        pkgs.dtach
        pkgs.python3
        pkgs.tmux
      ];
      text = "exec python3 -I ${../../scripts/sessions/sessions.py}";
    };
in
{
  flake.modules.nixos.sessions =
    { lib, pkgs, ... }:
    {
      users.users.neru.openssh.authorizedKeys.keys = map (
        key: ''command="${lib.getExe (serve pkgs)}",restrict ${key}''
      ) (lib.filter (line: line != "") (lib.splitString "\n" (builtins.readFile ./authorized_keys)));
    };

  flake.modules.homeManager.sessions =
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
      jsch = pkgs.fetchurl {
        url = "https://repo1.maven.org/maven2/com/github/mwiede/jsch/2.28.9/jsch-2.28.9.jar";
        hash = "sha256-xHTS6uvIt9n/AZ2b7Dft5djZoQLOrl/Ow5t5zuBALJg=";
      };
      bouncycastle = pkgs.fetchurl {
        url = "https://repo1.maven.org/maven2/org/bouncycastle/bcprov-jdk18on/1.87/bcprov-jdk18on-1.87.jar";
        hash = "sha256-EtLT3YKp7BXpLsfHlD7mT2CXxtwSwH6YTxaTt3Vluao=";
      };
      apk =
        pkgs.runCommand "sessions.apk"
          {
            nativeBuildInputs = [
              pkgs.kotlin
              pkgs.zip
            ];
            src = ./app;
          }
          ''
            tools=$(echo ${sdk}/build-tools/*)
            platform=${sdk}/platforms/android-36
            mkdir -p assets dex libs
            sed 's/^/victus /' ${./host_key} > assets/known_hosts
            for jar in ${jsch} ${bouncycastle}; do
              cp $jar libs/$(stripHash $jar)
              chmod u+w libs/$(stripHash $jar)
              zip -q -d libs/$(stripHash $jar) 'META-INF/versions/*' 'module-info.class' || true
            done
            kotlinc -no-reflect -include-runtime -cp $platform/android.jar:libs/jsch-2.28.9.jar -d classes.jar $src/*.kt ${../phone/launcher/Icons.kt} ${../phone/launcher/Side.kt}
            $tools/d8 --lib $platform/android.jar --min-api 34 --output dex classes.jar libs/*.jar
            $tools/aapt2 compile --dir $src/res -o res.zip
            $tools/aapt2 link -o base.apk -I $platform/android.jar --manifest $src/AndroidManifest.xml res.zip \
              -A assets --min-sdk-version 34 --target-sdk-version 36 --version-code 1 --version-name 1
            touch -d 1980-01-01 dex/*.dex
            (cd dex && zip -X ../base.apk *.dex)
            $tools/zipalign -f 4 base.apk $out
          '';
      wrap = pkgs.writeShellApplication {
        name = "claude-dtach";
        runtimeInputs = [ pkgs.dtach ];
        text = builtins.readFile ../../scripts/sessions/claude.sh;
      };
      push = pkgs.writeShellApplication {
        name = "sessions-push";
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
          known_hosts=${../phone/known_hosts}
        ''
        + builtins.readFile ../../scripts/phone/phone-ssh.sh
        + builtins.readFile ../../scripts/sessions/push.sh;
      };
      install = pkgs.writeShellApplication {
        name = "phone-sessions";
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
          apk=${apk}
          keys=${utils.dotfiles}/sessions/authorized_keys
          known_hosts=${../phone/known_hosts}
        ''
        + builtins.readFile ../../scripts/phone/phone-ssh.sh
        + builtins.readFile ../../scripts/sessions/phone-sessions.sh;
      };
    in
    {
      programs.zsh.initContent = lib.mkAfter ''
        claude() { ${lib.getExe wrap} "$@"; }
      '';

      system-manager.commands."sessions hook" = {
        package = pkgs.writeShellApplication {
          name = "sessions-hook";
          runtimeInputs = [
            pkgs.python3
            push
          ];
          text = "exec python3 -I ${../../scripts/sessions/sessions.py} hook";
        };
        desc = "record what a Claude session asks and push it to the phone when you are away (a Claude Code hook)";
      };

      system-manager.commands."phone sessions" = {
        package = install;
        desc = "install the Sessions app on the phone and authorize its key";
      };
    };
}
