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

(defvar neru-tree-sizes nil)
(add-to-list 'savehist-additional-variables 'neru-tree-sizes)

(defun neru-tree-attributes ()
  (append '(nerd-icons collapse) (and neru-tree-sizes '(file-size))))

(setq dirvish-attributes '(nerd-icons collapse file-time file-size)
      dirvish-side-attributes (neru-tree-attributes)
      dirvish-side-width 30
      dirvish-side-mode-line-format nil
      dirvish-side-header-line-format '(:left (project))
      dirvish-subtree-prefix "  "
      dirvish-hide-details t
      dirvish-use-mode-line nil
      dirvish-reuse-session 'open
      dirvish-path-separators '("  ~" "  /" "/")
      dirvish-collapse-separator "/")

(defun neru-tree-path (path)
  (replace-regexp-in-string "\\(/\\)/" "\\1" path))

(advice-add 'dirvish-path-ml :filter-return #'neru-tree-path)

(defun neru-tree-small-font (buffer)
  (with-current-buffer buffer
    (dolist (face '(default header-line))
      (face-remap-set-base face `(:height ,(neru-small-height)) face))))

(defun neru-tree-stay-left (buffer)
  (with-current-buffer buffer
    (setq-local auto-hscroll-mode nil)))

(defun neru-tree-fit-columns (args)
  (let ((extra (- (window-width nil 'remap) (window-width)))
        (narrower (- (frame-char-width) (window-font-width))))
    (when (> narrower 0)
      (cl-incf (nth 1 args) extra)
      (cl-incf (nth 7 args) extra)
      (setf (nth 5 args) `(,(* -6 narrower))))
    args))

(defun neru-tree-sizes-toggle ()
  "Show or hide the sizes in the sidebar."
  (interactive)
  (setq neru-tree-sizes (not neru-tree-sizes)
        dirvish-side-attributes (neru-tree-attributes))
  (let ((columns (dirvish--attrs-expand (neru-tree-attributes))))
    (when-let* ((dv (dirvish-curr)))
      (setf (dv-attributes dv) columns))
    (dolist (buf (buffer-list))
      (with-current-buffer buf
        (when (string-prefix-p " *SIDE" (buffer-name))
          (dirvish-prop :attrs columns))))
    (dirvish--render-attrs (selected-window))))

(defun neru-tree-folder-icon (icon dir &rest args)
  (if (and (derived-mode-p 'dired-mode) (dirvish-subtree--expanded-p))
      (apply #'nerd-icons-octicon "nf-oct-file_directory_open_fill"
             (append args '(:face nerd-icons-completion-dir-face)))
    (apply icon dir args)))
(advice-add 'nerd-icons-icon-for-dir :around #'neru-tree-folder-icon)

(defun neru-tree-on-folder (&rest _)
  (when-let* ((file (dired-get-filename nil t)))
    (file-directory-p file)))

(advice-add 'dirvish-subtree-toggle :before-while #'neru-tree-on-folder)

(defun neru-tree-click (event)
  "Open the clicked file, or open and close the clicked folder."
  (interactive "e")
  (mouse-set-point event)
  (when-let* ((file (dired-get-filename nil t)))
    (cond ((not (neru-side-window-p (selected-window))) (dired-find-file))
          ((file-directory-p file) (dirvish-subtree-toggle))
          (t (neru-leave-side) (find-file file)))))

(defun neru-tree-draw-here ()
  (when-let* ((win (dirvish-side--session-visible-p))
              (dv (with-current-buffer (window-buffer win) (dirvish-curr))))
    (setf (dv-root-window dv) win)))

(advice-add 'dirvish-side--auto-jump :before #'neru-tree-draw-here)
(advice-add 'dirvish-side-root-conf :after #'neru-tree-small-font)
(advice-add 'dirvish-side-root-conf :after #'neru-tree-stay-left)
(advice-add 'dirvish--render-attrs-1 :filter-args #'neru-tree-fit-columns)

(dirvish-override-dired-mode 1)
(dirvish-side-follow-mode 1)
(add-hook 'dired-mode-hook #'dired-omit-mode)

(with-eval-after-load 'dirvish
  (keymap-set dirvish-mode-map "TAB" #'dirvish-subtree-toggle)
  (keymap-set dirvish-mode-map "<tab>" #'dirvish-subtree-toggle)
  (keymap-set dirvish-mode-map "z"
              `(menu-item "" neru-tree-sizes-toggle
                          :filter ,(lambda (cmd) (and (window-parameter nil 'window-side) cmd))))
  (keymap-set dirvish-mode-map "<mouse-2>" #'neru-tree-click)
  (keymap-set dirvish-mode-map "O" #'dired-do-open)
  (keymap-set dirvish-mode-map "q" #'dirvish-quit))

(defun neru-tree-open-folder ()
  (when (derived-mode-p 'dired-mode)
    (let ((folder default-directory)
          (listing (current-buffer)))
      (switch-to-buffer "*scratch*")
      (setq default-directory folder)
      (kill-buffer listing)
      (delete-other-windows)
      (dirvish-side folder))))
(add-hook 'emacs-startup-hook #'neru-tree-open-folder)

(provide 'neru-tree)
