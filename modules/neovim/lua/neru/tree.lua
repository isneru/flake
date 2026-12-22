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

local function quit_with_editor()
	local tree = vim.api.nvim_get_current_win()
	if vim.bo.filetype ~= "neo-tree" or vim.api.nvim_win_get_config(tree).relative ~= "" then
		return
	end
	local others = {}
	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		if win ~= tree and vim.api.nvim_win_get_config(win).relative == "" then
			table.insert(others, win)
		end
	end
	if #others ~= 1 or vim.bo[vim.api.nvim_win_get_buf(others[1])].filetype == "neo-tree" then
		return
	end
	for _, info in ipairs(vim.fn.getbufinfo({ buflisted = 1 })) do
		if info.changed == 1 then
			return
		end
	end
	pcall(vim.api.nvim_win_close, others[1], false)
end

local refactor_until = 0

local function arm_refactor()
	refactor_until = vim.uv.now() + 5000
end

local function edited_uris(edit)
	local seen, uris = {}, {}
	local function add(uri)
		if not seen[uri] then
			seen[uri] = true
			table.insert(uris, uri)
		end
	end
	for uri in pairs(edit.changes or {}) do
		add(uri)
	end
	for _, change in ipairs(edit.documentChanges or {}) do
		if change.textDocument then
			add(change.textDocument.uri)
		end
	end
	return uris
end

local function save_refactor(edit)
	local uris = edited_uris(edit)
	if #uris < 2 then
		return
	end
	for _, uri in ipairs(uris) do
		local buf = vim.uri_to_bufnr(uri)
		if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].modified then
			vim.api.nvim_buf_call(buf, function()
				vim.cmd("silent update")
			end)
		end
	end
end

local function save_after_rename()
	local ok, events = pcall(require, "neo-tree.events")
	if ok then
		for _, event in ipairs({ events.FILE_RENAMED, events.FILE_MOVED }) do
			events.subscribe({ id = "neru_refactor_" .. event, event = event, handler = arm_refactor })
		end
	end
	local ask = vim.lsp.handlers["window/showMessageRequest"]
	vim.lsp.handlers["window/showMessageRequest"] = function(err, params, ctx)
		local choice = ask(err, params, ctx)
		if params and type(params.message) == "string" and params.message:find("^Update imports for") then
			local title = type(choice) == "table" and choice.title
			if title == "Yes" or title == "Always" then
				arm_refactor()
			else
				refactor_until = 0
			end
		end
		return choice
	end
	local apply = vim.lsp.handlers["workspace/applyEdit"]
	vim.lsp.handlers["workspace/applyEdit"] = function(err, params, ctx)
		local live = vim.uv.now() < refactor_until
		local result = apply(err, params, ctx)
		if live and result and result.applied and params and params.edit then
			save_refactor(params.edit)
		end
		return result
	end
end

function M.setup()
	require("lsp-file-operations").setup()
	save_after_rename()
	local group = vim.api.nvim_create_augroup("NeruTree", { clear = true })
	vim.api.nvim_create_autocmd("QuitPre", {
		group = group,
		callback = quit_with_editor,
	})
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
