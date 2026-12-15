-- Zero-config utility plugins (deferred via vim.schedule by default).
return {
	{ src = 'esmuellert/codediff.nvim', deps = { 'MunifTanjim/nui.nvim' } },
	{ src = 'ggandor/lightspeed.nvim', deps = { 'tpope/vim-repeat' } },
	{ src = 'onsails/lspkind-nvim' },
	{ src = 'hrsh7th/vim-vsnip' },
	{ src = 'famiu/bufdelete.nvim' },
	{ src = 'godlygeek/tabular' },
	{ src = 'senderle/restoreview' },
	{ src = 'yegappan/mru' },
	{ src = 'romainl/vim-cool' },
	{ src = 'lervag/vimtex' },
	{ src = 'nyoom-engineering/oxocarbon.nvim', defer = false },
}
