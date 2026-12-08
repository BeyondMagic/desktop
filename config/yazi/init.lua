require("mouse"):setup({
	double_click = {
		enable = true,
		delay = 300,
	},
	shift_click = {
		enable = true,
	},
})

require("dir-history"):setup({
	dwell = 2.5,
})

--- @class YaziStatus
--- @field _tab tab__Tab
--- @field _current tab__Folder
--- @field style fun(self: YaziStatus): { main: ui.Style, alt: ui.Style }
--- @field length fun(self: YaziStatus): ui.Line
Status = Status

--- @param f any
--- @return integer
local function file_len(f)
	if not f then
		return 0
	end
	if type(f.size) == "function" then
		local s = f:size()
		if s then
			return s
		end
	end
	local meta = f.stat or f.cha
	return meta and meta.len or 0
end

-- Override Status:length to sum selected file sizes (including live visual selection in `v`/`V` mode).
function Status:length()
	local style = self:style()
	local selected = self._tab.selected
	local mode = self._tab.mode
	local in_visual = mode.is_select or mode.is_unset

	local count = 0
	local total = 0

	if in_visual then
		local seen_in_cwd = {}
		local files = self._current.files
		for i = 1, #files do
			local f = files[i]
			if f then
				seen_in_cwd[tostring(f.url)] = true
				---@diagnostic disable-next-line: undefined-field
				local marked = f:is_marked()
				if marked == 1 or (marked == 0 and f:is_selected()) then
					count = count + 1
					total = total + file_len(f)
				end
			end
		end
		-- Include any previously selected files from other directories.
		for _, f in pairs(selected) do
			if not seen_in_cwd[tostring(f.url)] then
				count = count + 1
				total = total + file_len(f)
			end
		end
	elseif #selected > 0 then
		count = #selected
		for _, f in pairs(selected) do
			total = total + file_len(f)
		end
	end

	local text
	if count > 0 then
		---@diagnostic disable-next-line: undefined-field
		text = string.format(" %d · %s ", count, ya.readable_size(total))
	else
		local h = self._current.hovered
		local len = file_len(h)
		---@diagnostic disable-next-line: undefined-field
		text = " " .. ya.readable_size(len) .. " "
	end

	---@diagnostic disable-next-line: missing-parameter
	local sep_fg = style.alt:bg() --[[@as AsColor]]
	return ui.Line({
		ui.Span(text):style(style.alt),
		ui.Span(th.status.sep_left.close):fg(sep_fg),
	})
end
