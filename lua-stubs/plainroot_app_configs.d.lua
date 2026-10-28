---@meta

---@alias plainroot.config.RGBA { r: number, g: number, b: number, a: number }

---@class plainroot.wallpaperd.OutputConfig
---@field image string|false?
---@field audio_reactive boolean?
---@field audio_gain number?
---@field background plainroot.config.RGBA?

---@class plainroot.wallpaperd.SoundVisualizerSettings
---@field view string? Built-in name or Lua view path. Common names: bars, wave, wave_line, spectrum_waves.
---@field output string? Wayland output name.
---@field center boolean?
---@field bar_count integer? Requested rendered bars, from 0 to 1024.
---@field sample_count integer? Cava analysis bins, from 1 to 2048.
---@field spectrum_autosens integer?
---@field spectrum_noise_reduction number?
---@field spectrum_low_cutoff number?
---@field spectrum_high_cutoff number?
---@field gap number?
---@field corner_radius number?
---@field color_r number?
---@field color_g number?
---@field color_b number?
---@field color_a number?

---@class plainroot.wallpaperd.Plugin
---@field path string Shared-library path.
---@field settings table<string, string|number|boolean>? Plugin-specific scalar settings; each plugin owns its schema.

---@class plainroot.wallpaperd.Config: plainroot.wallpaperd.OutputConfig
---@field fonts string[]?
---@field plugins (plainroot.wallpaperd.Plugin|string)[]? Plugin tables or direct shared-library paths.
---@field default plainroot.wallpaperd.OutputConfig?
---@field outputs table<string, plainroot.wallpaperd.OutputConfig>?

---@alias plainroot.panel.MonitorSelection 'all'|string|string[]
---@alias plainroot.panel.Anchor 'top'|'bottom'|'start'|'end'
---@alias plainroot.panel.Direction 'ltr'|'rtl'

---@class plainroot.panel.Panel
---@field id string
---@field monitors plainroot.panel.MonitorSelection?
---@field deny_monitors plainroot.panel.MonitorSelection?
---@field anchor plainroot.panel.Anchor?
---@field direction plainroot.panel.Direction?
---@field background string Hex color in #RRGGBB format.

---@class plainroot.panel.Config
---@field panels plainroot.panel.Panel[]

---@class plainroot.shortcuts.Overrides
---@field help string? Keyboard chord such as F1 or Ctrl+Shift+R.
---@field about string?
---@field reload string?
---@field quit string?
---@field [string] string Other action IDs may be accepted by the owning application.
