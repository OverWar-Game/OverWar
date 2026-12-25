--!strict
-- El premio de las presas del lobby (shared/Data/Prey): unas pocas estrellas, con tope por hora.
--   Prey.hit(player, kind) -> (stars, wait)   lo que se paga ahora (0 = nada) y los segundos sin
--                                             presas si ya ha llegado al tope de la hora
--   Prey.release(player)                      PlayerRemoving
local IS_ROBLOX = typeof(game) == "Instance"
local Data: any = if IS_ROBLOX
	then require((game :: any):GetService("ReplicatedStorage"):WaitForChild("Airfront").Data.Prey)
	else require("../shared/Data/Prey")

local Prey = {}

type Seat = { since: number, paid: number, last: number, gold: number }
local seats: { [any]: Seat } = {}

function Prey.hit(player: any, kind: any, now: number?): (number, number)
	local k = if type(kind) == "string" then Data.KINDS[kind] else nil
	if k == nil then
		return 0, 0
	end
	local t = now or os.clock()
	local s = seats[player]
	if s == nil then
		s = { since = t, paid = 0, last = -1e9, gold = -1e9 }
		seats[player] = s
	end
	if t - s.since >= 3600 then
		s.since, s.paid = t, 0
	end
	if t - s.last < Data.PAY_GAP_S then
		return 0, 0
	end
	local n = k.stars
	if kind == "gold" then
		if t - s.gold < Data.GOLD_GAP_S - 5 then
			n = Data.KINDS.plane.stars
		else
			s.gold = t
		end
	end
	n = math.min(n, Data.HOUR_CAP - s.paid)
	s.last = t
	s.paid += n
	return n, if s.paid >= Data.HOUR_CAP then math.ceil(s.since + 3600 - t) else 0
end

function Prey.release(player: any)
	seats[player] = nil
end

return Prey
