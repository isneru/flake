;;; -*- lexical-binding: t -*-

(add-to-list 'load-path (expand-file-name "lisp" (file-name-directory load-file-name)))
(require 'compile)
(require 'treesit)
(package-activate-all)

(require 'neru-core)
(require 'neru-theme)
(require 'neru-ui)
(require 'neru-modeline)
(require 'neru-completion)
(require 'neru-lang)
(require 'neru-tree)
(require 'neru-term)
(require 'neru-align)
(require 'neru-read)
(require 'neru-keys)
