local wezterm = require("wezterm")
local act = wezterm.action
local config = wezterm.config_builder()

local neovim = "WSL:Ubuntu:Neovim"
config.default_domain = neovim
config.wsl_domains = {
  { name = neovim, distribution = "Ubuntu", default_cwd = "~", default_prog = { "/bin/zsh", "-lic", "exec nvim" } },
  { name = "WSL:Ubuntu", distribution = "Ubuntu", default_cwd = "~" },
  { name = "WSL:Minecraft", distribution = "Minecraft", default_cwd = "~" },
}

-- Give each Windows shell its own domain so splits use the same shell.
local function shell(name, args)
  return wezterm.exec_domain(name, function(cmd)
    cmd.args = cmd.args or args
    return cmd
  end)
end

config.exec_domains = {
  shell("Windows PowerShell", { "powershell.exe" }),
  shell("cmd", { "cmd.exe" }),
  shell("Git Bash", { [[C:\Program Files\Git\bin\bash.exe]], "--login", "-i" }),
}

local function profile(label, domain)
  return { label = label, domain = { DomainName = domain or label } }
end

config.launch_menu = {
  profile("Neovim / Ubuntu", neovim),
  profile("Ubuntu", "WSL:Ubuntu"),
  profile("Windows PowerShell"),
  profile("cmd"),
  -- Azure's connection provider is built into Windows Terminal.
  {
    label = "Azure Cloud Shell (Windows Terminal)",
    domain = { DomainName = "local" },
    args = { "wt.exe", "-w", "new", "new-tab", "-p", "Azure Cloud Shell" },
  },
  profile("Git Bash"),
  profile("Minecraft", "WSL:Minecraft"),
}

local launcher = act.ShowLauncherArgs({ flags = "LAUNCH_MENU_ITEMS" })
config.keys = {
  { key = "DownArrow", mods = "CTRL|SHIFT", action = launcher },
  { key = "l", mods = "ALT", action = launcher },
  { key = "f", mods = "CTRL|SHIFT", action = act.Search("CurrentSelectionOrEmptyString") },
  { key = "n", mods = "CTRL|SHIFT", action = act.SpawnWindow },
  {
    key = "d",
    mods = "ALT|SHIFT",
    action = wezterm.action_callback(function(window, pane)
      local size = pane:get_dimensions()
      local direction = size.pixel_width >= size.pixel_height and "Right" or "Down"
      window:perform_action(act.SplitPane({ direction = direction, command = { domain = "CurrentPaneDomain" } }), pane)
    end),
  },
}

-- Consume horizontal wheel events before the alternate screen turns them into arrows.
config.mouse_bindings = {
  { event = { Down = { streak = 1, button = { WheelLeft = 1 } } }, mods = "NONE", action = act.Nop },
  { event = { Down = { streak = 1, button = { WheelRight = 1 } } }, mods = "NONE", action = act.Nop },
  { event = { Down = { streak = 1, button = "Right" } }, mods = "NONE", action = act.PasteFrom("Clipboard") },
  { event = { Down = { streak = 1, button = "Left" } }, mods = "CTRL", action = act.Nop },
  { event = { Up = { streak = 1, button = "Left" } }, mods = "CTRL", action = act.OpenLinkAtMouseCursor },
}
-- Keep the selection for Ctrl+Shift+C without changing the clipboard on release.
for streak = 1, 3 do
  table.insert(config.mouse_bindings, { event = { Up = { streak = streak, button = "Left" } }, mods = "NONE", action = act.Nop })
end

config.initial_cols = 120
config.initial_rows = 45
config.window_decorations = "INTEGRATED_BUTTONS|RESIZE"
config.hide_tab_bar_if_only_one_tab = true
config.window_frame = {
  active_titlebar_bg = "#000000",
  inactive_titlebar_bg = "#000000",
}
config.colors = {
  tab_bar = {
    active_tab = { bg_color = "#000000", fg_color = "#E6E3E3" },
    inactive_tab = { bg_color = "#000000", fg_color = "#A09999" },
    new_tab = { bg_color = "#000000", fg_color = "#E6E3E3" },
  },
}
config.window_padding = { left = 0, right = 0, top = 0, bottom = 0 }
local fonts = { "PlemolJP HS", "Symbols Nerd Font Mono" }
config.font = wezterm.font_with_fallback(fonts)
config.font_size = 12
config.bold_brightens_ansi_colors = "No"
-- WezTerm otherwise selects PlemolJP HS ExtraLight for dim text in Codex.
local italic_font = wezterm.font_with_fallback(fonts, { italic = true })
config.font_rules = {
  { intensity = "Bold", italic = false, font = config.font },
  { intensity = "Bold", italic = true, font = italic_font },
  { intensity = "Half", italic = false, font = config.font },
  { intensity = "Half", italic = true, font = italic_font },
}
config.default_cursor_style = "SteadyBlock"
config.color_schemes = {
  momiji = {
    foreground = "#E6E3E3",
    background = "#140C0C",
    cursor_bg = "#FFD791",
    cursor_border = "#FFD791",
    cursor_fg = "#140C0C",
    selection_bg = "#FFFFFF",
    selection_fg = "#140C0C",
    ansi = { "#140C0C", "#DA5774", "#348C4E", "#E7A82B", "#4884D2", "#A55AAA", "#1F90A8", "#A09999" },
    brights = { "#5A4E4E", "#F5875B", "#9ABE86", "#FFD791", "#89B7E1", "#EEA1D1", "#69B2AC", "#E6E3E3" },
  },
}
config.color_scheme = "momiji"

local function tab_title(tab)
  local pane = wezterm.mux.get_pane(tab.active_pane.pane_id)
  if pane and pane:get_domain_name() == neovim then
    return "Neovim"
  end
  return tab.active_pane.title
end

wezterm.on("format-tab-title", tab_title)
wezterm.on("format-window-title", tab_title)

return config
