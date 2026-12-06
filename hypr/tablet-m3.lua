local home = os.getenv("HOME")
local config = os.getenv("XDG_CONFIG_HOME") or (home .. "/.config")
local data = os.getenv("XDG_DATA_HOME") or (home .. "/.local/share")
local root = config .. "/quickshell/tablet-m3"
local runtime = os.getenv("XDG_RUNTIME_DIR")
local function quote(value) return "'" .. value:gsub("'", "'\\''") .. "'" end
local qs = quote(root .. "/bin/qs") .. " ipc -c tablet-m3 call "
local noctalia_flag = runtime .. "/tablet-m3/noctalia"
local function m3_active()
    local file = io.open(noctalia_flag, "r")
    if file then
        file:close()
        return false
    end
    return true
end

-- Remains available after leaving Tablet M3, without changing Noctalia's files.
hl.unbind("SUPER + SHIFT + M")
hl.bind("SUPER + SHIFT + M", hl.dsp.exec_cmd(quote(root .. "/bin/tablet-m3-mode") .. " toggle"))
if not m3_active() then return end

-- Native Wayland defaults for touch-friendly apps (carried over from tablet.lua)
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("GDK_BACKEND", "wayland,x11")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("MOZ_ENABLE_WAYLAND", "1")

-- Auto-boot into Tablet M3 Quickshell along with core tablet background services
hl.on("hyprland.start", function()
    hl.exec_cmd("kwalletd6")
    hl.exec_cmd(config .. "/hypr/scripts/autobrightness.sh")
    hl.exec_cmd(home .. "/.local/bin/power-policy")
    hl.exec_cmd(quote(root .. "/bin/tablet-m3-mode") .. " tablet-m3")
end)

local saved_transform = 1
do
    local tf = io.open(runtime .. "/tablet-m3/transform", "r")
    if tf then
        local raw = tf:read("*l")
        tf:close()
        local n = tonumber(raw)
        if n and n >= 0 and n <= 3 and math.floor(n) == n then
            saved_transform = n
        end
    end
end

hl.config({
    general = {
        gaps_in = 0,
        -- Bottom 42 logical px (exact 112 physical px at 8/3 scale) keeps tiled apps cleanly above
        -- the 34px gesture strip with 8px breathing room; a gap, not an exclusive zone, so shell
        -- overlays still reach the edge. Keep in sync with nav_reserve in bin/tablet-m3-control.
        gaps_out = {top = 0, right = 0, bottom = 42, left = 0},
        border_size = 0,
    },
    decoration = {
        rounding = 0,
        shadow = {enabled = false},
    },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        background_color = "0x121318",
    },
    ecosystem = {
        no_update_news = true,
        no_donation_nag = true,
    },
    gestures = {workspace_swipe_touch = false},
    input = {
        touchdevice = {enabled = true, output = "DSI-1", transform = saved_transform},
        tablet = {output = "DSI-1", transform = saved_transform},
    },
    cursor = {
        no_hardware_cursors = 1,
        hide_on_touch = true,
    },
})
hl.exec_cmd(quote(root .. "/bin/tablet-m3-control") .. " rotate DSI-1 " .. tostring(saved_transform))
hl.curve("tabletM3Enter", { type = "bezier", points = {{0.05, 0.7}, {0.1, 1.0}} })
hl.curve("tabletM3Exit", { type = "bezier", points = {{0.3, 0.0}, {0.8, 0.15}} })
hl.curve("tabletM3Spring", { type = "bezier", points = {{0.18, 1.08}, {0.32, 1.0}} })
hl.animation({leaf = "windowsIn", enabled = true, speed = 3.2, bezier = "tabletM3Spring", style = "popin 88%"})
hl.animation({leaf = "windowsOut", enabled = true, speed = 2.2, bezier = "tabletM3Exit", style = "popin 92%"})
hl.animation({leaf = "windowsMove", enabled = true, speed = 3.2, bezier = "tabletM3Enter"})
hl.animation({leaf = "workspaces", enabled = true, speed = 2.8, bezier = "tabletM3Enter", style = "slidefade 16%"})
hl.layer_rule({
    name = "tablet-m3-layers",
    match = {namespace = "^tablet-m3-.*$"},
    no_anim = true,
})
hl.layer_rule({
    name = "tablet-m3-panel-blur",
    match = {namespace = "^tablet-m3-shade$"},
    blur = true,
    ignore_alpha = 0.01,
})

-- Override desktop scratchpads.lua special:* silent rules in Tablet M3 mode so Dolphin,
-- Yazi, and Btop open directly on the active workspace instead of being hidden in special:*.
hl.window_rule({
    name = "tablet-m3-dolphin-normal",
    match = {class = "^(org[.]kde[.]dolphin)$"},
    workspace = "unset",
})
hl.window_rule({
    name = "tablet-m3-ghostty-normal",
    match = {class = "^(com[.]mitchellh[.]ghostty)$"},
    workspace = "unset",
    tile = true,
})

local function active_command(binding, command, flags)
    hl.unbind(binding)
    hl.bind(binding, hl.dsp.exec_cmd(qs .. command), flags)
end
active_command("SUPER + K", "osk toggle")
active_command("SUPER + O", "settings toggleRotation")
active_command("SUPER + L", "shell lock")
active_command("ALT + SPACE", "shell drawer")
active_command("SUPER + TAB", "shell recents")
active_command("SUPER + A", "shell shade")
active_command("SUPER + SHIFT + S", "settings sheet")
active_command("XF86AudioRaiseVolume", "hardware volume 0.05", {locked = true, repeating = true})
active_command("XF86AudioLowerVolume", "hardware volume -0.05", {locked = true, repeating = true})
active_command("XF86AudioMute", "hardware mute", {locked = true})
active_command("XF86MonBrightnessUp", "hardware brightness 0.05", {locked = true, repeating = true})
active_command("XF86MonBrightnessDown", "hardware brightness -0.05", {locked = true, repeating = true})

-- Power button: short press blanks screen on charger or enters s2idle on battery;
-- long press (~650 ms) opens the Tablet M3 power menu.
hl.unbind("XF86PowerOff")
hl.bind("XF86PowerOff", hl.dsp.exec_cmd(quote(root .. "/bin/tablet-m3-control") .. " power-button-down DSI-1"),
    { locked = true, ignore_mods = true, description = "Power button press (arms long-press power menu)" })
hl.bind("XF86PowerOff", hl.dsp.exec_cmd(quote(root .. "/bin/tablet-m3-control") .. " power-button-up DSI-1"),
    { locked = true, release = true, ignore_mods = true, description = "Power button release (sleep/DPMS on short press)" })

local grass = hl.plugin.hyprgrass
if not grass then return end
hl.config({plugin = {hyprgrass = {sensitivity = 4.0, edge_margin = 12, hold_touches = false}}})

local function back(side, direction, sign)
    local distance, last, started = 0, 0, false
    grass.gesture({
        pattern = {kind = "edge", origin = side, direction = direction, fingers = 1},
        action = {
            start = function(event)
                started = m3_active()
                if not started then return end
                distance, last = 0, event.time_ms
                local y = math.max(0, math.min(1, event.pos.y / math.max(1, event.monitor.height)))
                hl.exec_cmd(qs .. ("gestures start %s %.4f"):format(side, y))
            end,
            update = function(event)
                if not started then return end
                distance = distance + (event.delta.x or 0) * sign
                if event.time_ms - last >= 28 then
                    last = event.time_ms
                    hl.exec_cmd(qs .. ("gestures update %.3f"):format(distance))
                end
            end,
            finish = function(event)
                if not started then return end
                started = false
                hl.exec_cmd(qs .. ("gestures finish %.3f %s"):format(distance, tostring(event.cancelled == true)))
            end,
        },
    })
end
back("left", "right", 1)
back("right", "left", -1)
