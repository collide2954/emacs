# Measure how long the Emacs of several zips needs to draw, on one computer and in turns.
# The computers of GitHub differ in speed, so the times of two runs cannot be compared.
# RUNS are the numbers of the runs on GitHub that have the zips, with a space between them.
param([string] $Runs, [int] $Rounds = 4)
$ErrorActionPreference = 'Stop'
try { Set-DisplayResolution -Width 1920 -Height 1080 -Force } catch { "The screen keeps its size: $_" }
$programs = [ordered]@{}
foreach ($run in -split $Runs) {
  if ($run -notmatch '^[0-9]+$') { throw "Not the number of a run: $run" }
  $folder = Join-Path $env:RUNNER_TEMP "c$run"
  gh run download $run --repo $env:GITHUB_REPOSITORY --pattern 'emacs-*' --dir $folder
  if ($LASTEXITCODE -ne 0) { throw "No zip in the run $run" }
  $programs[$run] = (Get-ChildItem $folder -Recurse -Filter emacs.exe | Where-Object { $_.Directory.Name -eq 'bin' } | Select-Object -First 1).FullName
  "$run is $($programs[$run])"
}
$times = [ordered]@{}
foreach ($round in 1..$Rounds) {
  foreach ($run in $programs.Keys) {
    "Round $round, $run"
    foreach ($line in & $programs[$run] -Q --batch -l "$PSScriptRoot/speed-window.el" 2>&1) {
      if ("$line" -match '^ *([0-9.]+)  (.+)$') {
        if (-not $times.Contains($Matches[2])) { $times[$Matches[2]] = @{} }
        $times[$Matches[2]][$run] += , [double] $Matches[1]
      } else { "$line" }
    }
  }
}
# The median of the rounds, then the shortest and the longest time
foreach ($what in $times.Keys) {
  $what
  foreach ($run in $programs.Keys) {
    $sorted = @($times[$what][$run] | Sort-Object)
    '{0,10:n1}  {1,8:n1} to {2,8:n1}  {3}' -f (($sorted[[int][math]::Floor(($sorted.Count - 1) / 2)] + $sorted[[int][math]::Floor($sorted.Count / 2)]) / 2), $sorted[0], $sorted[-1], $run
  }
}
