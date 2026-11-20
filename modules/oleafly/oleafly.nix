{ ... }:
{
  flake.modules.homeManager.oleafly =
    { pkgs, ... }:
    let
      version = "0.4.8";

      contents = pkgs.appimageTools.extract {
        pname = "oleafly";
        inherit version;
        src = pkgs.fetchurl {
          url = "https://github.com/Oleafly/Oleafly/releases/download/v${version}/Oleafly_${version}_amd64.AppImage";
          hash = "sha256-E7fqalPPHLe3JctLQBarbZzTvQaSHllIyTeRhe3kUpI=";
        };
        postExtract = ''
          chmod u+w $out/usr/bin
          ln -sf ${pkgs.typst}/bin/typst $out/usr/bin/typst
        '';
      };

      desktop = pkgs.appimageTools.wrapAppImage {
        pname = "oleafly-desktop";
        inherit version;
        src = contents;
        extraInstallCommands = ''
          install -Dm444 ${contents}/Oleafly.desktop $out/share/applications/oleafly.desktop
          cp -r ${contents}/usr/share/icons $out/share/
        '';
      };

      cli = pkgs.stdenv.mkDerivation {
        pname = "oleafly";
        inherit version;
        src = contents;
        nativeBuildInputs = with pkgs; [
          # keep-sorted start
          autoPatchelfHook
          makeWrapper
          # keep-sorted end
        ];
        buildInputs = with pkgs; [
          # keep-sorted start
          libnsl
          libxcrypt-legacy
          stdenv.cc.cc.lib
          # keep-sorted end
        ];
        installPhase = ''
          runHook preInstall
          mkdir -p $out/bin $out/libexec/oleafly
          cp -P usr/bin/{oleafly-cli,pandoc,tectonic,tectonic-biber,typst} $out/libexec/oleafly/
          makeWrapper $out/libexec/oleafly/oleafly-cli $out/bin/oleafly \
            --inherit-argv0 \
            --set-default OLEAFLY_APP ${desktop}/bin/oleafly-desktop
          runHook postInstall
        '';
      };
    in
    {
      home.packages = [
        cli
        desktop
      ];
    };
}
