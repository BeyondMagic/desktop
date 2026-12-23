-- Treesitter (main branch; `:TSUpdate` runs automatically via PackChanged hook).
local ensure_installed = {
	'c',
	'lua',
	'markdown',
	'markdown_inline',
	'vim',
	'nu',
	'css',
	'html',
	'javascript',
	'latex',
	'scss',
	'tsx',
	'typst',
	'yaml',
}

return {
	{
		src = 'nvim-treesitter/nvim-treesitter',
		version = 'main',
		defer = false,
		priority = 700,
		hook = function(ev)
			if ev.data.kind == 'install' or ev.data.kind == 'update' then
				if not ev.data.active then
					vim.cmd.packadd('nvim-treesitter')
				end
				vim.cmd('TSUpdate')
			end
		end,
		setup = function()
			local ts = require('nvim-treesitter')
			ts.setup({})

			-- Install any missing parsers from `ensure_installed` after startup.
			vim.schedule(function()
				local installed = {}
				for _, lang in ipairs(ts.get_installed()) do
					installed[lang] = true
				end
				local missing = vim.tbl_filter(function(lang)
					return not installed[lang]
				end, ensure_installed)
				if #missing > 0 then
					ts.install(missing)
				end
			end)

			-- Enable Treesitter highlighting (and indentation when indents.scm exists)
			-- for every buffer whose filetype has an installed parser.
			vim.api.nvim_create_autocmd('FileType', {
				group = vim.api.nvim_create_augroup('user_treesitter_attach', { clear = true }),
				callback = function(ev)
					local buf = ev.buf
					if vim.bo[buf].buftype ~= ''
						or vim.b[buf].is_large_file
						or vim.b[buf].__long_line_highlight_disabled
					then
						return
					end

					local lang = vim.treesitter.language.get_lang(ev.match) or ev.match
					if pcall(vim.treesitter.start, buf, lang) then
						if vim.treesitter.query.get(lang, 'indents') ~= nil then
							vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
						end
					end
				end,
			})
		end,
	},
	{
		src = 'nvim-treesitter/nvim-treesitter-textobjects',
		version = 'main',
		defer = false,
		priority = 690,
	},
}
