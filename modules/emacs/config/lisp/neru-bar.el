;;; -*- lexical-binding: t -*-

(require 'json)
(require 'server)
(require 'posframe)

(defvar neru-bar-path nil)
(defvar neru-bar-active nil)
(defvar neru-bar-last nil)
(defvar neru-bar-shell 0)
(defvar neru-bar-mode-line nil)
(defvar neru-bar-fields nil)
(defvar neru-bar-message "")
(defvar neru-bar-message-new nil)
(defvar neru-bar-hint "")
(defvar neru-note-text "")
(defconst neru-bar-noise
  (rx bos "[eglot] " (or "Connected!" "Reconnected!" "Waiting in background" "Workspace edit successful")))
(defvar neru-note-timer nil)

(defun neru-bar-write (text)
  (unless (equal text neru-bar-last)
    (setq neru-bar-last text)
    (let ((coding-system-for-write 'utf-8-unix))
      (write-region (concat text "\n") nil neru-bar-path nil 'silent))))

(defun neru-bar-window ()
  (let ((win (selected-window)))
    (if (window-minibuffer-p win) (minibuffer-selected-window) win)))

(defun neru-bar-search ()
  (when (and (bound-and-true-p isearch-mode) isearch-lazy-count-total)
    (if (zerop isearch-lazy-count-total)
        "No results"
      (format "%s of %s" (or isearch-lazy-count-current "?") isearch-lazy-count-total))))

(defun neru-bar-state ()
  (let ((win (neru-bar-window)))
    (when (window-live-p win)
      (with-selected-window win
        `((server . ,(expand-file-name server-name server-socket-dir))
          (mode . ,(if (fboundp 'neru-helix-label) (neru-helix-label) ""))
          (file . ,(if buffer-file-name (file-name-nondirectory buffer-file-name) ""))
          (branch . ,(or (neru-ml-branch) ""))
          (diagnostics . ,(if (bound-and-true-p flymake-mode)
                              (substring-no-properties (neru-ml-diagnostics))
                            ""))
          (search . ,(or (neru-bar-search) ""))
          (position . ,(format "Ln %d, Col %d" (line-number-at-pos) (1+ (current-column))))
          (lines . ,(line-number-at-pos (point-max)))
          (indent . ,(neru-ml-indent))
          (encoding . ,(neru-ml-encoding))
          (eol . ,(neru-ml-eol))
          (language . ,(neru-ml-language))
          (formatter . ,(neru-ml-formatter)))))))

(defun neru-bar-refresh (&rest _)
  (when neru-bar-active
    (when-let* ((state (ignore-errors (neru-bar-state))))
      (setq neru-bar-fields state)
      (neru-bar-publish))))

(defun neru-bar-publish ()
  (when (and neru-bar-active neru-bar-fields)
    (neru-bar-write (json-encode `((message . ,(if (string-search "\n" neru-bar-message) "" neru-bar-message))
                                   (hint . ,neru-bar-hint) ,@neru-bar-fields)))))

(defun neru-note-show (text)
  (when (posframe-workable-p)
    (posframe-show " *neru-note*"
                   :string text
                   :parent-frame (or (frame-parent) (selected-frame))
                   :poshandler #'posframe-poshandler-frame-bottom-right-corner
                   :max-width (max 20 (min 100 (- (frame-width (frame-parent)) 4)))
                   :max-height 20
                   :border-width 1
                   :border-color (face-background 'vertico-posframe-border nil t)
                   :foreground-color (face-foreground 'vertico-posframe nil t)
                   :background-color (face-background 'vertico-posframe nil t)
                   :override-parameters '((right-fringe . 8) (left-fringe . 8)))))

(defun neru-note-update ()
  (let ((text (cond ((string-empty-p neru-bar-message) (if neru-bar-active "" neru-bar-hint))
                    ((and neru-bar-active (not (string-search "\n" neru-bar-message))) "")
                    (t neru-bar-message))))
    (unless (equal text neru-note-text)
      (setq neru-note-text text)
      (if (string-empty-p text)
          (posframe-hide " *neru-note*")
        (neru-note-show text)))))

(defun neru-note-later ()
  (unless (memq neru-note-timer timer-list)
    (setq neru-note-timer (run-at-time 0 nil #'neru-note-update))))

(defun neru-bar-set-message (text)
  (if (not (display-graphic-p))
      (set-minibuffer-message text)
    (unless (string-match-p neru-bar-noise text)
      (setq neru-bar-message (string-trim-right (substring-no-properties text) "\n+")
            neru-bar-message-new t)
      (save-match-data
        (unless (string-search "\n" neru-bar-message) (neru-bar-publish))
        (neru-note-later)))
    t))

(defun neru-bar-clear-message ()
  (unless (string-empty-p neru-bar-message)
    (setq neru-bar-message "")
    (save-match-data (neru-bar-publish) (neru-note-later)))
  (clear-minibuffer-message))

(defun neru-bar-eldoc (&optional format &rest args)
  (if (not (display-graphic-p))
      (apply #'eldoc-minibuffer-message format args)
    (setq neru-bar-hint (if format (substring-no-properties (apply #'format-message format args)) ""))
    (neru-bar-publish)
    (neru-note-later)))

(defun neru-bar-error (fn data context signal)
  (if (or noninteractive (not (display-graphic-p)))
      (funcall fn data context signal)
    (discard-input)
    (unless (eq (car data) 'minibuffer-quit) (ding))
    (message "%s" (concat context (error-message-string data)))))

(defun neru-bar-pre-command ()
  (setq neru-bar-message-new nil)
  (unless (eldoc--message-command-p this-command)
    (setq neru-bar-hint "")))

(defun neru-bar-post-command ()
  (when-let* (((display-graphic-p)) (text (current-message)))
    (message nil)
    (neru-bar-set-message text))
  (unless neru-bar-message-new
    (setq neru-bar-message ""))
  (neru-note-later)
  (neru-bar-refresh))

(defun neru-bar-messages ()
  (unless noninteractive
    (setq set-message-function #'neru-bar-set-message
          clear-message-function #'neru-bar-clear-message
          eldoc-message-function #'neru-bar-eldoc)
    (advice-add 'command-error-default-function :around #'neru-bar-error)
    (add-hook 'pre-command-hook #'neru-bar-pre-command)
    (add-hook 'post-command-hook #'neru-bar-post-command)))

(defun neru-bar-modelines (hide)
  (if hide
      (progn
        (unless neru-bar-mode-line
          (setq neru-bar-mode-line (default-value 'mode-line-format)))
        (setq-default mode-line-format nil)
        (window-divider-mode 1))
    (when neru-bar-mode-line
      (setq-default mode-line-format neru-bar-mode-line)
      (setq neru-bar-mode-line nil))
    (window-divider-mode -1))
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (unless (local-variable-p 'mode-line-format)
        (force-mode-line-update))))
  (force-mode-line-update t))

(defun neru-bar-apply (on)
  (unless (eq on neru-bar-active)
    (setq neru-bar-active on)
    (neru-bar-modelines on)
    (if on
        (progn
          (unless (server-running-p) (server-start))
          (setq neru-bar-last nil)
          (neru-bar-refresh))
      (neru-bar-write "{}"))))

(defun neru-bar-parse (out)
  (setq neru-bar-shell
        (if (string-match "MainPID=\\([0-9]+\\)" out) (string-to-number (match-string 1 out)) 0))
  (and (string-match-p "ActiveState=active" out) (> neru-bar-shell 0)))

(defconst neru-bar-systemctl
  '("systemctl" "--user" "show" "--property=ActiveState,MainPID" "quickshell.service"))

(defun neru-bar-running ()
  (neru-bar-parse (with-output-to-string
                    (apply #'call-process (car neru-bar-systemctl) nil standard-output nil
                           (cdr neru-bar-systemctl)))))

(defun neru-bar-check ()
  (let ((out ""))
    (make-process
     :name "neru-bar" :command neru-bar-systemctl :noquery t :connection-type 'pipe
     :filter (lambda (_ s) (setq out (concat out s)))
     :sentinel (lambda (_ _) (neru-bar-apply (neru-bar-parse out))))))

(defun neru-bar-focus ()
  (when (seq-some #'frame-focus-state (frame-list))
    (setq neru-bar-last nil)
    (neru-bar-check)))

(defun neru-bar-watch ()
  (when (and neru-bar-active
             (or (<= neru-bar-shell 0) (not (ignore-errors (zerop (signal-process neru-bar-shell 0))))))
    (neru-bar-check)))

(defun neru-bar-in-window (fn)
  (let ((win (neru-bar-window)))
    (run-at-time 0 nil (lambda ()
                         (when (window-live-p win)
                           (select-window win)
                           (funcall fn))))))

(defun neru-bar-click (what &optional button)
  (pcase what
    ('diagnostics (neru-bar-in-window
                   (if (eq button 'right) #'flymake-goto-prev-error #'flymake-goto-next-error)))
    ('position (neru-bar-in-window (lambda () (call-interactively #'goto-line))))
    ('mode (neru-bar-in-window (lambda () (when (eq (bound-and-true-p hel-state) 'insert) (hel-normal-state))))))
  nil)

(defun neru-bar-setup ()
  (when (and (or (getenv "HYPRLAND_INSTANCE_SIGNATURE") (equal (getenv "XDG_CURRENT_DESKTOP") "driftwm"))
             (not noninteractive)
             (not (daemonp)))
    (setq neru-bar-path (expand-file-name (format "emacs-bar-%d.json" (emacs-pid))
                                          (or (getenv "XDG_RUNTIME_DIR") "/tmp"))
          server-name (format "bar-%d" (emacs-pid))
          window-divider-default-places t
          window-divider-default-right-width 1
          window-divider-default-bottom-width 1)
    (add-hook 'window-selection-change-functions #'neru-bar-refresh)
    (add-hook 'window-buffer-change-functions #'neru-bar-refresh)
    (add-hook 'after-save-hook #'neru-bar-refresh)
    (add-hook 'isearch-update-post-hook #'neru-bar-refresh)
    (add-hook 'isearch-mode-end-hook #'neru-bar-refresh)
    (add-function :after after-focus-change-function #'neru-bar-focus)
    (add-hook 'kill-emacs-hook (lambda () (neru-bar-apply nil)))
    (run-with-idle-timer 0.3 t #'neru-bar-refresh)
    (run-with-timer 2 2 #'neru-bar-watch)
    (neru-bar-apply (neru-bar-running))))

(add-hook 'emacs-startup-hook #'neru-bar-messages)
(add-hook 'emacs-startup-hook #'neru-bar-setup)

(provide 'neru-bar)
