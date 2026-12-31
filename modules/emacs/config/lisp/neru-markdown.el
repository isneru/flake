;;; -*- lexical-binding: t -*-

(require 'markdown-mode)

(setq markdown-list-item-bullets '("-" "*" "+")
      markdown-hide-urls t
      markdown-enable-math t
      markdown-display-remote-images t
      markdown-max-image-size '(900 . 700))

(defvar neru-md-width 100)
(defvar neru-md-gutter 4)
(defvar neru-md-cache (expand-file-name "emacs/md-render/" (or (getenv "XDG_CACHE_HOME") "~/.cache")))
(defvar neru-md-pending (make-hash-table :test #'equal))
(defvar-local neru-md-line nil)
(defvar-local neru-md-saved nil)
(defvar-local neru-md-timer nil)
(defvar-local neru-md-shift '(0))

(defun neru-md--glyph (s)
  (propertize s 'face `(:family ,(alist-get 'mono neru-fonts) :inherit markdown-gfm-checkbox-face)))

(defun neru-md--box (on)
  (let ((size (alist-get 'size neru-fonts)))
    (create-image
     (format "<svg xmlns='http://www.w3.org/2000/svg' width='%s' height='%s'>%s</svg>"
             (+ size 4) size
             (if on
                 (format "<rect width='%s' height='%s' rx='2' fill='%s'/><polyline points='%s,%s %s,%s %s,%s' fill='none' stroke='%s' stroke-width='%s' stroke-linecap='round' stroke-linejoin='round'/>"
                         size size (neru-c 'accent)
                         (* size 0.26) (* size 0.52) (* size 0.42) (* size 0.68) (* size 0.74) (* size 0.34)
                         (neru-c 'bg) (max 1.5 (/ size 7.5)))
               (format "<rect x='0.75' y='0.75' width='%s' height='%s' rx='1.25' fill='none' stroke='%s' stroke-opacity='0.7' stroke-width='1.5'/>"
                       (- size 1.5) (- size 1.5) (neru-c 'fgMuted))))
     'svg t :scale 1 :ascent 'center :mask 'heuristic)))

(defun neru-md--checkbox ()
  (let ((on (not (equal (match-string 2) "[ ]"))))
    (put-text-property (match-beginning 1) (match-end 2) 'display
                       (if (display-graphic-p)
                           (neru-md--box on)
                         (neru-md--glyph (if on "\U000F0132" "\U000F0131")))))
  nil)

(defconst neru-md-callout-re
  "^[ \t]*>[ \t]*\\(\\[!\\([[:alnum:]_-]+\\)\\][+-]?[ \t]*\\)\\(.*\\)$")

(defconst neru-md-callouts
  '(("def" blue #xf02d "Definição") ("steps" accent #xf0cb "Passos")
    ("vs" accent #xf0db "Comparação") ("cards" fgDim #xf009 "Conceitos")
    ("warn" warning #xf071 "Atenção") ("formula" yellow #xf1ec "Fórmula")
    ("timeline" green #xf017 "Linha temporal") ("q" magenta #xf059 "Pergunta")
    ("note" blue #xf03eb) ("abstract" cyan #xf0a38) ("summary" cyan #xf0a38) ("tldr" cyan #xf0a38)
    ("info" blue #xf02fd) ("todo" blue #xf05e1)
    ("tip" cyan #xf0238) ("hint" cyan #xf0238) ("important" cyan #xf0238)
    ("success" green #xf012c) ("check" green #xf012c) ("done" green #xf012c)
    ("question" yellow #xf0625) ("help" yellow #xf0625) ("faq" yellow #xf0625)
    ("warning" warning #xf002a) ("caution" warning #xf002a) ("attention" warning #xf002a)
    ("failure" red #xf0156) ("fail" red #xf0156) ("missing" red #xf0156)
    ("danger" error #xf140b) ("error" error #xf140b) ("bug" red #xf0a30)
    ("example" magenta #xf0279) ("quote" fgMuted #xf027e) ("cite" fgMuted #xf027e)))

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
          (let ((icon (propertize (concat (string (nth 2 spec)) " ") 'face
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
    (when-let* ((row (overlay-get ov 'neru-md-row)))
      (let ((shown (unless (<= (line-beginning-position) (overlay-start ov) (line-end-position))
                       row)))
        (unless (eq shown (overlay-get ov 'before-string))
          (overlay-put ov 'display (and shown ""))
          (overlay-put ov 'before-string shown))))
    (when (overlay-get ov 'neru-md)
      (let* ((inside (and (>= (point) (overlay-start ov)) (<= (point) (overlay-end ov))))
             (img (unless inside (overlay-get ov 'neru-md-image))))
        (unless (eq img (overlay-get ov 'display))
          (overlay-put ov 'display img)
          (overlay-put ov 'before-string (unless inside (overlay-get ov 'neru-md-pad))))))))

(defun neru-md--scale (kind)
  (pcase kind
    ((or "math" "typst" "sketch") (/ (alist-get 'size neru-fonts) 40.0))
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
      (while (re-search-forward "^[ \t]*\\(```+\\|~~~+\\)[ \t]*{?\\(mermaid\\|plantuml\\|puml\\|uml\\|math\\|typst\\|sketch\\)\\b.*\n" nil t)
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

(defconst neru-md-prefix-re "\\(?:[ \t]*>\\)*[ \t]*")
(defconst neru-md-row-re "^.*|.*$")
(defconst neru-md-rule-re
  (concat "^" neru-md-prefix-re
          "\\(?:|[ \t]*:?-+:?[ \t]*\\(?:|[ \t]*:?-+:?[ \t]*\\)*|?"
          "\\|:?-+:?[ \t]*|\\(?:[ \t]*:?-+:?[ \t]*|\\)*\\(?:[ \t]*:?-+:?\\)?\\)[ \t]*$"))
(defconst neru-md-row-pad 5)

(defun neru-md--px (s)
  (if (string-empty-p s) 0 (string-pixel-width s (current-buffer))))

(defun neru-md--faces (pos &optional object)
  (let ((face (get-text-property pos 'face object)))
    (if (keywordp (car-safe face)) (list face) (ensure-list face))))

(defun neru-md--prose (s)
  (dotimes (i (length s))
    (put-text-property i (1+ i) 'face
                       (append (remq 'markdown-table-face (neru-md--faces i s)) '(variable-pitch)) s))
  s)

(defun neru-md--visible (beg end)
  (let ((pos beg) out)
    (while (< pos end)
      (let* ((ov (seq-find (lambda (o) (overlay-get o 'neru-md-image)) (overlays-at pos)))
             (next (if ov (overlay-end ov) (next-property-change pos nil end))))
        (setq next (min end next (if ov end (next-overlay-change pos))))
        (cond
         (ov (let ((img (overlay-get ov 'neru-md-image)))
               (push (propertize "\uFFFC" 'display img) out)))
         ((invisible-p (get-text-property pos 'invisible)))
         ((get-text-property pos 'composition)
          (push (propertize (string (if (consp markdown-url-compose-char)
                                        (car markdown-url-compose-char)
                                      markdown-url-compose-char))
                            'face (get-text-property pos 'face))
                out))
         (t (push (propertize (buffer-substring-no-properties pos next)
                              'face (get-text-property pos 'face))
                  out)))
        (setq pos next)))
    (let ((text (apply #'concat (nreverse out))) (at 0))
      (while (setq at (string-search "\\|" text at))
        (setq text (concat (substring text 0 at) (substring text (1+ at)))))
      (neru-md--prose
       (string-trim (replace-regexp-in-string "[ \t]*<br[ \t]*/?>[ \t]*" "\n" text))))))

(defun neru-md--cells ()
  (let ((end (save-excursion (end-of-line) (skip-chars-backward " \t") (point))) cells)
    (save-excursion
      (looking-at (concat neru-md-prefix-re "|?"))
      (goto-char (match-end 0))
      (let ((beg (point)))
        (while (re-search-forward "|" end t)
          (unless (eq (char-before (1- (point))) ?\\)
            (push (neru-md--visible beg (1- (point))) cells)
            (setq beg (point))))
        (when (< beg end) (push (neru-md--visible beg end) cells))))
    (nreverse cells)))

(defun neru-md--wrap (s width)
  (let ((pos 0) (len (length s)) (line 0) (used 0) lines)
    (while (string-match "[^ ]+" s pos)
      (let* ((b (match-beginning 0)) (e (match-end 0))
             (gap (if (= line b) 0 (neru-md--px (substring s pos b))))
             (word (neru-md--px (substring s b e))))
        (when (and (> (+ used gap word) width) (> used 0))
          (push (substring s line pos) lines)
          (setq line b used 0 gap 0))
        (when (> word width)
          (setq e (1+ b) word (neru-md--px (substring s b e)))
          (let (next)
            (while (and (< e (match-end 0))
                        (<= (setq next (neru-md--px (substring s b (1+ e)))) width))
              (setq e (1+ e) word next))))
        (setq used (+ used gap word) pos e)))
    (when (or (< line len) (null lines)) (push (substring s line) lines))
    (nreverse lines)))

(defun neru-md--fit (widths room)
  (while (> (apply #'+ widths) room)
    (cl-decf (nth (seq-position widths (apply #'max widths)) widths)))
  widths)

(defun neru-md--fill (pos)
  (seq-some (lambda (f) (and (consp f) (plist-get f :extend) (plist-get f :background)))
            (neru-md--faces pos)))

(defun neru-md--at (x &optional height)
  (propertize " " 'display `(space :align-to (,x) ,@(and height `(:height (,height) :ascent 100)))))

(defun neru-md--strut (height bar x off &optional width colour)
  (concat
   (and bar (> off 0)
        (propertize (neru-md--at off height) 'face `(:background ,(neru-c 'bg))))
   (and bar (let ((w (/ (frame-char-width) 2)))
              (propertize " " 'display
                          (create-image (format "P1 %d %d %s" w height (make-string (* w height) ?1))
                                        'pbm t :scale 1 :ascent 100 :foreground bar))))
   (and (or (> (+ x off) 0) (not colour)) (neru-md--at (max 1 (+ x off)) height))
   (and colour (propertize " " 'display `(space :width (,width) :height (,height) :ascent 100)
                           'face `(:background ,colour)))
   (propertize "\n" 'line-height t)))

(defun neru-md--rule (bar x off width colour)
  (concat (neru-md--strut neru-md-row-pad bar x off)
          (neru-md--strut 1 bar x off width colour)
          (neru-md--strut neru-md-row-pad bar x off)))

(defun neru-md--row (cells widths aligns prefix x gap)
  (let ((wrapped (cl-mapcar (lambda (cell width)
                              (mapcan (lambda (line) (neru-md--wrap line width))
                                      (split-string cell "\n")))
                            cells widths)))
    (mapconcat
     (lambda (i)
       (let ((col x))
         (apply #'concat prefix
                (cl-mapcar
                 (lambda (lines width align)
                   (let* ((text (or (nth i lines) ""))
                          (free (if align (max 0 (- width (neru-md--px text))) 0)))
                     (prog1 (concat (neru-md--at (+ col (if (eq align 'center) (/ free 2) free))) text)
                       (setq col (+ col width gap)))))
                 wrapped widths aligns))))
     (number-sequence 0 (1- (apply #'max (mapcar #'length wrapped))))
     "\n")))

(defun neru-md--prefix ()
  (let* ((beg (point))
         (end (progn (looking-at neru-md-prefix-re) (match-end 0)))
         (s (buffer-substring beg end)))
    (set-text-properties 0 (length s) nil s)
    (dotimes (i (length s))
      (dolist (p '(face display))
        (put-text-property i (1+ i) p (get-text-property (+ beg i) p) s)))
    s))

(defun neru-md--overlay (beg end text key fill)
  (let ((ov (make-overlay beg end nil t nil)))
    (add-face-text-property 0 (length text)
                            `(:foreground ,(neru-c 'fg) ,@(and fill `(:background ,fill :extend t))) t text)
    (overlay-put ov 'neru-md-row text)
    (overlay-put ov 'neru-md-key key)
    (overlay-put ov 'evaporate t)
    (dolist (hook '(modification-hooks insert-in-front-hooks insert-behind-hooks))
      (overlay-put ov hook (list (lambda (o &rest _) (delete-overlay o)))))
    ov))

(defun neru-md--table (beg end room off key)
  (let ((gap (* 3 (frame-char-width))) rows prefix fill)
    (with-silent-modifications (font-lock-fontify-region beg end))
    (save-excursion
      (goto-char beg)
      (setq prefix (neru-md--prefix) fill (neru-md--fill (1- (line-end-position))))
      (while (< (point) end)
        (push (list (point) (line-end-position) (neru-md--cells)) rows)
        (forward-line 1)))
    (neru-md--reveal beg end)
    (setq rows (nreverse rows))
    (let* ((count (length (nth 2 (car rows))))
           (x (neru-md--px prefix))
           (bar (when-let* ((at (string-search ">" prefix)))
                  (or (plist-get (seq-find (lambda (f) (and (consp f) (plist-get f :foreground)))
                                           (neru-md--faces at prefix))
                                 :foreground)
                      (face-foreground 'markdown-blockquote-face nil t))))
           (room (- room x (* gap (1- count))))
           aligns widths total)
      (dolist (row rows)
        (setf (nth 2 row) (seq-take (append (nth 2 row) (make-list count "")) count)))
      (dolist (cell (nth 2 (car rows)))
        (add-face-text-property 0 (length cell) 'bold nil cell))
      (setq aligns (mapcar (lambda (c)
                             (cond ((string-match-p "\\`:.*:\\'" c) 'center)
                                   ((string-suffix-p ":" c) 'right)))
                           (nth 2 (nth 1 rows)))
            widths (apply #'cl-mapcar
                          (lambda (&rest col)
                            (1+ (apply #'max (mapcar #'neru-md--px
                                                     (mapcan (lambda (c) (split-string c "\n")) col)))))
                          (mapcar (lambda (r) (nth 2 r)) (cons (car rows) (cddr rows)))))
      (when (>= room (* count gap))
        (neru-md--fit widths room)
        (setq total (+ (apply #'+ widths) (* gap (1- count))))
        (cl-loop
         for (b e cells) in rows for i from 0
         do
         (if (= i 1)
             (overlay-put (neru-md--overlay b (min (point-max) (1+ e))
                                            (neru-md--rule bar x off total (neru-c 'fgMuted)) key fill)
                          'display-line-numbers-disable t)
           (neru-md--overlay b e (neru-md--row cells widths aligns prefix x gap) key fill)
           (when (< 1 i (1- (length rows)))
             (overlay-put (neru-md--overlay e (1+ e)
                                            (concat "\n" (neru-md--rule bar x off total (neru-c 'border))) key fill)
                          'display-line-numbers-disable t))))))))

(defun neru-md--numbers (w &optional pixels)
  (if display-line-numbers
      (with-selected-window w
        (if pixels (line-number-display-width t) (+ 2 (line-number-display-width))))
    0))

(defun neru-md--room ()
  (apply #'min (* neru-md-width (frame-char-width))
         (mapcar (lambda (w) (- (window-body-width w t) (neru-md--numbers w t) (frame-char-width)))
                 (get-buffer-window-list nil nil t))))

(defun neru-md--drop-rows ()
  (dolist (o (overlays-in (point-min) (point-max)))
    (when (overlay-get o 'neru-md-row) (delete-overlay o))))

(defun neru-md--tables ()
  (let ((room (neru-md--room))
        (off (if-let* ((w (get-buffer-window nil t))) (neru-md--numbers w t) 0))
        (unit (neru-md--px (propertize "0" 'face 'variable-pitch))) live)
    (setq neru-md-shift (list (/ off 2)))
    (save-excursion
      (goto-char (point-min))
      (while (re-search-forward neru-md-row-re nil t)
        (let ((beg (line-beginning-position)) (rows 1))
          (forward-line 1)
          (when (and (looking-at-p neru-md-rule-re)
                     (not (neru-md--code-p beg))
                     (= (length (neru-md--cells))
                        (length (save-excursion (goto-char beg) (neru-md--cells)))))
            (while (and (not (eobp)) (looking-at-p neru-md-row-re))
              (cl-incf rows)
              (forward-line 1))
            (let* ((end (if (bolp) (1- (point)) (point)))
                   (key (list (buffer-substring-no-properties beg end) room off unit
                              (seq-keep (lambda (o) (plist-get (cdr (overlay-get o 'neru-md-image)) :file))
                                        (overlays-in beg end))))
                   (old (seq-filter (lambda (o) (overlay-get o 'neru-md-row)) (overlays-in beg end))))
              (unless (and (= (length old) (+ rows (max 0 (- rows 3))))
                           (seq-every-p (lambda (o) (equal (overlay-get o 'neru-md-key) key)) old))
                (mapc #'delete-overlay old)
                (neru-md--table beg end room off key))
              (setq live (nconc (seq-filter (lambda (o) (overlay-get o 'neru-md-row))
                                            (overlays-in beg end))
                                live)))))))
    (dolist (o (overlays-in (point-min) (point-max)))
      (when (and (overlay-get o 'neru-md-row) (not (memq o live)))
        (delete-overlay o)))))

(defun neru-md-refresh ()
  (when neru-md-mode
    (remove-overlays (point-min) (point-max) 'neru-md t)
    (dolist (r (and (display-graphic-p) (neru-md--regions)))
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
                           (propertize " " 'display `(space :align-to (- center (,(/ (car (image-size img t)) 2)) neru-md-shift)))))))))
    (when (display-graphic-p) (neru-md--tables))
    (neru-md--track)))

(defun neru-md-refresh-all ()
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (when neru-md-mode (neru-md-refresh)))))

(defun neru-md--retheme ()
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (when neru-md-mode
        (neru-md--drop-rows)
        (font-lock-flush))))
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
      (let ((side (if neru-md-mode (max neru-md-gutter (/ (- (window-total-width w) neru-md-width) 2)) 0)))
        (set-window-parameter w 'neru-md neru-md-mode)
        (set-window-margins w (max 0 (- side (neru-md--numbers w))) side))))
  (when (and neru-md-mode (display-graphic-p))
    (neru-md--tables)
    (neru-md--track)))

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
        (setq neru-md-line (cons (line-beginning-position) (line-end-position))
              neru-md-saved nil)
        (when (bound-and-true-p blamer-mode) (blamer-mode -1))
        (markdown-toggle-markup-hiding 1)
        (variable-pitch-mode 1)
        (setq-local cursor-type 'bar)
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
    (kill-local-variable 'cursor-type)
    (visual-line-mode -1)
    (font-lock-remove-keywords nil neru-md-keywords)
    (remove-hook 'jit-lock-functions #'neru-md--reveal t)
    (remove-hook 'post-command-hook #'neru-md--track t)
    (remove-hook 'after-change-functions #'neru-md--changed t)
    (remove-hook 'window-size-change-functions #'neru-md--margins t)
    (remove-hook 'window-buffer-change-functions #'neru-md--margins t)
    (markdown-remove-inline-images)
    (remove-overlays (point-min) (point-max) 'neru-md t)
    (neru-md--drop-rows)
    (neru-md--margins)
    (when buffer-file-name (blamer-mode 1)))
  (font-lock-flush))

(defun neru-md--quiet (fn &rest args)
  (let ((inhibit-message t) (message-log-max nil))
    (apply fn args)))

(advice-add 'markdown-fontify-code-block-natively :around #'neru-md--quiet)
(add-hook 'markdown-mode-hook #'neru-md-mode)
(add-hook 'neru-theme-hook #'neru-md--retheme)

(provide 'neru-markdown)
