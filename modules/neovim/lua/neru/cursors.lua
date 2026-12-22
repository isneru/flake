local M = {}

local api = vim.api
local ns = api.nvim_create_namespace("nvim.multicursor")

local function active()
	return #api.nvim_buf_get_extmarks(0, ns, 0, -1, { limit = 1 }) > 0
end

local function add(row, col)
	api.nvim_buf_set_extmark(0, ns, row - 1, col, {})
end

local function marked(row, col)
	return #api.nvim_buf_get_extmarks(0, ns, { row - 1, col }, { row - 1, col }, {}) > 0
end

local function follow()
	vim.cmd("normal! 1q=")
end

local function target()
	if vim.fn.mode() == "n" then
		local word = vim.fn.expand("<cword>")
		if word == "" then
			return
		end
		vim.fn.search("\\k", "cW", vim.fn.line("."))
		vim.fn.search("\\<", "bcW", vim.fn.line("."))
		return "\\V\\C\\<" .. vim.fn.escape(word, "\\") .. "\\>"
	end
	local from, to = vim.fn.getpos("v"), vim.fn.getpos(".")
	local text = vim.fn.getregion(from, to, { type = "v" })
	if #text ~= 1 then
		return
	end
	local start = (from[2] < to[2] or from[3] < to[3]) and from or to
	vim.cmd("normal! \27")
	api.nvim_win_set_cursor(0, { start[2], start[3] - 1 })
	return "\\V\\C" .. vim.fn.escape(text[1], "\\"), vim.fn.strchars(text[1])
end

local function reselect(chars)
	if chars then
		api.nvim_feedkeys("v" .. (chars > 1 and (chars - 1) .. "l" or ""), "n", false)
	end
end

local function next_match(keep)
	return function()
		if vim.v.cascading then
			return
		end
		local pattern, chars = target()
		if not pattern then
			return
		end
		local here = api.nvim_win_get_cursor(0)
		local there
		repeat
			vim.fn.search(pattern, "w")
			there = api.nvim_win_get_cursor(0)
		until vim.deep_equal(there, here) or not marked(there[1], there[2])
		if keep and not vim.deep_equal(there, here) then
			add(here[1], here[2])
			follow()
		end
		reselect(chars)
	end
end

local function every_match()
	if vim.v.cascading then
		return
	end
	local pattern, chars = target()
	if not pattern then
		return
	end
	local here = api.nvim_win_get_cursor(0)
	for _, m in ipairs(vim.fn.matchbufline("%", pattern, 1, "$")) do
		if m.lnum ~= here[1] or m.byteidx ~= here[2] then
			add(m.lnum, m.byteidx)
		end
	end
	follow()
	reselect(chars)
end

local function line(key)
	return function()
		if vim.v.cascading then
			return
		end
		local here = api.nvim_win_get_cursor(0)
		vim.cmd("normal! " .. key)
		if api.nvim_win_get_cursor(0)[1] ~= here[1] then
			add(here[1], here[2])
			follow()
		end
	end
end

local function drop()
	local last
	for _, m in ipairs(api.nvim_buf_get_extmarks(0, ns, 0, -1, {})) do
		last = (not last or m[1] > last[1]) and m or last
	end
	api.nvim_buf_del_extmark(0, ns, last[1])
	api.nvim_win_set_cursor(0, { last[2] + 1, last[3] })
end

local function every_line(key)
	return function()
		if vim.v.cascading then
			return
		end
		local mode, from, to = vim.fn.mode(), vim.fn.getpos("v"), vim.fn.getpos(".")
		local block = mode == "\22"
		if not block and from[2] == to[2] and mode == "v" then
			return api.nvim_feedkeys(key, "n", false)
		end
		local first, last = math.min(from[2], to[2]), math.max(from[2], to[2])
		local left, right = math.min(from[3], to[3]) - 1, math.max(from[3], to[3]) - 1
		vim.cmd("normal! \27")
		for row = first, last do
			local len = #vim.fn.getline(row)
			local col = block and math.max(0, math.min(key == "I" and left or right, len - 1)) or 0
			if row == last then
				api.nvim_win_set_cursor(0, { row, col })
			else
				add(row, col)
			end
		end
		follow()
		api.nvim_feedkeys(block and key:lower() or key, "n", false)
	end
end

local pressed

local function clicked()
	local pos = vim.fn.getmousepos()
	if pos.winid == api.nvim_get_current_win() and pos.line > 0 then
		return pos
	end
end

local function column(row, col)
	return math.max(0, math.min(col, #vim.fn.getline(row)) - 1)
end

local function press()
	pressed = clicked()
	if not pressed then
		return
	end
	local row, col = pressed.line, column(pressed.line, pressed.column)
	local marks = api.nvim_buf_get_extmarks(0, ns, { row - 1, col }, { row - 1, col }, {})
	if marks[1] then
		api.nvim_buf_del_extmark(0, ns, marks[1][1])
	else
		add(row, col)
		follow()
	end
end

local function drag()
	local pos = clicked()
	if not (pressed and pos) then
		return
	end
	for row = math.min(pressed.line, pos.line), math.max(pressed.line, pos.line) do
		local col = column(row, pressed.column)
		if not marked(row, col) then
			add(row, col)
		end
	end
	follow()
end

local function while_active(lhs, modes, rhs, otherwise, desc)
	vim.keymap.set(modes, lhs, function()
		if vim.v.cascading then
			return
		end
		if active() then
			return rhs()
		end
		api.nvim_feedkeys((vim.v.count > 0 and vim.v.count or "") .. vim.keycode(otherwise), "n", false)
	end, { desc = desc })
end

function M.setup()
	local set = vim.keymap.set

	set({ "n", "x" }, "<leader>a", every_match, { desc = "Cursor on every match" })
	set({ "n", "x" }, "<C-n>", next_match(true), { desc = "Cursor on next match" })
	set("n", "<C-A-j>", line("j"), { desc = "Cursor below" })
	set("n", "<C-A-k>", line("k"), { desc = "Cursor above" })
	set("x", "I", every_line("I"), { desc = "Insert on every line" })
	set("x", "A", every_line("A"), { desc = "Append on every line" })
	set("n", "<A-LeftMouse>", press, { desc = "Toggle cursor" })
	set("n", "<A-LeftDrag>", drag)
	set("n", "<A-LeftRelease>", "<Nop>")

	while_active("<C-x>", { "n", "x" }, next_match(false), "<C-x>", "Skip match")
	while_active("<C-p>", { "n", "x" }, drop, "<C-p>", "Remove cursor")
	while_active("<Esc>", "n", function()
		api.nvim_buf_clear_namespace(0, ns, 0, -1)
	end, "<Cmd>nohlsearch<CR>", "Back to one cursor")
end

return M
