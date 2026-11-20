;;; -*- lexical-binding: t -*-

(setq dired-listing-switches "-l --almost-all --human-readable --group-directories-first --no-group"
      dired-omit-files "\\`\\.git\\'"
      dired-dwim-target t
      dired-kill-when-opening-new-dired-buffer t
      dired-auto-revert-buffer t
      dired-hide-details-hide-symlink-targets nil
      delete-by-moving-to-trash t)

(require 'dirvish)
(require 'dirvish-side)
(require 'dirvish-subtree)
(require 'dirvish-collapse)
(require 'dirvish-icons)

(setq dirvish-attributes '(nerd-icons subtree-state collapse file-time file-size)
      dirvish-side-attributes '(nerd-icons subtree-state collapse file-size)
      dirvish-side-width 30
      dirvish-side-mode-line-format nil
      dirvish-side-header-line-format '(:left (project))
      dirvish-subtree-state-style 'nerd
      dirvish-subtree-always-show-state t
      dirvish-hide-details t
      dirvish-use-mode-line nil
      dirvish-reuse-session 'open)

(dirvish-override-dired-mode 1)
(dirvish-side-follow-mode 1)
(add-hook 'dired-mode-hook #'dired-omit-mode)

(with-eval-after-load 'dirvish
  (keymap-set dirvish-mode-map "TAB" #'dirvish-subtree-toggle)
  (keymap-set dirvish-mode-map "<tab>" #'dirvish-subtree-toggle)
  (keymap-set dirvish-mode-map "O" #'dired-do-open)
  (keymap-set dirvish-mode-map "q" #'dirvish-quit))

(provide 'neru-tree)
