#requires -Version 5.1
[CmdletBinding()]
param(
    [switch]$Save,
    [string]$Baseline
)

$ErrorActionPreference = 'Stop'
$sections = [ordered]@{}
$failed = @()
$root = Split-Path -Parent $PSScriptRoot

if ($Baseline) {
    $before = Get-Content -LiteralPath $Baseline -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($before.version -ne 1 -or !$before.sections) { throw 'Invalid inventory format' }
}

function Read-Section($name, [scriptblock]$collect) {
    try {
        $sections[$name] = @(& $collect | Where-Object { $_ } | Sort-Object -Unique)
    } catch {
        $script:failed += $name
        Write-Warning "$name unavailable ($($_.Exception.GetType().Name))"
    }
}

function Get-ValueNames($key) {
    if (Test-Path -LiteralPath $key) { (Get-Item -LiteralPath $key).Property }
}

Read-Section Apps {
    foreach ($key in 'HKLM:\Software','HKLM:\Software\WOW6432Node','HKCU:\Software') {
        $path = "$key\Microsoft\Windows\CurrentVersion\Uninstall"
        if (Test-Path $path) {
            Get-ChildItem $path | ForEach-Object {
                if (!$_.GetValue('SystemComponent')) { $_.GetValue('DisplayName') }
            }
        }
    }
}
Read-Section Appx {
    Get-AppxPackage | Where-Object { !$_.IsFramework -and !$_.NonRemovable -and !$_.IsResourcePackage } |
        Select-Object -ExpandProperty Name
}
Read-Section Tasks {
    Get-ScheduledTask | Where-Object TaskPath -NotLike '\Microsoft\*' | ForEach-Object {
        $actions = foreach ($action in $_.Actions) {
            if ($action.Execute) { [IO.Path]::GetFileName($action.Execute.Trim('"')) }
            else { $action.CimClass.CimClassName }
        }
        $triggers = $_.Triggers.CimClass.CimClassName -join ','
        "$($_.TaskPath)$($_.TaskName) | $($actions -join ',') | $triggers | enabled=$($_.Settings.Enabled) | $($_.Principal.LogonType) $($_.Principal.RunLevel)"
    }
}
Read-Section Startup {
    foreach ($folder in 'Startup','CommonStartup') {
        $path = [Environment]::GetFolderPath($folder)
        if ($path -and (Test-Path -LiteralPath $path)) {
            Get-ChildItem -LiteralPath $path -File | ForEach-Object { "$folder | $($_.Name)" }
        }
    }
    foreach ($hive in 'HKCU','HKLM') {
        foreach ($branch in 'Software','Software\WOW6432Node') {
            $key = "$($hive):\$branch\Microsoft\Windows\CurrentVersion\Run"
            foreach ($entry in Get-ValueNames $key) { "$key | $entry" }
        }
    }
}
Read-Section StartupApproved {
    foreach ($hive in 'HKCU','HKLM') {
        foreach ($kind in 'Run','Run32','StartupFolder') {
            $key = "$($hive):\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\$kind"
            foreach ($entry in Get-ValueNames $key) {
                $value = (Get-Item -LiteralPath $key).GetValue($entry)
                "$hive $kind | $entry | flag=$($value[0])"
            }
        }
    }
}
Read-Section Services {
    Get-CimInstance Win32_Service | Where-Object {
        $_.PathName -and $_.PathName -notmatch '^"?([A-Za-z]:\\Windows\\|%systemroot%)'
    } | ForEach-Object { "$($_.Name) | $($_.StartMode)" }
}
Read-Section Environment {
    foreach ($scope in 'User','Machine') {
        [Environment]::GetEnvironmentVariables($scope).Keys | ForEach-Object { "$scope | $_" }
    }
}
Read-Section Features {
    Get-CimInstance Win32_OptionalFeature -Filter 'InstallState=1' | Select-Object -ExpandProperty Name
}
Read-Section Firewall {
    Get-NetFirewallRule -PolicyStore PersistentStore -Enabled True -Direction Inbound |
        Where-Object { !$_.Group } | ForEach-Object { "$($_.Action) | $($_.DisplayName)" }
}
Read-Section Network {
    Get-NetIPInterface -AddressFamily IPv4 | ForEach-Object {
        "$($_.InterfaceAlias) | DHCP=$($_.Dhcp) MTU=$($_.NlMtu)"
    }
}
Read-Section Fonts {
    foreach ($hive in 'HKCU','HKLM') {
        foreach ($font in Get-ValueNames "$($hive):\Software\Microsoft\Windows NT\CurrentVersion\Fonts") {
            "$hive | $font"
        }
    }
}
Read-Section Power {
    powercfg.exe /getactivescheme
    if ($LASTEXITCODE) { throw 'powercfg' }
    $sleep = powercfg.exe /query SCHEME_CURRENT SUB_SLEEP STANDBYIDLE
    if ($LASTEXITCODE) { throw 'powercfg' }
    $sleep | Where-Object { $_ -match '0x[0-9a-f]+\s*$' } | Select-Object -Last 2
}
Read-Section Input {
    $kbd = Get-ItemProperty 'HKCU:\Control Panel\Keyboard'
    "speed=$($kbd.KeyboardSpeed) delay=$($kbd.KeyboardDelay)"
    Get-WinUserLanguageList | ForEach-Object { "$($_.LanguageTag) | $($_.InputMethodTips -join ',')" }
    "scancode=$([bool](Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Keyboard Layout').'Scancode Map')"
}
Read-Section WSL {
    $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss'
    if (Test-Path $key) {
        $default = (Get-ItemProperty $key).DefaultDistribution
        Get-ChildItem $key | ForEach-Object {
            if ($_.GetValue('DistributionName')) {
                "$($_.GetValue('DistributionName')) v$($_.GetValue('Version')) default=$($_.PSChildName -eq $default)"
            }
        }
    }
}
Read-Section Manual {
    foreach ($dir in $HOME,"$HOME\bin","$HOME\Applications","$HOME\Scripts",[Environment]::GetFolderPath('DesktopDirectory'),'C:\Tools','C:\bin') {
        if ($dir -and (Test-Path -LiteralPath $dir)) {
            Get-ChildItem -LiteralPath $dir -File | Where-Object Extension -in '.ps1','.bat','.cmd','.exe','.ahk','.lnk' |
                ForEach-Object { $_.FullName.Replace($HOME,'%USERPROFILE%') }
        }
    }
}
Read-Section Profiles {
    foreach ($sub in 'Elgato\StreamDeck\ProfilesV2','Elgato\StreamDeck\ProfilesV3','Elgato\StreamDeck\Plugins','obs-studio\basic\profiles','obs-studio\basic\scenes','inkdrop\packages') {
        $dir = Join-Path $env:APPDATA $sub
        if (Test-Path -LiteralPath $dir) {
            Get-ChildItem -LiteralPath $dir | Where-Object Extension -ne '.bak' | ForEach-Object { "$sub | $($_.Name)" }
        }
    }
}
Read-Section Settings {
    $files = [ordered]@{
        WSL = "$HOME\.wslconfig"
        FancyZones = "$env:LOCALAPPDATA\Microsoft\PowerToys\FancyZones\custom-layouts.json"
        Terminal = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
        WezTerm = "$HOME\.config\wezterm\wezterm.lua"
    }
    foreach ($item in $files.GetEnumerator()) {
        if (Test-Path -LiteralPath $item.Value) {
            "$($item.Key) | $((Get-FileHash -LiteralPath $item.Value -Algorithm SHA256).Hash)"
        }
    }
}

foreach ($name in $sections.Keys) {
    '{0,-18} {1,4}' -f $name,$sections[$name].Count
    if ($Baseline) {
        if ($null -eq $before.sections.$name) { Write-Warning "$name missing from baseline"; continue }
        foreach ($line in $sections[$name]) {
            if ($line -notin $before.sections.$name) { "  + $line" }
        }
        foreach ($line in $before.sections.$name) {
            if ($line -notin $sections[$name]) { "  - $line" }
        }
    }
}
if ($Save) {
    $dir = Join-Path $root '.inventory'
    [IO.Directory]::CreateDirectory($dir) | Out-Null
    $file = Join-Path $dir ("windows-{0:yyyyMMdd-HHmmss-fff}.json" -f (Get-Date))
    $snapshot = [ordered]@{ version=1; captured=(Get-Date -Format o); failed=$failed; sections=$sections }
    $snapshot | ConvertTo-Json -Depth 5 | Out-File -LiteralPath $file -Encoding utf8 -NoClobber
    "Saved $file"
}
if ($failed.Count) { throw "Incomplete inventory: $($failed -join ', ')" }
