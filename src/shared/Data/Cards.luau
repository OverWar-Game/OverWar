--!strict
-- Las fichas de jugador (2026-12-24): el fondo ("card") y el letrero de debajo del nombre ("title").
-- Solo aspecto, sin ventaja en la partida. Cada una se consigue de una forma:
--   free     de todos            stars    se compra con estrellas (Purchases.buy_item) o con Robux (`product`)
--   wins / played / points       se gana jugando: victorias, partidas online o puntos de clasificatoria
--   product  con Robux (Data/Products); las exclusivas, solo así. Sin producto creado (id 0): "próximamente"
-- Las que se tienen van en el registro de compras (server/Purchases: owned, equipped.card / equipped.title).
-- Sin letrero elegido, la ficha enseña el rango. Los dibujos: arte/fichas.py.

local Cards = {}

--- El atlas: 2 x 8 fondos de 512 x 128.
Cards.IMAGE = "rbxassetid://73568641598002"
Cards.CELL = Vector2.new(512, 128)
Cards.DEFAULT = "card_steel"

Cards.RARITIES = {
	common = { name = "Common", color = Color3.fromRGB(154, 170, 184), order = 1 },
	rare = { name = "Rare", color = Color3.fromRGB(74, 152, 255), order = 2 },
	epic = { name = "Epic", color = Color3.fromRGB(176, 108, 255), order = 3 },
	legendary = { name = "Legendary", color = Color3.fromRGB(255, 184, 56), order = 4 },
	exclusive = { name = "Exclusive", color = Color3.fromRGB(255, 92, 140), order = 5 },
}

export type Item = {
	id: string,
	kind: string,
	name: string,
	rarity: string,
	cell: number?,
	free: boolean?,
	stars: number?,
	wins: number?,
	played: number?,
	points: number?,
	product: string?,
	image: string?,
	vip: boolean?,
}

--- Por orden en la lista: `cell` es su sitio en el atlas (0..15, de izquierda a derecha y hacia abajo).
Cards.LIST = {
	{ id = "card_steel", kind = "card", name = "Steel", rarity = "common", cell = 0, free = true },
	{ id = "card_contour", kind = "card", name = "War Map", rarity = "common", cell = 1, free = true },
	{ id = "card_forest", kind = "card", name = "Forest Camo", rarity = "common", cell = 2, stars = 2000 },
	{ id = "card_desert", kind = "card", name = "Desert Camo", rarity = "common", cell = 3, stars = 2000 },
	{ id = "card_radar", kind = "card", name = "Radar", rarity = "rare", cell = 4, stars = 8000 },
	{ id = "card_hex", kind = "card", name = "Energy Shield", rarity = "rare", cell = 5, stars = 8000 },
	{ id = "card_ocean", kind = "card", name = "High Seas", rarity = "rare", cell = 6, stars = 10000 },
	{ id = "card_dawn", kind = "card", name = "Squadron at Dawn", rarity = "epic", cell = 7, stars = 20000 },
	{ id = "card_storm", kind = "card", name = "Storm", rarity = "epic", cell = 8, stars = 20000 },
	{ id = "card_aurora", kind = "card", name = "Northern Front", rarity = "epic", cell = 9, stars = 25000 },
	{ id = "card_lava", kind = "card", name = "Scorched Earth", rarity = "legendary", cell = 10, stars = 60000 },
	{ id = "card_champion", kind = "card", name = "Champion", rarity = "epic", cell = 12, wins = 10 },
	{ id = "card_marshal", kind = "card", name = "High Command", rarity = "legendary", cell = 13, points = 1250 },
	{ id = "card_gold", kind = "card", name = "Golden Age", rarity = "exclusive", cell = 11, product = "card_gold" },
	{ id = "card_galaxy", kind = "card", name = "Galaxy", rarity = "exclusive", cell = 14, product = "card_galaxy" },
	{ id = "card_crown", kind = "card", name = "Black Crown", rarity = "exclusive", cell = 15, product = "card_crown" },
	-- (la del pase VIP: no se vende suelta; con su propia hoja, que el atlas está lleno)
	{ id = "card_vip", kind = "card", name = "Crown Jewels", rarity = "exclusive", cell = 0, image = "rbxassetid://117105955535075", vip = true },

	{ id = "title_victor", kind = "title", name = "Victor", rarity = "common", wins = 1 },
	{ id = "title_strategist", kind = "title", name = "Strategist", rarity = "common", stars = 1000 },
	{ id = "title_ace", kind = "title", name = "Ace Pilot", rarity = "common", stars = 1500 },
	{ id = "title_veteran", kind = "title", name = "Veteran", rarity = "rare", played = 25 },
	{ id = "title_seawolf", kind = "title", name = "Sea Wolf", rarity = "rare", stars = 4000 },
	{ id = "title_ironfist", kind = "title", name = "Iron Fist", rarity = "rare", stars = 4000 },
	{ id = "title_unstoppable", kind = "title", name = "Unstoppable", rarity = "epic", wins = 10 },
	{ id = "title_warlord", kind = "title", name = "Warlord", rarity = "epic", stars = 10000 },
	{ id = "title_nightmare", kind = "title", name = "Nightmare", rarity = "epic", stars = 12000 },
	{ id = "title_legend", kind = "title", name = "Living Legend", rarity = "legendary", wins = 50 },
	{ id = "title_conqueror", kind = "title", name = "World Conqueror", rarity = "legendary", stars = 30000 },
	{ id = "title_emperor", kind = "title", name = "Emperor", rarity = "exclusive", product = "title_emperor" },
	{ id = "title_supreme", kind = "title", name = "Supreme Commander", rarity = "exclusive", product = "title_supreme" },
} :: { Item }

local by_id: { [string]: Item } = {}
for _, it in Cards.LIST do
	by_id[it.id] = it
	if it.stars ~= nil then
		it.product = it.id -- (lo que cuesta estrellas se puede pagar también con Robux)
	end
end

function Cards.item(id: any): Item?
	return if type(id) == "string" then by_id[id] else nil
end

--- ¿Le toca ya, sin pagar? `rec`: el historial online ({ wins, online, points }).
function Cards.earned(it: any, rec: any): boolean
	if it == nil then
		return false
	end
	if it.free then
		return true
	end
	if type(rec) ~= "table" then
		return false
	end
	return (it.wins ~= nil and (tonumber(rec.wins) or 0) >= it.wins)
		or (it.played ~= nil and (tonumber(rec.online) or 0) >= it.played)
		or (it.points ~= nil and (tonumber(rec.points) or 0) >= it.points)
end

--- El fondo que se ve con `id` puesto (el de serie si no hay ninguno).
function Cards.card(id: any): Item
	local it = Cards.item(id)
	return if it ~= nil and it.kind == "card" then it else by_id[Cards.DEFAULT]
end

--- La imagen de un fondo: el atlas o la suya.
function Cards.image(it: any): string
	return it.image or Cards.IMAGE
end

--- El trozo del atlas de un fondo para un hueco de proporción `aspect` (ancho / alto): el motivo está a
--- la derecha, así que se recorta por la izquierda, o por arriba y abajo si el hueco es más ancho.
function Cards.rect(it: any, aspect: number): (Vector2, Vector2)
	local w, h = Cards.CELL.X, Cards.CELL.Y
	local cw, ch = w, h
	if aspect < w / h then
		cw = math.floor(h * aspect)
	else
		ch = math.floor(w / aspect)
	end
	-- (un píxel hacia dentro: el fondo de al lado no asoma)
	local x = (it.cell % 2) * w + (w - cw)
	local y = (it.cell // 2) * h + (h - ch) // 2
	return Vector2.new(x + 1, y + 1), Vector2.new(cw - 2, ch - 2)
end

return Cards
