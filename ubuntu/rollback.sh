#!/bin/sh
# Remove the optional Hyprland "rice" session completely. GNOME is never
# touched by this. Run it from GNOME: sh ./ubuntu/rollback.sh
set -x
sudo rm -f /usr/share/wayland-sessions/hyprland-rice.desktop /usr/local/bin/hyprland-rice-session \
           /usr/local/bin/awww /usr/local/bin/awww-daemon /usr/local/bin/wl-clip-persist
sudo dpkg-divert --package hypr-rice --rename --remove /usr/share/wayland-sessions/hyprland.desktop
sudo systemctl --global unmask hyprpolkitagent.service
sudo apt-get purge -y hyprland hyprland-data hyprland-guiutils xdg-desktop-portal-hyprland hyprpicker hyprpolkitagent \
  quickshell libcpptrace kitty kitty-shell-integration kitty-terminfo thunar thunar-data cliphist grim slurp \
  wl-clipboard playerctl papirus-icon-theme qt6ct qt6-shader-baker fonts-jetbrains-mono liblz4-dev
sudo apt-get autoremove --purge -y
sudo rm -f /etc/apt/sources.list.d/cppiber-ubuntu-hyprland-*.sources /etc/apt/sources.list.d/avengemedia-ubuntu-danklinux-*.sources \
           /etc/apt/preferences.d/hyprland-rice-ppas
sudo apt-get update
# Dotfiles: install.sh only added files unless it printed a backup folder;
# if it did, copy ~/.dotfiles-backup/<date>/ back over $HOME.
rm -rf ~/.config/hypr ~/.config/quickshell ~/.config/quickshell-lock ~/.config/quickshell-idle \
       ~/.config/theme-switcher ~/.config/kitty ~/.config/tmux/theme.conf ~/.config/tmux/current-theme.conf \
       ~/.local/share/fonts/hyperion ~/.local/share/fonts/jetbrains-mono-nerd ~/Pictures/wallpapers \
       ~/.cache/cliphist ~/.cache/cliphist-thumbs ~/.cache/awww ~/.local/state/quickshell ~/.cache/quickshell
rm -f ~/.local/bin/launch-here ~/.local/bin/hypr-scoped-workspace ~/.local/bin/screenshot-area \
      ~/.local/bin/cliphist-store-text ~/.local/bin/cliphist-thumbs ~/.local/bin/rice-wallpaper-restore \
      ~/.local/bin/rice-net-primary ~/.local/bin/rice-ask ~/.local/bin/rice-orca-bot-chat ~/.local/bin/rice-capture-send \
      ~/.local/share/dbus-1/services/org.freedesktop.FileManager1.service
fc-cache -f
# GDM remembers the last session you picked: choose "Ubuntu" once in its gear menu.
