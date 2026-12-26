--!native
-- The army rules of Dominio Global: soldiers, tanks and planes (each tier dearer and stronger than the one
-- before), the barracks' areas, trenches, espionage, the upgrade tree, revenge, continents and secret
-- missions. Constants and pure functions only, shared by the Sim (SimWar) and the client's UI.

local Defs = require("./Defs")
local Coop = require("../Net/Coop")

local War = {}

-- ---------------------------------------------------------------------------------------------
-- Troop types
-- ---------------------------------------------------------------------------------------------
War.SOLDIERS = 0
War.TANKS = 1
War.PLANES = 2
--- What one troop of each tier is worth in a fight: a tank fights and lasts like two and a half
--- soldiers, a plane like four and a half (2 and 3.5 until 2026-12-23: the tiers felt too much alike).
War.POWER = { [0] = 1.0, 2.5, 4.5 }
--- The barracks of each type (index War.SOLDIERS...).
War.BARRACKS = { [0] = Defs.S_CITY, Defs.S_TANKS, Defs.S_AIRBASE }
War.IS_BARRACKS = { [Defs.S_CITY] = true, [Defs.S_TANKS] = true, [Defs.S_AIRBASE] = true }
--- Troops of its type each barracks level makes room for.
War.BARRACKS_TROOPS = { [0] = 250000.0, 170000.0, 120000.0 }
--- Land holds soldiers only: this x (tiles^0.6 x 1000 + 50000).
War.LAND_TROOPS = 1.5
--- Troops over their type's room leave at this share of the excess per tick.
War.OVER_DECAY = 0.003

--- Fighting power per troop of an army with tank share `ft` and plane share `fa`. `air`: the upgrade's
--- multiplier on planes.
function War.eff(ft: number, fa: number, air: number?): number
	return 1.0 - ft - fa + 2.5 * ft + 4.5 * fa * (air or 1.0)
end

--- Terrain by type: multipliers of the losses (mag) and of the time per tile, terrain code * 3 + type.
--- Planes ignore the ground (their numbers undo Rules.ATTACK_MAG / ATTACK_TILE_COST).
War.TERRAIN_LOSS = {} :: { [number]: number }
War.TERRAIN_TIME = {} :: { [number]: number }
do
	local loss = { [2] = { 1.0, 0.9, 1.0 }, [3] = { 0.95, 1.1, 0.8 }, [4] = { 0.85, 1.4, 0.667 } }
	local time = { [2] = { 1.0, 0.8, 1.0 }, [3] = { 1.0, 1.1, 0.825 }, [4] = { 0.9, 1.5, 0.66 } }
	loss[5], time[5] = loss[3], time[3]
	for tt = 0, 6 do
		for k = 1, 3 do
			War.TERRAIN_LOSS[tt * 3 + k - 1] = (loss[tt] or loss[2])[k]
			War.TERRAIN_TIME[tt * 3 + k - 1] = (time[tt] or time[2])[k]
		end
	end
end

--- Time per tile by relative strength (defender / attacker): evenly matched armies advance at 1, one much
--- stronger over three times as fast, one much weaker hardly at all.
War.FASTEST = 0.3
function War.advance_cost(ratio: number): number
	local c = if ratio < War.FASTEST then War.FASTEST elseif ratio > 7.5 then 7.5 else ratio
	local r20 = ratio / 20.0
	return if r20 < 1.0 then c elseif r20 > 50.0 then c * 50.0 else c * r20
end

--- A war between players or nations takes this many times longer per tile than it used to (2026-12-23:
--- 1.8 spent a whole attack in 3 s, too fast to see or answer), and one against a tribe.
War.PACE = 4.5
War.PACE_TRIBE = 1.8
--- Attacker losses by relative strength (defender / attacker), clamped; tribes keep the old floor.
War.LOSS_MIN = 0.25
War.LOSS_MAX = 3.0
War.LOSS_MIN_TRIBE = 0.6
--- The defender's losses follow the attacker's relative strength, clamped.
War.DEF_LOSS_MIN = 0.5
War.DEF_LOSS_MAX = 2.5

--- An army's mix as one small number: tanks and planes in quarters (shown on the frontier).
function War.mix_code(ft: number, fa: number): number
	local t = math.floor(ft * 4 + 0.5)
	local a = math.floor(fa * 4 + 0.5)
	if t + a > 4 then
		if ft > fa then
			a = 4 - t
		else
			t = 4 - a
		end
	end
	return t * 5 + a
end

--- Quarters of soldiers, tanks and planes of a mix_code().
function War.mix_parts(code: number): (number, number, number)
	local t = code // 5
	local a = code % 5
	return 4 - t - a, t, a
end

--- A custom attack split on the wire: three percentages (0..100) in one integer.
function War.pack_split(s: number, t: number, a: number): number
	local function p(x: number): number
		return math.clamp(math.floor(x * 100 + 0.5), 0, 100)
	end
	return 1 + p(s) + p(t) * 101 + p(a) * 10201
end

--- (soldiers, tanks, planes) shares 0..1 of a packed split, nil when `v` is none.
function War.unpack_split(v: any): (number?, number?, number?)
	if type(v) ~= "number" or v < 1 or v > 1030301 then
		return nil, nil, nil
	end
	local n = math.floor(v) - 1
	return (n % 101) / 100, (n // 101 % 101) / 100, (n // 10201) / 100
end

-- ---------------------------------------------------------------------------------------------
-- Supply and trenches
-- ---------------------------------------------------------------------------------------------
--- A barracks strengthens everyone of its owner's fighting inside its area, attacking or defending; outside
--- they fight as usual. The area (full-size tiles) grows a little with each level.
War.AREA_BONUS = 1.25
War.SUPPLY_FULL = 60.0
War.SUPPLY_PER_LEVEL = 10.0
War.SUPPLY_MAX_FULL = 150.0

--- The Supply lines upgrade: every area that much wider.
War.SUPPLY_LINES_MULT = 1.30

--- `mask`: the upgrades of the barracks' owner.
function War.supply_range(level: number, mask: number?): number
	return math.min(War.SUPPLY_MAX_FULL, War.SUPPLY_FULL + War.SUPPLY_PER_LEVEL * (math.max(level, 1) - 1))
		* (if mask ~= nil and bit32.btest(mask, 512) then War.SUPPLY_LINES_MULT else 1.0)
end

--- A nation that hasn't attacked a rival for this long is dug in against it.
War.TRENCH_TICKS = 200
War.TRENCH_TICKS_PERK = 100
War.TRENCH_BONUS = 1.25

-- ---------------------------------------------------------------------------------------------
-- Upgrade tree: 5 branches of 6 upgrades, researched left to right in a research center. An upgrade costs
-- gold when it starts and then takes time, less the more research centers (and levels) there are.
-- ---------------------------------------------------------------------------------------------
War.PERK = {
	-- army
	tanks = 0,
	drill = 1,
	planes = 2,
	armor = 3,
	air = 4,
	elite = 5,
	-- offensive
	march = 6,
	blitz = 7,
	siege = 8,
	supply = 9, -- (supply_range knows its bit)
	amphibious = 10,
	breakthrough = 11,
	-- defense
	trench = 12,
	forts = 13,
	flak = 14,
	hospitals = 15,
	reserves = 16,
	last = 17,
	-- economy
	taxes = 18,
	trade = 19,
	engineers = 20,
	plunder = 21,
	industry = 22,
	golden = 23,
	-- intelligence
	spies = 24,
	science = 25,
	radar = 26,
	counter = 27,
	satellite = 28,
	sabotage = 29,
}
War.PERK_NAMES = {
	[0] = "Tank factories", "Military training", "Aviation", "Reinforced armor", "Air superiority", "Elite army",
	"Forced march", "Blitz", "Siege engineers", "Supply lines", "Amphibious assault", "Breakthrough",
	"Trenches", "Forts", "Flak", "Field hospitals", "Reservists", "Last stand",
	"Taxes", "Trade treaties", "Engineers", "Plunder", "Heavy industry", "Golden age",
	"Spy network", "Science", "Military radar", "Counter-espionage", "Satellites", "Sabotage",
}
War.PERK_COUNT = 30
--- The mask with every upgrade researched.
War.PERK_ALL = 2 ^ 30 - 1
War.BRANCHES = 5
War.BRANCH_SIZE = 6
--- By place in the branch: gold, and ticks with one research center.
War.PERK_GOLD = { [0] = 50000, 100000, 200000, 350000, 600000, 1000000 }
War.PERK_TICKS = { [0] = 900, 1200, 1800, 2400, 3300, 4500 }
--- Each research center (or level of one) after the first adds this much speed, up to LAB_MAX.
War.LAB_STEP = 0.5
War.LAB_MAX = 5.0
War.SCIENCE_MULT = 1.25
--- Gold for a continent formed (once each) and for a secret mission.
War.GOLD_CONTINENT = 300000
War.GOLD_MISSION = 250000

function War.perk_cost(p: number): number
	return War.PERK_GOLD[p % 6]
end

--- How fast `labs` research centers (levels) work: 1 = the times of PERK_TICKS.
function War.lab_speed(labs: number, mask: number): number
	if labs <= 0 then
		return 0.0
	end
	return math.min(War.LAB_MAX, 1.0 + War.LAB_STEP * (labs - 1))
		* (if bit32.btest(mask, bit32.lshift(1, 25)) then War.SCIENCE_MULT else 1.0)
end

function War.has(mask: number, p: number): boolean
	return bit32.btest(mask, bit32.lshift(1, p))
end

--- Can the owner of `mask` with `gold` and `labs` research centers start (or queue) perk `p` while it
--- researches `active` (-1 none)? "" or why not ("owned", "active", "order", "lab", "gold").
function War.perk_block(mask: number, gold: number, labs: number, active: number, p: number): string
	if War.has(mask, p) then
		return "owned"
	elseif p == active then
		return "active"
	elseif p % 6 > 0 and not War.has(mask, p - 1) and active ~= p - 1 then
		return "order"
	elseif labs <= 0 then
		return "lab"
	elseif gold < War.perk_cost(p) then
		return "gold"
	end
	return ""
end

--- The upgrade a structure kind needs before it can be built (nil: none).
War.STRUCT_NEEDS = { [Defs.S_TANKS] = 0, [Defs.S_AIRBASE] = 2 } :: { [number]: number }

War.DRILL_MULT = 1.10
War.ARMOR_CUT = 0.15
War.AIR_MULT = 1.15
War.ELITE_MULT = 1.10
War.MARCH_MULT = 1.30
--- Siege: what is left of the enemy posts' and trenches' effect.
War.SIEGE_KEEP = 0.5
War.BREAK_MULT = 1.12
War.HOSPITAL_CUT = 0.20
War.RESERVES_MULT = 1.10
--- Rivals' planes against whoever has it.
War.FLAK_MULT = 0.75
War.FORTS_MULT = 1.25
War.LAST_MULT = 1.30
--- "Losing": less than this share of the most land it ever held.
War.LAST_BELOW = 0.7
War.TAXES_MULT = 1.10
War.TRADE_MULT = 1.15
War.ENGINEERS_MULT = 0.85
War.PLUNDER_MULT = 1.5
War.INDUSTRY_MULT = 0.85
War.GOLDEN_MULT = 1.20
War.SPY_MULT = 0.7
War.SATELLITE_TICKS = 50
War.BLITZ_MULT = 1.30
War.BLITZ_TICKS = 200
War.BLITZ_COOLDOWN = 1200
War.SABOTAGE_TICKS = 300
War.SABOTAGE_COOLDOWN = 900
War.SABOTAGE_COST = 150000

--- What a structure costs the owner of `mask`, given its list price.
function War.price(mask: number, kind: number, cost: number): number
	if War.IS_BARRACKS[kind] or kind == Defs.S_LAB then
		return if War.has(mask, 20) then math.floor(cost * War.ENGINEERS_MULT + 0.5) else cost
	end
	return if War.has(mask, 22) then math.floor(cost * War.INDUSTRY_MULT + 0.5) else cost
end

--- An army's military power: its troops by what each is worth, and its owner's upgrades.
function War.military(troops: number, ft: number, fa: number, mask: number): number
	return troops * War.eff(ft, fa, if War.has(mask, 4) then War.AIR_MULT else 1.0) * (if War.has(mask, 5) then War.ELITE_MULT else 1.0)
end

-- ---------------------------------------------------------------------------------------------
-- Defense posts: each kind slows and wears down its own type of troops, and shoots them
-- ---------------------------------------------------------------------------------------------
--- structure kind -> the type it is for
War.POST_TYPE = { [Defs.S_DEFENSE] = 0, [Defs.S_ANTITANK] = 1, [Defs.S_ANTIAIR] = 2 } :: { [number]: number }
--- How much of a post's slowing and losses reach the types it is not for.
War.POST_OTHERS = 0.25
--- Posts put on each other stand as one, each with its own type: a joint post is as strong against a type
--- as the posts of that type in it, its level their total. `mix`: how many of each, 3 bits a type (nil or 0:
--- all of its own kind).
--- Posts against soldiers, tanks and planes in one of `kind`, `mix` and `level`.
function War.post_counts(kind: number, mix: number?, level: number): (number, number, number)
	if mix == nil or mix == 0 then
		local own = War.POST_TYPE[kind]
		return if own == 0 then level else 0, if own == 1 then level else 0, if own == 2 then level else 0
	end
	return bit32.band(mix, 7), bit32.band(bit32.rshift(mix, 3), 7), bit32.band(bit32.rshift(mix, 6), 7)
end

--- Its `mix` once one of `add` (a structure kind) has joined it.
function War.post_join(kind: number, mix: number?, level: number, add: number): number
	local a, b, c = War.post_counts(kind, mix, level)
	return a + b * 8 + c * 64 + bit32.lshift(1, 3 * War.POST_TYPE[add])
end

--- Whether it is a post of several types.
function War.post_joint(kind: number, mix: number?): boolean
	local a, b, c = War.post_counts(kind, mix, 1)
	return (if a > 0 then 1 else 0) + (if b > 0 then 1 else 0) + (if c > 0 then 1 else 0) > 1
end
--- Posts put on top of each other: each level adds this much to the slowing and the losses, and this much
--- to what a shot kills (their reach: Rules.defense_range).
War.POST_LEVEL_EFFECT = 0.2
War.POST_LEVEL_KILL = 0.5
--- A shot every so many ticks at an attack conquering inside its circle (Rules.defense_range), and what it
--- kills: a share of that type in the attack, at least so many.
War.POST_RELOAD = 20
War.POST_KILL_SHARE = 0.02
War.POST_KILL_MIN = { [0] = 2500, 1200, 700 }

--- Amphibious assault: transports faster, and more of them at sea.
War.AMPHIBIOUS_MULT = 1.4
War.AMPHIBIOUS_BOATS = 3

function War.extra_boats(mask: number): number
	return if War.has(mask, 10) then War.AMPHIBIOUS_BOATS else 0
end

-- ---------------------------------------------------------------------------------------------
-- Air transport: troops flown from an air base to land in its reach (SimNaval.launch_flight). Dearer than a
-- boat and what anti-air posts and fighters shoot at; it needs no coast and lands where it is sent.
-- ---------------------------------------------------------------------------------------------
War.FLIGHT_RANGE_FULL = 450.0
--- Full-size tiles per tick (a transport ship: about one).
War.FLIGHT_SPEED_FULL = 3.0
--- Hits it takes; each costs it a third of the troops aboard, the last one the plane.
War.FLIGHT_HP = 3
War.FLIGHT_COST = 75000
--- How far an anti-air post reaches one that flies by (full-size tiles).
War.POST_AIR_REACH_FULL = 70.0

--- Transport planes an owner may have in the air: one per level of its air bases.
function War.max_flights(levels: number): number
	return math.min(math.max(levels, 0), 5)
end

-- ---------------------------------------------------------------------------------------------
-- Espionage
-- ---------------------------------------------------------------------------------------------
War.SPY_MAX = 4
--- Each level lasts this long, then the one below it is left.
War.SPY_TICKS = 1200
War.SPY_COST = { 40000, 80000, 150000, 300000 }
--- The price follows the land of the nation spied on (`share` of the map, 0..1): under half of it for a
--- tiny one, the listed one at 2%, and ever faster up to SPY_TOP (the first level's at 32% of the map).
War.SPY_LAND_MIN = 0.4
War.SPY_LAND_K = 30.0
War.SPY_LAND_K2 = 147.0
War.SPY_TOP = { 1000000, 1500000, 2000000, 5000000 }

function War.spy_cost(mask: number, level: number, share: number): number
	local l = math.clamp(level, 1, War.SPY_MAX)
	local s = math.max(share, 0.0)
	local c = math.min(War.SPY_COST[l] * (War.SPY_LAND_MIN + War.SPY_LAND_K * s + War.SPY_LAND_K2 * s * s), War.SPY_TOP[l])
	if War.has(mask, 24) then
		c *= War.SPY_MULT
	end
	return math.floor(c / 1000.0 + 0.5) * 1000
end

-- ---------------------------------------------------------------------------------------------
-- Revenge
-- ---------------------------------------------------------------------------------------------
War.REVENGE_TICKS = 900
War.REVENGE_MULT = 1.15
War.REVENGE_HIT_MULT = 1.30
War.REVENGE_GROWTH = 1.25

-- ---------------------------------------------------------------------------------------------
-- Continents
-- ---------------------------------------------------------------------------------------------
War.REGION_STEP = 4
--- A region under this share of the map's land is left out.
War.REGION_MIN = 0.03
War.REGION_FORM = 0.95
War.REGION_LOSE = 0.80
War.REGION_TICKS = 50
--- Bonus kinds: gold, soldiers, tanks, planes, all three.
War.BONUS_GOLD = 0
War.BONUS_SOLDIERS = 1
War.BONUS_TANKS = 2
War.BONUS_PLANES = 3
War.BONUS_ALL = 4

--- key -> { name, bonus kind, bonus }
War.REGIONS = {
	oc = { "Oceania", 0, 0.05 },
	sa = { "South America", 1, 0.08 },
	af = { "Africa", 1, 0.12 },
	na = { "North America", 0, 0.12 },
	eu = { "Europe", 2, 0.20 },
	as = { "Asia", 4, 0.20 },
	iberia = { "Iberia", 0, 0.06 },
	britain = { "British Isles", 3, 0.10 },
	gaul = { "France and Benelux", 0, 0.08 },
	central = { "Central Europe", 2, 0.12 },
	italy = { "Italy", 0, 0.06 },
	balkans = { "The Balkans", 1, 0.08 },
	nordic = { "Scandinavia", 3, 0.10 },
	easteu = { "Eastern Europe", 1, 0.08 },
	russia = { "Russia", 2, 0.15 },
	anatolia = { "Anatolia and the Caucasus", 1, 0.08 },
	maghreb = { "The Maghreb", 1, 0.08 },
	nile = { "The Nile", 0, 0.08 },
	westaf = { "West Africa", 1, 0.08 },
	centralaf = { "Central Africa", 0, 0.08 },
	eastaf = { "East Africa", 3, 0.10 },
	southaf = { "Southern Africa", 2, 0.12 },
	mideast = { "Middle East", 0, 0.10 },
	arabia = { "Arabia", 0, 0.10 },
	persia = { "Persia", 2, 0.10 },
	centralas = { "Central Asia", 1, 0.08 },
	india = { "The Indian Subcontinent", 1, 0.12 },
	china = { "China and Mongolia", 2, 0.15 },
	koreajapan = { "Japan and Korea", 3, 0.12 },
	sea = { "Southeast Asia", 1, 0.08 },
	usa = { "United States", 3, 0.15 },
	canada = { "Canada", 0, 0.10 },
	mexico = { "Mexico", 1, 0.08 },
	caribbean = { "Central America and the Caribbean", 0, 0.06 },
	andes = { "The Andes", 1, 0.10 },
	brazil = { "Brazil", 0, 0.12 },
	cone = { "Southern Cone", 2, 0.10 },
	australia = { "Australia", 2, 0.15 },
	newzealand = { "New Zealand and Papua", 3, 0.08 },
	indonesia = { "Indonesia", 1, 0.08 },
	nw = { "The Northwest", 0, 0.10 },
	ne = { "The Northeast", 2, 0.12 },
	sw = { "The Southwest", 1, 0.10 },
	se = { "The Southeast", 3, 0.12 },
} :: { [string]: { any } }

local CONTINENT: { [string]: string } = {}
local SUB: { [string]: string } = {}
local function put(cont: string, sub: string, codes: string)
	for c in string.gmatch(codes, "%S+") do
		CONTINENT[c] = cont
		SUB[c] = sub
	end
end
put("eu", "iberia", "es pt")
put("eu", "britain", "gb ie is")
put("eu", "gaul", "fr be nl")
put("eu", "central", "de at ch cz pl sk hu")
put("eu", "italy", "it")
put("eu", "balkans", "gr rs hr ba mk al me bg ro md")
put("eu", "nordic", "dk no se fi")
put("eu", "easteu", "ua by lt lv ee")
put("eu", "russia", "ru")
put("as", "anatolia", "tr ge az am")
put("af", "maghreb", "ma dz tn ly mr")
put("af", "nile", "eg sd ss er")
put("af", "westaf", "ng gh ci bf ml sn gn bj sl lr gw ne tg gm")
put("af", "centralaf", "cd cm td cg cf ga gq")
put("af", "eastaf", "et ke ug tz rw so dj bi")
put("af", "southaf", "za ao mz mg mw zm zw na bw ls sz")
put("as", "mideast", "sy iq jo lb il")
put("as", "arabia", "sa ye ae om kw qa bh")
put("as", "persia", "ir")
put("as", "centralas", "af uz tj kg tm kz")
put("as", "india", "in pk bd np bt lk")
put("as", "china", "cn mn tw")
put("as", "koreajapan", "jp kr kp")
put("as", "sea", "th vn mm kh la ph")
put("na", "usa", "us california")
put("na", "canada", "ca gl")
put("na", "mexico", "mx")
put("na", "caribbean", "gt cu do ni pa hn cr sv bz ht jm")
put("sa", "andes", "co ve ec pe bo")
put("sa", "brazil", "br gy sr")
put("sa", "cone", "ar cl uy py")
put("oc", "australia", "au")
put("oc", "newzealand", "nz pg")
-- (Indonesia, Malaysia and Timor count as Asia among continents, as their own region in Oceania's map)
put("as", "indonesia", "id my tl")

--- The regions of `map`: { list = { {key, name, bonus kind, bonus, cells, cx, cy} }, tiles (i32
--- buffer of the sampled land tiles), region (u8 buffer, 1-based region of each, 0 none), n }.
--- Continents, or smaller regions where one continent holds about half of the map or more; the same on the
--- server and on every client. Runs Coop.check() (a few hundredths of a second of work).
function War.build_regions(map: any): any
	local nations = map.nations or {}
	local W, H = map.W, map.H
	local nx, ny, code = {}, {}, {}
	local count: { [string]: number } = {}
	local codes: { [string]: boolean } = {}
	local base = string.match(tostring(map.id), "^(.-)@%d+$") or tostring(map.id)
	local total = 0
	for _, nd in nations do
		local t = tonumber(nd.tile) or -1
		local c = string.lower(tostring(nd.flag or ""))
		if t >= 0 and (CONTINENT[c] ~= nil or c == "aq") then
			local cont = CONTINENT[c] or ""
			if c == "ru" and (base == "asia" or (base == "world" and (t % W) / W > 0.645)) then
				cont = "as"
			end
			table.insert(nx, t % W)
			table.insert(ny, t // W)
			table.insert(code, c .. ":" .. cont)
			if cont ~= "" then
				count[cont] = (count[cont] or 0) + 1
				total += 1
				codes[SUB[c]] = true
			end
		end
	end
	local out = { list = {} :: { any }, n = 0, tiles = buffer.create(0), region = buffer.create(0) }
	if total == 0 then
		return out
	end
	local top = 0
	for _, n in count do
		top = math.max(top, n)
	end
	-- (Eurasia and the like too: two halves of the map would only be formed with the match won)
	-- (and the Mediterranean, where Africa alone is more than half of the land)
	local sub = top > 0.45 * total or base == "mediterranean"
	local subs = 0
	for _ in codes do
		subs += 1
	end
	local quarters = sub and subs <= 1
	local index: { [string]: number } = {}
	local list = out.list
	local keys = table.create(#code)
	for i, e in code do
		local c, cont = string.match(e, "^(.-):(.*)$")
		keys[i] = if cont == "" then "" elseif sub then SUB[c :: string] else cont :: string
	end
	local step = War.REGION_STEP
	local land = map.land
	local cap = (W // step + 1) * (H // step + 1)
	local tiles = buffer.create(cap * 4)
	local region = buffer.create(cap)
	local n = 0
	local nn = #nx
	local function idx_of(key: string): number
		if key == "" then
			return 0
		end
		local i = index[key]
		if i == nil then
			local d = War.REGIONS[key]
			i = #list + 1
			index[key] = i
			list[i] = { key = key, name = d[1], kind = d[2], bonus = d[3], cells = 0, cx = 0, cy = 0 }
		end
		return i
	end
	for y = step // 2, H - 1, step do
		for x = step // 2, W - 1, step do
			local t = y * W + x
			if buffer.readu8(land, t) == 0 then
				continue
			end
			local key = ""
			if quarters then
				key = (if y < H / 2 then "n" else "s") .. (if x < W / 2 then "w" else "e")
			else
				local best, bd = 0, math.huge
				for i = 1, nn do
					local dx, dy = nx[i] - x, ny[i] - y
					local d = dx * dx + dy * dy
					if d < bd then
						bd = d
						best = i
					end
				end
				key = keys[best]
			end
			local r = idx_of(key)
			if r > 0 then
				buffer.writei32(tiles, n * 4, t)
				buffer.writeu8(region, n, r)
				n += 1
				local e = list[r]
				e.cells += 1
				e.cx += x
				e.cy += y
			end
		end
		if y % 32 < step then
			Coop.check()
		end
	end
	-- (a sliver of a continent at the map's edge is none: it would be formed in the first minutes)
	local keep, kept = {}, {}
	for i, e in list do
		if e.cells >= War.REGION_MIN * n then
			table.insert(kept, e)
			keep[i] = #kept
		end
	end
	if #kept < #list then
		local m = 0
		for i = 0, n - 1 do
			local r = keep[buffer.readu8(region, i)]
			if r ~= nil then
				buffer.writei32(tiles, m * 4, buffer.readi32(tiles, i * 4))
				buffer.writeu8(region, m, r)
				m += 1
			end
		end
		n = m
		list = kept
		out.list = kept
	end
	for _, e in list do
		e.cx /= math.max(e.cells, 1)
		e.cy /= math.max(e.cells, 1)
	end
	out.tiles = tiles
	out.region = region
	out.n = n
	return out
end

-- ---------------------------------------------------------------------------------------------
-- Secret missions
-- ---------------------------------------------------------------------------------------------
War.M_CONQUER = 1
War.M_HUNT = 2
War.M_LAND = 3
War.M_BARRACKS = 4
War.M_TRADE = 5
War.M_LANDINGS = 6
War.M_TANKS = 7
War.M_PLANES = 8
War.M_TRIBES = 9
War.M_SPY = 10
--- Goals, index War.M_*.
War.MISSION_GOAL = { 3, 1, 8, 6, 1000000, 4, 150000, 150000, 10, 4 }
War.MISSIONS_MAX = 3
--- The next mission comes this long after one is done.
War.MISSION_GAP = 600

return War
