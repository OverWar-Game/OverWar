--!nonstrict
-- The countries of a map, for matches where each player plays as one (Sim.pick_country). A map's
-- nations may be regions ("Texas", "Nebraska"; "Alaska" beside the United States): here each flag is one
-- country, under the country's name, from the nation called like it or else from the most central of its
-- regions. Maps of a few flags (the United States, Antarctica, Oceania) stay as they are: states against states.
-- The Sim and the clients' list both read it, so owner ids 1..n are the same everywhere.
local Flags = require("../Assets/Flags")

local Countries = {}

--- Flags with fewer different ones than this on a map: its nations stay as they are.
Countries.MIN_FLAGS = 7
--- Names that differ from Assets/Flags' own.
Countries.NAMES = {
	us = "United States",
	cd = "DR Congo",
	cg = "Congo",
	ci = "Ivory Coast",
	cz = "Czechia",
} :: { [string]: string }

for _, f in Flags.flags do
	Countries.NAMES[f.code] = Countries.NAMES[f.code] or f.name
end

function Countries.of(nations: { any }): { any }
	local groups, order = {}, {}
	for _, nd in nations do
		local code = string.lower(tostring(nd.flag or nd.name))
		if code == "california" then
			code = "us" -- (the one region with a flag of its own)
		end
		if groups[code] == nil then
			groups[code] = {}
			table.insert(order, code)
		end
		table.insert(groups[code], nd)
	end
	if #order < Countries.MIN_FLAGS then
		return nations
	end
	local out = {}
	for _, code in order do
		local list = groups[code]
		local name = Countries.NAMES[code]
		local pick = nil
		local cx, cy = 0, 0
		for _, nd in list do
			if nd.name == name then
				pick = nd
			end
			cx += (tonumber(nd.x) or 0) / #list
			cy += (tonumber(nd.y) or 0) / #list
		end
		if pick == nil then
			local bd = math.huge
			for _, nd in list do
				local dx, dy = (tonumber(nd.x) or 0) - cx, (tonumber(nd.y) or 0) - cy
				local d = dx * dx + dy * dy
				if (tonumber(nd.tile) or -1) >= 0 and d < bd then
					pick, bd = nd, d
				end
			end
			pick = pick or list[1]
		end
		local c = table.clone(pick)
		c.name = name or pick.name
		table.insert(out, c)
	end
	return out
end

return Countries
