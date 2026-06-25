$ErrorActionPreference = "Stop"

$exePath = Join-Path $env:LOCALAPPDATA "inkdrop\Inkdrop.exe"
$processName = "Inkdrop"

if (-not (Test-Path -LiteralPath $exePath)) {
    throw "Inkdrop executable is not found: $exePath"
}

# The startup task should only warm up Inkdrop. If it is already running,
# starting a second instance may trigger Electron's single-instance restore path.
$existing = Get-Process -Name $processName -ErrorAction SilentlyContinue |
    Where-Object { -not $_.HasExited }
if ($existing) {
    Write-Host "Inkdrop is already running." -ForegroundColor Cyan
    exit 0
}

Write-Host "Running Inkdrop..." -ForegroundColor Cyan
$env:INKDROP_START_MINIMIZED = "1"
try {
    Start-Process -FilePath $exePath
} finally {
    Remove-Item Env:\INKDROP_START_MINIMIZED -ErrorAction SilentlyContinue
}
