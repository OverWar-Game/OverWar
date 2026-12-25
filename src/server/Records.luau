--!strict
-- El historial online de cada jugador: victorias, partidas jugadas y puntos de clasificatoria.
-- Va en la sección "record" de sus ajustes (SettingsStore); solo el servidor la escribe.

local Ranks = require(game:GetService("ReplicatedStorage"):WaitForChild("Airfront").Data.Ranks)
local RunService = game:GetService("RunService")

local SettingsStore = require("./SettingsStore") :: any

local Records = {}

Records.SECTION = "record"

export type Record = { w: number, o: number, p: number, r: number }

-- (Studio y las cargas fallidas: el historial vive solo en memoria)
local memory: { [any]: Record } = setmetatable({}, { __mode = "k" }) :: any
local send: (player: any, payload: any) -> () = function() end

function Records.configure(d: { send: (any, any) -> () })
	send = d.send
end

local function int(v: any): number
	local n = tonumber(v)
	return if n ~= nil and n == n then math.clamp(math.floor(n), 0, 1e7) else 0
end

function Records.get(player: any): Record
	local m = memory[player]
	if m ~= nil then
		return table.clone(m)
	end
	local data = SettingsStore.peek(player)
	local s = if type(data) == "table" then data[Records.SECTION] else nil
	if type(s) ~= "table" then
		s = {}
	end
	local out = { w = int(s.w), o = int(s.o), p = math.min(int(s.p), Ranks.MAX_POINTS), r = int(s.r) }
	if RunService:IsStudio() then
		-- pruebas en Studio: atributos de Workspace para ver la tarjeta del mejor jugador y los rangos
		out.w = int(workspace:GetAttribute("AF_DEV_WINS") or out.w)
		out.p = math.min(int(workspace:GetAttribute("AF_DEV_POINTS") or out.p), Ranks.MAX_POINTS)
	end
	return out
end

--- ¿Puede entrar ya en la clasificatoria?
function Records.unlocked(player: any): boolean
	return Records.get(player).o >= Ranks.UNLOCK
end

function Records.payload(player: any): { [string]: any }
	local r = Records.get(player)
	return { wins = r.w, online = r.o, points = r.p, ranked = r.r }
end

--- El resultado de una partida pública (MatchServer: deps.on_result), una vez por partida.
function Records.settle(player: any, result: any, extra: any)
	if type(result) ~= "table" or type(extra) ~= "table" or extra.private == true or result.spawned ~= true then
		return
	end
	-- (una segunda vida, tras tomar otra nación, no es otra partida; pero su victoria cuenta)
	local r = Records.get(player)
	local won = result.won == true
	if extra.again ~= true then
		r.o += 1
	end
	if won then
		r.w += 1
	end
	local delta, real = nil, false
	if extra.ranked == true and extra.again ~= true then
		local d, human = Ranks.delta(r.p, extra.rivals or {}, won)
		delta, real = d, human
		r.p = math.clamp(r.p + d, 0, Ranks.MAX_POINTS)
		r.r += 1
	end
	if RunService:IsStudio() or SettingsStore.load_failed(player) then
		memory[player] = r
	else
		SettingsStore.set(player, Records.SECTION, { w = r.w, o = r.o, p = r.p, r = r.r })
	end
	local p = Records.payload(player)
	p.delta = delta
	p.real = real
	send(player, p)
end

return Records
