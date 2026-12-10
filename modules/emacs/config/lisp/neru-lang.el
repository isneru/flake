;;; -*- lexical-binding: t -*-

(require 'treesit)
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
                  ("Dockerfile\\'" . dockerfile-ts-mode)
                 ("\\(?:\\`\\|/\\)[Jj]ustfile\\'" . just-ts-mode)
                 ("\\.just\\'" . just-ts-mode)
                 ("\\.qml\\'" . qml-mode)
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
      eglot-code-action-indications nil
      eldoc-echo-area-use-multiline-p nil
      eldoc-box-max-pixel-width 640
      flymake-fringe-indicator-position nil
      flymake-margin-indicator-position nil)

(define-derived-mode neru-vue-mode web-mode "Vue")
(add-to-list 'auto-mode-alist '("\\.vue\\'" . neru-vue-mode))

(defvar neru-rass-preset (expand-file-name "../rass/neru.py" (file-name-directory load-file-name)))

(defun neru-rass (&rest servers)
  (append (list "rass" "--log-level" "warn" neru-rass-preset)
          (mapcan (lambda (server) (cons "--" (copy-sequence server))) servers)))

(defvar neru-tailwind '("tailwindcss-language-server" "--stdio"))
(defvar neru-tsdk-options `(:initializationOptions (:typescript (:tsdk ,(bound-and-true-p neru-nix-tsdk)))))

(dolist (server
         `((nix-ts-mode . ("nixd"))
           ((python-ts-mode python-mode) . ,(neru-rass '("pyright-langserver" "--stdio") '("ruff" "server")))
           ((js-ts-mode typescript-ts-mode tsx-ts-mode) . ,(neru-rass '("vtsls" "--stdio") neru-tailwind))
           ((html-ts-mode mhtml-ts-mode html-mode mhtml-mode) . ,(neru-rass '("vscode-html-language-server" "--stdio") neru-tailwind))
           ((css-ts-mode css-mode) . ,(neru-rass '("vscode-css-language-server" "--stdio") neru-tailwind))
           (astro-ts-mode . ,(append (neru-rass '("astro-ls" "--stdio") neru-tailwind) neru-tsdk-options))
           (svelte-mode . ,(neru-rass '("svelteserver" "--stdio") neru-tailwind))
           (((neru-vue-mode :language-id "vue")) . ,(append (neru-rass '("vue-language-server" "--stdio") '("vtsls" "--stdio") neru-tailwind)
                                                     neru-tsdk-options))
           (prisma-ts-mode . ("prisma-language-server" "--stdio"))
           (typst-ts-mode . ("tinymist"))
           ((LaTeX-mode latex-mode) . ("texlab"))
           ((markdown-mode gfm-mode) . ,(neru-rass '("marksman" "server") neru-tailwind))))
  (add-to-list 'eglot-server-programs server))

(setq-default eglot-workspace-configuration
              `(:nixd ,(bound-and-true-p neru-nix-nixd)
                :vtsls (:tsserver (:globalPlugins
                                   [(:name "@vue/typescript-plugin"
                                     :location ,(bound-and-true-p neru-nix-vue-plugin)
                                     :languages ["vue"]
                                     :configNamespace "typescript"
                                     :enableForWorkspaceTypeScriptVersions t)]))))

(dolist (hook '(python-ts-mode-hook c-ts-mode-hook c++-ts-mode-hook go-ts-mode-hook rust-ts-mode-hook
                lua-ts-mode-hook nix-ts-mode-hook java-ts-mode-hook css-ts-mode-hook html-ts-mode-hook mhtml-ts-mode-hook
                js-ts-mode-hook typescript-ts-mode-hook tsx-ts-mode-hook json-ts-mode-hook bash-ts-mode-hook
                yaml-ts-mode-hook toml-ts-mode-hook gfm-mode-hook markdown-mode-hook LaTeX-mode-hook
                typst-ts-mode-hook astro-ts-mode-hook svelte-mode-hook prisma-ts-mode-hook neru-vue-mode-hook))
  (add-hook hook #'eglot-ensure))

(defun neru-tag-rules (language queries)
  (setq-local treesit-font-lock-settings
              (append treesit-font-lock-settings
                      (treesit-font-lock-rules :language language :override t :feature 'definition queries)))
  (treesit-font-lock-recompute-features))

(defun neru-html-tags ()
  (neru-tag-rules 'html '((tag_name) @neru-tag-face
                          (attribute_name) @neru-attribute-face
                          ["<" ">" "</" "/>"] @neru-tag-delimiter-face)))

(add-hook 'html-ts-mode-hook #'neru-html-tags)
(add-hook 'mhtml-ts-mode-hook #'neru-html-tags)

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
