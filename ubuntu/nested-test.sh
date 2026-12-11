#!/bin/sh
# hypr-nested-test: try this config in a window inside your current Wayland
# session (another Hyprland, GNOME, KDE...) without touching that session.
#   hypr-nested-test            start it
#   systemctl --user stop hypr-nested.scope   stop it and every child
#
# - Own systemd scope: stopping it kills Quickshell, awww, wl-paste... too.
# - Own D-Bus session: its notification server and tray don't fight the
#   host's (Quickshell would otherwise queue behind the host's daemon).
# - LIBSEAT_BACKEND=none-nested: no seat, so Hyprland treats itself as
#   nested. Otherwise libseat's builtin backend opens one and Hyprland
#   0.57 runs `systemctl --user import-environment DISPLAY WAYLAND_DISPLAY
#   PATH XDG_DATA_DIRS ...` (HYPRLAND_NO_SD_VARS does not cover that path),
#   pointing the host session's D-Bus/systemd activation at the nested
#   compositor until you log out.
# - XDG_CURRENT_DESKTOP/XDG_SESSION_DESKTOP=Hyprland and start-hyprland:
#   what a display manager would give it, so the "managed externally" and
#   "started without start-hyprland" banners don't show.
exec systemd-run --user --scope --unit=hypr-nested --collect dbus-run-session -- \
  env -u HYPRLAND_INSTANCE_SIGNATURE -u AQ_DRM_DEVICES \
  XDG_CURRENT_DESKTOP=Hyprland XDG_SESSION_DESKTOP=Hyprland \
  LIBSEAT_BACKEND=none-nested HYPRLAND_NO_SD_VARS=1 HYPRLAND_NO_SD_NOTIFY=1 \
  start-hyprland
