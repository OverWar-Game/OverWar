--!strict
-- El pase VIP (Data/Passes): quién lo tiene en este servidor y lo que le toca. Roblox dice quién, al entrar y al
-- comprarlo aquí (MarketplaceService.PromptGamePassPurchaseFinished). Mientras lo tenga, +STARS_BONUS en las estrellas
-- de cada partida (Rewards: deps.vip = Vip.active); lo que se queda para siempre (VIP.items) se da solo si el pase es
-- suyo de verdad, no en una prueba gratuita. El cliente oye OP.VIP: { on }.
--
--   Vip.configure(deps)    { status = fn(player) -> (activo, suyo), give = fn(player, ids) -> guardado,
--                            send = fn(player, state), bought = fn(player)?, wait = fn(s)?, log? }
--   Vip.joined(player)     PlayerAdded (yields)
--   Vip.finished(player)   acaba de comprarlo aquí (yields)
--   Vip.active(player) -> boolean
--   Vip.state(player) -> { on }   para un cliente que dice HELLO
--   Vip.test(player) -> boolean   el dueño se lo pone y se lo quita para probarlo (yields)
--   Vip.tick()             una vez por minuto: lo que Roblox no contestó o no se guardó (yields)
--   Vip.release(player)    PlayerRemoving
local IS_ROBLOX = typeof(game) == "Instance"
local Passes: any = if IS_ROBLOX
	then require((game :: any):GetService("ReplicatedStorage"):WaitForChild("Airfront").Data.Passes)
	else require("../shared/Data/Passes")

local Vip = {}

Vip.ATTEMPTS = 3
Vip.WAIT_S = 2

--- on: lo tiene; done: Roblox contestó y sus cosas están guardadas
type Entry = { on: boolean, done: boolean, test: boolean? }

local deps: { [string]: any } = {}
local entries: { [any]: Entry } = {}

function Vip.configure(d: { [string]: any })
	for k, v in d do
		deps[k] = v
	end
end

--- Pruebas: olvida a todos.
function Vip.reset()
	table.clear(entries)
end

local function send(player: any)
	if deps.send then
		pcall(deps.send, player, Vip.state(player))
	end
end

--- Pregunta a Roblox y da lo que toque. `sure`: acaba de comprarlo aquí (Roblox puede tardar en decir que sí).
local function check(player: any, e: Entry, sure: boolean)
	for i = 1, Vip.ATTEMPTS do
		local ok, active, owned = pcall(deps.status, player)
		if entries[player] ~= e or e.test then
			return
		end
		if ok and type(active) == "boolean" and (active or not sure) then
			local was = e.on
			e.on = active
			if was ~= active then
				send(player)
			end
			e.done = not owned or deps.give(player, Passes.VIP.items) == true
			return
		end
		if i < Vip.ATTEMPTS and deps.wait then
			deps.wait(Vip.WAIT_S)
		end
	end
	if deps.log then
		deps.log("[Vip] no pass status for " .. tostring(player.UserId))
	end
end

local function entry(player: any): Entry
	local e = entries[player]
	if e == nil then
		e = { on = false, done = false }
		entries[player] = e
	end
	return e
end

function Vip.joined(player: any)
	if Passes.VIP.id ~= 0 then
		check(player, entry(player), false)
	end
end

function Vip.finished(player: any)
	if Passes.VIP.id == 0 then
		return
	end
	local e = entry(player)
	e.on, e.done = true, false
	send(player)
	if deps.bought then
		pcall(deps.bought, player)
	end
	check(player, e, true)
end

function Vip.active(player: any): boolean
	local e = entries[player]
	return e ~= nil and e.on
end

function Vip.state(player: any): any
	return { on = Vip.active(player) }
end

function Vip.test(player: any): boolean
	local e = entry(player)
	e.on = not e.on
	e.test, e.done = true, true
	send(player)
	if e.on then
		deps.give(player, Passes.VIP.items)
	end
	return e.on
end

function Vip.tick()
	if Passes.VIP.id == 0 then
		return
	end
	for player, e in table.clone(entries) do
		if not e.done then
			check(player, e, e.on)
		end
	end
end

function Vip.release(player: any)
	entries[player] = nil
end

return Vip
