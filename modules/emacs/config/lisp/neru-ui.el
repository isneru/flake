;;; -*- lexical-binding: t -*-

(blink-cursor-mode -1)
(set-fringe-mode 0)
(setq-default cursor-in-non-selected-windows nil)
(set-display-table-slot standard-display-table 'truncation ?\s)
(set-display-table-slot standard-display-table 'vertical-border ?│)

(setq display-line-numbers-type t
      display-line-numbers-width-start t
      show-paren-delay 0
      show-paren-context-when-offscreen nil)
(add-hook 'prog-mode-hook #'display-line-numbers-mode)
(add-hook 'text-mode-hook #'display-line-numbers-mode)
(add-hook 'conf-mode-hook #'display-line-numbers-mode)

(setq which-key-idle-delay 0.3
      which-key-separator " "
      which-key-prefix-prefix ""
      which-key-add-column-padding 2
      which-key-sort-order 'which-key-description-order)
(which-key-mode 1)

(add-hook 'prog-mode-hook #'rainbow-delimiters-mode)

(setq colorful-use-prefix nil
      colorful-only-strings nil)
(global-colorful-mode 1)

(require 'nerd-icons)

(setq blamer-idle-time 0.3
      blamer-min-offset 2
      blamer-prettify-time-p t
      blamer-author-formatter "%s, "
      blamer-datetime-formatter "%s - "
      blamer-commit-formatter "%s"
      blamer-max-commit-message-length 80)
(global-blamer-mode 1)

(setq diff-hl-draw-borders nil
      diff-hl-show-staged-changes nil)
(global-diff-hl-mode 1)
(add-hook 'magit-pre-refresh-hook #'diff-hl-magit-pre-refresh)
(add-hook 'magit-post-refresh-hook #'diff-hl-magit-post-refresh)

(setq magit-display-buffer-function #'magit-display-buffer-fullframe-status-v1
      magit-bury-buffer-function #'magit-restore-window-configuration)

(provide 'neru-ui)
