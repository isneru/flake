local l = require("lucide")

local M = {}

M.kinds = {
	Text = l["case-sensitive"],
	Method = l["box"],
	Function = l["square-function"],
	Constructor = l["hammer"],
	Field = l["rectangle-ellipsis"],
	Variable = l["variable"],
	Property = l["wrench"],
	Class = l["shapes"],
	Interface = l["plug"],
	Struct = l["boxes"],
	Module = l["package"],
	Unit = l["ruler"],
	Value = l["binary"],
	Enum = l["list"],
	EnumMember = l["list-ordered"],
	Keyword = l["key"],
	Constant = l["pi"],
	Snippet = l["scissors"],
	Color = l["palette"],
	File = l["file"],
	Reference = l["link"],
	Folder = l["folder"],
	Event = l["zap"],
	Operator = l["sigma"],
	TypeParameter = l["type"],
}

M.diagnostics = {
	error = l["circle-x"],
	warn = l["triangle-alert"],
	info = l["info"],
	hint = l["lightbulb"],
}

M.tree = {
	folder_closed = l["chevron-right"],
	folder_open = l["chevron-down"],
	folder_empty = l["chevron-right"],
	folder_empty_open = l["chevron-down"],
	default = l["dot"],
}

M.search = l["search"]

M.keys = {
	Up = l["arrow-up"] .. " ",
	Down = l["arrow-down"] .. " ",
	Left = l["arrow-left"] .. " ",
	Right = l["arrow-right"] .. " ",
	C = l["chevron-up"] .. " ",
	M = l["option"] .. " ",
	D = l["command"] .. " ",
	S = l["arrow-big-up"] .. " ",
	CR = l["corner-down-left"] .. " ",
	Esc = l["x"] .. " ",
	ScrollWheelDown = l["mouse"] .. " ",
	ScrollWheelUp = l["mouse"] .. " ",
	NL = l["corner-down-left"] .. " ",
	BS = l["delete"] .. " ",
	Space = l["space"] .. " ",
	Tab = l["arrow-right-to-line"] .. " ",
}

return M
