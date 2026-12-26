--!native
-- Mixin (installed after SimAttacks and SimStructures): the army of three types, the barracks' areas,
-- trenches, espionage, research, the defense posts' shots, revenge, continents and secret
-- missions (rules: War).
--
-- An owner's home army is `o_troops` (everyone) with its tank share `o_ft` and plane share `o_fa`;
-- soldiers are the rest. Every loss that is not type by type leaves the shares alone. Attacks and
-- transports carry their own shares (a.ft / a.fa, u.ft / u.fa).

local Defs = require("./Defs")
local Ev = require("./Ev")
local Rules = require("./Rules")
local War = require("./War")
local SimState = require("./SimState")

local STRUCT_KINDS = SimState.STRUCT_KINDS or 16
local MAXO = Defs.MAX_OWNERS
local KIND_TRIBE = Defs.KIND_TRIBE
local KIND_NATION = Defs.KIND_NATION
local KIND_HUMAN = Defs.KIND_HUMAN
local S_CITY = Defs.S_CITY
local S_TANKS = Defs.S_TANKS
local S_AIRBASE = Defs.S_AIRBASE
local PERK = War.PERK
local has = War.has

local readi32 = buffer.readi32

local function filled(n: number, v: any): { [number]: any }
	local t = table.create(n)
	for i = 0, n - 1 do
		t[i] = v
	end
	return t
end

local SimWar = {}

--- The nation / novice / tribe multiplier on barracks room.
local function barracks_mult(kind: number, difficulty: number): number
	if kind == KIND_TRIBE then
		return 0.0
	elseif kind == KIND_NATION then
		return Rules.NATION_TROOP_MULT[math.clamp(difficulty, 0, 2)]
	end
	return 1.0
end

function SimWar.install(C: any)
	function C._init_war(self: any)
		self.o_ft = filled(MAXO, 0.0)
		self.o_fa = filled(MAXO, 0.0)
		--- Room per type (soldiers, tanks, planes); o_cap is their sum.
		self.o_cs = filled(MAXO, 0.0)
		self.o_ct = filled(MAXO, 0.0)
		self.o_ca = filled(MAXO, 0.0)
		self.o_peak = filled(MAXO, 0)
		--- Research: upgrades owned (bit mask), the one under way (-1 none), what it still takes (ticks with
		--- one research center) and the one that starts next, as soon as there is gold for it.
		self.o_perks = filled(MAXO, 0)
		self.o_rperk = filled(MAXO, -1)
		self.o_rwork = filled(MAXO, 0.0)
		--- 1: its upgrades are researched on their own, the cheapest first (intent "auto_perk")
		self.o_rauto = filled(MAXO, 0)
		self.o_rnext = filled(MAXO, -1)
		self.o_blitz_until = filled(MAXO, 0)
		self.o_blitz_ready = filled(MAXO, 0)
		self.o_sab_ready = filled(MAXO, 0)
		--- Growth multiplier (revenge) and continent bonuses per owner: gold, soldiers, tanks, planes.
		self.o_grow = filled(MAXO, 1.0)
		self.o_bgold = filled(MAXO, 0.0)
		self.o_bs = filled(MAXO, 0.0)
		self.o_bt = filled(MAXO, 0.0)
		self.o_ba = filled(MAXO, 0.0)
		--- attacker * 1024 + target -> tick that attack last advanced (trenches).
		self.war_tick = {} :: { [number]: number }
		--- Finished barracks per owner { {tile, level, sid} ... }, rebuilt when `_barracks_dirty`.
		self.barracks = {} :: { [number]: { { number } } }
		self._barracks_dirty = true
		--- { owner, kind, level, until_tick, sid } barracks stopped by saboteurs.
		self.sabotaged = {} :: { { number } }
		--- viewer * 1024 + about -> { level, until_tick }
		self.intel = {} :: { [number]: { number } }
		--- victim * 1024 + traitor -> { until_tick, hit back }; and the pairs already avenged.
		self.revenge = {} :: { [number]: { any } }
		self._revenge_used = {} :: { [number]: boolean }
		self.regions = nil :: any
		self.region_holder = {} :: { [number]: number }
		self._region_given = {} :: { [number]: boolean }
		self._region_share = {} :: { [number]: { [number]: number } }
		--- Missions: kind (0 none), parameter, progress, done so far, tick of the next one.
		self.o_mission = filled(MAXO, 0)
		self.o_mparam = filled(MAXO, 0)
		self.o_mprog = filled(MAXO, 0)
		self.o_mdone = filled(MAXO, 0)
		self.o_mnext = filled(MAXO, 0)
		self.o_conquered = filled(MAXO, 0)
		self.o_ai_branch = filled(MAXO, -1)
	end

	-- =========================================================================================
	-- Army shares
	-- =========================================================================================

	--- Adds `n` troops with tank share `ft` and plane share `fa` to `id`'s home army.
	function C.give_troops(self: any, id: number, n: number, ft: number, fa: number)
		if n <= 0 then
			return
		end
		local old = math.max(self.o_troops[id], 0.0)
		local all = old + n
		self.o_ft[id] = (old * self.o_ft[id] + n * ft) / all
		self.o_fa[id] = (old * self.o_fa[id] + n * fa) / all
		self.o_troops[id] = all
	end

	--- Takes the shares `rs`, `rt`, `ra` (0..1) of `id`'s soldiers, tanks and planes from home.
	--- Returns the troops (whole) and their tank and plane shares.
	function C.take_split(self: any, id: number, rs: number, rt: number, ra: number): (number, number, number)
		local all = self.o_troops[id]
		local t = all * self.o_ft[id]
		local a = all * self.o_fa[id]
		local s = math.max(all - t - a, 0.0)
		local ns, nt, na = s * math.clamp(rs, 0, 1), t * math.clamp(rt, 0, 1), a * math.clamp(ra, 0, 1)
		local sum = ns + nt + na
		local n = math.floor(sum)
		if n < 1 then
			return 0.0, 0.0, 0.0
		end
		local left = all - n
		self.o_troops[id] = left
		if left >= 1 then
			self.o_ft[id] = math.clamp((t - nt) / left, 0, 1)
			self.o_fa[id] = math.clamp((a - na) / left, 0, 1)
		end
		return n, nt / sum, na / sum
	end

	--- Room per type and one tick of growth, for owner `id` (`tkind` / `tdiff`: whose numbers it
	--- plays with). Types over their room shrink slowly.
	function C._army_tick(self: any, id: number, tkind: number, tdiff: number)
		local tiles = self.o_tiles[id]
		local all = self.o_troops[id]
		local land = self.R.max_troops(tkind, tiles, 0, tdiff)
		if tiles > self.o_peak[id] then
			self.o_peak[id] = tiles
		end
		if tkind == KIND_TRIBE then
			self.o_cap[id] = land
			self.o_cs[id] = land
			self.o_troops[id] = all + Rules.troop_growth_applied(tkind, all, land, tdiff)
			return
		end
		local o_alevel = self.o_alevel
		local b = id * STRUCT_KINDS
		local bm = barracks_mult(tkind, tdiff)
		if has(self.o_perks[id], PERK.drill) then
			bm *= War.DRILL_MULT
		end
		local ROOM = War.BARRACKS_TROOPS
		local cs = (land + o_alevel[b + S_CITY] * ROOM[0] * bm) * (1.0 + self.o_bs[id])
		local ct = o_alevel[b + S_TANKS] * ROOM[1] * bm * (1.0 + self.o_bt[id])
		local ca = o_alevel[b + S_AIRBASE] * ROOM[2] * bm * (1.0 + self.o_ba[id])
		local cap = cs + ct + ca
		self.o_cs[id] = cs
		self.o_ct[id] = ct
		self.o_ca[id] = ca
		self.o_cap[id] = cap
		local g = Rules.army_growth(tkind, all, tdiff) * self.o_grow[id]
		local t = all * self.o_ft[id]
		local a = all * self.o_fa[id]
		local s = all - t - a
		local ps, pt, pa = 1.0, 1.0, 1.0
		if #self.sabotaged > 0 then
			for _, e in self.sabotaged do
				if e[1] == id then
					local k = e[2]
					local f = 1.0 - math.min(1.0, e[3] / math.max(o_alevel[b + k], 1))
					if k == S_CITY then
						ps *= math.max(f, 0.3) -- (the land still raises soldiers)
					elseif k == S_TANKS then
						pt *= f
					else
						pa *= f
					end
				end
			end
		end
		local OVER = War.OVER_DECAY
		local gs = if s > cs then (cs - s) * OVER else g * ps * cs / cap * (1.0 - s / cs)
		local gt = if t > ct then (ct - t) * OVER else (if ct > 0 then g * pt * ct / cap * (1.0 - t / ct) else 0.0)
		local ga = if a > ca then (ca - a) * OVER else (if ca > 0 then g * pa * ca / cap * (1.0 - a / ca) else 0.0)
		local real = all + gs + gt + ga
		self.o_troops[id] = all + Defs.trunc(gs + gt + ga)
		if real >= 1.0 and (t > 0 or a > 0 or ct > 0 or ca > 0) then
			self.o_ft[id] = math.clamp((t + gt) / real, 0, 1)
			self.o_fa[id] = math.clamp((a + ga) / real, 0, 1)
		end
	end

	--- Levels of all three barracks kinds `id` holds.
	function C.barracks_levels(self: any, id: number): number
		local b = id * STRUCT_KINDS
		return self.o_slevel[b + S_CITY] + self.o_slevel[b + S_TANKS] + self.o_slevel[b + S_AIRBASE]
	end

	-- =========================================================================================
	-- The barracks' areas
	-- =========================================================================================

	function C._barracks_of(self: any, id: number): { { number } }
		if self._barracks_dirty then
			self._barracks_dirty = false
			local out = {}
			local IS = War.IS_BARRACKS
			for _, s in self.struct_list do
				if not s.dead and s.active and IS[s.kind] then
					local l = out[s.owner]
					if l == nil then
						l = {}
						out[s.owner] = l
					end
					l[#l + 1] = { s.tile, s.level, s.sid }
				end
			end
			self.barracks = out
		end
		return self.barracks[id] or {}
	end

	--- What an army of `id` fights harder at tile `t`: AREA_BONUS inside the area of one of its barracks.
	function C.supply_at(self: any, id: number, t: number): number
		if t < 0 or self.o_kind[id] == KIND_TRIBE then
			return 1.0
		end
		local range_d2 = self.range_d2
		local K = self.R.K_LIN
		for _, b in self:_barracks_of(id) do
			local r = War.supply_range(b[2], self.o_perks[id]) / K
			if range_d2(b[1], t) <= r * r then
				local off = false
				for _, e in self.sabotaged do
					off = off or e[5] == b[3]
				end
				if not off then
					return War.AREA_BONUS
				end
			end
		end
		return 1.0
	end

	-- =========================================================================================
	-- Combat modifiers
	-- =========================================================================================

	--- Is `d` dug in against `at` (it hasn't attacked it for a while)?
	function C.entrenched(self: any, d: number, at: number): boolean
		if self.o_kind[d] == KIND_TRIBE then
			return false
		end
		local last = math.max(self.war_tick[d * 1024 + at] or 0, self.playing_since)
		return self.tick - last >= (if has(self.o_perks[d], PERK.trench) then War.TRENCH_TICKS_PERK else War.TRENCH_TICKS)
	end

	--- What `id` fights harder with against `foe` after its betrayal.
	function C.revenge_mult(self: any, id: number, foe: number): number
		if next(self.revenge) == nil then
			return 1.0
		end
		local r = self.revenge[id * 1024 + foe]
		if r == nil or r[1] <= self.tick then
			return 1.0
		end
		return if r[2] then War.REVENGE_HIT_MULT else War.REVENGE_MULT
	end

	--- The defender's power over the attacker's at attack `a`'s front.
	function C.front_ratio(self: any, a: any): number
		local at, tg = a.attacker, a.target
		local tick = self.tick
		if a.sup_tick == nil or tick - a.sup_tick >= 10 then
			a.sup_tick = tick
			a.sup = self:supply_at(at, a.last_tile)
			a.supd = self:supply_at(tg, a.last_tile)
		end
		local pa, pd = self.o_perks[at], self.o_perks[tg]
		local gt, ga = self.o_ft[tg], self.o_fa[tg]
		local att = War.eff(
			a.ft,
			a.fa,
			(if has(pa, PERK.air) then War.AIR_MULT else 1.0) * (if has(pd, PERK.flak) then War.FLAK_MULT else 1.0)
		) * a.sup * self:revenge_mult(at, tg)
		local def = War.eff(
			gt,
			ga,
			(if has(pd, PERK.air) then War.AIR_MULT else 1.0) * (if has(pa, PERK.flak) then War.FLAK_MULT else 1.0)
		) * a.supd * self:revenge_mult(tg, at)
		if has(pa, PERK.elite) then
			att *= War.ELITE_MULT
		end
		if has(pa, PERK.breakthrough) then
			att *= War.BREAK_MULT
		end
		if has(pd, PERK.elite) then
			def *= War.ELITE_MULT
		end
		if has(pd, PERK.reserves) then
			def *= War.RESERVES_MULT
		end
		if self:entrenched(tg, at) then
			def *= 1.0 + (War.TRENCH_BONUS - 1.0) * (if has(pa, PERK.siege) then War.SIEGE_KEEP else 1.0)
		end
		if has(pd, PERK.last) and self.o_tiles[tg] < War.LAST_BELOW * self.o_peak[tg] then
			def *= War.LAST_MULT
		end
		return math.max(self.o_troops[tg], 0.0) * def / math.max(a.troops * att, 1.0)
	end

	--- Attack `a`'s ATTACK event tail: both mixes and the attacker's share of the power (0..100).
	function C._front_info(self: any, a: any): (number, number, number)
		if a.target == 0 then
			return War.mix_code(a.ft, a.fa), 0, 100
		end
		local r = self:front_ratio(a)
		return War.mix_code(a.ft, a.fa),
			War.mix_code(self.o_ft[a.target], self.o_fa[a.target]),
			math.floor(100 / (1 + r) + 0.5)
	end

	-- =========================================================================================
	-- Conquest: missions
	-- =========================================================================================

	--- `by` took all of `victim` (once per victim): the missions it counts for.
	function C._war_conquest(self: any, victim: number, by: number)
		if by <= 0 or self.o_alive[by] == 0 or self.o_kind[by] == KIND_TRIBE then
			return
		end
		if self.o_kind[victim] == KIND_TRIBE then
			self:_mission_add(by, War.M_TRIBES, 1)
			return
		end
		self.o_conquered[by] += 1
		self:_mission_add(by, War.M_CONQUER, 1)
		for id = 1, self.owner_total do
			if self.o_mission[id] == War.M_HUNT and self.o_mparam[id] == victim then
				if id == by then
					self:_mission_add(id, War.M_HUNT, 1)
				else
					self:_new_mission(id) -- (someone else got there first)
				end
			end
		end
	end

	-- =========================================================================================
	-- Research
	-- =========================================================================================

	--- Finished research centers (levels) of `id`.
	function C.labs(self: any, id: number): number
		return self.o_alevel[id * STRUCT_KINDS + Defs.S_LAB]
	end

	function C._start_perk(self: any, id: number, p: number)
		self.o_gold[id] -= War.perk_cost(p)
		self.o_rperk[id] = p
		self.o_rwork[id] = War.PERK_TICKS[p % War.BRANCH_SIZE]
		if self.o_rnext[id] == p then
			self.o_rnext[id] = -1
		end
		self._intel_now = true
	end

	--- Researches upgrade `p`: at once (paid now) when nothing is under way and there is gold for it, else
	--- it is the next one (asked for again: no longer).
	function C.buy_perk(self: any, id: number, p: number): boolean
		if p < 0 or p >= War.PERK_COUNT or self.o_kind[id] == KIND_TRIBE then
			return false
		end
		if self.o_rnext[id] == p then
			self.o_rnext[id] = -1
			self._intel_now = true
			return true
		end
		local block = War.perk_block(self.o_perks[id], self.o_gold[id], self:labs(id), self.o_rperk[id], p)
		if block == "lab" then
			self:msg(id, Defs.MSG_INFO, "Build a Research Center first")
			return false
		elseif block ~= "" and block ~= "gold" then
			return false
		end
		if self.o_rperk[id] < 0 and block == "" then
			self:_start_perk(id, p)
		else
			self.o_rnext[id] = p
			self._intel_now = true
		end
		return true
	end

	--- The cheapest upgrade `id` can start right now (of those that cost the same, the first), -1 none.
	function C.cheapest_perk(self: any, id: number, labs: number): number
		local best, cost = -1, math.huge
		for p = 0, War.PERK_COUNT - 1 do
			local c = War.perk_cost(p)
			if c < cost and War.perk_block(self.o_perks[id], self.o_gold[id], labs, -1, p) == "" then
				best, cost = p, c
			end
		end
		return best
	end

	--- Turns `id`'s automatic research on or off.
	function C.set_auto_perk(self: any, id: number, on: boolean)
		if self.o_kind[id] ~= KIND_TRIBE then
			self.o_rauto[id] = if on then 1 else 0
			self._intel_now = true
		end
	end

	--- Upgrade `p` is `id`'s from now on.
	function C.give_perk(self: any, id: number, p: number)
		self.o_perks[id] = bit32.bor(self.o_perks[id], bit32.lshift(1, p))
		if p == PERK.forts then
			self:_recover_posts(id)
		end
		self._intel_now = true
	end

	local RESEARCH_EVERY = 5

	function C._research_tick(self: any)
		local o_rperk, o_rnext, o_rwork = self.o_rperk, self.o_rnext, self.o_rwork
		local o_rauto = self.o_rauto
		for id = 1, self.owner_total do
			if (o_rperk[id] < 0 and o_rnext[id] < 0 and o_rauto[id] == 0) or self.o_alive[id] == 0 then
				continue
			end
			local labs = self:labs(id)
			if labs <= 0 then
				continue
			end
			local p = o_rperk[id]
			if p >= 0 then
				o_rwork[id] -= RESEARCH_EVERY * War.lab_speed(labs, self.o_perks[id])
				if o_rwork[id] > 0 then
					continue
				end
				o_rperk[id] = -1
				o_rwork[id] = 0.0
				self:give_perk(id, p)
				if self.o_kind[id] == KIND_HUMAN then
					self:msg(id, Defs.MSG_GOOD, "Research complete: " .. War.PERK_NAMES[p])
				end
			end
			local q = o_rnext[id]
			if q >= 0 then
				local block = War.perk_block(self.o_perks[id], self.o_gold[id], labs, -1, q)
				if block == "" then
					self:_start_perk(id, q)
				elseif block ~= "gold" then
					o_rnext[id] = -1
				end
			elseif o_rauto[id] == 1 and o_rperk[id] < 0 then
				-- (what the player chose goes first, above)
				local best = self:cheapest_perk(id, labs)
				if best >= 0 then
					self:_start_perk(id, best)
				end
			end
		end
	end

	-- =========================================================================================
	-- Defense posts that shoot
	-- =========================================================================================

	--- Takes `n` troops of type `k` (War.SOLDIERS...) from attack or transport `u`.
	local function kill_type(u: any, k: number, n: number)
		local all = u.troops
		local t, p = all * u.ft, all * u.fa
		if k == 1 then
			t -= n
		elseif k == 2 then
			p -= n
		end
		local left = math.max(all - n, 0.0)
		u.troops = left
		if left > 0 then
			u.ft = math.clamp(t / left, 0, 1)
			u.fa = math.clamp(p / left, 0, 1)
		end
	end

	--- How much of its effect the posts there have on a mix: `l0`, `l1`, `l2` the level of the best one
	--- against soldiers, tanks and planes (0 none).
	function C._post_effect(_self: any, l0: number, l1: number, l2: number, ft: number, fa: number): number
		local up = War.POST_LEVEL_EFFECT
		local rest = War.POST_OTHERS * (1.0 + up * (math.max(l0, l1, l2) - 1))
		return (1.0 - ft - fa) * (if l0 > 0 then math.max(rest, 1.0 + up * (l0 - 1)) else rest)
			+ ft * (if l1 > 0 then math.max(rest, 1.0 + up * (l1 - 1)) else rest)
			+ fa * (if l2 > 0 then math.max(rest, 1.0 + up * (l2 - 1)) else rest)
	end

	--- Every post with an enemy conquering inside its circle fires every POST_RELOAD ticks; an anti-air one
	--- at the enemy transport planes that fly by first.
	function C._posts_tick(self: any)
		local list = self.post_list
		if #list == 0 then
			return
		end
		local tick = self.tick
		local flights = nil :: { any }?
		local reach = War.POST_AIR_REACH_FULL / self.R.K_LIN
		for _, s in list do
			if s.dead or s.next_fire > tick then
				continue
			end
			if flights == nil then
				flights = {}
				for _, u in self.unit_list do
					if not u.dead and u.kind == Defs.U_AIRLIFT then
						table.insert(flights :: { any }, u)
					end
				end
			end
			if #(flights :: { any }) > 0 then
				local _, _, air = War.post_counts(s.kind, s.mix, s.level)
				local shot = false
				if air > 0 then
					for _, u in flights :: { any } do
						if u.dead or u.owner == s.owner or self:allied(u.owner, s.owner) then
							continue
						end
						local ut = self:unit_tile(u)
						if self.range_d2(s.tile, ut) <= reach * reach then
							s.next_fire = tick + War.POST_RELOAD
							local _, n = self:hit_airlift(u, s.owner)
							self:ev({ Ev.POST_SHOT, s.sid, ut, n, 2 })
							shot = true
							break
						end
					end
				end
				if shot then
					continue
				end
			end
			local a = if s.foe_tick ~= nil and tick - s.foe_tick <= 5 then self.attack_by_id[s.foe] else nil
			if a == nil or a.dead or a.troops < 1.0 then
				continue
			end
			s.next_fire = tick + War.POST_RELOAD
			local f = { [0] = 1.0 - a.ft - a.fa, a.ft, a.fa }
			local w = 1.0
			-- (a post for several types: the one of them it can hurt most)
			local k = War.POST_TYPE[s.kind]
			local l0, l1, l2 = War.post_counts(s.kind, s.mix, s.level)
			local lv = { [0] = l0, l1, l2 }
			for j = 0, 2 do
				if f[j] > f[k] and lv[j] > 0 then
					k = j
				end
			end
			local power = math.max(lv[k], 1)
			if f[k] * a.troops < 1.0 then
				-- (none of its own to shoot at: the most there are, a quarter as well)
				k = if f[1] >= f[0] and f[1] >= f[2] then 1 elseif f[2] >= f[0] then 2 else 0
				w = War.POST_OTHERS
			end
			local have = f[k] * a.troops
			local n = math.floor(math.min(have, math.max(War.POST_KILL_MIN[k], have * War.POST_KILL_SHARE) * w * (1.0 + War.POST_LEVEL_KILL * (power - 1))))
			if n < 1 then
				continue
			end
			kill_type(a, k, n)
			self:ev({ Ev.POST_SHOT, s.sid, s.foe_tile, n, k })
		end
	end

	-- =========================================================================================
	-- Military power
	-- =========================================================================================

	--- Military power of every owner: its troops at home, in its attacks and on their way, by what each is
	--- worth (War.military). Worked out at most once a tick.
	function C.powers(self: any): { [number]: number }
		if self._pow_tick == self.tick then
			return self._pow
		end
		self._pow_tick = self.tick
		local out = {}
		local perks = self.o_perks
		for id = 1, self.owner_total do
			if self.o_alive[id] == 1 and self.o_kind[id] ~= KIND_TRIBE then
				out[id] = War.military(self.o_troops[id], self.o_ft[id], self.o_fa[id], perks[id])
			end
		end
		for _, a in self.attacks do
			if not a.dead and out[a.attacker] ~= nil then
				out[a.attacker] += War.military(a.troops, a.ft, a.fa, perks[a.attacker])
			end
		end
		for _, u in self.unit_list do
			if not u.dead and out[u.owner] ~= nil and (u.kind == Defs.U_TRANSPORT or u.kind == Defs.U_AIRLIFT) then
				out[u.owner] += War.military(u.troops, u.ft, u.fa, perks[u.owner])
			end
		end
		self._pow = out
		return out
	end

	--- The military radar: every rival's power, to the people that have researched it.
	function C._power_events(self: any)
		local row = nil :: { number }?
		for _, h in self.humans do
			if self.o_left[h] == 1 or self.o_ai[h] == 1 or not has(self.o_perks[h], PERK.radar) then
				continue
			end
			if row == nil then
				local P = self:powers()
				row = {}
				for id = 1, self.owner_total do
					if P[id] ~= nil then
						table.insert(row :: any, id)
						table.insert(row :: any, math.floor(P[id]))
					end
				end
			end
			self:ev({ Ev.POWER, h, row })
		end
	end

	--- 20 s of faster advance on every front.
	function C.blitz(self: any, id: number): boolean
		local tick = self.tick
		if not has(self.o_perks[id], PERK.blitz) or tick < self.o_blitz_ready[id] then
			return false
		end
		self.o_blitz_until[id] = tick + War.BLITZ_TICKS
		self.o_blitz_ready[id] = tick + War.BLITZ_COOLDOWN
		self._intel_now = true
		self:msg(id, Defs.MSG_GOOD, "Blitz! Your armies advance 30% faster for 20 s")
		return true
	end

	--- Stops the rival barracks at tile `t` for 30 s: it trains no troops and supplies no one.
	function C.sabotage(self: any, id: number, t: number): boolean
		if t < 0 or t >= self.N or not has(self.o_perks[id], PERK.sabotage) then
			return false
		end
		local tick = self.tick
		if tick < self.o_sab_ready[id] then
			self:msg(
				id,
				Defs.MSG_INFO,
				string.format("Your saboteurs are ready in %d s", math.ceil((self.o_sab_ready[id] - tick) / Rules.TICK_RATE))
			)
			return false
		end
		local s = self.structs[readi32(self.struct_at, t * 4)]
		if
			s == nil
			or s.dead
			or not s.active
			or not War.IS_BARRACKS[s.kind]
			or s.owner == id
			or self:allied(id, s.owner)
		then
			return false
		end
		if self.o_gold[id] < War.SABOTAGE_COST then
			self:msg(id, Defs.MSG_INFO, "Not enough gold for sabotage")
			return false
		end
		self.o_gold[id] -= War.SABOTAGE_COST
		self.o_sab_ready[id] = tick + War.SABOTAGE_COOLDOWN
		table.insert(self.sabotaged, { s.owner, s.kind, s.level, tick + War.SABOTAGE_TICKS, s.sid })
		self._intel_now = true
		self:msg(id, Defs.MSG_GOOD, string.format("Sabotage: a barracks of %s is stopped for 30 s", self.o_name[s.owner]))
		self:msg(s.owner, Defs.MSG_BAD, "Saboteurs stopped one of your barracks for 30 s")
		return true
	end

	-- =========================================================================================
	-- Espionage
	-- =========================================================================================

	--- Espionage level `id` has on `about` right now (0..4), counter-spies included.
	function C.intel_level(self: any, id: number, about: number): number
		local e = self.intel[id * 1024 + about]
		if e == nil then
			return 0
		end
		return math.max(0, e[1] - (if has(self.o_perks[about], PERK.counter) then 1 else 0))
	end

	--- Buys the next level of espionage on `about` (at the top level: renews it).
	function C.spy(self: any, id: number, about: number): boolean
		if
			about <= 0
			or about > self.owner_total
			or about == id
			or self.o_alive[about] == 0
			or self.o_kind[about] == KIND_TRIBE
			or self:same_team(id, about)
		then
			return false
		end
		local k = id * 1024 + about
		local e = self.intel[k]
		local level = math.min((if e ~= nil then e[1] else 0) + 1, War.SPY_MAX)
		local cost = War.spy_cost(self.o_perks[id], level, self.o_tiles[about] / math.max(self.map.contestable_count, 1))
		if self.o_gold[id] < cost then
			self:msg(id, Defs.MSG_INFO, "Not enough gold for spies")
			return false
		end
		self.o_gold[id] -= cost
		self.intel[k] = { level, self.tick + War.SPY_TICKS }
		self._intel_now = true
		self:_mission_add(id, War.M_SPY, 1)
		if has(self.o_perks[about], PERK.counter) then
			self:msg(id, Defs.MSG_INFO, "Their counter-spies hide one level from you")
		end
		self:msg(about, Defs.MSG_ALERT, "Someone is spying on you")
		return true
	end

	-- =========================================================================================
	-- Revenge
	-- =========================================================================================

	--- `traitor` broke its alliance with `victim`: the victim may take revenge (once per rival).
	function C._start_revenge(self: any, victim: number, traitor: number)
		local k = victim * 1024 + traitor
		if self._revenge_used[k] or self.o_kind[victim] == KIND_TRIBE or self.o_alive[victim] == 0 then
			return
		end
		self._revenge_used[k] = true
		self.revenge[k] = { self.tick + War.REVENGE_TICKS, false }
		self:_revenge_event(victim, traitor, self.revenge[k])
		self:msg(
			victim,
			Defs.MSG_GOOD,
			string.format("Revenge: your armies fight 15%% harder against %s for 90 s", self.o_name[traitor])
		)
	end

	function C._revenge_event(self: any, victim: number, traitor: number, r: { any })
		if self.o_kind[victim] == KIND_HUMAN and self.o_bot[victim] == 0 then
			self:ev({ Ev.REVENGE, victim, traitor, r[1], r[2] })
		end
	end

	function C._revenge_tick(self: any)
		if next(self.revenge) == nil then
			return
		end
		local o_grow = self.o_grow
		for _, k in self:_ordered_keys(self.revenge) do
			local r = self.revenge[k]
			local v, x = k // 1024, k % 1024
			if r[1] <= self.tick or self.o_alive[v] == 0 or self.o_alive[x] == 0 then
				self.revenge[k] = nil
				o_grow[v] = 1.0
			elseif not r[2] and self:attack_between(x, v) ~= nil then
				r[2] = true
				self:_revenge_event(v, x, r)
				self:msg(
					v,
					Defs.MSG_GOOD,
					string.format("%s attacks you after betraying you: +30%% strength and faster barracks", self.o_name[x])
				)
			end
		end
		for k, r in self.revenge do
			if r[2] then
				o_grow[k // 1024] = War.REVENGE_GROWTH
			end
		end
	end

	-- =========================================================================================
	-- Continents
	-- =========================================================================================

	--- Who holds land for a region: the owner, or its team in a team game (0: nobody that can).
	function C._region_side(self: any, id: number): number
		if id == 0 or self.o_kind[id] == KIND_TRIBE then
			return 0
		end
		return if self.team_mode then self.o_team[id] else id
	end

	function C._regions_tick(self: any)
		local G = self.regions
		if G == nil then
			G = War.build_regions(self.map)
			self.regions = G
		end
		local nr = #G.list
		if nr == 0 then
			return
		end
		local owner = self.owner
		local tiles, region = G.tiles, G.region
		local counts = table.create(nr)
		for r = 1, nr do
			counts[r] = {}
		end
		for i = 0, G.n - 1 do
			local o = readi32(owner, readi32(tiles, i * 4) * 4)
			if o ~= 0 then
				local c = counts[buffer.readu8(region, i)]
				c[o] = (c[o] or 0) + 1
			end
		end
		for r = 1, nr do
			local cells = math.max(G.list[r].cells, 1)
			local share = {}
			for o, n in counts[r] do
				local side = self:_region_side(o)
				if side ~= 0 then
					share[side] = (share[side] or 0) + n / cells
				end
			end
			self._region_share[r] = share
			local h = self.region_holder[r] or 0
			if h ~= 0 and (share[h] or 0) < War.REGION_LOSE then
				self:_set_region(r, 0)
				self:_side_msg(h, Defs.MSG_BAD, string.format("You lost the continent bonus: %s", G.list[r].name))
			elseif h == 0 then
				for side, f in share do
					if f >= War.REGION_FORM and self:_side_is_ai(side) then
						self:_form_region(r, side)
						break
					end
				end
			end
		end
		-- what each person holds of the regions it is taking
		for _, h in self.humans do
			if self.o_bot[h] == 1 or self.o_left[h] == 1 or self.o_alive[h] == 0 then
				continue
			end
			local side = self:_region_side(h)
			local row = {}
			for r = 1, nr do
				local f = self._region_share[r][side] or 0
				if f >= 0.3 then
					table.insert(row, r)
					table.insert(row, math.floor(f * 1000))
				end
			end
			if #row > 0 or self._region_sent == nil or self._region_sent[h] then
				self._region_sent = self._region_sent or {}
				self._region_sent[h] = #row > 0
				self:ev({ Ev.REGION_SHARE, h, row })
			end
		end
	end

	--- True when no person decides for `side`.
	function C._side_is_ai(self: any, side: number): boolean
		for _, h in self.humans do
			if
				self.o_ai[h] == 0
				and self.o_left[h] == 0
				and self.o_alive[h] == 1
				and self:_region_side(h) == side
			then
				return false
			end
		end
		return true
	end

	function C._side_msg(self: any, side: number, cat: number, text: string)
		for _, h in self.humans do
			if self:_region_side(h) == side then
				self:msg(h, cat, text)
			end
		end
	end

	function C._set_region(self: any, r: number, side: number)
		self.region_holder[r] = side
		self:ev({ Ev.REGION, r, side })
		-- the bonuses of every holder, from scratch
		for id = 1, self.owner_total do
			self.o_bgold[id], self.o_bs[id], self.o_bt[id], self.o_ba[id] = 0.0, 0.0, 0.0, 0.0
		end
		for i, e in self.regions.list do
			local h = self.region_holder[i] or 0
			if h == 0 then
				continue
			end
			for id = 1, self.owner_total do
				if self:_region_side(id) ~= h then
					continue
				end
				local k = e.kind
				if k == War.BONUS_GOLD then
					self.o_bgold[id] += e.bonus
				end
				if k == War.BONUS_SOLDIERS or k == War.BONUS_ALL then
					self.o_bs[id] += e.bonus
				end
				if k == War.BONUS_TANKS or k == War.BONUS_ALL then
					self.o_bt[id] += e.bonus
				end
				if k == War.BONUS_PLANES or k == War.BONUS_ALL then
					self.o_ba[id] += e.bonus
				end
			end
		end
	end

	function C._form_region(self: any, r: number, side: number)
		self:_set_region(r, side)
		local name = self.regions.list[r].name
		local who = if self.team_mode then tostring(self.team_names[side]) else self.o_name[side]
		self:msg(-1, Defs.MSG_ALERT, string.format("%s has formed a continent: %s", who, name))
		local k = r * 4096 + side
		if not self._region_given[k] then
			self._region_given[k] = true
			for id = 1, self.owner_total do
				if self.o_alive[id] == 1 and self:_region_side(id) == side then
					self.o_gold[id] += War.GOLD_CONTINENT
					self:msg(id, Defs.MSG_GOOD, string.format("Continent reward: +%dK gold", War.GOLD_CONTINENT // 1000))
				end
			end
		end
	end

	--- Holder of each region (0 none), for a late joiner's snapshot.
	function C.region_rows(self: any): { number }
		local out = {}
		if self.regions ~= nil then
			for r = 1, #self.regions.list do
				out[r] = self.region_holder[r] or 0
			end
		end
		return out
	end

	function C.form_continent(self: any, id: number, r: number): boolean
		if self.regions == nil or self.regions.list[r] == nil or (self.region_holder[r] or 0) ~= 0 then
			return false
		end
		local side = self:_region_side(id)
		if side == 0 or ((self._region_share[r] or {})[side] or 0) < War.REGION_FORM then
			return false
		end
		self:_form_region(r, side)
		return true
	end

	-- =========================================================================================
	-- Secret missions
	-- =========================================================================================

	function C._new_mission(self: any, id: number)
		local rng = self.rng
		local last = self.o_mission[id]
		local pool = { War.M_CONQUER, War.M_HUNT, War.M_LAND, War.M_BARRACKS, War.M_TRADE, War.M_TANKS, War.M_PLANES, War.M_TRIBES }
		if self.o_coast[id] > 0 then
			table.insert(pool, War.M_LANDINGS)
		end
		if self.o_ai[id] == 0 then
			table.insert(pool, War.M_SPY)
		end
		if self.tribe_count < 40 then
			table.remove(pool, 8)
		end
		local kind = last
		for _ = 1, 8 do
			if kind ~= last then
				break
			end
			kind = pool[rng:randi_range(1, #pool)]
		end
		local param = 0
		if kind == War.M_HUNT then
			-- one of the six nearest countries
			local st = self.o_spawn_tile[id]
			local near = {}
			for p = 1, self.owner_total do
				if
					p ~= id
					and self.o_alive[p] == 1
					and self.o_kind[p] ~= KIND_TRIBE
					and self.o_spawn_tile[p] >= 0
					and not self:allied(id, p)
				then
					table.insert(near, { p, if st >= 0 then self.range_d2(st, self.o_spawn_tile[p]) else 0 })
				end
			end
			table.sort(near, function(x, y)
				if x[2] ~= y[2] then
					return x[2] < y[2]
				end
				return x[1] < y[1]
			end)
			if #near == 0 then
				kind = War.M_LAND
			else
				param = near[rng:randi_range(1, math.min(6, #near))][1]
			end
		end
		self.o_mission[id] = kind
		self.o_mparam[id] = param
		self.o_mprog[id] = 0
		self._intel_now = true
	end

	function C._mission_goal(self: any, id: number): number
		local k = self.o_mission[id]
		if k == War.M_LAND then
			-- 8 % of the land, or twice the best it ever held on later missions
			return if self.o_mdone[id] > 0 then 15 else War.MISSION_GOAL[k]
		end
		return War.MISSION_GOAL[k] or 1
	end

	--- Progress `n` in `id`'s mission if it is of `kind`.
	function C._mission_add(self: any, id: number, kind: number, n: number)
		if self.o_mission[id] == kind then
			self:_mission_set(id, self.o_mprog[id] + n)
		end
	end

	function C._mission_set(self: any, id: number, v: number)
		self.o_mprog[id] = v
		if v < self:_mission_goal(id) then
			return
		end
		self.o_mission[id] = 0
		self.o_mdone[id] += 1
		self.o_mnext[id] = self.tick + War.MISSION_GAP
		self.o_gold[id] += War.GOLD_MISSION
		self._intel_now = true
		self:msg(id, Defs.MSG_GOOD, string.format("Secret mission accomplished: +%dK gold", War.GOLD_MISSION // 1000))
	end

	--- Missions measured by what an owner holds.
	function C._missions_tick(self: any)
		local o_mission = self.o_mission
		for id = 1, self.owner_total do
			if self.o_alive[id] == 0 or self.o_spawned[id] == 0 or self.o_kind[id] == KIND_TRIBE then
				continue
			end
			local k = o_mission[id]
			if k == 0 then
				if self.o_mdone[id] < War.MISSIONS_MAX and self.tick >= self.o_mnext[id] then
					self:_new_mission(id)
				end
			elseif k == War.M_LAND then
				self:_mission_set(id, math.floor(self:land_share(id) * 100))
			elseif k == War.M_BARRACKS then
				local b = id * STRUCT_KINDS
				local L = self.o_alevel
				self:_mission_set(
					id,
					math.min(L[b + S_CITY], 2) + math.min(L[b + S_TANKS], 2) + math.min(L[b + S_AIRBASE], 2)
				)
			elseif k == War.M_TANKS then
				self:_mission_set(id, math.floor(self.o_troops[id] * self.o_ft[id]))
			elseif k == War.M_PLANES then
				self:_mission_set(id, math.floor(self.o_troops[id] * self.o_fa[id]))
			end
		end
	end

	-- =========================================================================================
	-- Every tick
	-- =========================================================================================

	function C._war_tick(self: any)
		local tick = self.tick
		local age = tick - self.playing_since
		if #self.sabotaged > 0 then
			for i = #self.sabotaged, 1, -1 do
				if self.sabotaged[i][4] <= tick then
					table.remove(self.sabotaged, i)
				end
			end
		end
		if tick % 5 == 0 then
			self:_revenge_tick()
		end
		if tick % RESEARCH_EVERY == 2 then
			self:_research_tick()
		end
		self:_posts_tick()
		if tick % 20 == 11 then
			self:_power_events()
		end
		if tick % 10 == 4 then
			self:_missions_tick()
			if next(self.intel) ~= nil then
				for _, k in self:_ordered_keys(self.intel) do
					local e = self.intel[k]
					if e[2] <= tick or self.o_alive[k % 1024] == 0 then
						if e[1] <= 1 or self.o_alive[k % 1024] == 0 then
							self.intel[k] = nil
							-- (one last row, so the viewer's mirror forgets it)
							self:_intel_row(k // 1024, k % 1024, 0, 0)
						else
							self.intel[k] = { e[1] - 1, tick + War.SPY_TICKS }
						end
					end
				end
			end
		end
		if age % War.REGION_TICKS == 7 then
			self:_regions_tick()
		end
		if age % 100 == 50 then
			for id = 1, self.owner_total do
				if self.o_ai[id] == 1 and self.o_alive[id] == 1 and self.o_kind[id] ~= KIND_TRIBE then
					self:_ai_perks(id)
				end
			end
		end
	end

	--- What an AI wants to research next, -1 none: tanks, half of the branch it likes best (Brutal: the
	--- economy), planes, the rest of its branch, then the others.
	function C._ai_next_perk(self: any, id: number): number
		local mask = self.o_perks[id]
		local b = self.o_ai_branch[id]
		if b < 0 then
			b = if self:ai_difficulty(id) == 2 then 3 else self.rng:randi_range(1, 3)
			self.o_ai_branch[id] = b
		end
		local SIZE = War.BRANCH_SIZE
		local function upto(branch: number, n: number): number
			for i = branch * SIZE, branch * SIZE + n - 1 do
				if not has(mask, i) then
					return i
				end
			end
			return -1
		end
		for _, step in { { 0, 1 }, { b, 3 }, { 0, 3 }, { b, SIZE }, { 0, SIZE }, { b % 3 + 1, SIZE }, { (b + 1) % 3 + 1, SIZE } } do
			local p = upto(step[1], step[2])
			if p >= 0 then
				return p
			end
		end
		return -1
	end

	function C._ai_perks(self: any, id: number)
		local mask = self.o_perks[id]
		if self.o_rperk[id] < 0 and self:labs(id) > 0 then
			local p = self:_ai_next_perk(id)
			if p >= 0 and self.o_gold[id] >= War.perk_cost(p) * 1.2 then
				self:buy_perk(id, p)
			end
		end
		if has(mask, PERK.blitz) and self.tick >= self.o_blitz_ready[id] and self:count_attacks_by(id, true) > 0 then
			self:blitz(id)
		end
	end

	-- =========================================================================================
	-- What each person knows (Ev.INTEL)
	-- =========================================================================================

	--- One INTEL row: `level` 9 = everything (oneself), 5 = a teammate.
	function C._intel_row(self: any, to: number, id: number, level: number, until_tick: number)
		local trunc = Defs.trunc
		local all = self.o_troops[id]
		local t = trunc(all * self.o_ft[id])
		local a = trunc(all * self.o_fa[id])
		local s = trunc(all) - t - a
		local gold, income, cs, ct, ca, mask, labs, nuke = -1, -1, -1, -1, -1, -1, -1, 0
		local rp, rf, re, rn, power = -1, 0, 0, -1, -1
		local mk, mp, mv, mg, md = -1, 0, 0, 0, 0
		local bu, br, sr = 0, 0, 0
		if level < 1 then
			s, t, a = -1, -1, -1
		else
			power = math.floor(self:powers()[id] or 0)
		end
		if level >= 2 then
			gold = self:_gold_int(id)
			income = trunc(self.o_income[id] + self.o_bonus_rate[id])
			cs, ct, ca = trunc(self.o_cs[id]), trunc(self.o_ct[id]), trunc(self.o_ca[id])
		end
		if level >= 3 then
			mask = self.o_perks[id]
			labs = self:labs(id)
			rp, rn = self.o_rperk[id], self.o_rnext[id]
			if rp >= 0 then
				local all_work = War.PERK_TICKS[rp % War.BRANCH_SIZE]
				rf = math.clamp(math.floor(1000 * (1 - self.o_rwork[id] / all_work)), 0, 1000)
				local v = War.lab_speed(labs, mask)
				-- (0: stopped, no research center left)
				re = if v > 0 then self.tick + math.ceil(self.o_rwork[id] / v) else 0
			end
		end
		if level >= 4 then
			if self:struct_count(id, Defs.S_SILO) > 0 and self.o_gold[id] >= Rules.NUKE_COST[Defs.N_ATOM] then
				nuke = 1
			end
			if level ~= 5 then
				mk, mp, mv, mg, md =
					self.o_mission[id], self.o_mparam[id], self.o_mprog[id], self:_mission_goal(id), self.o_mdone[id]
			end
		end
		if level == 9 then
			bu, br, sr = self.o_blitz_until[id], self.o_blitz_ready[id], self.o_sab_ready[id]
		end
		self:ev({
			Ev.INTEL, to, id, level, until_tick, s, t, a, gold, income, cs, ct, ca, mask, labs, nuke,
			mk, mp, mv, mg, md, bu, br, sr, if level < 5 and self.intel[to * 1024 + id] ~= nil then self.intel[to * 1024 + id][1] else 0,
			rp, rf, re, rn, power, if level == 9 then self.o_rauto[id] else 0,
		})
	end

	--- With the stats: each person's own numbers, its teammates' and its spied rivals'.
	function C._intel_events(self: any)
		local second = self.tick % 10 == 0 or self._intel_now
		self._intel_now = false
		for _, h in self.humans do
			if self.o_left[h] == 1 or self.o_ai[h] == 1 then
				continue
			end
			if self.o_alive[h] == 0 and self.o_spawned[h] == 1 then
				continue
			end
			self:_intel_row(h, h, 9, 0)
			if second and self.team_mode and self.o_team[h] ~= 0 then
				for id = 1, self.owner_total do
					if id ~= h and self.o_alive[id] == 1 and self:same_team(h, id) then
						self:_intel_row(h, id, 5, 0)
					end
				end
			end
		end
		if second and next(self.intel) ~= nil then
			for _, k in self:_ordered_keys(self.intel) do
				local to, id = k // 1024, k % 1024
				if self.o_left[to] == 0 and self.o_ai[to] == 0 then
					local l = self:intel_level(to, id)
					self:_intel_row(to, id, l, self.intel[k][2])
				end
			end
		end
	end
end

return SimWar
