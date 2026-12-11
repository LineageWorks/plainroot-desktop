# Changelog

## Unreleased

- Wrap localized About descriptions in narrow windows and support vertical keyboard scrolling.

- Track component changes in About, Launcher, Wallpaperd, and the shared Scripts repository.

- Preserve user Vim and WezTerm files when applying Appearance palettes.

- Preserve Starship configuration values and custom colors in generated Appearance palettes.

- Discover wallpapers in the configured XDG Pictures folder across Appearance and plainroot-ctl.

- Undo and redo committed desktop widget moves and resizes with Ctrl+Z and Ctrl+Shift+Z.

- Keep desktop widget placement previews attached to their original widget and
  discard them when the editor loses focus or its output changes.

- Report the failed Appearance export in plainroot-ctl and document how to
  load the generated application and shell themes.
- Give private session mounts time to close before removing runtime files,
  and record the session's exit status after cleanup.
- Keep the Russian File Chooser available at its default size by stacking
  visibility and storage controls when their translated labels need more room.
- Use the standard XDG config fallback in the standalone File Chooser and the portal.
- Restore the active palette in running GTK 4 applications after theme changes.

## 0.1.0

- Establish the first versioned Desktop aggregate for the shell, Settingsd,
  Appearance, System Monitor, and the native File Chooser.
- The native File Chooser accepts Escape to cancel portal requests and return
  focus to the requesting application.
- The File Chooser portal answers accessibility queries between requests.
- The File Chooser preview heading fits beside its compact close action.
- Qualified Notification Center expiry, retained actions, and keyboard focus
  in English and Arabic.
- Give agent debug sessions and headless sessions a private home for
  home-relative exports.
- File Chooser reads Places bookmarks through the shared Toolkit reader.
- Verified Panel's adaptive reservation during fractional scaling and output
  hotplug with Vulkan validation enabled.
- Fixed an idle CPU loop in Panel's Wayland workspace and title provider.
- Verified widget placement, keyboard nudging, and save-failure recovery
  using English and Arabic widget layouts.
- System Monitor clears unavailable live readings and recovers when its
  providers return, preserving the selected network interface.
- System Monitor loads its manifest, views, and graph specifications through
  one open directory. Staged executables use their installed bundle.
- System Monitor reflows enlarged CPU labels and wraps chart hints. Native
  checks passed at phone, tablet, and laptop sizes in all five locales.
- Appearance rejects a stale Apply when the output's wallpaper color,
  image, or effects changed while the request was in progress.
- Appearance announces Apply results through the screen reader without moving
  keyboard focus.
- Storaged cancels pending mount and unmount requests when their D-Bus
  requester disconnects before systemd dispatch.
- `plainroot-ctl network disconnect` accepts mount IDs copied from
  `plainroot-ctl network list`.
- Storaged can shut down while its event loop is idle.
