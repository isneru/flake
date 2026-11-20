local bar = os.getenv("YAZI_BAR") == "1"
local out = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/yazi-bar-" .. (os.getenv("KITTY_PID") or "0") .. ".json"
local last

local function publish(payload)
	local text = ya.json_encode(payload)
	if text == last then
		return
	end
	last = text
	local f = io.open(out, "w")
	if f then
		f:write(text, "\n")
		f:close()
	end
end

local layout = Root.layout
function Root:layout()
	layout(self)
	if bar then
		self._chunks[3] = ui.Rect({
			x = self._chunks[3].x,
			y = self._chunks[3].y,
			w = self._chunks[3].w,
			h = self._chunks[3].h + self._chunks[4].h,
		})
		self._chunks[4] = ui.Rect({ x = 0, y = 0, w = 0, h = 0 })
	end
end

local redraw = Status.redraw
function Status:redraw()
	if not bar then
		return redraw(self)
	end
	local current = self._current
	local h = current.hovered
	local summary = cx.tasks.summary
	publish({
		id = os.getenv("YAZI_ID"),
		mode = tostring(self._tab.mode),
		size = h and ya.readable_size(h.cha.len or 0) or "",
		name = h and ui.printable(h.name) or "",
		perm = h and h.cha:perm() or "",
		cursor = current.cursor,
		files = #current.files,
		tasks = summary.total - summary.success,
		failed = summary.failed,
		percent = summary.percent and math.floor(summary.percent) or nil,
	})
	return {}
end

local function drag_icon(paths)
	local args = { "system-manager", "drag-icon", tostring(#paths) }
	for i = 1, math.min(3, #paths) do
		args[#args + 1] = ya.quote(paths[i])
	end
	local p = io.popen(table.concat(args, " ") .. " 2>/dev/null")
	if not p then
		return
	end
	local png = p:read("a")
	p:close()
	if #png < 24 or png:sub(2, 4) ~= "PNG" then
		return
	end
	local w, h = string.unpack(">I4I4", png, 17)
	return png, w, h
end

local function offer()
	local paths = {}
	for _, f in pairs(cx.active.selected) do
		paths[#paths + 1] = tostring(f.path)
	end
	if #paths == 0 and cx.active.current.hovered then
		paths[1] = tostring(cx.active.current.hovered.path)
	end
	if #paths == 0 then
		return false
	end
	local uris = {}
	for i, path in ipairs(paths) do
		uris[i] = "file://" .. ya.percent_encode(path)
	end
	rt.tty:queue("AgreeDrag", { type = "either", mimes = { "text/uri-list" } })
	rt.tty:queue("PresentDrag", { idx = 0, data = table.concat(uris, "\r\n") })
	local png, w, h = drag_icon(paths)
	if png then
		rt.tty:queue("PresentDragIcon", { format = 100, opacity = 0, width = w, height = h, data = png })
	else
		local name = paths[1]:match("([^/]+)/*$") or paths[1]
		local label = #paths > 1 and string.format("%s +%d", name, #paths - 1) or name
		rt.tty:queue("PresentDragIcon", { format = 0, opacity = 0, width = 1, height = 1, data = label })
	end
	rt.tty:queue("StartDrag", {})
	rt.tty:flush()
	return true
end

function Dnd.drag(event)
	if event.type == "offer" then
		Dnd._dragging = offer()
	elseif event.type == "end" or event.type == "error" then
		Dnd._dragging = false
	end
end
