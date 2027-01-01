;;; speed-window.el --- Measure how long Windows needs to draw  -*- lexical-binding: t; -*-

;; speed.el loads this, and compare.ps1 runs it alone:
;;   emacs.exe -Q --batch -l speed-window.el
;; Each line has the shorter time of two runs, or the shortest of five for a
;; start, in milliseconds.  This Emacs has no window, so it starts others.

(require 'benchmark)

(defun speed-in-window (code)
  "Run CODE in a new Emacs with a window, and return the milliseconds that it reports.
CODE is a form, and its value is that number."
  (let ((file (make-temp-file "speed"))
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
      (delete-file file)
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

(let ((w32-start-process-show-window t)
      (emacs (expand-file-name invocation-name invocation-directory))
      (empty (make-temp-file "settings" t)))
  ;; The option -Q leaves out the registry, so start with an empty folder.
  (pcase-dolist
      (`(,what . ,args)
       `(("start Emacs with a window"
          ,(concat "--init-directory=" empty) "--eval" "(kill-emacs)")
         ("start Emacs without a window" "-Q" "--batch")
         ("start Emacs with a window and make 20 more"
          ,(concat "--init-directory=" empty) "--eval"
          "(progn (dotimes (_ 20) (make-frame)) (kill-emacs))")))
    (princ (format "%9.1f  %s\n"
                   (* 1000 (seq-min
                            (mapcar (lambda (_)
                                      (benchmark-elapse
                                        (apply #'call-process emacs nil nil nil
                                               args)))
                                    (number-sequence 1 5))))
                   what)))
  (delete-directory empty t))
