local M = {}

local kinds = {
	{ "note", "󰏫" },
	{ "abstract", "󰨸" },
	{ "summary", "󰨸" },
	{ "tldr", "󰨸" },
	{ "info", "󰋽" },
	{ "todo", "󰗡" },
	{ "tip", "󰈸" },
	{ "hint", "󰈸" },
	{ "important", "󰈸" },
	{ "success", "󰄬" },
	{ "check", "󰄬" },
	{ "done", "󰄬" },
	{ "question", "󰘥" },
	{ "help", "󰘥" },
	{ "faq", "󰘥" },
	{ "warning", "󰀪" },
	{ "caution", "󰀪" },
	{ "attention", "󰀪" },
	{ "failure", "󰅖" },
	{ "fail", "󰅖" },
	{ "missing", "󰅖" },
	{ "danger", "󱐋" },
	{ "error", "󱐋" },
	{ "bug", "󰨰" },
	{ "example", "󰉹" },
	{ "quote", "󰉾" },
	{ "cite", "󰉾" },
}

function M.new()
	return setmetatable({}, { __index = M })
end

function M:get_trigger_characters()
	return { "!" }
end

function M:get_completions(ctx, callback)
	local row, col = ctx.cursor[1] - 1, ctx.cursor[2]
	local before = ctx.line:sub(1, col)
	local start = before:match("^[%s>]*>%s*()%[![%w-]*$")
	if not start then
		callback({ items = {}, is_incomplete_backward = false, is_incomplete_forward = false })
		return
	end
	local stop = ctx.line:sub(col + 1, col + 1) == "]" and col + 1 or col
	local items = {}
	for n, kind in ipairs(kinds) do
		table.insert(items, {
			label = kind[1],
			sortText = string.format("%02d", n),
			kind_icon = kind[2],
			kind = vim.lsp.protocol.CompletionItemKind.EnumMember,
			textEdit = {
				newText = "[!" .. kind[1] .. "] ",
				range = {
					start = { line = row, character = start - 1 },
					["end"] = { line = row, character = stop },
				},
			},
		})
	end
	callback({ items = items, is_incomplete_backward = false, is_incomplete_forward = false })
end

return M
