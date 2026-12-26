--!strict
-- El pase semanal (2026-12-26; por dentro, "club"): un producto de Robux que da DAYS días de ventajas. No se renueva
-- solo y es acumulable: cada compra suma otros DAYS días a los que queden (Purchases.grant). Mientras dura
-- (server/Club):
--   * una caja de campaña cada día UTC que se juega (Purchases.club_perks); donde Roblox restringe los objetos al azar
--     de pago (PolicyService), DAILY_STARS estrellas;
--   * +STARS_BONUS en las estrellas de cada partida, además de Estrellas x2 (server/Rewards: la línea "club");
--   * el territorio del mes (SKINS; Data/Lands con `club`), suyo para siempre.
local IS_ROBLOX = typeof(game) == "Instance"
local OnSale: any = if IS_ROBLOX then require((script :: any).Parent.OnSale) else (require :: any)("./OnSale")

local Club = {}

--- Su producto (Data/Products): el juego solo lo ofrece y lo nombra mientras esté a la venta (Data/OnSale).
Club.PRODUCT = "club_week"
Club.DAYS = 7
Club.DAY_S = 86400
--- La caja de cada día (Data/Crates) y lo que se da en su lugar donde no puede haber cajas (su precio).
Club.CRATE = "campaign"
Club.DAILY_STARS = 3500
Club.STARS_BONUS = 0.5
--- El territorio de cada mes ("AAAA-MM", UTC, del más antiguo al más nuevo). Un mes sin el suyo repite el último: hay
--- que añadir los siguientes (arte/territorios.py) antes de que se acaben.
Club.SKINS = {
	{ month = "2026-12", skin = "land_club_aurora" },
	{ month = "2027-01", skin = "land_club_fireworks" },
	{ month = "2027-02", skin = "land_club_scales" },
	{ month = "2027-03", skin = "land_club_jade" },
	{ month = "2027-04", skin = "land_club_blossom" },
	{ month = "2027-05", skin = "land_club_neon" },
} :: { any }

--- ¿Se puede comprar ahora mismo?
function Club.exists(): boolean
	return OnSale.get("club")
end

--- Cuándo acaba el pase (segundos unix) si se compran `n` semanas en `t`, y antes acababa en `ends`.
function Club.extend(ends: number?, t: number, n: number): number
	return math.max(ends or 0, t) + n * Club.DAYS * Club.DAY_S
end

--- The UTC day number of unix time `t`.
function Club.day(t: number): number
	return math.floor(t / Club.DAY_S)
end

--- El territorio del mes de `t` (segundos unix).
function Club.skin_for(t: number): string?
	local month = os.date("!%Y-%m", math.floor(t)) :: string
	local skin = nil
	for _, s in Club.SKINS do
		if s.month <= month then
			skin = s.skin
		end
	end
	return skin or (if #Club.SKINS > 0 then Club.SKINS[1].skin else nil)
end

--- What a match's Stars gain (`total` before 2x Stars) with the pass: whole QUANTUMs.
function Club.bonus(total: number, quantum: number): number
	local q = math.max(quantum, 1)
	return math.floor(math.max(total, 0) * Club.STARS_BONUS / q) * q
end

--- Lo que queda, en una línea: días y, el último día, horas.
function Club.left_text(s: number): string
	if s > Club.DAY_S then
		return string.format("%d days left", math.ceil(s / Club.DAY_S))
	elseif s > 3600 then
		return string.format("%d hours left", math.ceil(s / 3600))
	end
	return "Less than 1 hour left"
end

return Club
