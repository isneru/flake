{
  config,
  inputs,
  lib,
  ...
}:
let
  catalogue = lib.importTOML ./catalogue.toml;

  sources =
    input: [ input.outPath ] ++ lib.concatMap sources (builtins.attrValues (input.inputs or { }));

  slow-to-build =
    let
      system = config.flake.nixosConfigurations.victus.config;
    in
    [
      system.programs.driftwm.package
      system.boot.lanzaboote.package
    ]
    ++ lib.filter (
      package:
      lib.elem (lib.getName package) [
        # keep-sorted start
        "obel-mono-nerd-font"
        "outfit-font"
        "quickshell-wrapped"
        # keep-sorted end
      ]
    ) (system.fonts.packages ++ system.home-manager.users.neru.home.packages);

  install-flake =
    pkgs:
    let
      source = pkgs.runCommand "flake-to-install" { } ''
        mkdir $out
        cp -r --no-preserve=mode ${../..}/{flake.nix,flake.lock,justfile,ruff.toml,README.md,modules,scripts} $out
        cd $out/modules
        rm -r ${lib.escapeShellArgs catalogue.personal}
      '';
    in
    pkgs.writeShellApplication {
      name = "install-flake";
      runtimeInputs = with pkgs; [
        # keep-sorted start
        ckbcomp
        cryptsetup
        dosfstools
        e2fsprogs
        efibootmgr
        git
        gptfdisk
        kbd
        networkmanager
        nixfmt
        parted
        pciutils
        python3
        sbctl
        util-linux
        # keep-sorted end
      ];
      runtimeEnv = {
        INSTALL_SOURCE = source;
        INSTALL_CATALOGUE = ./catalogue.toml;
        INSTALL_XKB = "${pkgs.xkeyboard_config}/share/X11/xkb";
        PYTHONDONTWRITEBYTECODE = "1";
      };
      text = ''exec python3 ${../../scripts/installer}/installer.py "$@"'';
    };
in
{
  flake.nixosConfigurations.installer = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      "${inputs.nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
      (
        { pkgs, ... }:
        {
          environment.systemPackages = [ (install-flake pkgs) ];
          environment.loginShellInit = ''
            if [ "$(tty)" = /dev/tty1 ]; then
              read -r width _ < <(tr , ' ' < /sys/class/graphics/fb0/virtual_size)
              dmesg -n 1
              setfont ter-v$([ "$width" -gt 2000 ] && echo 32 || echo 24)b
              install-flake
            fi
          '';

          services.getty.autologinUser = lib.mkForce "root";
          services.qemuGuest.enable = true;

          console.packages = [ pkgs.terminus_font ];
          console.font = "ter-v24b";
          console.earlySetup = true;

          nix.settings.experimental-features = [
            "nix-command"
            "flakes"
          ];

          image.baseName = lib.mkForce "flake-installer";
          isoImage.squashfsCompression = "zstd -Xcompression-level 6";
          isoImage.storeContents = lib.unique (
            sources {
              outPath = install-flake pkgs;
              inherit inputs;
            }
            ++ slow-to-build
          );
        }
      )
    ];
  };

  perSystem =
    { pkgs, ... }:
    {
      packages.installer = config.flake.nixosConfigurations.installer.config.system.build.isoImage;

      checks.install-guide = pkgs.runCommand "install-guide-check" { } ''
        cp -r --no-preserve=mode ${../..}/{flake.nix,README.md,hosts,modules,scripts} .
        bash ${../../scripts/installer/install-guide.sh} README.md
        touch $out
      '';

      checks.installer = pkgs.runCommand "installer-check" { nativeBuildInputs = [ pkgs.python3 ]; } ''
        cp -r --no-preserve=mode ${../..} tree
        PYTHONDONTWRITEBYTECODE=1 python3 ${../../scripts/installer}/check.py tree
        touch $out
      '';
    };
}
