;;; -*- lexical-binding: t -*-

(defvar neru-languages
  '((astro . "Astro") (c . "C") (c++ . "C++") (css . "CSS") (dockerfile . "Docker")
    (git-commit . "Git Commit Message") (go . "Go") (html . "HTML") (mhtml . "HTML") (qml . "QML") (just . "Just") (java . "Java")
    (js . "JavaScript") (javascript . "JavaScript") (tsx . "TypeScript JSX") (json . "JSON")
    (lua . "Lua") (markdown . "Markdown") (gfm . "Markdown") (nix . "Nix") (prisma . "Prisma")
    (python . "Python") (rust . "Rust") (scss . "SCSS") (bash . "Shell Script") (sh . "Shell Script")
    (sql . "SQL") (svelte . "Svelte") (latex . "LaTeX") (LaTeX . "LaTeX") (toml . "TOML")
    (typescript . "TypeScript") (typst . "Typst") (web . "HTML") (neru-vue . "Vue") (xml . "XML") (nxml . "XML")
    (yaml . "YAML") (emacs-lisp . "Emacs Lisp") (lisp-interaction . "Emacs Lisp")
    (text . "Plain Text") (fundamental . "Plain Text") (conf-toml . "TOML")))

(defvar neru-offsets
  '((python . python-indent-offset) (typescript . typescript-ts-mode-indent-offset)
    (tsx . typescript-ts-mode-indent-offset) (js . js-indent-level) (json . json-ts-mode-indent-offset)
    (c . c-ts-mode-indent-offset) (c++ . c-ts-mode-indent-offset) (go . go-ts-mode-indent-offset)
    (rust . rust-ts-mode-indent-offset) (lua . lua-ts-indent-offset) (nix . nix-ts-mode-indent-offset)
    (java . java-ts-mode-indent-offset) (css . css-indent-offset) (bash . sh-basic-offset)
    (sh . sh-basic-offset) (web . web-mode-code-indent-offset) (svelte . web-mode-code-indent-offset) (neru-vue . web-mode-code-indent-offset)
    (typst . typst-ts-indent-offset) (LaTeX . LaTeX-indent-level)))

(defun neru-ml-mode ()
  (intern (replace-regexp-in-string "\\(-ts\\)?-mode\\'" "" (symbol-name major-mode))))

(defun neru-ml-language ()
  (let ((mode (neru-ml-mode)))
    (or (alist-get mode neru-languages) (capitalize (symbol-name mode)))))

(defun neru-ml-indent ()
  (let* ((var (alist-get (neru-ml-mode) neru-offsets))
         (width (if (and var (boundp var) (not indent-tabs-mode)) (symbol-value var) tab-width)))
    (format "%s%d" (if indent-tabs-mode "Tab Size: " "Spaces: ") width)))

(defun neru-ml-encoding ()
  (let ((sys (coding-system-plist buffer-file-coding-system)))
    (upcase (symbol-name (or (plist-get sys :mime-charset) 'utf-8)))))

(defun neru-ml-eol ()
  (pcase (coding-system-eol-type buffer-file-coding-system)
    (0 "LF") (1 "CRLF") (2 "CR") (_ "LF")))

(defun neru-ml-formatter ()
  (let ((f (and (fboundp 'apheleia--get-formatters) (car (ignore-errors (apheleia--get-formatters))))))
    (if f (capitalize (replace-regexp-in-string "-.*" "" (symbol-name f))) "")))

(defun neru-ml-branch ()
  (when (and vc-mode (stringp vc-mode))
    (replace-regexp-in-string "\\`[^:-]*[:-]" "" (substring-no-properties vc-mode))))

(defun neru-ml-diagnostics ()
  (when (bound-and-true-p flymake-mode)
    (let ((e 0) (w 0))
      (dolist (d (flymake-diagnostics))
        (let ((s (flymake--lookup-type-property (flymake-diagnostic-type d) 'severity)))
          (cond ((>= s (warning-numeric-level :error)) (setq e (1+ e)))
                ((>= s (warning-numeric-level :warning)) (setq w (1+ w))))))
      (format "%s %d  %s %d" (nerd-icons-codicon "nf-cod-error") e (nerd-icons-codicon "nf-cod-warning") w))))

(defun neru-ml-right ()
  (mapconcat #'identity
             (seq-remove #'string-empty-p
                         (list "Ln %l, Col %C"
                               (neru-ml-indent) (neru-ml-encoding) (neru-ml-eol)
                               (neru-ml-language) (neru-ml-formatter)))
             "  "))

(setq mode-line-right-align-edge 'right-fringe)

(setq-default
 mode-line-format
 '(" "
   (:eval (propertize (string-join (delq nil (list (neru-ml-branch) (neru-ml-diagnostics))) "  ")
                      'face (if (mode-line-window-selected-p) 'neru-modeline-accent 'mode-line-inactive)))
   mode-line-format-right-align
   (:eval (propertize (neru-ml-right) 'face (if (mode-line-window-selected-p) 'neru-modeline-dim 'mode-line-inactive)))
   " "))

(provide 'neru-modeline)
