;;; -*- lexical-binding: t -*-

(setq package-enable-at-startup nil
      gc-cons-threshold most-positive-fixnum
      user-emacs-directory (expand-file-name "emacs/" (or (getenv "XDG_STATE_HOME") "~/.local/state")))

(when (fboundp 'startup-redirect-eln-cache)
  (startup-redirect-eln-cache
   (expand-file-name "emacs/eln-cache/" (or (getenv "XDG_CACHE_HOME") "~/.cache"))))

(setq native-comp-async-report-warnings-errors 'silent
      frame-inhibit-implied-resize t
      frame-resize-pixelwise t
      window-resize-pixelwise t
      inhibit-startup-screen t
      initial-scratch-message nil
      initial-major-mode 'text-mode
      use-dialog-box nil
      use-short-answers t
      menu-bar-mode nil
      tool-bar-mode nil
      scroll-bar-mode nil)

(push '(visibility . nil) initial-frame-alist)
(push '(menu-bar-lines . 0) default-frame-alist)
(push '(tool-bar-lines . 0) default-frame-alist)
(push '(vertical-scroll-bars) default-frame-alist)
(push '(internal-border-width . 0) default-frame-alist)

(load (expand-file-name "emacs-nix.el" (or (getenv "XDG_CONFIG_HOME") "~/.config")) t t)
(when (boundp 'neru-nix-grammars)
  (setq treesit-extra-load-path (list neru-nix-grammars)))
(setq treesit-auto-install-grammar 'never)
