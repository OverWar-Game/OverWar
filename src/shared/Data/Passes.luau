--!strict
-- El pase VIP (2026-12-25): un pase de Roblox, de un solo pago y para siempre. Da un territorio y una ficha que no
-- se consiguen de otra forma, y +VIP.STARS_BONUS de estrellas en cada partida. Nada que ayude a ganar la partida.
--
-- `id`: el del pase en el Creator Dashboard (Monetization -> Passes), creado el 2026-12-26. El juego solo lo ofrece y lo
-- nombra mientras esté a la venta (Data/OnSale).
-- El precio que se enseña es el que diga Roblox; `robux` es el previsto. server/Vip lo comprueba y da lo suyo.
local Passes = {}

Passes.VIP = {
	id = 2133441233,
	robux = 199,
	STARS_BONUS = 0.25,
	--- lo que se queda para siempre (Data/Catalog)
	items = { "land_vip", "card_vip" },
}

--- Lo que suman las estrellas de una partida (`total`, antes de Estrellas x2) con el VIP: QUANTUMs enteros.
function Passes.bonus(total: number, quantum: number): number
	local q = math.max(quantum, 1)
	return math.floor(math.max(total, 0) * Passes.VIP.STARS_BONUS / q) * q
end

return Passes
