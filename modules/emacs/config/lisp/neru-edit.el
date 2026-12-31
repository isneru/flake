;;; -*- lexical-binding: t -*-

(require 'isearch)
(require 'project)
(require 'xref)

(defun neru-select (beg end)
  (goto-char beg)
  (push-mark beg t t)
  (goto-char end)
  (unless (eq (car-safe transient-mark-mode) 'only)
    (setq-local transient-mark-mode (cons 'only (unless (eq transient-mark-mode 'lambda) transient-mark-mode)))))

(defun neru-lines ()
  (if (use-region-p)
      (let ((beg (region-beginning)) (end (region-end)))
        (cons (save-excursion (goto-char beg) (line-beginning-position))
              (save-excursion (goto-char end)
                              (if (and (bolp) (> end beg)) (1- (point)) (line-end-position)))))
    (cons (line-beginning-position) (line-end-position))))

(defun neru-selected-text ()
  (when (use-region-p)
    (let ((text (buffer-substring-no-properties (region-beginning) (region-end))))
      (unless (string-search "\n" text) text))))

(defun neru-paste-line (text)
  (save-excursion
    (beginning-of-line)
    (insert-before-markers text)))

(defun neru-line-text ()
  (propertize (concat (buffer-substring (line-beginning-position) (line-end-position)) "\n")
              'yank-handler '(neru-paste-line)))

(defun neru-copy ()
  "Copy the selection, or the whole line."
  (interactive)
  (if (use-region-p)
      (let (deactivate-mark)
        (copy-region-as-kill (region-beginning) (region-end) t))
    (kill-new (neru-line-text))))

(defun neru-cut ()
  "Cut the selection, or the whole line."
  (interactive)
  (cond (buffer-read-only (neru-copy))
        ((use-region-p) (kill-region (region-beginning) (region-end) t))
        (t (kill-new (neru-line-text))
           (delete-region (line-beginning-position) (min (point-max) (1+ (line-end-position)))))))

(defun neru-undo ()
  "Undo."
  (interactive)
  (deactivate-mark)
  (setq this-command 'undo)
  (undo-only 1))

(defun neru-redo ()
  "Redo."
  (interactive)
  (deactivate-mark)
  (setq this-command 'undo-redo)
  (undo-redo 1))

(defun neru-select-all ()
  "Select everything."
  (interactive)
  (if (minibufferp)
      (neru-select (minibuffer-prompt-end) (point-max))
    (neru-select (point-max) (point-min))))

(defun neru-select-line ()
  "Select the line, then the next ones."
  (interactive)
  (let ((beg (if (use-region-p) (region-beginning) (point)))
        (end (if (use-region-p) (region-end) (point))))
    (neru-select (save-excursion (goto-char beg) (line-beginning-position))
                 (save-excursion (goto-char end) (forward-line 1) (point)))))

(defun neru-collapse (edge move)
  (if (and (use-region-p) (not this-command-keys-shift-translated))
      (progn (goto-char edge) (deactivate-mark))
    (handle-shift-selection)
    (call-interactively move)))

(defun neru-left ()
  "Move left, or to the start of the selection."
  (interactive)
  (neru-collapse (and (use-region-p) (region-beginning)) #'left-char))

(defun neru-right ()
  "Move right, or to the end of the selection."
  (interactive)
  (neru-collapse (and (use-region-p) (region-end)) #'right-char))

(defun neru-home ()
  "Move to the first character of the line, then to its start."
  (interactive "^")
  (let ((start (point)))
    (back-to-indentation)
    (when (= start (point)) (beginning-of-line))))

(defun neru-delete-word (arg)
  (if (use-region-p)
      (delete-region (region-beginning) (region-end))
    (delete-region (point) (progn (forward-word arg) (point)))))

(defun neru-delete-word-left ()
  "Delete the word to the left, without copying it."
  (interactive "*")
  (neru-delete-word -1))

(defun neru-delete-word-right ()
  "Delete the word to the right, without copying it."
  (interactive "*")
  (neru-delete-word 1))

(defun neru-delete-line ()
  "Delete the line, without copying it."
  (interactive "*")
  (pcase-let ((`(,beg . ,end) (neru-lines))
              (column (current-column)))
    (delete-region beg (min (point-max) (1+ end)))
    (move-to-column column)))

(defun neru-line-below ()
  "Insert a line below."
  (interactive "*")
  (deactivate-mark)
  (end-of-line)
  (newline-and-indent))

(defun neru-line-above ()
  "Insert a line above."
  (interactive "*")
  (deactivate-mark)
  (beginning-of-line)
  (insert "\n")
  (forward-line -1)
  (indent-according-to-mode))

(defun neru-duplicate-down ()
  "Copy the lines down."
  (interactive "*")
  (pcase-let ((`(,beg . ,end) (neru-lines)) (deactivate-mark nil))
    (let ((text (buffer-substring beg end)) (point (point)) (mark (mark t)) (size (1+ (- end beg))))
      (save-excursion (goto-char beg) (insert text "\n"))
      (when mark (set-marker (mark-marker) (if (>= mark beg) (+ mark size) mark)))
      (goto-char (+ point size)))))

(defun neru-duplicate-up ()
  "Copy the lines up."
  (interactive "*")
  (pcase-let ((`(,beg . ,end) (neru-lines)) (deactivate-mark nil))
    (let ((text (buffer-substring beg end)))
      (save-excursion (goto-char end) (insert "\n" text)))))

(defun neru-comment ()
  "Comment or uncomment the lines."
  (interactive "*")
  (pcase-let ((`(,beg . ,end) (neru-lines)) (deactivate-mark nil))
    (if (string-blank-p (buffer-substring beg end))
        (comment-dwim nil)
      (save-excursion (comment-or-uncomment-region beg end)))))

(defun neru-comment-add ()
  "Comment the lines."
  (interactive "*")
  (pcase-let ((`(,beg . ,end) (neru-lines)) (deactivate-mark nil))
    (save-excursion (comment-region beg end))))

(defun neru-comment-remove ()
  "Uncomment the lines."
  (interactive "*")
  (pcase-let ((`(,beg . ,end) (neru-lines)) (deactivate-mark nil))
    (save-excursion (uncomment-region beg end))))

(defun neru-indent-width ()
  (let ((var (alist-get (neru-ml-mode) neru-offsets)))
    (if (and var (boundp var) (not indent-tabs-mode)) (symbol-value var) tab-width)))

(defun neru-shift-lines (columns)
  (pcase-let ((`(,beg . ,end) (neru-lines)) (deactivate-mark nil))
    (indent-rigidly beg end columns)))

(defun neru-indent ()
  "Indent the selected lines one step."
  (interactive "*")
  (neru-shift-lines (neru-indent-width)))

(defun neru-outdent ()
  "Outdent the lines one step."
  (interactive "*")
  (neru-shift-lines (- (neru-indent-width))))

(defvar-local neru-expansions nil)
(defvar-local neru-expanded nil)

(defun neru-bounds ()
  (if (region-active-p) (cons (region-beginning) (region-end)) (cons (point) (point))))

(defun neru-expand ()
  "Expand the selection to the syntax around it."
  (interactive)
  (let ((bounds (neru-bounds)))
    (unless (equal bounds neru-expanded)
      (setq neru-expansions nil))
    (when-let* (((treesit-parser-list))
                (node (treesit-node-on (car bounds) (cdr bounds))))
      (while (and node
                  (<= (treesit-node-start node) (car bounds))
                  (>= (treesit-node-end node) (cdr bounds))
                  (equal (cons (treesit-node-start node) (treesit-node-end node)) bounds))
        (setq node (treesit-node-parent node)))
      (when node
        (push bounds neru-expansions)
        (setq neru-expanded (cons (treesit-node-start node) (treesit-node-end node)))
        (neru-select (car neru-expanded) (cdr neru-expanded))))))

(defun neru-shrink ()
  "Shrink the selection back."
  (interactive)
  (when (and neru-expansions (equal (neru-bounds) neru-expanded))
    (let ((bounds (pop neru-expansions)))
      (setq neru-expanded bounds)
      (if (= (car bounds) (cdr bounds))
          (progn (deactivate-mark) (goto-char (car bounds)))
        (neru-select (car bounds) (cdr bounds))))))

(defun neru-select-word ()
  (when-let* ((bounds (bounds-of-thing-at-point 'symbol)))
    (neru-select (car bounds) (cdr bounds))))

(defun neru-next-match ()
  "Select the word, then add a cursor on its next match."
  (interactive)
  (if (use-region-p) (mc/mark-next-like-this 1) (neru-select-word)))

(defun neru-every-match ()
  "Put a cursor on every match."
  (interactive)
  (unless (use-region-p) (neru-select-word))
  (when (use-region-p) (mc/mark-all-like-this)))

(defun neru-bracket ()
  "Jump to the matching bracket."
  (interactive "^")
  (cond ((looking-at-p "\\s(") (forward-sexp))
        ((looking-back "\\s)" (1- (point))) (backward-sexp))
        (t (ignore-errors (up-list)))))

(defun neru-find ()
  "Find in this file."
  (interactive)
  (let ((text (neru-selected-text)))
    (when text (goto-char (region-beginning)))
    (deactivate-mark)
    (isearch-forward nil t)
    (when text (isearch-yank-string text))))

(defun neru-find-close ()
  "Close the search and select the match."
  (interactive)
  (let ((beg isearch-other-end) (end (point)) (found (and isearch-success (not (string-empty-p isearch-string)))))
    (isearch-exit)
    (when (and beg found) (neru-select (min beg end) (max beg end)))))

(defun neru-find-all ()
  "Put a cursor on every match of the search."
  (interactive)
  (neru-find-close)
  (when (use-region-p) (mc/mark-all-like-this)))

(defun neru-find-step (forward)
  (unless (string-empty-p isearch-string)
    (let* ((case-fold-search t)
           (text isearch-string)
           (from (if (use-region-p) (if forward (region-end) (region-beginning)) (point)))
           (search (if forward #'search-forward #'search-backward))
           (hit (or (save-excursion (goto-char from) (funcall search text nil t))
                    (save-excursion (goto-char (if forward (point-min) (point-max))) (funcall search text nil t)))))
      (if hit (neru-select (match-beginning 0) (match-end 0)) (message "No results")))))

(defun neru-find-next ()
  "Go to the next match of the last search."
  (interactive)
  (neru-find-step t))

(defun neru-find-previous ()
  "Go to the previous match of the last search."
  (interactive)
  (neru-find-step nil))

(defun neru-replace ()
  "Find and replace in this file."
  (interactive "*")
  (let* ((from (read-string "Find: " (neru-selected-text)))
         (to (read-string (format "Replace %s with: " from))))
    (deactivate-mark)
    (perform-replace from to t nil nil nil nil (point-min) (point-max))))

(defun neru-find-project ()
  "Find in the project."
  (interactive)
  (consult-ripgrep nil (neru-selected-text)))

(defun neru-replace-project ()
  "Find and replace in the project."
  (interactive)
  (let* ((from (read-string "Find in project: " (neru-selected-text)))
         (to (read-string (format "Replace %s with: " from))))
    (project-query-replace-regexp (regexp-quote from) (string-replace "\\" "\\\\" to))))

(defun neru-quick-open ()
  "Open a file of the project."
  (interactive)
  (let ((folder default-directory))
    (neru-leave-side)
    (let ((default-directory folder))
      (if (project-current) (project-find-file) (consult-fd)))))

(defun neru-settings ()
  "Open a file of this Emacs config."
  (interactive)
  (consult-fd (file-truename (locate-user-emacs-file "lisp/" (expand-file-name "emacs/" (or (getenv "XDG_CONFIG_HOME") "~/.config"))))))

(defun neru-new-file ()
  "New empty file."
  (interactive)
  (switch-to-buffer (generate-new-buffer "untitled"))
  (text-mode)
  (setq-local buffer-offer-save t)
  (setq buffer-auto-save-file-name
        (expand-file-name (format-time-string "untitled-%Y%m%d-%H%M%S-%3N") neru-recovery-dir)))

(defvar neru-closed nil)

(defun neru-remember-closed ()
  (when buffer-file-name
    (setq neru-closed (cons buffer-file-name (delete buffer-file-name neru-closed)))))
(add-hook 'kill-buffer-hook #'neru-remember-closed)

(defun neru-reopen ()
  "Reopen the last closed file."
  (interactive)
  (let ((file (pop neru-closed)))
    (while (and file (or (find-buffer-visiting file) (not (file-exists-p file))))
      (setq file (pop neru-closed)))
    (if file (find-file file) (message "No closed file"))))

(defun neru-side-window-p (window)
  (window-parameter window 'window-side))

(defun neru-editor-windows ()
  (seq-remove #'neru-side-window-p (window-list nil 'nomini (frame-first-window))))

(defun neru-leave-side ()
  "From a side tree, go to the last used editor window: a file opened there would split it."
  (when (neru-side-window-p (selected-window))
    (when-let* ((windows (neru-editor-windows)))
      (select-window (car (sort windows (lambda (a b) (> (window-use-time a) (window-use-time b)))))))))

(defun neru-ask-discard ()
  (when (and (not buffer-file-name) buffer-offer-save (buffer-modified-p) (> (buffer-size) 0))
    (when (y-or-n-p "Save this file? ")
      (save-buffer)))
  t)
(add-hook 'kill-buffer-query-functions #'neru-ask-discard)

(defun neru-close ()
  "Close the file, or the tool in this window."
  (interactive)
  (cond ((or (neru-side-window-p (selected-window)) (derived-mode-p 'special-mode 'dired-mode 'magit-mode))
         (let ((quit (key-binding "q")))
           (if (and quit (commandp quit) (not (eq quit 'self-insert-command)))
               (call-interactively quit)
             (quit-window))))
        ((and (cdr (get-buffer-window-list nil nil (selected-frame))) (cdr (neru-editor-windows)))
         (delete-window))
        (t (kill-current-buffer))))

(defun neru-file-buffers ()
  (seq-filter (lambda (buf) (or (neru-file-buffer-p buf) (buffer-local-value 'buffer-offer-save buf)))
              (buffer-list (selected-frame))))

(defun neru-close-all ()
  "Close every file."
  (interactive)
  (save-some-buffers)
  (mapc #'kill-buffer (neru-file-buffers)))

(defvar neru-recent-ring nil)
(defvar neru-recent-index 0)
(defvar neru-recent-time 0)

(defun neru-recent-step (step)
  (unless (and (memq last-command '(neru-recent-next neru-recent-previous))
               (< (- (float-time) neru-recent-time) 1))
    (switch-to-buffer (current-buffer))
    (setq neru-recent-ring (cons (current-buffer) (remq (current-buffer) (neru-file-buffers)))
          neru-recent-index 0))
  (setq neru-recent-time (float-time)
        neru-recent-ring (seq-filter #'buffer-live-p neru-recent-ring)
        neru-recent-index (mod (+ neru-recent-index step) (length neru-recent-ring)))
  (switch-to-buffer (nth neru-recent-index neru-recent-ring) t))

(defun neru-recent-next ()
  "Go to the file used before this one."
  (interactive)
  (neru-recent-step 1))

(defun neru-recent-previous ()
  "Go back through the recent files."
  (interactive)
  (neru-recent-step -1))

(defun neru-file-step (step)
  (let* ((files (sort (neru-file-buffers) :key #'buffer-name))
         (at (seq-position files (current-buffer))))
    (when files
      (switch-to-buffer (nth (if at (mod (+ at step) (length files)) 0) files)))))

(defun neru-file-next ()
  "Go to the next open file."
  (interactive)
  (neru-file-step 1))

(defun neru-file-previous ()
  "Go to the previous open file."
  (interactive)
  (neru-file-step -1))

(defun neru-split-here ()
  "Split the editor."
  (interactive)
  (select-window (split-window-right)))

(defun neru-group (n)
  (let ((windows (neru-editor-windows)))
    (cond ((nth (1- n) windows) (select-window (nth (1- n) windows)))
          ((= n (1+ (length windows)))
           (select-window (car (last windows)))
           (neru-split-here)))))

(defun neru-group-1 () "Go to the first split." (interactive) (neru-group 1))
(defun neru-group-2 () "Go to the second split." (interactive) (neru-group 2))
(defun neru-group-3 () "Go to the third split." (interactive) (neru-group 3))

(defun neru-tree-focus ()
  "Go to the file tree."
  (interactive)
  (if-let* ((window (dirvish-side--session-visible-p)))
      (select-window window)
    (dirvish-side)))

(defun neru-copy-path ()
  "Copy the path of the file."
  (interactive)
  (when-let* ((path (or buffer-file-name default-directory)))
    (kill-new (expand-file-name path))
    (message "%s" path)))

(defun neru-save-all ()
  "Save every file."
  (interactive)
  (save-some-buffers t))

(defun neru-format ()
  "Format the file."
  (interactive "*")
  (cond ((ignore-errors (apheleia--get-formatters))
         (call-interactively #'apheleia-format-buffer))
        ((and (fboundp 'eglot-managed-p) (eglot-managed-p)) (eglot-format-buffer))
        (t (indent-region (point-min) (point-max)))))

(defun neru-preview ()
  "Preview the document beside the editor."
  (interactive)
  (cond ((derived-mode-p 'typst-ts-mode) (typst-preview-mode 'toggle))
        ((derived-mode-p 'markdown-mode) (neru-read))
        (t (message "No preview for this file"))))

(defun neru-click-definition (event)
  "Go to the definition of what was clicked."
  (interactive "e")
  (mouse-set-point event)
  (call-interactively #'xref-find-definitions))

(defun neru-escape ()
  "Close the popup, the extra cursors or the selection."
  (interactive)
  (cond (completion-in-region-mode (corfu-quit))
        ((bound-and-true-p multiple-cursors-mode) (multiple-cursors-mode 0))
        ((region-active-p) (deactivate-mark))
        ((and (eq (window-parameter nil 'window-side) 'bottom) (not (get-buffer-process (current-buffer))))
         (quit-window))
        ((and (fboundp 'eldoc-box-quit-frame) (bound-and-true-p eldoc-box--frame)
              (frame-visible-p eldoc-box--frame))
         (eldoc-box-quit-frame))
        ((> (minibuffer-depth) 0) (abort-minibuffers))))

(provide 'neru-edit)
