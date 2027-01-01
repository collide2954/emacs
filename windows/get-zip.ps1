# Download the zip of a run on GitHub, unpack it and return the full name of its emacs.exe.
param([string] $Run)
$ErrorActionPreference = 'Stop'
if ($Run -notmatch '^[0-9]+$') { throw "Not the number of a run: $Run" }
$folder = Join-Path $env:RUNNER_TEMP "c$Run"
gh run download $Run --repo $env:GITHUB_REPOSITORY --pattern 'emacs-*' --dir $folder
if ($LASTEXITCODE -ne 0) { throw "No zip in the run $Run" }
(Get-ChildItem $folder -Recurse -Filter emacs.exe | Where-Object { $_.Directory.Name -eq 'bin' } | Select-Object -First 1).FullName
