$ErrorActionPreference = 'Stop'
$previewRoot = $PSScriptRoot
$bundledLove = Join-Path $previewRoot '.tools\love-11.5-win64\love.exe'
if (Test-Path -LiteralPath $bundledLove) {
    $loveExe = $bundledLove
} else {
    $loveCommand = Get-Command love -ErrorAction SilentlyContinue
    if (-not $loveCommand) {
        throw 'LÖVE 11.5 is required. Install it from https://love2d.org/ and add love.exe to PATH.'
    }
    $loveExe = $loveCommand.Source
}
# This launcher is explicitly for an interactive window requested by its user.
Push-Location -LiteralPath $previewRoot
try { & $loveExe $previewRoot } finally { Pop-Location }
