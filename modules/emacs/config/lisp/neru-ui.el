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
(add-hook 'find-file-hook
          (lambda () (when (eq major-mode 'fundamental-mode) (display-line-numbers-mode 1))))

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
(defun neru-blame ()
  (when (and buffer-file-name (not (bound-and-true-p neru-md-mode)))
    (blamer-mode 1)))
(add-hook 'find-file-hook #'neru-blame)

(setq diff-hl-draw-borders nil
      diff-hl-show-staged-changes nil)
(global-diff-hl-mode 1)
(add-hook 'magit-pre-refresh-hook #'diff-hl-magit-pre-refresh)
(add-hook 'magit-post-refresh-hook #'diff-hl-magit-post-refresh)

(setq magit-display-buffer-function #'magit-display-buffer-fullframe-status-v1
      magit-bury-buffer-function #'magit-restore-window-configuration)

(defvar neru-look-dir (expand-file-name "quickshell/" (or (getenv "XDG_STATE_HOME") "~/.local/state")))

(defun neru-look-alpha ()
  (let ((file (expand-file-name "look" neru-look-dir)))
    (if (and (file-readable-p file)
             (equal (string-trim (with-temp-buffer (insert-file-contents file) (buffer-string))) "solid"))
        100
      80)))

(defun neru-look-frame (frame)
  (unless (frame-parameter frame 'parent-frame)
    (set-frame-parameter frame 'alpha-background (neru-look-alpha))))

(defun neru-look-apply ()
  (mapc #'neru-look-frame (frame-list)))

(add-hook 'after-make-frame-functions #'neru-look-frame)
(neru-look-apply)
(when (file-directory-p neru-look-dir)
  (file-notify-add-watch neru-look-dir '(change)
                         (lambda (event)
                           (when (equal (file-name-nondirectory (or (nth 3 event) (nth 2 event))) "look")
                             (neru-look-apply)))))

(provide 'neru-ui)
