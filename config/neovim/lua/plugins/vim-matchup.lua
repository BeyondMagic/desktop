-- Move faster between context.
return {
	src = 'andymass/vim-matchup',
	deps = { 'nvim-treesitter/nvim-treesitter' },
	setup = function()
		require('match-up').setup({
			treesitter = {
				enabled = true,
			},
		})
	end,
}
