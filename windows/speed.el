;;; speed.el --- Measure what is slow on Windows  -*- lexical-binding: t; -*-

;; Run it with the Emacs of the zip:
;;   emacs.exe -Q --batch -l speed.el
;; Each line has the shortest time of several runs, in milliseconds.

(require 'cl-lib)
(require 'dired)

(defvar speed-folder (file-name-as-directory (make-temp-file "speed" t)))

(defmacro speed (what runs &rest body)
  "Run BODY RUNS times and print the shortest time with the text WHAT."
  (declare (indent 2))
  `(let ((best 1e9))
     (dotimes (_ ,runs)
       (garbage-collect)
       (let ((start (float-time)))
         ,@body
         (setq best (min best (- (float-time) start)))))
     (princ (format "%9.1f  %s\n" (* 1000 best) ,what))))

(defun speed-process (&rest command)
  "Run COMMAND, and return the size of its output and the number of parts."
  (let* ((size 0) (parts 0)
         (coding-system-for-read 'binary)
         (process (make-process
                   :name "speed" :command command :sentinel #'ignore
                   :connection-type 'pipe
                   :filter (lambda (_ string)
                             (setq size (+ size (length string))
                                   parts (1+ parts))))))
    (while (process-live-p process) (accept-process-output process 1))
    (while (accept-process-output process 0))
    (list size parts)))

(defun speed-program (name)
  "Return the full name of the program NAME, or stop."
  (or (executable-find name) (error "No program %s" name)))

(princ (format "Emacs %s, %s, %s processors\n" emacs-version
               (if (fboundp 'w32-version) (w32-version) system-configuration)
               (num-processors)))

;; Programs
(let ((text (expand-file-name "text" speed-folder))
      (cat (speed-program "cat")))
  (with-temp-file text
    (dotimes (i 200000) (insert (format "line %6d of a text with 50 characters each.....\n" i))))
  (speed "start 20 programs from tools, one after the other" 3
    (dotimes (_ 20) (call-process cat)))
  (when (eq system-type 'windows-nt)
    (speed "start 20 times cmd" 3 (dotimes (_ 20) (call-process "cmd" nil nil nil "/c" "exit"))))
  (dolist (size (if (boundp 'w32-pipe-buffer-size) '(0 16384 65536 262144) '(0)))
    (let ((w32-pipe-buffer-size size) result)
      (speed (format "read 10 MB from a process, size of the pipe %d" size) 3
        (setq result (speed-process cat text)))
      (princ (format "           %d bytes in %d parts\n" (car result) (cadr result)))
      (speed (format "read 10 MB with call-process, size of the pipe %d" size) 3
        (with-temp-buffer (call-process cat text t)))))
  (with-temp-buffer
    (insert-file-contents-literally text)
    (speed "send 10 MB through a program and back" 2
      (let ((coding-system-for-read 'binary) (coding-system-for-write 'binary))
        (call-process-region (point-min) (point-max) cat nil (generate-new-buffer "out" t))))))

;; Files
(let ((many (file-name-as-directory (expand-file-name "many" speed-folder))))
  (make-directory many)
  (speed "write 2000 small files" 1
    (dotimes (i 2000) (write-region "text\n" nil (format "%sfile%04d.txt" many i) nil 'silent)))
  (speed "names of 2000 files" 5 (directory-files many))
  (dolist (attributes (if (boundp 'w32-get-true-file-attributes) '(local nil) '(local)))
    (let ((w32-get-true-file-attributes attributes))
      (speed (format "attributes of 2000 files, %S" attributes) 3
        (directory-files-and-attributes many))
      (speed (format "Dired with 2000 files, %S" attributes) 3
        (kill-buffer (dired-noselect many)))))
  (let ((files (directory-files many t "txt")))
    (speed "ask 2000 times if a file exists" 3 (mapc #'file-exists-p files))
    (speed "true names of 2000 files" 3 (mapc #'file-truename files))
    (speed "visit and kill 200 files" 3
      (dolist (file (take 200 files)) (kill-buffer (find-file-noselect file))))
    (let ((vc-handled-backends nil))
      (speed "visit and kill 200 files, without version control" 3
        (dolist (file (take 200 files)) (kill-buffer (find-file-noselect file)))))
    (speed "read 200 files into a buffer" 3
      (with-temp-buffer
        (dolist (file (take 200 files)) (insert-file-contents file nil nil nil t))))
    (speed "change and save a file 50 times" 3
      (with-current-buffer (find-file-noselect (car files))
        (setq-local make-backup-files nil)
        (dotimes (_ 50) (insert "x") (let ((inhibit-message t)) (save-buffer)))
        (kill-buffer)))))

;; What it takes to draw.  This Emacs has no window, so it starts others.
(defun speed-in-window (code)
  "Run CODE in a new Emacs with a window, and return the milliseconds that it reports.
CODE is a form, and its value is that number."
  (let ((file (expand-file-name "window" speed-folder))
        (w32-start-process-show-window t))
    (call-process (expand-file-name invocation-name invocation-directory)
                  nil nil nil "-Q" "--eval"
                  (prin1-to-string
                   `(unwind-protect
                        (progn
                          (run-at-time 60 nil #'kill-emacs)
                          (require 'benchmark)
                          (find-file (locate-library "simple.el"))
                          (redisplay t)
                          (write-region (prin1-to-string (* 1000 ,code)) nil ,file))
                      (kill-emacs))))
    (with-temp-buffer
      (insert-file-contents file)
      (read (current-buffer)))))

;; A window can only show what fits on the screen.
(princ (format "The screen is %s pixels wide.\n"
               (round (speed-in-window '(/ (display-pixel-width) 1000.0)))))

(defun speed-type-form (width height direct)
  "Return a form that types 300 characters in a window of WIDTH by HEIGHT pixels.
The text is one line, so the size of the window should not matter.
DIRECT non-nil means to draw without the second buffer."
  `(progn
     (scroll-bar-mode -1)
     (modify-frame-parameters nil '((inhibit-double-buffering . ,direct)))
     (switch-to-buffer "one line")
     (insert "one line\n")
     (goto-char (point-min))
     (set-frame-position nil 0 0)
     (set-frame-size nil ,width ,height t)
     (sit-for 1)
     (benchmark-elapse
       (dotimes (i 300)
         (if (= (% i 2) 0) (insert "x") (delete-char -1))
         (redisplay t)))))

(pcase-dolist
    (`(,what ,code)
     `(("scroll through 100 screens of Lisp"
        (benchmark-elapse (dotimes (_ 100) (scroll-up) (redisplay t))))
       ("scroll 300 lines, one after the other"
        (benchmark-elapse (dotimes (_ 300) (scroll-up 1) (redisplay t))))
       ("type 300 characters"
        (progn (goto-char (point-min)) (forward-line 20) (end-of-line)
               (benchmark-elapse
                 (dotimes (_ 300) (insert "x") (redisplay t)))))
       ("scroll 300 lines without a scroll bar"
        (progn (scroll-bar-mode -1) (redisplay t)
               (benchmark-elapse (dotimes (_ 300) (scroll-up 1) (redisplay t)))))
       ("type 300 characters without a scroll bar"
        (progn (scroll-bar-mode -1)
               (goto-char (point-min)) (forward-line 20) (end-of-line)
               (redisplay t)
               (benchmark-elapse
                 (dotimes (_ 300) (insert "x") (redisplay t)))))
       ("type 300 characters in one line, 600 x 400" ,(speed-type-form 600 400 nil))
       ("type 300 characters in one line, 600 x 400, direct" ,(speed-type-form 600 400 t))
       ("type 300 characters in one line, 3700 x 2000" ,(speed-type-form 3700 2000 nil))
       ("type 300 characters in one line, 3700 x 2000, direct" ,(speed-type-form 3700 2000 t))
       ("type 300 characters, without DirectWrite"
        (progn (setq w32-inhibit-dwrite t)
               (redraw-display) (redisplay t)
               (goto-char (point-min)) (forward-line 20) (end-of-line)
               (benchmark-elapse
                 (dotimes (_ 300) (insert "x") (redisplay t)))))
       ("draw the window again 100 times, without DirectWrite"
        (progn (setq w32-inhibit-dwrite t)
               (benchmark-elapse
                 (dotimes (_ 100) (redraw-display) (redisplay t)))))
       ("draw the window again 100 times"
        (benchmark-elapse (dotimes (_ 100) (redraw-display) (redisplay t))))))
  (princ (format "%9.1f  %s\n"
                 (min (speed-in-window code) (speed-in-window code)) what)))

;; Emacs itself
(let ((emacs (expand-file-name invocation-name invocation-directory)))
  (let ((w32-start-process-show-window t))
    (speed "start Emacs with a window" 5
      (call-process emacs nil nil nil "-Q" "--eval"
                    "(progn (redisplay t) (kill-emacs))")))
  (speed "start Emacs without a window" 5 (call-process emacs nil nil nil "-Q" "--batch"))
  (speed "load the library Org" 2
    (call-process emacs nil nil nil "-Q" "--batch" "-l" "org")))

(delete-directory speed-folder t)
