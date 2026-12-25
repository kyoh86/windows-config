$ErrorActionPreference = "Stop"

$exePath = Join-Path $env:LOCALAPPDATA "Programs\Inkdrop\Inkdrop.exe"
$processName = "Inkdrop"

if (-not (Test-Path -LiteralPath $exePath)) {
    throw "Inkdrop executable is not found: $exePath"
}

# The startup task should only warm up Inkdrop. If it is already running,
# starting a second instance may trigger Electron's single-instance restore path.
$sessionId = (Get-Process -Id $PID).SessionId
$existing = Get-Process -Name $processName -ErrorAction SilentlyContinue |
    Where-Object { $_.SessionId -eq $sessionId -and -not $_.HasExited }
if ($existing) {
    Write-Verbose "Inkdrop is already running."
    exit 0
}

# Keep Electron from attaching to the sign-in task's PowerShell console.
$previousNoAttach = $env:ELECTRON_NO_ATTACH_CONSOLE
try {
    $env:ELECTRON_NO_ATTACH_CONSOLE = "1"
    $app = Start-Process -FilePath $exePath -WorkingDirectory (Split-Path -Parent $exePath) -WindowStyle Hidden -PassThru
} finally {
    $env:ELECTRON_NO_ATTACH_CONSOLE = $previousNoAttach
}

# Only close the new main window when Inkdrop will keep running in the tray.
$configPath = Join-Path $env:APPDATA "Inkdrop\config.json"
$config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($config.'*'.core.runInBackground -ne $true) { exit 0 }
$deadline = [DateTime]::UtcNow.AddSeconds(45)
while ([DateTime]::UtcNow -lt $deadline) {
    $app.Refresh()
    if ($app.HasExited) { break }
    if ($app.MainWindowHandle -ne [IntPtr]::Zero) {
        [void]$app.CloseMainWindow()
        break
    }
    Start-Sleep -Milliseconds 100
}
