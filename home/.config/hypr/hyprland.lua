-- Theme palette, symlinked per theme by switch-theme.sh. pcall guards a
-- fresh clone (no theme applied yet): dofile would hard-error and abort the
-- whole config; falling back to {} keeps Hyprland defaults (borderSize has
-- an `or` below, nil borders = Hyprland defaults).
local ok, theme = pcall(dofile, os.getenv("HOME") .. "/.config/hypr/themes.d/current-theme.lua")
if not ok then theme = {} end

-- Example: a 3440x1440 ultrawide on the motherboard HDMI, i.e.
-- driven by the Ryzen iGPU (card with boot_vga=0). Over that HDMI link the
-- monitor's top mode at 3440x1440 is 59.97 Hz (checked in GNOME's mode list).
-- Anything else that gets plugged in just takes its preferred mode.
hl.monitor({ output = "HDMI-A-1", mode = "3440x1440@59.97", position = "0x0", scale = 1 })
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

-- GPU: /usr/local/bin/hyprland-rice-session exports AQ_DRM_DEVICES so the
-- compositor renders on the GPU that has the monitor plugged in, and records
-- which one it picked in HYPR_RICE_PRIMARY_GPU. The four NVIDIA lines only
-- make sense when the RTX 5080 drives the screen; with the monitor on the
-- iGPU they would push GLX/VA-API onto a card that isn't showing anything
-- (and there's no nvidia-vaapi-driver installed), so they are conditional.
local function fileExists(path)
    local f = io.open(path, "r")
    if f then f:close() return true end
    return false
end
if os.getenv("HYPR_RICE_PRIMARY_GPU") == "nvidia" then
    if fileExists("/usr/lib/x86_64-linux-gnu/dri/nvidia_drv_video.so") then
        hl.env("LIBVA_DRIVER_NAME", "nvidia")
        hl.env("NVD_BACKEND", "direct")
    end
    hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
end
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("XCURSOR_SIZE", "24")
hl.env("XCURSOR_THEME", "Yaru")
hl.env("WLR_NO_HARDWARE_CURSORS", "1")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")

hl.config({
    xwayland = {
        force_zero_scaling = true,
    },
    input = {
        kb_layout = "us",
        kb_variant = "",
        kb_model = "",
        kb_options = "",
        kb_rules = "",
        follow_mouse = 1,
        accel_profile = "flat",
        sensitivity = 0,
        -- Global autoscroll: hold the wheel button and move the mouse to scroll
        -- in any app (libinput button scrolling, 274 = BTN_MIDDLE). A quick
        -- middle click without moving still goes through as a normal click.
        scroll_method = "on_button_down",
        scroll_button = 274,
        touchpad = {
            natural_scroll = true,
        },
    },
    general = {
        gaps_in = 5,
        gaps_out = 10,
        -- No coloured frame around windows, whatever the theme: focus reads
        -- from the shell and the blur. Set it back to `theme.borderSize or 2`
        -- for the theme-coloured border.
        border_size = 0,
        col = {
            active_border = theme.activeBorder,
            inactive_border = theme.inactiveBorder,
        },
        layout = "dwindle",
    },
    decoration = {
        rounding = 10,
        active_opacity = 1,
        -- Opaque: at 0.96 every unfocused window was blurred through on every
        -- repaint, on three monitors, which an integrated GPU could not keep up with.
        inactive_opacity = 1,
        blur = {
            enabled = true,
            size = 6,
            passes = 2,
            new_optimizations = true,
            ignore_opacity = true,
            noise = 0.012,
            contrast = 0.9,
            brightness = 0.82,
            vibrancy = 0.15,
        },
        -- No glow. A fully opaque accent-coloured shadow around every window
        -- fought the shell's own surface; the active border alone is enough
        -- to say which window has focus.
        shadow = {
            enabled = false,
        },
    },
    animations = {
        enabled = true,
    },
    dwindle = {
        preserve_split = true,
        force_split = 2, -- new windows always open on the right (or below)
    },
    ecosystem = {
        no_update_news = true,
    },
    cursor = {
        no_hardware_cursors = true,
    },
    misc = {
        disable_splash_rendering = true,
        disable_hyprland_logo = true,
        -- Middle click (wheel button) no longer pastes the primary selection.
        -- Middle click itself still works (open link in new tab, close tab...).
        middle_click_paste = false,
        -- If the lock screen ever dies (e.g. the GPU it renders on is out of
        -- memory), Super+L can start it again instead of leaving the session
        -- stuck behind Hyprland's "lockscreen app died" page.
        allow_session_lock_restore = true,
    },
    -- Fullscreen video (YouTube, X...) made the Ozone (DP-3) do a full modeset:
    -- black flash + the monitor's "resolution changed" OSD. Hyprland was
    -- changing connector properties for the fullscreen surface (content-type
    -- "video" infoframe, auto-HDR), which nvidia applies with a modeset.
    -- All monitors here are SDR.
    render = {
        send_content_type = false,
        cm_auto_hdr = 0,
    },
})

hl.curve("snappy", { type = "bezier", points = { { 0.4, 0 }, { 0.2, 1 } } })
hl.curve("wobbly", { type = "bezier", points = { { 0.68, -0.55 }, { 0.265, 1.55 } } })
hl.curve("ghostly", { type = "bezier", points = { { 0.77, 0 }, { 0.175, 1 } } })
hl.curve("teleport", { type = "bezier", points = { { 0.25, 0.46 }, { 0.45, 0.94 } } })

hl.animation({ leaf = "windows", enabled = true, speed = 3, bezier = "snappy" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 3, bezier = "ghostly", style = "slide" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3, bezier = "snappy" })
hl.animation({ leaf = "border", enabled = true, speed = 8, bezier = "snappy" })
hl.animation({ leaf = "borderangle", enabled = true, speed = 25, bezier = "wobbly", style = "loop" })
hl.animation({ leaf = "fade", enabled = true, speed = 4, bezier = "ghostly" })
hl.animation({ leaf = "fadeSwitch", enabled = true, speed = 3, bezier = "snappy" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 2, bezier = "teleport" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 2, bezier = "snappy" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3, bezier = "teleport", style = "fade" })

local mainMod = "SUPER"
local tilingRecovery = dofile(os.getenv("HOME") .. "/.config/hypr/tiling-recovery.lua")
tilingRecovery.install()
-- Apps started via launch-here open on the workspace they were launched from.
local launchOrigin = dofile(os.getenv("HOME") .. "/.config/hypr/launch-origin.lua")
launchOrigin.install()

hl.bind(mainMod .. " + Q", hl.dsp.exec_cmd("/home/sergio/.local/bin/launch-here kitty"))
hl.bind(mainMod .. " + C", hl.dsp.window.close())
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("qs ipc call shell session"))
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd("/home/sergio/.local/bin/launch-here thunar"))
hl.bind(mainMod .. " + F", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + R", hl.dsp.exec_cmd("qs ipc call shell launcher"))
-- Windows/PowerToys habit: Alt+Space opens the launcher straight into calculator mode.
hl.bind("ALT + SPACE", hl.dsp.exec_cmd("qs ipc call shell calculator"))
hl.bind(mainMod .. " + CTRL + R", function() tilingRecovery.manual() end)
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd("qs ipc call shell clipboard"))
hl.bind(mainMod .. " + N", hl.dsp.exec_cmd("qs ipc call shell notifications"))
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo())
hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"))
hl.bind(mainMod .. " + A", hl.dsp.window.fullscreen())

hl.bind(mainMod .. " + left", hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up", hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down", hl.dsp.focus({ direction = "down" }))

-- One ultrawide: workspaces 1-10 live on it. hypr-scoped-workspace keeps
-- the per-monitor scheme working if a second screen ever shows up (unknown
-- monitors fall back to 1-10).
for workspace = 1, 10 do
    hl.workspace_rule({ workspace = tostring(workspace), monitor = "HDMI-A-1" })
end
hl.workspace_rule({ workspace = "1", monitor = "HDMI-A-1", default = true })

for digit = 1, 10 do
    local key = digit % 10
    hl.bind(mainMod .. " + " .. key, hl.dsp.exec_cmd("/home/sergio/.local/bin/hypr-scoped-workspace focus " .. key))
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.exec_cmd("/home/sergio/.local/bin/hypr-scoped-workspace move " .. key))
end

hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mainMod .. " + SHIFT + Q", hl.dsp.workspace.move({ monitor = "left" }))
hl.bind(mainMod .. " + SHIFT + E", hl.dsp.workspace.move({ monitor = "right" }))
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
-- Region screenshot (grim + slurp): copies it and saves it under ~/Imágenes/Screenshots.
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("/home/sergio/.local/bin/screenshot-area"))
hl.bind("Print", hl.dsp.exec_cmd("/home/sergio/.local/bin/screenshot-area"))
hl.bind(mainMod .. " + T", hl.dsp.exec_cmd("qs ipc call shell themePicker"))
-- AI-first (round 2): ask the local LLM, its control center, Orca, Claude usage, music.
hl.bind(mainMod .. " + X", hl.dsp.exec_cmd("qs ipc call shell ask"))
hl.bind(mainMod .. " + SHIFT + X", hl.dsp.exec_cmd("qs ipc call shell localModel"))
hl.bind(mainMod .. " + O", hl.dsp.exec_cmd("qs ipc call shell orca"))
hl.bind(mainMod .. " + SHIFT + O", hl.dsp.exec_cmd("/opt/Orca/orca-ide"))
hl.bind(mainMod .. " + SHIFT + C", hl.dsp.exec_cmd("qs ipc call shell claude"))
hl.bind(mainMod .. " + U", hl.dsp.exec_cmd("qs ipc call shell music"))
hl.bind(mainMod .. " + SHIFT + space", hl.dsp.exec_cmd("sh -c 'd=$XDG_RUNTIME_DIR/ytm; [ -S $d/ytm.sock ] && exec /home/sergio/.local/bin/ytm toggle'"))
hl.bind(mainMod .. " + SHIFT + period", hl.dsp.exec_cmd("sh -c 'd=$XDG_RUNTIME_DIR/ytm; [ -S $d/ytm.sock ] && exec /home/sergio/.local/bin/ytm next'"))
hl.bind(mainMod .. " + SHIFT + comma", hl.dsp.exec_cmd("sh -c 'd=$XDG_RUNTIME_DIR/ytm; [ -S $d/ytm.sock ] && exec /home/sergio/.local/bin/ytm prev'"))
hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd("/home/sergio/.local/bin/launch-here ghostty"))
hl.bind(mainMod .. " + I", hl.dsp.exec_cmd("hyprpicker -a"))
hl.bind(mainMod .. " + L", hl.dsp.exec_cmd("quickshell --daemonize --no-duplicate --path /home/sergio/.config/quickshell-lock"), { locked = true })
hl.bind(mainMod .. " + B", hl.dsp.exec_cmd("/home/sergio/.local/bin/launch-here google-chrome"))

hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("qs ipc call osd volume up"), { repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("qs ipc call osd volume down"), { repeating = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("qs ipc call osd volume mute"), { repeating = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"))
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"))
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"))
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("qs ipc call osd brightness up"), { repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("qs ipc call osd brightness down"), { repeating = true })

-- Super+Space: the launcher too (GNOME/Spotlight habit).
hl.bind(mainMod .. " + space", hl.dsp.exec_cmd("qs ipc call shell launcher"))

hl.on("hyprland.start", function()
    hl.exec_cmd("sh -c '/home/sergio/.config/quickshell/build-shaders.sh; exec env LANG=C.UTF-8 quickshell --no-duplicate --path /home/sergio/.config/quickshell'")
    hl.exec_cmd("env LANG=C.UTF-8 quickshell --no-duplicate --path /home/sergio/.config/quickshell-idle")
    -- GNOME has its own polkit agent; this one only runs inside Hyprland
    -- (its systemd user unit is masked globally so it never starts in GNOME).
    hl.exec_cmd("/usr/libexec/hyprpolkitagent")
    hl.exec_cmd("awww-daemon")
    hl.exec_cmd("wl-paste --type text --watch /home/sergio/.local/bin/cliphist-store-text")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    -- Keep the clipboard after the source app exits (Windows-like)
    hl.exec_cmd("wl-clip-persist --clipboard regular --selection-size-limit 67108864")
    -- awww only paints outputs that are connected when it is told to; restore
    -- the cached wallpaper once the daemon is up.
    hl.exec_cmd("/home/sergio/.local/bin/rice-wallpaper-restore")
end)

-- A newly connected monitor gets whatever it last showed (usually black),
-- so repaint it from the daemon's per-output cache. Unknown-output errors
-- are aww's normal "nothing to do" answer, not a failure.
hl.on("monitor.added", function()
    hl.exec_cmd("awww restore")
end)

-- Tiled clients can echo Hyprland's maximized protocol state back as a
-- maximize request. Keep maximization under compositor keybind control.
hl.window_rule({
    name = "tiled-client-maximize",
    match = { float = false },
    suppress_event = "maximize",
})

hl.window_rule({
    name = "file-upload",
    match = { title = "File Upload" },
    float = true,
    size = "600 600",
    center = true,
})

-- Keep at 1.0. Hyprland's opacity dims the WHOLE window, glyphs included,
-- which washes text out. Translucency lives in kitty instead
-- (background_opacity + transparent_background_colors in kitty.conf): only
-- the background goes translucent and the glyphs stay opaque. Hyprland's blur
-- still shows behind kitty's alpha, so the look is the same without the wash.
hl.window_rule({
    name = "kitty-opacity",
    match = { class = "kitty" },
    opacity = "1.0 1.0",
})

hl.window_rule({
    name = "thunar-opacity",
    match = { class = "thunar" },
    opacity = "0.95 0.95",
})

hl.window_rule({
    name = "calculadora",
    match = { title = "Calculadora" },
    float = true,
    size = "400 700",
})

hl.window_rule({
    name = "control-volumen",
    match = { title = "Control de volumen" },
    float = true,
    size = "750 400",
    move = "1100 60",
})

hl.window_rule({
    name = "file-operation-progress",
    match = { title = "Progreso de las operaciones de archivo" },
    float = true,
})

hl.window_rule({
    name = "wants-to-open",
    match = { title = ".*wants to open.*" },
    float = true,
    move = "50 75",
})

hl.window_rule({
    name = "wants-to-save",
    match = { title = ".*wants to save.*" },
    float = true,
    move = "50 75",
})

-- Hyperion shell surfaces: translucent panes lit by whatever is behind them.
for _, namespace in ipairs({
    "hyperion-bar",
    "hyperion-launcher",
    "hyperion-popover",
    "hyperion-osd",
    "hyperion-toast",
}) do
    hl.layer_rule({
        name = "blur-" .. namespace,
        match = { namespace = namespace },
        blur = true,
        -- Only the cards themselves frost; the transparent dismiss layer
        -- behind a popover must stay clear.
        ignore_alpha = 0.5,
    })
end

-- RICE_NESTED_TEST: only set when testing the config in a window inside GNOME.
if os.getenv("RICE_NESTED_TEST") then
    hl.monitor({ output = "WAYLAND-1", mode = "2580x1080", position = "0x0", scale = 1 })
end
if os.getenv("RICE_NESTED_TEST") then
    hl.monitor({ output = "RICE", mode = "3440x1440", position = "3000x0", scale = 1 })
end
