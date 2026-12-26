-- Port of scripts/ui/ui_rules.gd
-- Client-side game knowledge for the interface: build/nuke catalogue, costs (via Rules), what a
-- click on a tile would do, radial-menu contents and placement checks. These are hints only; the
-- Sim validates every intent for real.
-- (The GDScript's unused private helpers _site_ok / _nearest_own / _neighbours4 are left out.)

local UICtx = require("./UICtx") :: any
local Defs = UICtx.core("Defs")

local _Rules: any = nil
local function Rules(): any
	if _Rules == nil then
		_Rules = UICtx.core("Rules")
	end
	return _Rules
end
local _War: any = nil
local function War(): any
	if _War == nil then
		_War = UICtx.core("War")
	end
	return _War
end
local _Theme: any = nil
local function T(): any
	if _Theme == nil then
		_Theme = UICtx.mod("UITheme")
	end
	return _Theme
end

local _Arsenal: any = nil
local function Arsenal(): any
	if _Arsenal == nil then
		_Arsenal = UICtx.data("Arsenal")
	end
	return _Arsenal
end

local UIRules = {}
UIRules.__index = UIRules

--- How close to a post's icon another one is dropped to join it (px).
UIRules.POST_JOIN_PX = 22
UIRules.BUILD_KINDS = { "city", "tankbase", "airbase", "lab", "port", "airport", "factory", "warship", "fighter", "defense", "antitank", "antiair", "sam", "silo" }
UIRules.BUILD_GROUPS = {
	{ label = "Troops", icon = "barracks", kinds = { "city", "tankbase", "airbase" } },
	{ label = "Economy", icon = "gold", kinds = { "port", "airport", "factory", "lab" } },
	{ label = "Defense", icon = "defense", kinds = { "defense", "antitank", "antiair", "sam" } },
	{ label = "Weapons", icon = "silo", kinds = { "silo", "warship", "fighter", "artillery", "airfield", "railgun" } },
}
UIRules.NUKE_KINDS = { "atom", "hydrogen", "mirv" }
--- Hotkeys 1..5, T, 6, 7, Z, 8, 9, 0, C, F, G, N, B in this order (UIInteract.HOTKEY_INDEX).
UIRules.ACTIONS = { "city", "tankbase", "airbase", "lab", "port", "airport", "factory", "warship", "fighter", "defense", "antitank", "antiair", "sam", "silo", "atom", "hydrogen", "mirv" }
UIRules.HOTKEYS = { "1", "2", "3", "4", "5", "T", "6", "7", "Z", "8", "9", "0", "C", "F", "G", "N", "B" }
--- The Arsenal's kinds (Data/Arsenal: unlocked with Stars or Robux), in the order of its tray:
--- structures, munitions launched like a nuke (the last two from their own structure: strikes), and
--- the Reinforcements call. A locked one is offered in the Arsenal instead of doing anything.
UIRules.ARSENAL_BUILD = { "artillery", "airfield", "railgun" }
UIRules.ARSENAL_NUKES = { "mega", "scatter", "airstrike", "slug" }
UIRules.ARSENAL = { "artillery", "airfield", "railgun", "mega", "scatter", "airstrike", "slug", "reinforce" }

UIRules.TITLES = {
	city = "Barracks",
	tankbase = "Tank Base",
	airbase = "Air Base",
	lab = "Research Center",
	port = "Port",
	airport = "Airport",
	factory = "Factory",
	defense = "Defense Post",
	antitank = "Anti-Tank Post",
	antiair = "Anti-Air Post",
	sam = "SAM Launcher",
	silo = "Missile Silo",
	warship = "Warship",
	fighter = "Fighter",
	atom = "Bomb",
	hydrogen = "Hydrogen Bomb",
	mirv = "MIRV",
	artillery = "Artillery",
	airfield = "Bomber Strip",
	railgun = "Railgun",
	mega = "Radioactive Bomb",
	scatter = "Scattershot",
	airstrike = "Air Strike",
	slug = "Railgun Shot",
	reinforce = "Reinforcements",
}
UIRules.SHORT = {
	city = "Soldiers",
	tankbase = "Tanks",
	airbase = "Planes",
	lab = "Research",
	port = "Port",
	airport = "Airport",
	factory = "Factory",
	defense = "Defense",
	antitank = "Anti-tank",
	antiair = "Anti-air",
	sam = "SAM",
	silo = "Silo",
	warship = "Warship",
	fighter = "Fighter",
	atom = "Bomb",
	hydrogen = "H-Bomb",
	mirv = "MIRV",
	artillery = "Artillery",
	airfield = "Bombers",
	railgun = "Railgun",
	mega = "Radiation",
	scatter = "Scatter",
	airstrike = "Strike",
	slug = "Slug",
	reinforce = "Troops",
}
UIRules.BLURBS = {
	city = "Room for {city} more soldiers. Your troops fight 25% harder inside its circle, which grows with each level.",
	tankbase = "Room for {tank} tanks: each one is worth 2.5 soldiers. Your troops fight 25% harder inside its circle, which grows with each level.",
	airbase = "Room for {plane} planes: each one is worth 4.5 soldiers. Flies troops up to {fly_r} tiles away, across the sea too. Your troops fight 25% harder inside its circle, which grows with each level.",
	lab = "Researches your upgrades (key U). The more you have, the faster: each one or each level adds half the speed of the first.",
	airport = "Anywhere on your land. Sends cargo planes to other countries' airports: both of you earn gold when they land, more the further they fly.",
	port = "Coastal. Sends trade ships for gold and builds warships.",
	factory = "Road hub. Trucks pay gold at every stop they pass.",
	defense = "For soldiers: inside its circle they lose {def_mag}x the troops and take {def_cost}x the time, and it shoots them. Put another post on top to join them: it levels up (up to {post_n}), reaches further and hits harder.",
	antitank = "For tanks: inside its circle they lose {def_mag}x the troops and take {def_cost}x the time, and it destroys some with every shot. Put it on another post to join them: one post against both types.",
	antiair = "For planes: inside its circle they lose {def_mag}x the troops and take {def_cost}x the time, and it shoots them down. It also fires at enemy transport planes within {fly_aa} tiles. Put it on another post to join them: one post against both types.",
	sam = "Shoots down bombs aimed within {sam_r} tiles. Each shot takes down one bomb, or one warhead of a MIRV that has split, then reloads. Each level adds a shot.",
	silo = "Required to launch bombs. Each level holds one more.",
	warship = "Patrols where you send it: sinks transports, then warships, and captures trade ships. Heals at your ports.",
	fighter = "Takes off from your nearest airport and patrols where you send it: shoots down enemy transport planes, sinks their transports, captures the cargo planes flying to other countries' airports and fights enemy fighters. It barely scratches a warship. Repairs at your airports.",
	atom = "Small blast that wipes troops and structures and leaves a red-hot crater of free land.",
	hydrogen = "Massive blast. Anything inside is erased.",
	mirv = "Splits into up to {mirv_n} warheads that rain over one nation.",
	artillery = "Shells every enemy within {art_r} tiles on its own: their troops, and the structures it reaches. Put another on top to level it up (up to {ars_n}): it hits harder, reaches further and fires faster.",
	airfield = "Flies Air Strikes on any spot within {air_r} tiles. Rearms in {air_s} s. Put another on top to level it up (up to {ars_n}): it holds one more strike per level and reaches further.",
	railgun = "Fires at any spot on the map. Reloads in {rail_s} s. Put another on top to level it up (up to {ars_n}): it holds one more shot per level.",
	mega = "Leaves a radioactive crater that keeps growing, up to twice its size, until the rival conquers it back.",
	scatter = "A bomb with {scat_lo} to {scat_hi} warheads that come down around it.",
	airstrike = "A fighter drops a row of bombs {air_len} tiles long: they kill troops and destroy every building they hit. No SAM can stop it.",
	slug = "A slug that takes a level off every structure it hits. Nothing intercepts it.",
	reinforce = "Brings a fifth of your troop cap at once. Ready again every {rein_s} s.",
}

--- Godot String.format({key: value}): replaces {key} placeholders.
function UIRules.format(text: string, values: { [string]: string }): string
	return (
		string.gsub(text, "{([%w_]+)}", function(k: string)
			local v = values[k]
			return if v ~= nil then v else "{" .. k .. "}"
		end)
	)
end

--- Blurb with its numbers filled in from Rules.
function UIRules.blurb(kind: string): string
	local R = Rules()
	return UIRules.format(UIRules.BLURBS[kind] or "", {
		city = T().fmt_troops(War().BARRACKS_TROOPS[0]),
		tank = T().fmt_troops(War().BARRACKS_TROOPS[1]),
		plane = T().fmt_troops(War().BARRACKS_TROOPS[2]),
		def_r = tostring(Defs.round(R.defense_range())),
		fly_r = tostring(Defs.round(War().FLIGHT_RANGE_FULL / R.K_LIN)),
		fly_aa = tostring(Defs.round(War().POST_AIR_REACH_FULL / R.K_LIN)),
		post_n = tostring(R.POST_MAX_LEVEL),
		def_mag = tostring(Defs.round(R.DEFENSE_POST_MAG)),
		def_cost = tostring(Defs.round(R.DEFENSE_POST_COST)),
		sam_r = tostring(Defs.round(R.sam_range(1))),
		mirv_n = tostring(R.MIRV_WARHEADS),
		ars_n = tostring(R.ARSENAL_MAX_LEVEL),
		art_r = tostring(Defs.round(R.artillery_range())),
		air_r = tostring(Defs.round(R.launch_range(Defs.N_AIRSTRIKE))),
		air_s = tostring(R.RELOAD_TICKS[Defs.S_AIRFIELD] // Defs.TICK_RATE),
		rail_s = tostring(R.RELOAD_TICKS[Defs.S_RAILGUN] // Defs.TICK_RATE),
		air_len = tostring(Defs.round(2 * (R.RUN_HALF_FULL / R.K_LIN + R.NUKE_RADIUS[Defs.N_AIRSTRIKE]))),
		scat_lo = tostring(R.SCATTER_MIN),
		scat_hi = tostring(R.SCATTER_MAX),
		rein_s = tostring(R.REINFORCE_COOLDOWN_TICKS // Defs.TICK_RATE),
	})
end

function UIRules.new(c: any)
	local self = setmetatable({}, UIRules)
	self.ctx = c
	-- One-entry cache for primary(): hover card and the following click ask about the same tile.
	self._pc_tile = -1
	self._pc_msec = 0
	self._pc_tick = -1
	self._pc_ratio = -1.0
	self._pc = {} :: { [string]: any }
	-- Local owner's structure counts by kind (index = Defs.S_*) plus warships and transports, kept
	-- current from GameState signals so availability checks are O(1).
	self._scount = table.create(Defs.STRUCT_KIND_COUNT, 0)
	self._scount[0] = 0
	self._warships = 0
	self._fighters = 0
	self._transports = 0
	self._flights = 0
	self._counted_owner = -1
	--- rival -> tick of its last attack on us seen (note_attacks)
	self._hit_tick = {}
	return self
end

--- The Arsenal item (Data/Arsenal) a build / launch kind belongs to; nil for the kinds everyone has.
function UIRules.arsenal_item(kind: string): any
	return Arsenal().item_for(kind)
end

--- True when `kind` is an Arsenal kind the player hasn't unlocked.
function UIRules.arsenal_locked(self: any, kind: string): boolean
	local it = Arsenal().item_for(kind)
	if it == nil then
		return false
	end
	local s = self.ctx.session
	return not (s ~= nil and type(s.has_unlock) == "function" and s:has_unlock(it.key))
end

--- A strike: a munition its own structure fires (an Air Strike, a Railgun shot), not a silo.
function UIRules.is_strike(kind: string): boolean
	return kind == "airstrike" or kind == "slug"
end

--- The structure kind (Defs.S_*) a nuke / strike kind leaves from.
function UIRules.launcher(kind: string): number
	local nk = Defs.nuke_kind_from_name(kind)
	local l = if nk >= 0 then Rules().NUKE_LAUNCHER[nk] else nil
	return if type(l) == "number" and l >= 0 then l else Defs.S_SILO
end

--- The troops/s label is green while the regrowth rate
--- (Rules.troop_growth) is >= its previous sample and orange once it drops — past the troop
--- count that regrows fastest (the (1 - troops / max) fall-off overtakes the troops^0.73 term), or
--- when losing land lowers the cap. `last` = nil (no previous sample) keeps it green.
function UIRules.troop_rate_rising(rate: number, last: number?): boolean
	return last == nil or rate >= last
end

--- Troops an owner whose army we know (o.army, o.room) raises per tick (SimWar._army_tick).
function UIRules.army_growth(o: any, difficulty: number): number
	local a, r = o.army, o.room
	if a == nil or r == nil then
		return 0
	end
	local cap = math.max(r[1] + r[2] + r[3], 1)
	local g = Rules().army_growth(o.kind, a[1] + a[2] + a[3], difficulty)
	local sum = 0
	for i = 1, 3 do
		if a[i] > r[i] then
			sum -= (a[i] - r[i]) * War().OVER_DECAY
		elseif r[i] > 0 then
			sum += g * r[i] / cap * (1 - a[i] / r[i])
		end
	end
	return sum
end

--- The label text: "+" .. render_troops(rate per second) .. "/s"; render_number clamps at 0,
--- so a nation above its cap after losing land reads "+0/s".
function UIRules.troop_rate_text(per_second: number): string
	return "+" .. T().fmt_troops(math.max(per_second, 0.0)) .. "/s"
end

--- Aimed at a target tile and launched (the bombs, and the Arsenal's munitions).
function UIRules.is_nuke(kind: string): boolean
	return kind == "atom"
		or kind == "hydrogen"
		or kind == "mirv"
		or kind == "mega"
		or kind == "scatter"
		or kind == "airstrike"
		or kind == "slug"
end

-- ---------------------------------------------------------------------------------------------
-- Costs (single adapter over Core/Rules)
-- ---------------------------------------------------------------------------------------------

--- `owned`: structures of the kinds that share the cost count, warships for "warship", MIRVs
--- launched this match for "mirv".
function UIRules.rules_cost(kind: string, owned: number): number
	if UIRules.is_nuke(kind) then
		return Rules().nuke_cost(kind, owned)
	end
	return Rules().build_cost(kind, owned)
end

--- (inner, outer) blast radii in tiles (MIRV: 0, spread) — Rules.nuke_radii. Two numbers.
function UIRules.nuke_radii(kind: string): (number, number)
	local k = Defs.nuke_kind_from_name(kind)
	if k < 0 then
		return 0, 0
	end
	local a, b = Rules().nuke_radii(k)
	if typeof(a) == "Vector2" then
		return a.X, a.Y
	end
	return a or 0, b or 0
end

function UIRules.nuke_radius(kind: string): number
	local _, outer = UIRules.nuke_radii(kind)
	return Defs.round(outer)
end

--- "Blast radius" text for tooltips: "15 tiles" / "30 tiles, grows to 60" / MIRV spread.
function UIRules.blast_text(kind: string): string
	local _, outer = UIRules.nuke_radii(kind)
	if kind == "mirv" then
		-- MIRV_WARHEADS is the cap: the real count follows the target's land (55-tile spacing)
		return string.format("Up to %d warheads across the target nation", Rules().MIRV_WARHEADS)
	end
	if kind == "airstrike" then
		local R = Rules()
		return string.format("Row of %d × %d tiles", Defs.round(2 * (R.RUN_HALF_FULL / R.K_LIN + outer)), Defs.round(2 * outer))
	end
	if kind == "mega" then
		return string.format("%d tiles, grows to %d", Defs.round(outer), Defs.round(outer * 2))
	end
	return string.format("%d tiles", Defs.round(outer))
end

--- The victory metric as result-screen copy (review R2-4): `win` = share of the land outside
--- fallout (what Sim._check_victory compares with Rules.WIN_SHARE), `land` = share of all land.
--- "80.1%" + `all_land` when nothing is irradiated (or it makes no visible difference), else
--- "80.1% of the land outside fallout" -- never a number that reads as short of the 80% goal.
function UIRules.win_phrase(win: number, land: number, fallout: number, all_land: string): string
	local pct = T().fmt_pct(win)
	if fallout > 0 and T().fmt_pct(land) ~= pct then
		return pct .. " of the land outside fallout"
	end
	return pct .. all_land
end

--- What the result screen's offers say for a payout and an inventory (UI/GameOver; tests/offers.luau):
--- the next unlock with the Stars towards it, and 2x Stars with what this match would have paid.
--- `stars`: the balance to count with (the payout's own, or the inventory's once it changed since).
--- Returns { goal = { key, text, ready }?, x2 = { text }? }.
function UIRules.result_offers(award: any, inv: any, catalog: any, stars: number?): { [string]: any }
	local out: { [string]: any } = {}
	if award == nil or (tonumber(award.total) or 0) <= 0 or type(inv) ~= "table" or inv.loaded == false then
		return out
	end
	local unlocks = if type(inv.unlocks) == "table" then inv.unlocks else {}
	local balance = math.max(0, math.floor(stars or tonumber(award.balance) or tonumber(inv.stars) or 0))
	local goal = catalog.next_goal(unlocks)
	if goal ~= nil then
		local ready = balance >= goal.stars
		out.goal = {
			key = goal.key,
			ready = ready,
			text = if ready
				then "UNLOCK " .. string.upper(goal.title)
				else string.format("%s  %s / %s", string.upper(goal.title), UICtx.commas(balance), UICtx.commas(goal.stars)),
		}
	end
	if not unlocks.stars2x and catalog.item("stars2x") ~= nil then
		-- (a payout already doubled never gets here: its owner has the booster)
		out.x2 = { text = string.format("WITH 2X STARS: +%s", UICtx.commas(math.floor(award.total) * 2)) }
	end
	return out
end

--- Seconds for the result screen's "Match duration" card: the whole match (stats.match_s, set at
--- game over) on a result, the moment the player fell (duration_s) on ELIMINATED (review R2-6).
function UIRules.result_seconds(kind: string, stats: { [string]: any }): number
	local secs = tonumber(stats.duration_s) or 0.0
	local m = tonumber(stats.match_s)
	if kind ~= "eliminated" and m ~= nil then
		secs = m
	end
	return secs
end

--- Full recount (on bind / when the local owner changes). Everything else is incremental.
function UIRules.recount(self: any)
	if self._m ~= nil then
		self._m.state = nil
	end
	self._scount = table.create(Defs.STRUCT_KIND_COUNT, 0)
	self._scount[0] = 0
	self._warships = 0
	self._fighters = 0
	self._transports = 0
	self._flights = 0
	local s = self.ctx.state
	local me = self.ctx:me()
	self._counted_owner = me
	if s == nil or me == 0 then
		return
	end
	for _, st in s.structures do
		if st.owner == me and st.kind >= 0 and st.kind < Defs.STRUCT_KIND_COUNT then
			self._scount[st.kind] += 1
		end
	end
	for _, u in s.units do
		if u.owner == me then
			if u.kind == Defs.U_WARSHIP then
				self._warships += 1
			elseif u.kind == Defs.U_FIGHTER then
				self._fighters += 1
			elseif u.kind == Defs.U_TRANSPORT then
				self._transports += 1
			elseif u.kind == Defs.U_AIRLIFT then
				self._flights += 1
			end
		end
	end
end

--- Structure moved between owners (old -> new); returns true when the local owner is involved.
function UIRules.on_structure(self: any, kind: number, old_owner: number, new_owner: number): boolean
	local me = self.ctx:me()
	if me == 0 or kind < 0 or kind >= Defs.STRUCT_KIND_COUNT then
		return false
	end
	if self._m ~= nil then
		self._m.state = nil
	end
	if self._counted_owner ~= me then
		self:recount()
		return true
	end
	local hit = false
	if old_owner == me then
		self._scount[kind] = math.max(0, self._scount[kind] - 1)
		hit = true
	end
	if new_owner == me then
		self._scount[kind] += 1
		hit = true
	end
	return hit
end

--- Unit added (+1) or removed (-1); returns true when it is ours.
function UIRules.on_unit(self: any, kind: number, owner_id: number, delta: number): boolean
	local me = self.ctx:me()
	if me == 0 or owner_id ~= me then
		return false
	end
	if self._counted_owner ~= me then
		self:recount()
		return true
	end
	if kind == Defs.U_WARSHIP then
		self._warships = math.max(0, self._warships + delta)
	elseif kind == Defs.U_FIGHTER then
		self._fighters = math.max(0, self._fighters + delta)
	elseif kind == Defs.U_TRANSPORT then
		self._transports = math.max(0, self._transports + delta)
	elseif kind == Defs.U_AIRLIFT then
		self._flights = math.max(0, self._flights + delta)
	end
	return true
end

function UIRules.struct_count(self: any, kind: number): number
	if self._counted_owner ~= self.ctx:me() then
		self:recount()
	end
	-- (posts: how many there are of that type, those in a joint one too)
	if War().POST_TYPE[kind] ~= nil and self.ctx.state ~= nil and self.ctx:me() ~= 0 then
		return self:_mine(self.ctx.state).level[kind + 1]
	end
	return if kind >= 0 and kind < Defs.STRUCT_KIND_COUNT then self._scount[kind] else 0
end

function UIRules.transports(self: any): number
	if self._counted_owner ~= self.ctx:me() then
		self:recount()
	end
	return self._transports
end

--- Flying troops to `tile`: { ok, reason, cost } (Core/SimNaval launch_flight), or nil without an air base or
--- where there is nothing to land on. It is offered where a boat is: on land we have no border with.
function UIRules.flight(self: any, tile: number): any
	local ctx = self.ctx
	local s = ctx.state
	local me = ctx:my()
	if s == nil or me == nil or tile < 0 or not s.map:is_contestable(tile) then
		return nil
	end
	local own = s:tile_owner(tile)
	if own == me.id or (own ~= 0 and s:are_allies(me.id, own)) or self:struct_count(Defs.S_AIRBASE) == 0 then
		return nil
	end
	local w = War()
	local out = { ok = false, reason = "", cost = w.FLIGHT_COST }
	local r = w.FLIGHT_RANGE_FULL / Rules().K_LIN
	local levels, near = 0, false
	for _, st in self:_mine(s).list[Defs.S_AIRBASE + 1] do
		if st.active_tick <= s.tick then
			levels += st.level
			near = near or s.map.range_d2(st.tile, tile) <= r * r
		end
	end
	if levels == 0 then
		out.reason = "Air Base under construction"
	elseif not near then
		out.reason = "Too far from your air bases"
	elseif self._flights >= w.max_flights(levels) then
		out.reason = "All your transport planes are in the air"
	elseif (me.gold or 0) < w.FLIGHT_COST then
		out.reason = "Need " .. T().fmt_num(w.FLIGHT_COST - me.gold) .. " more gold"
	elseif ctx:troops_for_ratio() < 1.0 then
		out.reason = "No troops available"
	else
		out.ok = true
	end
	return out
end

--- Transport ships `id` may have at sea at once, upgrades included.
function UIRules.max_boats(self: any): number
	local me = self.ctx:my()
	return Rules().MAX_BOATS_PLAYER + War().extra_boats(if me ~= nil then me.perks or 0 else 0)
end

--- How fast an attack with `power` % of the fighting power at the front advances (1 = even armies).
function UIRules.advance_speed(power: number): number
	local p = math.clamp(power, 1, 99)
	return 1.0 / War().advance_cost((100 - p) / p)
end

--- An owner's military power, nil when we don't know it (War.military: ours, a spied rival's, the radar's).
function UIRules.power_of(self: any, o: any): number?
	if o == nil then
		return nil
	end
	if o.army ~= nil then
		local a = o.army
		local all = a[1] + a[2] + a[3]
		if all <= 0 then
			return 0
		end
		return War().military(all, a[2] / all, a[3] / all, o.perks or 0)
	end
	return if (o.power or -1) >= 0 then o.power else nil
end

--- Los que se ven en el botón: cada cuartel y cada puesto cuenta los suyos.
function UIRules.own_count(self: any, kind: string): number
	local sk = Defs.struct_kind_from_name(kind)
	if sk < 0 then
		return self:owned(kind)
	end
	self:owned(kind) -- (pone al día el recuento)
	return if self.ctx.state ~= nil and self.ctx:me() ~= 0 then self:struct_count(sk) else 0
end

function UIRules.owned(self: any, kind: string): number
	local ctx = self.ctx
	if ctx.state == nil or ctx:me() == 0 then
		return 0
	end
	if self._counted_owner ~= ctx:me() then
		self:recount()
	end
	if kind == "warship" then
		return self._warships
	end
	if kind == "fighter" then
		return self._fighters
	end
	if kind == "mirv" then
		return ctx.state.mirvs_launched or 0
	end
	if UIRules.is_nuke(kind) or kind == "reinforce" then
		return 0
	end
	-- Ports and factories share one count (Rules.cost_count_kinds).
	local n = 0
	for _, sk in Rules().cost_count_kinds(kind) do
		n += self:struct_count(sk)
	end
	return n
end

--- The local player's structures by kind, from one pass over the match's, kept while the frame is
--- the same (state, tick, render tick and owner): per kind (index kind + 1) the level sum, the
--- finished and building counts, the seconds until the first one building finishes, and the
--- structures themselves. (2026-10-27: the build slots refresh 2-4 times a second and each slot made
--- its own passes, ~17 over every structure in the match per refresh: costs, silos, launchers. The
--- answers are the same.)
function UIRules._mine(self: any, s: any): any
	local me = self.ctx:me()
	local m = self._m
	if m == nil then
		local n = Defs.STRUCT_KIND_COUNT
		m = { level = table.create(n, 0), act = table.create(n, 0), building = table.create(n, 0) }
		m.soonest = table.create(n, math.huge)
		m.list = {}
		for k = 1, n do
			m.list[k] = {}
		end
		self._m = m
	elseif m.state == s and m.tick == s.tick and m.rt == s.render_tick and m.me == me then
		return m
	end
	m.state, m.tick, m.rt, m.me = s, s.tick, s.render_tick, me
	local level, act, building, soonest, list = m.level, m.act, m.building, m.soonest, m.list
	for k = 1, Defs.STRUCT_KIND_COUNT do
		level[k], act[k], building[k], soonest[k] = 0, 0, 0, math.huge
		table.clear(list[k])
	end
	local tick = s.tick
	for _, st in s.structures do
		local k = st.kind
		if st.owner ~= me or k < 0 or k >= Defs.STRUCT_KIND_COUNT then
			continue
		end
		k += 1
		if War().POST_TYPE[st.kind] ~= nil then
			-- (a joint post: each kind in it has its own)
			local a, b, c = War().post_counts(st.kind, st.mix, st.level)
			level[Defs.S_DEFENSE + 1] += a
			level[Defs.S_ANTITANK + 1] += b
			level[Defs.S_ANTIAIR + 1] += c
		else
			level[k] += st.level
		end
		if st.active_tick > tick then
			building[k] += 1
			soonest[k] = math.min(soonest[k], (st.active_tick - tick) / Defs.TICK_RATE)
		else
			act[k] += 1
		end
		table.insert(list[k], st)
	end
	return m
end

--- What Rules.cost_of reads the state through: the local player's level sums from _mine, the rest
--- from the state itself.
function UIRules._cost_view(self: any, s: any): any
	local view = self._view
	if view == nil then
		local mt = { __index = s }
		view = setmetatable({
			struct_level_sum = function(_, id: number, kind: number): number
				local st = mt.__index
				if id == self.ctx:me() and kind >= 0 and kind < Defs.STRUCT_KIND_COUNT then
					return self:_mine(st).level[kind + 1]
				end
				return st:struct_level_sum(id, kind)
			end,
		}, mt)
		self._view, self._view_mt = view, mt
	end
	self._view_mt.__index = s
	return view
end

--- Gold for the next `kind` (structures, upgrades, warships, nukes) — Rules.cost_of, the Sim's
--- own pricing (shared port/factory count, levels, worldwide MIRV launches).
function UIRules.cost(self: any, kind: string): number
	local ctx = self.ctx
	if kind == "reinforce" then
		return Rules().REINFORCE_COST
	end
	if ctx.state == nil then
		return UIRules.rules_cost(kind, 0)
	end
	return Rules().cost_of(self:_cost_view(ctx.state), ctx:me(), kind)
end

--- The local player's finished structures of `kind` that can fire now (a silo's loaded missiles, an
--- airfield's or a railgun's loaded shots), and the seconds until the next one can when none does.
function UIRules.ready_launchers(self: any, kind: number): (number, number)
	local s = self.ctx.state
	if s == nil then
		return 0, 0.0
	end
	local cd = Rules().RELOAD_TICKS[kind] or 0
	local n = 0
	local soonest = math.huge
	local mine = if kind >= 0 and kind < Defs.STRUCT_KIND_COUNT then self:_mine(s).list[kind + 1] else {}
	for _, st in mine do
		if st.active_tick <= s.tick then
			local busy = 0
			local first = math.huge
			for _, t in st.shots or {} do
				if t + cd > s.tick then
					busy += 1
					first = math.min(first, t + cd - s.tick)
				end
			end
			local free = math.max(0, Rules().shot_slots(st.level) - busy)
			n += free
			if free == 0 then
				soonest = math.min(soonest, first)
			end
		end
	end
	return n, if n == 0 and soonest < math.huge then soonest / Defs.TICK_RATE else 0.0
end

--- Finished (active) structures of `kind` the local player owns — silos must be built before a
--- nuke can fly. Returns active, under_construction, seconds until the first one finishes.
function UIRules.active_structs(self: any, kind: number): (number, number, number)
	local s = self.ctx.state
	if s == nil or kind < 0 or kind >= Defs.STRUCT_KIND_COUNT then
		return 0, 0, 0.0
	end
	local m = self:_mine(s)
	local k = kind + 1
	local building = m.building[k]
	return m.act[k], building, if building > 0 then m.soonest[k] else 0.0
end

--- {ok, locked, reason, cost} — whether the action can be used right now (ignores the target).
function UIRules.availability(self: any, kind: string): { [string]: any }
	local ctx = self.ctx
	local c = self:cost(kind)
	local out = { ok = false, locked = false, reason = "", cost = c } :: { [string]: any }
	local s = ctx.state
	local o = ctx:my()
	-- an Arsenal kind the player hasn't unlocked: `arsenal` names the item to offer
	if self:arsenal_locked(kind) then
		local it = UIRules.arsenal_item(kind)
		out.reason = "Unlock " .. it.title .. " in the Arsenal"
		out.locked = true
		out.arsenal = it.key
		return out
	end
	if s == nil or o == nil or not ctx:in_match() then
		out.reason = "Join a match first"
		out.locked = true
		return out
	end
	if not o.spawned then
		out.reason = "Place your capital first"
		out.locked = true
		return out
	end
	if not o.alive then
		out.reason = "You have been eliminated"
		out.locked = true
		return out
	end
	if s.phase ~= Defs.PHASE_PLAYING then
		out.reason = "Available once the match begins"
		out.locked = true
		return out
	end
	if UIRules.is_nuke(kind) then
		-- the structure it leaves from: a silo, or (strikes) an airfield / a railgun
		local lk = UIRules.launcher(kind)
		local title = Defs.STRUCT_TITLES[lk]
		if self:struct_count(lk) == 0 then
			out.reason = "Requires a " .. title
			out.locked = true
			return out
		end
		local act, _, soon = self:active_structs(lk)
		if act == 0 then
			local what = if lk == Defs.S_SILO then "Silo" else title
			out.reason = what .. " under construction · ready in " .. T().fmt_time(math.ceil(soon))
			out.locked = true
			return out
		end
		if UIRules.is_strike(kind) then
			local ready, wait = self:ready_launchers(lk)
			if ready == 0 then
				out.reason = string.format(
					"%s · ready in %s",
					if lk == Defs.S_AIRFIELD then "Bomber Strip rearming" else "Railgun reloading",
					T().fmt_time(math.ceil(wait))
				)
				return out
			end
		end
	end
	if kind == "reinforce" then
		local wait = ((s.reinforce_ready and s.reinforce_ready[o.id]) or 0) - s.tick
		if wait > 0 then
			out.reason = "Ready in " .. T().fmt_time(math.ceil(wait / Defs.TICK_RATE))
			return out
		end
		if Rules().reinforce_troops(o.troops or 0, o.max_troops or 0) <= 0 then
			out.reason = "Your army is at its cap"
			return out
		end
	end
	local need = War().STRUCT_NEEDS[Defs.struct_kind_from_name(kind)]
	if need ~= nil and not War().has(o.perks or 0, need) then
		out.reason = string.format("Research %s first (Research Center)", War().PERK_NAMES[need])
		out.locked = true
		out.perk = need
		return out
	end
	if kind == "port" and not ctx.borders:has_coast() then
		out.reason = "Requires a coastline"
		out.locked = true
		return out
	end
	if kind == "warship" and self:struct_count(Defs.S_PORT) == 0 then
		out.reason = "Requires a Port"
		out.locked = true
		return out
	end
	if kind == "fighter" then
		local act, _, soon = self:active_structs(Defs.S_AIRPORT)
		if act == 0 then
			out.reason = if self:struct_count(Defs.S_AIRPORT) == 0
				then "Requires an Airport"
				else "Airport under construction · ready in " .. T().fmt_time(math.ceil(soon))
			out.locked = true
			return out
		end
	end
	if kind == "warship" then
		local act, _, soon = self:active_structs(Defs.S_PORT)
		if act == 0 then
			out.reason = "Port under construction · ready in " .. T().fmt_time(math.ceil(soon))
			out.locked = true
			return out
		end
	end
	if c < 0 then
		out.reason = "Unavailable"
		out.locked = true
		return out
	end
	if (o.gold or 0) < c then
		out.reason = "Need " .. T().fmt_num(c - o.gold) .. " more gold"
		return out
	end
	out.ok = true
	return out
end

--- Bulk menus (four fixed slots: x1, two steps, then the most the
--- player can do right now): structure upgrades x1 / x5 / x10 / xMax, atom bombs x1 / x2 / x5 / xMax
--- (xMax capped by gold, and for bombs by loaded silo missiles; Protocol.MAX_INTENT_AMOUNT 50). User
--- 2026-09-29: the build menu should offer to build several cities, factories or SAMs at once, stacked
--- on top of each other, when the player can afford them.
UIRules.STRUCTURE_BULK_STEPS = { 5, 10 }
UIRules.NUKE_BULK_STEPS = { 2, 5 }
UIRules.MAX_BULK = 50

--- Missiles loaded right now in the local player's finished silos (a silo holds one per level;
--- each launch reloads for SILO_COOLDOWN_TICKS).
function UIRules.ready_missiles(self: any): number
	local s = self.ctx.state
	if s == nil then
		return 0
	end
	local me = self.ctx:me()
	local cd = Rules().SILO_COOLDOWN_TICKS
	local n = 0
	for _, st in s.structures do
		if st.owner == me and st.kind == Defs.S_SILO and st.active_tick <= s.tick then
			local busy = 0
			for _, t in st.shots or {} do
				if t + cd > s.tick then
					busy += 1
				end
			end
			n += math.max(0, (st.level or 1) - busy)
		end
	end
	return n
end

--- Total gold for `amount` more of `kind` in a row (upgrades: each level at the next price).
function UIRules.bulk_cost(self: any, kind: string, amount: number): number
	local R = Rules()
	if UIRules.is_nuke(kind) then
		return R.nuke_cost(kind, if self.ctx.state then self.ctx.state.mirvs_launched else 0) * amount
	end
	local count = if self.ctx.state then R.cost_count_of(self.ctx.state, self.ctx:me(), kind) else 0
	local me = self.ctx:my()
	local mask = if me ~= nil then me.perks or 0 else 0
	local total = 0
	for i = 0, amount - 1 do
		total += War().price(mask, Defs.struct_kind_from_name(kind), R.build_cost(kind, count + i))
	end
	return total
end

--- The most of `kind` the local player can buy in a row now (gold; bombs: loaded missiles too).
function UIRules.bulk_max(self: any, kind: string, room: number?): number
	local o = self.ctx:my()
	local gold = if o ~= nil then (tonumber(o.gold) or 0) else 0
	local cap = UIRules.MAX_BULK
	if UIRules.is_nuke(kind) then
		cap = math.min(cap, self:ready_missiles())
	end
	-- (a defense post: the levels it has left)
	cap = math.min(cap, room or cap)
	local max = 0
	for n = 1, cap do
		if self:bulk_cost(kind, n) > gold then
			break
		end
		max = n
	end
	return max
end

--- The amount ring for `kind` (id prefix "build" / "nuke") when more than one is possible, else nil.
--- `room`: the levels the structure there can still gain.
function UIRules.bulk_ring(self: any, prefix: string, kind: string, room: number?): { any }?
	local max = self:bulk_max(kind, room)
	if max <= 1 then
		return nil
	end
	local steps = if UIRules.is_nuke(kind) then UIRules.NUKE_BULK_STEPS else UIRules.STRUCTURE_BULK_STEPS
	local slots = { 1, steps[1], steps[2], max }
	local ring = {}
	local nuke = UIRules.is_nuke(kind)
	local loaded = if nuke then self:ready_missiles() else math.huge
	for i, n in slots do
		local cost = self:bulk_cost(kind, n)
		local ok = n <= max
		local reason = ""
		if not ok then
			reason = if nuke and n > loaded
				then string.format("Only %d missile%s loaded", loaded, if loaded == 1 then "" else "s")
				elseif room ~= nil and n > room then "That's more than its top level"
				else "Not enough gold"
		end
		table.insert(ring, {
			id = string.format("%s:%s:%d", prefix, kind, n),
			-- (the fourth slot is the most affordable: its amount says how many)
			label = string.format("×%d · %s", n, T().fmt_cost(cost)),
			icon = kind,
			ok = ok,
			reason = reason,
			danger = nuke,
			cost = cost,
		})
	end
	return ring
end

--- A Rules constant by name (so the UI works before and after the Sim exposes it).
function UIRules.rules_const(cname: string, fallback: any): any
	local v = Rules()[cname]
	if v == nil then
		return fallback
	end
	return v
end

--- Radius (our tiles) a build tap searches the player's own land for a valid site
--- (15 full-size tiles).
function UIRules.snap_radius(): number
	return tonumber(UIRules.rules_const("BUILD_SNAP_RADIUS", 15.0 / Rules().K_LIN)) :: number
end

--- Friendly copy for Rules.placement reasons.
UIRules.PLACE_REASONS = {
	not_own = "Build on your own land",
	no_room = "No room here: structures need space",
	no_coast = "Ports must be on your coast",
	no_port = "Warships need a finished port on this water",
	no_airport = "Fighters need a finished airport",
	gold = "Not enough gold",
	invalid = "Can't build here",
}

--- Where a build tap at `tile` really lands:
---   * near an own structure of the same upgradable kind -> upgrade it (tile = that structure);
---   * else the nearest valid site on the player's own land connected to the tap, within
---     snap_radius(), at least STRUCT_MIN_DIST from every structure of any owner (ports: coast).
--- Nukes and warships aim exactly. Returns {ok, tile, reason, warn, upgrade, sid, level}.
function UIRules.resolve_placement(self: any, kind: string, tile: number): { [string]: any }
	local ctx = self.ctx
	local out =
		{ ok = false, tile = tile, reason = "", warn = "", upgrade = false, sid = 0, level = 1 } :: { [string]: any }
	local s = ctx.state
	if s == nil or tile < 0 then
		out.reason = "Point at the globe"
		return out
	end
	if UIRules.is_nuke(kind) then
		local pl = self:_placement_exact(kind, tile)
		out.ok = pl.ok
		out.reason = pl.reason
		out.warn = pl.warn
		return out
	end
	-- A defense post dropped on the icon of another joins it (its icon covers more ground than the
	-- distance the Sim joins posts at, on a map zoomed out).
	local post = War().POST_TYPE[Defs.struct_kind_from_name(kind)]
	if post ~= nil then
		tile = self:_post_under(tile)
	end
	-- The Sim's own algorithm (Rules.place_site via Rules.placement): snapped site or upgrade.
	local r = Rules().placement(s, ctx:me(), kind, tile)
	local code = tostring(r.reason or "")
	local rtile = tonumber(r.tile) or -1
	if kind == "fighter" then
		-- (it patrols anywhere on the map)
		out.port = rtile
		out.ok = code == ""
		out.code = code
		out.reason = if code ~= "" then (UIRules.PLACE_REASONS[code] or "Can't build here") else ""
		return out
	end
	if kind == "warship" then
		-- the tap picks the patrol target on the sea; Rules returns the launching port.
		out.port = rtile
		out.ok = code == "" and s.map:is_water(tile)
		out.tile = tile
		out.code = code
		if code == "" and not s.map:is_water(tile) then
			out.reason = "Tap the sea where the warship should patrol"
		elseif code ~= "" then
			out.reason = UIRules.PLACE_REASONS[code] or "Can't build here"
		end
		return out
	end
	-- Gold is shown on the slot itself; the preview still shows where it would go.
	out.ok = code == "" or code == "gold"
	out.tile = if rtile >= 0 then rtile else tile
	out.reason = if code ~= "" then (UIRules.PLACE_REASONS[code] or "Can't build here") else ""
	out.code = code
	local sid = tonumber(r.upgrade_sid) or 0
	if sid > 0 and s.structures[sid] ~= nil then
		out.upgrade = true
		out.sid = sid
		out.level = s.structures[sid].level + 1
		if post ~= nil then
			out.join = true
			out.level = math.min(out.level, Rules().POST_MAX_LEVEL)
		end
	end
	if code == "gold" then
		out.ok = false
	end
	return out
end

--- The tile of the local player's defense post whose icon `tile` is on, when it can take one more;
--- else `tile`.
function UIRules._post_under(self: any, tile: number): number
	local ctx = self.ctx
	local s = ctx.state
	local reach = tonumber(ctx:world_call("tiles_of_px", { UIRules.POST_JOIN_PX })) or 0
	local me = ctx:me()
	local W = s.map.W
	local best, bd = tile, reach * reach
	for _, st in s.structures do
		if st.owner ~= me or War().POST_TYPE[st.kind] == nil then
			continue
		end
		if st.level >= Rules().POST_MAX_LEVEL then
			continue
		end
		local dx, dy = st.tile % W - tile % W, st.tile // W - tile // W
		local d = dx * dx + dy * dy
		if d <= bd then
			best, bd = st.tile, d
		end
	end
	return best
end

--- {ok, reason, warn, tile, upgrade, level} for placing `kind` at `tile` (availability is checked
--- separately). Structures snap / upgrade like the Sim (resolve_placement).
function UIRules.placement(self: any, kind: string, tile: number): { [string]: any }
	if UIRules.is_nuke(kind) then
		return self:_placement_exact(kind, tile)
	end
	return self:resolve_placement(kind, tile)
end

--- True when a finished structure of `skind` of the local player's that can fire now is within the
--- reach of munition `nkind` from `tile` (no reach limit: any such structure).
function UIRules.in_reach(self: any, skind: number, nkind: number, tile: number): boolean
	local s = self.ctx.state
	if s == nil then
		return false
	end
	local R = s.rules or Rules()
	local me = self.ctx:me()
	local cd = R.RELOAD_TICKS[skind] or 0
	local range_d2 = s.map.range_d2
	for _, st in s.structures do
		if st.owner == me and st.kind == skind and st.active_tick <= s.tick then
			local busy = 0
			for _, t in st.shots or {} do
				if t + cd > s.tick then
					busy += 1
				end
			end
			local reach = R.launch_range(nkind, st.level)
			if busy < R.shot_slots(st.level) and (reach <= 0 or range_d2(st.tile, tile) <= reach * reach) then
				return true
			end
		end
	end
	return false
end

function UIRules._placement_exact(self: any, kind: string, tile: number): { [string]: any }
	local ctx = self.ctx
	local out = { ok = false, reason = "", warn = "" } :: { [string]: any }
	local s = ctx.state
	if s == nil or tile < 0 then
		out.reason = "Point at the globe"
		return out
	end
	local map = s.map
	local own = s:tile_owner(tile)
	local me = ctx:me()
	if UIRules.is_nuke(kind) then
		if own == me and own ~= 0 then
			out.reason = "That is your own land"
			return out
		end
		if not map:is_land(tile) and kind ~= "mirv" then
			out.warn = "Open water: little to hit"
		end
		if own ~= 0 and s:are_allies(me, own) then
			out.warn = "Breaks your alliance with " .. s:owner_name(own)
		end
		if kind == "mirv" and own == 0 then
			out.reason = "Target a nation"
			return out
		end
		if UIRules.is_strike(kind) then
			-- a strike never hits an ally, and an air strike needs a ready airfield within reach
			out.warn = ""
			if own ~= 0 and s:are_allies(me, own) then
				out.reason = "That is your ally's land"
				return out
			end
			if kind == "airstrike" and not self:in_reach(Defs.S_AIRFIELD, Defs.N_AIRSTRIKE, tile) then
				out.reason = "Out of your Bomber Strips' reach"
				return out
			end
			if own == 0 then
				out.warn = "Nobody's land: nothing to hit"
			end
		end
		out.ok = true
		return out
	end
	if kind == "fighter" then
		out.ok = true
		return out
	end
	if kind == "warship" then
		if map:is_water(tile) or own == me then
			out.ok = true
		else
			out.reason = "Target water near your ports"
		end
		return out
	end
	if own ~= me then
		out.reason = "Build on your own land"
		return out
	end
	if kind == "port" and not map:is_coastal(tile) then
		out.reason = "Ports must be on the coast"
		return out
	end
	-- Same test as the Sim: no structure closer than STRUCT_MIN_DIST (latitude-corrected circle).
	local md = Rules().STRUCT_MIN_DIST
	local min_d2 = md * md
	local range_d2 = Defs.range_d2
	for _, st in s.structures do
		if range_d2(tile, st.tile) < min_d2 then
			out.reason = "Too close to another structure"
			return out
		end
	end
	out.ok = true
	return out
end

-- ---------------------------------------------------------------------------------------------
-- Primary click
-- ---------------------------------------------------------------------------------------------

--- What a primary click on `tile` does:
--- Where a boat aimed at `tile` lands — the
--- nearest coastal tile of the same owner (unclaimed land for owner 0) that one of our coasts
--- reaches by sea, so clicking anywhere on a territory across the water works, not only its shore
--- pixel. Searches rings out to BOAT_SNAP_FULL full-size tiles; -1 when none.
UIRules.BOAT_SNAP_FULL = 120.0
--- La costa es siempre de la misma masa de tierra que `tile`. Si con su dueño ya hay frontera en otra parte (una isla
--- de un vecino), se busca en toda la isla.
function UIRules.boat_landing(self: any, tile: number): number
	local ctx = self.ctx
	local s = ctx.state
	if s == nil or tile < 0 then
		return -1
	end
	local map = s.map
	local borders = ctx.borders
	if map:is_coastal(tile) and borders:can_reach_by_sea(tile) then
		return tile
	end
	local own = s:tile_owner(tile)
	local W, H = map.W, map.H
	local k = tonumber(map.k_lin) or 1.0
	local rmax = math.ceil(UIRules.BOAT_SNAP_FULL / k)
	local cx, cy = tile % W, tile // W
	local best, best_d = -1, math.huge
	for r = 1, rmax do
		-- the ring at Chebyshev distance r
		for dy = -r, r do
			local y = cy + dy
			if y < 0 or y >= H then
				continue
			end
			local edge = dy == -r or dy == r
			local dx = -r
			while dx <= r do
				local x = cx + dx
				if x >= 0 and x < W then
					local t = y * W + x
					if map:is_coastal(t) and s:tile_owner(t) == own and borders:can_reach_by_sea(t) and borders:same_land(t, tile) then
						local d = dx * dx + dy * dy
						if d < best_d then
							best, best_d = t, d
						end
					end
				end
				dx += if edge then 1 else 2 * r
			end
		end
		-- a hit on ring r: nothing farther than r * sqrt(2) can be closer
		if best >= 0 and r * r >= best_d / 2 then
			break
		end
	end
	if best < 0 and own ~= 0 and borders:borders_owner(own) then
		for j = 0, (tonumber(map.coast_count) or 0) - 1 do
			local t = map:coast_tile(j)
			if s:tile_owner(t) == own then
				local dx, dy = t % W - cx, t // W - cy
				local d = dx * dx + dy * dy
				if d < best_d and borders:can_reach_by_sea(t) and borders:same_land(t, tile) then
					best, best_d = t, d
				end
			end
		end
	end
	return best
end

--- {type: spawn|expand|attack|boat|inspect|none, ok, reason, target, troops, verb, icon}
function UIRules.primary(self: any, tile: number): { [string]: any }
	local ctx = self.ctx
	local now = UICtx.msec()
	local t = if ctx.state ~= nil then ctx.state.tick else -1
	if
		tile == self._pc_tile
		and now - self._pc_msec < 400
		and t == self._pc_tick
		and math.abs(ctx.ratio - self._pc_ratio) < 1e-6
	then
		return table.clone(self._pc)
	end
	local res = self:_primary(tile)
	self._pc_tile = tile
	self._pc_msec = now
	self._pc_tick = t
	self._pc_ratio = ctx.ratio
	self._pc = res
	return table.clone(res)
end

--- Drops the primary() cache (tests / after the world changed under the same tick).
function UIRules.invalidate(self: any)
	self._pc_tile = -1
end

function UIRules._primary(self: any, tile: number): { [string]: any }
	local ctx = self.ctx
	local out =
		{ type = "none", ok = false, reason = "", target = 0, troops = 0.0, verb = "", icon = "info" } :: { [string]: any }
	local s = ctx.state
	if s == nil or tile < 0 or tile >= Defs.TILE_COUNT then
		return out
	end
	local map = s.map
	local me = ctx:me()
	local own = s:tile_owner(tile)
	out.target = own
	if me == 0 or not ctx:in_match() then
		out.type = "inspect"
		out.ok = own ~= 0
		return out
	end
	local o = ctx:my()
	if s.phase == Defs.PHASE_SPAWN or ctx:needs_spawn() then
		if o ~= nil and o.spawned and own == me then
			out.type = "inspect"
			out.ok = true
			return out
		end
		if s.phase == Defs.PHASE_SPAWN and ctx:by_countries() then
			local n = s:get_owner(own)
			if n ~= nil and n.kind == Defs.KIND_NATION then
				out.type = "spawn"
				out.ok = true
				out.verb = "Play as this country"
				out.icon = "target"
			elseif n ~= nil and n.kind == Defs.KIND_HUMAN then
				out.reason = "That country is taken. Pick another one"
			else
				out.reason = "Pick a country from the list or on the map"
			end
			return out
		end
		if map:is_contestable(tile) and own == 0 then
			out.type = "spawn"
			out.ok = true
			out.verb = "Start here"
			out.icon = "target"
		else
			out.reason = if map:is_land(tile) then "Pick unclaimed land" else "Pick land, not water"
		end
		return out
	end
	if s.phase ~= Defs.PHASE_PLAYING or o == nil or not o.alive then
		out.type = "inspect"
		out.ok = own ~= 0
		return out
	end
	if own == me or (own ~= 0 and s:are_allies(me, own)) then
		out.type = "inspect"
		out.ok = true
		return out
	end
	if not map:is_contestable(tile) then
		out.reason = if ctx:terrain_at(tile) == Defs.T_ICECAP then "Antarctica cannot be claimed" else ""
		return out
	end
	local share = ctx:order_ratio()
	local troops = ctx:troops_for_ratio()
	out.troops = troops
	if troops < 1.0 then
		-- (the floor under a new player's army: UICtx.troop_floor)
		out.floor = share < ctx.ratio
		out.reason = if out.floor then UICtx.data("Tutorial").FLOOR_REASON else "No troops available"
		return out
	end
	local land = false
	if s:borders_tile(me, tile) then
		land = true
	elseif own == 0 then
		local touch = ctx.borders:region_touches_me(tile)
		land = touch == 1 or (touch == -1 and ctx.borders:borders_here(0, tile))
	else
		-- (en una isla suya sin frontera con nosotros, en barco, aunque la haya en otra parte)
		land = ctx.borders:borders_here(own, tile)
	end
	if land then
		out.type = if own == 0 then "expand" else "attack"
		out.ok = true
		out.verb = if own == 0 then "Expand" else "Attack"
		out.icon = "attack"
		return out
	end
	local landing = self:boat_landing(tile)
	local fl = self:flight(tile)
	-- (both ways open: the player picks, UIInteract)
	out.by_air = fl ~= nil and fl.ok
	local max_boats = self:max_boats()
	if fl ~= nil and (landing < 0 or (fl.ok and self:transports() >= max_boats)) then
		out.type = "fly"
		out.ok = fl.ok
		out.reason = fl.reason
		out.verb = "Air landing"
		out.icon = "plane"
		return out
	end
	if landing >= 0 then
		out.boat_tile = landing
		if self:transports() >= max_boats then
			out.type = "boat"
			out.reason = string.format("All %d transports at sea", max_boats)
			out.icon = "boat"
			return out
		end
		out.type = "boat"
		out.ok = true
		out.verb = "Boat invasion"
		out.icon = "boat"
		return out
	end
	out.reason = if own == 0 then "Out of reach: expand toward it" else "No border or sea route"
	return out
end

function UIRules.primary_intent(self: any, tile: number, action: { [string]: any }): { [string]: any }
	local ty = tostring(action.type or "")
	if ty == "spawn" then
		return { type = "spawn", tile = tile }
	elseif ty == "expand" or ty == "attack" then
		return { type = "attack", tile = tile, ratio = self.ctx:order_ratio(), troops = self.ctx:order_split() }
	elseif ty == "boat" then
		return { type = "boat", tile = tonumber(action.boat_tile) or tile, ratio = self.ctx:order_ratio(), troops = self.ctx:order_split() }
	elseif ty == "fly" then
		return { type = "fly", tile = tile, ratio = self.ctx:order_ratio(), troops = self.ctx:order_split() }
	end
	return {}
end

--- Short sentence for the floating confirmation ("Attacking Brazil with 24.5K").
function UIRules.confirm_text(self: any, action: { [string]: any }): string
	local s = self.ctx.state
	local troops = T().fmt_troops(tonumber(action.troops) or 0.0)
	local target = tonumber(action.target) or 0
	local ty = tostring(action.type or "")
	if ty == "spawn" then
		return "Starting position set"
	elseif ty == "expand" then
		return "Expanding with " .. troops
	elseif ty == "attack" then
		return string.format("Attacking %s with %s", s:owner_name(target), troops)
	elseif ty == "boat" then
		if target == 0 then
			return "Boat launched with " .. troops
		end
		return string.format("Invading %s by sea with %s", s:owner_name(target), troops)
	elseif ty == "fly" then
		return "Plane taking off with " .. troops
	end
	return ""
end

-- ---------------------------------------------------------------------------------------------
-- Radial menu
-- ---------------------------------------------------------------------------------------------

--- Items: {id, label, icon, ok, reason, danger, sub: {items}}
--- A donation to ally `own` at the current attack ratio, limited to the ally's troop headroom.
--- The Sim accepts any amount (rule unchanged), but troops above the cap evaporate on the next tick
--- (Rules.troop_growth snaps to the cap), so the UI never sends more than fits (review P1-5).
--- Returns { amount, want, room, cap, capped (amount < want), full (no useful room: < 1 % of cap) }.
function UIRules.donate_plan(self: any, own: number): { [string]: any }
	local ctx = self.ctx
	local want = Defs.trunc(ctx:troops_for_ratio())
	local s = ctx.state
	local o = if s ~= nil and own ~= 0 then s:get_owner(own) else nil
	local cap = if o ~= nil then (tonumber(o.max_troops) or 0) else 0
	local room = want
	if cap > 0 then
		room = math.max(0, math.floor(cap - (tonumber(o.troops) or 0)))
	end
	local amount = math.max(0, math.min(want, room))
	return {
		amount = amount,
		want = want,
		room = room,
		cap = cap,
		capped = amount < want,
		full = cap > 0 and room < math.max(1.0, cap * 0.01),
	}
end

--- Spying on `own`: { level (what we see now), next, cost, ok, reason }, or nil where there is
--- nothing to spy on (ourselves, a teammate, a tribe).
function UIRules.spy(self: any, own: number): any
	local ctx = self.ctx
	local s = ctx.state
	local o = if s ~= nil and own ~= 0 then s:get_owner(own) else nil
	local me = ctx:my()
	if o == nil or me == nil or own == ctx:me() or o.kind == Defs.KIND_TRIBE or not o.alive or s:same_team(ctx:me(), own) then
		return nil
	end
	local w = War()
	local paid = if (o.intel_until or 0) > s.tick then o.spied or 0 else 0
	local next_level = math.min(paid + 1, w.SPY_MAX)
	local cost = w.spy_cost(me.perks or 0, next_level, s:land_share(own))
	local poor = (me.gold or 0) < cost
	return {
		level = o.intel,
		next = next_level,
		cost = cost,
		ok = not poor,
		reason = if poor then "Need " .. T().fmt_num(cost - me.gold) .. " more gold" else "",
	}
end

--- What the next spying level tells.
UIRules.SPY_TELLS = {
	"their power: soldiers, tanks and planes",
	"their gold and barracks",
	"their upgrades",
	"their secret mission and nukes",
}

--- Hover card rows with what we know of owner `own`.
function UIRules.intel_rows(self: any, own: number): { any }
	local ctx = self.ctx
	local Th = T()
	local s = ctx.state
	local o = s:get_owner(own)
	local me = ctx:me()
	local w = War()
	local rows = {}
	if o == nil or o.kind == Defs.KIND_TRIBE then
		return rows
	end
	local names = { "Soldiers", "Tanks", "Planes" }
	-- (their military power, against ours: spied on, or with the Military radar)
	local theirs, ours = self:power_of(o), self:power_of(ctx:my())
	if theirs ~= nil then
		local col = if own == me or ours == nil then Th.AMBER elseif theirs > ours then Th.RED else Th.GREEN
		table.insert(rows, {
			"Military power",
			if own == me or ours == nil
				then Th.fmt_troops(theirs)
				else string.format("%s · yours %s", Th.fmt_troops(theirs), Th.fmt_troops(ours)),
			col,
		})
	elseif own ~= me then
		table.insert(rows, { "Military power", "spy on them to see it", Th.TEXT_3 })
	end
	if o.army ~= nil then
		for i, name in names do
			table.insert(
				rows,
				{ name, if o.room ~= nil then Th.fmt_troops(o.army[i]) .. " / " .. Th.fmt_troops(o.room[i]) else Th.fmt_troops(o.army[i]), Th.TEXT }
			)
		end
	else
		-- a war shows which types they have, never how many
		for _, a in s.attacks do
			local mix = if a.attacker == own and a.target == me
				then a.mix
				elseif a.attacker == me and a.target == own then a.dmix
				else nil
			if mix ~= nil then
				local q = { w.mix_parts(mix) }
				local seen = {}
				for i, name in names do
					if q[i] > 0 then
						table.insert(seen, name)
					end
				end
				table.insert(rows, { "Seen fighting", table.concat(seen, " · "), Th.TEXT })
				break
			end
		end
	end
	if o.room ~= nil then
		table.insert(rows, { "Gold", Th.fmt_num(o.gold), Th.GOLD })
	end
	if o.intel >= 3 and o.intel < 9 then
		local n = 0
		for p = 0, w.PERK_COUNT - 1 do
			if w.has(o.perks, p) then
				n += 1
				if n <= 4 then
					table.insert(rows, { if n == 1 then "Upgrades" else "", UIRules.perk_name(p), Th.TEXT })
				end
			end
		end
		if n > 4 then
			table.insert(rows, { "", string.format("%d more", n - 4), Th.TEXT_3 })
		end
	end
	if own ~= me then
		local m = if o.intel == 4 then self:mission(o) else nil
		if m ~= nil then
			table.insert(rows, { "Secret mission", m.text .. " · " .. m.num, Th.AMBER })
		end
		if o.nuke_ready then
			table.insert(rows, { "Warning", "ready to launch a nuke", Th.RED })
		end
		local foe = not s:are_allies(me, own)
		if foe and self:dug_in(own) then
			table.insert(rows, { "Dug in", "+25% defence", Th.ORANGE })
		end
		local r = s.revenge[own]
		if r ~= nil and r.until_tick > s.tick then
			table.insert(rows, {
				"Revenge",
				string.format("+%d%% strength · %ds", if r.hit then 30 else 15, math.ceil((r.until_tick - s.tick) / Defs.TICK_RATE)),
				Th.GREEN,
			})
		end
		if o.intel_until > s.tick and o.intel < 5 then
			table.insert(rows, {
				"Your spies",
				string.format("level %d · %ds", o.intel, math.ceil((o.intel_until - s.tick) / Defs.TICK_RATE)),
				Th.VIOLET,
			})
		end
	end
	return rows
end

function UIRules.perk_name(p: number): string
	return War().PERK_NAMES[p]
end

--- Is `own` dug in against us: it hasn't attacked us for a while (War.TRENCH_TICKS)? (Followed from the
--- attacks the UI sees: note_attacks, every quarter of a second.)
function UIRules.dug_in(self: any, own: number): boolean
	local s = self.ctx.state
	local o = s:get_owner(own)
	local w = War()
	local wait = if o ~= nil and w.has(o.perks or 0, w.PERK.trench) then w.TRENCH_TICKS_PERK else w.TRENCH_TICKS
	local last = math.max(self._hit_tick[own] or 0, s.playing_since or 0)
	return s.phase == Defs.PHASE_PLAYING and s.tick - last >= wait
end

function UIRules.note_attacks(self: any)
	local s = self.ctx.state
	local me = self.ctx:me()
	if s ~= self._hit_state then
		self._hit_state = s
		self._hit_tick = {}
	end
	if s ~= nil and me ~= 0 then
		for _, a in s.attacks do
			if a.target == me then
				self._hit_tick[a.attacker] = s.tick
			end
		end
	end
end

--- An owner's secret mission: { text, short, num } or nil.
function UIRules.mission(self: any, o: any): any
	local m = o.mission
	if m == nil or m[1] <= 0 then
		return nil
	end
	local Th = T()
	local kind, who, v, goal = m[1], m[2], m[3], m[4]
	local w = War()
	local text, short
	local num = string.format("%d / %d", math.min(v, goal), goal)
	if kind == w.M_CONQUER then
		text, short = string.format("Conquer %d countries", goal), "Conquer"
	elseif kind == w.M_HUNT then
		text = string.format("Conquer %s yourself", self.ctx.state:owner_name(who))
		short = string.format("Conquer %s", self.ctx.state:owner_name(who))
	elseif kind == w.M_LAND then
		text, short = string.format("Hold %d%% of the land", goal), "Hold land"
		num = string.format("%d%% / %d%%", math.min(v, goal), goal)
	elseif kind == w.M_BARRACKS then
		text, short = "Have two levels of each barracks", "Barracks"
	elseif kind == w.M_TRADE then
		text, short = "Earn 1M gold from trade", "Trade"
		num = string.format("%s / 1M", tostring(math.min(v, goal) // 1000) .. "K")
	elseif kind == w.M_LANDINGS then
		text, short = string.format("Land %d invasions by sea", goal), "Land by sea"
	elseif kind == w.M_TANKS or kind == w.M_PLANES then
		local tanks = kind == w.M_TANKS
		text = if tanks then "Have 15K tanks at home" else "Have 15K planes at home"
		short = if tanks then "Tanks" else "Planes"
		num = string.format("%dK / %dK", math.min(v, goal) // 10000, goal // 10000)
	elseif kind == w.M_TRIBES then
		text, short = string.format("Conquer %d tribes", goal), "Tribes"
	else
		text, short = string.format("Spy on rivals %d times", goal), "Spy"
	end
	return { text = text, short = short, num = num }
end

function UIRules.radial_items(self: any, tile: number): { { [string]: any } }
	local ctx = self.ctx
	local items = {}
	local s = ctx.state
	if s == nil or tile < 0 then
		return items
	end
	local me = ctx:me()
	local own = s:tile_owner(tile)
	local playing = s.phase == Defs.PHASE_PLAYING and ctx:alive_player() and not ctx:needs_spawn()
	local land = s.map:is_contestable(tile)

	if playing and land and own ~= me and not s:are_allies(me, own) then
		local p = self:primary(tile)
		local is_boat = tostring(p.type) == "boat" or tostring(p.type) == "fly"
		local verb = if own == 0 then "Expand" else "Attack"
		local atk =
			{ id = "attack", label = verb, icon = "attack", ok = p.ok and not is_boat, reason = "", danger = false }
		if is_boat then
			atk.reason = if p.type == "fly" then "No border or sea route" else "No land border: send a boat"
		elseif not p.ok then
			atk.reason = tostring(p.reason)
		end
		table.insert(items, atk)
		local boat = { id = "boat", label = "Boat", icon = "boat", ok = false, reason = "", danger = false }
		if self:boat_landing(tile) < 0 then
			boat.reason = if s.map:is_coastal(tile)
				then "None of your coasts reach it"
				else "No coast of theirs within reach"
		elseif self:transports() >= self:max_boats() then
			boat.reason = "All transports are at sea"
		elseif ctx:troops_for_ratio() < 1.0 then
			boat.reason = "No troops available"
		else
			boat.ok = true
		end
		table.insert(items, boat)
		local fl = if is_boat then self:flight(tile) else nil
		if fl ~= nil then
			table.insert(items, { id = "fly", label = "Plane", icon = "plane", ok = fl.ok, reason = fl.reason, danger = false, cost = fl.cost })
		end
	end

	if playing and own ~= me and me ~= 0 then
		for _, a in s.attacks do
			if a.attacker == me and a.target == own then
				table.insert(
					items,
					{ id = "retreat", label = "Retreat", icon = "retreat", ok = true, reason = "", danger = false }
				)
				break
			end
		end
	end

	if playing and own == me then
		-- (a ring holds eight at most: the buildings by what they are for, UIRules.BUILD_GROUPS; the
		-- Arsenal's structures the player has unlocked with the weapons)
		for _, g in UIRules.BUILD_GROUPS do
			local sub = {}
			for _, k in g.kinds do
				if self:arsenal_locked(k) then
					continue
				end
				local av = self:availability(k)
				local pl = self:placement(k, tile)
				local ok = av.ok and pl.ok
				local reason = if not av.ok then tostring(av.reason) else tostring(pl.reason)
				table.insert(sub, {
					id = "build:" .. k,
					label = UIRules.SHORT[k],
					icon = k,
					ok = ok,
					reason = reason,
					danger = false,
					cost = av.cost,
					-- an existing structure here: level it up several times at once (bulk upgrade)
					sub = if ok and pl.upgrade then self:bulk_ring("build", k, Rules().max_level(Defs.struct_kind_from_name(k)) - pl.level + 1) else nil,
				})
			end
			table.insert(
				items,
				{ id = "build", label = g.label, icon = g.icon, ok = true, reason = "", danger = false, sub = sub }
			)
		end
	end

	-- what can be launched at the tile: the bombs with a silo, and the Arsenal's munitions the player
	-- has unlocked (a strike with its own structure)
	local launch_kinds = {}
	if playing and own ~= me and me ~= 0 then
		local kinds = table.clone(UIRules.NUKE_KINDS)
		for _, k in UIRules.ARSENAL_NUKES do
			if not self:arsenal_locked(k) then
				table.insert(kinds, k)
			end
		end
		for _, k in kinds do
			if self:struct_count(UIRules.launcher(k)) > 0 then
				table.insert(launch_kinds, k)
			end
		end
	end
	if #launch_kinds > 0 then
		local nsub = {}
		for _, k2 in launch_kinds do
			local av2 = self:availability(k2)
			local pl2 = self:placement(k2, tile)
			local ok2 = av2.ok and pl2.ok
			table.insert(nsub, {
				id = "nuke:" .. k2,
				label = UIRules.SHORT[k2],
				icon = k2,
				ok = ok2,
				reason = if not av2.ok then tostring(av2.reason) else tostring(pl2.reason),
				danger = true,
				cost = av2.cost,
				-- atom bombs stack (x2 against a SAM): a bulk launch
				sub = if ok2 and k2 == "atom" then self:bulk_ring("nuke", k2) else nil,
			})
		end
		local only_strikes = self:struct_count(Defs.S_SILO) == 0
		table.insert(items, {
			id = "nuke",
			label = if only_strikes then "Strike" else "Nuke",
			icon = if only_strikes then launch_kinds[1] else "atom",
			ok = true,
			reason = "",
			danger = true,
			sub = nsub,
		})
	end

	if playing and own ~= 0 and own ~= me then
		local target_info = s:get_owner(own)
		if s:are_allies(me, own) then
			local plan = self:donate_plan(own)
			table.insert(items, {
				id = "donate",
				label = "Donate",
				icon = "donate",
				ok = plan.want >= 1 and not plan.full,
				reason = if plan.want < 1 then "No troops to spare" elseif plan.full then "At their troop cap" else "",
				danger = false,
				troops = plan.amount,
				capped = plan.capped,
			})
			-- the last ALLIANCE_EXTEND_WINDOW_TICKS: ask to renew (renewed once both asked)
			local ai = s:alliance_info(me, own)
			if ai ~= nil and ai.in_window then
				table.insert(items, {
					id = "ally_extend",
					label = "Renew",
					icon = "alliance",
					ok = ai.can_extend,
					reason = if ai.me_asked then "Renewal asked" else "",
					danger = false,
				})
			end
			-- (a teammate is no alliance: nothing to betray)
			if s:has_alliance(me, own) then
				table.insert(
					items,
					{ id = "ally_break", label = "Betray", icon = "betray", ok = true, reason = "", danger = true }
				)
			end
		elseif s:has_request(own, me) then
			table.insert(
				items,
				{ id = "ally_accept", label = "Accept", icon = "alliance", ok = true, reason = "", danger = false }
			)
		elseif s:has_request(me, own) then
			table.insert(items, {
				id = "ally_request",
				label = "Ally",
				icon = "alliance",
				ok = false,
				reason = "Request pending",
				danger = false,
			})
		elseif target_info ~= nil and target_info.alive then
			-- a new request waits 30 s after the previous one (Rules.ALLY_REQUEST_COOLDOWN_TICKS)
			local wait = s:request_cooldown_left(me, own)
			table.insert(items, {
				id = "ally_request",
				label = "Ally",
				icon = "alliance",
				ok = wait <= 0,
				reason = if wait > 0 then string.format("Wait %ds", math.ceil(wait / Defs.TICK_RATE)) else "",
				danger = false,
			})
		end
	end

	if playing and own ~= 0 and own ~= me then
		local sp = self:spy(own)
		if sp ~= nil then
			table.insert(items, {
				id = "spy",
				label = "Spy",
				icon = "spy",
				ok = sp.ok,
				reason = sp.reason,
				danger = false,
				cost = sp.cost,
			})
		end
		local mine = ctx:my()
		local st = ctx:structure_at(tile, 1)
		if
			mine ~= nil
			and War().has(mine.perks, War().PERK.sabotage)
			and st ~= nil
			and st.owner == own
			and War().IS_BARRACKS[st.kind]
			and not s:are_allies(me, own)
		then
			local wait = (mine.sabotage_ready or 0) - s.tick
			local poor = mine.gold < War().SABOTAGE_COST
			table.insert(items, {
				id = "sabotage",
				label = "Sabotage",
				icon = "sabotage",
				ok = wait <= 0 and not poor,
				reason = if wait > 0
					then string.format("Wait %ds", math.ceil(wait / Defs.TICK_RATE))
					elseif poor then "Not enough gold"
					else "",
				danger = true,
				cost = War().SABOTAGE_COST,
			})
		end
	end
	table.insert(items, { id = "focus", label = "Focus", icon = "target", ok = true, reason = "", danger = false })
	if own ~= 0 then
		table.insert(items, { id = "info", label = "Info", icon = "info", ok = true, reason = "", danger = false })
	end
	return items
end

return UIRules
