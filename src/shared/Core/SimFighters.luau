--!native
-- Fighters: what a warship is to trade ships, a fighter is to cargo planes. It leaves an airport of its
-- owner's for the spot it was sent to and patrols there; a cargo plane of anybody but an ally's that comes
-- near, unless it is bound for its owner's or an ally's airport, is run down and captured: it turns to the
-- captor's nearest airport and its gold is theirs. Enemy troops on their way come before any cargo: it goes for
-- the transport planes and ships it sees and sinks them with its missiles (`_raid`), and a rival warship that
-- happens to be within its guns' reach gets a burst now and then that hardly scratches it. Two rival fighters that see each other go for each other
-- (`_dogfight`): they turn onto each other's tail, fire bursts at what is ahead and missiles. A damaged one
-- goes back to an airport and is repaired there. Only another fighter can bring one down.
--
-- A plane flies straight: its path is its two ends, `tpt` / 100 the ticks from one to the other
-- (SimStructures.unit_tile, UnitLayer). Orders, shells, health, veterancy and states are the warships'
-- (SimWarships): the client shows both the same way.

local Defs = require("./Defs")
local Ev = require("./Ev")
local Rules = require("./Rules")
local War = require("./War")
local SimStructures = require("./SimStructures")

local Unit = SimStructures.Unit
local U_CARGO = Defs.U_CARGO
local U_FIGHTER = Defs.U_FIGHTER
local U_AIRLIFT = Defs.U_AIRLIFT
local U_TRANSPORT = Defs.U_TRANSPORT
local U_WARSHIP = Defs.U_WARSHIP

local SCAN_TICKS = 3

local SimFighters = {}

function SimFighters.install(C)
	function C:_init_fighters()
		self.fighter_list = {}
		--- The planes in the air and where, worked out once a tick when a fighter looks for one.
		self._air_tick = -1
		self._air = {} :: { any }
		self._air_pos = {} :: { number }
	end

	function C:fighters_of(id: number): number
		local n = 0
		for _, u in self.fighter_list do
			if not u.dead and u.owner == id then
				n += 1
			end
		end
		return n
	end

	--- `id`'s finished airport nearest `t`, or nil.
	function C:_nearest_airport(id: number, t: number): any
		local best, bd = nil, 0.0
		for _, p in self.airport_list do
			if p.owner == id and not p.dead then
				local d = self.range_d2(t, p.tile)
				if best == nil or d < bd then
					best, bd = p, d
				end
			end
		end
		return best
	end

	--- A fighter leaves `id`'s airport nearest `t` to patrol there.
	function C:build_fighter(id: number, t: number): boolean
		if t < 0 or t >= self.N then
			return false
		end
		local port = self:_nearest_airport(id, t)
		if port == nil then
			self:msg(id, Defs.MSG_INFO, "You need an airport to launch fighters")
			return false
		end
		local cost = Rules.build_cost(Rules.FIGHTER_KIND_NAME, self:fighters_of(id))
		if self.o_gold[id] < cost then
			self:msg(id, Defs.MSG_INFO, "Not enough gold for a Fighter")
			return false
		end
		self.o_gold[id] -= cost
		local u = Unit.new()
		u.kind = U_FIGHTER
		u.owner = id
		u.path = { port.tile }
		u.start_tick = self.tick
		u.end_tick = self.tick
		u.max_hp = Rules.warship_max_hp(0)
		u.hp = u.max_hp
		u.patrol = t
		self:add_unit(u)
		self:ev({ Ev.UNIT_HP, u.uid, u.hp, u.max_hp })
		self:_emit_state(u)
		return true
	end

	--- Move order: a new spot to patrol, anywhere on the map.
	function C:move_fighter(id: number, u: any, t: number): boolean
		if u.dead or u.owner ~= id or t < 0 or t >= self.N then
			return false
		end
		u.patrol = t
		u.manual_tick = self.tick
		u.state = 0
		u.retreat_port = 0
		-- (sent onto a rival fighter or its troops on their way: after it, wherever it goes)
		u.chase_uid = 0
		local near = Rules.FIGHTER_ORDER_FULL / self.R.K_LIN
		local bd = near * near
		for _, v in self.unit_list do
			if self:_air_foe(u, v) or self:_air_raid(u, v) then
				local d = self.range_d2(t, self:unit_tile(v))
				if d <= bd then
					u.chase_uid, bd = v.uid, d
				end
			end
		end
		u.target_uid = u.chase_uid
		self:_fly(u, t, Rules.FIGHTER_SPEED_FULL)
		self:_emit_state(u)
		return true
	end

	--- Turns `u` toward tile `dest` at `speed` full-size tiles a tick.
	function C:_fly(u, dest: number, speed: number)
		local pos = self:unit_tile(u)
		local tick = self.tick
		if pos == dest then
			u.path, u.start_tick, u.end_tick = { pos }, tick, tick
			return
		end
		local d = math.sqrt(self.range_d2(pos, dest)) * self.R.K_LIN
		u.heading = math.atan2(dest // self.W - pos // self.W, dest % self.W - pos % self.W)
		local ticks = math.max(1, math.floor(d / speed + 0.5))
		u.path = { pos, dest }
		u.start_tick = tick
		u.tpt = ticks * 100
		u.end_tick = tick + ticks
		self:ev({ Ev.UNIT_PATH, u.uid, u.path, tick, u.tpt })
	end

	function C:_air_list(): ({ any }, { number })
		if self._air_tick ~= self.tick then
			self._air_tick = self.tick
			table.clear(self._air)
			table.clear(self._air_pos)
			local n = 0
			for _, v in self.unit_list do
				local k = v.kind
				if not v.dead and (k == U_CARGO or k == U_FIGHTER or k == U_AIRLIFT or k == U_TRANSPORT) then
					n += 1
					self._air[n] = v
					self._air_pos[n] = self:unit_tile(v)
				end
			end
		end
		return self._air, self._air_pos
	end

	--- Whether fighter `u` may take cargo plane `v`: nobody's of its side, nor bound for its side.
	function C:_air_prey(u, v): boolean
		if v.dead or v.kind ~= U_CARGO or v.owner == u.owner or self:allied(v.owner, u.owner) then
			return false
		end
		local dst = self.structs[v.dst_sid]
		return dst == nil or not (dst.owner == u.owner or self:allied(dst.owner, u.owner))
	end

	--- Whether `v` is a rival fighter of `u`'s.
	function C:_air_foe(u, v): boolean
		return v ~= nil and not v.dead and v.kind == U_FIGHTER and v.owner ~= u.owner and not self:allied(v.owner, u.owner)
	end

	--- Whether `v` carries troops of a rival of `u`'s, by sea or by air.
	function C:_air_raid(u, v): boolean
		return v ~= nil
			and not v.dead
			and (v.kind == U_TRANSPORT or v.kind == U_AIRLIFT)
			and v.owner ~= u.owner
			and not self:allied(v.owner, u.owner)
	end

	--- What `u` was ordered after or the rival fighter it is already fighting, else the rival fighter in sight
	--- nearest it, else (inside its patrol) the transport plane, the transport ship or the cargo plane nearest it.
	function C:_air_target(u, pos: number): any
		local K = self.R.K_LIN
		local radar = if War.has(self.o_perks[u.owner], War.PERK.radar) then Rules.FIGHTER_RADAR_MULT else 1.0
		local sight = Rules.FIGHTER_SIGHT_FULL * radar / K
		local duel = Rules.FIGHTER_DUEL_FULL * radar / K
		local zone = Rules.FIGHTER_PATROL_FULL / K
		local range_d2 = self.range_d2
		if u.chase_uid ~= 0 then
			local v = self.units[u.chase_uid]
			if self:_air_foe(u, v) or self:_air_raid(u, v) then
				return v
			end
			u.chase_uid = 0
		end
		local last = if u.target_uid ~= 0 then self.units[u.target_uid] else nil
		if self:_air_foe(u, last) then
			local far = duel * Rules.FIGHTER_KEEP
			if range_d2(pos, self:unit_tile(last)) <= far * far then
				return last
			end
		end
		local foe, fd = nil, duel * duel
		local prey, pd = nil, sight * sight
		local raid, rd, by_air = nil, sight * sight, false
		local hunts = self.tick >= u.port_check_tick and self:_nearest_airport(u.owner, pos) ~= nil
		local list, at = self:_air_list()
		for i, v in list do
			if v == u or v.dead or at[i] < 0 then
				continue
			end
			if v.kind == U_FIGHTER then
				if self:_air_foe(u, v) then
					local d = range_d2(pos, at[i])
					if d <= fd then
						foe, fd = v, d
					end
				end
			elseif v.kind ~= U_CARGO then
				local air = v.kind == U_AIRLIFT
				if (air or not by_air) and self:_air_raid(u, v) then
					local d = range_d2(pos, at[i])
					if d <= (if air and not by_air then sight * sight else rd) and range_d2(u.patrol, at[i]) <= zone * zone then
						raid, rd, by_air = v, d, air
					end
				end
			elseif hunts and self:_air_prey(u, v) then
				local d = range_d2(pos, at[i])
				if d <= pd and range_d2(u.patrol, at[i]) <= zone * zone then
					prey, pd = v, d
				end
			end
		end
		return foe or raid or prey
	end

	function C:fighters_tick()
		local list = self.fighter_list
		if #list == 0 then
			return
		end
		for _, u in list do
			if not u.dead then
				self:_fighter_tick(u)
			end
		end
		local w = 0
		local m = #list
		for i = 1, m do
			if not list[i].dead then
				w += 1
				list[w] = list[i]
			end
		end
		for i = m, w + 1, -1 do
			list[i] = nil
		end
	end

	function C:_fighter_tick(u)
		if self.o_alive[u.owner] == 0 then
			self:remove_unit(u, Defs.DEL_DESTROYED)
			return
		end
		local tick = self.tick
		local pos = self:unit_tile(u)
		-- repairs: at an airport
		if u.state ~= 0 then
			local port = self.structs[u.retreat_port]
			if port == nil or port.dead or port.owner ~= u.owner then
				port = self:_nearest_airport(u.owner, pos)
				u.retreat_port = if port ~= nil then port.sid else 0
				if u.state == 2 then
					u.state = 1
				end
			end
			if port == nil or u.hp >= u.max_hp then
				u.state = 0
				u.retreat_port = 0
				self:_emit_state(u)
			elseif pos == port.tile then
				if u.state ~= 2 then
					u.state = 2
					u.path, u.start_tick, u.end_tick = { pos }, tick, tick
					self:ev({ Ev.UNIT_PATH, u.uid, u.path, tick, u.tpt })
					self:_emit_state(u)
				end
				if tick - u.hit_tick >= Rules.FIGHTER_REPAIR_WAIT then
					u.hp = math.min(u.max_hp, u.hp + Rules.FIGHTER_REPAIR * port.level)
				end
				if tick % 5 == 0 or u.hp >= u.max_hp then
					self:_mark_hp(u.uid)
				end
				return
			elseif u.path[#u.path] ~= port.tile then
				self:_fly(u, port.tile, Rules.FIGHTER_LIMP_SPEED_FULL)
			end
		elseif u.hp < u.max_hp * Rules.FIGHTER_RETREAT_FRAC and tick - u.manual_tick >= Rules.WARSHIP_MANUAL_NO_RETREAT_TICKS then
			local port = self:_nearest_airport(u.owner, pos)
			if port ~= nil then
				u.state = 1
				u.retreat_port = port.sid
				self:_fly(u, port.tile, Rules.FIGHTER_LIMP_SPEED_FULL)
				self:_emit_state(u)
			end
		end
		-- who is there to fight or take
		if (tick + u.uid) % SCAN_TICKS == 0 then
			local t = self:_air_target(u, pos)
			-- (a chase is seen through: the nearest one changes all the time where many are about)
			local prey = if u.hunt_uid ~= 0 then self.units[u.hunt_uid] else nil
			if t ~= nil and prey ~= nil and t.kind == prey.kind then
				if if t.kind == U_CARGO then self:_air_prey(u, prey) else self:_air_raid(u, prey) then
					t = prey
				end
			end
			u.target_uid = if t ~= nil then t.uid else 0
		end
		local tgt = if u.target_uid ~= 0 then self.units[u.target_uid] else nil
		if tgt ~= nil and (tgt.dead or tgt.owner == u.owner or self:allied(tgt.owner, u.owner)) then
			tgt = nil
			u.target_uid = 0
		end
		local K = self.R.K_LIN
		if tgt ~= nil and tgt.kind == U_FIGHTER then
			self:_dogfight(u, tgt, pos)
			return
		end
		if u.state ~= 0 then
			return
		end
		if tick >= u.graze_tick and (tick + u.uid) % SCAN_TICKS == 0 then
			self:_graze(u, pos)
		end
		if tgt ~= nil and (tgt.kind == U_TRANSPORT or tgt.kind == U_AIRLIFT) then
			self:_raid(u, tgt, pos)
			return
		end
		if tgt ~= nil and tgt.kind == U_CARGO then
			local tp = self:unit_tile(tgt)
			local reach = Rules.FIGHTER_CAPTURE_FULL / K
			if self.range_d2(pos, tp) <= reach * reach then
				self:_capture_cargo(u, tgt, tp)
				u.target_uid, u.hunt_uid = 0, 0
				u.port_check_tick = tick + Rules.FIGHTER_REST_TICKS
				u.end_tick = tick
				return
			end
			if u.hunt_uid ~= tgt.uid or tick - u.hunt_path_tick >= 5 then
				u.hunt_uid = tgt.uid
				u.hunt_path_tick = tick
				-- (to where the plane will be when the fighter gets there)
				local d = math.sqrt(self.range_d2(pos, tp)) * K
				self:_fly(u, self:_air_ahead(tgt, d / Rules.FIGHTER_HUNT_SPEED_FULL), Rules.FIGHTER_HUNT_SPEED_FULL)
			end
			return
		end
		if u.hunt_uid ~= 0 then
			u.hunt_uid = 0
			u.end_tick = tick
		end
		if tick >= u.end_tick then
			self:_fly(u, self:_air_point(u.patrol, Rules.FIGHTER_PATROL_FULL * 0.45), Rules.FIGHTER_SPEED_FULL)
		end
	end

	--- Fighter `u` after the troops aboard `v`: to it, and a missile when it is within reach (it sinks a ship;
	--- a transport plane takes War.FLIGHT_HP of them).
	function C:_raid(u, v, pos: number)
		local tick = self.tick
		local tp = self:unit_tile(v)
		local d = math.sqrt(self.range_d2(pos, tp)) * self.R.K_LIN
		if d <= Rules.FIGHTER_MISSILE_FULL and tick >= u.missile_tick then
			u.missile_tick = tick
				+ (if v.kind == U_AIRLIFT then Rules.FIGHTER_AIRLIFT_TICKS else Rules.FIGHTER_MISSILE_TICKS + self.rng:randi_range(0, 10))
			local pair = v.kind == U_AIRLIFT and War.has(self.o_perks[u.owner], War.PERK.planes)
			for _ = 1, if pair then 2 else 1 do
				self:_fire(3, u.uid, u.owner, pos, v, u.vet, Rules.FIGHTER_MISSILE_SPEED, Rules.FIGHTER_MISSILE_DMG)
			end
		end
		if u.hunt_uid ~= v.uid or tick - u.hunt_path_tick >= 5 then
			u.hunt_uid = v.uid
			u.hunt_path_tick = tick
			-- (over a ship, which is slow, it flies on and comes round again)
			local to = if v.kind == U_TRANSPORT and d < 20
				then self:_air_point(tp, 45)
				else self:_air_ahead(v, d / Rules.FIGHTER_HUNT_SPEED_FULL)
			if v.kind == U_TRANSPORT and d < 20 then
				u.hunt_path_tick = tick + 10
			end
			self:_fly(u, to, Rules.FIGHTER_HUNT_SPEED_FULL)
		end
	end

	--- A burst at the rival warship nearest `u` within its guns' reach, now and then.
	function C:_graze(u, pos: number)
		local reach = Rules.FIGHTER_GUN_FULL / self.R.K_LIN
		local best, bd = nil, reach * reach
		for _, v in self.warship_list do
			if not v.dead and v.owner ~= u.owner and not self:allied(v.owner, u.owner) then
				local d = self.range_d2(pos, self:unit_tile(v))
				if d <= bd then
					best, bd = v, d
				end
			end
		end
		if best ~= nil then
			u.graze_tick = self.tick + Rules.FIGHTER_SHIP_TICKS + self.rng:randi_range(0, 30)
			self:_fire(2, u.uid, u.owner, pos, best, u.vet, Rules.FIGHTER_GUN_SPEED, Rules.FIGHTER_SHIP_DMG)
		end
	end

	--- Fighter `u` against `v`: a turn onto its tail, a burst at what is ahead and near, a missile at what is
	--- further. (One that flees or was just sent somewhere keeps its course.)
	function C:_dogfight(u, v, pos: number)
		local tick = self.tick
		local W, K = self.W, self.R.K_LIN
		local tp = self:unit_tile(v)
		local dx, dy = (tp % W - pos % W) * K, (tp // W - pos // W) * K
		local d = math.sqrt(dx * dx + dy * dy)
		local function off(x: number, y: number): number
			return (math.atan2(y, x) - u.heading + math.pi) % (2 * math.pi) - math.pi
		end
		local aim = if d < 1 then 0.0 else math.abs(off(dx, dy))
		local perks = self.o_perks[u.owner]
		local mult = if War.has(perks, War.PERK.air) then Rules.FIGHTER_AIR_MULT else 1.0
		if d <= Rules.FIGHTER_GUN_FULL and aim < 0.85 and tick >= u.gun_tick then
			u.gun_tick = tick + Rules.FIGHTER_GUN_TICKS
			self:_fire(2, u.uid, u.owner, pos, v, u.vet, Rules.FIGHTER_GUN_SPEED, Rules.FIGHTER_GUN_DMG * mult)
		end
		if d <= Rules.FIGHTER_MISSILE_FULL and aim < 1.2 and tick >= u.missile_tick then
			u.missile_tick = tick + Rules.FIGHTER_MISSILE_TICKS + self.rng:randi_range(0, 10)
			local pair = War.has(perks, War.PERK.planes)
			for _ = 1, if pair then 2 else 1 do
				self:_fire(3, u.uid, u.owner, pos, v, u.vet, Rules.FIGHTER_MISSILE_SPEED, Rules.FIGHTER_MISSILE_DMG * mult * (if pair then Rules.FIGHTER_PAIR_DMG else 1.0))
			end
		end
		if u.state ~= 0 or tick < u.turn_tick or (u.chase_uid == 0 and tick - u.manual_tick < 40) then
			return
		end
		u.turn_tick = tick + Rules.FIGHTER_TURN_TICKS
		local h = u.heading
		-- (out of its guns' reach: straight for it, faster)
		if d > Rules.FIGHTER_MISSILE_FULL then
			self:_fly(u, self:_air_ahead(v, d / Rules.FIGHTER_HUNT_SPEED_FULL), Rules.FIGHTER_HUNT_SPEED_FULL)
			return
		end
		-- (over the other it flies on, a little to a side, and then comes round)
		if d > 14 then
			local ahead = self:_air_ahead(v, 5)
			h += math.clamp(off(ahead % W - pos % W, ahead // W - pos // W), -Rules.FIGHTER_TURN, Rules.FIGHTER_TURN)
		end
		h += (self.rng:randf() - 0.5) * 0.4
		local speed = Rules.FIGHTER_DUEL_SPEED_FULL
		local far = speed * Rules.FIGHTER_TURN_TICKS * 2 / K
		local x = math.clamp(math.floor(pos % W + math.cos(h) * far + 0.5), 0, W - 1)
		local y = math.clamp(math.floor(pos // W + math.sin(h) * far + 0.5), 0, self.H - 1)
		self:_fly(u, y * W + x, speed)
	end

	--- Where straight-flying unit `u` will be `ticks` from now.
	function C:_air_ahead(u, ticks: number): number
		if #u.path ~= 2 or u.kind == U_TRANSPORT then
			return self:unit_tile(u) -- (a ship: its route bends, and it is slow)
		end
		local W = self.W
		local a, b = u.path[1], u.path[2]
		local f = math.clamp((self.tick + ticks - u.start_tick) * 100 / math.max(u.tpt, 1), 0, 1)
		return math.floor(a // W + (b // W - a // W) * f + 0.5) * W + math.floor(a % W + (b % W - a % W) * f + 0.5)
	end

	--- A random tile about `r` full-size tiles from `t` (on the map).
	function C:_air_point(t: number, r: number): number
		local W, H = self.W, self.H
		local a = self.rng:randf() * 2 * math.pi
		local d = r / self.R.K_LIN * (0.6 + 0.4 * self.rng:randf())
		local x = math.clamp(math.floor(t % W + math.cos(a) * d + 0.5), 0, W - 1)
		local y = math.clamp(math.floor(t // W + math.sin(a) * d + 0.5), 0, H - 1)
		return y * W + x
	end

	--- The cargo plane changes hands and flies to the captor's nearest airport, whose owner is paid when it
	--- lands for all it has flown.
	function C:_capture_cargo(u, v, vpos: number)
		local tick = self.tick
		local victim = v.owner
		local flown = v.traveled * math.clamp((tick - v.start_tick) * 100 / math.max(v.tpt, 1), 0, 1)
		self:remove_unit(v, Defs.DEL_CAPTURED)
		self:_vet_progress(u, Rules.WARSHIP_VET_TRANSPORTS)
		local last = self._cargo_msg_tick
		if tick - (last[victim] or -1000) >= 150 then
			last[victim] = tick
			self:msg(victim, Defs.MSG_BAD, string.format("%s's fighters are capturing your cargo planes", self.o_name[u.owner]))
		end
		self:msg(u.owner, Defs.MSG_GOOD, string.format("Your fighter captured a cargo plane from %s", self.o_name[victim]))
		self:_on_cargo_captured(victim, u.owner, vpos)
		local home = self:_nearest_airport(u.owner, vpos)
		if home == nil then
			return
		end
		local d = math.sqrt(self.range_d2(vpos, home.tile)) * self.R.K_LIN
		local ticks = math.max(20, math.floor(d / Rules.CARGO_SPEED_FULL + 0.5))
		local w = Unit.new()
		w.kind = U_CARGO
		w.owner = u.owner
		w.path = { vpos, home.tile }
		w.start_tick = tick
		w.tpt = ticks * 100
		w.dst_sid = home.sid
		w.traveled = flown + d
		w.end_tick = tick + ticks
		self:add_unit(w)
	end

	--- Hook (Sim: the AI answers).
	function C:_on_cargo_captured(_victim: number, _captor: number, _tile: number) end
end

return SimFighters
