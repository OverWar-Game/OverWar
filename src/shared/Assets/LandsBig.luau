--!strict
-- Los fondos de territorio en grande, para la tienda: 96 x 64 casillas cada uno, como se ven en el pais del jugador
-- de los dibujos (UI/ItemArt).
-- rects: la hoja, su esquina y cada cuantas casillas se repite el dibujo (a lo ancho y a lo alto). HECHO POR arte/territorios.py --hojas; las hojas, en arte/paises/land*.png.
return {
	atlases = { "rbxassetid://112985844552625", "rbxassetid://83322295258440", "rbxassetid://90186624802092", "rbxassetid://73981172004553", "rbxassetid://105021786770959" },
	w = 504,
	h = 336,
	rects = {
		land_march = { 1, 2, 2, 24, 24 },
		land_trench = { 1, 510, 2, 24, 24 },
		land_mines = { 1, 2, 342, 20, 20 },
		land_bunker = { 1, 510, 342, 32, 32 },
		land_grid = { 1, 2, 682, 24, 24 },
		land_camo = { 1, 510, 682, 64, 64 },
		land_digital = { 2, 2, 2, 64, 64 },
		land_sea = { 2, 510, 2, 32, 32 },
		land_wire = { 2, 2, 342, 32, 32 },
		land_armor = { 2, 510, 342, 48, 48 },
		land_topo = { 2, 2, 682, 64, 64 },
		land_circuit = { 2, 510, 682, 48, 48 },
		land_tiger = { 3, 2, 2, 64, 64 },
		land_stars = { 3, 510, 2, 40, 40 },
		land_gold = { 3, 2, 342, 48, 48 },
		land_lava = { 3, 510, 342, 64, 64 },
		land_ice = { 3, 2, 682, 64, 64 },
		land_storm = { 3, 510, 682, 64, 64 },
		land_galaxy = { 4, 2, 2, 64, 64 },
		land_crown = { 4, 510, 2, 48, 48 },
		land_vip = { 4, 2, 342, 48, 48 },
		land_club_aurora = { 4, 510, 342, 64, 64 },
		land_club_fireworks = { 4, 2, 682, 64, 64 },
		land_club_scales = { 4, 510, 682, 32, 32 },
		land_club_jade = { 5, 2, 2, 32, 32 },
		land_club_blossom = { 5, 510, 2, 64, 64 },
		land_club_neon = { 5, 2, 342, 48, 48 },
	} :: { [string]: { number } },
}
