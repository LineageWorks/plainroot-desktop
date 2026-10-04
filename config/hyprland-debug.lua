-- Small, isolated Hyprland config for testing Lattice applications.
-- This file does not load the user's normal Hyprland configuration.

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})

hl.config({
    general = {
        gaps_in = 0,
        gaps_out = 0,
        border_size = 1,
        layout = "dwindle",
    },
    decoration = {
        rounding = 0,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        shadow = { enabled = false },
        blur = { enabled = false },
    },
    animations = {
        enabled = false,
    },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
    },
})

hl.bind("ALT + SUPER + RETURN", hl.dsp.exec_cmd("wezterm"))
hl.bind("ALT + SUPER + A", hl.dsp.exec_cmd([["$LATTICE_APPEARANCE_BIN"]]))
hl.bind("ALT + SUPER + Q", hl.dsp.window.close())
hl.bind("ALT + SUPER + SHIFT + Q", hl.dsp.exit())
hl.bind("ALT + SUPER + LEFT", hl.dsp.focus({ workspace = "e-1" }))
hl.bind("ALT + SUPER + RIGHT", hl.dsp.focus({ workspace = "e+1" }))

for workspace = 1, 9 do
    local key = tostring(workspace)
    hl.bind("ALT + SUPER + " .. key, hl.dsp.focus({ workspace = workspace }))
    hl.bind("ALT + SUPER + SHIFT + " .. key,
        hl.dsp.window.move({ workspace = workspace }))
end

hl.on("hyprland.start", function()
    hl.exec_cmd("wezterm")
    hl.exec_cmd([[
        "$LATTICE_WALLPAPERD_BIN" --run --headless --debug \
            --config "$LATTICE_WALLPAPERD_CONFIG"
    ]])
end)
