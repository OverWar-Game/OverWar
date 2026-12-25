-- Replaced with Creator Store audio (Roblox, ProSoundEffects, APM Music).
-- The interface sound kit, from the studio's own packs (BedWars, Airship BedWars; 2026-10-04: pack
-- sounds for most of the interface rather than ones made from scratch). expand_pop is the
-- border pop. AudioDirector merges these over Assets/Audio and Assets/AudioExtra.
return {
	sfx = {
		buy_spend = { id = "rbxassetid://10066947742", length = 0.874 },
		-- las espadas que chocan al eliminar a alguien (Map/FxLayer) y, si es un país o un jugador, la victoria
		eliminate = { id = "rbxassetid://9119747138", length = 1.5 },
		conquest_win = { id = "rbxassetid://94590027038118", length = 7.3 },
		-- (rompes tú la alianza: un golpe dramático corto)
		betrayal_own = { id = "rbxassetid://1846902656", length = 3.4 },
		expand_pop = { id = "rbxassetid://9112751731", length = 0.453 },
		-- el disparo de los botones del lobby (UI/LobbyShot)
		lobby_shot = { id = "rbxassetid://9118173988", length = 3 },
		-- la guerra en la frontera (UI/WarDock): ráfagas lejanas
		front_gun_1 = { id = "rbxassetid://9114701396", length = 2 },
		front_gun_2 = { id = "rbxassetid://9114701584", length = 2 },
		front_gun_3 = { id = "rbxassetid://9114701642", length = 2 },
		-- un avión a reacción que pasa: al despegar un caza y los del lobby (UI/LobbyPrey)
		front_plane = { id = "rbxassetid://9113065502", length = 3.7 },
		-- el tic de la ruleta de las cajas (UI/CrateOpening); si no carga, suena el de Assets/Audio
		reel_tick = { id = "rbxassetid://76648782400374", length = 0.05 },
		star_get = { id = "rbxassetid://9126073001", length = 1.163 },
		star_tick = { id = "rbxassetid://12221990", length = 0.459 },
		ui_back = { id = "rbxassetid://10066914500", length = 0.56 },
		ui_click = { id = "rbxassetid://15675059323", length = 0.371 },
		ui_confirm = { id = "rbxassetid://10128760939", length = 0.577 },
		ui_error = { id = "rbxassetid://15675075163", length = 0.611 },
		ui_hover = { id = "rbxassetid://10066931761", length = 0.196 },
		ui_locked = { id = "rbxassetid://9119717529", length = 0.232 },
		ui_open = { id = "rbxassetid://10128766965", length = 0.62 },
		ui_tab = { id = "rbxassetid://10066968815", length = 0.488 },
		-- máquina de escribir de los avisos de guerra (UI/EventFeed)
		typing = { id = "rbxassetid://9114258780", length = 28.9 },
		unlock = { id = "rbxassetid://1837945707", length = 5.462 },
	},
}
