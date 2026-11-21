-- Legacy wallpaperd configuration example for plainroot-wallpaperd-migrate.
-- The old plugin path is read as data by the migrator.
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
        -- Leave output unset to follow the default monitor.
        center = true,
        bar_count = 64,
        sample_count = 800,
        spectrum_autosens = 1,
        spectrum_noise_reduction = 0.77,
        spectrum_low_cutoff = 50,
        spectrum_high_cutoff = 10000,
        gap = 4,
        corner_radius = 6,
      },
    },
  },
}
