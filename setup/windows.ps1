Set-ExecutionPolicy RemoteSigned -scope CurrentUser

New-Item -Path ~ -Name Applications -ItemType Directory
New-Item -Path ~ -Name Projects -ItemType Directory

& (Join-Path $PSScriptRoot "apps.ps1") -Install

winget upgrade --all

# WSLの設定を書き込んでおく
Set-content -Path ~/.wslconfig -Value "[wsl2]","networkingMode = Mirrored"

# Inkdropを起動してすぐ最小化するスクリプトをスタートアップタスクに追加しておく（リモートサーバーとして利用）
& (Join-Path $PSScriptRoot "inkdrop.ps1")

# Windows Terminal
Copy-Item -Path ../resource/windows_terminal_settings.json -Destination "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_*\LocalState\settings.json"

# Import .config/WindowsTerminal/settings.json
