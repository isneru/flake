{ ... }:
{
  flake.modules.homeManager.claude =
    {
      config,
      lib,
      pkgs,
      utils,
      ...
    }:
    {
      home.file.".claude/skills/mascot" = lib.mkIf (config.systemd.user.services ? quickshell) {
        source = utils.create_symlink "${utils.dotfiles}/claude/mascot";
      };
      home.file.".claude/skills/inline-images".source =
        utils.create_symlink "${utils.dotfiles}/claude/inline-images";
      home.file.".claude/skills/readable".source =
        utils.create_symlink "${utils.dotfiles}/claude/readable";
      home.file.".claude/skills/usage-line".source =
        utils.create_symlink "${utils.dotfiles}/claude/usage-line";

      system-manager.commands.render = {
        package = pkgs.writeShellApplication {
          name = "readable-render";
          runtimeInputs = with pkgs; [
            imagemagick
            mermaid-cli
            plantuml
            (texliveBasic.withPackages (
              ps: with ps; [
                cancel
                jknapltx
                mathtools
                rsfs
                stmaryrd
                xcolor
              ]
            ))
            typst
          ];
          text = builtins.readFile ../../scripts/claude/render.sh;
        };
        desc = "render a diagram or formula to PNG (Claude's readable mod)";
      };

      theme-engine.apps.claude-theme = {
        template = builtins.readFile ./theme.json.tmpl;
        target = "~/.claude/themes/system.json";
        reload = [
          (lib.getExe (
            pkgs.writeShellApplication {
              name = "claude-theme";
              runtimeInputs = [ pkgs.jq ];
              text = builtins.readFile ../../scripts/claude/theme.sh;
            }
          ))
        ];
      };

      system-manager.commands.image-preview = {
        package = pkgs.writeShellApplication {
          name = "image-preview";
          runtimeInputs = [ pkgs.imagemagick ];
          text = builtins.readFile ../../scripts/claude/image-preview.sh;
        };
        desc = "convert a local image file to a PNG preview (Claude's inline-images mod)";
      };
    };
}
