--!strict
-- ¿Se ofrecen ahora el pack de iniciación, el pase VIP y el pase semanal? Solo mientras Roblox diga que están a la venta:
-- se encienden y se apagan en el Creator Dashboard, sin publicar el juego. Quien ya los compró los conserva igual.
-- El servidor lo pregunta al arrancar y cada ASK_S (ServerMain) y lo apunta en la carpeta Airfront de ReplicatedStorage,
-- que lo lleva a los clientes. Hasta que Roblox contesta, no se ofrecen.
--
--   OnSale.get(kind) -> boolean     "starter" | "vip" | "club"
--   OnSale.ask(info) -> boolean     (servidor; yields) info = fn(id, es_pase) -> lo que dice MarketplaceService:GetProductInfoAsync;
--                                   true si algo ha cambiado
--   OnSale.set(kind, on)            (servidor, pruebas)
local IS_ROBLOX = typeof(game) == "Instance"
local Products: any = if IS_ROBLOX then require((script :: any).Parent.Products) else (require :: any)("./Products")
local Passes: any = if IS_ROBLOX then require((script :: any).Parent.Passes) else (require :: any)("./Passes")

local OnSale = {}

OnSale.ASK_S = 120

local ids: { [string]: number } = {
	starter = Products.starter_pack.id,
	vip = Passes.VIP.id,
	club = Products.club_week.id,
}
local root: any = if IS_ROBLOX then (script :: any).Parent.Parent else nil
local known: { [string]: boolean } = {}

function OnSale.get(kind: string): boolean
	if (ids[kind] or 0) == 0 then
		return false
	end
	return (if root ~= nil then root:GetAttribute("OnSale_" .. kind) else known[kind]) == true
end

function OnSale.set(kind: string, on: boolean)
	known[kind] = on
	if root ~= nil then
		root:SetAttribute("OnSale_" .. kind, on)
	end
end

function OnSale.ask(info: (number, boolean) -> any): boolean
	local moved = false
	for kind, id in ids do
		if id ~= 0 then
			local ok, r = pcall(info, id, kind == "vip")
			-- (si no contesta, se queda como estaba)
			if ok and type(r) == "table" and type(r.IsForSale) == "boolean" and r.IsForSale ~= OnSale.get(kind) then
				OnSale.set(kind, r.IsForSale)
				moved = true
			end
		end
	end
	return moved
end

return OnSale
