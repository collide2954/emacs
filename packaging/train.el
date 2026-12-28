;;; train.el --- typical work, to tune the C code of Emacs  -*- lexical-binding: t -*-

;; emacs.spec runs this file with an Emacs that records which parts of its C code are busy, and then
;; compiles the C code again for that work.  Start it in the root of the source tree:
;;   src/emacs -Q --batch -l train.el
;; An error stops the build.  Each step has a fixed length, so that two builds record the same work.

(require 'cl-lib)
(require 'seq)

(setq vc-handled-backends nil
      enable-local-variables nil
      make-backup-files nil
      auto-save-default nil
      create-lockfiles nil
      native-comp-jit-compilation nil
      treesit-auto-install-grammar 'never
      inhibit-startup-screen t
      ring-bell-function #'ignore)

(defvar train-file load-file-name)
(defvar train-output (make-temp-file "train" nil ".elc"))
(defvar train-files
  (mapcar #'expand-file-name
          '("lisp/simple.el" "src/keyboard.c" "etc/emacs_lldb.py" "autogen.sh"
            "etc/NEWS" "doc/misc/modus-themes.org")))

(defmacro train (name count &rest body)
  "Run BODY COUNT times, and report the time under NAME."
  (declare (indent 2))
  `(let ((start (float-time)))
     (dotimes (_ ,count) ,@body)
     (message "%s: %.1f s" ,name (- (float-time) start))))

(defmacro train-in (file &rest body)
  "Run BODY in a buffer that visits FILE, with all its colors."
  (declare (indent 1))
  `(let ((buffer (let ((inhibit-message t)) (find-file-noselect ,file t))))
     (with-current-buffer buffer
       (let ((inhibit-message t))
         (font-lock-ensure)
         ,@body)
       (set-buffer-modified-p nil))
     (kill-buffer buffer)))

;;; Emacs Lisp

(cl-defstruct train-point x y)
(cl-defgeneric train-size (object))
(cl-defmethod train-size ((object integer)) object)
(cl-defmethod train-size ((object string)) (length object))
(cl-defmethod train-size ((object train-point)) (train-point-x object))

(defun train-fibonacci (n)
  (if (< n 2) n (+ (train-fibonacci (1- n)) (train-fibonacci (- n 2)))))

(defun train-data ()
  "Work with lists, strings, hash tables, structures and buffers."
  (let ((table (make-hash-table :test #'equal))
        (alist (mapcar (lambda (i) (cons (intern (format "key-%d" i)) i))
                       (number-sequence 1 50)))
        (sum 0)
        list)
    (dotimes (i 5000)
      (puthash (number-to-string i) i table)
      (push (% (* i 7919) 5003) list)
      (pcase (list i 'a (% i 3))
        (`(,x a 0) (setq sum (+ sum x)))
        (`(,_ a 1) (setq sum (1+ sum))))
      (setq sum (+ sum (alist-get 'key-40 alist)
                   (train-size i) (train-size "abc")
                   (train-size (make-train-point :x i)))))
    (setq list (sort list #'<))
    (setq list (sort (mapcar #'number-to-string list) #'string<))
    (cl-assert (= (length (seq-uniq (append list list))) (length list)))
    (setq list (cl-remove-if #'string-empty-p (nreverse list)))
    (with-temp-buffer
      (dotimes (i 2000)
        (insert "line " (number-to-string i) (if (= (% i 7) 0) " é漢\n" "\n")))
      (goto-char (point-min))
      (while (re-search-forward "\\([0-9]+\\)$" nil t)
        (replace-match "<\\1>"))
      (setq list (split-string (buffer-string) "[ \n]+" t)))
    (+ sum (length list) (hash-table-count table))))

(defun train-batch ()
  "Do the work that needs no screen."
  (mapc #'byte-compile '(train-fibonacci train-data))
  (train "Functions" 60 (train-fibonacci 24))
  (train "Data" 100 (train-data))
  (train "Files" 2
    (dolist (file train-files)
      (train-in file (ignore))))
  (train "Compiler" 2
    (dolist (file '("lisp/emacs-lisp/ring.el" "lisp/emacs-lisp/seq.el" "lisp/dired-aux.el"))
      (let ((byte-compile-dest-file-function (lambda (_) train-output))
            (byte-compile-warnings nil)
            (inhibit-message t))
        (byte-compile-file (expand-file-name file)))))
  (train "Expressions" 2
    (train-in (car train-files)
      (goto-char (point-min))
      (while (and (ignore-errors (forward-sexp) t) (not (eobp))))
      (goto-char (point-min))
      (condition-case nil
          (while (read (current-buffer)))
        (end-of-file nil))))
  (train "Indentation" 1
    (dolist (file train-files)
      (train-in file
        (when (derived-mode-p 'prog-mode)
          (narrow-to-region (point-min) (min (point-max) 40000))
          (indent-region (point-min) (point-max))))))
  (let (commands)
    (mapatoms (lambda (symbol)
                (when (commandp symbol)
                  (push (symbol-name symbol) commands))))
    (dolist (style '(basic partial-completion flex substring))
      (let ((completion-styles (list style)))
        (train (format "Completion, %s" style) 100
          (completion-all-completions "find-fi" commands nil 7)
          (completion-all-completions "b-l" obarray #'commandp 3)))))
  (let ((text (json-serialize
               (vconcat (mapcar (lambda (i) `(:id ,i :name ,(format "item %d" i) :tags ["a" "é"]))
                                (number-sequence 1 1500))))))
    (train "JSON" 60
      (json-serialize (json-parse-string text :object-type 'plist))))
  (train "Lists of files and matches" 5
    (let ((inhibit-message t))
      (kill-buffer (dired-noselect (expand-file-name "lisp/")))
      (with-temp-buffer
        (insert-file-contents (car train-files))
        (occur "defun")
        (kill-buffer "*Occur*")))
    (with-temp-buffer
      (dotimes (i 1000)
        (insert (format "lisp/simple.el:%d:(defun name-%d (arg)\n" i i)))
      (grep-mode)
      (font-lock-ensure)))
  (train "Garbage collection" 40 (garbage-collect)))

;;; The screen

(defun train-screen ()
  "Scroll, move and type in a terminal."
  (dolist (file train-files)
    (find-file file)
    (goto-char (point-min))
    (dotimes (_ 60)
      (ignore-errors (scroll-up-command))
      (redisplay t))
    (dotimes (_ 60)
      (ignore-errors (line-move -1 t))
      (redisplay t))
    (dotimes (i 100)
      (setq last-command-event (if (= (% i 8) 7) ?\s ?a))
      (self-insert-command 1)
      (redisplay t))
    (split-window-right)
    (dotimes (_ 20)
      (ignore-errors (scroll-down-command))
      (redisplay t))
    (delete-other-windows)
    (set-buffer-modified-p nil))
  (kill-emacs))

(defun train-terminal ()
  "Run `train-screen' in a second Emacs, in a terminal of 160 columns."
  (train "Screen" 1
    (let* ((process-environment (cons "TERM=xterm-256color" process-environment))
           (process (make-process
                     :name "screen" :connection-type 'pty :filter #'ignore
                     :command (list "sh" "-c" "stty rows 50 cols 160 && exec \"$0\" -Q -nw -l \"$1\""
                                    (expand-file-name invocation-name invocation-directory)
                                    train-file))))
      (while (accept-process-output process))
      (unless (and (eq (process-status process) 'exit)
                   (= (process-exit-status process) 0))
        (error "The Emacs in the terminal stopped with %s" (process-exit-status process))))))

(if (not noninteractive)
    (progn
      (delete-file train-output)
      (run-with-timer 0.2 nil #'train-screen))
  (unwind-protect
      (progn
        (train-batch)
        (train-terminal))
    (delete-file train-output)))

;;; train.el ends here
