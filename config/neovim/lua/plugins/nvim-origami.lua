return {
	src = 'chrisgrieser/nvim-origami',
	init = function()
		-- recommended: disable vim's auto-folding
		vim.opt.foldlevel = 99
		vim.opt.foldlevelstart = 99
	end,
	setup = function()
		require('origami').setup({
			foldKeymaps = {
				setup = false,
			},
		})
	end,
}
