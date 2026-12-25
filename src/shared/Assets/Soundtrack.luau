-- La música: tres piezas medievales de APM Music (Creator Store de Roblox) que eligió the owner (2026-12-24), cada
-- una para un momento: la corte real en el lobby, el saltarello en paz y el castillo en guerra.
-- tracks: clave -> { id, length (s), title, pack, gain }; `gain` iguala el volumen de unas y otras (medido con
-- AudioAnalyzer). moods: qué suena en cada momento; war_on es una guerra que ya dura una pieza entera
-- (Playlist.AFTER): alterna las dos, para no repetir la misma. levels: dB de cada momento, más alta en el lobby.
return {
	credit = "Music: APM Music",
	license = "Roblox Creator Store",
	tracks = {
		royal_court = { id = "rbxassetid://9039949603", length = 116, title = "Joyful Royal Court", pack = "APM Music", gain = 0.62 },
		saltarello = { id = "rbxassetid://1846123957", length = 183, title = "Saltarello (Italy Ca.1400)", pack = "APM Music", gain = 1.45 },
		castle = { id = "rbxassetid://1839906422", length = 92, title = "Medieval Castle", pack = "APM Music", gain = 0.52 },
	},
	moods = {
		title = { "royal_court" },
		wait = { "royal_court" },
		calm = { "saltarello" },
		war = { "castle" },
		war_on = { "saltarello", "castle" },
		victory = { "royal_court" },
		defeat = { "saltarello" },
	},
	levels = { title = 0, wait = 0, calm = -6, war = -5, war_on = -5, victory = -3, defeat = -6 },
}
