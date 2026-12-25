#requires -Version 5.1
[CmdletBinding()]
param([switch]$LocalKey)

$ErrorActionPreference = 'Stop'
$config = Import-PowerShellDataFile (Join-Path $PSScriptRoot 'backup.psd1')
$zip = Join-Path $env:ProgramFiles '7-Zip\7z.exe'
if (!(Test-Path -LiteralPath $zip)) { throw 'Install 7-Zip first.' }

function Copy-Setting($source, $target) {
    $item = Get-Item -Force -LiteralPath $source
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Refusing to follow link: $source"
    }
    if ($item.PSIsContainer) {
        [IO.Directory]::CreateDirectory($target) | Out-Null
        foreach ($child in Get-ChildItem -LiteralPath $source -Force) {
            Copy-Setting $child.FullName (Join-Path $target $child.Name)
        }
    } else {
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target)) | Out-Null
        [IO.File]::Copy($source, $target)
    }
}

function Get-FileList($dir) {
    Get-ChildItem -LiteralPath $dir -Recurse -File -Force | ForEach-Object {
        $hash = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
        "$hash  $($_.FullName.Substring($dir.Length + 1))"
    }
}

$base = Join-Path $env:LOCALAPPDATA 'windows-config\backups'
$id = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$work = Join-Path $env:LOCALAPPDATA "windows-config\tmp-$(New-Guid)"
$stage = Join-Path $work 'source'
$check = Join-Path $work 'check'
$archive = Join-Path $work 'settings.7z'
$output = Join-Path $base "$id.7z"
[IO.Directory]::CreateDirectory($base) | Out-Null

if ($LocalKey) {
    $bytes = New-Object byte[] 32
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
    $password = [Convert]::ToBase64String($bytes)
} else {
    $secret = Read-Host 'Archive password (16+ printable ASCII characters, no spaces)' -AsSecureString
    $password = [Net.NetworkCredential]::new('', $secret).Password
    if ($password -notmatch '^[!-~]{16,128}$') { throw 'Expected 16-128 printable ASCII characters without spaces.' }
    $again = Read-Host 'Confirm archive password' -AsSecureString
    if ($password -cne [Net.NetworkCredential]::new('', $again).Password) { throw 'Passwords differ.' }
}

try {
    foreach ($scope in 'UserProfile','AppData','LocalAppData') {
        foreach ($path in $config[$scope]) {
            if ([IO.Path]::IsPathRooted($path) -or ($path -split '[\\/]') -contains '..') { throw 'Invalid source path' }
            Copy-Setting (Join-Path ([Environment]::GetEnvironmentVariable($scope)) $path) (Join-Path $stage "$scope\$path")
        }
    }
    $tasks = Join-Path $stage 'Tasks'
    [IO.Directory]::CreateDirectory($tasks) | Out-Null
    foreach ($name in $config.Tasks) {
        if ($name.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0) { throw 'Invalid task name' }
        $xml = Export-ScheduledTask -TaskPath $config.TaskPath -TaskName $name
        if (!([xml]$xml).Task.Actions) { throw "Invalid task: $name" }
        $xml | Out-File -LiteralPath (Join-Path $tasks "$name.xml") -Encoding Unicode
    }
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'backup.psd1') -Destination $stage
    $expected = @(Get-FileList $stage)
    Push-Location -LiteralPath $stage
    try {
        $password | & $zip a -t7z -mhe=on -p $archive '.\*' | Out-Null
        if ($LASTEXITCODE) { throw 'Archive creation failed.' }
    } finally { Pop-Location }
    $password | & $zip x $archive "-o$check" | Out-Null
    if ($LASTEXITCODE) { throw 'Extraction failed.' }
    if (Compare-Object $expected @(Get-FileList $check) -CaseSensitive) { throw 'Archive content mismatch.' }
    if ($LocalKey) {
        $key = Join-Path $base "$id.dpapi"
        ConvertTo-SecureString $password -AsPlainText -Force | ConvertFrom-SecureString |
            Out-File -LiteralPath $key -Encoding ascii -NoClobber
        $roundtrip = Get-Content -LiteralPath $key | ConvertTo-SecureString
        if ([Net.NetworkCredential]::new('', $roundtrip).Password -cne $password) { throw 'Key check failed.' }
        Write-Warning 'Local key only. Save the password separately before replacing this PC.'
    }
    [IO.File]::Move($archive, $output)
    "Verified $($expected.Count) files: $output"
} finally {
    $password = $null
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
