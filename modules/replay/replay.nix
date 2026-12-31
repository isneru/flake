{ ... }:
{
  flake.modules.nixos.replay = {
    programs.gpu-screen-recorder.enable = true;
  };

  flake.modules.homeManager.replay =
    { config, pkgs, ... }:
    let
      dir = "${config.xdg.userDirs.videos}/clips";
      buffer = pkgs.writeShellApplication {
        name = "replay-buffer";
        runtimeInputs = [ pkgs.gpu-screen-recorder ];
        text = ''
          mkdir -p ${dir}
          exec gpu-screen-recorder -w screen -f 60 -c mp4 -r 120 -q ultra -tune quality -v no \
            -a "default_output|default_input" \
            -ipc "$XDG_RUNTIME_DIR/replay.sock" -o ${dir}
        '';
      };
      clip = pkgs.writeShellApplication {
        name = "clip";
        runtimeInputs = with pkgs; [
          # keep-sorted start
          coreutils
          gpu-screen-recorder
          # keep-sorted end
        ];
        text = builtins.readFile ../../scripts/replay/clip.sh;
      };
    in
    {
      system-manager.commands.clip = {
        package = clip;
        desc = "save the last N seconds of the screen (default 30, up to 120)";
      };

      services.hypridle.settings.listener = [
        {
          timeout = 300;
          ignore_inhibit = true;
          on-timeout = "systemctl --user stop replay";
          on-resume = "systemctl --user start replay";
        }
      ];

      systemd.user.services.replay = {
        Unit = {
          Description = "Rolling two-minute screen buffer for clips";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = "${buffer}/bin/replay-buffer";
          Environment = "__EGL_VENDOR_LIBRARY_FILENAMES=/run/opengl-driver/share/glvnd/egl_vendor.d/50_mesa.json";
          Restart = "on-failure";
          RestartSec = 5;
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
    };
}
