;;; check.el --- Check the unpacked zip on Windows  -*- lexical-binding: t; -*-

;; Run it with the Emacs of the zip:
;;   emacs.exe -Q --batch -l check.el
;; It prints what this Emacs has, and fails if a part is absent.

(defvar check-failed nil)

(defun check (what value)
  "Print VALUE of the part WHAT, and remember a failure if it is nil."
  (princ (format "%-22s %s\n" what (or value "ABSENT")))
  (unless value (push what check-failed)))

(check "Emacs" (format "%s, %s patches" emacs-version
                       (with-temp-buffer
                         (insert-file-contents (expand-file-name "PATCHES" data-directory))
                         (count-lines (point-min) (point-max)))))
(unless (getenv "CHECK_QUICK")
  (check "native Lisp" (native-comp-function-p (symbol-function 'forward-sexp)))
  (check "native compiler"
         (condition-case failure
             (= (funcall (native-compile '(lambda (x) (+ x 41))) 1) 42)
           (error (princ (format "%S\n" failure)) nil))))
(dolist (type '(xpm png jpeg gif tiff svg webp))
  (check (format "images: %s" type) (init-image-library type)))
(check "GnuTLS" (gnutls-available-p))
(check "SQLite" (sqlite-available-p))
(check "libxml2" (libxml-available-p))
(check "zlib" (zlib-available-p))
(check "Little CMS" (lcms2-available-p))
(dolist (language '( bash c c-sharp cmake cpp css elixir go heex html java javascript jsdoc json
                     lua markdown markdown-inline php phpdoc python ruby rust toml tsx typescript yaml))
  (check (format "grammar: %s" language) (treesit-language-available-p language)))
(dolist (tool '("find" "grep" "diff" "diff3" "patch" "gzip" "tar" "unzip" "sort" "ls"))
  (check (format "tool: %s" tool)
         (with-temp-buffer
           (and (executable-find tool)
                (ignore-errors (eq 0 (call-process tool nil t nil "--help")))
                (executable-find tool)))))


;; The search needs find and grep from the zip, and Lisp and programs must agree on the names of files.
(require 'grep)
(let ((default-directory (file-name-as-directory (make-temp-file "tést " t))))
  (write-region "a needle\n" nil "é.txt" nil 'silent)
  (grep-compute-defaults)
  (rgrep "needle" "*.txt" default-directory)
  (with-current-buffer grep-last-buffer
    (while (get-buffer-process (current-buffer))
      (accept-process-output nil 0.05))
    (goto-char (point-min))
    (check "search with rgrep" (re-search-forward "^.*é\\.txt.*a needle$" nil t))
    (when check-failed (princ (buffer-string)))))

(when check-failed
  (princ (format "\nABSENT: %s\n" (string-join (nreverse check-failed) ", ")))
  (kill-emacs 1))
