{
  flake.modules.homeManager.rebuild =
    { pkgs, ... }:
    {
      system-manager.commands.rebuild = {
        package = pkgs.writeShellApplication {
          name = "rebuild";
          runtimeInputs = [ pkgs.python3 ];
          text = ''exec python3 ${../../scripts/rebuild/rebuild.py} "$@"'';
        };
        desc = "switch the system to the flake, with progress in the palette";
      };
    };
}
