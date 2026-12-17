return {
	src = 'MeanderingProgrammer/render-markdown.nvim',
	deps = {
		'nvim-treesitter/nvim-treesitter',
		'nvim-mini/mini.icons',
	},
	setup = function()
		---@module 'render-markdown'
		---@type render.md.UserConfig
		require('render-markdown').setup({
			preset = 'none',
			render_modes = true,
			anti_conceal = {
				enabled = true,
			},
			file_types = { 'markdown' },
			completions = {
				blink = { enabled = true },
			},
			latex = {
				enabled = true,
			},
			overrides = {
				preview = {
					render_modes = true,
					anti_conceal = { enabled = false },
				},
			},
		})

		vim.keymap.set('n', '<leader>mt', '<cmd>RenderMarkdown toggle<cr>', { desc = 'Markdown: Toggle render' })
		vim.keymap.set('n', '<leader>mb', '<cmd>RenderMarkdown buf_toggle<cr>', { desc = 'Markdown: Toggle buffer render' })
		vim.keymap.set('n', '<leader>mp', '<cmd>RenderMarkdown preview<cr>', { desc = 'Markdown: Toggle preview split' })
	end,
}
