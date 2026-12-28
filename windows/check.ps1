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
