;;; gnome-colors.el --- Follow the light or dark style of GNOME  -*- lexical-binding: t -*-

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

;; The colors are those of a text view in libadwaita.  They are the settings
;; of the theme `gnome', which is below each theme that you load, so another
;; theme replaces them.  GTK draws the menus and the tool bar.

;;; Code:

(defconst gnome-colors
  '((light :foreground "#333338" :background "#ffffff" :region "#c2daf7")
    (dark :foreground "#ffffff" :background "#1d1d20" :region "#243c5b"))
  "The colors for each style of GNOME.
The region is the blue accent at 30% over the background.")

(deftheme gnome "The colors of GNOME, light or dark like the desktop.")

(defun gnome-colors-set (style)
  "Use the colors of GNOME for STYLE, which is `light' or `dark'.
This is a function for `toolkit-theme-set-functions'."
  (when-let* ((colors (alist-get style gnome-colors)))
    (custom-theme-set-faces
     'gnome
     `(default ((((type graphic))
                 :foreground ,(plist-get colors :foreground)
                 :background ,(plist-get colors :background))))
     `(region ((((type graphic))
                :extend t :background ,(plist-get colors :region)))))
    (unless (custom-theme-enabled-p 'gnome)
      ;; Below the themes that are already there.
      (let ((themes custom-enabled-themes))
        (enable-theme 'gnome)
        (mapc #'enable-theme (reverse themes))))
    (dolist (frame (frame-list))
      (when (display-graphic-p frame)
        (frame-set-background-mode frame)))))

(add-hook 'toolkit-theme-set-functions #'gnome-colors-set)

(provide 'gnome-colors)

;;; gnome-colors.el ends here
