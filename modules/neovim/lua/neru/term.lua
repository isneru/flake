local M = {}

local term

local function alive()
	return term and vim.api.nvim_buf_is_valid(term)
end

local function back()
	local win = vim.api.nvim_get_current_win()
	local prev = vim.w[win].term_prev
	if not (prev and prev ~= term and vim.api.nvim_buf_is_valid(prev) and vim.bo[prev].buflisted) then
		prev = nil
		for _, buf in ipairs(vim.api.nvim_list_bufs()) do
			if buf ~= term and vim.bo[buf].buflisted then
				prev = buf
				break
			end
		end
	end
	vim.api.nvim_win_set_buf(win, prev or vim.api.nvim_create_buf(true, false))
end

local function editor(win)
	local buf = vim.api.nvim_win_get_buf(win)
	return vim.api.nvim_win_get_config(win).relative == ""
		and (buf == term or vim.bo[buf].buftype == "" or vim.b[buf].scratch == true)
end

local function window()
	local cur = vim.api.nvim_get_current_win()
	if editor(cur) then
		return cur
	end
	local prev = vim.fn.win_getid(vim.fn.winnr("#"))
	if prev ~= 0 and editor(prev) then
		return prev
	end
	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		if editor(win) then
			return win
		end
	end
	vim.cmd("botright vnew")
	return vim.api.nvim_get_current_win()
end

function M.toggle()
	vim.api.nvim_set_current_win(window())
	if alive() and vim.api.nvim_get_current_buf() == term then
		vim.cmd.stopinsert()
		back()
		return
	end
	vim.w.term_prev = vim.api.nvim_get_current_buf()
	if alive() then
		vim.api.nvim_win_set_buf(0, term)
	else
		term = vim.api.nvim_create_buf(true, false)
		vim.b[term].term = true
		vim.api.nvim_win_set_buf(0, term)
		vim.fn.jobstart(vim.o.shell, { term = true })
		vim.bo[term].bufhidden = "hide"
		local buf = term
		vim.api.nvim_create_autocmd("QuitPre", {
			buffer = buf,
			callback = function()
				vim.schedule(function()
					if vim.api.nvim_buf_is_valid(buf) and #vim.fn.win_findbuf(buf) == 0 then
						vim.api.nvim_buf_delete(buf, { force = true })
					end
				end)
			end,
		})
	end
	vim.cmd.startinsert()
end

function M.setup()
	vim.keymap.set({ "n", "t" }, "<C-\\>", M.toggle, { desc = "Toggle terminal" })
	if vim.env.KITTY_WINDOW_ID then
		vim.env.CLAUDE_CODE_FORCE_TERMINAL_IMAGES = "1"
		vim.api.nvim_create_autocmd("TermRequest", {
			callback = function(ev)
				if ev.data.sequence:sub(1, 3) == "\27_G" then
					vim.api.nvim_ui_send(ev.data.sequence .. ev.data.terminator)
				end
			end,
		})
	end
end

return M
