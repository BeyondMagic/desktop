-- Filetype & syntax plugins loaded immediately so CLI-opened files detect cleanly.
return {
	{ src = 'bfrg/vim-cpp-modern', defer = false },
	{ src = 'kovetskiy/sxhkd-vim', defer = false },
	{ src = 'elkowar/yuck.vim', defer = false },
	{ src = 'jidn/vim-dbml', defer = false },
}
