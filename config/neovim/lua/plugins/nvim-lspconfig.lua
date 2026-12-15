return {
	src = 'neovim/nvim-lspconfig',
	deps = { 'b0o/schemastore.nvim' },
	defer = false,
	priority = 800,
	init = function()
		-- Disable slow Linux LSP file watcher.
		local ok, wf = pcall(require, 'vim.lsp._watchfiles')
		if ok then
			wf._watchfunc = function()
				return function() end
			end
		end
	end,
}
