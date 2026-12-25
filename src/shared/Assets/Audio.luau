-- Replaced with Creator Store audio (Roblox, ProSoundEffects, APM Music).
-- Audio ids + exact lengths (seconds). Sources: ~/games/airfront/assets/audio/{music,sfx}/*.wav,
-- uploaded losslessly (FLAC) so levels match the original and the music loops stay seamless
-- (play music with Sound.Looped = true). Missing keys = not uploaded yet: callers must skip.
-- sfx entries are {id, length}, or {sprite, start, stop, length} for audio-sprite regions
-- (Sound.PlaybackRegionsEnabled = true; PlaybackRegion = NumberRange.new(start, stop)).
return {
	music = {
		menu = { id = "rbxassetid://9042799829", length = 102.949 },
		war = { id = "rbxassetid://1847618360", length = 104.354 },
	},
	sfx = {
		alliance = { id = "rbxassetid://12222253", length = 1.21 },
		ally_request = { id = "rbxassetid://15675043410", length = 1.472 },
		attack_launch = { id = "rbxassetid://9113891695", length = 2.998 },
		-- (te traicionan: golpe y cuerdas de alarma. El de antes era solo un retumbo grave, que en unos altavoces
		-- pequeños no se oía)
		betrayal = { id = "rbxassetid://1846883624", length = 5.7 },
		boat_launch = { id = "rbxassetid://9120287545", length = 3.072 },
		build = { id = "rbxassetid://9114756916", length = 1.714 },
		conquer = { id = "rbxassetid://1844259853", length = 5.53 },
		countdown_tick = { id = "rbxassetid://9119717529", length = 0.232 },
		defeat = { id = "rbxassetid://1848015457", length = 11.189 },
		expand = { id = "rbxassetid://9120417141", length = 0.371 },
		game_start = { id = "rbxassetid://1842331985", length = 5.472 },
		nuke_alarm = { sprite = "rbxassetid://9118805558", start = 0, stop = 2.8, length = 2.8 },
		nuke_explosion = { id = "rbxassetid://9126102254", length = 5.722 },
		nuke_launch = { id = "rbxassetid://12222084", length = 5.331 },
		order_ack = { id = "rbxassetid://9126132982", length = 0.305 },
		sam_intercept = { id = "rbxassetid://9114361853", length = 2.238 },
		sam_launch = { id = "rbxassetid://12222132", length = 1.248 },
		shell_fire = { id = "rbxassetid://9114727268", length = 1.286 },
		shell_hit = { id = "rbxassetid://9114361856", length = 1.504 },
		shell_splash = { id = "rbxassetid://9125703162", length = 0.814 },
		ship_sink = { sprite = "rbxassetid://9126149486", start = 0.7, stop = 3, length = 2.3 },
		spawn_confirm = { id = "rbxassetid://15675055424", length = 2.704 },
		reel_tick = { id = "rbxassetid://9119717523", length = 0.232 },
		ui_click = { id = "rbxassetid://15675032796", length = 0.133 },
		ui_error = { id = "rbxassetid://10066926605", length = 0.611 },
		ui_hover = { id = "rbxassetid://10066942189", length = 0.169 },
		ui_open = { id = "rbxassetid://15675037413", length = 0.617 },
		under_attack = { sprite = "rbxassetid://9113083860", start = 0.45, stop = 2.08, length = 1.63 },
		victory = { id = "rbxassetid://85130118995016", length = 10.909 },
		warship = { id = "rbxassetid://9119077202", length = 3.136 },
	},
}
