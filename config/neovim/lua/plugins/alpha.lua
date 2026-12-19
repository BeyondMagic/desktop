-- Alpha (dashboard) for neovim
--
-- João Farias © BeyondMagic <beyondmagic@mail.ru> 2024-2026

local header_art = {
	[[            .-'''''-.    ]],
	[[          .'         `.  ]],
	[[         :             : ]],
	[[        :               :]],
	[[        :      _/|      :]],
	[[         :   =/_/      : ]],
	[[          `._/ |     .'  ]],
	[[       (   /  ,|...-'    ]],
	[[        \_/^\/||__       ]],
	[[     _/~  `""~`"` \_     ]],
	[[  __/  -'.  ` .  `\_\__  ]],
	[[/jgs     \           \-.\ ]],
}

local quote_lines = {
	"We accept the love we think we deserve.",
	"                           Mr. Callahan",
	"The Perks of Being a Wallflower",
}

local button_specs = {
	{ 'g', '  Open Session',           'RainbowGreen',  '<cmd>lua require("autocmd.session").pick()<CR>' },
	{ 'e', '  New Buffer',             'RainbowRed',    ':tabnew<CR>' },
	{ 'f', '  Find file',              'RainbowYellow', ':Telescope find_files<CR>' },
	{ 'h', '  Recently opened files',  'RainbowBlue',   ':AlphaOldfiles<CR>' },
	{ 'l', '  Projects',               'RainbowOrange', ':Telescope marks<CR>' },
	{ 'r', '  Frecency',               'RainbowCyan',   ':Telescope oldfiles<CR>' },
	-- { 'm', '  Word Finder',          'RainbowViolet', ':Telescope live_grep<CR>' },
}

--- Create a button element sized for the current window width.
--- @param sc string
--- @param txt string
--- @param hl string
--- @param keybind? string
--- @param width integer
local function make_button(sc, txt, hl, keybind, width)
	local sc_ = sc:gsub('%s', ''):gsub('SPC', '<leader>')

	local opts = {
		position       = 'center',
		shortcut       = sc,
		cursor         = 5,
		width          = width,
		align_shortcut = 'right',
		hl_shortcut    = hl,
	}

	if keybind then
		opts.keymap = { 'n', sc_, keybind, { noremap = true, silent = true, nowait = true } }
	end

	local function on_press()
		local key = vim.api.nvim_replace_termcodes(sc_ .. '<Ignore>', true, false, true)
		vim.api.nvim_feedkeys(key, 'normal', false)
	end

	return {
		type     = 'button',
		val      = txt,
		on_press = on_press,
		opts     = opts,
	}
end

--- Compute display width of the widest line in a string list.
--- @param lines string[]
--- @return integer
local function max_display_width(lines)
	local max_w = 0
	for _, line in ipairs(lines) do
		local w = vim.fn.strdisplaywidth(line)
		if w > max_w then
			max_w = w
		end
	end
	return max_w
end

local HEADER_HEIGHT = #header_art
local HEADER_WIDTH = max_display_width(header_art)
local QUOTE_HEIGHT = #quote_lines
local QUOTE_WIDTH = max_display_width(quote_lines)

--- Build a responsive Alpha layout adapted to the current window dimensions.
--- Degradation order as space shrinks:
---   1. Full (banner + spaced buttons + quote)
---   2. No banner (spaced buttons + quote)
---   3. No banner, no quote (spaced buttons)
---   4. Compact (tight buttons, spacing = 0)
local function build_layout()
	local win_height = vim.api.nvim_win_get_height(0)
	local win_width = vim.api.nvim_win_get_width(0)

	local button_width = math.min(50, math.max(20, win_width - 4))
	local spaced_buttons_height = #button_specs * 2 - 1
	local compact_buttons_height = #button_specs

	local show_quote = win_width >= (QUOTE_WIDTH + 2) and win_height >= (spaced_buttons_height + 2 + QUOTE_HEIGHT)
	local show_header = show_quote
		and win_width >= (HEADER_WIDTH + 2)
		and win_height >= (HEADER_HEIGHT + 3 + spaced_buttons_height + 1 + QUOTE_HEIGHT)

	local spacing = win_height >= spaced_buttons_height and 1 or 0
	local buttons_height = spacing == 1 and spaced_buttons_height or compact_buttons_height

	local buttons = {
		type = 'group',
		val = {},
		opts = { spacing = spacing },
	}
	for _, spec in ipairs(button_specs) do
		table.insert(buttons.val, make_button(spec[1], spec[2], spec[3], spec[4], button_width))
	end

	local elements = {}
	local content_height = buttons_height

	if show_header then
		table.insert(elements, {
			type = 'text',
			val = header_art,
			opts = { position = 'center', hl = 'Whitespace' },
		})
		table.insert(elements, { type = 'padding', val = 3 })
		content_height = content_height + HEADER_HEIGHT + 3
	end

	table.insert(elements, buttons)

	if show_quote then
		local quote_pad = show_header and 1 or 2
		table.insert(elements, { type = 'padding', val = quote_pad })
		table.insert(elements, {
			type = 'text',
			val = quote_lines,
			opts = { position = 'center', hl = 'Whitespace' },
		})
		content_height = content_height + quote_pad + QUOTE_HEIGHT
	end

	local top_padding = math.max(0, math.floor((win_height - content_height) / 2))
	if top_padding > 0 then
		table.insert(elements, 1, { type = 'padding', val = top_padding })
	end

	return elements
end

--- Open Telescope `oldfiles` and change Neovim's working directory to the selected file's parent directory.
local function open_recent_and_cd()
	local builtin = require('telescope.builtin')
	local actions = require('telescope.actions')
	local action_state = require('telescope.actions.state')

	local function select_and_cd(select_action)
		return function(prompt_bufnr)
			local picker = action_state.get_current_picker(prompt_bufnr)
			local multi = picker:get_multi_selection()
			local entry = (#multi > 0 and multi[1]) or action_state.get_selected_entry()
			local target = entry and (entry.path or entry.filename or entry[1])

			select_action(prompt_bufnr)

			if target and target ~= '' then
				local dir = vim.fn.fnamemodify(target, ':p:h')
				if vim.fn.isdirectory(dir) == 1 then
					vim.api.nvim_set_current_dir(dir)
				end
			end
		end
	end

	builtin.oldfiles({
		attach_mappings = function(_, map)
			map({ 'i', 'n' }, '<CR>', select_and_cd(actions.select_default))
			map({ 'i', 'n' }, '<C-x>', select_and_cd(actions.select_horizontal))
			map({ 'i', 'n' }, '<C-v>', select_and_cd(actions.select_vertical))
			map({ 'i', 'n' }, '<C-t>', select_and_cd(actions.select_tab))
			return true
		end,
	})
end

--- Return true when `buf` is a listed non-alpha buffer with actual content or a name
--- (ignores the empty unnamed `[No Name]` buffer created on bare startup).
--- @param buf integer
--- @param alpha_buf integer
--- @return boolean
local function is_real_buffer(buf, alpha_buf)
	if buf <= 0 or buf == alpha_buf or not vim.api.nvim_buf_is_valid(buf) then
		return false
	end
	if not vim.bo[buf].buflisted or vim.bo[buf].filetype == 'alpha' then
		return false
	end
	if vim.api.nvim_buf_get_name(buf) ~= '' or vim.bo[buf].buftype ~= '' or vim.bo[buf].modified then
		return true
	end
	if vim.api.nvim_buf_line_count(buf) > 1 then
		return true
	end
	return (vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] or '') ~= ''
end

--- Close the Alpha dashboard: return to the previous listed buffer if one exists,
--- or quit Neovim (`:q`) when Alpha is the only open buffer.
local function close_alpha()
	local alpha_buf = vim.api.nvim_get_current_buf()
	local target

	local alt = vim.fn.bufnr('#')
	if is_real_buffer(alt, alpha_buf) then
		target = alt
	else
		local best_used = -1
		for _, info in ipairs(vim.fn.getbufinfo({ buflisted = 1 })) do
			if is_real_buffer(info.bufnr, alpha_buf) then
				if (info.lastused or 0) > best_used then
					best_used = info.lastused or 0
					target = info.bufnr
				end
			end
		end
	end

	if target then
		vim.api.nvim_win_set_buf(0, target)
		if vim.api.nvim_buf_is_valid(alpha_buf) then
			pcall(vim.api.nvim_buf_delete, alpha_buf, { force = true })
		end
	else
		vim.cmd('q')
	end
end

return {
	src = 'goolord/alpha-nvim',
	deps = { 'nvim-tree/nvim-web-devicons' },
	defer = false,
	setup = function()
		vim.api.nvim_create_user_command('AlphaOldfiles', open_recent_and_cd, {
			desc = 'Open Telescope oldfiles and cd to selected file directory',
		})

		vim.api.nvim_create_autocmd('FileType', {
			group = vim.api.nvim_create_augroup('user_alpha_keymaps', { clear = true }),
			pattern = 'alpha',
			callback = function(ev)
				local opts = { buffer = ev.buf, silent = true, nowait = true, desc = 'Close Alpha dashboard' }
				vim.keymap.set('n', '<Esc>', close_alpha, opts)
				vim.keymap.set('n', 'q', close_alpha, opts)
			end,
		})

		require('alpha').setup({
			layout = {
				{
					type = 'group',
					val = build_layout,
				},
			},
			opts = {
				margin = 2,
			},
		})
	end,
}
