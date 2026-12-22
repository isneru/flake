{ ... }:
{
  flake.previews.btop.aspects = [ "cli" ];
  flake.previews.btop.build =
    {
      pkgs,
      hm,
      mkApp,
      ...
    }:
    mkApp {
      name = "btop";
      text = ''
        exec ${pkgs.btop}/bin/btop \
          --config ${hm.xdg.configFile."btop/btop.conf".source} \
          "$@"
      '';
    };

  flake.previews.shell.aspects = [
    "cli"
    "starship"
  ];
  flake.previews.shell.build =
    {
      pkgs,
      hm,
      mkApp,
      ...
    }:
    let
      zdotdir = pkgs.runCommand "preview-zdotdir" { } ''
        mkdir -p $out
        cp ${hm.home.file."./.zshrc".source} $out/.zshrc
        cp ${hm.home.file."./.zshenv".source} $out/.zshenv
      '';
    in
    mkApp {
      name = "shell";
      runtimeInputs = with pkgs; [
        # keep-sorted start
        bat
        bat-extras.batman
        eza
        fzf
        lazygit
        starship
        zoxide
        # keep-sorted end
      ];
      text = ''
        export ZDOTDIR=${zdotdir}
        export BAT_CONFIG_PATH=${hm.xdg.configFile."bat/config".source}
        export BAT_THEME=ansi
        export STARSHIP_CONFIG=${hm.home.file."${hm.xdg.configHome}/starship.toml".source}
        exec ${pkgs.zsh}/bin/zsh "$@"
      '';
    };

  flake.modules.nixos.cli = {
    programs.zsh.enable = true;

    environment.localBinInPath = true;
  };

  flake.modules.homeManager.cli =
    {
      pkgs,
      lib,
      ...
    }:
    let
      ezaLucide = lib.getExe (
        pkgs.writeShellApplication {
          name = "eza-lucide";
          runtimeInputs = with pkgs; [
            eza
            ncurses
            perl
          ];
          text = builtins.readFile ../../scripts/cli/eza-lucide.sh;
        }
      );
    in
    {
      theme-engine.apps.bat = {
        target = "~/.config/bat/themes/system.tmTheme";
        template = builtins.readFile ./bat.tmTheme.tmpl;
        reload = [
          (lib.getExe pkgs.bat)
          "cache"
          "--build"
        ];
      };

      programs.bat = {
        enable = true;
        config.theme = "system";
        extraPackages = with pkgs.bat-extras; [
          # keep-sorted start
          batdiff
          batgrep
          batman
          batpipe
          batwatch
          prettybat
          # keep-sorted end
        ];
      };

      programs.btop = {
        enable = true;
        settings = {
          color_theme = "TTY";
          theme_background = false;
          rounded_corners = false;
          terminal_sync = true;
          graph_symbol = "braille";
          presets = "cpu:1:default,proc:0:default cpu:0:default,mem:0:default,net:0:default cpu:0:block,net:0:tty";
          save_config_on_exit = false;
          update_ms = 2000;
          net_auto = true;
          net_sync = true;
          show_battery = true;
          show_battery_watts = true;
          show_cpu_watts = true;
          show_coretemp = true;
          proc_colors = true;
          proc_gradient = true;
          mem_graphs = true;
          show_disks = true;
          show_io_stat = true;
        };
      };

      programs.zsh = {
        enable = true;
        enableCompletion = false;
        autosuggestion.enable = true;
        syntaxHighlighting.enable = true;
        shellAliases = {
          # keep-sorted start
          ".." = "cd ..";
          ":Q" = "exit";
          ":q" = "exit";
          cat = "bat -p";
          cdt = ''cd "$(git rev-parse --show-toplevel)"'';
          la = "${ezaLucide} -la --group-directories-first --git";
          lg = "lazygit";
          ll = "${ezaLucide} -l --group-directories-first --git";
          ls = "${ezaLucide} --group-directories-first";
          man = "batman";
          pdf = "zathura";
          # keep-sorted end
        };
        initContent = ''
          if [[ -n $SSH_CONNECTION && -z $WAYLAND_DISPLAY ]]; then
            for line in ''${(f)"$(systemctl --user show-environment 2>/dev/null)"}; do
              [[ $line == (WAYLAND_DISPLAY|HYPRLAND_INSTANCE_SIGNATURE|DISPLAY)=* ]] && export "$line"
            done
          fi

          autoload -Uz compinit
          if [[ -n ~/.zcompdump(#qN.mh+24) ]]; then compinit; else compinit -C; fi

          bindkey -e

          echo -ne "\e[5 q"
          preexec() { echo -ne "\e[5 q"; }

          bindkey "^[[A" up-line-or-search
          bindkey "^[[B" down-line-or-search

          df()    { command df    "$@" | bat -p -l conf; }
          free()  { command free  "$@" | bat -p -l conf; }
          ip()    { command ip    "$@" | bat -p -l conf; }
          lsblk() { command lsblk "$@" | bat -p -l conf; }
          lsmod() { command lsmod "$@" | bat -p -l conf; }
          lscpu() { command lscpu "$@" | bat -p -l cpuinfo; }
          mount() { command mount "$@" | bat -p -l conf; }
          ps()    { command ps    "$@" | bat -p -l conf; }

          v() {
            if (( $# == 0 )); then cdi && nvim .
            elif [[ -f $1 ]]; then nvim "$@"
            else cd "$@" && nvim .
            fi
          }

          _title_set() {
            [[ -n $TMUX || $TERM == (dumb|linux|screen*) ]] && return
            print -rn -- $'\e]2;'"''${1//[[:cntrl:]]/}"$'\a'
          }
          _title_folder() { _title_set "''${(%):-%1~}"; }
          _title_command() {
            local -a words=(''${(z)1})
            while [[ $words[1] =~ '^[A-Za-z_][A-Za-z0-9_]*=' ]]; do shift words; done
            local title=''${(Q)words[1]:t}
            [[ -n $words[2] && $words[2] != [-\;\|\&\<\>\(]* ]] && title+=" ''${(Q)words[2]:t}"
            _title_set "$title"
          }
          precmd_functions+=(_title_folder)
          preexec_functions+=(_title_command)
        '';
      };

      programs.direnv = {
        enable = true;
        nix-direnv.enable = true;
      };

      programs.zoxide = {
        enable = true;
        enableZshIntegration = true;
        options = [
          "--cmd"
          "cd"
        ];
      };
    };
}
