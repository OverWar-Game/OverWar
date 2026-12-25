--!strict
-- Cómo van las tropas de quien lleva un fondo de territorio (2026-12-25): SkinTroops.of(state, dueño) -> nil (sin
-- fondo: del color del país) o { color, sheet? }.
--   color   el tono del fondo, para lo que se tiñe: las tropas de los fondos comunes y raros, las estelas...
--   sheet   la hoja con el dibujo entero (Assets/SkinSprites: épicos, legendarios y exclusivos), cuando ya ha cargado
-- Se pide la hoja de un fondo la primera vez que se ve a alguien con él.
local Airfront = game:GetService("ReplicatedStorage"):WaitForChild("Airfront")
local Cosmetics = require(Airfront:WaitForChild("Data"):WaitForChild("Cosmetics")) :: any
local SkinSprites = require(Airfront:WaitForChild("Assets"):WaitForChild("SkinSprites")) :: any
local AtlasReady = require(script.Parent:WaitForChild("AtlasReady")) :: any

local SkinTroops = {}

export type Look = { color: Color3, sheet: string? }

local looks: { [string]: Look | false } = {}

local function light(c: Color3): number
	return c.R * 0.3 + c.G * 0.59 + c.B * 0.11
end

--- El tono de un fondo: su suelo o, si es muy oscuro para verse sobre el mapa, su capa más clara.
local function tone_of(skin: any): Color3
	local best = Color3.fromHex(string.format("%06x", skin.ground))
	if light(best) >= 0.28 then
		return best
	end
	for _, l in skin.layers do
		if l.accent ~= nil then
			local c = Color3.fromHex(string.format("%06x", l.accent))
			if light(c) > light(best) then
				best = c
			end
		end
	end
	return best
end

function SkinTroops.of(state: any, owner: number): Look?
	local worn = state.cosmetics
	local c = if worn ~= nil then worn[owner] else nil
	local id = if c ~= nil then c.skin else nil
	if id == nil then
		return nil
	end
	local look = looks[id]
	if look == nil then
		local skin = Cosmetics.item(id)
		if skin == nil or skin.ground == nil then
			looks[id] = false
			return nil
		end
		local fresh: Look = { color = tone_of(skin) }
		looks[id] = fresh
		local sheet = SkinSprites.sheets[id]
		if sheet ~= nil then
			AtlasReady.watch(sheet, function()
				fresh.sheet = sheet
			end)
		end
		return fresh
	end
	return if look then look else nil
end

--- El color con el que se tiñe algo de `owner`: el de su fondo o el de su país.
function SkinTroops.color(state: any, owner: number): Color3
	local look = SkinTroops.of(state, owner)
	return if look ~= nil then look.color else state:owner_color(owner)
end

return SkinTroops
