;;; -*- lexical-binding: t -*-

(require 'neru-edit)
(require 'neru-java)
(require 'neru-cheat)

(defun neru-file-buffer-p (buf)
  (and (buffer-live-p buf) (buffer-file-name buf)))

(defun neru-split ()
  "Move the file into the right split."
  (interactive)
  (let* ((buf (current-buffer))
         (prev (or (seq-find (lambda (b) (and (not (eq b buf)) (neru-file-buffer-p b))) (buffer-list)) buf))
         (new (split-window-right)))
    (set-window-buffer (selected-window) prev)
    (select-window new)
    (set-window-buffer new buf)))

(defun neru-tree ()
  "Show or hide the file tree."
  (interactive)
  (if (dirvish-side--session-visible-p)
      (delete-window (dirvish-side--session-visible-p))
    (dirvish-side)))

(setq mc/always-run-for-all t)
(require 'multiple-cursors)
(require 'smerge-mode)

(defvar-keymap neru-hunk-map
  "d" '("Diff view" . magit-diff-working-tree)
  "b" '("Blame line" . blamer-show-commit-info)
  "s" '("Stage hunk" . diff-hl-stage-current-hunk)
  "r" '("Reset hunk" . diff-hl-revert-hunk)
  "p" '("Preview hunk" . diff-hl-show-hunk)
  "[" '("Previous hunk" . diff-hl-previous-hunk)
  "]" '("Next hunk" . diff-hl-next-hunk))

(defvar-keymap neru-lsp-map
  "r" '("Rename" . eglot-rename)
  "a" '("Code actions" . eglot-code-actions)
  "i" '("Implementation" . eglot-find-implementation)
  "R" '("References" . xref-find-references))

(defvar neru-keys-text (not neru-helix))
(defvar neru-keys-work (not neru-helix))
(defvar neru-keys-code nil)
(mapc #'make-variable-buffer-local '(neru-keys-text neru-keys-work neru-keys-code))

(defun neru-mode-commands (_)
  (let* ((neru-keys-text nil)
         (maps (seq-filter #'keymapp (mapcar (lambda (map) (lookup-key map "\C-c")) (current-active-maps)))))
    (and maps (make-composed-keymap maps))))

(defvar-keymap neru-k-map
  "<escape>" #'ignore
  "C-g" #'ignore
  "C-s" '("Search all shortcuts" . embark-bindings)
  "C-o" '("Open project" . project-switch-project)
  "C-w" '("Close all files" . neru-close-all)
  "C-c" '("Comment" . neru-comment-add)
  "C-u" '("Uncomment" . neru-comment-remove)
  "C-d" '("Skip this match" . mc/skip-to-next-like-this)
  "C-x" '("Trim trailing spaces" . delete-trailing-whitespace)
  "C-f" '("Format selection" . eglot-format)
  "C-i" '("Hover and diagnostics" . eldoc-box-help-at-point)
  "C-l" '("Fold or unfold" . hs-toggle-hiding)
  "C-0" '("Fold all" . hs-hide-all)
  "C-j" '("Unfold all" . hs-show-all)
  "C-<left>" '("Split on the left" . windmove-left)
  "C-<right>" '("Split on the right" . windmove-right)
  "C-<up>" '("Split above" . windmove-up)
  "C-<down>" '("Split below" . windmove-down)
  "<f12>" '("Definition in a split" . xref-find-definitions-other-window)
  "s" '("Save all" . neru-save-all)
  "p" '("Copy path" . neru-copy-path)
  "r" '("Show in folder" . dired-jump)
  "v" '("Preview" . neru-preview)
  "a" '("Argument for the next command" . universal-argument)
  "b" '("Open buffers" . consult-buffer)
  "d" '("Problems in this file" . flymake-show-buffer-diagnostics)
  "h" (cons "Git hunks" neru-hunk-map)
  "i" '("Cursor at every line start" . mc/edit-beginnings-of-lines)
  "j" '("Jump" . avy-goto-char-timer)
  "=" '("Virtual alignment" . neru-align-toggle)
  "m" (cons "Merge conflict" smerge-basic-map)
  "?" '("Describe" . describe-symbol)
  "x" (cons "Emacs Ctrl+X commands" ctl-x-map)
  "c" '(menu-item "Ctrl+C commands of this tool" nil :filter neru-mode-commands))

(defvar-keymap neru-text-map
  "C-c" #'neru-copy
  "C-x" #'neru-cut
  "C-v" #'yank
  "C-z" #'neru-undo
  "C-S-z" #'neru-redo
  "C-y" #'neru-redo
  "C-a" #'neru-select-all
  "C-<backspace>" #'neru-delete-word-left
  "C-<delete>" #'neru-delete-word-right)

(defun neru-unless-commit (command)
  `(menu-item "" ,command :filter ,(lambda (cmd) (and (not (bound-and-true-p with-editor-mode)) cmd))))

(defvar-keymap neru-work-map
  "C-k" neru-k-map
  "<escape>" #'neru-escape
  "C-S-p" #'execute-extended-command
  "C-p" #'neru-quick-open
  "C-n" #'neru-new-file
  "C-S-n" #'make-frame-command
  "C-o" #'find-file
  "C-r" #'consult-recent-file
  "C-s" #'save-buffer
  "C-S-s" #'write-file
  "C-w" (neru-unless-commit #'neru-close)
  "C-<f4>" #'neru-close
  "C-S-t" #'neru-reopen
  "C-q" #'save-buffers-kill-terminal
  "C-," #'neru-settings
  "C-?" #'neru-cheat
  "C-f" #'neru-find
  "<f3>" #'neru-find-next
  "S-<f3>" #'neru-find-previous
  "C-S-f" #'neru-find-project
  "C-S-h" #'neru-replace-project
  "C-t" #'xref-find-apropos
  "C-b" #'neru-tree
  "C-S-e" #'neru-tree-focus
  "C-0" #'neru-tree-focus
  "C-S-g" #'magit-status
  "C-S-m" #'flymake-show-project-diagnostics
  "C-j" #'neru-term-toggle
  "C-`" #'neru-term-toggle
  "C-<dead-grave>" #'neru-term-toggle
  "C-\\" #'neru-split-here
  "C-M-<right>" #'neru-split
  "C-1" #'neru-group-1
  "C-2" #'neru-group-2
  "C-3" #'neru-group-3
  "C-<tab>" #'neru-recent-next
  "C-S-<tab>" #'neru-recent-previous
  "C-<iso-lefttab>" #'neru-recent-previous
  "C-S-<iso-lefttab>" #'neru-recent-previous
  "C-<next>" #'neru-file-next
  "C-<prior>" #'neru-file-previous
  "C-M--" #'xref-go-back
  "C-_" #'xref-go-forward
  "C-+" #'global-text-scale-adjust
  "C-=" #'global-text-scale-adjust
  "C--" #'global-text-scale-adjust
  "<f5>" #'neru-run
  "C-<f5>" #'neru-run
  "S-<f5>" #'neru-run-stop)

(defun neru-with-region (command)
  `(menu-item "" ,command :filter ,(lambda (cmd) (and (use-region-p) cmd))))

(defvar-keymap neru-code-map
  "<left>" (neru-with-region #'neru-left)
  "<right>" (neru-with-region #'neru-right)
  "<tab>" (neru-with-region #'neru-indent)
  "TAB" (neru-with-region #'neru-indent)
  "<backtab>" `(menu-item "" neru-outdent :filter ,(lambda (cmd) (and (not completion-in-region-mode) cmd)))
  "C-h" #'neru-replace
  "C-g" #'consult-goto-line
  "C-d" #'neru-next-match
  "C-S-l" #'neru-every-match
  "C-<f2>" #'neru-every-match
  "C-u" #'mc/unmark-next-like-this
  "C-l" #'neru-select-line
  "M-I" #'mc/edit-ends-of-lines
  "M-S-<down>" #'mc/mark-next-lines
  "M-S-<up>" #'mc/mark-previous-lines
  "C-M-<down>" #'mc/mark-next-lines
  "C-M-<up>" #'mc/mark-previous-lines
  "M-S-<right>" #'neru-expand
  "M-S-<left>" #'neru-shrink
  "M-<up>" #'move-text-up
  "M-<down>" #'move-text-down
  "C-M-S-<down>" #'neru-duplicate-down
  "C-M-S-<up>" #'neru-duplicate-up
  "C-S-k" #'neru-delete-line
  "C-<return>" (neru-unless-commit #'neru-line-below)
  "C-S-<return>" #'neru-line-above
  "C-/" #'neru-comment
  "C-|" #'neru-bracket
  "C-{" #'hs-hide-block
  "C-}" #'hs-show-block
  "C-<up>" #'scroll-down-line
  "C-<down>" #'scroll-up-line
  "M-z" #'visual-line-mode
  "M-F" #'neru-format
  "C-S-i" #'neru-format
  "C-S-o" #'consult-imenu
  "C-." #'eglot-code-actions
  "C-S-SPC" #'eldoc-box-help-at-point
  "<f2>" #'eglot-rename
  "<f12>" #'xref-find-definitions
  "S-<f12>" #'xref-find-references
  "C-<f12>" #'eglot-find-implementation
  "<f8>" #'flymake-goto-next-error
  "S-<f8>" #'flymake-goto-prev-error
  "C-S-v" #'neru-md-mode)

(defun neru-keys-code-on ()
  (setq neru-keys-code (not neru-helix)))

(defun neru-keys-minibuffer ()
  (setq neru-keys-work nil
        neru-keys-code nil))

(defun neru-keys-terminal ()
  (setq neru-keys-text nil
        neru-keys-work nil))

(defun neru-keys-terminal-exit (&rest _)
  (kill-local-variable 'neru-keys-text)
  (kill-local-variable 'neru-keys-work))

(if neru-helix
    (keymap-global-set "C-c" neru-k-map)
  (setq emulation-mode-map-alists
        (cons `((neru-keys-code . ,neru-code-map)
                (neru-keys-text . ,neru-text-map)
                (neru-keys-work . ,neru-work-map))
              emulation-mode-map-alists))
  (dolist (hook '(prog-mode-hook text-mode-hook conf-mode-hook))
    (add-hook hook #'neru-keys-code-on))
  (add-hook 'minibuffer-setup-hook #'neru-keys-minibuffer)
  (add-hook 'eat-mode-hook #'neru-keys-terminal)
  (add-hook 'eat-exit-hook #'neru-keys-terminal-exit)

  (add-hook 'prog-mode-hook #'hs-minor-mode)
  (keymap-set prog-mode-map "<home>" #'neru-home)
  (keymap-global-set "C-SPC" #'completion-at-point)
  (keymap-global-unset "C-<down-mouse-1>")
  (keymap-global-set "C-<mouse-1>" #'neru-click-definition)
  (context-menu-mode 1)

  (keymap-set minibuffer-local-map "<escape>" #'abort-minibuffers)
  (with-eval-after-load 'with-editor
    (keymap-set with-editor-mode-map "C-<return>" #'with-editor-finish)
    (keymap-set with-editor-mode-map "C-w" #'with-editor-cancel))
  (with-eval-after-load 'transient
    (keymap-set transient-base-map "<escape>" #'transient-quit-one))

  (keymap-unset mc/keymap "<return>" t)

  (dolist (key '("C-x" "C-h" "C-w" "C-s" "C-r"))
    (keymap-unset isearch-mode-map key t))
  (setq isearch-wrap-pause 'no)
  (keymap-set isearch-mode-map "<return>" #'isearch-repeat-forward)
  (keymap-set isearch-mode-map "S-<return>" #'isearch-repeat-backward)
  (keymap-set isearch-mode-map "C-f" #'isearch-repeat-forward)
  (keymap-set isearch-mode-map "<f3>" #'isearch-repeat-forward)
  (keymap-set isearch-mode-map "S-<f3>" #'isearch-repeat-backward)
  (keymap-set isearch-mode-map "<escape>" #'neru-find-close)
  (keymap-set isearch-mode-map "<backspace>" #'isearch-del-char)
  (keymap-set isearch-mode-map "C-v" #'isearch-yank-kill)
  (keymap-set isearch-mode-map "C-h" #'isearch-query-replace)
  (keymap-set isearch-mode-map "M-w" #'isearch-toggle-word)
  (keymap-set isearch-mode-map "M-<return>" #'neru-find-all)
  (keymap-set query-replace-map "<return>" 'act)
  (keymap-set query-replace-map "RET" 'act)
  (keymap-set query-replace-map "<escape>" 'exit)

  (dolist (key '("C-j" "C-`" "C-<dead-grave>" "C-\\" "C-S-p" "C-S-e" "C-S-f" "C-S-g" "C-1" "C-2" "C-3" "C-?"
                 "C-<tab>" "C-<next>" "C-<prior>" "<f5>" "S-<f5>"))
    (keymap-set eat-semi-char-mode-map key (keymap-lookup neru-work-map key)))
  (keymap-set eat-semi-char-mode-map "C-y" #'eat-self-input)
  (keymap-set eat-semi-char-mode-map "C-S-c" #'neru-copy)
  (keymap-set eat-semi-char-mode-map "C-S-v" #'eat-yank)

  (with-eval-after-load 'dirvish
    (keymap-set dirvish-mode-map "<backspace>" #'dired-up-directory)
    (keymap-set dirvish-mode-map "N" #'dired-create-empty-file)
    (keymap-set dirvish-mode-map "<f2>" #'dired-do-rename)
    (keymap-set dirvish-mode-map "<delete>" #'dired-do-delete)))

(defconst neru-single-commands '(neru-left neru-right neru-indent neru-outdent neru-home neru-copy neru-cut
                                           neru-delete-word-left neru-delete-word-right neru-delete-line
                                           neru-line-below neru-line-above neru-duplicate-down neru-duplicate-up
                                           neru-comment neru-comment-add neru-comment-remove neru-select-line
                                           neru-expand neru-shrink neru-bracket yank move-text-up move-text-down))

(defun neru-run-once (map)
  (map-keymap (lambda (_ def)
                (when (eq (car-safe def) 'menu-item) (setq def (nth 2 def)))
                (when (stringp (car-safe def)) (setq def (cdr def)))
                (cond ((keymapp def) (unless (eq def ctl-x-map) (neru-run-once def)))
                      ((and def (symbolp def) (not (memq def neru-single-commands)))
                       (add-to-list 'mc/cmds-to-run-once def))))
              map))
(mapc #'neru-run-once (list neru-text-map neru-work-map neru-code-map))
(dolist (command '(undo undo-redo neru-click-definition completion-at-point neru-find-close neru-find-all))
  (add-to-list 'mc/cmds-to-run-once command))

(keymap-global-unset "M-<down-mouse-1>")
(keymap-global-set "M-<mouse-1>" '("Toggle cursor" . mc/toggle-cursor-on-click))

(provide 'neru-keys)
