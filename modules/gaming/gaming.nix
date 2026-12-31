{ ... }:
{
  flake.modules.nixos.gaming =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      services.xserver.videoDrivers = [ "nvidia" ];

      hardware.nvidia = {
        package = config.boot.kernelPackages.nvidiaPackages.stable;
        open = true;
        modesetting.enable = true;
        powerManagement.enable = true;
        powerManagement.finegrained = true;
        dynamicBoost.enable = true;

        prime = {
          offload.enable = true;
          offload.enableOffloadCmd = true;
        };
      };

      hardware.graphics.enable32Bit = true;

      programs.steam = {
        enable = true;
        package = pkgs.steam.override {
          extraArgs = ''$([[ "$*" == *steam://run* ]] && echo -silent)'';
        };
        gamescopeSession.enable = true;
        remotePlay.openFirewall = true;
        extraCompatPackages = [ pkgs.proton-ge-bin ];
        extraPackages = [ pkgs.libGLU ];
      };

      programs.gamescope = {
        enable = true;
        capSysNice = false;
      };

      users.users.neru.extraGroups = [ "gamemode" ];

      programs.gamemode =
        let
          hook = lib.getExe (
            pkgs.writeShellApplication {
              name = "gamehook";
              runtimeInputs = [
                pkgs.coreutils
                pkgs.power-profiles-daemon
                pkgs.systemd
              ];
              text = builtins.readFile ../../scripts/gaming/gamehook.sh;
            }
          );
        in
        {
          enable = true;
          settings.custom = {
            start = [ "${hook} start" ];
            end = [ "${hook} end" ];
          };
        };

      services.udev.extraRules = ''
        ACTION=="add", SUBSYSTEM=="hwmon", ATTR{name}=="hp", RUN+="${pkgs.coreutils}/bin/chgrp users /sys%p/pwm1_enable", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys%p/pwm1_enable"
      '';

      systemd.user.services.gamefan = {
        description = "Full fan speed while a game runs hot";
        serviceConfig.ExecStart = lib.getExe (
          pkgs.writeShellApplication {
            name = "gamefan";
            runtimeInputs = [ pkgs.coreutils ];
            text = builtins.readFile ../../scripts/gaming/gamefan.sh;
          }
        );
      };

      services.ananicy = {
        enable = true;
        package = pkgs.ananicy-cpp;
        rulesProvider = pkgs.ananicy-rules-cachyos;
      };

      boot.kernelParams = [ "split_lock_detect=off" ];
    };

  flake.modules.homeManager.gaming =
    { pkgs, ... }:
    {
      home.packages = [
        (pkgs.writeShellApplication {
          name = "gamerun";
          runtimeInputs = with pkgs; [ gamemode ];
          text = builtins.readFile ../../scripts/gaming/gamerun.sh;
        })
      ]
      ++ (with pkgs; [
        # keep-sorted start
        mangohud
        mesa-demos
        prismlauncher
        protonplus
        protontricks
        vulkan-tools
        # keep-sorted end
      ]);
    };
}
