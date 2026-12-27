;;; test-personal-defaults.el --- Tests for the defaults of this fork  -*- lexical-binding: t -*-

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

;;; Code:

(require 'ert)
(require 'pixel-scroll)
(require 'cl-lib)

(ert-deftest personal-defaults-control-z ()
  "C-z undoes on a graphical frame and suspends on a terminal."
  (cl-letf (((symbol-function 'display-graphic-p) (lambda (&rest _) t)))
    (should (eq (key-binding "\C-z") 'undo)))
  (cl-letf (((symbol-function 'display-graphic-p) #'ignore))
    (should (eq (key-binding "\C-z") 'suspend-frame)))
  (should (eq (key-binding "\C-x\C-z") 'suspend-frame)))

(ert-deftest personal-defaults-escape ()
  "The escape key is the same as C-g, and the character ESC is Meta."
  (should (eq (condition-case nil
                  (progn (execute-kbd-macro [escape]) 'finished)
                (quit 'quit))
              'quit))
  (should (equal (lookup-key local-function-key-map [escape]) [?\C-g]))
  (should (eq (get 'escape 'ascii-character) ?\C-g))
  (should (eq (key-binding "\ex") 'execute-extended-command)))

(ert-deftest personal-defaults-replace-selection ()
  "Typed text replaces the active region."
  (should delete-selection-mode)
  (should (memq 'delete-selection-pre-hook (default-value 'pre-command-hook)))
  (with-temp-buffer
    (switch-to-buffer (current-buffer))
    (insert "one two")
    (goto-char (point-min))
    (let ((transient-mark-mode t))
      (push-mark (+ (point) 3) t t)
      (execute-kbd-macro "x"))
    (should (equal (buffer-string) "x two"))))

(ert-deftest personal-defaults-short-answers ()
  "Only a question about losing something needs a full answer."
  (should use-short-answers)
  (dolist (prompt '("Create destination dir `a'? "
                    "File a is write-protected; try to save anyway? "))
    (cl-letf (((symbol-function 'y-or-n-p) (lambda (_) 'short)))
      (should (eq (yes-or-no-p prompt) 'short))))
  (dolist (prompt '("Discard edits and reread from a? "
                    "Modified buffers exist; exit anyway? "
                    "Buffer a modified; kill anyway? "
                    "a has changed since visited or saved.  Save anyway? "
                    "Recursively delete a? "
                    "Permanently delete 1f from the revision history?"
                    "File a exists; overwrite? "))
    (should (yes-or-no-careful-p prompt))))

(ert-deftest personal-defaults-bottom-window ()
  "Help, search results and command output share one window at the bottom."
  (save-window-excursion
    (delete-other-windows)
    (let ((main (selected-window))
          windows)
      (with-temp-buffer
        (insert "one\ntwo\n")
        (occur "one"))
      (push (get-buffer-window "*Occur*") windows)
      (describe-variable 'fill-column)
      (push (get-buffer-window (help-buffer)) windows)
      (shell-command "echo one; echo two")
      (push (get-buffer-window "*Shell Command Output*") windows)
      (should (window-live-p (car windows)))
      (should (eq (window-parameter (car windows) 'window-side) 'bottom))
      (should (= (length (window-list)) 2))
      (should (window-live-p main)))))

(ert-deftest personal-defaults-one-line-echo ()
  "A long message leaves one line in the echo area and opens a window."
  (should (= max-mini-window-height 1))
  (save-window-excursion
    (delete-other-windows)
    (should (equal (one-line-echo-set-message "short") "short"))
    (should-not one-line-echo--pending)
    (let ((long (concat "first\n" (make-string 500 ?x))))
      (should (equal (one-line-echo-set-message long) "first…"))
      (should (equal (cdr one-line-echo--pending) long))
      (cl-letf (((symbol-function 'current-message) (lambda () "first…")))
        (one-line-echo--show))
      (should (get-buffer-window "*Long Message*"))
      (one-line-echo--hide)
      (should-not (get-buffer-window "*Long Message*")))
    (should (< (string-width (one-line-echo-set-message (make-string 500 ?x)))
               (window-width (minibuffer-window))))))

(ert-deftest personal-defaults-long-prompt ()
  "Only a prompt that does not fit in one line makes the minibuffer grow."
  (cl-letf (((symbol-function 'minibuffer-prompt) (lambda () "File: ")))
    (with-temp-buffer
      (one-line-echo--fit-prompt)
      (should-not (local-variable-p 'max-mini-window-height))))
  (cl-letf (((symbol-function 'minibuffer-prompt)
             (lambda () (make-string 500 ?x))))
    (with-temp-buffer
      (one-line-echo--fit-prompt)
      (should (equal max-mini-window-height one-line-echo-prompt-height)))))

(ert-deftest personal-defaults-smooth-page ()
  "The page keys glide on a graphical frame and nowhere else."
  (should pixel-scroll-precision-interpolate-page)
  (should (= pixel-scroll-precision-interpolation-total-time 0.12))
  (cl-letf (((symbol-function 'display-graphic-p) (lambda (&rest _) t)))
    (let ((executing-kbd-macro nil))
      (should (pixel-scroll--smooth-page-p nil))
      (should-not (pixel-scroll--smooth-page-p 3)))
    (let ((executing-kbd-macro t))
      (should-not (pixel-scroll--smooth-page-p nil))))
  (should-not (pixel-scroll--smooth-page-p nil)))

(ert-deftest personal-defaults-gnome-style ()
  "The text area follows the font and the style of GNOME."
  (skip-unless (featurep 'pgtk))
  (should font-use-system-font)
  (should (memq 'gnome-colors-set toolkit-theme-set-functions))
  (let ((custom-enabled-themes nil))
    (unwind-protect
        (dolist (style '(dark light))
          (gnome-colors-set style)
          (should (custom-theme-enabled-p 'gnome))
          (should (string-search
                   (plist-get (alist-get style gnome-colors) :background)
                   (prin1-to-string (get 'default 'theme-face)))))
      (disable-theme 'gnome))))

(provide 'test-personal-defaults)

;;; test-personal-defaults.el ends here
