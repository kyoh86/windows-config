# Configure only the current user's Inkdrop launch at sign-in.
$ErrorActionPreference = "Stop"
$identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
$taskName = "Startup Inkdrop"
$taskPath = "\kyoh86-personal\"
$resources = Join-Path $PSScriptRoot "..\resource"
$entry = Join-Path $resources "start_inkdrop.ps1"
$init = Join-Path $env:APPDATA "inkdrop\init.js"
$exe = Join-Path $env:LOCALAPPDATA "Programs\Inkdrop\Inkdrop.exe"
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    throw "Inkdrop executable is not found: $exe"
}

# Existing PCs may have the singular directory. Keep a single installed copy.
$launcher = Join-Path $HOME "Application\start_inkdrop.ps1"
if (-not (Test-Path -LiteralPath $launcher -PathType Leaf)) {
    $launcher = Join-Path $HOME "Applications\start_inkdrop.ps1"
}
$existing = Get-ScheduledTask -TaskName $taskName -TaskPath $taskPath -ErrorAction SilentlyContinue
if ($existing) {
    $owners = @($env:USERNAME, $identity.Name, $identity.User.Value)
    if ($existing.Principal.UserId -notin $owners -or
        $existing.Triggers.Count -ne 1 -or
        $existing.Triggers[0].CimClass.CimClassName -ne "MSFT_TaskLogonTrigger" -or
        $existing.Triggers[0].UserId -notin $owners -or
        $existing.Actions.Count -ne 1 -or
        $existing.Actions[0].Arguments -notmatch 'start_inkdrop\.ps1') {
        throw "Unexpected task with the same name. Check it before updating."
    }
}

# Preserve any user customizations in the Inkdrop initialization script.
if (-not (Test-Path -LiteralPath $init)) {
    New-Item -ItemType Directory -Path (Split-Path -Parent $init) -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $resources "inkdrop_init.js") -Destination $init
}
New-Item -ItemType Directory -Path (Split-Path -Parent $launcher) -Force | Out-Null
Copy-Item -LiteralPath $entry -Destination $launcher -Force

$powerShell = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
$arguments = '-NoLogo -NoProfile -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "{0}"' -f $launcher
$action = New-ScheduledTaskAction -Execute $powerShell -Argument $arguments
$principal = New-ScheduledTaskPrincipal -UserId $identity.Name -LogonType Interactive -RunLevel Limited
if ($existing) {
    # Preserve the trigger and settings on an existing machine.
    Set-ScheduledTask -TaskName $taskName -TaskPath $taskPath -Action $action -Principal $principal
} else {
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $identity.Name
    Register-ScheduledTask -TaskName $taskName -TaskPath $taskPath -Trigger $trigger -Action $action -Principal $principal
}
