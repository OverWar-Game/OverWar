--!strict
-- Robux developer products (Creator Dashboard → Monetization → Developer Products). `id` is the
-- product's id; 0 = not created yet (its offer stays hidden). Each purchase is a saved credit of kind
-- `grants` (default: the key), `count` of them (default 1) (server/Purchases.luau): bought credits are
-- never lost if the moment passes. A `grants` of "unlock:<key>" is not a credit: it unlocks that
-- Arsenal item for good (Data/Arsenal).
--
-- Creados en la cuenta del juego el 2026-12-25 (arte/productos.json, ids en arte/productos_ids.json); starter_pack y
-- club_week, el 2026-12-26 sin ponerlos a la venta (se ofrecen cuando lo estén: Data/OnSale). Con id 0 la tienda enseña
-- el precio y "Próximamente" y no se puede comprar.
-- `staging`: el mismo producto en la experiencia de pruebas (Data/Staging).
local PRODUCTS: { [string]: any } = {
	--- Solo / public: take over the AI nation that eliminated you (2026-09-28).
	--- (el producto de RoWorld se quitó: con id 0 no se ofrece hasta que the owner cree el suyo)
	takeover = { id = 3752003519, robux = 25 },
	--- El Arsenal (Data/Arsenal).
	unlock_mega = { id = 3752002849, robux = 49, grants = "unlock:mega" },
	unlock_scatter = { id = 3752003231, robux = 79, grants = "unlock:scatter" },
	unlock_reinforce = { id = 3752003250, robux = 129, grants = "unlock:reinforce" },
	unlock_artillery = { id = 3752003273, robux = 149, grants = "unlock:artillery" },
	unlock_airfield = { id = 3752003296, robux = 299, grants = "unlock:airfield" },
	unlock_railgun = { id = 3752003321, robux = 599, grants = "unlock:railgun" },
	unlock_stars2x = { id = 3752003342, robux = 299, grants = "unlock:stars2x" },
	unlock_reload2x = { id = 3752003371, robux = 199, grants = "unlock:reload2x" },
	--- El pack de iniciación (Data/Starter): una vez, para quien nunca ha pagado. Fuera de su oferta su recibo se
	--- rechaza.
	starter_pack = { id = 3752487276, robux = 369, grants = "starter" },
	--- El pase semanal (Data/Club): cada compra suma 7 días.
	club_week = { id = 3752487395, robux = 99, grants = "club" },
	--- Las cajas (Data/Crates): "crate:<id>" guarda una apertura pagada, que se gasta al abrirla.
	crate_campaign = { id = 3752003399, robux = 19, grants = "crate:campaign" },
	crate_elite = { id = 3752003442, robux = 49, grants = "crate:elite" },
	crate_command = { id = 3752003467, robux = 99, grants = "crate:command" },
	crate_overwar = { id = 3752003499, robux = 149, grants = "crate:overwar" },
}

--- La tienda (Data/Catalog): cosa → precio en Robux. Su producto se llama igual que ella, y "item:<id>" la da y la
--- pone. Sus ids, en ITEM_IDS.
local ITEMS: { [string]: number } = {
	-- fondos de territorio
	land_march = 15,
	land_trench = 15,
	land_mines = 15,
	land_bunker = 15,
	land_grid = 15,
	land_camo = 35,
	land_digital = 35,
	land_sea = 35,
	land_wire = 35,
	land_armor = 35,
	land_topo = 75,
	land_circuit = 75,
	land_tiger = 75,
	land_stars = 75,
	land_gold = 149,
	land_lava = 149,
	land_ice = 149,
	land_storm = 149,
	land_galaxy = 199,
	land_crown = 199,
	-- banderas propias
	war_over = 25,
	war_pirate = 25,
	war_wings = 25,
	war_anchor = 25,
	war_nuclear = 25,
	war_bolt = 59,
	war_swords = 59,
	war_spartan = 59,
	war_wolf = 119,
	war_crown = 149,
	war_phoenix = 149,
	war_galaxy = 149,
	-- fichas
	card_forest = 15,
	card_desert = 15,
	card_radar = 35,
	card_hex = 35,
	card_ocean = 39,
	card_dawn = 69,
	card_storm = 69,
	card_aurora = 79,
	card_lava = 129,
	card_gold = 149,
	card_galaxy = 149,
	card_crown = 149,
	-- letreros
	title_strategist = 10,
	title_ace = 10,
	title_seawolf = 19,
	title_ironfist = 19,
	title_warlord = 39,
	title_nightmare = 39,
	title_conqueror = 79,
	title_emperor = 99,
	title_supreme = 99,
}
local ITEM_IDS: { [string]: number } = {
	land_march = 3752003971,
	land_trench = 3752003993,
	land_mines = 3752004028,
	land_bunker = 3752004062,
	land_grid = 3752004092,
	land_camo = 3752004125,
	land_digital = 3752004172,
	land_sea = 3752004202,
	land_wire = 3752004237,
	land_armor = 3752004275,
	land_topo = 3752004313,
	land_circuit = 3752004357,
	land_tiger = 3752004399,
	land_stars = 3752004442,
	land_gold = 3752004480,
	land_lava = 3752004512,
	land_ice = 3752004545,
	land_storm = 3752004574,
	land_galaxy = 3752004606,
	land_crown = 3752004634,
	war_over = 3752005320,
	war_pirate = 3752005372,
	war_wings = 3752005409,
	war_anchor = 3752005442,
	war_nuclear = 3752005468,
	war_bolt = 3752005488,
	war_swords = 3752005511,
	war_spartan = 3752005545,
	war_wolf = 3752005579,
	war_crown = 3752005604,
	war_phoenix = 3752005635,
	war_galaxy = 3752005680,
	card_forest = 3752005720,
	card_desert = 3752005766,
	card_radar = 3752005805,
	card_hex = 3752005832,
	card_ocean = 3752005862,
	card_dawn = 3752005893,
	card_storm = 3752005921,
	card_aurora = 3752005952,
	card_lava = 3752005992,
	card_gold = 3752006029,
	card_galaxy = 3752006052,
	card_crown = 3752006089,
	title_strategist = 3752006113,
	title_ace = 3752006136,
	title_seawolf = 3752006157,
	title_ironfist = 3752006185,
	title_warlord = 3752006206,
	title_nightmare = 3752006242,
	title_conqueror = 3752006271,
	title_emperor = 3752006300,
	title_supreme = 3752006328,
}
for key, robux in ITEMS do
	PRODUCTS[key] = { id = ITEM_IDS[key] or 0, robux = robux, grants = "item:" .. key }
end

--- Rofront Staging (Data/Staging): there every product is its `staging` one.
local Staging: any = if typeof(game) == "Instance"
	then require((script :: any).Parent.Staging)
	else (require :: any)("./Staging")

if Staging.here() then
	for _, p in PRODUCTS do
		p.id = p.staging or 0
	end
end

return PRODUCTS
