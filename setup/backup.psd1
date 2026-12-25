@{
    UserProfile = @('.wslconfig', '.config\wezterm\wezterm.lua')
    AppData = @(
        'Elgato\StreamDeck\ProfilesV2'
        'Elgato\StreamDeck\ProfilesV3'
        'obs-studio\basic\profiles'
        'obs-studio\basic\scenes'
        'obs-studio\global.ini'
        'obs-studio\user.ini'
    )
    LocalAppData = @(
        'Microsoft\PowerToys\FancyZones\custom-layouts.json'
        'Microsoft\PowerToys\FancyZones\layout-hotkeys.json'
        'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'
    )
    TaskPath = '\kyoh86-personal\'
    Tasks = @('Startup Inkdrop', 'WSL2 start on boot')
}
