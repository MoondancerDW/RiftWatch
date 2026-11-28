param([switch]$AllMaps, [switch]$SmokeTest)
$ErrorActionPreference = "Stop"
$project = Split-Path -Parent $PSScriptRoot
$env:PYTHONDONTWRITEBYTECODE = "1"
$env:PYGAME_HIDE_SUPPORT_PROMPT = "1"
$labPackages = Join-Path $env:LOCALAPPDATA "RiftWatchLab\python"
if (Test-Path -LiteralPath $labPackages) {
    $env:PYTHONPATH = (@($env:PYTHONPATH, $labPackages) | Where-Object { $_ }) -join [IO.Path]::PathSeparator
}

$venv = Join-Path $project ".venv"
$localPython = Join-Path $venv "Scripts\python.exe"
$pathPython = Get-Command python.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
$python = $null
$candidates = @(
    $localPython
    (Join-Path $env:LOCALAPPDATA "Programs\Python\Python311\python.exe")
    (Get-Command py.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
    $(if ($pathPython -and $pathPython -notlike "*\WindowsApps\*") { $pathPython })
    (Join-Path $env:USERPROFILE ".cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe")
    $(if ($pathPython -like "*\WindowsApps\*") { $pathPython })
)
foreach ($candidate in $candidates) {
    if (!$candidate -or !(Test-Path -LiteralPath $candidate)) { continue }
    $switches = @()
    if ((Split-Path -Leaf $candidate) -eq "py.exe") { $switches += "-3" }
    try {
        $reported = & $candidate @switches -c "import sys, tkinter; print(sys.executable)" 2>$null
        if ($LASTEXITCODE -eq 0 -and $reported -and (Test-Path -LiteralPath $reported)) {
            $python = $reported
            break
        }
    } catch { continue }
}
if (!$python) { throw "Install Python 3 with Tk from python.org, then launch Play-offline.cmd again." }

$probe = @"
import sys
try:
    from lupa.lua51 import LuaRuntime
    from PIL import Image, ImageTk
    from pygame import mixer
    assert hasattr(mixer.Channel, 'id') and hasattr(Image, 'Resampling')
except (ImportError, AttributeError, AssertionError):
    sys.exit(1)
"@
& $python -c $probe
if ($LASTEXITCODE -ne 0) {
    if (!(Test-Path -LiteralPath $localPython)) {
        & $python -m venv $venv
        if ($LASTEXITCODE -ne 0) { throw "Could not create the local Python environment in $venv." }
    }
    $python = $localPython
    & $python -m pip install --disable-pip-version-check --only-binary=:all: -r (Join-Path $PSScriptRoot "requirements-offline.txt")
    if ($LASTEXITCODE -ne 0) { throw "Could not install the offline emulator dependencies." }
}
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
