return {
	src = 'folke/snacks.nvim',
	defer = false,
	priority = 1000,
	setup = function()
		require('snacks').setup({
			dashboard = { enabled = false },
			image = { enabled = false },
			bigfile = { enabled = true },
			explorer = { enabled = true },
			indent = { enabled = true },
			input = { enabled = true },
			picker = { enabled = true },
			notifier = { enabled = true },
			quickfile = { enabled = true },
			scope = { enabled = true },
			scroll = { enabled = true },
			statuscolumn = { enabled = true },
			words = { enabled = true },
		})
	end,
}
