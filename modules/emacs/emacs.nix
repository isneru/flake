{ ... }:
{
  flake.modules.homeManager.emacs =
    { pkgs, utils, ... }:
    let
      flake = dirOf utils.dotfiles;

      grammars = pkgs.emacsPackages.treesit-grammars.with-grammars (
        g: with g; [
          # keep-sorted start
          tree-sitter-astro
          tree-sitter-bash
          tree-sitter-c
          tree-sitter-cmake
          tree-sitter-cpp
          tree-sitter-css
          tree-sitter-dockerfile
          tree-sitter-go
          tree-sitter-gomod
          tree-sitter-gowork
          tree-sitter-html
          tree-sitter-java
          tree-sitter-javascript
          tree-sitter-jsdoc
          tree-sitter-json
          tree-sitter-just
          tree-sitter-lua
          tree-sitter-markdown
          tree-sitter-markdown-inline
          tree-sitter-nix
          tree-sitter-prisma
          tree-sitter-python
          tree-sitter-rust
          tree-sitter-toml
          tree-sitter-tsx
          tree-sitter-typescript
          tree-sitter-typst
          tree-sitter-yaml
          # keep-sorted end
        ]
      );

      tools = pkgs.buildEnv {
        name = "emacs-tools";
        paths = with pkgs; [
          # keep-sorted start
          astro-language-server
          bash-language-server
          cargo
          clang-tools
          fd
          go
          gopls
          jdt-language-server
          lua-language-server
          marksman
          nixd
          nixfmt
          prettier
          prisma-language-server
          pyright
          rassumfrassum
          ripgrep
          ruff
          rust-analyzer
          rustc
          rustfmt
          shfmt
          stylua
          svelte-language-server
          tailwindcss-language-server
          taplo
          texlab
          tinymist
          typstyle
          vscode-langservers-extracted
          vtsls
          vue-language-server
          yaml-language-server
          # keep-sorted end
        ];
      };

      flakeExpr = "(builtins.getFlake \\\"${flake}\\\")";
    in
    {
      programs.emacs = {
        enable = true;
        package = pkgs.emacs-pgtk;
        extraPackages =
          epkgs: with epkgs; [
            # keep-sorted start
            apheleia
            astro-ts-mode
            auctex
            avy
            blamer
            cape
            colorful-mode
            consult
            corfu
            diff-hl
            dirvish
            dtrt-indent
            eat
            eldoc-box
            embark
            embark-consult
            envrc
            just-ts-mode
            magit
            marginalia
            markdown-mode
            move-text
            multiple-cursors
            nerd-icons
            nerd-icons-completion
            nerd-icons-dired
            nix-ts-mode
            orderless
            prisma-ts-mode
            qml-mode
            rainbow-delimiters
            svelte-mode
            typst-preview
            typst-ts-mode
            undo-fu-session
            vertico
            web-mode
            wgrep
            # keep-sorted end
          ];
      };

      xdg.configFile."emacs".source = utils.create_symlink "${utils.dotfiles}/emacs/config";

      xdg.configFile."emacs-nix.el".text = ''
        ;;; -*- lexical-binding: t -*-
        (setq neru-nix-grammars "${grammars}/lib")
        (setq neru-nix-tools "${tools}/bin")
        (setq neru-nix-vue-plugin "${pkgs.vue-language-server}/lib/language-tools/packages/language-server")
        (setq neru-nix-tsdk "${pkgs.typescript_5}/lib/node_modules/typescript/lib")
        (setq neru-nix-nixd
              '(:nixpkgs (:expr "${flakeExpr}.inputs.nixpkgs.legacyPackages.${pkgs.stdenv.hostPlatform.system}")
                :formatting (:command ["nixfmt"])
                :options (:nixos (:expr "${flakeExpr}.nixosConfigurations.victus.options")
                          :home-manager (:expr "${flakeExpr}.nixosConfigurations.victus.options.home-manager.users.type.getSubOptions [ ]"))))
      '';

      xdg.desktopEntries.emacsclient = {
        name = "Emacs (Client)";
        exec = "emacsclient --alternate-editor= --create-frame %F";
        icon = "emacs";
        terminal = false;
        noDisplay = true;
      };

      theme-engine.apps.emacs = {
        target = "~/.local/share/theme-engine/emacs.el";
        template = builtins.readFile ./theme.el.tmpl;
      };
    };
}
