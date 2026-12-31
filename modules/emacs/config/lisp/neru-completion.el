;;; -*- lexical-binding: t -*-

(setq enable-recursive-minibuffers t
      read-file-name-completion-ignore-case t
      read-buffer-completion-ignore-case t
      completion-ignore-case t
      completion-styles '(orderless basic)
      completion-category-defaults nil
      completion-category-overrides '((file (styles partial-completion orderless)))
      vertico-count 14
      vertico-cycle t
      vertico-resize nil)

(vertico-mode 1)
(marginalia-mode 1)
(nerd-icons-completion-mode 1)
(add-hook 'marginalia-mode-hook #'nerd-icons-completion-marginalia-setup)

(defun neru-popup-size (_buffer)
  (let ((width (min 100 (- (frame-width) 4))))
    (list :width width :min-width width :min-height 1 :max-height (1+ vertico-count))))

(defun neru-popup-top (info)
  (cons (/ (- (plist-get info :parent-frame-width) (plist-get info :posframe-width)) 2)
        (plist-get info :font-height)))

(defun neru-popup-show ()
  (when (minibufferp)
    (setq vertico-posframe--buffer (current-buffer))
    (vertico-posframe--handle-minibuffer-window)
    (vertico-posframe--show (current-buffer) (point))))

(defun neru-popup-plain ()
  (when (and (vertico-posframe-mode-workable-p) (not (bound-and-true-p vertico--input)))
    (setq-local line-prefix " ")
    (add-hook 'post-command-hook #'neru-popup-show 90 t)
    (add-hook 'minibuffer-exit-hook #'vertico-posframe--minibuffer-exit-hook nil t)
    (neru-popup-show)))

(defun neru-popup-cursor (buffer &rest _)
  (with-current-buffer buffer
    (setq-local cursor-type 'bar
                cursor-in-non-selected-windows 'bar)))

(defun neru-popup-focus ()
  (when-let* ((parent (frame-parent)))
    (redirect-frame-focus parent (selected-frame))))

(defun neru-popup-unfocus ()
  (when-let* (((= (minibuffer-depth) 1)) (parent (frame-parent)))
    (redirect-frame-focus parent nil)))

(defun neru-popup-refocus (&rest _)
  (when-let* ((win (active-minibuffer-window))
              ((eq (frame-parent (window-frame win)) (selected-frame))))
    (select-window win)
    (neru-popup-focus)))

(advice-add 'handle-switch-frame :after #'neru-popup-refocus)
(add-hook 'minibuffer-setup-hook #'neru-popup-focus -90)
(add-hook 'minibuffer-exit-hook #'neru-popup-unfocus)

(defun neru-popup-colors ()
  (setq vertico-posframe-parameters
        `((cursor-color . ,(face-background 'cursor nil t)))))

(when (require 'vertico-posframe nil t)
  (setq vertico-posframe-size-function #'neru-popup-size
        vertico-posframe-poshandler #'neru-popup-top
        vertico-posframe-border-width 1
        vertico-posframe-show-minibuffer-rules nil)
  (setq vertico-count-format '(" %-6s " . "%s/%s"))
  (cl-defmethod vertico--format-candidate :around (cand prefix suffix index start)
    (cl-call-next-method cand (concat " " prefix) suffix index start))
  (advice-add 'posframe-workable-p :override (lambda () (and (not noninteractive) (display-graphic-p))))
  (advice-add 'vertico-posframe--handle-minibuffer-window :before-until #'frame-parent)
  (advice-add 'vertico-posframe--show :after #'neru-popup-cursor)
  (neru-popup-colors)
  (add-hook 'neru-theme-hook #'neru-popup-colors)
  (vertico-posframe-mode 1)
  (add-hook 'minibuffer-setup-hook #'neru-popup-plain 90))

(require 'consult)
(setq consult-narrow-key "<"
      consult-preview-key '(:debounce 0.2 any)
      xref-show-xrefs-function #'consult-xref
      xref-show-definitions-function #'consult-xref
      consult-fd-args '((if (executable-find "fdfind" 'remote) "fdfind" "fd")
                        "--full-path --color=never --hidden --exclude .git"))

(with-eval-after-load 'embark
  (require 'embark-consult))

(setq tab-always-indent 'complete
      text-mode-ispell-word-completion nil
      corfu-auto t
      corfu-auto-delay 0.05
      corfu-auto-prefix 1
      corfu-cycle t
      corfu-preselect 'first
      corfu-preview-current nil
      corfu-count 14
      corfu-max-width 70
      corfu-min-width 30
      corfu-popupinfo-delay '(0.25 . 0.1)
      corfu-popupinfo-max-width 70)

(require 'corfu)
(global-corfu-mode 1)
(corfu-popupinfo-mode 1)
(keymap-set corfu-map "TAB" #'corfu-insert)
(keymap-set corfu-map "<tab>" #'corfu-insert)
(keymap-set corfu-map "<backtab>" #'corfu-previous)
(keymap-set corfu-map "C-SPC" #'corfu-complete)
(keymap-unset corfu-map "RET" t)

(defvar-local neru-ghost-ov nil)

(defun neru-ghost-clear ()
  (when neru-ghost-ov
    (delete-overlay neru-ghost-ov)
    (setq neru-ghost-ov nil)))

(defun neru-ghost-show (&rest _)
  (neru-ghost-clear)
  (pcase completion-in-region--data
    (`(,beg ,end . ,_)
     (when (and (>= corfu--index 0) (= (point) end))
       (let* ((cand (substring-no-properties (nth corfu--index corfu--candidates)))
              (input (buffer-substring-no-properties (+ beg (length corfu--base)) end)))
         (when (and (> (length cand) (length input))
                    (string-prefix-p input cand completion-ignore-case))
           (setq neru-ghost-ov (make-overlay end end nil t t))
           (overlay-put neru-ghost-ov 'priority 1000)
           (overlay-put neru-ghost-ov 'window (selected-window))
           (overlay-put neru-ghost-ov 'after-string
                        (propertize (substring cand (length input)) 'face 'neru-ghost 'cursor 0))))))))

(advice-add 'corfu--exhibit :after #'neru-ghost-show)
(advice-add 'corfu--teardown :before (lambda (&rest _) (neru-ghost-clear)))

(require 'cape)
(setq cape-dabbrev-min-length 4
      cape-dabbrev-check-other-buffers 'some)
(add-hook 'completion-at-point-functions #'cape-dabbrev 20)
(add-hook 'completion-at-point-functions #'cape-file 20)

(defun neru-markdown-capf ()
  (add-hook 'completion-at-point-functions #'cape-tex nil t))
(add-hook 'markdown-mode-hook #'neru-markdown-capf)

(require 'yasnippet)
(require 'yasnippet-capf)
(setq yas-snippet-dirs nil
      yas-prompt-functions '(yas-no-prompt))
(keymap-unset yas-minor-mode-map "TAB" t)
(keymap-unset yas-minor-mode-map "<tab>" t)

(defvar neru-snippet-modes
  '(("javascript" js-ts-mode js-mode) ("typescript" typescript-ts-mode) ("typescriptreact" tsx-ts-mode)
    ("html" html-ts-mode html-mode) ("css" css-ts-mode css-mode) ("scss" scss-mode)
    ("vue" neru-vue-mode) ("svelte" svelte-mode) ("astro" astro-ts-mode)
    ("python" python-ts-mode python-mode) ("lua" lua-ts-mode) ("go" go-ts-mode) ("rust" rust-ts-mode)
    ("c" c-ts-mode) ("cpp" c++-ts-mode) ("java" java-ts-mode) ("sh" bash-ts-mode sh-mode)
    ("markdown" markdown-mode) ("tex" LaTeX-mode) ("nix" nix-ts-mode) ("yaml" yaml-ts-mode)
    ("json" json-ts-mode)))

(defvar neru-snippet-index nil)
(defvar neru-snippet-loaded nil)

(defun neru-snippet-index ()
  (or neru-snippet-index
      (setq neru-snippet-index
            (let ((root (bound-and-true-p neru-nix-friendly-snippets))
                  (index (make-hash-table)))
              (when root
                (let ((package (with-temp-buffer
                                 (insert-file-contents (expand-file-name "package.json" root))
                                 (json-parse-buffer :object-type 'alist :array-type 'list))))
                  (dolist (entry (alist-get 'snippets (alist-get 'contributes package)))
                    (dolist (language (ensure-list (alist-get 'language entry)))
                      (dolist (mode (cdr (assoc language neru-snippet-modes)))
                        (push (expand-file-name (alist-get 'path entry) root) (gethash mode index)))))))
              index))))

(defun neru-snippet-body (body)
  (let ((text (if (stringp body) body (mapconcat #'identity body "\n"))))
    (setq text (replace-regexp-in-string "`" "\\`" text t t))
    (setq text (replace-regexp-in-string "\\${\\([0-9]+\\)|\\([^,|]*\\)[^|]*|}" "${\\1:\\2}" text))
    (setq text (replace-regexp-in-string "\\${TM_FILENAME_BASE}\\|\\$TM_FILENAME_BASE"
                                         "`(file-name-base (or buffer-file-name \"\"))`" text t t))
    (replace-regexp-in-string "\\${TM_FILENAME}\\|\\$TM_FILENAME\\b"
                              "`(file-name-nondirectory (or buffer-file-name \"\"))`" text t t)))

(defun neru-snippet-read (file mode)
  (let ((data (with-temp-buffer
                (insert-file-contents file)
                (json-parse-buffer :object-type 'alist :array-type 'list)))
        templates)
    (pcase-dolist (`(,name . ,snippet) data)
      (let ((body (neru-snippet-body (alist-get 'body snippet))))
        (dolist (key (ensure-list (alist-get 'prefix snippet)))
          (push (list key body (format "%s" name) nil nil nil nil nil (format "%s:%s:%s" file name key))
                templates))))
    (yas-define-snippets mode templates)))

(defun neru-snippet-load ()
  (maphash (lambda (mode files)
             (when (and (derived-mode-p mode) (not (memq mode neru-snippet-loaded)))
               (push mode neru-snippet-loaded)
               (dolist (file files) (neru-snippet-read file mode))))
           (neru-snippet-index)))

(provide 'neru-completion)
