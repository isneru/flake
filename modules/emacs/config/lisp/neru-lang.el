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
      nxml-slash-auto-complete-flag t
      web-mode-auto-close-style 2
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
      flymake-margin-indicator-position nil
      flymake-autoresize-margins nil)

(define-derived-mode neru-vue-mode web-mode "Vue")
(add-to-list 'auto-mode-alist '("\\.vue\\'" . neru-vue-mode))

(defvar neru-rass-preset (expand-file-name "../rass/neru.py" (file-name-directory load-file-name)))

(defun neru-rass (&rest servers)
  (append (list "rass" "--log-level" "warn" neru-rass-preset)
          (mapcan (lambda (server) (cons "--" (copy-sequence server))) servers)))

(defvar neru-tailwind '("tailwindcss-language-server" "--stdio"))
(defvar neru-emmet '("emmet-language-server" "--stdio"))
(defvar neru-tsdk-options `(:initializationOptions (:typescript (:tsdk ,(bound-and-true-p neru-nix-tsdk)))))

(defun neru-java-server (_interactive project)
  (let ((source (if (file-directory-p (expand-file-name "src" (project-root project))) "src" "")))
    `("jdtls" :initializationOptions (:settings (:java (:project (:sourcePaths [,source])))))))

(dolist (server
         `((nix-ts-mode . ,(neru-rass '("nib" "lsp") '("nixd")))
           ((python-ts-mode python-mode) . ,(neru-rass '("pyright-langserver" "--stdio") '("ruff" "server")))
           (((js-ts-mode :language-id "javascript") (typescript-ts-mode :language-id "typescript")
             (tsx-ts-mode :language-id "typescriptreact"))
            . ,(neru-rass '("vtsls" "--stdio") neru-tailwind neru-emmet))
           ((css-ts-mode css-mode) . ,(neru-rass '("vscode-css-language-server" "--stdio") neru-tailwind neru-emmet))
           ((html-ts-mode mhtml-ts-mode html-mode mhtml-mode) . ,(neru-rass '("vscode-html-language-server" "--stdio") neru-tailwind neru-emmet))
           ((nxml-mode :language-id "xml") . ,neru-emmet)
           (astro-ts-mode . ,(append (neru-rass '("astro-ls" "--stdio") neru-tailwind neru-emmet) neru-tsdk-options))
           (svelte-mode . ,(neru-rass '("svelteserver" "--stdio") neru-tailwind neru-emmet))
           (((neru-vue-mode :language-id "vue")) . ,(append (neru-rass '("vue-language-server" "--stdio") '("vtsls" "--stdio") neru-tailwind neru-emmet)
                                                     neru-tsdk-options))
           ((java-mode java-ts-mode)
            . neru-java-server)
           (prisma-ts-mode . ("prisma-language-server" "--stdio"))
           (typst-ts-mode . ("tinymist"))
           ((LaTeX-mode latex-mode) . ("texlab"))
           ((markdown-mode gfm-mode) . ,(neru-rass '("marksman" "server") neru-tailwind))))
  (add-to-list 'eglot-server-programs server))

(setq-default eglot-workspace-configuration
              `(:nib (:configurationPreference "editorFirst")
                :nixd ,(bound-and-true-p neru-nix-nixd)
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
                typst-ts-mode-hook astro-ts-mode-hook svelte-mode-hook prisma-ts-mode-hook neru-vue-mode-hook
                nxml-mode-hook))
  (add-hook hook #'eglot-ensure))

(defun neru-emmet-markup-p ()
  (let ((node (treesit-node-at (max (point-min) (1- (point))))))
    (catch 'done
      (while node
        (let ((kind (treesit-node-type node)))
          (cond ((member kind '("jsx_element" "jsx_fragment" "jsx_text")) (throw 'done t))
                ((member kind '("jsx_expression" "statement_block")) (throw 'done nil))
                ((equal kind "parenthesized_expression")
                 (throw 'done (member (treesit-node-type (treesit-node-parent node))
                                      '("return_statement" "arrow_function"))))))
        (setq node (treesit-node-parent node))))))

(defun neru-emmet-keep-p (candidate)
  (or (not (equal (plist-get (get-text-property 0 'eglot--lsp-item candidate) :detail)
                  "Emmet Abbreviation"))
      (neru-emmet-markup-p)))

(defalias 'neru-emmet-eglot-capf (cape-capf-predicate #'eglot-completion-at-point #'neru-emmet-keep-p))

(defalias 'neru-eglot-snippet-capf (cape-capf-super #'eglot-completion-at-point #'yasnippet-capf))
(defalias 'neru-tsx-snippet-capf (cape-capf-super #'neru-emmet-eglot-capf #'yasnippet-capf))

(defun neru-eglot-capf ()
  (let ((capf (if (derived-mode-p 'tsx-ts-mode) #'neru-tsx-snippet-capf #'neru-eglot-snippet-capf)))
    (if (not (bound-and-true-p eglot--managed-mode))
        (remove-hook 'completion-at-point-functions capf t)
      (neru-snippet-load)
      (yas-minor-mode 1)
      (setq-local completion-at-point-functions
                  (cl-substitute capf #'eglot-completion-at-point completion-at-point-functions)))))
(add-hook 'eglot-managed-mode-hook #'neru-eglot-capf)

(defvar neru-void-tags '("area" "base" "br" "col" "embed" "hr" "img" "input" "link" "meta" "source" "track" "wbr"))

(defun neru-tag-node-name (node)
  (let ((name (if (member (treesit-node-type node) '("start_tag" "end_tag"))
                  (treesit-search-subtree node "tag_name" nil nil 1)
                (treesit-node-child-by-field-name node "name"))))
    (and name (treesit-node-text name t))))

(defun neru-tag-name-ts ()
  (let ((open (treesit-node-parent (treesit-node-at (1- (point))))))
    (when (and open (= (treesit-node-end open) (point))
               (member (treesit-node-type open) '("start_tag" "jsx_opening_element")))
      (let* ((name (neru-tag-node-name open))
             (language (treesit-node-language open))
             (query (if (equal (treesit-node-type open) "start_tag")
                        '((start_tag (tag_name) @open) (end_tag (tag_name) @close))
                      '((jsx_opening_element name: (_) @open) (jsx_closing_element name: (_) @close))))
             (balance 0))
        (pcase-dolist (`(,kind . ,node) (treesit-query-capture language query))
          (when (equal (treesit-node-text node t) name)
            (setq balance (if (eq kind 'open) (1+ balance) (1- balance)))))
        (and name (> balance 0) name)))))

(defun neru-tag-name-text ()
  (when (looking-back "<\\([[:alpha:]_][-[:alnum:]_.:]*\\)\\(?:[^<>\"/]\\|\"[^\"]*\"\\)*>"
                      (line-beginning-position))
    (let ((name (match-string-no-properties 1)))
      (unless (looking-at-p (concat "[[:space:]]*</" (regexp-quote name) ">"))
        name))))

(defun neru-close-tag ()
  (when (eq last-command-event ?>)
    (let ((name (if (treesit-parser-list) (neru-tag-name-ts) (neru-tag-name-text))))
      (when (and name (not (member (downcase name) neru-void-tags)))
        (save-excursion (insert "</" name ">"))))))

(defun neru-close-tag-mode ()
  (add-hook 'post-self-insert-hook #'neru-close-tag 90 t))
(dolist (hook '(html-ts-mode-hook mhtml-ts-mode-hook html-mode-hook tsx-ts-mode-hook js-ts-mode-hook
                astro-ts-mode-hook svelte-mode-hook nxml-mode-hook))
  (add-hook hook #'neru-close-tag-mode))

(defvar neru-refactor-until 0)

(defun neru-arm-refactor ()
  (setq neru-refactor-until (+ (float-time) 5)))

(defun neru-edited-paths (wedit)
  (delete-dups
   (append
    (cl-loop for (uri _) on (plist-get wedit :changes) by #'cddr
             collect (eglot-uri-to-path uri))
    (cl-loop for change across (or (plist-get wedit :documentChanges) [])
             for doc = (plist-get change :textDocument)
             when doc collect (eglot-uri-to-path (plist-get doc :uri))))))

(defun neru-save-refactor (apply server wedit origin)
  (let* ((live (< (float-time) neru-refactor-until))
         (result (let ((eglot-confirm-server-edits (and (not live) eglot-confirm-server-edits)))
                   (funcall apply server wedit origin))))
    (when (and live (eq (car result) t))
      (let ((paths (neru-edited-paths wedit)))
        (when (cdr paths)
          (dolist (path paths)
            (when-let* ((buf (find-buffer-visiting path)))
              (with-current-buffer buf
                (when (buffer-modified-p)
                  (save-buffer))))))))
    result))
(advice-add 'eglot--apply-workspace-edit :around #'neru-save-refactor)

(cl-defmethod eglot-handle-request :around
  (_server (_method (eql window/showMessageRequest)) &key message &allow-other-keys)
  (let ((answer (cl-call-next-method)))
    (when (and (stringp message) (string-prefix-p "Update imports for" message))
      (if (and (listp answer) (member (plist-get answer :title) '("Yes" "Always")))
          (neru-arm-refactor)
        (setq neru-refactor-until 0)))
    answer))

(defun neru-rename-notify (file newname &rest _)
  (neru-arm-refactor)
  (let ((old (expand-file-name file))
        (new (expand-file-name newname)))
    (dolist (server (apply #'append (hash-table-values eglot--servers-by-project)))
      (when (and (jsonrpc-running-p server)
                 (file-in-directory-p new (project-root (eglot--project server)))
                 (plist-get (plist-get (plist-get (eglot--capabilities server) :workspace) :fileOperations)
                            :didRename))
        (jsonrpc-notify server :workspace/didRenameFiles
                        `(:files [(:oldUri ,(eglot-path-to-uri old) :newUri ,(eglot-path-to-uri new))]))))))
(advice-add 'dired-rename-file :after #'neru-rename-notify)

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
