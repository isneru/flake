;;; -*- lexical-binding: t -*-

(require 'treesit)
(when (bound-and-true-p neru-nix-grammars)
  (add-to-list 'treesit-extra-load-path neru-nix-grammars))
(setopt treesit-enabled-modes t
        treesit-font-lock-level 4)

(dolist (entry '(("\\.nix\\'" . nix-ts-mode)
                 ("\\.typ\\'" . typst-ts-mode)
                 ("\\.lua\\'" . lua-ts-mode)
                 ("\\.ya?ml\\'" . yaml-ts-mode)
                 ("\\.toml\\'" . toml-ts-mode)
                 ("\\.rs\\'" . rust-ts-mode)
                 ("\\.go\\'" . go-ts-mode)
                 ("/go\\.mod\\'" . go-mod-ts-mode)
                 ("\\.tsx\\'" . tsx-ts-mode)
                 ("\\.ts\\'" . typescript-ts-mode)
                 ("\\.vue\\'" . web-mode)
                 ("Dockerfile\\'" . dockerfile-ts-mode)
                 ("\\.md\\'" . gfm-mode)))
  (add-to-list 'auto-mode-alist entry))

(setq markdown-fontify-code-blocks-natively t
      web-mode-markup-indent-offset 2
      web-mode-css-indent-offset 2
      web-mode-code-indent-offset 2
      TeX-PDF-mode t
      TeX-view-program-selection '((output-pdf "Zathura")))

(require 'eglot)
(setq eglot-autoshutdown t
      eglot-sync-connect nil
      eglot-extend-to-xref t
      eglot-events-buffer-config '(:size 0 :format full)
      eglot-ignored-server-capabilities '(:documentOnTypeFormattingProvider :semanticTokensProvider)
      eldoc-echo-area-use-multiline-p nil
      eldoc-box-max-pixel-width 640
      flymake-fringe-indicator-position nil
      flymake-margin-indicator-position nil)

(dolist (server
         `((nix-ts-mode . ("nixd"))
           ((python-ts-mode python-mode) . ("pyright-langserver" "--stdio"))
           ((js-ts-mode typescript-ts-mode tsx-ts-mode) . ("vtsls" "--stdio"))
           ((html-ts-mode html-mode mhtml-mode) . ("vscode-html-language-server" "--stdio"))
           (astro-ts-mode . ("astro-ls" "--stdio" :initializationOptions
                             (:typescript (:tsdk ,(bound-and-true-p neru-nix-tsdk)))))
           (svelte-mode . ("svelteserver" "--stdio"))
           (prisma-ts-mode . ("prisma-language-server" "--stdio"))
           (typst-ts-mode . ("tinymist"))
           ((LaTeX-mode latex-mode) . ("texlab"))
           ((markdown-mode gfm-mode) . ("marksman" "server"))))
  (add-to-list 'eglot-server-programs server))

(setq-default eglot-workspace-configuration
              `(:nixd ,(bound-and-true-p neru-nix-nixd)))

(dolist (hook '(python-ts-mode-hook c-ts-mode-hook c++-ts-mode-hook go-ts-mode-hook rust-ts-mode-hook
                lua-ts-mode-hook nix-ts-mode-hook java-ts-mode-hook css-ts-mode-hook html-ts-mode-hook
                js-ts-mode-hook typescript-ts-mode-hook tsx-ts-mode-hook json-ts-mode-hook bash-ts-mode-hook
                yaml-ts-mode-hook toml-ts-mode-hook gfm-mode-hook markdown-mode-hook LaTeX-mode-hook
                typst-ts-mode-hook astro-ts-mode-hook svelte-mode-hook prisma-ts-mode-hook))
  (add-hook hook #'eglot-ensure))

(with-eval-after-load 'flymake
  (keymap-set flymake-mode-map "M-n" #'flymake-goto-next-error)
  (keymap-set flymake-mode-map "M-p" #'flymake-goto-prev-error))

(require 'apheleia)
(dolist (entry '((python-ts-mode . ruff) (python-mode . ruff)
                 (markdown-mode . prettier-markdown) (gfm-mode . prettier-markdown)
                 (astro-ts-mode . prettier) (json-ts-mode . prettier-json)))
  (setf (alist-get (car entry) apheleia-mode-alist) (cdr entry)))
(dolist (mode '(java-mode java-ts-mode latex-mode LaTeX-mode TeX-mode TeX-latex-mode
                dockerfile-mode dockerfile-ts-mode sql-mode))
  (setf (alist-get mode apheleia-mode-alist nil t) nil))
(apheleia-global-mode 1)

(defun neru-format-fallback ()
  (when (and (not (ignore-errors (apheleia--get-formatters)))
             (fboundp 'eglot-managed-p) (eglot-managed-p)
             (eglot-server-capable :documentFormattingProvider))
    (eglot-format-buffer)))
(add-hook 'before-save-hook #'neru-format-fallback)

(provide 'neru-lang)
