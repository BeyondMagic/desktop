-- Native Neovim plugin management via `vim.pack` (Neovim 0.12+).
-- Discovers self-contained specs in `lua/plugins/*.lua` and loads them in two
-- batched phases: immediate startup (`defer = false`) and `vim.schedule` (default).

require('plugin-manager.loader').run()
