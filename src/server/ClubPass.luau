--!strict
-- El pase semanal (Data/Club): quién lo tiene en este servidor y lo que le toca. Cuándo se le acaba está en su registro
-- de compras (Purchases: `club_until`, guardado en la misma escritura que el recibo); aquí no se guarda nada. Mientras le
-- quede: la caja del día y el territorio del mes (Purchases.club_perks) al entrar, al comprarlo y en cuanto empieza cada
-- día UTC si sigue aquí; y +Club.STARS_BONUS en las estrellas de cada partida (Rewards: deps.club = ClubPass.active).
-- El cliente oye OP.CLUB: { left, given? }.
--
--   ClubPass.configure(deps)   { ends = fn(player) -> segundos unix? (0: no lo tiene; nil: aún no se sabe su registro),
--                                perks = fn(player, day, skin) -> given? (nil: no se ha podido guardar),
--                                send = fn(player, state), now = fn() -> segundos unix }
--   ClubPass.sync(player)      su registro acaba de llegar o de cambiar (yields)
--   ClubPass.active(player) -> boolean
--   ClubPass.state(player) -> { left }   lo que le queda (s); para un cliente que dice HELLO
--   ClubPass.tick()            una vez por minuto (yields)
--   ClubPass.release(player)   PlayerRemoving
local IS_ROBLOX = typeof(game) == "Instance"
local Club: any = if IS_ROBLOX
	then require((game :: any):GetService("ReplicatedStorage"):WaitForChild("Airfront").Data.Club)
	else require("../shared/Data/Club")

local ClubPass = {}

--- ends: cuándo se le acaba (0: no lo tiene); day: el día UTC ya dado en esta sesión; busy: dándoselo ahora mismo;
--- over: ya se le ha dicho que se acabó
type Entry = { ends: number, day: number?, busy: boolean?, over: boolean? }

local deps: { [string]: any } = {}
local entries: { [any]: Entry } = {}

function ClubPass.configure(d: { [string]: any })
	for k, v in d do
		deps[k] = v
	end
end

--- Pruebas: olvida a todos.
function ClubPass.reset()
	table.clear(entries)
end

local function now(): number
	return if deps.now then deps.now() else os.time()
end

local function send(player: any, state: any)
	if deps.send then
		pcall(deps.send, player, state)
	end
end

--- Lo de hoy, una vez al día (si no se pudo guardar, otra vez al siguiente tick).
local function perks(player: any, e: Entry)
	local t = now()
	local day = Club.day(t)
	if e.busy or e.ends <= t or e.day == day then
		return
	end
	e.busy = true
	local ok, given = pcall(deps.perks, player, day, Club.skin_for(t))
	e.busy = nil
	if ok and given ~= nil then
		e.day = day
		if next(given) ~= nil and entries[player] == e then
			send(player, { left = math.max(0, e.ends - now()), given = given })
		end
	end
end

function ClubPass.sync(player: any)
	local ends = deps.ends(player)
	if ends == nil then
		return
	end
	local e = entries[player]
	if e == nil then
		e = { ends = 0 }
		entries[player] = e
	end
	if e.ends ~= ends then
		e.ends, e.day, e.over = ends, nil, nil
		send(player, ClubPass.state(player))
	end
	perks(player, e)
end

function ClubPass.active(player: any): boolean
	local e = entries[player]
	return e ~= nil and e.ends > now()
end

function ClubPass.state(player: any): any
	local e = entries[player]
	return { left = if e ~= nil then math.max(0, e.ends - now()) else 0 }
end

function ClubPass.tick()
	for player, e in table.clone(entries) do
		if e.ends > now() then
			perks(player, e)
		elseif e.ends > 0 and not e.over then
			e.over = true
			send(player, { left = 0 })
		end
	end
end

function ClubPass.release(player: any)
	entries[player] = nil
end

return ClubPass
