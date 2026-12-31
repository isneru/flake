;;; -*- lexical-binding: t -*-

(require 'hel)

(defun neru-helix-label ()
  (pcase (bound-and-true-p hel-state)
    ('insert "INSERT")
    ('normal (if hel--extend-selection "SELECT" "NORMAL"))
    (_ "")))

(defun neru-helix-colour (label)
  (neru-c (pcase label ("INSERT" 'success) ("SELECT" 'brightMagenta) (_ 'accent))))

(dolist (binding
         `(("f" "Find files" . consult-fd)
           ("/" "Live grep" . consult-ripgrep)
           ("SPC" "Buffers" . consult-buffer)
           ("b" "Buffers" . consult-buffer)
           ("?" "Commands" . execute-extended-command)
           ("e" "Toggle file tree" . neru-tree)
           ("k" "Hover and diagnostics" . eldoc-box-help-at-point)
           ("d" "Document diagnostics" . flymake-show-buffer-diagnostics)
           ("D" "Workspace diagnostics" . flymake-show-project-diagnostics)
           ("a" "Code actions" . eglot-code-actions)
           ("r" "Rename" . eglot-rename)
           ("c" "Comment" . comment-dwim)
           ("g" "Magit" . magit-status)
           ("h" "Git hunks" . ,neru-hunk-map)
           ("l" "LSP" . ,neru-lsp-map)
           ("t" "Typst preview" . typst-preview-mode)
           ("m" "Reading mode" . neru-read)
           ("M" "Toggle markdown rendering" . neru-md-mode)
           ("q" "Close buffer" . kill-current-buffer)
           ("v" "Move buffer into right split" . neru-split)
           ("w" "Save" . save-buffer)))
  (hel-keymap-global-set :state 'normal
    (concat "SPC " (car binding)) (cons (cadr binding) (cddr binding))))

(hel-keymap-global-set :state 'normal
  "[ h" '("Previous hunk" . diff-hl-previous-hunk)
  "] h" '("Next hunk" . diff-hl-next-hunk)
  "H" '("Previous buffer" . previous-buffer)
  "L" '("Next buffer" . next-buffer)
  "C-h" '("Window left" . windmove-left)
  "C-j" '("Window down" . windmove-down)
  "C-k" '("Window up" . windmove-up)
  "C-l" '("Window right" . windmove-right)
  "M-j" '("Move line down" . move-text-down)
  "M-k" '("Move line up" . move-text-up)
  "M-o" '("Expand selection" . neru-expand)
  "M-i" '("Shrink selection" . neru-shrink)
  "<up>" #'ignore
  "<down>" #'ignore
  "<left>" #'ignore
  "<right>" #'ignore)

(keymap-global-set "C-c w" '("Save" . save-buffer))

(hel-mode 1)
(hel-setup-mode-line :remove)

(setq-default mode-line-format
              (cons '(:eval (let ((label (neru-helix-label)))
                              (if (string-empty-p label) ""
                                (propertize (concat label "  ") 'face
                                            (list :foreground (neru-helix-colour label) :weight 'bold)))))
                    (default-value 'mode-line-format)))

(provide 'neru-helix)
