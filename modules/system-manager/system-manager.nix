{
  flake.modules.homeManager.system-manager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      user = config.home.username;

      table =
        name: value:
        "declare -A ${name}=(\n"
        + lib.concatStrings (
          lib.mapAttrsToList (
            key: command: "  [${lib.escapeShellArg key}]=${lib.escapeShellArg (value command)}\n"
          ) config.system-manager.commands
        )
        + ")\n";

      system-manager = pkgs.writeShellApplication {
        name = "system-manager";
        runtimeInputs = [ pkgs.coreutils ];
        text =
          table "commands" (command: lib.getExe command.package)
          + table "descs" (command: command.desc)
          + builtins.readFile ../../scripts/system-manager/system-manager.sh;
      };
    in
    {
      options.system-manager.commands = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              package = lib.mkOption {
                type = lib.types.package;
                description = "Package whose main program this subcommand runs.";
              };
              desc = lib.mkOption {
                type = lib.types.str;
                description = "One line shown by `system-manager help` and the zsh completion.";
              };
            };
          }
        );
        default = { };
        description = "Subcommands of `system-manager` (also on PATH as the username), keyed by one word or `group word`.";
      };

      config.home.packages = [
        (pkgs.symlinkJoin {
          name = "system-manager";
          paths = [
            system-manager
            (pkgs.writeTextDir "share/zsh/site-functions/_system-manager" (
              "#compdef system-manager ${user}\n" + builtins.readFile ../../scripts/system-manager/_system-manager
            ))
          ];
          postBuild = "ln -s system-manager $out/bin/${lib.escapeShellArg user}";
        })
      ];
    };
}
