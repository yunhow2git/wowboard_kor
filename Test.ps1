$ErrorActionPreference = 'Stop'
$testRoot = $PSScriptRoot
$loveExe = Join-Path $testRoot '.tools\love-11.5-win64\lovec.exe'
if (-not (Test-Path -LiteralPath $loveExe)) { $loveExe = (Get-Command love -ErrorAction Stop).Source }
New-Item -ItemType Directory -Force -Path (Join-Path $testRoot 'artifacts') | Out-Null
Push-Location -LiteralPath $testRoot
try {
    & $loveExe $testRoot --test
    if ($LASTEXITCODE -ne 0) { throw 'Lua tests failed. See artifacts/test-results.txt.' }
} finally { Pop-Location }
