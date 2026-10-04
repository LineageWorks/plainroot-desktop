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

local launching = {}

local function window_for_app(app_name)
    for _, window in ipairs(hl.get_windows()) do
        local class = string.lower(window.class or "")
        if string.find(class, app_name, 1, true) then
            return window
        end
    end
    return nil
end

local function launch_or_focus(app_name, command)
    local existing = window_for_app(app_name)
    if existing ~= nil then
        hl.dispatch(hl.dsp.focus({ window = existing }))
        return
    end
    if launching[app_name] then return end

    launching[app_name] = true
    hl.exec_cmd(command)
    hl.timer(function()
        launching[app_name] = false
    end, { timeout = 2500, type = "oneshot" })
end

hl.on("window.open", function(window)
    local class = string.lower(window.class or "")
    for _, app_name in ipairs({ "wezterm", "appearance" }) do
        if string.find(class, app_name, 1, true) then
            launching[app_name] = false
        end
    end
end)

hl.bind("ALT + SUPER + RETURN", function()
    launch_or_focus("wezterm", "wezterm")
end)
hl.bind("ALT + SUPER + A", function()
    launch_or_focus("appearance", '"$LATTICE_APPEARANCE_BIN"')
end)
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
    launch_or_focus("wezterm", "wezterm")
    hl.exec_cmd([[
        "$LATTICE_WALLPAPERD_BIN" --run --headless --debug \
            --config "$LATTICE_WALLPAPERD_CONFIG"
    ]])
end)
