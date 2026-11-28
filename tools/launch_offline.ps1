param([switch]$AllMaps, [switch]$SmokeTest)
$ErrorActionPreference = "Stop"
$project = Split-Path -Parent $PSScriptRoot
$env:PYTHONPATH = Join-Path $env:LOCALAPPDATA "RiftWatchLab\python"
$env:PYTHONDONTWRITEBYTECODE = "1"
$python = Join-Path $env:LOCALAPPDATA "Programs\Python\Python311\python.exe"
if (!(Test-Path -LiteralPath $python)) { $python = (Get-Command python.exe).Source }
$script = Join-Path $PSScriptRoot "play_offline.py"
$guard = Join-Path $env:USERPROFILE "CodexControl\Guard.ps1"
$testArgs = @()
if ($AllMaps) { $testArgs += "--all-maps" }
elseif ($SmokeTest) { $testArgs += "--smoke-test" }
if (Test-Path -LiteralPath $guard) {
    $arguments = (@('"' + $script + '"') + $testArgs) -join ' '
    & $guard -Mode Operation -Executable $python -Arguments $arguments -WorkingDirectory $project
} else {
    & $python $script @testArgs
    exit $LASTEXITCODE
}
