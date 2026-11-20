{ ... }:
{
  flake.modules.homeManager.mpv =
    { pkgs, ... }:
    {
      programs.mpv = {
        enable = true;

        scripts = with pkgs.mpvScripts; [
          # keep-sorted start
          sponsorblock-minimal
          thumbfast
          uosc
          # keep-sorted end
        ];

        config = {
          autofit-larger = "90%x90%";
          border = "no";
          hwdec = "vaapi";
          include = "~~/font.conf";
          keep-open = "yes";
          osc = "no";
          osd-bar = "no";
          stream-lavf-o = "request_size=10485760,multiple_requests=1";
          volume = 50;
          volume-max = 150;
          vulkan-device = "Intel(R) Iris(R) Xe Graphics (ADL GT2)";
          wayland-internal-vsync = "yes";
          ytdl-format = "bestvideo[height<=?1080]+bestaudio/best";
        };
      };

      theme-engine.apps.mpv-font = {
        target = "~/.config/mpv/font.conf";
        template = ''
          osd-font={{mono}}
        '';
      };

      theme-engine.apps.mpv = {
        target = "~/.config/mpv/script-opts/uosc.conf";
        template = builtins.readFile ./uosc.conf.tmpl;
      };
    };
}
