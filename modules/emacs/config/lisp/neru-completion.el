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

(provide 'neru-completion)
