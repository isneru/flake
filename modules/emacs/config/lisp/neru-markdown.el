;;; -*- lexical-binding: t -*-

(require 'markdown-mode)

(setq markdown-list-item-bullets '("-" "*" "+")
      markdown-hide-urls t
      markdown-enable-math t
      markdown-display-remote-images t
      markdown-max-image-size '(900 . 700))

(defvar neru-md-width 100)
(defvar neru-md-cache (expand-file-name "emacs/md-render/" (or (getenv "XDG_CACHE_HOME") "~/.cache")))
(defvar neru-md-pending (make-hash-table :test #'equal))
(defvar-local neru-md-line nil)
(defvar-local neru-md-saved nil)
(defvar-local neru-md-timer nil)
(defvar-local neru-md-numbers nil)

(defun neru-md--glyph (s)
  (propertize s 'face `(:family ,(alist-get 'mono neru-fonts) :inherit markdown-gfm-checkbox-face)))

(defun neru-md--checkbox ()
  (put-text-property (match-beginning 1) (match-end 2) 'display
                     (neru-md--glyph (neru-lucide (if (equal (match-string 2) "[ ]") "square" "square-check"))))
  nil)

(defun neru-md--table ()
  (let* ((beg (match-beginning 0)) (end (match-end 0))
         (sep (string-match-p "\\`[ \t]*|[-:| \t]+|[ \t]*\\'" (match-string 0)))
         (first (save-excursion (goto-char beg) (skip-chars-forward " \t") (point)))
         (last (save-excursion (goto-char end) (skip-chars-backward " \t") (1- (point)))))
    (save-excursion
      (goto-char (if sep first beg))
      (while (re-search-forward (if sep "[-:| \t]" "|") (if sep (1+ last) end) t)
        (let ((at (match-beginning 0)))
          (put-text-property at (1+ at) 'display
                             (copy-sequence
                              (cond ((not (eq (char-after at) ?|)) "─")
                                    ((not sep) "│")
                                    ((= at first) "├")
                                    ((= at last) "┤")
                                    (t "┼"))))))))
  nil)

(defconst neru-md-callout-re
  "^[ \t]*>[ \t]*\\(\\[!\\([[:alnum:]_-]+\\)\\][+-]?[ \t]*\\)\\(.*\\)$")

(defconst neru-md-callouts
  '(("def" blue "book" "Definição") ("steps" accent "list-ordered" "Passos")
    ("vs" accent "columns-2" "Comparação") ("cards" fgDim "layout-grid" "Conceitos")
    ("warn" warning "triangle-alert" "Atenção") ("formula" yellow "calculator" "Fórmula")
    ("timeline" green "clock-3" "Linha temporal") ("q" magenta "circle-question-mark" "Pergunta")
    ("note" blue "pencil") ("abstract" cyan "clipboard-list") ("summary" cyan "clipboard-list") ("tldr" cyan "clipboard-list")
    ("info" blue "info") ("todo" blue "circle-check")
    ("tip" cyan "flame") ("hint" cyan "flame") ("important" cyan "flame")
    ("success" green "check") ("check" green "check") ("done" green "check")
    ("question" yellow "circle-question-mark") ("help" yellow "circle-question-mark") ("faq" yellow "circle-question-mark")
    ("warning" warning "triangle-alert") ("caution" warning "triangle-alert") ("attention" warning "triangle-alert")
    ("failure" red "x") ("fail" red "x") ("missing" red "x")
    ("danger" error "zap") ("error" error "zap") ("bug" red "bug")
    ("example" magenta "list") ("quote" fgMuted "quote") ("cite" fgMuted "quote")))

(defun neru-md--unquote (beg end)
  (let ((pos beg))
    (while (< pos end)
      (let ((next (next-single-property-change pos 'face nil end))
            (face (get-text-property pos 'face)))
        (cond ((eq face 'markdown-blockquote-face) (put-text-property pos next 'face nil))
              ((and (consp face) (memq 'markdown-blockquote-face face))
               (put-text-property pos next 'face (remq 'markdown-blockquote-face face))))
        (setq pos next)))))

(defun neru-md--callout ()
  (let* ((beg (match-beginning 0)) (end (match-end 0))
         (head (save-excursion
                 (goto-char beg)
                 (while (and (zerop (forward-line -1)) (looking-at-p "^[ \t]*>")))
                 (unless (looking-at-p "^[ \t]*>") (forward-line 1))
                 (point)))
         (found (save-excursion
                  (goto-char head)
                  (when (looking-at neru-md-callout-re)
                    (list (downcase (match-string-no-properties 2))
                          (match-beginning 1) (match-end 1) (match-beginning 3) (match-end 3))))))
    (when found
      (pcase-let* ((`(,type ,mb ,me ,tb ,te) found)
                   (spec (or (assoc type neru-md-callouts) (assoc "note" neru-md-callouts)))
                   (colour (neru-c (nth 1 spec)))
                   (fill (neru-c 'bgDim))
                   (ink (if (member type '("def" "q")) (neru-c 'fg) colour)))
        (neru-md--unquote beg end)
        (font-lock-append-text-property beg (min (point-max) (1+ end)) 'face
                                        `(:background ,fill :extend t))
        (save-excursion
          (goto-char beg)
          (when (re-search-forward ">" end t)
            (put-text-property (match-beginning 0) (match-end 0) 'face
                               `(:foreground ,colour :background ,fill))))
        (when (= beg head)
          (let ((icon (propertize (concat (neru-lucide (nth 2 spec)) " ") 'face
                                  `(:foreground ,colour :background ,fill
                                    :family ,(alist-get 'mono neru-fonts)))))
            (remove-text-properties mb te '(invisible nil))
            (put-text-property mb me 'display
                               (if (< tb te)
                                   icon
                                 (concat icon (propertize (or (nth 3 spec) (capitalize type)) 'face
                                                          `(:foreground ,ink :background ,fill :weight bold)))))
            (when (< tb te)
              (font-lock-prepend-text-property tb te 'face `(:foreground ,ink :weight bold))))))))
  nil)

(defvar neru-md-keywords
  '(("^[ \t]*\\([-*+]\\|[0-9]+[.)]\\)[ \t]+\\(\\[[ xX]\\]\\)" (0 (neru-md--checkbox)))
    ("^[ \t]*|.*|[ \t]*$" (0 (neru-md--table)))
    ("^[ \t]*>.*$" (0 (neru-md--callout)))))

(defconst neru-md-hidden '(invisible display composition))

(defun neru-md--strip (b e)
  (let ((pos b) saved)
    (while (< pos e)
      (let ((next (next-property-change pos nil e))
            (props (cl-loop for p in neru-md-hidden
                            for v = (get-text-property pos p)
                            when v append (list p v))))
        (when props (push (list pos next props) saved))
        (setq pos next)))
    (when saved
      (with-silent-modifications
        (remove-list-of-text-properties b e neru-md-hidden)))
    saved))

(defun neru-md--line-end ()
  (min (point-max) (1+ (cdr neru-md-line))))

(defun neru-md--reveal (beg end)
  (when (and neru-md-mode neru-md-line)
    (let ((b (max beg (car neru-md-line))) (e (min end (neru-md--line-end))))
      (when (< b e)
        (let ((saved (neru-md--strip b e)))
          (setq neru-md-saved
                (cons (buffer-chars-modified-tick)
                      (append saved (seq-remove (lambda (s) (and (>= (car s) b) (< (car s) e)))
                                                (cdr neru-md-saved)))))))))
  nil)

(defun neru-md--restore ()
  (when neru-md-line
    (if (and neru-md-saved (= (car neru-md-saved) (buffer-chars-modified-tick)))
        (with-silent-modifications
          (dolist (s (cdr neru-md-saved))
            (add-text-properties (nth 0 s) (nth 1 s) (nth 2 s))))
      (font-lock-flush (max (point-min) (car neru-md-line)) (neru-md--line-end))))
  (setq neru-md-saved nil))

(defun neru-md--track ()
  (let ((line (cons (line-beginning-position) (line-end-position))))
    (unless (equal line neru-md-line)
      (neru-md--restore)
      (setq neru-md-line line
            neru-md-saved (cons (buffer-chars-modified-tick)
                                (neru-md--strip (car line) (neru-md--line-end))))))
  (dolist (ov (overlays-in (point-min) (point-max)))
    (when (overlay-get ov 'neru-md)
      (let* ((inside (and (>= (point) (overlay-start ov)) (<= (point) (overlay-end ov))))
             (img (unless inside (overlay-get ov 'neru-md-image))))
        (unless (eq img (overlay-get ov 'display))
          (overlay-put ov 'display img)
          (overlay-put ov 'before-string (unless inside (overlay-get ov 'neru-md-pad))))))))

(defun neru-md--scale (kind)
  (pcase kind
    ((or "math" "typst") (/ (alist-get 'size neru-fonts) 40.0))
    ("mermaid" 0.5)
    (_ 1.0)))

(defun neru-md--inks ()
  (mapconcat (lambda (k) (format "#let %s = rgb(\"%s\")\n" (car k) (neru-c (cdr k))))
             '((fg . fg) (muted . fgMuted) (accent . accent) (red . red) (green . green)
               (yellow . yellow) (blue . blue) (magenta . magenta) (cyan . cyan))
             ""))

(defun neru-md--render (kind src)
  (when (equal kind "typst") (setq src (concat (neru-md--inks) src)))
  (let* ((color (neru-c 'fg))
         (key (sha1 (format "%s\0%s\0%s\0%s" (file-truename (or (executable-find "system-manager") ""))
                            kind color src)))
         (png (expand-file-name (concat key ".png") neru-md-cache))
         (err (expand-file-name (concat key ".err") neru-md-cache)))
    (cond
     ((file-exists-p png) png)
     ((or (file-exists-p err) (gethash key neru-md-pending)) nil)
     (t
      (make-directory neru-md-cache t)
      (let ((file (expand-file-name (concat key ".src") neru-md-cache))
            (log (generate-new-buffer " *md-render*")))
        (with-temp-file file (insert src))
        (puthash key t neru-md-pending)
        (make-process
         :name "md-render" :buffer log :noquery t
         :command (list "system-manager" "render" kind file png color "1")
         :sentinel (lambda (proc _)
                     (unless (process-live-p proc)
                       (remhash key neru-md-pending)
                       (unless (and (zerop (process-exit-status proc)) (file-exists-p png))
                         (with-current-buffer log (write-region nil nil err nil 'silent)))
                       (kill-buffer log)
                       (neru-md-refresh-all)))))
      nil))))

(defun neru-md--code-p (pos)
  (save-excursion
    (goto-char pos)
    (or (markdown-code-block-at-point-p) (markdown-inline-code-at-point-p))))

(defun neru-md--regions ()
  (let (out)
    (save-excursion
      (goto-char (point-min))
      (while (re-search-forward "^[ \t]*\\(```+\\|~~~+\\)[ \t]*{?\\(mermaid\\|plantuml\\|puml\\|uml\\|math\\|typst\\)\\b.*\n" nil t)
        (let ((beg (match-beginning 0)) (body (match-end 0))
              (kind (pcase (match-string-no-properties 2) ((or "puml" "uml") "plantuml") (k k)))
              (fence (regexp-quote (match-string 1))))
          (when (re-search-forward (concat "^[ \t]*" fence "[ \t]*$") nil t)
            (push (list kind beg (match-end 0) (buffer-substring-no-properties body (match-beginning 0)) t) out))))
      (goto-char (point-min))
      (while (re-search-forward "\\$\\$\\|^[ \t]*\\\\begin{\\([a-z]+\\*?\\)}" nil t)
        (let ((beg (match-beginning 0)) (env (match-string 1)))
          (unless (or (neru-md--code-p beg) (seq-some (lambda (r) (and (>= beg (nth 1 r)) (< beg (nth 2 r)))) out))
            (if env
                (when (search-forward (format "\\end{%s}" env) nil t)
                  (push (list "math" (save-excursion (goto-char beg) (skip-chars-forward " \t") (point)) (point)
                              (buffer-substring-no-properties beg (point)) t)
                        out))
              (when (search-forward "$$" nil t)
                (push (list "math" beg (point) (buffer-substring-no-properties (+ beg 2) (- (point) 2)) t) out))))))
      (goto-char (point-min))
      (while (re-search-forward "\\(?:^\\|[^\\\\$]\\)\\(\\$\\([^ $\n]\\(?:[^$\n]*[^ $\n]\\)?\\)\\$\\)\\(?:[^0-9$]\\|$\\)" nil t)
        (let ((beg (match-beginning 1)) (end (match-end 1)) (src (match-string-no-properties 2)))
          (goto-char end)
          (unless (or (neru-md--code-p beg) (seq-some (lambda (r) (and (>= beg (nth 1 r)) (< beg (nth 2 r)))) out))
            (push (list "math" beg end src nil) out)))))
    out))

(defun neru-md-refresh ()
  (when (and neru-md-mode (display-graphic-p))
    (remove-overlays (point-min) (point-max) 'neru-md t)
    (dolist (r (neru-md--regions))
      (pcase-let ((`(,kind ,beg ,end ,src ,block) r))
        (when-let* ((png (neru-md--render kind src)))
          (let* ((scale (* (neru-md--scale kind) (if (and block (equal kind "math")) 1.15 1.0)))
                 (img (create-image png 'png nil :scale scale :ascent 'center
                                    :max-width (* neru-md-width (frame-char-width))))
                 (ov (make-overlay beg end nil t nil)))
            (overlay-put ov 'neru-md t)
            (overlay-put ov 'evaporate t)
            (overlay-put ov 'neru-md-image img)
            (when block
              (overlay-put ov 'neru-md-pad
                           (propertize " " 'display `(space :align-to (- center (,(/ (car (image-size img t)) 2)))))))))))
    (neru-md--track)))

(defun neru-md-refresh-all ()
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (when neru-md-mode (neru-md-refresh)))))

(defun neru-md--retheme ()
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (when neru-md-mode (font-lock-flush))))
  (neru-md-refresh-all))

(defun neru-md--changed (&rest _)
  (when (timerp neru-md-timer) (cancel-timer neru-md-timer))
  (setq neru-md-timer
        (run-with-idle-timer 0.4 nil (let ((buf (current-buffer)))
                                       (lambda () (when (buffer-live-p buf)
                                                    (with-current-buffer buf (neru-md-refresh))))))))

(defun neru-md--margins (&optional win)
  (dolist (w (if (windowp win) (list win) (get-buffer-window-list nil nil t)))
    (when (eq (window-buffer w) (current-buffer))
      (let ((side (if neru-md-mode (max 0 (/ (- (window-total-width w) neru-md-width) 2)) 0)))
        (set-window-parameter w 'neru-md neru-md-mode)
        (set-window-margins w side side)))))

(defun neru-md--release (frame)
  (dolist (w (window-list frame 'never))
    (when (and (window-parameter w 'neru-md)
               (not (buffer-local-value 'neru-md-mode (window-buffer w))))
      (set-window-parameter w 'neru-md nil)
      (set-window-margins w 0 0))))

(add-hook 'window-buffer-change-functions #'neru-md--release)

(define-minor-mode neru-md-mode
  "Render markdown in place."
  :lighter nil
  (if neru-md-mode
      (progn
        (setq neru-md-numbers (bound-and-true-p display-line-numbers-mode)
              neru-md-line (cons (line-beginning-position) (line-end-position))
              neru-md-saved nil)
        (display-line-numbers-mode -1)
        (when (bound-and-true-p blamer-mode) (blamer-mode -1))
        (markdown-toggle-markup-hiding 1)
        (variable-pitch-mode 1)
        (visual-line-mode 1)
        (font-lock-add-keywords nil neru-md-keywords t)
        (add-hook 'jit-lock-functions #'neru-md--reveal 90 t)
        (add-hook 'post-command-hook #'neru-md--track nil t)
        (add-hook 'after-change-functions #'neru-md--changed nil t)
        (add-hook 'window-size-change-functions #'neru-md--margins nil t)
        (add-hook 'window-buffer-change-functions #'neru-md--margins nil t)
        (when (display-graphic-p) (markdown-display-inline-images))
        (neru-md--margins)
        (neru-md-refresh))
    (setq neru-md-line nil neru-md-saved nil)
    (markdown-toggle-markup-hiding -1)
    (variable-pitch-mode -1)
    (visual-line-mode -1)
    (font-lock-remove-keywords nil neru-md-keywords)
    (remove-hook 'jit-lock-functions #'neru-md--reveal t)
    (remove-hook 'post-command-hook #'neru-md--track t)
    (remove-hook 'after-change-functions #'neru-md--changed t)
    (remove-hook 'window-size-change-functions #'neru-md--margins t)
    (remove-hook 'window-buffer-change-functions #'neru-md--margins t)
    (markdown-remove-inline-images)
    (remove-overlays (point-min) (point-max) 'neru-md t)
    (neru-md--margins)
    (when neru-md-numbers (display-line-numbers-mode 1))
    (when buffer-file-name (blamer-mode 1)))
  (font-lock-flush))

(defun neru-md--quiet (fn &rest args)
  (let ((inhibit-message t) (message-log-max nil))
    (apply fn args)))

(advice-add 'markdown-fontify-code-block-natively :around #'neru-md--quiet)
(add-hook 'markdown-mode-hook #'neru-md-mode)
(add-hook 'neru-theme-hook #'neru-md--retheme)

(provide 'neru-markdown)
