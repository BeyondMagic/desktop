--- @since 25.5.31

local get_paths = ya.sync(function()
	local urls = {}

	for _, f in pairs(cx.active.selected) do
		urls[#urls + 1] = tostring(f.url)
	end

	if #urls == 0 then
		local h = cx.active.current.hovered
		if not h then
			return urls
		end
		urls[#urls + 1] = tostring(h.url)
	end

	return urls
end)

local function notify(content, level, timeout)
	ya.notify({
		title = "copy-paths",
		content = content,
		timeout = timeout or 3,
		level = level or "info",
	})
end

local function entry()
	local urls = get_paths()
	if #urls == 0 then
		return
	end

	local text = table.concat(urls, "\n")
	local out, err = Command("wl-copy")
		:arg({ "--", text })
		:output()

	if not out or not out.status.success then
		local detail = out and out.stderr ~= "" and out.stderr or tostring(err or (out and out.status.code))
		notify("wl-copy failed: " .. detail, "error", 5)
		return
	end

	notify(string.format("Copied %d path%s", #urls, #urls == 1 and "" or "s"), "info", 2)
end

return { entry = entry }
