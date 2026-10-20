-- Workspace wallpaperd configuration used by the nested Hyprland session.
-- Paths in this source config are relative to this file. Staging replaces the
-- plugin path with its absolute workspace build-tree location.
return {
  default = {
    image = "/usr/share/backgrounds/forest-6706559_1920.jpg",
    audio_reactive = true,
    audio_gain = 0.4,
    background = { r = 0.015, g = 0.02, b = 0.04, a = 1.0 },
  },
  plugins = {
    {
      path = "../build/plainroot-wallpaperd/libplainroot-sound-visualizer.so",
      settings = {
        view = "bars",
        -- Leave output unset so nested sessions can use their generated name.
        center = true,
        bar_count = 64,
        sample_count = 800,
        spectrum_autosens = 1,
        spectrum_noise_reduction = 0.77,
        spectrum_low_cutoff = 50,
        spectrum_high_cutoff = 10000,
        gap = 4,
        corner_radius = 6,
        -- Exposed to Lua views as ctx.theme.colors.primary.
        color_r = 0.25,
        color_g = 0.8,
        color_b = 1.0,
        color_a = 1.0,
      },
    },
  },
}
