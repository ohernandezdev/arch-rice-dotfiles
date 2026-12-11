#!/bin/sh
# install-ubuntu.sh -- the Ubuntu 26.04 variant of this desktop as an OPTIONAL
# extra session next to GNOME/GDM. Nothing here changes GNOME, GDM's default
# session or the display manager.
#   ./ubuntu/install-ubuntu.sh            show the plan, change nothing
#   ./ubuntu/install-ubuntu.sh --yes      do it (asks for sudo)
# Then: ./install.sh (dry run) and ./install.sh --yes for the dotfiles, adapt
# ~/.config/hypr/hyprland.lua (monitor), log out, pick "Hyprland (rice)" in
# GDM's gear menu. Undo everything with ./ubuntu/rollback.sh.
set -eu
cd "$(dirname "$0")"
PKGS="hyprland hyprland-guiutils xdg-desktop-portal-hyprland hyprpicker hyprpolkitagent quickshell
qt6-wayland qt6-svg-plugins qt6-image-formats-plugins qt6-shader-baker qml6-module-qtquick
qml6-module-qtquick-effects qml6-module-qtquick-layouts qml6-module-qtquick-shapes
qml6-module-qtquick-window qml6-module-qtwebsockets qml6-module-qtqml-workerscript qt6ct kitty thunar
wl-clipboard cliphist grim slurp playerctl papirus-icon-theme fonts-jetbrains-mono jq
liblz4-dev libwayland-dev pkg-config"
plan() {
cat <<PLAN
Plan:
 1. apt: add ppa:cppiber/hyprland (Hyprland >= 0.57) and ppa:avengemedia/danklinux (Quickshell >= 0.3),
    pinned by /etc/apt/preferences.d/hyprland-rice-ppas: only the Hyprland/Quickshell packages may come
    from them, everything else stays on Ubuntu's versions (priority 1).
 2. apt install (no recommends): $(echo $PKGS | tr '\n' ' ')
 3. mask hyprpolkitagent's user unit globally (the package enables it for every graphical session,
    GNOME included; the rice starts it itself).
 4. build awww and wl-clip-persist with cargo (-j8) in ~/src, install to /usr/local/bin.
 5. JetBrainsMono Nerd Font 3.4.0 into ~/.local/share/fonts/jetbrains-mono-nerd.
 6. session: /usr/local/bin/hyprland-rice-session + /usr/share/wayland-sessions/hyprland-rice.desktop;
    the package's plain hyprland.desktop is hidden with dpkg-divert (it skips the GPU choice).
 7. pin D-Bus org.freedesktop.FileManager1 to Nautilus in ~/.local/share/dbus-1/services
    (Thunar ships a competing activation file; GNOME's desktop icons need Nautilus there).
PLAN
}
[ "${1:-}" = "--yes" ] || { plan; echo; echo "Run with --yes to do it."; exit 0; }
plan
sudo install -m644 apt-preferences-hyprland-rice-ppas /etc/apt/preferences.d/hyprland-rice-ppas
sudo add-apt-repository -y -n ppa:cppiber/hyprland
sudo add-apt-repository -y -n ppa:avengemedia/danklinux
sudo apt-get update
# shellcheck disable=SC2086
sudo apt-get install -y --no-install-recommends $PKGS
sudo systemctl --global disable hyprpolkitagent.service 2>/dev/null || true
sudo systemctl --global mask hyprpolkitagent.service
mkdir -p "$HOME/src"
for repo in https://codeberg.org/LGFae/awww@v0.12.1 https://github.com/Linus789/wl-clip-persist@v0.5.0; do
    url=${repo%@*}; tag=${repo#*@}; dir="$HOME/src/$(basename "$url")"
    [ -d "$dir" ] || git clone -q "$url" "$dir"
    git -C "$dir" checkout -q "$tag"
    (cd "$dir" && nice cargo build --release -j8)
done
sudo install -m755 "$HOME/src/awww/target/release/awww" "$HOME/src/awww/target/release/awww-daemon" \
    "$HOME/src/wl-clip-persist/target/release/wl-clip-persist" /usr/local/bin/
fdir="$HOME/.local/share/fonts/jetbrains-mono-nerd"
if [ ! -d "$fdir" ]; then
    tmp=$(mktemp -d); mkdir -p "$fdir"
    curl -fsSL -o "$tmp/j.tar.xz" https://github.com/ryanoasis/nerd-fonts/releases/download/v3.4.0/JetBrainsMono.tar.xz
    tar xf "$tmp/j.tar.xz" -C "$tmp" --wildcards 'JetBrainsMonoNerdFont-*.ttf' OFL.txt
    mv "$tmp"/JetBrainsMonoNerdFont-*.ttf "$tmp/OFL.txt" "$fdir/"; rm -rf "$tmp"; fc-cache -f
fi
sudo install -m755 hyprland-rice-session /usr/local/bin/hyprland-rice-session
sudo install -m644 hyprland-rice.desktop /usr/share/wayland-sessions/hyprland-rice.desktop
sudo dpkg-divert --package hypr-rice --divert /usr/share/wayland-sessions/hyprland.desktop.disabled \
    --rename --add /usr/share/wayland-sessions/hyprland.desktop
mkdir -p "$HOME/.local/share/dbus-1/services"
[ -f /usr/share/dbus-1/services/org.freedesktop.FileManager1.service ] && \
    cp /usr/share/dbus-1/services/org.freedesktop.FileManager1.service "$HOME/.local/share/dbus-1/services/"
echo "System part done. Now: ./install.sh then ./install.sh --yes, adapt hyprland.lua, and pick 'Hyprland (rice)' in GDM."
