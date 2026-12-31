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
      home.file.".claude/skills/explain".source = utils.create_symlink "${utils.dotfiles}/claude/explain";
      home.file.".claude/skills/readable".source =
        utils.create_symlink "${utils.dotfiles}/claude/readable";
      home.file.".claude/skills/usage-line".source =
        utils.create_symlink "${utils.dotfiles}/claude/usage-line";

      system-manager.commands.render = {
        package = pkgs.writeShellApplication {
          name = "readable-render";
          runtimeInputs = with pkgs; [
            imagemagick
            jq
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
          runtimeEnv.SKETCH = ../../scripts/claude/sketch.typ;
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
    };
}
