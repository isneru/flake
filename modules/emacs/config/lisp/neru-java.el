;;; -*- lexical-binding: t -*-

(require 'eat)

(defconst neru-java-main "\\_<void[ \t]+main[ \t]*(")

(defvar neru-run-file nil)
(defvar neru-run-process nil)

(defface neru-run-lens '((t :inherit shadow)) "The Run button above a main method.")

(defun neru-java-main-p (file)
  (with-temp-buffer
    (insert-file-contents file)
    (re-search-forward neru-java-main nil t)))

(defun neru-java-package (file)
  (with-temp-buffer
    (insert-file-contents file)
    (when (re-search-forward "^[ \t]*package[ \t]+\\([[:alnum:]_.]+\\)" nil t)
      (match-string 1))))

(defun neru-java-root (file package)
  (let ((dir (file-name-directory file)))
    (dolist (_ (and package (split-string package "\\.")) dir)
      (setq dir (file-name-directory (directory-file-name dir))))))

(defun neru-java-find-project (dir)
  (when (string-match "\\`\\(.*/\\)src/" (file-name-as-directory (expand-file-name dir)))
    (cons 'transient (match-string 1 (file-name-as-directory (expand-file-name dir))))))
(add-hook 'project-find-functions #'neru-java-find-project 90)

(defun neru-java-project (file)
  (if-let* ((project (project-current nil (file-name-directory file))))
      (expand-file-name (project-root project))
    (neru-java-root file (neru-java-package file))))

(defun neru-java-pick (file)
  (if (neru-java-main-p file)
      file
    (let* ((root (neru-java-project file))
           (mains (seq-filter #'neru-java-main-p (directory-files-recursively root "\\.java\\'"))))
      (cond ((null mains) (user-error "No main method in this project"))
            ((member neru-run-file mains) neru-run-file)
            ((cdr mains) (expand-file-name (completing-read "Run: " (mapcar (lambda (f) (file-relative-name f root)) mains) nil t)
                                           root))
            (t (car mains))))))

(defun neru-run-buffer ()
  (let ((buffer (get-buffer-create "*run*")))
    (when (process-live-p neru-run-process)
      (set-process-sentinel neru-run-process #'ignore)
      (delete-process neru-run-process))
    (with-current-buffer buffer
      (setq buffer-read-only nil)
      (let ((inhibit-read-only t))
        (fundamental-mode)
        (remove-overlays)
        (erase-buffer)))
    buffer))

(defun neru-run-show (buffer)
  (select-window (display-buffer-in-side-window buffer '((side . bottom) (slot . 0) (window-height . 0.3)))))

(defun neru-run-ended (process)
  (when (eq (process-buffer process) (get-buffer "*run*"))
    (goto-char (point-max))
    (let ((inhibit-read-only t) (code (process-exit-status process)))
      (when (search-backward "\nProcess run " nil t)
        (delete-region (point) (point-max)))
      (insert (propertize (if (zerop code) "\nFinished" (format "\nStopped with code %d" code)) 'face 'shadow)))
    (setq buffer-read-only t)))
(add-hook 'eat-exit-hook #'neru-run-ended)

(defun neru-run-terminal (directory program &rest args)
  (let ((buffer (neru-run-buffer)))
    (with-current-buffer buffer
      (setq default-directory directory)
      (eat-mode)
      (setq-local eat-kill-buffer-on-exit nil))
    (neru-run-show buffer)
    (eat-exec buffer "run" program nil args)
    (setq neru-run-process (get-buffer-process buffer))))

(defun neru-run-errors (directory text)
  (let ((buffer (neru-run-buffer)))
    (with-current-buffer buffer
      (insert text)
      (setq default-directory directory)
      (compilation-mode)
      (goto-char (point-min)))
    (neru-run-show buffer)))

(defun neru-java-compile (file)
  (let* ((package (neru-java-package file))
         (root (neru-java-root file package))
         (project (neru-java-project file))
         (class (concat (and package (concat package ".")) (file-name-base file)))
         (out (expand-file-name (concat "emacs/java/" (sha1 root)) (or (getenv "XDG_CACHE_HOME") "~/.cache")))
         (log (generate-new-buffer " *javac*")))
    (when (file-directory-p out) (delete-directory out t))
    (make-directory out t)
    (neru-run-buffer)
    (let ((default-directory root))
      (setq neru-run-process
            (make-process
             :name "javac" :buffer log :noquery t :connection-type 'pipe
             :command (list "javac" "-encoding" "UTF-8" "-d" out "-sourcepath" root file)
             :sentinel
             (lambda (process _)
               (when (memq (process-status process) '(exit signal))
                 (let ((text (with-current-buffer log (buffer-string))))
                   (kill-buffer log)
                   (if (zerop (process-exit-status process))
                       (neru-run-terminal project "java" "-cp" (concat out ":" root) class)
                     (neru-run-errors root text))))))))))

(defun neru-java-run (file)
  (let* ((package (neru-java-package file))
         (class (concat (and package (concat package ".")) (file-name-base file)))
         (maven (locate-dominating-file file "pom.xml"))
         (gradle (or (locate-dominating-file file "build.gradle") (locate-dominating-file file "build.gradle.kts"))))
    (setq neru-run-file file)
    (cond (maven
           (if (with-temp-buffer
                 (insert-file-contents (expand-file-name "pom.xml" maven))
                 (search-forward "spring-boot-maven-plugin" nil t))
               (neru-run-terminal (expand-file-name maven) "mvn" "-q" "spring-boot:run")
             (neru-run-terminal (expand-file-name maven) "mvn" "-q" "compile" "exec:java"
                                (concat "-Dexec.mainClass=" class))))
          (gradle
           (let ((wrapper (expand-file-name "gradlew" gradle)))
             (neru-run-terminal (expand-file-name gradle) (if (file-executable-p wrapper) wrapper "gradle")
                                "-q" "--console=plain" "run")))
          (t (neru-java-compile file)))))

(defun neru-run ()
  "Save and run the Java program."
  (interactive)
  (save-some-buffers t (lambda () (derived-mode-p 'java-ts-mode)))
  (cond ((and buffer-file-name (derived-mode-p 'java-ts-mode)) (neru-java-run (neru-java-pick buffer-file-name)))
        ((and neru-run-file (file-exists-p neru-run-file)) (neru-java-run neru-run-file))
        (t (user-error "Only Java files can be run"))))

(defun neru-run-stop ()
  "Stop the running program."
  (interactive)
  (if (process-live-p neru-run-process)
      (delete-process neru-run-process)
    (message "Nothing is running")))

(defvar-keymap neru-run-lens-map
  "<mouse-1>" (lambda (event)
                (interactive "e")
                (select-window (posn-window (event-start event)))
                (neru-run)))

(defun neru-java-lens (&rest _)
  (remove-overlays (point-min) (point-max) 'neru-lens t)
  (save-excursion
    (goto-char (point-min))
    (when (re-search-forward neru-java-main nil t)
      (let* ((beg (line-beginning-position))
             (overlay (make-overlay beg beg)))
        (overlay-put overlay 'neru-lens t)
        (overlay-put overlay 'before-string
                     (concat (make-string (current-indentation) ?\s)
                             (propertize "Run" 'face 'neru-run-lens 'mouse-face 'highlight
                                         'pointer 'hand 'keymap neru-run-lens-map)
                             "\n"))))))

(defun neru-java-setup ()
  (neru-java-lens)
  (add-hook 'after-save-hook #'neru-java-lens nil t))
(add-hook 'java-ts-mode-hook #'neru-java-setup)

(provide 'neru-java)
