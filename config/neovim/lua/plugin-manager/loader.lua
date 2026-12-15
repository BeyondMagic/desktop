local M = {}

local function normalize_src(src)
	if src:find('://', 1, true) then
		return src
	end
	return 'https://github.com/' .. src
end

local function repo_name(src)
	return src:gsub('/+$', ''):match('([^/]+)$'):gsub('%.git$', '')
end

local function to_pack_spec(item)
	if type(item) == 'string' then
		return { src = normalize_src(item) }
	end
	local spec = { src = normalize_src(item.src) }
	if item.version ~= nil then
		spec.version = item.version
	end
	if item.name ~= nil then
		spec.name = item.name
	end
	return spec
end

local function is_single_spec(tbl)
	return tbl.src ~= nil or tbl.packadd ~= nil or tbl.setup ~= nil or tbl.init ~= nil or tbl.hook ~= nil
end

local function discover_specs()
	local specs = {}
	local plugin_dir = vim.fn.stdpath('config') .. '/lua/plugins'
	local files = vim.fn.globpath(plugin_dir, '*.lua', false, true)
	table.sort(files)

	for _, file in ipairs(files) do
		local mod = 'plugins.' .. vim.fn.fnamemodify(file, ':t:r')
		local ok, result = pcall(require, mod)
		if not ok then
			vim.notify(('Failed to load plugin spec %s:\n%s'):format(mod, result), vim.log.levels.ERROR)
		elseif type(result) == 'table' then
			local list = is_single_spec(result) and { result } or result
			for _, entry in ipairs(list) do
				if type(entry) == 'string' then
					entry = { src = entry }
				end
				if type(entry) == 'table' and entry.enabled ~= false then
					entry._mod = mod
					table.insert(specs, entry)
				end
			end
		end
	end

	return specs
end

local function sort_specs(list)
	table.sort(list, function(a, b)
		local pa, pb = a.priority or 50, b.priority or 50
		if pa ~= pb then
			return pa > pb
		end
		return (a._mod or '') < (b._mod or '')
	end)
end

local function run_phase(specs, seen_src, add_opts)
	local pack_specs = {}
	local packadds = {}

	local function push_pack(item)
		local spec = to_pack_spec(item)
		local existing = seen_src[spec.src]
		if not existing then
			seen_src[spec.src] = spec
			table.insert(pack_specs, spec)
		else
			if spec.version ~= nil and existing.version == nil then
				existing.version = spec.version
			end
			if spec.name ~= nil and existing.name == nil then
				existing.name = spec.name
			end
		end
	end

	for _, entry in ipairs(specs) do
		if entry.deps then
			for _, dep in ipairs(entry.deps) do
				push_pack(dep)
			end
		end
		if entry.src then
			push_pack(entry)
		end
		if entry.packadd then
			table.insert(packadds, entry.packadd)
		end
	end

	if #pack_specs > 0 then
		vim.pack.add(pack_specs, add_opts)
	end

	for _, name in ipairs(packadds) do
		vim.cmd.packadd(name)
	end

	for _, entry in ipairs(specs) do
		if type(entry.setup) == 'function' then
			local ok, err = pcall(entry.setup)
			if not ok then
				vim.notify(('Failed to setup %s:\n%s'):format(entry._mod or entry.src or 'plugin', err), vim.log.levels.ERROR)
			end
		end
	end
end

function M.run()
	local specs = discover_specs()

	-- 1. Register all PackChanged hooks before the very first `vim.pack.add()`
	-- so install-from-lockfile hooks always fire.
	local hooks = {}
	for _, entry in ipairs(specs) do
		if type(entry.hook) == 'function' and entry.src then
			local name = entry.name or repo_name(normalize_src(entry.src))
			hooks[name] = entry.hook
		end
	end

	if next(hooks) ~= nil then
		vim.api.nvim_create_autocmd('PackChanged', {
			group = vim.api.nvim_create_augroup('user_vim_pack_hooks', { clear = true }),
			callback = function(ev)
				local fn = hooks[ev.data.spec.name]
				if fn then
					fn(ev)
				end
			end,
		})
	end

	-- 2. Run pre-load `init` functions and split into immediate vs deferred phases.
	local startup, deferred = {}, {}
	for _, entry in ipairs(specs) do
		if type(entry.init) == 'function' then
			local ok, err = pcall(entry.init)
			if not ok then
				vim.notify(('Failed to init %s:\n%s'):format(entry._mod or entry.src or 'plugin', err), vim.log.levels.ERROR)
			end
		end
		if entry.defer == false then
			table.insert(startup, entry)
		else
			table.insert(deferred, entry)
		end
	end

	sort_specs(startup)
	sort_specs(deferred)

	local seen_src = {}
	local add_opts = {
		confirm = #vim.api.nvim_list_uis() > 0,
	}

	-- 3. Load immediate startup plugins now, and defer everything else to `vim.schedule`.
	run_phase(startup, seen_src, add_opts)

	if #deferred > 0 then
		vim.schedule(function()
			run_phase(deferred, seen_src, add_opts)
		end)
	end
end

return M
