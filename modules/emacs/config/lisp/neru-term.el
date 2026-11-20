;;; -*- lexical-binding: t -*-

(require 'eat)
(setq eat-kill-buffer-on-exit t
      eat-enable-mouse t)

(defvar neru-term nil)

(defun neru-term-alive ()
  (and (buffer-live-p neru-term)
       (get-buffer-process neru-term)))

(defun neru-term-editor-window ()
  (let ((side (lambda (w) (window-parameter w 'window-side))))
    (cond ((not (funcall side (selected-window))) (selected-window))
          ((seq-find (lambda (w) (not (funcall side w))) (window-list)))
          (t (selected-window)))))

(defun neru-term-toggle ()
  (interactive)
  (let ((win (neru-term-editor-window)))
    (select-window win)
    (if (eq (window-buffer win) neru-term)
        (let ((prev (window-parameter win 'neru-term-prev)))
          (switch-to-buffer
           (if (and (buffer-live-p prev) (not (eq prev neru-term))) prev (other-buffer neru-term t))))
      (set-window-parameter win 'neru-term-prev (window-buffer win))
      (if (neru-term-alive)
          (switch-to-buffer neru-term)
        (setq neru-term (let ((eat-buffer-name "*term*")) (eat nil t)))))))

(keymap-set eat-semi-char-mode-map "C-\\" #'neru-term-toggle)

(provide 'neru-term)
