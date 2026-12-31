{ ... }:
{
  flake.modules.nixos.bluetooth = {
    hardware.bluetooth = {
      enable = true;
      powerOnBoot = true;
    };
  };

  flake.modules.homeManager.bluetooth =
    {
      pkgs,
      inputs,
      ...
    }:
    let
      python = pkgs.python3.withPackages (
        p: with p; [
          dbus-python
          pygobject3
        ]
      );
      agent = pkgs.writeShellApplication {
        name = "bare-bt-agent";
        runtimeInputs = [
          # keep-sorted start
          inputs.quickshell.packages.${pkgs.stdenv.hostPlatform.system}.default
          python
          # keep-sorted end
        ];
        text = ''exec python3 ${../../scripts/bluetooth/bt_agent.py} "$@"'';
      };
      ear = pkgs.writeShellApplication {
        name = "nothing-ear";
        runtimeInputs = [ pkgs.python3 ];
        text = ''exec python3 ${../../scripts/bluetooth/ear.py} "$@"'';
      };
    in
    {
      system-manager.commands.ear = {
        package = ear;
        desc = "Nothing earbuds battery and noise control";
      };

      systemd.user.services.bare-bt-agent = {
        Unit = {
          Description = "BlueZ pairing agent rendered by the bare shell";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = "${agent}/bin/bare-bt-agent";
          Restart = "on-failure";
          RestartSec = 3;
          RestartSteps = 5;
          RestartMaxDelaySec = 300;
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
    };
}
