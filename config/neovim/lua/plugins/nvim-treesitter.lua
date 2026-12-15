-- Treesitter (main branch; `:TSUpdate` runs automatically via PackChanged hook).
-- Installed parsers reference:
--   c, lua, markdown, markdown_inline, vim, nu, css, html,
--   javascript, latex, scss, tsx, typst, yaml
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
			require('nvim-treesitter').setup({})
		end,
	},
	{
		src = 'nvim-treesitter/nvim-treesitter-textobjects',
		version = 'main',
		defer = false,
		priority = 690,
	},
}
