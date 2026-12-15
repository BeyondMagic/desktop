return {
	src = 'chomosuke/typst-preview.nvim',
	version = vim.version.range('1.*'),
	hook = function(ev)
		if ev.data.kind == 'update' then
			if not ev.data.active then
				vim.cmd.packadd('typst-preview.nvim')
			end
			pcall(vim.cmd, 'TypstPreviewUpdate')
		end
	end,
	setup = function()
		require('typst-preview').setup({})
	end,
}
