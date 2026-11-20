{ ... }:
{
  flake.modules.nixos.mouse =
    { pkgs, ... }:
    {
      services.udev.packages = [
        (pkgs.writeTextDir "lib/udev/rules.d/70-steelseries-mouse.rules" ''
          SUBSYSTEM=="hidraw", ATTRS{idVendor}=="1038", ATTRS{idProduct}=="1872", TAG+="uaccess"
        '')
      ];
    };

  flake.modules.homeManager.mouse =
    { pkgs, ... }:
    let
      battery = pkgs.writeShellApplication {
        name = "mouse-battery";
        runtimeInputs = [ pkgs.python3 ];
        text = ''exec python3 ${../../scripts/mouse/mouse-battery.py} "$@"'';
      };
      wait = pkgs.writeShellApplication {
        name = "mouse-wait";
        runtimeInputs = [ pkgs.python3 ];
        text = "exec python3 ${../../scripts/mouse/mouse-battery.py} wait";
      };
    in
    {
      system-manager.commands."mouse battery" = {
        package = battery;
        desc = "SteelSeries mouse battery: level and charging, or - when off";
      };
      system-manager.commands."mouse wait" = {
        package = wait;
        desc = "Block until the SteelSeries mouse moves or clicks, without querying it";
      };
    };
}
