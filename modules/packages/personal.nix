{ ... }:
{
  flake.modules.nixos.packages =
    { pkgs, ... }:
    {
      users.users.neru.extraGroups = [
        # keep-sorted start
        "dialout"
        "wireshark"
        # keep-sorted end
      ];

      programs.wireshark = {
        enable = true;
        package = pkgs.wireshark;
      };
    };

  flake.modules.homeManager.packages =
    { pkgs, ... }:
    let
      monitor =
        name:
        pkgs.writeShellApplication {
          inherit name;
          runtimeInputs = with pkgs; [
            # keep-sorted start
            iproute2
            iw
            # keep-sorted end
          ];
          text = builtins.readFile ../../scripts/packages/${name}.sh;
        };
      postman = pkgs.symlinkJoin {
        name = "postman";
        paths = [ pkgs.postman ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/postman \
            --run 'export XDG_CONFIG_HOME="''${XDG_CONFIG_HOME:-$HOME/.config}"' \
            --run 'export XDG_CACHE_HOME="''${XDG_CACHE_HOME:-$HOME/.cache}"' \
            --run 'export XDG_DATA_HOME="''${XDG_DATA_HOME:-$HOME/.local/share}"' \
            --run 'export HOME="$XDG_DATA_HOME/postman"' \
            --run 'mkdir -p "$HOME"'
        '';
      };
    in
    {
      home.packages = [
        (monitor "start-monitor")
        (monitor "stop-monitor")
        postman
      ]
      ++ (with pkgs; [
        # keep-sorted start
        ani-cli
        ani-skip
        arduino-ide
        eduvpn-client
        gradle
        maven
        nmap
        processing
        stremio-linux-shell
        wavemon
        # keep-sorted end
      ]);
    };
}
