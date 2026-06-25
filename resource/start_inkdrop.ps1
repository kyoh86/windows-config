$ErrorActionPreference = "Stop"

$exePath = Join-Path $env:LOCALAPPDATA "inkdrop\Inkdrop.exe"
$processName = "Inkdrop"
$timeoutAt = (Get-Date).AddSeconds(60)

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
$process = Start-Process -FilePath $exePath -PassThru

# Give Electron a chance to finish its first UI pump before touching the window.
try {
    $null = $process.WaitForInputIdle(30000)
} catch {
    # WaitForInputIdle can fail for short-lived launcher processes.
}

Write-Host "Waiting for Inkdrop window..." -ForegroundColor Cyan
$target = $null
$lastHandle = [IntPtr]::Zero
$stableCount = 0

while ((Get-Date) -lt $timeoutAt) {
    Start-Sleep -Milliseconds 300

    $candidates = Get-Process -Name $processName -ErrorAction SilentlyContinue |
        Where-Object { $_.MainWindowHandle -ne 0 -and $_.Responding } |
        Sort-Object StartTime -Descending

    $target = $candidates | Select-Object -First 1
    if ($null -eq $target) {
        $stableCount = 0
        continue
    }

    if ($target.MainWindowHandle -eq $lastHandle) {
        $stableCount++
    } else {
        $lastHandle = $target.MainWindowHandle
        $stableCount = 1
    }

    if ($stableCount -ge 5) {
        break
    }
}

if ($null -eq $target -or $target.MainWindowHandle -eq 0) {
    throw "Timed out waiting for Inkdrop window."
}

Start-Sleep -Seconds 2

$memberDefinition = @"
[DllImport("user32.dll")]
public static extern bool ShowWindowAsync(IntPtr hWnd, int nCmdShow);
"@

$type = Add-Type -Name "WindowUtils$(Get-Random)" -Namespace Win32 -MemberDefinition $memberDefinition -PassThru

# 6 = SW_MINIMIZE. This mirrors a normal minimize more closely than
# SW_SHOWMINIMIZED, which also forces show-state during startup.
$null = $type::ShowWindowAsync($target.MainWindowHandle, 6)
