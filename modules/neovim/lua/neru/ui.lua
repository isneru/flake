local M = {}

function M.setup()
	pcall(function()
		require("vim._core.ui2").enable({})
	end)
	pcall(vim.api.nvim_del_augroup_by_name, "nvim.progress")
end

return M
