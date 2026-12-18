-- João Farias © BeyondMagic <beyondmagic@mail.ru> 2026
--
-- Cycle through loop modes for the current video and playlist.

local modes = {
	{ name = "No loop",                 loop_file = "no",  loop_playlist = "no"  },
	{ name = "Loop-once (video)",       loop_file = "1",   loop_playlist = "no"  },
	{ name = "Loop-infinitely (video)", loop_file = "inf", loop_playlist = "no"  },
	{ name = "Loop-playlist",           loop_file = "no",  loop_playlist = "inf", playlist_only = true },
}

local function detect_mode()
	local loop_file = mp.get_property("loop-file", "no")
	local loop_playlist = mp.get_property("loop-playlist", "no")

	for i, mode in ipairs(modes) do
		if mode.loop_file == loop_file and mode.loop_playlist == loop_playlist then
			return i
		end
	end

	if loop_playlist ~= "no" then
		return 4
	elseif loop_file == "1" then
		return 2
	elseif loop_file == "inf" then
		return 3
	end
	return 1
end

local function set_mode(index)
	local mode = modes[index]
	mp.set_property("loop-file", mode.loop_file)
	mp.set_property("loop-playlist", mode.loop_playlist)
	mp.osd_message("Loop mode: " .. mode.name)
end

local function cycle_loop_modes()
	local playlist_count = mp.get_property_number("playlist-count", 0)
	local current_mode = detect_mode()
	local next_mode = current_mode

	repeat
		next_mode = next_mode % #modes + 1
	until next_mode == current_mode or not (modes[next_mode].playlist_only and playlist_count <= 1)

	set_mode(next_mode)
end

mp.add_key_binding("L", "cycle-loop-modes", cycle_loop_modes)
