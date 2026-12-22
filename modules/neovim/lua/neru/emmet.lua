local M = {}

local jsx = { typescriptreact = true, javascriptreact = true }
local markup = { jsx_element = true, jsx_fragment = true, jsx_text = true }
local wrappers = { return_statement = true, arrow_function = true }

local function in_markup(bufnr, row, col)
	local parser = vim.treesitter.get_parser(bufnr, nil, { error = false })
	if not parser then
		return false
	end
	parser:parse({ row, row + 1 })
	local node = vim.treesitter.get_node({ bufnr = bufnr, pos = { row, math.max(col - 1, 0) } })
	while node do
		local kind = node:type()
		if markup[kind] then
			return true
		end
		if kind == "jsx_expression" or kind == "statement_block" then
			return false
		end
		if kind == "parenthesized_expression" then
			local parent = node:parent()
			return parent ~= nil and wrappers[parent:type()] == true
		end
		node = node:parent()
	end
	return false
end

function M.transform(ctx, items)
	if not jsx[vim.bo[ctx.bufnr].filetype] then
		return items
	end
	if in_markup(ctx.bufnr, ctx.cursor[1] - 1, ctx.cursor[2]) then
		return items
	end
	return vim.tbl_filter(function(item)
		return item.client_name ~= "emmet_language_server"
	end, items)
end

return M
