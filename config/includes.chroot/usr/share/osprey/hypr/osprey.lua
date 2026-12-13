-- Osprey desktop defaults for Hyprland 0.55 (Lua config).
-- Loaded by ~/.config/hypr/hyprland.lua; whatever that file sets afterwards wins.
--
-- Window model: windows float like macOS. "Tile This Desktop" (Ctrl+Cmd+T, the
-- Window menu, or Control Center) switches one desktop to tiling.
-- Keys: Super acts as Cmd. Cmd+letter is sent to apps as Ctrl+letter (Ctrl+Shift
-- in terminals), so Cmd+C/V/Z/S/T/W behave as on a Mac. All shortcuts: ../shortcuts.txt
-- (changed in System Settings > Keyboard).

local SHARE = "/usr/share/osprey"
local IPC = "qs ipc -p " .. SHARE .. "/shell call "
local TERMINAL = "osprey-terminal"     -- Ptyxis (or kitty, see osprey-terminal)
local FILES = "osprey-files"
-- pgrep -u: another account's lock screen (Switch User, another VT) mustn't stop this one locking.
local LOCK = "pgrep -xu \"$USER\" hyprlock || hyprlock -c " .. SHARE .. "/hypr/hyprlock.conf"

-- Current theme's window style (~/.config/osprey/theme.lua, written by osprey-theme; Osprey Dark until then).
local look = { radius = 14, gapsIn = 4, gapsOut = 8, border = 1, blur = true, shadow = true,
               activeBorder = "rgba(0a84ff80)", inactiveBorder = "rgba(ffffff12)",
               font = "Inter", titleBar = "rgba(2c2c2eff)", titleText = "rgba(f5f5f7ff)", red = "rgba(ff453aff)",
               yellow = "rgba(ffd60aff)", green = "rgba(32d74bff)", buttonIcon = "rgba(1c1c1eff)", buttonIdle = "rgba(f5f5f742)",
               hud = false, cursor = "Bibata-Modern-Classic" }
do
	local ok, t = pcall(dofile, (os.getenv("HOME") or "") .. "/.config/osprey/theme.lua")
	if ok and type(t) == "table" then for k, v in pairs(t) do look[k] = v end end
end

-- Must match Theme.qml (top bar height, dock reserve) for half-screen snapping; DOCK and DOCK_EDGE are
-- set from the Desktop & Dock settings once prefs are read below.
-- ponytail: mirrored by hand; read Hyprland's reserved area once the Lua API exposes it.
local BAR, DOCK, DOCK_EDGE, GAP = 30, 76, "bottom", look.gapsOut

osprey = osprey or {}
osprey.tiled = osprey.tiled or {}

local function sel(w)
	local a = w.address or ""
	if not a:find("^0x") then a = "0x" .. a end
	return "address:" .. a
end

local function readable(path)
	local f = io.open(path)
	if f then f:close() return true end
	return false
end

-- Choices from Setup Assistant / System Settings (~/.config/osprey/settings.lua): windows, cmdKey, naturalScroll…
local prefs = {}
do
	local ok, p = pcall(dofile, (os.getenv("HOME") or "") .. "/.config/osprey/settings.lua")
	if ok and type(p) == "table" then prefs = p end
end
-- Default for every desktop; osprey.tiled[id] (true/false) records desktops toggled with Tile This Desktop.
local tileDefault = prefs.windows == "tiling"
-- Desktop & Dock: icon size 32–80 plus 26 px of padding, nothing when the dock auto-hides.
DOCK = prefs.dockAutohide == true and 0 or math.max(32, math.min(80, math.floor((tonumber(prefs.dockSize) or 50) + 0.5))) + 26
if prefs.dockPosition == "left" or prefs.dockPosition == "right" then DOCK_EDGE = prefs.dockPosition end

------------------------------------------------------------------- monitors, env
hl.monitor(dofile(SHARE .. "/hypr/display.lua"))
-- Displays arranged in System Settings (settings.json "monitors"): one rule per output.
if type(prefs.monitors) == "table" then
	for _, m in ipairs(prefs.monitors) do
		if type(m) == "table" and type(m.output) == "string" then
			if m.disabled then
				hl.monitor({ output = m.output, disabled = true })
			else
				-- HDR is Hyprland's "hdr" colour mode, which needs 10-bit output; an ICC profile would override
				-- it, so the profile only applies while HDR is off. vrr unset follows misc.vrr.
				hl.monitor({ output = m.output, mode = m.mode or "preferred", position = m.position or "auto",
				             scale = m.scale or "auto", transform = m.transform or 0, mirror = m.mirror, vrr = m.vrr,
				             cm = m.hdr and "hdr" or nil, bitdepth = m.hdr and 10 or nil, icc = not m.hdr and m.icc or nil })
			end
		end
	end
end

hl.env("XCURSOR_THEME", look.cursor)
hl.env("XCURSOR_SIZE", tostring(math.floor(tonumber(prefs.cursorSize) or 24)))   -- Accessibility > Pointer size
hl.env("QS_ICON_THEME", "Papirus-Dark")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
-- Flatpak apps (App Store) in launchers and the Dock.
hl.env("XDG_DATA_DIRS", (os.getenv("HOME") or "") .. "/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:/usr/local/share:/usr/share")
-- Input sources (Keyboard settings, osprey-input): fcitx5 for X11, Qt and SDL apps; GTK and Wayland apps
-- reach it through the text-input protocol without a variable.
-- ponytail: Electron/Chromium apps need --enable-wayland-ime to take part; add it to their launchers if asked.
local typing = type(prefs.inputMethods) == "table" and #prefs.inputMethods > 0
if typing then
	hl.env("XMODIFIERS", "@im=fcitx")
	hl.env("QT_IM_MODULE", "fcitx")
	hl.env("SDL_IM_MODULE", "fcitx")
end
if readable("/proc/driver/nvidia/version") then
	hl.env("LIBVA_DRIVER_NAME", "nvidia")
	hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
	hl.env("NVD_BACKEND", "direct")
end

------------------------------------------------------------------- look and feel
local kb = dofile(SHARE .. "/hypr/keyboard.lua")
if prefs.cmdKey == "alt" then               -- ⌘ next to the space bar, like a Mac keyboard
	kb.options = (kb.options ~= "" and kb.options .. "," or "") .. "altwin:swap_alt_win"
end

hl.config({
	general = {
		gaps_in = look.gapsIn,
		gaps_out = look.gapsOut,
		border_size = look.border,
		col = { active_border = look.activeBorder, inactive_border = look.inactiveBorder },
		layout = "dwindle",
		resize_on_border = true,
		extend_border_grab_area = 12,
		hover_icon_on_border = true,
		snap = { enabled = true, window_gap = GAP, monitor_gap = GAP, respect_gaps = true },
	},
	decoration = {
		rounding = look.radius,
		rounding_power = 2.4,
		-- Plain dark shadows, a little deeper under the focused window (no coloured glow).
		shadow = { enabled = look.shadow, range = 24, render_power = 3, offset = "0 6", color = "rgba(00000066)", color_inactive = "rgba(00000040)" },
		-- 2 passes: nearly identical look to 3 at ~2/3 the GPU cost (blur is the priciest effect).
		blur = { enabled = look.blur, size = 9, passes = 2, vibrancy = 0.25, noise = 0.015, new_optimizations = true, popups = true },
	},
	animations = { enabled = prefs.reduceMotion ~= true },   -- Accessibility > Reduce motion
	input = {
		kb_layout = kb.layout,
		kb_variant = kb.variant,
		kb_options = kb.options,
		follow_mouse = 2, -- click to focus, scroll goes to the window under the pointer
		accel_profile = "adaptive",
		sensitivity = tonumber(prefs.pointerSpeed) or 0,
		repeat_delay = tonumber(prefs.repeatDelay) or 300,
		repeat_rate = tonumber(prefs.repeatRate) or 40,
		touchpad = { natural_scroll = prefs.naturalScroll ~= false, tap_to_click = prefs.tapToClick ~= false, clickfinger_behavior = true, disable_while_typing = true, scroll_factor = 0.6 },
	},
	gestures = { workspace_swipe_cancel_ratio = 0.2, workspace_swipe_min_speed_to_force = 20 },
	misc = {
		force_default_wallpaper = 0,
		disable_hyprland_logo = true,
		disable_splash_rendering = true,
		background_color = "rgb(000000)",
		vrr = 2, -- variable refresh rate for fullscreen apps and games
		focus_on_activate = true,
		middle_click_paste = false,
		mouse_move_enables_dpms = true,
		key_press_enables_dpms = true,
		animate_manual_resizes = false,
	},
	-- Accessibility > Zoom: settings.json "zoom" (1 = off) magnifies around the pointer.
	cursor = { hide_on_key_press = true, zoom_factor = math.max(1, tonumber(prefs.zoom) or 1) },
	render = { direct_scanout = 2 }, -- fullscreen games skip compositing
	xwayland = { force_zero_scaling = true },
	ecosystem = { no_update_news = true, no_donation_nag = true },
})

-- Motion: quick ease-out curves and a firm spring, close to macOS timing.
hl.curve("ospreyOut", { type = "bezier", points = { { 0.22, 1 }, { 0.36, 1 } } })
hl.curve("ospreyIn", { type = "bezier", points = { { 0.55, 0 }, { 1, 0.45 } } })
hl.curve("ospreySpring", { type = "spring", mass = 1, stiffness = 170, dampening = 24 })

hl.animation({ leaf = "global", enabled = true, speed = 4, bezier = "ospreyOut" })
hl.animation({ leaf = "windows", enabled = true, speed = 4, spring = "ospreySpring" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 3, bezier = "ospreyOut", style = "popin 92%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.8, bezier = "ospreyIn", style = "popin 92%" })
hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "ospreyOut" })
-- HUD themes: the focused window's accent-to-blue border turns slowly round it.
hl.curve("ospreyLinear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
hl.animation({ leaf = "borderangle", enabled = look.hud == true, speed = 60, bezier = "ospreyLinear", style = "loop" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.5, bezier = "ospreyOut" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 2.2, bezier = "ospreyOut", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.6, bezier = "ospreyIn", style = "fade" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3.5, bezier = "ospreyOut", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3, bezier = "ospreyOut", style = "slidevert" })

------------------------------------------------------------------- window rules
-- Order matters: later rules win.
hl.window_rule({ name = "osprey-float", match = { class = ".*" }, float = true, center = true, enabled = not tileDefault })

-- A desktop toggled away from the default gets its own rule, made the first time it is toggled
-- (any desktop number). Rules apply in creation order, so dialogs/PiP are re-added after each one.
-- ponytail: each newly toggled desktop adds 3 rules until the next reload; fine for dozens of desktops.
local function float_overrides()
	hl.window_rule({ match = { modal = true }, float = true, center = true })
	hl.window_rule({ match = { title = "^Picture.in.[Pp]icture$" }, float = true, pin = true })
end
local wsRules = {}
local function ws_rule(id)
	wsRules[id] = wsRules[id] or hl.window_rule({ name = "osprey-ws-" .. id, match = { workspace = tostring(id) }, float = not tileDefault })
	return wsRules[id]
end
for id, on in pairs(osprey.tiled) do                -- survive `hyprctl reload`
	if on ~= tileDefault then ws_rule(id) end
end
float_overrides()
hl.window_rule({ name = "osprey-games", match = { class = "^(steam_app_.*|gamescope)$" }, content = "game", idle_inhibit = "always" })
hl.window_rule({ name = "osprey-video", match = { fullscreen = true }, idle_inhibit = "fullscreen" })
hl.window_rule({
	name = "osprey-xwayland-drag",
	match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
	no_focus = true,
})

------------------------------------------------------------------- title bars
-- Apps that leave their title bar to the compositor (kitty, Qt and Electron apps with the system frame) get one
-- from the hyprbars plugin, which build.sh builds with Osprey's Hyprland: Osprey's window buttons on the left,
-- coloured on the focused window, double-click to maximize. GTK apps and Osprey's own draw theirs. Without the
-- plugin (an arm64 cross-build keeps Debian's Hyprland) these apps have none: Cmd+drag moves them.
local HYPRBARS = "/usr/lib/osprey/hyprland/hyprbars.so"
if readable(HYPRBARS) then hl.plugin.load(HYPRBARS) end
if hl.plugin.hyprbars then                       -- loaded (Hyprland reads this file again once it is)
	local function hypr(cmd) return "hyprctl dispatch '" .. cmd .. "'" end
	hl.config({ plugin = { hyprbars = {
		bar_height = 28, bar_color = look.titleBar, col = { text = look.titleText },
		bar_text_font = look.font, bar_text_size = 13, bar_padding = 12, bar_button_padding = 8,
		bar_buttons_alignment = "left", icon_on_hover = true, inactive_button_color = look.buttonIdle,
		on_double_click = hypr('hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })'),
	} } })
	-- Left to right, as in WindowDots.qml: close, minimize (to the Dock), full screen.
	for _, b in ipairs({
		{ look.red, "×", hypr("hl.dsp.window.close()") },
		{ look.yellow, "–", "hyprctl eval 'osprey.minimize()'" },
		{ look.green, "+", hypr('hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" })') },
	}) do
		hl.plugin.hyprbars.add_button({ bg_color = b[1], fg_color = look.buttonIcon, size = 13, icon = b[2], action = b[3] })
	end
	-- Osprey's apps are Qt (Quickshell) and may ask for a server-side bar, but draw their own buttons.
	hl.window_rule({ name = "osprey-own-title-bar", match = { class = "^(osprey-.*|org\\.quickshell)$" }, ["hyprbars:no_bar"] = true })
end

-- Shell surfaces (Quickshell namespaces) get the frosted-glass blur.
hl.layer_rule({ name = "osprey-glass", match = { namespace = "^osprey-(bar|dock|panel|spotlight|mission|launchpad|widgets|notify|osd|polkit)$" }, blur = true, blur_popups = true, ignore_alpha = 0.05, enabled = look.blur })
hl.layer_rule({ name = "osprey-wallpaper", match = { namespace = "^osprey-wallpaper$" }, no_anim = true })
hl.layer_rule({ name = "osprey-slurp", match = { namespace = "^selection$" }, no_anim = true })
hl.layer_rule({ name = "osprey-corner", match = { namespace = "^osprey-corner$" }, no_anim = true })

------------------------------------------------------------------- Osprey actions
-- Callable from the shell with: hyprctl eval 'osprey.snap("left")'

function osprey.toggle_tiling()
	local ws = hl.get_active_workspace()
	if not ws or ws.id < 1 then return end
	local on = not osprey.is_tiled()
	osprey.tiled[ws.id] = on
	if wsRules[ws.id] then
		wsRules[ws.id]:set_enabled(on ~= tileDefault)
	elseif on ~= tileDefault then
		ws_rule(ws.id)
		float_overrides()
	end
	for _, w in ipairs(hl.get_workspace_windows(ws.id)) do
		if w.floating == on then
			hl.dispatch(hl.dsp.window.float({ window = sel(w), action = "toggle" }))
		end
	end
	hl.exec_cmd(IPC .. "osd tiling " .. (on and "on" or "off"))
end

function osprey.is_tiled()
	local ws = hl.get_active_workspace()
	if not ws then return false end
	local t = osprey.tiled[ws.id]
	if t == nil then return tileDefault end
	return t
end

-- Floating windows: left/right half, centred. Tiled desktops: move in the layout.
function osprey.snap(where)
	local w = hl.get_active_window()
	if not w then return end
	if not w.floating then
		local dir = ({ left = "left", right = "right", up = "up", down = "down" })[where]
		if dir then hl.dispatch(hl.dsp.window.move({ direction = dir })) end
		return
	end
	if where == "up" then
		hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
		return
	end
	local m = w.monitor or hl.get_active_monitor()
	local s = m.scale > 0 and m.scale or 1
	local mw, mh = m.width / s, m.height / s
	local db, dl, dr = DOCK_EDGE == "bottom" and DOCK or 0, DOCK_EDGE == "left" and DOCK or 0, DOCK_EDGE == "right" and DOCK or 0
	local top, h = m.y + BAR + GAP, mh - BAR - db - 2 * GAP
	local left, full = m.x + GAP + dl, mw - 2 * GAP - dl - dr
	local half, hh = (full - GAP) / 2, (h - GAP) / 2
	local third = (full - 2 * GAP) / 3
	local r = ({
		left = { left, top, half, h },
		right = { left + half + GAP, top, half, h },
		fill = { left, top, full, h },
		-- quarters (⌥⌘U/I/J/K) and thirds (⌥⌘D/F/G, two thirds ⌥⌘E/T), like Rectangle on a Mac
		tl = { left, top, half, hh },
		tr = { left + half + GAP, top, half, hh },
		bl = { left, top + hh + GAP, half, hh },
		br = { left + half + GAP, top + hh + GAP, half, hh },
		l3 = { left, top, third, h },
		c3 = { left + third + GAP, top, third, h },
		r3 = { left + 2 * (third + GAP), top, third, h },
		l23 = { left, top, 2 * third + GAP, h },
		r23 = { left + third + GAP, top, 2 * third + GAP, h },
	})[where] or { m.x + mw * 0.15, m.y + mh * 0.12, mw * 0.7, mh * 0.72 } -- "down": centred, comfortable size
	if w.fullscreen ~= 0 then hl.dispatch(hl.dsp.window.fullscreen({ window = sel(w), mode = "maximized", action = "unset" })) end
	hl.dispatch(hl.dsp.window.resize({ window = sel(w), x = math.floor(r[3]), y = math.floor(r[4]) }))
	hl.dispatch(hl.dsp.window.move({ window = sel(w), x = math.floor(r[1]), y = math.floor(r[2]) }))
end

-- Whatever activates a floating window (Dock, Cmd+Tab, Mission Control, a notification) also brings
-- it to the front, as on macOS. Hyprland only raises it on a click.
hl.on("window.active", function(w)
	if w and w.floating then hl.dispatch(hl.dsp.window.bring_to_top()) end
end)

-- Called by Osprey's Hyprland patch when a window move ends (title-bar drag or Cmd+drag): dropped
-- with the pointer on the left/right screen edge it fills that half (near a corner: that quarter),
-- on the top edge it maximizes.
function osprey.drag_end()
	local w = hl.get_active_window()
	local c = hl.get_cursor_pos()
	local m = hl.get_monitor_at_cursor()
	if not (w and w.floating and c and m) then return end
	local s = m.scale > 0 and m.scale or 1
	local x, y, mh = c.x - m.x, c.y - m.y, m.height / s
	local v = y < mh * 0.2 and "t" or y > mh * 0.8 and "b" or nil
	if x <= 2 then osprey.snap(v and v .. "l" or "left")
	elseif x >= m.width / s - 3 then osprey.snap(v and v .. "r" or "right")
	elseif y <= 2 then osprey.snap("up")
	end
end

function osprey.minimize(addr)
	local w = addr and hl.get_window(sel({ address = addr })) or hl.get_active_window()
	if w then hl.dispatch(hl.dsp.window.move({ window = sel(w), workspace = "special:minimized", follow = false })) end
end

-- Cmd+H: minimize every window of the focused app.
function osprey.hide_app()
	local a = hl.get_active_window()
	if not a then return end
	for _, w in ipairs(hl.get_windows()) do
		if w.class == a.class and w.workspace and not w.workspace.special then
			hl.dispatch(hl.dsp.window.move({ window = sel(w), workspace = "special:minimized", follow = false }))
		end
	end
end

function osprey.restore(addr)
	local w = hl.get_window(sel({ address = addr }))
	local ws = hl.get_active_workspace()
	if not w or not ws then return end
	hl.dispatch(hl.dsp.window.move({ window = sel(w), workspace = tostring(ws.id) }))
	hl.dispatch(hl.dsp.focus({ window = sel(w) }))
end

-- Cmd+Q: close every window of the focused app.
function osprey.quit_app(class)
	if not class then
		local a = hl.get_active_window()
		if not a then return end
		class = a.class
	end
	for _, w in ipairs(hl.get_windows()) do
		if w.class == class then hl.dispatch(hl.dsp.window.close({ window = sel(w) })) end
	end
end

-- Cmd+`: next window of the same app.
function osprey.cycle_app()
	local a = hl.get_active_window()
	if not a then return end
	local same = {}
	for _, w in ipairs(hl.get_windows()) do
		if w.class == a.class and w.workspace and not w.workspace.special then same[#same + 1] = w end
	end
	table.sort(same, function(x, y) return x.stable_id < y.stable_id end)
	for i, w in ipairs(same) do
		if w.address == a.address then
			local n = same[i % #same + 1]
			hl.dispatch(hl.dsp.focus({ window = sel(n) }))
			hl.dispatch(hl.dsp.window.alter_zorder({ window = sel(n), mode = "top" }))
			return
		end
	end
end

-- Hot corner "Show Desktop": move this desktop's windows aside (to special:desktop); again brings them back.
function osprey.show_desktop()
	local ws = hl.get_active_workspace()
	if not ws or ws.id < 1 then return end
	osprey.hidden = osprey.hidden or {}
	local wins = hl.get_workspace_windows(ws.id)
	if #wins > 0 then
		osprey.hidden[ws.id] = {}
		for _, w in ipairs(wins) do
			table.insert(osprey.hidden[ws.id], w.address)
			hl.dispatch(hl.dsp.window.move({ window = sel(w), workspace = "special:desktop", follow = false }))
		end
	else
		for _, a in ipairs(osprey.hidden[ws.id] or {}) do
			local w = hl.get_window(sel({ address = a }))
			if w then hl.dispatch(hl.dsp.window.move({ window = sel(w), workspace = tostring(ws.id), follow = false })) end
		end
		osprey.hidden[ws.id] = nil
	end
end

------------------------------------------------------------------- desktops
-- Desktops are workspaces 1, 2, 3…, and each screen has its own row: a workspace belongs to the screen
-- (Hyprland monitor) it was made on. Desktops are numbered by position within their screen (Desktop 1, 2,
-- 3…), so a gap (a removed desktop, or another screen's) never shows, and ⌃1…⌃9 go to the first…ninth of
-- the focused screen. A window that goes full screen stays on its desktop, as on other Linux desktops.
local function screen_name(o) return o and o.name end
local function focused_screen() return screen_name(hl.get_active_monitor()) end

-- Workspace ids of a screen's desktops (default: the focused screen), in order. Without a known screen
-- (no monitor reported), every desktop counts, as one row.
local function desktop_ids(screen)
	screen = screen or focused_screen()
	local ids = {}
	for _, ws in ipairs(hl.get_workspaces()) do
		local on = screen_name(ws.monitor)
		if ws.id > 0 and (not screen or not on or on == screen) then ids[#ids + 1] = ws.id end
	end
	table.sort(ids)
	return ids
end

-- Desktop number `n` (by position) on a screen. Past the last one: a new desktop after it (the first ids
-- free on every screen), as ⌃5 always made a desktop. Hyprland makes it on the focused screen.
local function desktop_at(n, screen)
	local ids = desktop_ids(screen)
	if ids[n] then return ids[n] end
	local used = {}
	for _, ws in ipairs(hl.get_workspaces()) do used[ws.id] = true end
	local id = ids[#ids] or 0
	for _ = 1, n - #ids do
		repeat id = id + 1 until not used[id]
	end
	return id
end

-- The shell acts for the screen its Overview or menu bar is on: focus that screen first, so a new
-- desktop is made there.
local function on_screen(screen)
	local now = focused_screen()
	if screen and now and screen ~= now then hl.dispatch(hl.dsp.focus({ monitor = screen })) end
end

-- Remove a desktop (Mission Control's ×, the menu bar's desktop menu). Its windows move to the desktop before
-- it on the same screen (after it, for the first one), out of full screen; nothing closes. A screen's last
-- desktop stays.
function osprey.remove_desktop(id)
	local active = hl.get_active_workspace()
	id = id or (active and active.id)
	local ws
	for _, w in ipairs(hl.get_workspaces()) do
		if w.id == id then ws = w end
	end
	if not ws then return end
	local ids = desktop_ids(screen_name(ws.monitor))
	local to
	for k, i in ipairs(ids) do
		if i == id then to = ids[k - 1] or ids[k + 1] end
	end
	if not to then return end
	for _, w in ipairs(hl.get_workspace_windows(id)) do
		if w.fullscreen >= 2 then hl.dispatch(hl.dsp.window.fullscreen({ window = sel(w), mode = "fullscreen", action = "unset" })) end
		hl.dispatch(hl.dsp.window.move({ window = sel(w), workspace = tostring(to), follow = false }))
	end
	-- the screen showing it shows the one its windows went to
	local shown = ws.monitor and ws.monitor.active_workspace or active
	if shown and shown.id == id then hl.dispatch(hl.dsp.focus({ workspace = tostring(to) })) end
end

osprey.desktop_at = desktop_at

-- Go to desktop number `n` by position on the focused screen: ⌃1…⌃9 and the voice command "desktop 3".
function osprey.go_desktop(n)
	hl.dispatch(hl.dsp.focus({ workspace = tostring(desktop_at(n)) }))
end

-- A new desktop after a screen's last one (Mission Control's +, the desktop menu; default: the focused screen).
function osprey.new_desktop(screen)
	on_screen(screen)
	hl.dispatch(hl.dsp.focus({ workspace = tostring(desktop_at(#desktop_ids(screen) + 1, screen)) }))
end

-- A window to a new desktop after the last one on its screen (Mission Control's +, Move to New Desktop);
-- you stay where you are.
function osprey.move_to_new_desktop(addr)
	local w = addr and hl.get_window(sel({ address = addr })) or hl.get_active_window()
	if not w then return end
	local screen = screen_name(w.monitor) or screen_name(w.workspace and w.workspace.monitor)
	on_screen(screen)
	local id = desktop_at(#desktop_ids(screen) + 1, screen)
	hl.dispatch(hl.dsp.window.move({ window = sel(w), workspace = tostring(id), follow = false }))
end

-- Cmd+Tab app switcher (Switcher.qml). While it's open, Q/H/arrows/Esc act on it; releasing Cmd switches.
osprey.switching = false
local function switcher(cmd)
	if cmd == "next" or cmd == "prev" then osprey.switching = true end
	if cmd == "commit" or cmd == "cancel" then
		if not osprey.switching then return end
		osprey.switching = false
	end
	hl.exec_cmd(IPC .. "switcher " .. cmd)
end
osprey.switcher = switcher

-- Cmd shortcuts: send Ctrl+key to the app (Ctrl+Shift+key in terminals).
local TERMINALS = { kitty = true, foot = true, Alacritty = true, ["com.mitchellh.ghostty"] = true, ["org.gnome.Console"] = true, ["org.gnome.Ptyxis"] = true }
local TERMINAL_KEYS = { C = true, V = true, T = true, W = true, N = true, F = true }
local TABBED = { ["firefox-esr"] = true, firefox = true, chromium = true, ["google-chrome"] = true, ["org.gnome.Nautilus"] = true, ["org.gnome.TextEditor"] = true, code = true, kitty = true, ["org.gnome.Ptyxis"] = true }

function osprey.cmd(key, shift)
	local w = hl.get_active_window()
	if not w then return end
	local mods = shift and "CTRL SHIFT" or "CTRL"
	if TERMINALS[w.class] and TERMINAL_KEYS[key] then mods = "CTRL SHIFT" end
	hl.dispatch(hl.dsp.send_shortcut({ window = sel(w), mods = mods, key = key }))
end

-- Send a fixed key combo to the focused app (text navigation, back/forward).
function osprey.key(mods, key)
	local w = hl.get_active_window()
	if w then hl.dispatch(hl.dsp.send_shortcut({ window = sel(w), mods = mods, key = key })) end
end

-- Cmd+W: close the tab in tabbed apps, otherwise the window.
function osprey.close()
	local w = hl.get_active_window()
	if not w then return end
	if TABBED[w.class] then osprey.cmd("W") else hl.dispatch(hl.dsp.window.close({ window = sel(w) })) end
end

------------------------------------------------------------------- key bindings
-- Every shortcut is listed in shortcuts.txt (id | keys | name); System Settings > Keyboard changes them
-- (settings.json "shortcuts": { id = { keys = "SUPER + K", off = true } }). ACTIONS says what each id does.
local CMD = "SUPER"
local function bind(keys, fn, opts) hl.bind(keys, fn, opts) end

-- Accessibility > Zoom keyboard shortcuts (⌥⌘= / ⌥⌘- zoom in and out, ⌥⌘8 turns zoom on or off).
osprey.zoomf = nil
function osprey.zoom(step)
	local z = osprey.zoomf or math.max(1, tonumber(prefs.zoom) or 1)
	if step == 0 then z = z > 1 and 1 or 2 else z = math.min(4, math.max(1, z + step)) end
	osprey.zoomf = z
	hl.config({ cursor = { zoom_factor = z } })
end

local function send(k, shift) return function() osprey.cmd(k, shift) end end
local function key(mods, k) return function() osprey.key(mods, k) end end
local function snap(where) return function() osprey.snap(where) end end
local function sh(cmd) return function() hl.exec_cmd(cmd) end end
local function dsp(f, arg) return function() hl.dispatch(f(arg)) end end

local ACTIONS = {
	copy = send("C"), paste = send("V"), cut = send("X"), undo = send("Z"), redo = send("Z", true),
	["select-all"] = send("A"), find = send("F"), save = send("S"), open = send("O"), print = send("P"),
	["new-window"] = send("N"), ["new-tab"] = send("T"),
	close = function() osprey.close() end,
	quit = function() osprey.quit_app() end,
	["switch-tab"] = function(i) osprey.cmd(tostring(i)) end,
	back = key("ALT", "Left"), forward = key("ALT", "Right"),
	["zoom-in"] = send("equal"), ["zoom-out"] = send("minus"), ["zoom-reset"] = send("0"),
	["line-start"] = key("", "Home"), ["line-end"] = key("", "End"),
	["select-line-start"] = key("SHIFT", "Home"), ["select-line-end"] = key("SHIFT", "End"),
	["doc-start"] = key("CTRL", "Home"), ["doc-end"] = key("CTRL", "End"),
	["delete-line"] = function() osprey.key("SHIFT", "Home") osprey.key("", "BackSpace") end,
	["word-prev"] = key("CTRL", "Left"), ["word-next"] = key("CTRL", "Right"),
	["select-word-prev"] = key("CTRL SHIFT", "Left"), ["select-word-next"] = key("CTRL SHIFT", "Right"),
	["delete-word"] = key("CTRL", "BackSpace"),

	switcher = function() switcher("next") end,
	["switcher-back"] = function() switcher("prev") end,
	["next-window"] = function() osprey.cycle_app() end,
	minimize = function() osprey.minimize() end,
	hide = function() osprey.hide_app() end,
	fullscreen = dsp(hl.dsp.window.fullscreen, { mode = "fullscreen", action = "toggle" }),
	["force-quit"] = dsp(hl.dsp.window.kill),
	["tile-left"] = snap("left"), ["tile-right"] = snap("right"), maximize = snap("up"), center = snap("down"),
	fill = snap("fill"), ["tile-tl"] = snap("tl"), ["tile-tr"] = snap("tr"), ["tile-bl"] = snap("bl"), ["tile-br"] = snap("br"),
	["third-left"] = snap("l3"), ["third-center"] = snap("c3"), ["third-right"] = snap("r3"),
	["two-thirds-left"] = snap("l23"), ["two-thirds-right"] = snap("r23"),
	["toggle-tiling"] = function() osprey.toggle_tiling() end,
	["focus-left"] = dsp(hl.dsp.focus, { direction = "left" }), ["focus-right"] = dsp(hl.dsp.focus, { direction = "right" }),
	["focus-up"] = dsp(hl.dsp.focus, { direction = "up" }), ["focus-down"] = dsp(hl.dsp.focus, { direction = "down" }),

	["mission-control"] = sh(IPC .. "mission toggle"),
	launchpad = sh(IPC .. "launchpad toggle"),
	-- "m": the focused screen's desktops (the three-finger swipe uses the same)
	["desktop-prev"] = dsp(hl.dsp.focus, { workspace = "m-1" }),
	["desktop-next"] = dsp(hl.dsp.focus, { workspace = "m+1" }),
	["desktop-go"] = function(i) osprey.go_desktop(i) end,
	["desktop-move"] = function(i) hl.dispatch(hl.dsp.window.move({ workspace = tostring(desktop_at(i)) })) end,

	spotlight = sh(IPC .. "spotlight toggle"),
	files = sh(FILES),
	emoji = sh(IPC .. "spotlight emoji"),
	install = sh(IPC .. "spotlight install"),
	clipboard = sh(IPC .. "spotlight clipboard"),
	colorpick = sh("osprey-colorpick"),
	themes = sh(IPC .. "spotlight search theme"),
	["wallpaper-next"] = sh("osprey-theme wallpaper next"),
	terminal = sh(TERMINAL),
	["screenshot-screen"] = sh("osprey-screenshot screen"),
	["screenshot-area"] = sh("osprey-screenshot area"),
	capture = sh(IPC .. "capture toggle"),
	["record-stop"] = sh("osprey-record stop"),
	lock = sh(LOCK),
	["switch-user"] = sh("osprey-session switch-user"),
	logout = sh(IPC .. "session logout"),

	ask = sh(IPC .. "spotlight ask"),
	["ask-screen"] = sh("osprey-screenshot ask"),
	dictation = sh("osprey-dictate"),
	voice = sh("osprey-dictate --command"),
	agent = sh("osprey-agent --here"),

	["a11y-zoom-in"] = function() osprey.zoom(0.5) end,
	["a11y-zoom-out"] = function() osprey.zoom(-0.5) end,
	["a11y-zoom-toggle"] = function() osprey.zoom(0) end,
	osk = sh("osprey-osk toggle"),     -- does nothing while Accessibility › On-screen keyboard is off

	-- the shell shows the volume/brightness HUD
	["volume-up"] = sh("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"),
	["volume-down"] = sh("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
	mute = sh("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
	["mic-mute"] = sh("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),
	["brightness-up"] = sh("brightnessctl -e4 -n2 set 5%+ && " .. IPC .. "osd brightness"),
	["brightness-down"] = sh("brightnessctl -e4 -n2 set 5%- && " .. IPC .. "osd brightness"),
	["play-pause"] = sh("playerctl play-pause"),
	["media-next"] = sh("playerctl next"),
	["media-prev"] = sh("playerctl previous"),
}
-- Mouse bindings take the dispatcher itself.
local MOUSE = { ["move-window"] = hl.dsp.window.drag, ["resize-window"] = hl.dsp.window.resize }
local REPEAT, LOCKED = { repeating = true }, { locked = true, repeating = true }
local OPTS = {
	["word-prev"] = REPEAT, ["word-next"] = REPEAT, ["select-word-prev"] = REPEAT, ["select-word-next"] = REPEAT,
	["delete-word"] = REPEAT, switcher = REPEAT, ["switcher-back"] = REPEAT,
	["a11y-zoom-in"] = REPEAT, ["a11y-zoom-out"] = REPEAT,
	["volume-up"] = LOCKED, ["volume-down"] = LOCKED, mute = LOCKED, ["mic-mute"] = LOCKED,
	["brightness-up"] = LOCKED, ["brightness-down"] = LOCKED,
	["play-pause"] = { locked = true }, ["media-next"] = { locked = true }, ["media-prev"] = { locked = true },
	["switch-user"] = { locked = true },   -- the lock screen has no buttons: from there, this is the way to log in as someone else
}
local ZOOM_KEYS = { ["a11y-zoom-in"] = true, ["a11y-zoom-out"] = true, ["a11y-zoom-toggle"] = true }

-- "ctrl + super + c" and "SUPER + CTRL + C" are the same combo (same rule as settings/shortcuts.js).
local MOD_ORDER = { SUPER = 1, CTRL = 2, ALT = 3, SHIFT = 4 }
local function norm(combo)
	local mods, k = {}, ""
	for raw in combo:gmatch("[^+]+") do
		local part = raw:match("^%s*(.-)%s*$")
		local u = part:upper()
		if u == "CONTROL" then u = "CTRL" end
		if MOD_ORDER[u] then mods[#mods + 1] = u elseif part ~= "" then k = part:lower() end
	end
	table.sort(mods, function(a, b) return MOD_ORDER[a] < MOD_ORDER[b] end)
	mods[#mods + 1] = k
	return table.concat(mods, " + ")
end

local catalog = {}
do
	local f = io.open(SHARE .. "/shortcuts.txt")
	if f then
		for line in f:lines() do
			if not line:match("^%s*#") and line:find("|", 1, true) then
				local p = {}
				for x in (line .. "|"):gmatch("(.-)|") do p[#p + 1] = x:match("^%s*(.-)%s*$") end
				catalog[#catalog + 1] = { id = p[1], keys = p[2] }
			end
		end
		f:close()
	end
end
local mine = type(prefs.shortcuts) == "table" and prefs.shortcuts or {}
local function keys_of(s)
	local o = type(mine[s.id]) == "table" and mine[s.id] or {}
	if o.off == true then return "" end
	return type(o.keys) == "string" and o.keys or s.keys
end

-- The app switcher's first key (SUPER for Cmd+Tab) is held while it's open: releasing it switches,
-- and while it's held Q/H/arrows/Esc act on the switcher instead of their usual shortcut.
local HELD = { SUPER = { "Super_L", "Super_R" }, ALT = { "Alt_L", "Alt_R" }, CTRL = { "Control_L", "Control_R" } }
local SW = ""
for _, s in ipairs(catalog) do
	if s.id == "switcher" then SW = (keys_of(s):match("^%s*(%a+)%s*%+") or ""):upper() end
end
local IN_SWITCHER = { Q = "quit", H = "hide", Left = "prev", Right = "next", Escape = "cancel" }
local SWITCH = {}
if HELD[SW] then
	for k, cmd in pairs(IN_SWITCHER) do SWITCH[norm(SW .. " + " .. k)] = cmd end
end

-- While System Settings records a new shortcut (osprey.recording = a deadline), keys Hyprland would
-- grab are reported to it instead of acting; other keys reach the Settings window as usual.
local REPORT = "qs ipc -p " .. SHARE .. "/settings call keys pressed "
local function guarded(combo, fn)
	local n = norm(combo)
	return function()
		if osprey.recording and os.time() < osprey.recording then
			hl.exec_cmd(REPORT .. "'" .. combo .. "'")
		elseif osprey.switching and SWITCH[n] then
			switcher(SWITCH[n])
		else
			fn()
		end
	end
end

local taken = {}
for _, s in ipairs(catalog) do
	local act = ACTIONS[s.id] or MOUSE[s.id]
	if act and not (ZOOM_KEYS[s.id] and prefs.zoomKeys ~= true) then
		for raw in keys_of(s):gmatch("[^,]+") do
			local combo = raw:match("^%s*(.-)%s*$")
			local many = combo:find("#", 1, true)            -- "#" stands for 1…9
			for i = 1, many and 9 or 1 do
				local c = many and (combo:gsub("#", tostring(i))) or combo
				if c ~= "" and not taken[norm(c)] then
					taken[norm(c)] = true
					if MOUSE[s.id] then
						bind(c, MOUSE[s.id](), { mouse = true })
					else
						bind(c, guarded(c, function() act(i) end), OPTS[s.id])
					end
				end
			end
		end
	end
end

-- Switcher keys no shortcut uses, and switching on release of the held key.
-- transparent: Hyprland otherwise skips a release bind when another key (Tab) was pressed meanwhile.
if HELD[SW] then
	for k, cmd in pairs(IN_SWITCHER) do
		local c = SW .. " + " .. k
		if not taken[norm(c)] then
			taken[norm(c)] = true
			bind(c, guarded(c, function() if osprey.switching then switcher(cmd) end end))
		end
	end
	for _, k in ipairs(HELD[SW]) do
		bind(SW .. " + " .. k, function() switcher("commit") end, { release = true, transparent = true })
	end
end

-- Every other Cmd+letter goes to the app as Ctrl+letter (Shift+Cmd+letter as Ctrl+Shift+letter).
-- Letters with a shortcut of their own (Copy…) aren't passed on once that shortcut is moved.
for _, k in ipairs({ "A", "B", "C", "D", "E", "F", "G", "I", "K", "L", "N", "O", "P", "R", "S", "T", "U", "V", "X", "Y", "Z" }) do
	for _, shift in ipairs({ false, true }) do
		local c = CMD .. (shift and " + SHIFT + " or " + ") .. k
		if not taken[norm(c)] and (shift or not ("ACFNOPSTVXZ"):find(k, 1, true)) then
			taken[norm(c)] = true
			bind(c, guarded(c, function() osprey.cmd(k, shift) end))
		end
	end
end

-- Trackpad: three fingers sideways switch desktops, up opens Mission Control.
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
hl.gesture({ fingers = 3, direction = "up", action = function() hl.exec_cmd(IPC .. "mission toggle") end })

------------------------------------------------------------------- autostart
hl.on("hyprland.start", function()
	hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE")
	-- App menus for the menu bar: must be up before apps start, so Qt apps export their menus.
	hl.exec_cmd("osprey-appmenu daemon")
	-- Clipboard history (⌥⌘V): text copied from now on, skipping password managers.
	hl.exec_cmd("wl-paste --type text --watch osprey-clip store")
	-- Theme colours for GTK, kitty, editors (and the shell/Hyprland files above), before apps start.
	hl.exec_cmd("osprey-theme apply")
	-- nice -5 (allowed by /etc/security/limits.d/90-osprey.conf): the shell stays smooth under load.
	-- The shell notices new apps only in folders that exist when it starts: make the ones apps get installed
	-- into (web apps, LM Studio, Flathub per user; the system one comes from /etc/tmpfiles.d/osprey-apps.conf).
	hl.exec_cmd([[sh -c 'mkdir -p "$HOME/.local/share/applications" "$HOME/.local/share/flatpak/exports/share/applications"; ]]
		.. "exec nice -n -5 qs -p " .. SHARE .. "/shell'")
	hl.exec_cmd("hypridle -c " .. SHARE .. "/hypr/hypridle.conf")
	if typing then hl.exec_cmd("osprey-input apply") end
	-- Accessibility › On-screen keyboard: ready, hidden until the keyboard button in the menu bar.
	if prefs.osk then hl.exec_cmd("osprey-osk --hidden") end
	-- 2-in-1s and tablets: the built-in screen follows the accelerometer (exits at once without one).
	hl.exec_cmd("osprey-autorotate")
	-- Secure edition: a notice when USBGuard blocks a device you plug in (exits at once without USBGuard).
	hl.exec_cmd("osprey-usb-watch")
	-- TPM unlock (Settings › Fingerprint & Password): say why the disk password was asked, when the TPM refused
	-- because Secure Boot or the firmware changed (/run/osprey/tpm-unlock, from the initramfs).
	hl.exec_cmd([[sh -c 'grep -qs ^changed /run/osprey/tpm-unlock && a=$(notify-send -a "Disk Encryption" -i security-high -A open="Set PIN Again" "Set your PIN again" "Osprey asked for the disk password because Secure Boot or the firmware changed. Set your PIN again to go on using it.") && [ "$a" = open ] && osprey-settings password']])
	-- API keys typed in Setup Assistant move into the login keyring (now that it's open).
	hl.exec_cmd("osprey-agent import-keys")
	-- Programs that install a login item (/etc/xdg/autostart): KDE Connect, printer status, user dirs.
	-- (xdg-desktop-autostart.target refuses a manual start: osprey-session.target pulls it in.)
	hl.exec_cmd("systemctl --user start osprey-session.target")
end)
