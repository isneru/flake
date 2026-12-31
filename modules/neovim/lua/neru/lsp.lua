local M = {}

local NIXD_KEEPS = { completionProvider = true, hoverProvider = true, textDocumentSync = true }

function M.setup()
	vim.api.nvim_create_autocmd("LspAttach", {
		group = vim.api.nvim_create_augroup("NeruLsp", { clear = true }),
		callback = function(args)
			local client = vim.lsp.get_client_by_id(args.data.client_id)
			if client then
				client.server_capabilities.semanticTokensProvider = nil
			end
			if client and client.name == "nib" then
				client.server_capabilities.completionProvider = nil
			end
			if client and client.name == "nixd" then
				for capability in pairs(client.server_capabilities) do
					if not NIXD_KEEPS[capability] then
						client.server_capabilities[capability] = nil
					end
				end
				client.handlers["textDocument/publishDiagnostics"] = function() end
			end
		end,
	})
end

return M
