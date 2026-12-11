#!/bin/sh
# switch-theme.sh <Name> -- trimmed theme switcher for the Ubuntu variant.
#
# Only touches things that exist solely for the Hyprland session:
#   wallpaper (awww), kitty, Hyprland borders, the Quickshell shell (+ lock),
#   and a tmux palette link that nothing reads unless you opt in.
# Deliberately NOT done here (upstream did it, but on this machine it would
# leak into GNOME, which shares dconf, /etc and the same tmux/nvim):
#   gsettings / GTK settings.ini, Brave/Chromium /etc policies, live tmux
#   re-sourcing, nvim, fcitx5, Discord/Vencord, SDDM.
# Upstream original: see the main branch of this repo.
set -e
umask 022

THEME_NAME="$1"
THEME_DIR="$HOME/.config/theme-switcher/themes/$THEME_NAME"

[ -n "$THEME_NAME" ] || { echo "Usage: $0 <theme-name>"; exit 1; }
[ -d "$THEME_DIR" ] || { echo "Error: Theme '$THEME_NAME' not found at $THEME_DIR"; exit 1; }

echo "Switching to theme: $THEME_NAME"
mkdir -p "$HOME/.config/hypr/themes.d" "$HOME/.config/kitty" "$HOME/.config/tmux"

safe_link() {
    if [ -f "$1" ]; then ln -sf "$1" "$2"; echo "  ✓ Linked $(basename "$1")"; return 0; fi
    echo "  ✗ $(basename "$1") not found, skipping"; return 1
}

# Wallpaper (only when a Hyprland session is running awww)
WALLPAPER=""
for ext in png jpg jpeg; do
    [ -f "$THEME_DIR/wallpaper.$ext" ] && { WALLPAPER="$THEME_DIR/wallpaper.$ext"; break; }
done
if [ -n "$WALLPAPER" ] && [ -n "$HYPRLAND_INSTANCE_SIGNATURE" ] && command -v awww >/dev/null 2>&1; then
    if awww img "$WALLPAPER" --transition-type wipe --transition-angle 30 \
        --transition-duration 0.8 --transition-fps 60; then
        echo "  ✓ Wallpaper set"
    else
        echo "  ✗ awww failed, continuing"
    fi
fi

# Kitty (only the rice uses kitty; GNOME's terminal is untouched)
if safe_link "$THEME_DIR/kitty.conf" "$HOME/.config/kitty/current-theme.conf"; then
    pkill -x -USR1 kitty 2>/dev/null || true
fi

# Hyprland borders
if safe_link "$THEME_DIR/hyprland.lua" "$HOME/.config/hypr/themes.d/current-theme.lua"; then
    [ -n "$HYPRLAND_INSTANCE_SIGNATURE" ] && hyprctl reload >/dev/null 2>&1 && echo "  ✓ Hyprland reloaded" || true
fi

# tmux palette: linked only. To use it, add to ~/.tmux.conf yourself:
#   source-file -q ~/.config/tmux/current-theme.conf
#   source-file -q ~/.config/tmux/theme.conf
safe_link "$THEME_DIR/tmux.conf" "$HOME/.config/tmux/current-theme.conf" || true

# Quickshell (bar, launcher, panels, lock) re-reads kitty.conf + palette.conf
if [ -n "$HYPRLAND_INSTANCE_SIGNATURE" ] && command -v qs >/dev/null 2>&1; then
    qs ipc call theme reload 2>/dev/null && echo "  ✓ Shell re-tinted" || echo "  · Shell not running"
fi

echo "Theme '$THEME_NAME' applied."
