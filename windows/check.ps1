# Unpack the zip into a folder with a space and an accent in its name, and check it there without the programs of MSYS2.
$ErrorActionPreference = 'Stop'
$folder = Join-Path $env:RUNNER_TEMP "Emacs t$([char]0xE9)st"
Expand-Archive -Path (Get-Item "$PSScriptRoot/out/*.zip") -DestinationPath $folder
$emacs = Get-Item "$folder/*/bin/emacs.exe"
$env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
Remove-Item Env:MSYSTEM -ErrorAction SilentlyContinue
$env:HOME = New-Item -ItemType Directory -Path (Join-Path $env:RUNNER_TEMP 'home')
& $emacs -Q --batch -l "$PSScriptRoot/check.el"
if ($LASTEXITCODE -ne 0) { throw 'A part of the zip is absent' }

# Start it as a user does, with the settings beside the program. Another copy of Emacs has settings in the home folder.
$top = $emacs.Directory.Parent.FullName
New-Item -ItemType Directory -Path "$top/data" | Out-Null
Set-Content "$env:HOME/.emacs" ';;; -*- lexical-binding: t -*-', '(kill-emacs 1)'
Set-Content "$top/data/init.el" ';;; -*- lexical-binding: t -*-', '(add-hook (quote window-setup-hook) (lambda ()
  (run-at-time 5 nil (lambda ()
    (write-region (format "%s, %s, font %s%s" user-init-file window-system (frame-parameter nil (quote font))
                          (if (get-buffer "*Warnings*") (with-current-buffer "*Warnings*" (concat "\n" (buffer-string))) ""))
                  nil (expand-file-name "started.txt" user-emacs-directory))))
  (run-at-time 15 nil (function kill-emacs))))'
Start-Process "$top/Emacs.exe"
foreach ($second in 1..60) {
  if (Test-Path "$top/data/started.txt") { break }
  Start-Sleep 1
}
if (-not (Test-Path "$top/data/started.txt")) { throw 'Emacs.exe did not start with the settings in the folder data' }
Get-Content "$top/data/started.txt"
$warned = Select-String -Quiet -Pattern 'Warning' -Path "$top/data/started.txt"

# A picture of the screen, to look at
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$picture = New-Object System.Drawing.Bitmap $screen.Width, $screen.Height
[System.Drawing.Graphics]::FromImage($picture).CopyFromScreen($screen.Location, [System.Drawing.Point]::Empty, $screen.Size)
$picture.Save("$PSScriptRoot/out/screen.png")

if ($warned) { throw 'Emacs shows a warning at the start' }
