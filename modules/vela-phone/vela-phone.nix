{ inputs, ... }:
let
  serve =
    pkgs:
    pkgs.writeShellApplication {
      name = "vela-phone-serve";
      runtimeInputs = [
        pkgs.libsecret
        pkgs.python3
      ];
      text = "exec python3 -I ${../../scripts/vela-phone/serve.py}";
    };
in
{
  flake.modules.nixos.vela-phone =
    { lib, pkgs, ... }:
    {
      users.users.neru.openssh.authorizedKeys.keys = map (
        key: ''command="${lib.getExe (serve pkgs)}",restrict ${key}''
      ) (lib.filter (line: line != "") (lib.splitString "\n" (builtins.readFile ./authorized_keys)));
    };

  flake.modules.homeManager.vela-phone =
    { pkgs, utils, ... }:
    let
      android = pkgs.androidenv.composeAndroidPackages {
        platformVersions = [ "36" ];
        includeNDK = true;
      };
      sdk = android.androidsdk + "/libexec/android-sdk";
      ndk = "${android.ndk-bundle}/libexec/android-sdk/ndk/${android.ndk-bundle.version}";
      rust =
        with inputs.fenix.packages.${pkgs.stdenv.hostPlatform.system};
        combine [
          stable.cargo
          stable.rustc
          targets.aarch64-linux-android.stable.rust-std
        ];
      adblock = pkgs.stdenv.mkDerivation {
        pname = "vela-adblock";
        version = "0.1.0";
        src = ./adblock;
        cargoDeps = pkgs.rustPlatform.importCargoLock { lockFile = ./adblock/Cargo.lock; };
        nativeBuildInputs = [
          pkgs.rustPlatform.cargoSetupHook
          rust
        ];
        CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER = "${ndk}/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android34-clang";
        CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS = "-C link-arg=-Wl,-z,max-page-size=16384";
        buildPhase = ''
          cargo build --release --offline --target aarch64-linux-android
        '';
        installPhase = ''
          install -Dm644 target/aarch64-linux-android/release/libvela_adblock.so $out/lib/arm64-v8a/libvela_adblock.so
        '';
      };
      webkit = pkgs.fetchurl {
        url = "https://dl.google.com/android/maven2/androidx/webkit/webkit/1.18.0/webkit-1.18.0.aar";
        hash = "sha256-8VoL19UfS7jf/dOiz1gp+afemtS6JoL6hdYZAyBQWB8=";
      };
      core = pkgs.fetchurl {
        url = "https://dl.google.com/android/maven2/androidx/core/core/1.1.0/core-1.1.0.aar";
        hash = "sha256-dsfPvllv48CaaYO/HInoiSmcCKyaO1LOUYKgiNBWZH4=";
      };
      jsch = pkgs.fetchurl {
        url = "https://repo1.maven.org/maven2/com/github/mwiede/jsch/2.28.9/jsch-2.28.9.jar";
        hash = "sha256-xHTS6uvIt9n/AZ2b7Dft5djZoQLOrl/Ow5t5zuBALJg=";
      };
      bouncycastle = pkgs.fetchurl {
        url = "https://repo1.maven.org/maven2/org/bouncycastle/bcprov-jdk18on/1.87/bcprov-jdk18on-1.87.jar";
        hash = "sha256-EtLT3YKp7BXpLsfHlD7mT2CXxtwSwH6YTxaTt3Vluao=";
      };
      apk =
        pkgs.runCommand "vela-phone.apk"
          {
            nativeBuildInputs = [
              pkgs.kotlin
              pkgs.unzip
              pkgs.zip
            ];
            src = ./app;
          }
          ''
            tools=$(echo ${sdk}/build-tools/*)
            platform=${sdk}/platforms/android-36
            mkdir -p assets/scripts dex libs lib/arm64-v8a
            cp ${../vela/sites.js.tmpl} assets/scripts/site-theme.js
            cp ${../vela/app/bindings.json} assets/bindings.json
            cp -r ${../vela/app/start} assets/start
            cp ${../vela/app/js/start.js} assets/start.js
            cp ${../vela/app/js/start.css} assets/start.css
            cp ${../vela/greasemonkey/x-fixup.js} assets/scripts/x-fixup.js
            cp ${../vela/app/js/quirks/youtube.js} assets/scripts/quirk-youtube.js
            cp ${../vela/app/js/quirks/webauthn.js} assets/scripts/quirk-webauthn.js
            sed 's/^/victus /' ${../sessions/host_key} > assets/known_hosts
            unzip -p ${webkit} classes.jar > libs/webkit.jar
            unzip -p ${core} classes.jar > libs/core.jar
            for jar in ${jsch} ${bouncycastle}; do
              cp $jar libs/$(stripHash $jar)
              chmod u+w libs/$(stripHash $jar)
              zip -q -d libs/$(stripHash $jar) 'META-INF/versions/*' 'module-info.class' || true
            done
            kotlinc -no-reflect -include-runtime -cp $platform/android.jar:libs/webkit.jar:libs/jsch-2.28.9.jar -d classes.jar $src/*.kt ${../phone/launcher/Icons.kt} ${../phone/launcher/Side.kt}
            $tools/d8 --lib $platform/android.jar --min-api 34 --output dex classes.jar libs/*.jar
            $tools/aapt2 compile --dir $src/res -o res.zip
            $tools/aapt2 link -o base.apk -I $platform/android.jar --manifest $src/AndroidManifest.xml res.zip \
              -A assets --min-sdk-version 34 --target-sdk-version 36 --version-code 1 --version-name 1
            cp ${adblock}/lib/arm64-v8a/libvela_adblock.so lib/arm64-v8a/
            touch -d 1980-01-01 dex/*.dex lib/arm64-v8a/*.so
            (cd dex && zip -X ../base.apk *.dex)
            zip -X base.apk lib/arm64-v8a/libvela_adblock.so
            $tools/zipalign -f -p 4 base.apk $out
          '';
      sendTab = pkgs.writeShellApplication {
        name = "phone-tab";
        runtimeInputs = [
          # keep-sorted start
          pkgs.coreutils
          pkgs.gawk
          pkgs.iproute2
          pkgs.libnotify
          pkgs.openssh
          pkgs.python3
          pkgs.tailscale
          # keep-sorted end
        ];
        text = ''
          known_hosts=${../phone/known_hosts}
        ''
        + builtins.readFile ../../scripts/phone/phone-ssh.sh
        + builtins.readFile ../../scripts/vela-phone/tab.sh;
      };
      install = pkgs.writeShellApplication {
        name = "phone-vela";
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
          keys=${utils.dotfiles}/vela-phone/authorized_keys
          known_hosts=${../phone/known_hosts}
        ''
        + builtins.readFile ../../scripts/phone/phone-ssh.sh
        + builtins.readFile ../../scripts/vela-phone/install.sh;
      };
    in
    {
      system-manager.commands."phone vela" = {
        package = install;
        desc = "install Vela on the phone and authorize its key";
      };

      system-manager.commands."phone tab" = {
        package = sendTab;
        desc = "send a url to Vela on the phone, which shows it as a notification";
      };

      xdg.dataFile."vela/userscripts/phone".source = "${sendTab}/bin/phone-tab";
    };
}
