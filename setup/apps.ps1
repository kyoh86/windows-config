#requires -Version 5.1
[CmdletBinding(DefaultParameterSetName='Audit')]
param(
    [Parameter(ParameterSetName='Audit')][string]$ExportFile,
    [Parameter(ParameterSetName='Install', Mandatory)][switch]$Install,
    [Parameter(ParameterSetName='Install')][switch]$WhatIf
)

$ErrorActionPreference = 'Stop'
$policy = @{}
$config = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'apps.psd1')
foreach ($group in $config.Keys) {
    if ($group -notin 'Install','Review','Ignore') { throw "Unknown group: $group" }
    foreach ($key in $config[$group]) {
        if ($key -notmatch '^(winget|msstore)/[a-z0-9][a-z0-9._+-]*$') { throw "Invalid package: $key" }
        if ($policy.ContainsKey($key)) { throw "Duplicate package: $key" }
        $policy[$key] = $group
    }
}
if (!$policy.Count) { throw 'Empty apps.psd1' }

if ($Install) {
    $errors = @()
    foreach ($key in $config.Install) {
        $source, $id = $key -split '/', 2
        $options = @('install','--id',$id,'--exact','--source',$source)
        if ($WhatIf) { "winget $options"; continue }
        & winget.exe @options
        if ($LASTEXITCODE) { $errors += "$key ($LASTEXITCODE)" }
    }
    if ($errors.Count) { Write-Warning "Check WinGet results: $($errors -join ', ')" }
    return
}

$installed = @{}
$temporary = $null
try {
    if (!$ExportFile) {
        $temporary = Join-Path $env:TEMP "windows-config-$(New-Guid).json"
        & winget.exe export -o $temporary --disable-interactivity | Out-Null
        if ($LASTEXITCODE) { throw "winget export failed ($LASTEXITCODE)" }
        $ExportFile = $temporary
    }
    $data = Get-Content -LiteralPath $ExportFile -Raw -Encoding UTF8 | ConvertFrom-Json
    if (!$data.Sources) { throw 'Missing WinGet sources' }
    foreach ($source in $data.Sources) {
        $name = $source.SourceDetails.Name
        if (!$name -or $null -eq $source.Packages) { throw 'Invalid WinGet source' }
        foreach ($package in $source.Packages) {
            if (!$package.PackageIdentifier) { throw 'Missing package ID' }
            $installed["$name/$($package.PackageIdentifier)"] = $true
        }
    }
} finally {
    if ($temporary -and (Test-Path -LiteralPath $temporary)) { Remove-Item -LiteralPath $temporary }
}

foreach ($key in @($policy.Keys + $installed.Keys | Sort-Object -Unique)) {
    $status = if (!$policy.ContainsKey($key)) { 'New' }
        elseif ($policy[$key] -eq 'Install') {
            if ($installed.ContainsKey($key)) { 'Managed' } else { 'NotExported' }
        } elseif ($installed.ContainsKey($key)) { $policy[$key] }
        else { continue }
    [pscustomobject]@{ Status=$status; Package=$key }
}
