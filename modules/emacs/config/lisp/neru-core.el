;;; -*- lexical-binding: t -*-

(add-hook 'emacs-startup-hook (lambda () (setq gc-cons-threshold (* 64 1024 1024))))

(when (bound-and-true-p neru-nix-tools)
  (add-to-list 'exec-path neru-nix-tools)
  (setenv "PATH" (concat neru-nix-tools path-separator (getenv "PATH"))))

(defvar neru-recovery-dir (locate-user-emacs-file "recovery/"))
(with-file-modes #o700 (make-directory neru-recovery-dir t))

(setq custom-file (locate-user-emacs-file "custom.el")
      make-backup-files nil
      create-lockfiles nil
      auto-save-file-name-transforms `((".*" ,neru-recovery-dir sha1))
      auto-save-list-file-prefix (expand-file-name "sessions-" neru-recovery-dir)
      auto-save-interval 100
      auto-save-no-message t
      ring-bell-function #'ignore
      confirm-kill-processes nil
      kill-buffer-query-functions (delq 'process-kill-buffer-query-function kill-buffer-query-functions)
      require-final-newline t
      sentence-end-double-space nil
      case-fold-search t
      isearch-lazy-count t
      lazy-count-prefix-format "%s of %s "
      scroll-margin 8
      scroll-conservatively 101
      scroll-preserve-screen-position t
      hscroll-margin 8
      hscroll-step 1
      auto-window-vscroll nil
      split-width-threshold 120
      eldoc-idle-delay 0.2
      message-truncate-lines t
      select-enable-clipboard t
      save-interprogram-paste-before-kill t
      undo-limit (* 64 1024 1024))

(setq-default indent-tabs-mode nil
              tab-width 4
              truncate-lines t
              fill-column 100)

(run-with-idle-timer 2 t #'do-auto-save t)

(defun neru-recover ()
  (when (and buffer-file-name buffer-auto-save-file-name (not noninteractive)
             (file-newer-than-file-p buffer-auto-save-file-name buffer-file-name)
             (y-or-n-p (format "%s has unsaved changes from before. Restore them? " (buffer-name))))
    (let ((coding-system-for-read 'auto-save-coding))
      (insert-file-contents buffer-auto-save-file-name nil nil nil t))
    (set-buffer-modified-p t)))
(add-hook 'find-file-hook #'neru-recover 90)

(defun neru-recovery-drop ()
  (when (and buffer-auto-save-file-name (buffer-modified-p))
    (ignore-errors (delete-file buffer-auto-save-file-name))
    (setq buffer-auto-save-file-name nil)))
(add-hook 'kill-buffer-hook #'neru-recovery-drop)

(defun neru-recovery-drop-all ()
  (dolist (buf (buffer-list) t)
    (with-current-buffer buf (neru-recovery-drop))))
(add-hook 'kill-emacs-query-functions #'neru-recovery-drop-all 90)

(global-auto-revert-mode 1)
(recentf-mode 1)
(savehist-mode 1)
(save-place-mode 1)
(delete-selection-mode 1)
(electric-pair-mode 1)
(pixel-scroll-precision-mode 1)

(defun neru-scroll-margin-top (&rest _)
  (when (> scroll-margin 0)
    (let ((top (save-excursion (goto-char (window-start)) (vertical-motion (1+ scroll-margin)) (point))))
      (when (< (point) top) (goto-char (min top (point-max)))))))

(defun neru-scroll-margin-bottom (&rest _)
  (when (> scroll-margin 0)
    (let ((bottom (save-excursion (goto-char (window-end nil t)) (vertical-motion (- (+ 2 scroll-margin))) (point))))
      (when (> (point) bottom) (goto-char (max bottom (point-min)))))))

(advice-add 'pixel-scroll-precision-scroll-down :after #'neru-scroll-margin-top)
(advice-add 'pixel-scroll-precision-scroll-up :after #'neru-scroll-margin-bottom)

(require 'undo-fu-session)
(undo-fu-session-global-mode 1)

(require 'dtrt-indent)
(setq dtrt-indent-verbosity 0)

(defun neru-indent-guess ()
  (let ((inhibit-message t))
    (dtrt-indent-mode 1)))
(add-hook 'find-file-hook #'neru-indent-guess)

(require 'envrc)
(add-hook 'after-init-hook #'envrc-global-mode)

(defun neru-title ()
  (cond ((equal (buffer-name) "*scratch*") "scratch")
        ((derived-mode-p 'eat-mode) "term")
        (buffer-file-name (file-name-nondirectory buffer-file-name))
        (t (buffer-name))))

(setq frame-title-format '(:eval (neru-title))
      icon-title-format frame-title-format)

(provide 'neru-core)
