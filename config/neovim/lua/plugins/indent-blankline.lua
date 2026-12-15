-- Indent lines without conceal!!!
return {
	src = 'lukas-reineke/indent-blankline.nvim',
	setup = function()
		vim.opt.listchars:append('space:⋅')

		local highlight = {
			'IndentBlankLine',
			'Whitespace',
		}

		require('ibl').setup({
			exclude = {
				filetypes = { 'alpha' },
				buftypes = { 'terminal' },
			},
			indent = {
				highlight = highlight,
				char = '',
				tab_char = '╎',
			},
			whitespace = {
				highlight = highlight,
				remove_blankline_trail = true,
			},
			-- scope = { enabled = false },
		})
	end,
}
