-- Color highlighter (`nvim-colorizer.lua`) and interactive picker (`oklch-color-picker.nvim`).
return {
	{
		dir = "/home/terra/projects/contributing/nvim-colorizer.lua",
		name = "nvim-colorizer.lua",
		event = { "BufReadPre", "BufNewFile" },
		cmd = {
			"ColorizerToggle",
			"ColorizerAttachToBuffer",
			"ColorizerDetachFromBuffer",
			"ColorizerReloadAllBuffers",
		},
		opts = {
			filetypes = {
				"*",
				css = { names = true },
				scss = { names = true },
				html = { names = true },
				svg = { names = true },
			},
			options = {
				parsers = {
					css = true,
					names = { enable = false },
					color_mix = { enable = true },
				},
				display = {
					mode = "virtualtext",
					virtualtext = {
						char = "■",
						position = "before",
						hl_mode = "foreground",
					},
				},
			},
		},
		config = function(_, opts)
			require("colorizer").setup(opts)

			local function is_swatch_click()
				local m = vim.fn.getmousepos()
				local ns = vim.api.nvim_get_namespaces().colorizer
				if not ns or m.winid <= 0 or m.line < 1 or m.column < 1 then
					return false
				end
				local buf = vim.api.nvim_win_get_buf(m.winid)
				if not vim.bo[buf].modifiable then
					return false
				end
				local row0, col0 = m.line - 1, m.column - 1
				local marks = vim.api.nvim_buf_get_extmarks(buf, ns, { row0, col0 }, { row0, col0 }, { details = true })
				for _, mark in ipairs(marks) do
					local details = mark[4]
					if details and details.virt_text_pos == "inline" and details.virt_text then
						local sp = vim.fn.screenpos(m.winid, m.line, m.column)
						if sp.row == m.screenrow and sp.curscol > 0 and m.screencol >= sp.col and m.screencol < sp.curscol then
							return true
						end
					end
				end
				return false
			end

			vim.keymap.set("n", "<LeftMouse>", function()
				if is_swatch_click() then
					return "<LeftMouse><Cmd>lua require('oklch-color-picker').pick_under_cursor()<CR>"
				end
				return "<LeftMouse>"
			end, { expr = true, desc = "Open color picker when clicking colorizer swatch" })
		end,
	},
	{
		"eero-lehtinen/oklch-color-picker.nvim",
		event = "VeryLazy",
		version = "*",
		keys = {
			{
				"<leader>v",
				function()
					require("oklch-color-picker").pick_under_cursor()
				end,
				desc = "Color pick under cursor",
			},
		},
		opts = {
			highlight = {
				enabled = false,
			},
		},
	},
}
