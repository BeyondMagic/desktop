return {
	src = 'nvim-mini/mini.icons',
	defer = false,
	priority = 900,
	setup = function()
		require('mini.icons').setup()
	end,
}
