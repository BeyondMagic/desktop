-- Automatic indentation style detection for opened file.
return {
	src = 'nmac427/guess-indent.nvim',
	setup = function()
		require('guess-indent').setup({})
	end,
}
