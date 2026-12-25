--!strict
-- Las cajas (2026-12-24): se abren con estrellas o con Robux (`product`, Data/Products); la exclusiva (sin
-- `stars`), solo con Robux. Dentro sale algo de la tienda (Data/Catalog) que el jugador aún no tiene: nunca repite.
-- Primero sale la rareza según `odds` (en %), luego la clase (territorio, bandera, ficha o letrero, a partes iguales)
-- y luego la cosa. Las probabilidades se ven siempre antes de pagar: por rareza en la caja (Crates.odds: cuando ya se
-- tiene todo lo de una rareza, su parte se reparte entre las demás) y de cada cosa en "Detalles" (Crates.table).
-- Donde Roblox restringe los objetos al azar de pago (PolicyService) no se abren ni se venden.
local IS_ROBLOX = typeof(game) == "Instance"
local Catalog: any = if IS_ROBLOX then require((script :: any).Parent.Catalog) else require("./Catalog")

local Crates = {}

Crates.ORDER = { "common", "rare", "epic", "legendary", "exclusive" }

Crates.LIST = {
	{ id = "campaign", name = "Campaign Crate", stars = 3500, product = "crate_campaign", odds = { common = 70, rare = 24, epic = 5.5, legendary = 0.5 } },
	{ id = "elite", name = "Elite Crate", stars = 12000, product = "crate_elite", odds = { rare = 75, epic = 22, legendary = 3 } },
	{ id = "command", name = "High Command Crate", stars = 30000, product = "crate_command", odds = { epic = 80, legendary = 20 } },
	{ id = "overwar", name = "OverWar Crate", product = "crate_overwar", odds = { legendary = 60, exclusive = 40 } },
} :: { any }

function Crates.item(id: any): any
	for _, c in Crates.LIST do
		if c.id == id then
			return c
		end
	end
	return nil
end

--- La apertura pagada con Robux de una caja: su crédito en el registro de compras (server/Purchases).
function Crates.credit(crate: any): string
	return "crate:" .. crate.id
end

--- Lo que aún le puede salir de una rareza, por clases: { { cosas de una clase } }. Lo que solo se gana jugando no sale.
local function pools(rarity: string, owned: any): { { any } }
	local out = {}
	for _, kind in Catalog.KINDS do
		local list = {}
		for _, it in Catalog.list(kind) do
			if it.rarity == rarity and (it.stars ~= nil or it.product ~= nil) and not owned[it.id] then
				table.insert(list, it)
			end
		end
		if #list > 0 then
			table.insert(out, list)
		end
	end
	return out
end

--- Las probabilidades de este jugador: { { rarity, odds (0..1) } } de las rarezas de la caja; vacío si ya tiene
--- todo lo que puede salir en ella.
function Crates.odds(crate: any, owned: any): { any }
	local out, total = {}, 0
	for _, r in Crates.ORDER do
		local p = crate.odds[r]
		if p ~= nil and #pools(r, owned) > 0 then
			table.insert(out, { rarity = r, odds = p })
			total += p
		end
	end
	for _, e in out do
		e.odds /= total
	end
	return out
end

--- Lo mismo, cosa a cosa: { { rarity, odds, kinds = { { kind, each (la de cada una), items } } } }.
function Crates.table(crate: any, owned: any): { any }
	local out = Crates.odds(crate, owned)
	for _, e in out do
		local kinds = pools(e.rarity, owned)
		e.kinds = {}
		for _, list in kinds do
			table.insert(e.kinds, { kind = list[1].kind, each = e.odds / #kinds / #list, items = list })
		end
	end
	return out
end

--- Lo que sale: una cosa que no tiene, o nil si ya lo tiene todo. a, b, c: azar en [0, 1).
function Crates.roll(crate: any, owned: any, a: number, b: number, c: number): any
	local odds = Crates.odds(crate, owned)
	if #odds == 0 then
		return nil
	end
	local pick = odds[#odds]
	for _, e in odds do
		if a < e.odds then
			pick = e
			break
		end
		a -= e.odds
	end
	local kinds = pools(pick.rarity, owned)
	local list = kinds[math.min(math.floor(b * #kinds) + 1, #kinds)]
	return list[math.min(math.floor(c * #list) + 1, #list)]
end

return Crates
