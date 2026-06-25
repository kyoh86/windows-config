Set-ExecutionPolicy RemoteSigned -scope CurrentUser

New-Item -Path ~ -Name Applications -ItemType Directory
New-Item -Path ~ -Name Projects -ItemType Directory

winget install 7zip.7zip
winget install Adobe.CreativeCloud
winget install AgileBits.1Password
winget install Amazon.Kindle
winget install AppWork.JDownloader
winget install Discord.Discord
winget install Docker.DockerDesktop
winget install EPSON.EpsonScan2
winget install Elgato.StreamDeck
winget install Figma.Figma
winget install Git.Git
winget install Google.Chrome
winget install Google.Chrome.EXE
winget install Google.Drive
winget install Google.JapaneseIME
winget install Inkdrop.Inkdrop
winget install JannisX11.Blockbench
winget install Logitech.LogiTune
winget install Logitech.OptionsPlus
winget install Microsoft.PowerShell
winget install Microsoft.Teams
winget install Microsoft.VisualStudioCode
winget install Microsoft.WSL
winget install Microsoft.WindowsTerminal
winget install Nota.Gyazo
winget install OBSProject.OBSStudio
winget install Ollama.Ollama
winget install RARLab.WinRAR
winget install SlackTechnologies.Slack
winget install Tailscale.Tailscale
winget install Valve.Steam
winget install VideoLAN.VLC
winget install XP89DCGQ3K6VLD
winget install Xmind.Xmind
winget install Yamaha.SteinbergUSBDriver
winget install Zoom.Zoom.EXE
winget install equalsraf.win32yank
winget install inkdrop
winget install wez.wezterm

winget upgrade --all

# WSLの設定を書き込んでおく
Set-content -Path ~/.wslconfig -Value "[wsl2]","networkingMode = Mirrored"

# Inkdropを起動してすぐ最小化するスクリプトをスタートアップタスクに追加しておく（リモートサーバーとして利用）
$User = "kyoh86"
$Script = "~\Applications\start_inkdrop.ps1"
$InkdropConfig = Join-Path $env:APPDATA "inkdrop"
New-Item -Path $InkdropConfig -ItemType Directory -Force
Copy-Item -Path ../resource/start_inkdrop.ps1 -Destination $Script
Copy-Item -Path ../resource/inkdrop_init.js -Destination (Join-Path $InkdropConfig "init.js")

$Startup = New-ScheduledTaskTrigger -AtLogOn -User $User
$Action = New-ScheduledTaskAction -Execute powershell -Argument "-ExecutionPolicy ByPass -WindowStyle Hidden -File `"$Script`""
Register-ScheduledTask -User $User -TaskName "Startup Inkdrop" -TaskPath "\kyoh86-personal\" -Trigger $Startup -Action $Action

# Windows Terminal
Copy-Item -Path ../resource/windows_terminal_settings.json -Destination "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_*\LocalState\settings.json"

# Import .config/WindowsTerminal/settings.json
