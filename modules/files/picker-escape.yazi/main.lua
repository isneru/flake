--- @sync entry

local function busy(tab)
	return tab.finder ~= nil
		or tab.mode.is_visual
		or tab.current.files.filter ~= nil
		or #tab.selected > 0
		or tab.current.cwd.is_search
end

return {
	entry = function()
		if rt.args.chooser_file and not busy(cx.active) then
			ya.emit("quit", { no_cwd_file = true })
		else
			ya.emit("escape", {})
		end
	end,
}
