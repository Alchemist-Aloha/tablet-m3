-- Minimal Hyprland configuration for the Tablet M3 greetd greeter.
local root = os.getenv("TABLET_M3_GREETER_ROOT") or "/usr/share/tablet-m3"
local function quote(value) return "'" .. value:gsub("'", "'\\''") .. "'" end

-- TB322FC panel default (1140x714 logical landscape at 8/3 scale) + fallback for external displays.
hl.monitor({ output = "DSI-1", mode = "1904x3040@120", position = "0x0", scale = "2.666667", transform = 1 })
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("TABLET_M3_ISOLATED", "1")

hl.config({
    general = {
        gaps_in = 0,
        gaps_out = 0,
        border_size = 0,
    },
    decoration = {
        rounding = 0,
        blur = { enabled = false },
        shadow = { enabled = false },
    },
    animations = {
        enabled = false,
    },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        background_color = "0x121318",
        vrr = 1,
    },
    ecosystem = {
        no_update_news = true,
        no_donation_nag = true,
    },
    input = {
        touchdevice = { enabled = true, output = "DSI-1", transform = 1 },
        tablet = { output = "DSI-1", transform = 1 },
    },
    cursor = {
        no_hardware_cursors = 1,
        hide_on_touch = true,
    },
})

hl.layer_rule({
    name = "tablet-m3-greeter",
    match = { namespace = "^tablet-m3-greeter$" },
    no_anim = true,
})

hl.on("hyprland.start", function()
    hl.exec_cmd(quote(root .. "/bin/tablet-m3-greeter") .. " --ui")
end)
