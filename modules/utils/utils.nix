{ ... }:
{
  flake.modules.homeManager.utils =
    { config, pkgs, ... }:
    {
      _module.args.utils = {
        dotfiles = "${config.home.homeDirectory}/flake/modules";

        create_symlink = config.lib.file.mkOutOfStoreSymlink;

        appIcon =
          name: template:
          pkgs.runCommand "${name}-icon" { } ''
            install -Dm644 ${
              pkgs.writeText "${name}.svg" (
                builtins.replaceStrings
                  [
                    "{{fg}}"
                    "{{accent}}"
                    "{{bgDim}}"
                  ]
                  [
                    "#cdd6f4"
                    "#cba6f7"
                    "#181825"
                  ]
                  (builtins.readFile template)
              )
            } $out/share/icons/hicolor/scalable/apps/${name}.svg
          '';
      };
    };
}
