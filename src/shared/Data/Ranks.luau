--!strict
-- Los rangos de la partida clasificatoria. Un jugador tiene puntos (0 en adelante) y el rango sale de
-- ellos. Al acabar una clasificatoria los puntos suben o bajan según a cuántos rivales superó y lo
-- fuertes que eran (como el Elo): ganar a uno mejor da más que ganar a uno peor.
-- Los bots de relleno cuentan poco: sin rivales reales todo vale la mitad y no se pasa de Sergeant.

local Ranks = {}

Ranks.LIST = {
	{ name = "Recruit", from = 0, color = Color3.fromRGB(150, 160, 168) },
	{ name = "Corporal", from = 150, color = Color3.fromRGB(176, 128, 84) },
	{ name = "Sergeant", from = 350, color = Color3.fromRGB(196, 204, 214) },
	{ name = "Lieutenant", from = 600, color = Color3.fromRGB(96, 186, 140) },
	{ name = "Captain", from = 900, color = Color3.fromRGB(84, 160, 226) },
	{ name = "Colonel", from = 1250, color = Color3.fromRGB(160, 120, 232) },
	{ name = "General", from = 1650, color = Color3.fromRGB(232, 178, 74) },
	{ name = "Marshal", from = 2100, color = Color3.fromRGB(226, 78, 66) },
}

--- Partidas online jugadas antes de poder entrar en la clasificatoria.
Ranks.UNLOCK = 5
--- Puntos que se le suponen a un bot de relleno.
Ranks.BOT_POINTS = 300
--- Sin rivales reales no se sube más allá de estos puntos (el tope de Sergeant).
Ranks.BOT_CAP = 599
Ranks.K = 80
Ranks.WIN_BONUS = 15
Ranks.MAX_POINTS = 9999

--- El número de rango (1..8) de `points`.
function Ranks.index(points: any): number
	local p = tonumber(points) or 0
	local out = 1
	for i, r in Ranks.LIST do
		if p >= r.from then
			out = i
		end
	end
	return out
end

function Ranks.of(points: any): any
	return Ranks.LIST[Ranks.index(points)]
end

--- Avance dentro del rango (0..1) y los puntos del siguiente (nil en el último).
function Ranks.progress(points: any): (number, number?)
	local p = tonumber(points) or 0
	local i = Ranks.index(p)
	local nx = Ranks.LIST[i + 1]
	if nx == nil then
		return 1, nil
	end
	local a = Ranks.LIST[i].from
	return math.clamp((p - a) / (nx.from - a), 0, 1), nx.from
end

export type Rival = { points: number, score: number, bot: boolean }

--- Los puntos que gana (o pierde) quien tiene `mine` tras una clasificatoria. `rivals`: cada rival con
--- sus puntos y `score` 1 (superado), 0 (quedó por delante) o 0.5. Segundo valor: hubo rivales reales.
function Ranks.delta(mine: number, rivals: { Rival }, won: boolean): (number, boolean)
	local humans, bots = 0, 0
	for _, r in rivals do
		if r.bot then
			bots += 1
		else
			humans += 1
		end
	end
	if humans + bots == 0 then
		return 0, false
	end
	local sum, weight = 0.0, 0.0
	for _, r in rivals do
		-- (todos los bots juntos pesan como un rival real)
		local w = if r.bot then 1 / bots else 1
		local versus = if r.bot then Ranks.BOT_POINTS else r.points
		local expected = 1 / (1 + 10 ^ ((versus - mine) / 400))
		sum += w * (r.score - expected)
		weight += w
	end
	local real = humans > 0
	local d = (if real then Ranks.K else Ranks.K / 2) * sum / weight
	if won and real then
		d += Ranks.WIN_BONUS
	end
	if d < 0 and Ranks.index(mine) <= 2 then
		d *= 0.5
	end
	local after = math.clamp(math.floor(mine + d + 0.5), 0, Ranks.MAX_POINTS)
	if not real and after > mine then
		after = math.max(mine, math.min(after, Ranks.BOT_CAP))
	end
	return after - mine, real
end

return Ranks
