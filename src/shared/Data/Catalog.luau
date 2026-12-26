--!strict
-- El catálogo de la tienda (2026-12-24): todo lo que se lleva puesto, venga de donde venga.
--   skin   fondo de tu territorio (Data/Lands)        flag    bandera (Assets/Flags, Assets/WarFlags)
--   card   fondo de tu ficha (Data/Cards)             title   letrero de tu ficha (Data/Cards)
-- Cada cosa: { id, kind, name, rarity } y cómo se consigue: `stars` (estrellas), `product` (Robux, Data/Products),
-- `wins` / `played` / `points` (jugando) o `free`. Lo exclusivo, solo con Robux; lo demás que se vende, con lo que se
-- quiera de las dos (las banderas de los países, solo con estrellas). Precios: una partida normal da unas 1.000
-- estrellas; cada Robux equivale a unas 300.
local IS_ROBLOX = typeof(game) == "Instance"
local Cosmetics: any = if IS_ROBLOX then require((script :: any).Parent.Cosmetics) else require("./Cosmetics")
local OnSale: any = if IS_ROBLOX then require((script :: any).Parent.OnSale) else require("./OnSale")
local Club: any = if IS_ROBLOX then require((script :: any).Parent.Club) else require("./Club")
local Cards: any = if IS_ROBLOX then require((script :: any).Parent.Cards) else require("./Cards")

local Catalog = {}

Catalog.KINDS = { "skin", "flag", "card", "title" }
Catalog.RARITIES = Cards.RARITIES

local lists: { [string]: { any } } = { skin = {}, flag = {}, card = {}, title = {} }
for _, src in { Cosmetics.all(), Cards.LIST } do
	for _, it in src do
		table.insert(lists[it.kind], it)
	end
end

function Catalog.item(id: any): any
	return Cosmetics.item(id) or Cards.item(id)
end

--- Todo lo de una clase, en el orden de la tienda (de lo más corriente a lo más raro; las banderas de
--- guerra antes que las de los países).
function Catalog.list(kind: string): { any }
	return lists[kind]
end

--- ¿Es suya? `owned`: su registro de compras; `rec`: su historial online (lo que se gana jugando).
function Catalog.has(it: any, owned: any, rec: any): boolean
	return owned[it.id] == true or Cards.earned(it, rec)
end

--- ¿Se enseña en la tienda y en "Tu ficha"? Lo del pase VIP (`vip`) y lo del pase semanal (`club`) solo se da con
--- ellos: se ve si ya es suyo o si ahora mismo se puede conseguir (el pase está a la venta; del semanal, el territorio de este mes).
function Catalog.shown(it: any, owned: any): boolean
	if not (it.vip or it.club) or owned[it.id] == true then
		return true
	end
	if it.vip then
		return OnSale.get("vip")
	end
	return Club.exists() and Club.skin_for(os.time()) == it.id
end

Catalog.DAY_S = 86400

--- Lo destacado del día (UTC): { grande, y 4 más }, lo mismo para todos. Solo cosas a la venta con estrellas y
--- vistosas; rota sola con la fecha, sin rebajas ni cuentas atrás falsas: todo sigue siempre en su pestaña.
function Catalog.featured(day: number): { any }
	local function good(kind: string): { any }
		local out = {}
		for _, it in lists[kind] do
			if it.stars ~= nil and it.rarity ~= "common" then
				table.insert(out, it)
			end
		end
		return out
	end
	local skins, flags, cards, titles = good("skin"), good("flag"), good("card"), good("title")
	local rare = {}
	for _, it in skins do
		if Cards.RARITIES[it.rarity].order >= 3 then
			table.insert(rare, it)
		end
	end
	local hero = rare[day % #rare + 1]
	local second = skins[(day * 3 + 1) % #skins + 1]
	if second == hero then
		second = skins[(day * 3 + 2) % #skins + 1]
	end
	return {
		hero,
		second,
		flags[day % #flags + 1],
		cards[(day * 2) % #cards + 1],
		titles[(day * 2 + 1) % #titles + 1],
	}
end

return Catalog
