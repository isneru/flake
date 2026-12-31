local M = {}

local function source(buf)
	local path = vim.api.nvim_buf_get_name(buf)
	if path ~= "" and not vim.bo[buf].modified then
		return path
	end
	local dir = vim.fn.tempname()
	vim.fn.mkdir(dir, "p")
	local copy = dir .. "/" .. (path ~= "" and vim.fs.basename(path) or "scratch.md")
	vim.fn.writefile(vim.api.nvim_buf_get_lines(buf, 0, -1, false), copy)
	return copy
end

local function kitty(args, after)
	vim.system(vim.list_extend({ "kitty", "@" }, args), {}, function(done)
		if done.code ~= 0 then
			vim.schedule(function()
				vim.notify(vim.trim(done.stderr), vim.log.levels.ERROR)
			end)
		elseif after then
			after()
		end
	end)
end

local function open(vsplit)
	return function()
		if not vim.env.KITTY_LISTEN_ON then
			vim.notify("md-read needs kitty remote control", vim.log.levels.WARN)
			return
		end
		local path = vim.api.nvim_buf_get_name(0)
		if not vsplit then
			kitty({ "launch", "--type=overlay", "md-read", source(0) })
			return
		end
		path = path ~= "" and path or source(0)
		kitty({ "goto-layout", "splits" }, function()
			kitty({ "launch", "--location=vsplit", "md-read", path })
		end)
	end
end

local diagrams = { "mmd", "mermaid", "puml", "plantuml", "pu", "uml", "iuml", "wsd", "typ", "sketch" }

local images = {
	"apng",
	"avif",
	"bmp",
	"cur",
	"dds",
	"exr",
	"ff",
	"gif",
	"hdr",
	"heic",
	"heif",
	"ico",
	"j2k",
	"jfif",
	"jp2",
	"jpe",
	"jpeg",
	"jpg",
	"jxl",
	"pam",
	"pbm",
	"pcx",
	"pfm",
	"pgm",
	"png",
	"pnm",
	"ppm",
	"psd",
	"qoi",
	"ras",
	"sgi",
	"svg",
	"svgz",
	"tga",
	"tif",
	"tiff",
	"wbmp",
	"webp",
	"xbm",
	"xcf",
	"xpm",
}

local function patterns(exts)
	return vim.tbl_map(function(ext)
		return "*." .. ext
	end, exts)
end

local function bind(buf)
	vim.keymap.set("n", "<leader>mo", open(false), { buffer = buf, desc = "Reading mode (overlay)" })
	vim.keymap.set("n", "<leader>mv", open(true), { buffer = buf, desc = "Reading mode (vsplit)" })
end

function M.setup()
	local group = vim.api.nvim_create_augroup("NeruRead", { clear = true })
	vim.api.nvim_create_autocmd("FileType", {
		group = group,
		pattern = "markdown",
		callback = function(ev)
			bind(ev.buf)
		end,
	})
	vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, {
		group = group,
		pattern = patterns(diagrams),
		callback = function(ev)
			bind(ev.buf)
		end,
	})
	vim.api.nvim_create_autocmd("BufReadPost", {
		group = group,
		pattern = patterns(images),
		callback = function(ev)
			bind(ev.buf)
			if vim.env.KITTY_LISTEN_ON and #vim.api.nvim_list_uis() > 0 then
				kitty({ "launch", "--type=overlay", "md-read", ev.match })
			end
		end,
	})
	vim.api.nvim_create_autocmd("BufReadCmd", {
		group = group,
		pattern = "*.pdf",
		callback = function(ev)
			if #vim.api.nvim_list_uis() > 0 then
				vim.system({ "zathura", ev.match }, { detach = true, stdout = false, stderr = false })
			end
			vim.schedule(function()
				if not vim.api.nvim_buf_is_valid(ev.buf) then
					return
				end
				for _, win in ipairs(vim.fn.win_findbuf(ev.buf)) do
					vim.api.nvim_win_call(win, function()
						local alt = vim.fn.bufnr("#")
						if alt > 0 and alt ~= ev.buf and vim.fn.buflisted(alt) == 1 then
							vim.cmd.buffer(alt)
						else
							vim.cmd.enew()
						end
					end)
				end
				vim.api.nvim_buf_delete(ev.buf, { force = true })
			end)
		end,
	})
end

return M
