{ config, lib, ... }:
let
  inherit (config.boot.kernelPackages) kernel;
  moduleDir = "lib/modules/${kernel.modDirVersion}";
  makeFlags = lib.escapeShellArgs config.boot.kernelPackages.kernelModuleMakeFlags;
in
{
  boot.extraModulePackages = [
    (kernel.stdenv.mkDerivation {
      pname = "hp-wmi-8a26";
      inherit (kernel) version src;
      nativeBuildInputs = kernel.moduleBuildDependencies;

      postPatch = ''
        substituteInPlace drivers/platform/x86/hp/hp-wmi.c \
          --replace-fail '"8A25"' '"8A25", "8A26"'
        echo 'obj-m += hp-wmi.o' > drivers/platform/x86/hp/Kbuild
      '';

      buildPhase = ''
        make -C ${kernel.dev}/${moduleDir}/build M=$PWD/drivers/platform/x86/hp ${makeFlags} modules
      '';

      installPhase = ''
        make -C ${kernel.dev}/${moduleDir}/build M=$PWD/drivers/platform/x86/hp ${makeFlags} \
          INSTALL_MOD_PATH=$out INSTALL_MOD_DIR=updates DEPMOD=true modules_install
        mkdir -p $out/etc/depmod.d
        echo 'override hp_wmi * updates' > $out/etc/depmod.d/hp-wmi.conf
      '';
    })
  ];
}
