{ ... }:
{
  flake.modules.homeManager.blood =
    { pkgs, ... }:
    let
      version = "0.0.28";

      blood = pkgs.stdenv.mkDerivation {
        pname = "blood";
        inherit version;
        src = pkgs.fetchurl {
          url = "https://github.com/anomalyco/blood/releases/download/v${version}/blood-${version}-linux-x86_64.tar.gz";
          hash = "sha256-ZyL0jsBAcBdZXAU5aCB3EyOFYHcQ8WV+N2aISmSDNls=";
        };
        sourceRoot = ".";
        nativeBuildInputs = with pkgs; [
          # keep-sorted start
          autoPatchelfHook
          makeWrapper
          # keep-sorted end
        ];
        dontAutoPatchelf = true;
        dontStrip = true;
        dontPatchELF = true;
        installPhase = ''
          runHook preInstall
          mkdir -p $out/bin $out/libexec/blood
          cp -r blood blood-dev share std-store $out/libexec/blood/
          skill=$out/libexec/blood/share/skill/SKILL.md
          sed -i '/^# Blood$/r ${./this-machine.md}' $skill
          grep -q '^## This machine$' $skill
          runHook postInstall
        '';
        postFixup = ''
          autoPatchelf --no-recurse $out/libexec/blood
          for name in blood blood-dev; do
            makeWrapper $out/libexec/blood/$name $out/bin/$name \
              --set-default BLOOD_CC ${pkgs.clang}/bin/clang
          done
        '';
      };
    in
    {
      home.packages = [ blood ];
      home.file.".claude/skills/blood".source = "${blood}/libexec/blood/share/skill";
    };
}
