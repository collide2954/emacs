;;; one-line-echo.el --- Keep the echo area at one line  -*- lexical-binding: t -*-

;; Copyright (C) 2026 Brett Gilio

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; The minibuffer window stays one line high, so that a message never moves the text above it.  The echo
;; area shows the first line of a longer message.  If a command printed the message, a window at the bottom
;; shows all of it until the next command.

;; A question that does not fit in one line is the exception.  Its minibuffer grows, because an answer to
;; half of a question can do harm.

;;; Code:

(defvar one-line-echo-prompt-height 0.25
  "Value of `max-mini-window-height' for a prompt longer than one line.")

(defvar one-line-echo--pending nil
  "A cons of the line in the echo area and the message that it stands for.")

(defvar one-line-echo--window nil
  "The window that shows a long message.")

(defun one-line-echo--first-line (message)
  "Return MESSAGE if it fits in the echo area, or else a line that does."
  (let ((width (1- (window-width (minibuffer-window))))
        (end (string-search "\n" message)))
    (if (and (null end) (<= (string-width message) width))
        message
      (truncate-string-to-width (concat (substring message 0 end) "…")
                                width nil nil "…"))))

(defun one-line-echo-set-message (message)
  "Return the part of MESSAGE for the echo area.
This is a function for `set-message-functions'."
  (let* ((text (string-trim-right message "\n+"))
         (line (one-line-echo--first-line text)))
    ;; A timer, such as the one of Eldoc, runs while Emacs is idle.  Its messages do not open a window.
    (setq one-line-echo--pending
          (and (not (equal line text))
               (not (current-idle-time))
               (cons line text)))
    line))

(defun one-line-echo--show ()
  "Show the message of the last command in a window if it was cut."
  (when one-line-echo--pending
    (let ((pending one-line-echo--pending))
      (setq one-line-echo--pending nil)
      (when (and (equal (current-message) (car pending))
                 (not (active-minibuffer-window)))
        (with-current-buffer (get-buffer-create "*Long Message*")
          (let ((inhibit-read-only t))
            (erase-buffer)
            (insert (cdr pending))
            (goto-char (point-min)))
          (special-mode)
          (setq one-line-echo--window
                (display-buffer (current-buffer)
                                '(display-buffer-in-side-window
                                  (side . bottom) (slot . 0)
                                  (window-height . fit-window-to-buffer)))))))))

(defun one-line-echo--hide ()
  "Remove the window of a long message, unless it is selected."
  (when one-line-echo--window
    (when (and (window-live-p one-line-echo--window)
               (not (eq one-line-echo--window (selected-window)))
               (equal (buffer-name (window-buffer one-line-echo--window))
                      "*Long Message*"))
      (quit-restore-window one-line-echo--window 'bury))
    (setq one-line-echo--window nil)))

(defun one-line-echo--fit-prompt ()
  "Let the minibuffer grow if its prompt is longer than one line."
  (let ((prompt (minibuffer-prompt)))
    (when (and prompt
               (or (string-search "\n" prompt)
                   (>= (string-width prompt) (window-width (minibuffer-window)))))
      (setq-local max-mini-window-height one-line-echo-prompt-height))))

(setq max-mini-window-height 1)
(add-hook 'minibuffer-setup-hook #'one-line-echo--fit-prompt)
(add-hook 'pre-command-hook #'one-line-echo--hide)
(add-hook 'post-command-hook #'one-line-echo--show)

(provide 'one-line-echo)

;;; one-line-echo.el ends here
