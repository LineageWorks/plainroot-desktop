-- Small, isolated Hyprland config for testing PlainrootDE applications.
-- This file does not load the user's normal Hyprland configuration.

hl.monitor({
    output   = "",
    mode     = os.getenv("PLAINROOT_DEBUG_MONITOR_MODE") or "preferred",
    position = "auto",
    scale    = tonumber(
        os.getenv("PLAINROOT_DEBUG_MONITOR_SCALE") or "1.0") or 1.0,
    transform = tonumber(os.getenv("PLAINROOT_DEBUG_MONITOR_TRANSFORM") or "0"),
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
hl.bind("ALT + SUPER + A", hl.dsp.exec_cmd([["$PLAINROOT_APPEARANCE_BIN"]]))
local editor_bin = os.getenv("PLAINROOT_EDITOR_BIN")
if editor_bin and editor_bin ~= "" then
    hl.bind("ALT + SUPER + E", hl.dsp.exec_cmd([["$PLAINROOT_EDITOR_BIN"]]))
end
local calculator_bin = os.getenv("PLAINROOT_CALCULATOR_BIN")
if calculator_bin and calculator_bin ~= "" then
    hl.bind("ALT + SUPER + C", hl.dsp.exec_cmd([["$PLAINROOT_CALCULATOR_BIN"]]))
end
hl.bind("ALT + SUPER + M", hl.dsp.exec_cmd([["$PLAINROOT_SYSTEM_MONITOR_BIN"]]))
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
    -- Update only the private D-Bus activation environment after the nested
    -- compositor has chosen its Wayland socket. Do not update host systemd.
    hl.exec_cmd("XDG_CURRENT_DESKTOP=Hyprland XDG_SESSION_TYPE=wayland " ..
        "dbus-update-activation-environment XDG_RUNTIME_DIR WAYLAND_DISPLAY " ..
        "XDG_CURRENT_DESKTOP XDG_SESSION_TYPE")
    hl.exec_cmd([["$PLAINROOT_DEBUG_MONITOR_SETUP"]])
end)
