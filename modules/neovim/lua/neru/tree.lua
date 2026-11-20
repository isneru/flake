local M = {}

local MAX = 50

local function configured()
	local ok, nt = pcall(require, "neo-tree")
	local w = ok and nt.config and nt.config.window and nt.config.window.width
	return type(w) == "number" and w or nil
end

local function tree_state()
	local ok, manager = pcall(require, "neo-tree.sources.manager")
	return ok and manager.get_state("filesystem") or nil
end

local function restore()
	local wins = vim.api.nvim_tabpage_list_wins(0)
	if #wins < 2 then
		return
	end
	local want = configured()
	if not want then
		return
	end
	for _, win in ipairs(wins) do
		if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_config(win).relative == "" then
			local buf = vim.api.nvim_win_get_buf(win)
			if vim.bo[buf].filetype == "neo-tree" and vim.api.nvim_win_get_width(win) >= vim.o.columns - 10 then
				pcall(vim.api.nvim_win_set_width, win, want)
			end
		end
	end
end

local function widest(state)
	local width = 0
	for linenr = 1, vim.api.nvim_buf_line_count(state.bufnr) do
		local ok, node = pcall(state.tree.get_node, state.tree, linenr)
		if ok and node then
			local rendered, line = pcall(state.tree._.prepare_node, node)
			if rendered and line and line.wanted_width then
				width = math.max(width, line.wanted_width)
			end
		end
	end
	return width
end

function M.fit(state)
	if not (state and state.tree and state.winid and vim.api.nvim_win_is_valid(state.winid)) then
		return
	end
	if state.current_position ~= "left" and state.current_position ~= "right" then
		return
	end
	local min = configured()
	if not min then
		return
	end
	local want = min
	if vim.api.nvim_get_current_win() == state.winid then
		local textoff = vim.fn.getwininfo(state.winid)[1].textoff
		want = math.max(min, math.min(MAX, widest(state) + textoff))
	end
	if vim.api.nvim_win_get_width(state.winid) ~= want then
		pcall(vim.api.nvim_win_set_width, state.winid, want)
	end
end

function M.system_open(state)
	local _, err = vim.ui.open(state.tree:get_node():get_id())
	if err then
		vim.notify(err, vim.log.levels.ERROR)
	end
end

function M.setup()
	local group = vim.api.nvim_create_augroup("NeruTree", { clear = true })
	vim.api.nvim_create_autocmd({ "WinNew", "WinClosed", "BufWinEnter" }, {
		group = group,
		callback = vim.schedule_wrap(restore),
	})
	vim.api.nvim_create_autocmd("WinEnter", {
		group = group,
		callback = vim.schedule_wrap(function()
			if vim.api.nvim_win_get_config(0).relative == "" then
				M.fit(tree_state())
			end
		end),
	})
end

return M
