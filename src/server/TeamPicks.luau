--!strict
-- Elegir con quién vas en una partida por equipos (2026-12-25): en la sala de espera cada uno toca la ficha de
-- quien quiere en su equipo, o "Aleatorio". Al empezar, los votos hacen los grupos que Teams.assign reparte enteros:
-- primero quienes se han elegido el uno al otro, luego los amigos de Roblox del elegido, luego los demás por orden de
-- voto, hasta llenar el equipo. Quien vino en un grupo y no ha votado sigue con su grupo.
--   TeamPicks.groups(gente, plazas) -> { [id] = grupo }   (sin grupo: al equipo que toque)
--   gente = { { id, uid, want? (uid | "any"), at? (cuándo votó), party?, friend? (es amigo de Roblox de `want`) } }
local TeamPicks = {}

export type Person = { id: number, uid: number, want: any, at: number?, party: string?, friend: boolean? }

function TeamPicks.groups(people: { Person }, size: number): { [number]: string }
	local by_uid: { [number]: Person } = {}
	local root: { [Person]: Person } = {}
	local count: { [Person]: number } = {}
	for _, p in people do
		by_uid[p.uid] = p
		root[p] = p
		count[p] = 1
	end
	local function top(p: Person): Person
		while root[p] ~= p do
			p = root[p]
		end
		return p
	end
	local function join(a: Person, b: Person)
		local ra, rb = top(a), top(b)
		if ra ~= rb and count[ra] + count[rb] <= size then
			root[rb] = ra
			count[ra] += count[rb]
		end
	end
	local votes = {}
	for i, p in people do
		local other = if type(p.want) == "number" then by_uid[p.want] else nil
		if other ~= nil and other ~= p then
			local rank = if other.want == p.uid then 0 elseif p.friend then 1 else 2
			table.insert(votes, { p = p, other = other, rank = rank, at = p.at or 0, i = i })
		end
	end
	table.sort(votes, function(a, b): boolean
		if a.rank ~= b.rank then
			return a.rank < b.rank
		elseif a.at ~= b.at then
			return a.at < b.at
		end
		return a.i < b.i
	end)
	for _, v in votes do
		join(v.p, v.other)
	end
	local first: { [string]: Person } = {}
	for _, p in people do
		if p.party ~= nil and p.want == nil then
			local f = first[p.party]
			if f == nil then
				first[p.party] = p
			else
				join(f, p)
			end
		end
	end
	local out: { [number]: string } = {}
	for _, p in people do
		local r = top(p)
		if count[r] > 1 then
			out[p.id] = "pick" .. r.id
		end
	end
	return out
end

return TeamPicks
