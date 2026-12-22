local l = require("lucide")

local M = {}

local kinds = {
	{ "note", l["pencil"] },
	{ "abstract", l["clipboard-list"] },
	{ "summary", l["clipboard-list"] },
	{ "tldr", l["clipboard-list"] },
	{ "info", l["info"] },
	{ "todo", l["circle-check"] },
	{ "tip", l["flame"] },
	{ "hint", l["flame"] },
	{ "important", l["flame"] },
	{ "success", l["check"] },
	{ "check", l["check"] },
	{ "done", l["check"] },
	{ "question", l["circle-question-mark"] },
	{ "help", l["circle-question-mark"] },
	{ "faq", l["circle-question-mark"] },
	{ "warning", l["triangle-alert"] },
	{ "caution", l["triangle-alert"] },
	{ "attention", l["triangle-alert"] },
	{ "failure", l["x"] },
	{ "fail", l["x"] },
	{ "missing", l["x"] },
	{ "danger", l["zap"] },
	{ "error", l["zap"] },
	{ "bug", l["bug"] },
	{ "example", l["list"] },
	{ "quote", l["quote"] },
	{ "cite", l["quote"] },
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
