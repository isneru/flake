;;; -*- lexical-binding: t -*-

(defun neru-read-source ()
  (if (and buffer-file-name (not (buffer-modified-p)))
      buffer-file-name
    (let ((copy (expand-file-name (if buffer-file-name (file-name-nondirectory buffer-file-name) "scratch.md")
                                  (make-temp-file "md-read" t))))
      (write-region nil nil copy nil 'silent)
      copy)))

(defun neru-read ()
  (interactive)
  (make-process :name "md-read" :command (list "kitty" "md-read" (neru-read-source))
                :noquery t :buffer nil :connection-type 'pipe))

(defun neru-read-pdf ()
  (let ((file buffer-file-name)
        (buf (current-buffer)))
    (make-process :name "zathura" :command (list "zathura" file) :noquery t :buffer nil)
    (run-at-time 0 nil (lambda () (when (buffer-live-p buf) (kill-buffer buf))))))

(add-to-list 'auto-mode-alist '("\\.pdf\\'" . neru-read-pdf))

(provide 'neru-read)
