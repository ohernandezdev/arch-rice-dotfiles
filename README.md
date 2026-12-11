# Nuestro Arch: dotfiles del escritorio

Instantánea (6 de diciembre de 2026) del escritorio de **theseus**: Hyprland
con config en Lua y un shell entero en Quickshell (barra, launcher, paneles,
notificaciones, OSD, bloqueo), con un cambiador de temas que lo re-tiñe todo a
la vez. No se mantiene: es una foto de cómo estaba ese día, para que te lo
montes y lo hagas tuyo.

**La guía está en https://arch.perrocarril.com**: qué es cada cosa, qué
adaptar y las reglas del estilo.

## Rápido

```sh
git clone https://github.com/GodGMN/arch-rice-dotfiles && cd arch-rice-dotfiles
# 1. paquetes: la sección «Paquetes» de la guía
./install.sh            # simulacro: enseña qué escribiría
./install.sh --yes      # copia a tu $HOME, con backup de lo que reemplace
# 2. adapta ~/.config/hypr/hyprland.lua: monitores, teclado, autostart
~/.config/theme-switcher/switch-theme.sh Catppuccin
```

O pásale la guía y este repo a tu agente (Claude Code, Codex…): con
[AGENTS.md](AGENTS.md) lo monta contigo.

## Qué hay

`home/` es un espejo de `$HOME`:

| Ruta | Qué |
| --- | --- |
| `.config/hypr/` | `hyprland.lua`, `tiling-recovery.lua`, `launch-origin.lua` |
| `.config/quickshell/` | el shell |
| `.config/quickshell-lock/`, `quickshell-idle/` | bloqueo e inactividad |
| `.config/theme-switcher/` | 7 temas, `switch-theme.sh`, el tema de SDDM |
| `.config/kitty/kitty.conf`, `.config/tmux/theme.conf` | terminal |
| `.local/bin/` | los scripts que usan los binds y el cambio de tema |
| `.local/share/fonts/hyperion/` | Hanken Grotesk e IBM Plex Mono (OFL, ver `home/.local/share/fonts/hyperion/OFL.txt`) |
| `Pictures/wallpapers/` | wallpaper y arte del launcher de cada tema |

Está hecho para una torre con CPU Ryzen y GPU NVIDIA y un monitor por
escritorio virtual. Lo que es nuestro y no te va a funcionar tal cual (el
servidor Hyperion de uso de IA y calendario, el modelo local, el correo, el
dictado, Cutout Cam) falla sin romper nada; la guía y AGENTS.md dicen qué
quitar.

## Ubuntu 26.04 variant (branch `ubuntu`)

![Bastos theme on a 3440x1440 ultrawide](ubuntu/screenshots/01-desktop.webp)

![The bar: now playing, Orca agents, Claude usage, local model, meters, volume, settings](ubuntu/screenshots/03-bar.webp)

| | |
|---|---|
| ![Local AI control center](ubuntu/screenshots/04-local-ai.webp) | ![Ask the local model from the launcher](ubuntu/screenshots/05-ask.webp) |
| Local AI control center: model, VRAM/RAM, start/stop/load | Ask mode (Super+X): one question, sent only on Enter |
| ![System panel](ubuntu/screenshots/06-system.webp) | ![Orca panel](ubuntu/screenshots/07-orca.webp) |
| System: CPU, GPU, RAM, VRAM, disk | Orca: agents waiting on you, workspaces, bots (sample data) |
| ![Now playing](ubuntu/screenshots/08-music.webp) | ![Capture to agent](ubuntu/screenshots/10-capture.webp) |
| ytm now playing (sample track) | Super+Shift+S: hand a capture to a bot or agent, on click |

![Terminals with the Bastos palette](ubuntu/screenshots/02-terminals.webp)

![Theme carousel (Super+T)](ubuntu/screenshots/09-themes.webp)

![Lock screen](ubuntu/screenshots/11-lock.webp)

This branch is a port of the desktop to **Ubuntu 26.04 as an optional extra
session next to GNOME**: GDM, the default session and GNOME's settings are left
alone, and the whole thing can be removed again.

```sh
./ubuntu/install-ubuntu.sh          # prints the plan, changes nothing
./ubuntu/install-ubuntu.sh --yes    # pinned PPAs, packages, awww + wl-clip-persist builds, GDM session
./install.sh && ./install.sh --yes  # the dotfiles (backs up anything it replaces)
~/.config/theme-switcher/switch-theme.sh Bastos
./ubuntu/nested-test.sh             # try it in a window first; systemctl --user stop hypr-nested.scope
```

Then log out and pick **Hyprland (rice)** in GDM's gear menu. `./ubuntu/rollback.sh` undoes it all.

What differs from `main`:

- **Packages.** Ubuntu ships Hyprland 0.53 and no Quickshell. Hyprland 0.57 comes from
  `ppa:cppiber/hyprland` and Quickshell 0.3 from `ppa:avengemedia/danklinux` (the PPA
  quickshell.org points Ubuntu users to). `apt-preferences-hyprland-rice-ppas` pins them:
  only the Hyprland/Quickshell packages may come from those PPAs. awww and
  wl-clip-persist are built from their tags with cargo.
- **GPU.** `hyprland-rice-session` renders on the GPU that has a monitor plugged in
  (for example a Ryzen iGPU on the motherboard HDMI) and does not open GPUs without one,
  so a discrete NVIDIA card stays free for compute. The NVIDIA env lines in
  `hyprland.lua` only apply when the monitor is on the NVIDIA card. It starts Hyprland
  through `start-hyprland` with `XDG_CURRENT_DESKTOP=Hyprland`.
- **Safe with GNOME.** hyprpolkitagent's user unit is masked globally (the package enables it
  for GNOME too), D-Bus `FileManager1` stays with Nautilus, and `switch-theme.sh` no longer
  touches gsettings/GTK, `/etc/brave` policies, running tmux/nvim, fcitx5, Discord or SDDM
  (GNOME shares dconf with this session). No SDDM: GDM keeps working as is.
- **Fixes.** Peripheral batteries (`scope=Device`, e.g. a Bluetooth mouse) no longer make a
  desktop count as on battery and suspend after 10 min; the wallpaper is re-applied when
  awww's cache is empty or stale; the network card shows Wi-Fi; no polling of tools that
  aren't installed.
- **Themes.** `Bastos` (near-black `#0E1114`, white text, orange `#FF6B2C`) and `BastosNeon`
  (`#39FF88`), with procedural topographic wallpapers (`ubuntu/make_wallpaper.py`).
- **Optional modules** (each hides itself when its tool is missing):
  - *Local AI* (robot): a control center for a `local-ai` style CLI (start/stop/load/status):
    systemd state, loaded model, VRAM/RAM, start/stop/load/unload, GPU to ComfyUI. Polling
    only asks systemd; it never sends a request that would load a model, and it refuses to
    start below 30 GiB of free RAM. The launcher's Ask mode (Super+X or `?`) sends one
    question to `127.0.0.1:8080` with low reasoning effort, only on Enter.
  - *ytm*: now playing in the bar and a panel, polled only while ytm's daemon runs.
  - *Orca*: agents working / waiting on you, workspaces and bots, read with Orca's CLI;
    clicks only open or focus things. Super+Shift+S captures can be handed to a bot
    (`~/.config/quickshell/capture-bot`) or an open agent, only on click.
  - *Claude Code usage*: % left per account from claude-swap's (`cswap`) local cache.

**Hyprland defaults in this variant.** `border_size = 0`: no coloured frame around
windows in any theme (set it back to `theme.borderSize or 2` in `hyprland.lua` if you
want the theme's border). `dwindle.force_split = 2`: a new window always opens to the
right of (or below) the focused one.

**Sending captures to an Orca bot (optional).** Super+Shift+S copies and saves the
region, then a card offers *bot / Orca agent / Nada*; nothing is sent without a click.
Configuration lives in two private files that are not in this repo:

- `~/.config/quickshell/capture-bot`, three lines:
  ```
  <BotName>
  <folder where captures are copied for the bot, e.g. ~/Pictures/capture-inbox>
  <the bot's chat id, from: orca bot chats --bot <BotName> --json>   (optional)
  ```
- `~/.config/quickshell/capture-webhook` (optional): one line, the URL of a webhook
  automation on that bot. Create it in Orca, for example
  `orca automations create --name "Capture from desktop" --bot <BotName> --on webhook.call --runs-in chat --prompt "A screenshot arrived from the desktop; its path is in the request body (path). ..."`,
  then copy the URL from the automation's card in Orca into the file and
  `chmod 600` it: the URL works as a key, never commit or share it.

With the webhook, the card POSTs `{"path": "<copied file>"}` to it and shows
*Enviada a <bot>*. Without it (or if it fails) it puts a ready line in the clipboard and
opens the bot's chat (line 3) so you paste it. Each capture is sent at most once
(a per-capture marker under the inbox folder). `touch ~/.config/quickshell/capture-dry-run`
makes it print the commands instead of sending (`sent` / `error` as the file's first
line rehearse those states).

New keys: Super+X ask the local model, Super+Shift+X local AI, Super+O Orca, Super+U music,
Super+Shift+C Claude usage, Super+Shift+Space / . / , ytm play-pause / next / previous,
Super+Return Ghostty. Adapt the monitor line at the top of `hyprland.lua` and the
browser/terminal binds to your machine.
