--!strict
-- Las órdenes del panel de pruebas del dueño (UI/OwnerPanel) dentro de una partida: OwnerCmds.apply(sim, yo, orden,
-- valor) cambia el Sim y devuelve lo que ha hecho, en una frase. Online lo aplica el servidor, que comprueba que quien
-- lo pide es el dueño (ServerMain, OP.OWNER_CMD); en solitario el Sim es del propio dispositivo y lo aplica el cliente
-- cuando el servidor le ha dicho que sí. Las de la cuenta (estrellas, tienda, cajas) están en server/Purchases.owner.
local Defs = require("./Defs") :: any
local War = require("./War") :: any

local OwnerCmds = {}

--- Las que cambian la partida (las demás son de la cuenta).
OwnerCmds.MATCH = {
	gold = true,
	troops = true,
	perks = true,
	arsenal = true,
	build = true,
	shield = true,
	conquer = true,
	region = true,
	win = true,
	speed = true,
}

--- Cuánto dura "nadie puede atacarme", en tics (5 minutos).
OwnerCmds.SHIELD_TICKS = 3000

local function nearest(sim: any, me: number): number
	local home = sim.o_spawn_tile[me]
	local near, d0 = 0, math.huge
	for id = 1, sim.owner_total do
		if id ~= me and sim.o_alive[id] == 1 and sim.o_kind[id] ~= Defs.KIND_TRIBE and sim.o_spawn_tile[id] >= 0 and not sim:allied(me, id) then
			local d = sim.range_d2(home, sim.o_spawn_tile[id])
			if d < d0 then
				near, d0 = id, d
			end
		end
	end
	return near
end

--- Da a `me` la región de su capital.
local function region(sim: any, me: number): boolean
	local G = sim.regions
	if G == nil then
		return false
	end
	local home = sim.o_spawn_tile[me]
	local mine, best = nil, math.huge
	for i = 0, G.n - 1 do
		local d = sim.range_d2(home, buffer.readi32(G.tiles, i * 4))
		if d < best then
			best, mine = d, buffer.readu8(G.region, i)
		end
	end
	local step = War.REGION_STEP
	for i = 0, G.n - 1 do
		if buffer.readu8(G.region, i) == mine then
			local t = buffer.readi32(G.tiles, i * 4)
			for dy = -step // 2, step // 2 do
				for dx = -step // 2, step // 2 do
					local x, y = t % sim.W + dx, t // sim.W + dy
					if x >= 0 and x < sim.W and y >= 0 and y < sim.H and buffer.readu8(sim.land, y * sim.W + x) == 1 then
						sim:set_owner(y * sim.W + x, me)
					end
				end
			end
		end
	end
	return true
end

function OwnerCmds.apply(sim: any, me: number, name: string, value: any): string
	if sim.phase ~= Defs.PHASE_PLAYING or (sim.o_alive[me] or 0) == 0 then
		return "Espera a que empiece la partida (y a tener tierra)."
	end
	local n = tonumber(value) or 0
	if n ~= n then
		n = 0
	end
	if name == "gold" then
		local add = math.clamp(math.floor(n), -1e12, 1e12)
		sim.o_gold[me] = math.clamp(sim.o_gold[me] + add, 0, 1e13)
		return "Dinero añadido."
	elseif name == "troops" then
		sim:give_troops(me, math.max(0, sim.o_cap[me] - sim.o_troops[me]), sim.o_ft[me], sim.o_fa[me])
		return "Tropas al máximo."
	elseif name == "perks" then
		for _, p in War.PERK do
			sim:give_perk(me, p)
		end
		-- (and nothing left on the bench)
		sim.o_rperk[me], sim.o_rnext[me], sim.o_rwork[me] = -1, -1, 0.0
		return "Todas las mejoras investigadas."
	elseif name == "arsenal" then
		sim:set_unlocks(me, Defs.UNLOCK_ALL)
		return "Arsenal completo en esta partida."
	elseif name == "build" then
		local count = 0
		for _, s in sim.structs do
			if s.owner == me and not s.active and s.active_tick > sim.tick + 1 then
				s.active_tick = sim.tick + 1
				count += 1
			end
		end
		return if count == 0 then "No hay nada en obras." else "Obras terminadas: " .. count
	elseif name == "shield" then
		-- (con la protección del comienzo aún puesta, la alarga)
		local on = sim.o_shield_until[me] - sim.tick <= 400
		sim.o_shield_until[me] = if on then sim.tick + OwnerCmds.SHIELD_TICKS else 0
		return if on then "Nadie puede atacarte durante 5 minutos (ni tú a jugadores reales)." else "Protección quitada."
	elseif name == "conquer" then
		local near = nearest(sim, me)
		if near == 0 then
			return "No queda ningún rival."
		end
		local who = tostring(sim.o_name[near])
		sim:_annex(near, me)
		sim:_eliminate(near, me)
		return "Conquistado: " .. who
	elseif name == "region" then
		return if region(sim, me) then "Tu región es tuya entera." else "Este mapa no tiene regiones."
	elseif name == "win" then
		sim:_game_over(me, Defs.OVER_DOMINATION, sim.o_team[me])
		return "Partida ganada."
	end
	return "Esa orden no existe."
end

return OwnerCmds
