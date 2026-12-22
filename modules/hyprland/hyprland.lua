local theme = require("theme-colors")

local function optional(name, ...)
	if not package.searchpath(name, package.path) then
		return
	end
	local ok, err = pcall(function(...)
		local m = require(name)
		if type(m) == "function" then
			m(...)
		end
	end, ...)
	if not ok then
		hl.notification.create({ text = name .. ".lua: " .. tostring(err), timeout = 10000 })
	end
end

local MOD = "SUPER"

local PLACES = {
	{ name = "code", panes = 2, apps = { "kitty", "yazi", "[Ee]macs" } },
	{ name = "web", panes = 1, apps = { "vela" } },
	{ name = "school", panes = 1, apps = { "moodle", "outlook", "calendar", "deadlines" } },
	{ name = "chat", panes = 1, apps = { "whatsapp" } },
	{
		name = "games",
		apps = {
			"steam",
			"steam_app_.*",
			"gamescope",
			"heroic",
			"org\\.prismlauncher\\.PrismLauncher",
			"Minecraft.*",
			"com\\.vysp3r\\.ProtonPlus",
		},
	},
}

local function paned(ws)
	local p = ws and PLACES[ws.id]
	return p and p.panes and p
end

local function solid_look()
	local state = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
	local f = io.open(state .. "/quickshell/look", "r")
	if not f then
		return false
	end
	local v = f:read("l")
	f:close()
	return v == "solid"
end

local FLAT = not solid_look()

local function monitor_rules()
	local state = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
	local f = io.open(state .. "/quickshell/monitors", "r")
	if not f then
		return
	end
	for line in f:lines() do
		local c = {}
		for field in (line .. "\t"):gmatch("([^\t]*)\t") do
			c[#c + 1] = field
		end
		if c[1] and c[1] ~= "" then
			local rule = { output = c[1] }
			if c[2] ~= "" then
				rule.mode = c[2]
			end
			if c[3] ~= "" then
				rule.position = c[3]
			end
			if c[4] ~= "" then
				rule.scale = tonumber(c[4])
			end
			if c[5] ~= "" then
				rule.transform = tonumber(c[5])
			end
			if c[6] ~= "" then
				rule.vrr = tonumber(c[6])
			end
			if c[7] ~= "" then
				rule.mirror = c[7]
			end
			if c[8] == "1" then
				rule.disabled = true
			end
			hl.monitor(rule)
		end
	end
	f:close()
end

hl.on("hyprland.start", function()
	hl.exec_cmd("awww-daemon")
	hl.exec_cmd("vesktop")
	for _, m in ipairs(hl.get_monitors()) do
		hl.exec_cmd("system-manager wallpaper output '" .. m.name .. "'")
	end
end)

hl.on("monitor.added", function(m)
	hl.exec_cmd("system-manager wallpaper output '" .. m.name .. "'")
end)

hl.config({
	input = {
		kb_layout = "pt",
		kb_options = "ctrl:nocaps,custom:shift_numlock_capslock",
		numlock_by_default = true,
		repeat_rate = 25,
		repeat_delay = 200,
		follow_mouse = 3,
		touchpad = {
			natural_scroll = true,
		},
	},
	binds = {
		hide_special_on_workspace_change = true,
	},
	misc = {
		focus_on_activate = true,
		allow_session_lock_restore = true,
	},
	general = {
		gaps_in = 4,
		gaps_out = 8,
		border_size = 1,
		layout = "scrolling",
	},
	group = {
		auto_group = false,
		groupbar = {
			enabled = false,
		},
	},
	dwindle = {
		force_split = 2,
		preserve_split = true,
	},
	scrolling = {
		column_width = 1.0,
		focus_fit_method = 1,
		follow_min_visible = 0.9,
		direction = "right",
	},
	decoration = {
		blur = {
			enabled = FLAT,
			size = 8,
			passes = 3,
			noise = 0,
			contrast = 1,
			vibrancy = 0,
		},
		dim_inactive = true,
		dim_strength = 0.1,
		dim_special = 0.5,
	},
	render = {
		direct_scanout = 2,
	},
	cursor = {
		no_hardware_cursors = 0,
		use_cpu_buffer = 0,
	},
})

monitor_rules()

local group = ""

local function section(name)
	group = name
end

local function bind(mods, key, dispatcher, opts)
	if not key or not dispatcher then
		return
	end

	local mod_string = ""

	if type(mods) == "table" then
		mod_string = table.concat(mods, " + ")
	elseif type(mods) == "string" and mods ~= "" then
		mod_string = mods
	end

	local keybind = tostring(key)

	if mod_string ~= "" then
		keybind = mod_string .. " + " .. keybind
	end

	local o = {}
	for k, v in pairs(opts or {}) do
		if k ~= "desc" and k ~= "keys" and k ~= "group" then
			o[k] = v
		end
	end
	if opts and opts.desc then
		o.description = table.concat({ opts.group or group, opts.desc, opts.keys or "" }, "\t")
	end

	hl.bind(keybind, dispatcher, o)
end

local function float_scattered(w)
	local m = w.monitor
	local mw, mh = m.width / m.scale, m.height / m.scale
	local ww, wh = math.floor(mw * 0.5), math.floor(mh * 0.55)
	local uw = mw - m.reserved.left - m.reserved.right
	local uh = mh - m.reserved.top - m.reserved.bottom
	local left, top = m.x + m.reserved.left + uw * 0.09, m.y + m.reserved.top + uh * 0.12
	local fx, fy = math.max(0, uw * 0.82 - ww), math.max(0, uh * 0.76 - wh)
	local others = {}
	for _, o in ipairs(hl.get_windows({ workspace = w.workspace.id, floating = true, mapped = true })) do
		if o.address ~= w.address and not o.hidden then
			others[#others + 1] = o
		end
	end
	local nx, ny = math.max(1, math.ceil(fx / 8)), math.max(1, math.ceil(fy / 8))
	local px, py, best, ties = 0, 0, math.huge, 0
	for i = 0, nx do
		for j = 0, ny do
			local rx, ry = fx * i / nx, fy * j / ny
			local x, y = math.floor(left + rx), math.floor(top + ry)
			local cost = 0
			for _, o in ipairs(others) do
				local ox = math.min(x + ww, o.at.x + o.size.x) - math.max(x, o.at.x)
				local oy = math.min(y + wh, o.at.y + o.size.y) - math.max(y, o.at.y)
				cost = cost + math.max(0, ox) * math.max(0, oy)
			end
			if math.abs(rx - fx / 2) <= fx * 0.15 and math.abs(ry - fy / 2) <= fy * 0.15 then
				cost = cost + 0.5
			end
			if cost < best then
				px, py, best, ties = x, y, cost, 1
			elseif cost == best then
				ties = ties + 1
				if math.random(ties) == 1 then
					px, py = x, y
				end
			end
		end
	end
	hl.dispatch(hl.dsp.window.float({ action = "set", window = w }))
	hl.dispatch(hl.dsp.window.resize({ x = ww, y = wh, window = w }))
	hl.dispatch(hl.dsp.window.move({ x = px, y = py, relative = false, window = w }))
end

local function column_tabs()
	local w = hl.get_active_window()
	if not w or w.floating then
		return
	end
	if w.group then
		hl.dispatch(hl.dsp.group.toggle())
		return
	end
	local mates = {}
	for _, o in ipairs(hl.get_windows({ workspace = w.workspace.id, floating = false })) do
		if o.address ~= w.address and o.at.x == w.at.x then
			mates[#mates + 1] = o
		end
	end
	hl.dispatch(hl.dsp.group.toggle())
	local g = hl.get_active_window().group
	if not g then
		return
	end
	for _, o in ipairs(mates) do
		g:add(o)
	end
	hl.dispatch(hl.dsp.focus({ window = w }))
end

local function in_column(w, dir)
	for _, o in ipairs(hl.get_windows({ workspace = w.workspace.id, floating = false })) do
		if
			o.address ~= w.address
			and o.at.x == w.at.x
			and (dir == "d" and o.at.y > w.at.y or dir == "u" and o.at.y < w.at.y)
		then
			return true
		end
	end
	return false
end

local function vertical(dir, within, across, step)
	return function()
		local w = hl.get_active_window()
		if step and w and w.group and w.group.size > 1 then
			hl.dispatch(step)
		elseif w and (w.floating or in_column(w, dir)) then
			hl.dispatch(within)
		else
			hl.dispatch(across)
		end
	end
end

local axes = { l = { -1, 0 }, r = { 1, 0 }, u = { 0, -1 }, d = { 0, 1 } }

local function offset(from, o, dir)
	local v = axes[dir]
	local dx = o.at.x + o.size.x / 2 - from.at.x - from.size.x / 2
	local dy = o.at.y + o.size.y / 2 - from.at.y - from.size.y / 2
	return dx * v[1] + dy * v[2], math.sqrt(dx * dx + dy * dy)
end

local function ahead(from, o, dir)
	local s = offset(from, o, dir)
	if s ~= 0 then
		return s > 0
	end
	if o.floating == from.floating then
		return false
	end
	local v = axes[dir]
	return o.floating == (v[1] + v[2] > 0)
end

local function pick(from, dir, candidates)
	local best, best_near, best_d
	for _, o in ipairs(candidates) do
		if o.address ~= from.address and ahead(from, o, dir) then
			local s, d = offset(from, o, dir)
			local near = d > 0 and s / d > math.cos(0.3 * math.pi)
			if not best or (near and not best_near) or (near == best_near and d < best_d) then
				best, best_near, best_d = o, near, d
			end
		end
	end
	return best
end

local function floats_on(w)
	local out = {}
	if w.fullscreen > 0 then
		return out
	end
	for _, o in ipairs(hl.get_windows({ workspace = w.workspace.id, floating = true, mapped = true })) do
		if not (o.hidden or o.pinned) then
			out[#out + 1] = o
		end
	end
	return out
end

local function last_tiled(w)
	local best
	for _, o in ipairs(hl.get_windows({ workspace = w.workspace.id, floating = false })) do
		local id = o.focus_history_id
		if id >= 0 and (not best or id < best.focus_history_id) then
			best = o
		end
	end
	return best
end

local function float_focus(dir, tiled_move)
	return function()
		local w = hl.get_active_window()
		if not w then
			return tiled_move()
		end
		local candidates = floats_on(w)
		local t = w.floating and last_tiled(w)
		if t then
			candidates[#candidates + 1] = t
		end
		local o = pick(w, dir, candidates)
		if o then
			hl.dispatch(hl.dsp.focus({ window = o }))
		elseif t then
			hl.dispatch(hl.dsp.focus({ window = t }))
			tiled_move()
		elseif not w.floating then
			tiled_move()
		end
	end
end

local function focus_vertical(dir, step)
	return float_focus(
		dir,
		vertical(
			dir,
			hl.dsp.focus({ direction = dir }),
			hl.dsp.focus({ workspace = dir == "d" and "e+1" or "e-1" }),
			step
		)
	)
end

local function swap_vertical(dir)
	return vertical(
		dir,
		hl.dsp.window.swap({ direction = dir }),
		hl.dsp.window.move({ workspace = dir == "d" and "r+1" or "r-1" })
	)
end

local function has_tag(w, name)
	for _, t in ipairs(w.tags) do
		if t == name then
			return true
		end
	end
	return false
end

local function tag(w, change)
	hl.dispatch(hl.dsp.window.tag({ tag = change, window = w }))
end

local refullscreen = { remaximize = "maximized", refullscreen = "fullscreen" }

local function column_focus(dir)
	return float_focus(dir, function()
		local w = hl.get_active_window()
		if w and w.fullscreen > 0 then
			tag(w, w.fullscreen == 1 and "+remaximize" or "+refullscreen")
			hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = w.fullscreen_client, window = w }))
		end
		if paned(hl.get_active_workspace()) then
			hl.dispatch(hl.dsp.focus({ direction = dir }))
		else
			hl.dispatch(hl.dsp.layout("focus " .. dir))
		end
	end)
end

local function swap_column(dir)
	return function()
		if paned(hl.get_active_workspace()) then
			hl.dispatch(hl.dsp.window.swap({ direction = dir }))
		else
			hl.dispatch(hl.dsp.layout("swapcol " .. dir))
		end
	end
end

local function widen(step)
	return function()
		local w = hl.get_active_window()
		if not (w and paned(w.workspace)) then
			hl.dispatch(hl.dsp.layout("colresize " .. step .. "conf"))
			return
		end
		local ratio = 1
		if step == "+" then
			ratio = 1.5
			for _, o in ipairs(hl.get_windows({ workspace = w.workspace.id, floating = false })) do
				if o.at.x < w.at.x then
					ratio = 0.5
				end
			end
		end
		hl.dispatch(hl.dsp.layout("splitratio " .. ratio .. " exact"))
	end
end

local function pip_slots(w, width, height)
	local m = w.monitor
	local gap = hl.get_config("general.gaps_out")
	local left = m.x + m.reserved.left + gap.left
	local top = m.y + m.reserved.top + gap.top
	local right = m.x + m.width / m.scale - m.reserved.right - gap.right - width
	local bottom = m.y + m.height / m.scale - m.reserved.bottom - gap.bottom - height
	return { left, (left + right) / 2, right }, { top, (top + bottom) / 2, bottom }
end

local function nearest(slots, v)
	local best = 1
	for i, s in ipairs(slots) do
		if math.abs(s - v) < math.abs(slots[best] - v) then
			best = i
		end
	end
	return best
end

local function pip_move(dir, otherwise)
	return function()
		local w = hl.get_active_window()
		if not (w and w.pinned) then
			if type(otherwise) == "function" then
				otherwise()
			else
				hl.dispatch(otherwise)
			end
			return
		end
		local xs, ys = pip_slots(w, w.size.x, w.size.y)
		local dc = dir == "l" and -1 or dir == "r" and 1 or 0
		local dr = dir == "u" and -1 or dir == "d" and 1 or 0
		local c, r = nearest(xs, w.at.x) + dc, nearest(ys, w.at.y) + dr
		if c == 2 and r == 2 then
			c, r = c + dc, r + dr
		end
		c, r = math.max(1, math.min(3, c)), math.max(1, math.min(3, r))
		hl.dispatch(hl.dsp.window.move({ x = math.floor(xs[c]), y = math.floor(ys[r]), relative = false, window = w }))
	end
end

local function send(w, target)
	if w.class == "vesktop" then
		return
	end
	local from = w.workspace.id
	local stay
	for _, o in ipairs(hl.get_windows({ workspace = from, mapped = true })) do
		local id = o.focus_history_id
		if o.address ~= w.address and not o.pinned and id >= 0 and (not stay or id < stay.focus_history_id) then
			stay = o
		end
	end
	target.follow = false
	hl.dispatch(hl.dsp.window.move(target))
	if w.workspace.id == from then
		return
	end
	if stay then
		hl.dispatch(hl.dsp.focus({ window = stay }))
	end
	hl.dispatch(hl.dsp.focus({ window = w }))
end

local function send_to(target)
	return function()
		local w = hl.get_active_window()
		if w then
			send(w, { workspace = target })
		end
	end
end

local function to_monitor(dir)
	return function()
		local w = hl.get_active_window()
		if w and hl.get_monitor(dir) then
			send(w, { monitor = dir })
		end
	end
end

local function focus_monitor(dir)
	return function()
		if hl.get_monitor(dir) then
			hl.dispatch(hl.dsp.focus({ monitor = dir }))
		end
	end
end

section("SHELL")
bind(MOD, "SPACE", hl.dsp.exec_cmd("quickshell ipc call palette toggle"), { desc = "Apps and every menu" })
bind(MOD, "B", hl.dsp.exec_cmd("quickshell ipc call palette open apps"), { desc = "Launcher, or search the web" })
bind(
	nil,
	"XF86Calculator",
	hl.dsp.exec_cmd("quickshell ipc call palette open calc"),
	{ desc = "Calculator", keys = "CALC" }
)
bind(MOD, "V", hl.dsp.exec_cmd("quickshell ipc call palette open clip"), { desc = "Clipboard history" })
bind(MOD, "A", hl.dsp.exec_cmd("quickshell ipc call palette open wall"), { desc = "Wallpaper" })
bind(MOD, "TAB", hl.dsp.exec_cmd("quickshell ipc call palette open windows"), { desc = "Windows" })
bind(MOD, "O", hl.dsp.exec_cmd("quickshell ipc call bare overview"), { desc = "Overview of every workspace" })
bind(MOD, "ESCAPE", hl.dsp.exec_cmd("quickshell ipc call palette open power"), { desc = "Power menu" })
bind(MOD, "M", hl.dsp.exec_cmd("quickshell ipc call palette open music"), { desc = "Music" })
bind(MOD, "S", hl.dsp.exec_cmd("quickshell ipc call palette open share"), { desc = "Shelf, and send with LocalSend" })
bind(MOD, "G", hl.dsp.exec_cmd("quickshell ipc call palette open repos"), { desc = "Open a repository" })
bind(MOD, "N", hl.dsp.exec_cmd("quickshell ipc call palette open notes"), { desc = "Notes" })
bind(MOD, "T", hl.dsp.exec_cmd("quickshell ipc call palette open timer"), { desc = "Timer" })
bind(
	{ MOD, "SHIFT" },
	"apostrophe",
	hl.dsp.exec_cmd("quickshell ipc call bare keys"),
	{ desc = "This cheatsheet", keys = "SUPER+?" }
)
bind({ MOD, "ALT" }, "ESCAPE", hl.dsp.exec_cmd("quickshell ipc call lock lock"), { desc = "Lock the session" })
bind(
	{ MOD, "SHIFT" },
	"W",
	hl.dsp.exec_cmd("quickshell ipc call desktop led"),
	{ desc = "Try the dot shader day line" }
)
bind(
	nil,
	"XF86Launch2",
	hl.dsp.exec_cmd("quickshell ipc call look toggle"),
	{ desc = "Switch between the flat and the solid look", keys = "OMEN" }
)

section("APPS")
bind(MOD, "RETURN", hl.dsp.exec_cmd("kitty"), { desc = "Terminal" })
bind(MOD, "E", hl.dsp.exec_cmd("env YAZI_BAR=1 kitty --class yazi yazi"), { desc = "Files" })
bind(MOD, "D", function()
	if #hl.get_windows({ class = "vesktop" }) == 0 then
		hl.exec_cmd("vesktop")
	end
	hl.dispatch(hl.dsp.workspace.toggle_special("pad"))
	local sp = hl.get_active_special_workspace()
	local discord = hl.get_windows({ class = "vesktop", workspace = "special:pad" })[1]
	if sp and sp.name == "special:pad" and discord then
		hl.dispatch(hl.dsp.focus({ window = discord }))
	end
end, { desc = "Discord pad" })

section("WINDOWS")
bind(MOD, "Q", hl.dsp.window.close(), { desc = "Close the window" })
bind(MOD, "F", function()
	local w = hl.get_active_window()
	if not w then
		return
	end
	if w.floating then
		hl.dispatch(hl.dsp.window.float({ action = "unset" }))
	else
		float_scattered(w)
	end
end, { desc = "Float somewhere near the middle / unfloat" })
bind({ MOD, "SHIFT" }, "F", hl.dsp.window.fullscreen({}), { desc = "Fullscreen" })
bind(MOD, "P", function()
	local w = hl.get_active_window()
	if not w then
		return
	end
	if w.pinned then
		hl.dispatch(hl.dsp.window.pin({ action = "unset" }))
		hl.dispatch(hl.dsp.window.float({ action = "unset" }))
		return
	end
	local m = w.monitor
	local k = m.height / m.scale / 4 / w.size.y
	local x, y = math.max(200, math.floor(w.size.x * k)), math.max(150, math.floor(w.size.y * k))
	local xs, ys = pip_slots(w, x, y)
	hl.dispatch(hl.dsp.window.float({ action = "set" }))
	hl.dispatch(hl.dsp.window.resize({ x = x, y = y, window = w }))
	hl.dispatch(hl.dsp.window.move({ x = math.floor(xs[3]), y = math.floor(ys[3]), relative = false, window = w }))
	hl.dispatch(hl.dsp.window.pin({ action = "set" }))
end, { desc = "Pin small in the corner, on top, everywhere / unpin" })

local directions = {
	{ "Up", "K", focus_vertical("u", hl.dsp.group.prev()), pip_move("u", swap_vertical("u")) },
	{ "Down", "J", focus_vertical("d", hl.dsp.group.next()), pip_move("d", swap_vertical("d")) },
	{ "Left", "H", column_focus("l"), pip_move("l", swap_column("l")) },
	{ "Right", "L", column_focus("r"), pip_move("r", swap_column("r")) },
}

local focus = { desc = "Move focus, then workspace" }
local swap = { desc = "Move column / window, then workspace; a pinned one between corners and edges" }
for key = 1, 2 do
	for _, d in ipairs(directions) do
		bind(MOD, d[key], d[3], focus)
	end
end
for key = 1, 2 do
	for _, d in ipairs(directions) do
		bind({ MOD, "SHIFT" }, d[key], d[4], swap)
	end
end

local stack = { desc = "Stack into the column left / right" }
bind({ MOD, "CTRL" }, "H", hl.dsp.layout("consume_or_expel prev"), stack)
bind({ MOD, "CTRL" }, "L", hl.dsp.layout("consume_or_expel next"), stack)
local wider = { desc = "Widen / narrow the column; in a place, this pane to 75% / back to 50%" }
bind(MOD, "plus", widen("+"), wider)
bind(MOD, "minus", widen("-"), wider)
bind(MOD, "W", column_tabs, { desc = "Tab the column / untab it" })
local wheel = { desc = "Workspace up / down" }
bind(MOD, "mouse_down", hl.dsp.focus({ workspace = "e+1" }), wheel)
bind(MOD, "mouse_up", hl.dsp.focus({ workspace = "e-1" }), wheel)
local columns = { desc = "Previous / next column" }
bind({ MOD, "SHIFT" }, "mouse_down", column_focus("r"), columns)
bind({ MOD, "SHIFT" }, "mouse_up", column_focus("l"), columns)
bind(MOD, "mouse_right", column_focus("r"))
bind(MOD, "mouse_left", column_focus("l"))
bind(MOD, "mouse:272", hl.dsp.window.drag(), { desc = "Move a window" })
bind(MOD, "mouse:273", hl.dsp.window.resize(), { desc = "Resize a window" })
bind(
	{ MOD, "SHIFT" },
	"mouse:273",
	hl.dsp.window.resize({ keep_aspect_ratio = true }),
	{ desc = "Resize, keeping the aspect ratio" }
)
local screen = { desc = "Focus the monitor left / right" }
bind(MOD, "COMMA", focus_monitor("l"), screen)
bind(MOD, "PERIOD", focus_monitor("r"), screen)
local monitor = { desc = "Window to the monitor left / right" }
bind({ MOD, "SHIFT" }, "COMMA", to_monitor("l"), monitor)
bind({ MOD, "SHIFT" }, "PERIOD", to_monitor("r"), monitor)

section("WORKSPACES")
for i = 0, 9 do
	bind(MOD, i, hl.dsp.focus({ workspace = i == 0 and 10 or i }), { desc = "Go to workspace" })
	bind({ MOD, "SHIFT" }, i, send_to(i == 0 and 10 or i), { desc = "Send the window there" })
end

section("CAPTURE")
bind(nil, "PRINT", hl.dsp.exec_cmd("system-manager shot full"), { desc = "Screenshot everything" })
bind("SHIFT", "PRINT", hl.dsp.exec_cmd("system-manager shot select"), { desc = "Select and edit a screenshot" })
bind(MOD, "PRINT", hl.dsp.exec_cmd("system-manager clip 30"), { desc = "Save the last 30 seconds" })

section("SYSTEM")
local brightness = { locked = true, repeating = true, desc = "Screen brightness", keys = "Brightness keys" }
bind(nil, "XF86MonBrightnessUp", hl.dsp.exec_cmd("quickshell ipc call bare brightnessUp"), brightness)
bind(nil, "XF86MonBrightnessDown", hl.dsp.exec_cmd("quickshell ipc call bare brightnessDown"), brightness)
local volume = { locked = true, repeating = true, desc = "Volume up, down, mute", keys = "Volume keys" }
bind(nil, "XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"), volume)
bind(nil, "XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), volume)
bind(
	nil,
	"XF86AudioMute",
	hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
	{ locked = true, desc = "Volume up, down, mute", keys = "Volume keys" }
)
bind(
	nil,
	"XF86AudioMicMute",
	hl.dsp.exec_cmd("quickshell ipc call bare micMute"),
	{ locked = true, desc = "Mute - unmute the microphone", keys = "Mic mute" }
)
bind(
	nil,
	"Num_Lock",
	hl.dsp.exec_cmd("quickshell ipc call bare caps"),
	{ release = true, ignore_mods = true, non_consuming = true, desc = "Caps Lock", keys = "Shift+NumLock" }
)
local media = { locked = true, desc = "Play-pause, next, previous", keys = "Media keys" }
bind(nil, "XF86AudioPlay", hl.dsp.exec_cmd("quickshell ipc call bare playPause"), media)
bind(nil, "XF86AudioNext", hl.dsp.exec_cmd("quickshell ipc call bare next"), media)
bind(nil, "XF86AudioPrev", hl.dsp.exec_cmd("quickshell ipc call bare previous"), media)
bind(
	nil,
	"switch:on:Lid Switch",
	hl.dsp.exec_cmd("systemctl --user is-active --quiet caffeinate && quickshell ipc call lock lock"),
	{ locked = true }
)

local blur = { "kitty", "yazi", "filepicker", "org\\.pwmt\\.zathura", "[Ee]macs", "vesktop" }

optional("extra", bind, MOD, blur)

hl.window_rule({
	match = { fullscreen = true },
	no_dim = true,
	opaque = true,
})

hl.window_rule({
	match = { class = "xdg-desktop-portal-gtk" },
	float = true,
	animation = "popin 70%",
	size = { 800, 500 },
})

hl.window_rule({
	match = { class = "^filepicker$" },
	float = true,
	center = true,
	animation = "popin 70%",
	size = { 1100, 650 },
})

hl.window_rule({
	match = { class = "^(swayimg)$" },
	float = true,
	animation = "popin 70%",
})

hl.window_rule({
	match = { class = "^kitty$" },
	animation = "popin 70%",
})

hl.window_rule({
	match = { class = "^yazi$" },
	animation = "popin 70%",
})

hl.window_rule({
	match = { class = "^(gcr.*|org\\.gnome\\.keyring.*|.*ssh-askpass|polkit-.*)$" },
	float = true,
	pin = true,
	animation = "popin 70%",
})

hl.workspace_rule({ workspace = "special:pad", gaps_in = 24, gaps_out = 48 })

for id, p in ipairs(PLACES) do
	hl.workspace_rule({
		workspace = tostring(id),
		default_name = p.name,
		persistent = true,
		layout = p.panes and "dwindle" or nil,
	})
	hl.window_rule({ match = { class = "^(" .. table.concat(p.apps, "|") .. ")$" }, workspace = tostring(id) })
end

for _, ws in ipairs(hl.get_workspaces()) do
	local p = PLACES[ws.id]
	if p and ws.name ~= p.name then
		hl.dispatch(hl.dsp.workspace.rename({ workspace = ws.id, name = p.name }))
	end
end

hl.window_rule({
	match = { class = "vesktop" },
	workspace = "special:pad silent",
})

hl.window_rule({
	match = { class = "^mpv$" },
	idle_inhibit = "fullscreen",
})

hl.layer_rule({
	match = { namespace = ".*" },
	no_anim = true,
})

local function rgba(hex, scale, alpha)
	local c = {}
	for i = 2, 6, 2 do
		c[#c + 1] = math.floor(tonumber(hex:sub(i, i + 1), 16) * scale)
	end
	return string.format("rgba(%02x%02x%02x%02x)", c[1], c[2], c[3], alpha)
end

hl.config({
	general = {
		["col.active_border"] = rgba(theme.accent, 1, 0x59),
		["col.inactive_border"] = rgba(theme.accent, 1, 0),
	},
	decoration = {
		shadow = {
			range = 24,
			render_power = 3,
			offset = { 0, 6 },
			color = rgba(theme.bgDim, 0.2, 0x80),
			color_inactive = rgba(theme.bgDim, 0.2, 0x4d),
		},
	},
})

if FLAT then
	hl.window_rule({
		match = { class = "negative:^(" .. table.concat(blur, "|") .. ")$" },
		no_blur = true,
	})

	hl.layer_rule({
		match = {
			namespace = "^(quickshell-bare-(bar|palette|share|auth|keys|overview|dock|transfer))$",
		},
		blur = true,
		ignore_alpha = 0.5,
	})
end

local pads = { vesktop = true }

hl.on("window.open", function(w)
	if not w.workspace.special or pads[w.class] or w.floating then
		return
	end

	local act = hl.get_active_window()
	if not act or act.address ~= w.address then
		return
	end

	local target = hl.get_active_workspace()
	if not target or target.special then
		return
	end

	hl.dispatch(hl.dsp.window.move({ workspace = target.id }))
end)

hl.on("window.active", function(w)
	if not (w and w.address) then
		return
	end
	for name, mode in pairs(refullscreen) do
		if has_tag(w, name) then
			tag(w, "-" .. name)
			if w.fullscreen == 0 then
				hl.dispatch(hl.dsp.window.fullscreen({ mode = mode, action = "set", window = w }))
			end
			hl.dispatch(hl.dsp.window.set_prop({ prop = "sync_fullscreen", value = "1", window = w }))
			return
		end
	end
end)

local function tab_in(w)
	local p = paned(w.workspace)
	if not p or w.floating or w.group then
		return
	end
	local panes, n, into = {}, 0, nil
	for _, o in ipairs(hl.get_windows({ workspace = w.workspace.id, floating = false })) do
		if o.address ~= w.address then
			local head = o.group and o.group.members[1].address or o.address
			if not panes[head] then
				panes[head], n = true, n + 1
			end
			local id = o.focus_history_id
			if not into or id >= 0 and (into.focus_history_id < 0 or id < into.focus_history_id) then
				into = o
			end
		end
	end
	if n < p.panes or not into then
		return
	end
	local act = hl.get_active_window()
	if not into.group then
		hl.dispatch(hl.dsp.group.toggle({ window = into }))
	end
	if into.group then
		into.group:add(w)
	end
	if act then
		hl.dispatch(hl.dsp.focus({ window = act }))
	end
end

hl.on("window.open", tab_in)

local function lone_groups()
	for _, o in ipairs(hl.get_windows({})) do
		if o.group and o.group.size == 1 then
			hl.dispatch(hl.dsp.group.toggle({ window = o }))
		end
	end
end

hl.on("window.destroy", function()
	hl.timer(lone_groups, { timeout = 1, type = "oneshot" })
end)

hl.timer(lone_groups, { timeout = 1, type = "oneshot" })

local FLOAT_WS = 5

local function claim(w)
	if w.floating then
		return
	end
	float_scattered(w)
	tag(w, "+floatws")
end

hl.on("window.open", function(w)
	if w.workspace.id == FLOAT_WS then
		claim(w)
	end
end)

hl.on("window.move_to_workspace", function(w, ws)
	if w.class == "vesktop" and ws.name ~= "special:pad" then
		hl.timer(function()
			hl.dispatch(hl.dsp.window.move({ workspace = "special:pad", window = w, follow = false }))
		end, { timeout = 1, type = "oneshot" })
		return
	end
	if paned(ws) then
		hl.timer(function()
			tab_in(w)
		end, { timeout = 1, type = "oneshot" })
	end
	if ws.id == FLOAT_WS then
		hl.timer(function()
			claim(w)
		end, { timeout = 1, type = "oneshot" })
	elseif has_tag(w, "floatws") and not w.pinned then
		tag(w, "-floatws")
		hl.dispatch(hl.dsp.window.float({ action = "unset", window = w }))
	end
end)

hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })

hl.animation({ leaf = "global", enabled = true, speed = 10, bezier = "easeOutQuint" })
hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows", enabled = true, speed = 3.2, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.8, bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.49, bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 1.73, bezier = "easeOutQuint" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.46, bezier = "easeOutQuint" })
hl.animation({ leaf = "fade", enabled = true, speed = 3.03, bezier = "easeOutQuint" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 2.4, bezier = "easeOutQuint", style = "slidevert" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 1.6, bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "zoomFactor", enabled = true, speed = 7, bezier = "easeOutQuint" })

hl.gesture({ fingers = 3, direction = "horizontal", action = "scroll_move" })
hl.gesture({ fingers = 3, direction = "vertical", action = "workspace" })
