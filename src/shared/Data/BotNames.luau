--!strict
-- Names for the bot players (the AI commanders that fill a public match's empty slots): invented nicknames, in the
-- style of a display name. Every one has a space in it or an accent, which a Roblox username can't have, so none is
-- the username of a real account. Deterministic for a given random source; unique within one call's `taken` set.
local BotNames = {}

local NAMES = {
	"Leo", "Mateo", "Lucas", "Hugo", "Dani", "Álex", "Nico", "Marcos", "Pablo", "Izan", "Bruno", "Adri", "Sofi", "Lucía",
	"Vera", "Noa", "Carla", "Martina", "Emma", "Iris", "Max", "Finn", "Oliver", "Jake", "Ryan", "Ethan", "Liam", "Noah",
	"Mia", "Zoe", "Ruby", "Chloe", "Tom", "Sam", "Ben", "Theo", "João", "Luca", "Enzo", "Léo", "Jonas", "Mila",
}
local LETTERS = { "A", "B", "C", "D", "F", "G", "J", "L", "M", "P", "R", "S", "T", "V" }
local THINGS = {
	"waffle", "taco", "panda", "nacho", "croqueta", "pingu", "toast", "koala", "cookie", "gofre", "nugget", "pixel",
	"kiwi", "mango", "tostada", "pato", "noodle", "turtle", "potato", "gamba", "pickle", "bagel", "tortuga", "limón",
}
local BEFORE = { "el", "mr", "sr", "captain", "super", "lil", "big", "not a", "just a", "solo un", "gran", "don" }
local AFTER = { "pro", "time", "king", "gg", "team", "boss", "power", "master", "fan", "loco", "feliz", "veloz" }
local PHRASES = {
	"no me ataques", "dont attack me", "solo paso por aquí", "im new here", "one more game", "última y me voy", "ups perdón",
	"send help", "me voy a cenar", "lag again", "hoy sí gano", "gg wp", "modo tranquilo", "sleepy today", "mi primera vez",
	"please be nice",
}

--- A name from `rand` (a function returning [0, 1)).
function BotNames.one(rand: () -> number): string
	local function pick(list: { string }): string
		return list[math.floor(rand() * #list) + 1]
	end
	local function num(): string
		return tostring(math.floor(rand() * 98) + 2)
	end
	local function cased(s: string): string
		return if rand() < 0.5 then s else (string.gsub(s, "^%l", string.upper))
	end
	local style = rand()
	if style < 0.24 then
		return pick(NAMES) .. " " .. pick(LETTERS)
	elseif style < 0.46 then
		return pick(NAMES) .. " " .. num()
	elseif style < 0.66 then
		return cased(pick(BEFORE)) .. " " .. pick(THINGS)
	elseif style < 0.82 then
		return cased(pick(THINGS)) .. " " .. pick(AFTER)
	elseif style < 0.95 then
		return cased(pick(THINGS)) .. " " .. num()
	end
	return pick(PHRASES)
end

--- `n` distinct names not in `taken` (a set of names already used in the match; updated).
function BotNames.many(n: number, rand: () -> number, taken: { [string]: boolean }?): { string }
	local used = taken or {}
	local out = {}
	local guard = 0
	while #out < n and guard < n * 50 do
		guard += 1
		local name = BotNames.one(rand)
		if not used[name] then
			used[name] = true
			table.insert(out, name)
		end
	end
	-- the word lists are large; this never runs short in practice
	while #out < n do
		local name = "Player " .. tostring(#out + 1000)
		used[name] = true
		table.insert(out, name)
	end
	return out
end

return BotNames
