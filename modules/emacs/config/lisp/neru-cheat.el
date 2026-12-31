;;; -*- lexical-binding: t -*-

(defvar neru-cheat-on nil)
(defvar neru-cheat-shown nil)
(defvar neru-cheat-timer nil)
(defvar neru-keys-text)
(defvar neru-code-map)
(defvar neru-work-map)

(defface neru-cheat-key '((t :inherit font-lock-keyword-face)) "A key in the cheatsheet.")
(defface neru-cheat-title '((t :inherit shadow)) "A heading in the cheatsheet.")

(defvar neru-cheats
  '((git-commit-mode
     ("Commit message" (with-editor-finish . "Commit") (with-editor-cancel . "Cancel")
      (git-commit-prev-message . "Previous message") (git-commit-next-message . "Next message")))
    (git-rebase-mode
     ("Rebase" (git-rebase-pick . "Keep") (git-rebase-reword . "Change message") (git-rebase-edit . "Stop to edit")
      (git-rebase-squash . "Join to previous") (git-rebase-fixup . "Join, drop message")
      (git-rebase-kill-line . "Drop") (git-rebase-move-line-up . "Move up") (git-rebase-move-line-down . "Move down")
      (git-rebase-undo . "Undo") (with-editor-finish . "Start") (with-editor-cancel . "Cancel")))
    (magit-mode
     ("Changes" (magit-stage-files . "Stage") (magit-unstage-files . "Unstage") (magit-stage-modified . "Stage all")
      (magit-unstage-all . "Unstage all") (magit-delete-thing . "Discard") (magit-section-toggle . "Open or close")
      (magit-visit-thing . "Go to it"))
     ("Commands" (magit-commit . "Commit") (magit-push . "Push") (magit-pull . "Pull") (magit-fetch . "Fetch")
      (magit-branch . "Branch") (magit-merge . "Merge") (magit-rebase . "Rebase") (magit-stash . "Stash")
      (magit-log . "Log") (magit-diff . "Diff") (magit-reset . "Reset") (magit-revert . "Revert")
      (magit-cherry-pick . "Cherry-pick") (magit-tag . "Tag"))
     ("Around" (magit-section-forward . "Next") (magit-section-backward . "Previous")
      (magit-refresh . "Refresh") (magit-dispatch . "Every command") (magit-mode-bury-buffer . "Close")))
    (dired-mode
     ("Files" (dired-find-file . "Open") (dirvish-subtree-toggle . "Open or close folder")
      (dired-create-empty-file . "New file") (dired-create-directory . "New folder") (dired-do-rename . "Rename or move")
      (dired-do-copy . "Copy") (dired-do-delete . "Delete") (dired-up-directory . "Folder above"))
     ("Several files" (dired-mark . "Mark") (dired-unmark . "Unmark") (dired-unmark-all-marks . "Unmark all")
      (dired-toggle-marks . "Invert marks") (dired-do-open . "Open outside") (dired-toggle-read-only . "Edit names as text"))
     ("Around" (neru-tree-sizes-toggle . "Show or hide sizes") (revert-buffer . "Refresh") (dirvish-quit . "Close")))
    (smerge-mode
     ("Merge conflict" (smerge-next . "Next") (smerge-prev . "Previous") (smerge-keep-upper . "Keep upper")
      (smerge-keep-lower . "Keep lower") (smerge-keep-all . "Keep both") (smerge-keep-current . "Keep at cursor")))
    (xref--xref-buffer-mode
     ("Results" (xref-next-line . "Next") (xref-prev-line . "Previous") (xref-goto-xref . "Open")
      (xref-quit-and-goto-xref . "Open and close list") (xref-query-replace-in-results . "Replace in results")
      (quit-window . "Close")))
    (eat-mode
     ("Terminal" (neru-term-toggle . "Back to the editor") (neru-copy . "Copy") (eat-yank . "Paste")
      (neru-run-stop . "Stop the program")))
    (neru-keys-code
     ("Code" (neru-run . "Run") (eglot-rename . "Rename") (xref-find-definitions . "Definition")
      (xref-find-references . "References") (eglot-code-actions . "Quick fix") (neru-format . "Format")
      (flymake-goto-next-error . "Next problem") (consult-imenu . "Symbols in file"))
     ("Edit" (neru-next-match . "Select next match") (neru-every-match . "Select every match")
      (neru-select-line . "Select line") (neru-delete-line . "Delete line") (neru-duplicate-down . "Copy line down")
      (move-text-down . "Move line down") (mc/mark-next-lines . "Cursor below") (neru-comment . "Comment")
      (neru-expand . "Expand selection") (neru-replace . "Replace"))
     ("Around" (neru-quick-open . "Open file") (execute-extended-command . "Commands") (neru-find-project . "Search project")
      (neru-tree . "File tree") (neru-term-toggle . "Terminal") (neru-split-here . "Split")
      (magit-status . "Git") (neru-recent-next . "Last file") (neru-reopen . "Reopen closed file")
      (xref-go-back . "Go back") (embark-bindings . "Search all shortcuts")))))

(defconst neru-cheat-names
  '(("RET" . "Enter") ("return" . "Enter") ("TAB" . "Tab") ("tab" . "Tab") ("SPC" . "Space") ("DEL" . "Backspace")
    ("backspace" . "Backspace") ("backtab" . "Shift+Tab") ("escape" . "Esc") ("delete" . "Delete")
    ("next" . "PgDn") ("prior" . "PgUp") ("up" . "Up") ("down" . "Down") ("left" . "Left") ("right" . "Right")))

(defun neru-cheat-stroke (stroke)
  (let ((case-fold-search nil) (mods nil))
    (while (string-match "\\`\\([CMS]\\)-\\(.+\\)\\'" stroke)
      (push (pcase (match-string 1 stroke) ("C" "Ctrl") ("M" "Alt") (_ "Shift")) mods)
      (setq stroke (match-string 2 stroke)))
    (setq stroke (replace-regexp-in-string "\\`<\\(.+\\)>\\'" "\\1" stroke))
    (when (string-match-p "\\`[[:upper:]]\\'" stroke) (push "Shift" mods))
    (string-join (append (seq-filter (lambda (mod) (member mod mods)) '("Ctrl" "Shift" "Alt"))
                         (list (or (cdr (assoc stroke neru-cheat-names))
                                   (if (or mods (string-match-p "\\`f[0-9]+\\'" stroke)) (upcase stroke) stroke))))
                 "+")))

(defun neru-cheat-key (key)
  (mapconcat #'neru-cheat-stroke (split-string (key-description key)) " "))

(defun neru-cheat-shortest (keys)
  (car (sort (seq-remove (lambda (key) (or (mouse-event-p (aref key 0))
                                           (memq (aref key 0) '(menu-bar tool-bar remap ?\C-` C-dead-grave ?^))))
                         keys)
             :key (lambda (key) (list (length key) (length (key-description key)))))))

(defun neru-cheat-find (command)
  (or (neru-cheat-shortest
       (seq-filter (lambda (key) (< (length key) 3))
                   (where-is-internal command (append (and (bound-and-true-p neru-keys-code) (list neru-code-map))
                                                      (and (bound-and-true-p neru-keys-work) (list neru-work-map))))))
      (neru-cheat-shortest (where-is-internal command))
      (let ((neru-keys-text nil))
        (when-let* ((key (neru-cheat-shortest (where-is-internal command)))
                    ((eq (aref key 0) ?\C-c)))
          (vconcat [?\C-k ?c] (substring key 1))))))

(defun neru-cheat-label (command)
  (let ((name (symbol-name command))
        (mode (replace-regexp-in-string "-mode\\'" "" (symbol-name major-mode))))
    (let ((text (string-trim (string-replace "-" " " (string-remove-prefix (concat mode "-") name)))))
      (if (string-empty-p text) name (concat (upcase (substring text 0 1)) (substring text 1))))))

(defun neru-cheat-auto ()
  (let (rows)
    (when-let* ((map (current-local-map)))
      (map-keymap (lambda (event command)
                    (when (and (symbolp command) (commandp command)
                               (not (memq command '(undefined ignore digit-argument negative-argument self-insert-command)))
                               (or (characterp event) (memq event '(return tab)))
                               (not (rassq command rows))
                               (not (assoc (vector event) rows)))
                      (push (cons (vector event) command) rows)))
                  map))
    (list (cons (string-trim (format-mode-line mode-name))
                (mapcar (lambda (row) (cons (neru-cheat-key (car row)) (neru-cheat-label (cdr row))))
                        (seq-take (sort rows :key (lambda (row) (key-description (car row)))) 40))))))

(defun neru-cheat-mode ()
  (seq-find (lambda (mode) (or (and (boundp mode) (symbol-value mode)) (derived-mode-p mode)))
            (mapcar #'car neru-cheats)))

(defun neru-cheat-sections ()
  (if-let* ((mode (neru-cheat-mode)))
      (mapcar (lambda (section)
                (cons (car section)
                      (delq nil (mapcar (lambda (row)
                                          (when-let* ((key (neru-cheat-find (car row))))
                                            (cons (neru-cheat-key key) (cdr row))))
                                        (cdr section)))))
              (alist-get mode neru-cheats))
    (neru-cheat-auto)))

(defun neru-cheat-draw (sections)
  (let ((width (apply #'max 0 (mapcar (lambda (row) (length (car row))) (mapcan (lambda (s) (copy-sequence (cdr s))) sections)))))
    (with-current-buffer (get-buffer-create "*keys*")
      (unless (derived-mode-p 'special-mode)
        (special-mode)
        (setq-local mode-line-format nil
                    cursor-type nil
                    truncate-lines t)
        (face-remap-set-base 'default `(:height ,(neru-small-height)) 'default))
      (let ((inhibit-read-only t))
        (erase-buffer)
        (pcase-dolist (`(,title . ,rows) sections)
          (when rows
            (insert (if (bobp) "" "\n") " " (propertize title 'face 'neru-cheat-title) "\n")
            (pcase-dolist (`(,key . ,label) rows)
              (insert " " (propertize (string-pad key width) 'face 'neru-cheat-key) "  " label "\n"))))
        (goto-char (point-min)))
      (current-buffer))))

(defun neru-cheat-refresh ()
  (setq neru-cheat-timer nil)
  (when neru-cheat-on
    (with-current-buffer (window-buffer (selected-window))
      (unless (or (minibufferp) (equal (buffer-name) "*keys*"))
        (let ((shown (list (or (neru-cheat-mode) major-mode) (bound-and-true-p eat--semi-char-mode))))
          (unless (and (equal shown neru-cheat-shown) (get-buffer-window "*keys*"))
            (setq neru-cheat-shown shown)
            (display-buffer-in-side-window
             (neru-cheat-draw (neru-cheat-sections))
             '((side . right) (slot . 0) (window-width . 40)
               (window-parameters (no-other-window . t) (no-delete-other-windows . t))))))))))

(defun neru-cheat-follow (&rest _)
  (when (and neru-cheat-on (not neru-cheat-timer))
    (setq neru-cheat-timer (run-at-time 0.05 nil #'neru-cheat-refresh))))

(defun neru-cheat ()
  "Show or hide the shortcuts of the current tool."
  (interactive)
  (setq neru-cheat-on (not neru-cheat-on)
        neru-cheat-shown nil)
  (if neru-cheat-on
      (neru-cheat-refresh)
    (when-let* ((window (get-buffer-window "*keys*"))) (delete-window window))))

(add-hook 'window-selection-change-functions #'neru-cheat-follow)
(add-hook 'window-buffer-change-functions #'neru-cheat-follow)
(add-to-list 'savehist-additional-variables 'neru-cheat-on)
(add-hook 'emacs-startup-hook #'neru-cheat-follow)

(provide 'neru-cheat)
