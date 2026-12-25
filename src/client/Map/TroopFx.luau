--!native
-- The war you can see: little soldiers, tanks and planes along the fronts.
--   * every front of the local player (its wars, and the land it is taking) is lined with places, one per
--     cell of a grid on the map, from end to end: when there are more cells than places the grid gets
--     coarser, never shorter. The biggest other wars on screen are lined the same way, their front followed
--     out from the attack's anchor;
--   * a place keeps its figures: when the front moves on they walk to the nearest place of the same war;
--   * what they are follows each army's mix (War.mix_code: quarters, never how many), what they do the
--     attacker's share of the power there (attack.power, 0..100): the side ahead presses on, an even fight
--     is held standing, the side behind gives ground;
--   * the figures are blue for the player, green for allies and red for whoever fights them (other
--     nations' wars: their own colours), over a small disc of the same colour;
--   * now and then one falls, sooner on the side that is losing: a soldier is thrown on his back, a tank
--     blows up and burns, a plane spins down and crashes. They lie where they fell for a moment while the
--     front moves on, and another walks up to their place.
local RS = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Airfront = RS:WaitForChild("Airfront")
local Core = Airfront:WaitForChild("Core")
local Defs = require(Core:WaitForChild("Defs")) :: any
local War = require(Core:WaitForChild("War")) :: any
local Sprites = require(Airfront:WaitForChild("Assets"):WaitForChild("MapSprites")) :: any
local FrameClock = require(script.Parent:WaitForChild("FrameClock")) :: any
local LowPower = require(script.Parent:WaitForChild("LowPower")) :: any
local SkinTroops = require(script.Parent:WaitForChild("SkinTroops")) :: any

local TroopFx = {}
TroopFx.__index = TroopFx

TroopFx.POLL_S = 0.35
--- Px between places, and the most of them (phones and tablets: wider apart, fewer).
TroopFx.SPACING_PX = 44
TroopFx.SPACING_TOUCH = 52
TroopFx.MAX = 56
TroopFx.MAX_TOUCH = 26
--- Figures show from this many px per full-size tile.
TroopFx.MIN_SCALE = 1.1
TroopFx.Z = 14
--- Attacker's share of the power from which it presses on, and under which it gives ground.
TroopFx.AHEAD = 0.58
TroopFx.BEHIND = 0.42
--- Wars between others: how many are lined, how far along their front, and how often it is followed again.
TroopFx.OTHERS = 5
TroopFx.TRACE_TILES = 260
TroopFx.TRACE_S = 1.2
--- Deaths a second per figure: at even strength, and what losing badly adds.
TroopFx.DEATH_RATE = 0.035
TroopFx.DEATH_LOSING = 0.12
--- Falling and lying there, the place empty, walking up.
TroopFx.FALL_S = 2.2
TroopFx.GONE_S = 0.8
TroopFx.WALK_S = 1.6
TroopFx.LEAVE_S = 0.45

TroopFx.OWN = Color3.fromRGB(70, 176, 255)
TroopFx.ALLY = Color3.fromRGB(92, 226, 118)
TroopFx.ENEMY = Color3.fromRGB(255, 74, 62)

local CELL = Sprites.figures.cell
local SOLDIER, TANK, PLANE = 1, 2, 3
--- Cells of the figures' second row: a soldier hit, a soldier down, a tank's wreck, a blast, smoke.
local C_FLASH, C_HIT, C_DOWN, C_WRECK, C_BLAST, C_SMOKE = 7, 8, 9, 10, 11, 12
local GLOW_WAR = Color3.fromRGB(255, 120, 50)
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

type Figure = {
	img: ImageLabel,
	flash: ImageLabel,
	base: Frame,
	kind: number,
	cell: number,
	--- which way it looks (degrees; nil: not yet)
	rot: number?,
	lit: boolean,
	seed: number,
	col: Color3,
	--- which side it is on (1 the attacker's, -1 the defender's) and its place across the line
	side: number,
	lane: number,
	--- seconds since it fell (nil: standing), and where (map tiles)
	dead: number?,
	fu: number?,
	fv: number?,
	--- the cell its flash shows
	fx: number,
	--- seconds of its walk up to the line left
	walk: number,
}
type Place = {
	key: number,
	war: number,
	u: number,
	v: number,
	tu: number,
	tv: number,
	nx: number,
	ny: number,
	power: number,
	figs: { Figure },
	fight: boolean,
	glow: ImageLabel,
	age: number,
	out: number?,
	seen: boolean,
}
--- A cell of a front: the tile nearest its middle, and which way the attacker pushes.
type Cand = { key: number, war: number, at: any, u: number, v: number, nx: number, ny: number, d: number }

function TroopFx.new(parent: Instance, view: any)
	local self = setmetatable({}, TroopFx) :: any
	local root = Instance.new("Frame")
	root.Name = "Troops"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = TroopFx.Z
	root.Parent = parent
	self.root = root
	self.view = view
	self._state = nil :: any
	self._borders = nil :: any
	self._places = {} :: { [number]: Place }
	--- places whose front is gone, fading out
	self._leaving = {} :: { Place }
	self._n = 0
	self._pool = {} :: { Figure }
	self._glows = {} :: { ImageLabel }
	self._poll = 0.0
	--- (other nations' fronts: attack id -> { time, tiles })
	self._traces = {} :: { [number]: any }
	self._coarse = 1
	--- What is fighting on screen (the war's sounds: UI/WarDock): places, tanks and planes among them.
	self.noise = 0
	self.noise_tanks = 0
	self.noise_planes = 0
	return self
end

function TroopFx.bind(self: any, state: any)
	self:unbind()
	self._state = state
end

function TroopFx._free(self: any, p: Place)
	for _, f in p.figs do
		f.img.Visible = false
		f.base.Visible = false
		table.insert(self._pool, f)
	end
	p.glow.Visible = false
	table.insert(self._glows, p.glow)
end

function TroopFx.unbind(self: any)
	self._state = nil
	for _, p in self._places do
		self:_free(p)
	end
	for _, p in self._leaving do
		self:_free(p)
	end
	table.clear(self._places)
	table.clear(self._leaving)
	table.clear(self._traces)
	self._n = 0
	self.noise, self.noise_tanks, self.noise_planes = 0, 0, 0
end

function TroopFx.destroy(self: any)
	self:unbind()
	self.root:Destroy()
end

function TroopFx.set_borders(self: any, tracker: any)
	self._borders = tracker
end

local function image(parent: Instance, id: string, z: number): ImageLabel
	local l = Instance.new("ImageLabel")
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Image = id
	l.ZIndex = z
	l.Parent = parent
	return l
end

--- What the small image on a figure shows: its shots, or the blast and the smoke when it is destroyed.
local function show_fx(f: Figure, cell: number, size: number, alpha: number, x: number, y: number)
	local l = f.flash
	if f.fx ~= cell then
		f.fx = cell
		l.ImageRectOffset = Vector2.new(cell % 8 * CELL, cell // 8 * CELL)
	end
	l.Size = UDim2.fromScale(size, size)
	l.Position = UDim2.fromScale(x, y)
	l.ImageTransparency = 1 - alpha
	l.Visible = true
end

--- Back on its feet.
local function revive(f: Figure)
	f.dead, f.fu, f.fv = nil, nil, nil
	f.img.ImageColor3 = f.col
	f.lit = false
	f.flash.Visible = false
end

--- `col`: its owner's colour, for the disc; `look`: its owner's land (SkinTroops), which the figure wears.
function TroopFx._figure(self: any, kind: number, col: Color3, side: number, lane: number, look: any): Figure
	local f: Figure? = table.remove(self._pool)
	if f == nil then
		local base = Instance.new("Frame")
		base.AnchorPoint = Vector2.new(0.5, 0.5)
		base.BorderSizePixel = 0
		base.ZIndex = TroopFx.Z + 1
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = base
		-- (a dark edge: its owner's land is of the same colour)
		local ring = Instance.new("UIStroke")
		ring.Thickness = 1.5
		ring.Color = BLACK
		ring.Transparency = 0.45
		ring.Parent = base
		base.Parent = self.root
		local img = image(self.root, Sprites.figures.id, TroopFx.Z + 2)
		img.ImageRectSize = Vector2.new(CELL, CELL)
		local s = image(img, Sprites.figures.id, TroopFx.Z + 3)
		s.ImageRectOffset = Vector2.new(CELL * 7, 0)
		s.ImageRectSize = Vector2.new(CELL, CELL)
		s.Size = UDim2.fromScale(0.7, 0.7)
		s.Visible = false
		f = {
			img = img,
			flash = s,
			base = base,
			kind = 0,
			cell = -1,
			rot = nil,
			lit = false,
			seed = 0,
			col = WHITE,
			side = 1,
			lane = 0,
			dead = nil,
			fu = nil,
			fv = nil,
			fx = C_FLASH,
			walk = 0,
		}
	end
	local g = f :: Figure
	g.kind = kind
	g.seed = math.random()
	g.cell = -1
	g.side = side
	g.lane = lane
	revive(g)
	g.walk = 0
	local sheet = if look ~= nil then look.sheet else nil
	g.img.Image = sheet or Sprites.figures.id
	g.col = if sheet ~= nil then WHITE else (if look ~= nil then look.color else col):Lerp(WHITE, if look ~= nil then 0.3 else 0.5)
	g.img.ImageColor3 = g.col
	g.rot = nil
	g.base.BackgroundColor3 = col:Lerp(BLACK, 0.55)
	return g
end

--- One of an army's types, by its mix: `roll` 0..3 picks the quarter.
local function kind_of(mix: number, roll: number): number
	local s, t = War.mix_parts(mix)
	if roll < s then
		return SOLDIER
	elseif roll < s + t then
		return TANK
	end
	return PLANE
end

--- An owner's troops wear its colour, the one of its land (blue, green and red by side until
--- 2026-12-24: whose they were could not be told).
function TroopFx._color(self: any, id: number, _against: number): Color3
	return self._state:owner_color(id)
end

function TroopFx._new_place(self: any, c: Cand): Place
	local at = c.at
	local glow: ImageLabel? = table.remove(self._glows)
	if glow == nil then
		glow = image(self.root, Sprites.tree.id, TroopFx.Z)
		local hx = Sprites.tree.hex
		glow.ImageRectOffset = Vector2.new(hx * 2, Sprites.tree.hex_y)
		glow.ImageRectSize = Vector2.new(hx, hx)
		glow.ImageColor3 = GLOW_WAR
	end
	local figs = {}
	local ca = self:_color(at.attacker, at.target)
	local la = SkinTroops.of(self._state, at.attacker)
	if at.target == 0 then
		table.insert(figs, self:_figure(kind_of(at.mix, math.random(0, 3)), ca, 1, 0, la))
	else
		local cd = self:_color(at.target, at.attacker)
		local ld = SkinTroops.of(self._state, at.target)
		-- (the stronger side has one more here and there)
		local strong = if at.power >= 50 then 1 else -1
		local extra = math.random() < 0.35 + math.abs(at.power - 50) / 80
		local a2 = extra and strong == 1
		local d2 = extra and strong == -1
		table.insert(figs, self:_figure(kind_of(at.mix, math.random(0, 3)), ca, 1, if a2 then -0.55 else 0, la))
		table.insert(figs, self:_figure(kind_of(at.dmix, math.random(0, 3)), cd, -1, if d2 then -0.55 else 0, ld))
		if a2 then
			table.insert(figs, self:_figure(kind_of(at.mix, math.random(0, 3)), ca, 1, 0.55, la))
		elseif d2 then
			table.insert(figs, self:_figure(kind_of(at.dmix, math.random(0, 3)), cd, -1, 0.55, ld))
		end
	end
	return {
		key = c.key,
		war = c.war,
		u = c.u,
		v = c.v,
		tu = c.u,
		tv = c.v,
		nx = c.nx,
		ny = c.ny,
		power = 0.5,
		figs = figs,
		fight = at.target ~= 0,
		glow = glow :: ImageLabel,
		age = 0,
		out = nil,
		seen = true,
	}
end

local NX = { -1, 1, 0, 0 }
local NY = { 0, 0, -1, 1 }

--- The tiles along the front of attack `a` (neither side ours), followed out from its anchor.
function TroopFx._trace(self: any, a: any, now: number, W: number, H: number): { number }
	local tr = self._traces[a.aid]
	if tr ~= nil and now - tr.t < TroopFx.TRACE_S then
		return tr.tiles
	end
	local st = self._state
	local tiles: { number } = {}
	local at, tg = a.attacker, a.target
	-- (is `t` the attacker's, touching the defender?)
	local function front(t: number): boolean
		if st:tile_owner(t) ~= at then
			return false
		end
		local x, y = t % W, t // W
		return (x > 0 and st:tile_owner(t - 1) == tg)
			or (x < W - 1 and st:tile_owner(t + 1) == tg)
			or (y > 0 and st:tile_owner(t - W) == tg)
			or (y < H - 1 and st:tile_owner(t + W) == tg)
	end
	local ax, ay = a.anchor_tile % W, a.anchor_tile // W
	local start = -1
	for r = 0, 6 do
		for dy = -r, r do
			for dx = -r, r do
				if math.max(math.abs(dx), math.abs(dy)) == r then
					local x, y = ax + dx, ay + dy
					if start < 0 and x >= 0 and y >= 0 and x < W and y < H and front(y * W + x) then
						start = y * W + x
					end
				end
			end
		end
		if start >= 0 then
			break
		end
	end
	if start >= 0 then
		local seen = { [start] = true }
		tiles[1] = start
		local i = 1
		while i <= #tiles and #tiles < TroopFx.TRACE_TILES do
			local t = tiles[i]
			i += 1
			local x, y = t % W, t // W
			for dy = -1, 1 do
				for dx = -1, 1 do
					local nx, ny = x + dx, y + dy
					if nx >= 0 and ny >= 0 and nx < W and ny < H then
						local n = ny * W + nx
						if not seen[n] then
							seen[n] = true
							if front(n) then
								table.insert(tiles, n)
							end
						end
					end
				end
			end
		end
	end
	self._traces[a.aid] = { t = now, tiles = tiles }
	return tiles
end

function TroopFx._poll_wars(self: any)
	local st = self._state
	for _, p in self._places do
		p.seen = false
	end
	local cam = self.view.rig
	local W, H = st.map.W or Defs.W, st.map.H or Defs.H
	local k = tonumber(st.map.k_lin) or 1
	local cands: { [number]: Cand } = {}
	local count = 0
	local touch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	local most = if LowPower.on then 10 elseif touch then TroopFx.MAX_TOUCH else TroopFx.MAX
	local cell = 1.0
	if cam.scale / k >= TroopFx.MIN_SCALE and st.phase == Defs.PHASE_PLAYING then
		local me = st.local_owner
		-- (the grid follows the zoom in steps, so that places don't all change while it moves)
		cell = math.max(1, (if touch then TroopFx.SPACING_TOUCH else TroopFx.SPACING_PX) / cam.scale)
		cell = math.max(1, 2 ^ (math.floor(math.log(cell, 2) * 2 + 0.5) / 2)) * self._coarse
		local vp = cam:viewport_size()
		local x0, y0 = cam:screen_to_map(-24, -24)
		local x1, y1 = cam:screen_to_map(vp.X + 24, vp.Y + 24)
		-- a tile of a front, the attacker pushing towards (nx, ny) from it (or into it)
		local function add(war: number, at: any, x: number, y: number, nx: number, ny: number)
			local gx, gy = math.floor(x / cell), math.floor(y / cell)
			local key = (war * 4096 + gy) * 4096 + gx
			local dx, dy = x - (gx + 0.5) * cell, y - (gy + 0.5) * cell
			local d = dx * dx + dy * dy
			local c = cands[key]
			if c == nil then
				cands[key] = { key = key, war = war, at = at, u = x + 0.5, v = y + 0.5, nx = nx, ny = ny, d = d }
				count += 1
			else
				c.nx += nx
				c.ny += ny
				if d < c.d then
					c.d, c.u, c.v = d, x + 0.5, y + 0.5
				end
			end
		end
		-- the player's wars, by rival (one attack each way: the player's own is the one shown)
		local mine: { [number]: any } = {}
		local others = {}
		local any = false
		for _, a in st.attacks do
			if a.retreating then
				continue
			end
			if me ~= 0 and a.attacker == me then
				mine[a.target] = a
				any = true
			elseif me ~= 0 and a.target == me and a.attacker ~= 0 then
				if mine[a.attacker] == nil then
					mine[a.attacker] = a
				end
				any = true
			elseif a.anchor_tile >= 0 and a.target ~= 0 then
				local ax, ay = a.anchor_tile % W, a.anchor_tile // W
				if ax >= x0 and ax <= x1 and ay >= y0 and ay <= y1 then
					table.insert(others, a)
				end
			end
		end
		local tracker = self._borders
		if any and tracker ~= nil and tracker.me == me then
			local map = st.map
			local free = mine[0] ~= nil
			for t in tracker.border do
				local x, y = t % W, t // W
				if x < x0 or x > x1 or y < y0 or y > y1 then
					continue
				end
				for i = 1, 4 do
					local ax, ay = x + NX[i], y + NY[i]
					if ax < 0 or ay < 0 or ax >= W or ay >= H then
						continue
					end
					local n = ay * W + ax
					local o = st:tile_owner(n)
					if o == me or (o == 0 and not (free and map:is_contestable(n))) then
						continue
					end
					local a = mine[o]
					if a ~= nil then
						local d = if a.attacker == me then 1 else -1
						add(o * 2 + (if d > 0 then 1 else 0), a, x, y, NX[i] * d, NY[i] * d)
					end
				end
			end
		end
		if #others > 0 then
			table.sort(others, function(p, q)
				return p.troops > q.troops
			end)
			local now = FrameClock.now()
			for i = 1, math.min(#others, TroopFx.OTHERS) do
				local a = others[i]
				for _, t in self:_trace(a, now, W, H) do
					local x, y = t % W, t // W
					if x < x0 or x > x1 or y < y0 or y > y1 then
						continue
					end
					for j = 1, 4 do
						local ax, ay = x + NX[j], y + NY[j]
						if ax >= 0 and ay >= 0 and ax < W and ay < H and st:tile_owner(ay * W + ax) == a.target then
							add(4096 + a.aid, a, x, y, NX[j], NY[j])
						end
					end
				end
			end
		end
		for aid in self._traces do
			if st.attacks[aid] == nil then
				self._traces[aid] = nil
			end
		end
		-- (too many for the places there are: a coarser grid next time, back when there is room again)
		if count > most then
			self._coarse = math.min(self._coarse * math.max(1.2, math.sqrt(count / most)), 16)
		elseif self._coarse > 1 and count < most * 0.6 then
			self._coarse = math.max(1, self._coarse / 1.25)
		end
	end
	-- the same cell of the same war: the same place
	local fresh: { Cand } = {}
	for key, c in cands do
		local p = self._places[key]
		if p ~= nil then
			self:_aim(p, c)
		else
			table.insert(fresh, c)
		end
	end
	-- the front moved on: the figures of a place it left walk to the nearest new one
	local reach = (cell * 2.6) ^ 2
	local gone: { Place } = {}
	for _, p in self._places do
		if not p.seen then
			table.insert(gone, p)
		end
	end
	for _, c in fresh do
		local best, bd = nil, reach
		for _, p in gone do
			if not p.seen and p.war == c.war then
				local dx, dy = p.tu - c.u, p.tv - c.v
				local d = dx * dx + dy * dy
				if d < bd then
					best, bd = p, d
				end
			end
		end
		if best ~= nil then
			self._places[best.key] = nil
			best.key = c.key
			self._places[c.key] = best
			self:_aim(best, c)
		elseif self._n < most then
			local p = self:_new_place(c)
			self._places[c.key] = p
			self._n += 1
			self:_aim(p, c)
		end
	end
	for _, p in gone do
		if not p.seen then
			self._places[p.key] = nil
			self._n -= 1
			p.out = 0
			table.insert(self._leaving, p)
		end
	end
	local n, tanks, planes = 0, 0, 0
	for _, p in self._places do
		if p.fight then
			n += 1
			local t, a = false, false
			for _, f in p.figs do
				t = t or f.kind == TANK
				a = a or f.kind == PLANE
			end
			tanks += if t then 1 else 0
			planes += if a then 1 else 0
			-- the ones that fall
			for _, f in p.figs do
				if f.dead == nil and f.walk <= 0 then
					local own = if f.side == 1 then p.power else 1 - p.power
					local rate = TroopFx.DEATH_RATE + TroopFx.DEATH_LOSING * math.max(0, 0.5 - own) * 2
					if math.random() < rate * TroopFx.POLL_S then
						f.dead = 0
					end
				end
			end
		end
	end
	self.noise, self.noise_tanks, self.noise_planes = n, tanks, planes
end

--- Place `p` holds cell `c` of its front.
function TroopFx._aim(_self: any, p: Place, c: Cand)
	p.seen = true
	p.tu, p.tv = c.u, c.v
	local l = math.sqrt(c.nx * c.nx + c.ny * c.ny)
	if l > 0.01 then
		p.nx, p.ny = c.nx / l, c.ny / l
	end
	p.power = if c.at.target == 0 then 1.0 else c.at.power / 100
end

--- Draws `f` for the side pushing along (nx, ny) with share `power` of the strength; `moving`: the front
--- is on its way to somewhere else.
local function draw(f: Figure, cam: any, x: number, y: number, nx: number, ny: number, power: number, sz: number, now: number, fade: number, moving: boolean, fight: boolean, turn: number)
	local seed = f.seed
	local along, cell = 0.0, 0
	local alpha = 1.0
	local shoots = fight
	local step = math.floor(now * 4.5 + seed * 10) % 2
	if f.kind == PLANE then
		-- passes over the front, one after another
		local c = (now * 0.13 + seed) % 1
		along = (c * 2 - 1) * sz * 1.8
		alpha = math.min(1, math.min(c, 1 - c) * 7)
		cell = 6
		shoots = fight and c > 0.35 and c < 0.6
	elseif power >= TroopFx.AHEAD then
		-- presses on: the next ones come up behind the first
		local c = (now * 0.14 + seed) % 1
		along = (c - 1) * sz * 0.6
		alpha = math.min(1, math.min(c * 7, (1 - c) * 9))
		cell = if f.kind == TANK then 4 + step else step
	elseif power <= TroopFx.BEHIND then
		-- gives ground, facing the enemy
		local c = (now * 0.11 + seed) % 1
		along = -(c * 0.7 + 0.1) * sz
		alpha = math.min(1, math.min(c * 7, (1 - c) * 9))
		cell = if f.kind == TANK then 4 + step else 2 + step
	else
		-- holds the line
		along = -sz * 0.28 + math.sin(now * 0.9 + seed * 6) * sz * 0.05
		cell = if f.kind == TANK then (if moving then 4 + step else 4) elseif moving then step else (if (now * 0.3 + seed) % 1 < 0.8 then 2 else 3)
	end
	if f.walk > 0 and f.kind ~= PLANE then
		-- another walks up from behind
		local w = f.walk / TroopFx.WALK_S
		along -= w * sz * 1.5
		alpha *= math.min(1, (1 - w) * 3)
		cell = if f.kind == TANK then 4 + step else step
		shoots = false
	end
	local gap = if f.kind == PLANE then 0 else -sz * 0.4
	local across = (f.lane + (seed - 0.5) * 0.3) * sz
	local px = x + nx * (along + gap) - ny * across
	local py = y + ny * (along + gap) + nx * across
	local img = f.img
	local d = if f.kind == SOLDIER then sz * 1.1 else sz * 1.35
	-- (seen from above, like the ships: turned to the enemy, whichever way the front runs)
	local want = math.deg(math.atan2(ny, nx))
	local rot = f.rot
	if rot == nil then
		rot = want
	else
		rot += ((want - rot + 180) % 360 - 180) * turn
	end
	f.rot = rot
	local dead = f.dead
	local standing = 1.0
	if dead ~= nil then
		-- it stays on the ground where it fell, whatever the front does
		if f.fu == nil then
			f.fu, f.fv = cam:screen_to_map(px, py)
		end
		px, py = cam:map_to_screen(f.fu, f.fv)
		local q = math.min(1, dead / TroopFx.FALL_S)
		local spin = if seed < 0.5 then -1 else 1
		shoots = false
		standing = math.max(0, 1 - dead * 4)
		alpha = math.min(1, (1 - q) * 4)
		if f.kind == SOLDIER then
			-- hit, thrown back, down on his back
			local b = math.min(1, dead / 0.35)
			local back = (1 - (1 - b) * (1 - b)) * sz * 0.55
			px -= nx * back
			py -= ny * back
			rot += spin * 35 * b
			cell = if b < 0.55 then C_HIT else C_DOWN
			d *= 1.15 + 0.25 * math.sin(b * math.pi)
			if dead < 0.12 then
				show_fx(f, C_BLAST, 0.55, 0.9, 0.6, 0.5)
			else
				f.flash.Visible = false
			end
			img.ImageColor3 = f.col:Lerp(BLACK, 0.25 * b)
		elseif f.kind == TANK then
			-- a blast, then the wreck smokes
			cell = if dead < 0.1 then 4 else C_WRECK
			rot += spin * 14 * math.min(1, dead * 5)
			if dead < 0.4 then
				local b = dead / 0.4
				show_fx(f, C_BLAST, 0.6 + 1.1 * b, math.min(1, (1 - b) * 2), 0.5, 0.5)
			else
				local b = (dead - 0.4) * 0.8 % 1
				show_fx(f, C_SMOKE, 0.4 + 0.7 * b, alpha * fade * 0.8 * math.min(1, (1 - b) * 2, b * 5), 0.42, 0.42)
			end
			img.ImageColor3 = f.col:Lerp(BLACK, 0.45 * math.min(1, dead * 4))
		else
			-- spins down, smaller and smaller, and crashes
			local b = math.min(1, dead / 1.35)
			local on = b * (2 - b) * sz * 1.9
			px += nx * on
			py += ny * on
			rot += spin * 400 * b * b
			d *= 1 - 0.45 * b
			cell = 6
			if b < 1 then
				alpha = 1
				local w = dead * 3 % 1
				show_fx(f, C_SMOKE, 0.4 + 0.5 * w, 0.75 * (1 - w), 0.1 - 0.35 * w, 0.5)
			else
				alpha = 0
				local e = math.min(1, (dead - 1.35) / 0.5)
				show_fx(f, C_BLAST, 0.8 + 1.4 * e, (1 - e) * fade, 0.5, 0.5)
			end
			img.ImageColor3 = f.col:Lerp(BLACK, 0.4 * b)
		end
	end
	local t = 1 - alpha * fade
	img.Position = UDim2.fromOffset(px, py)
	img.Size = UDim2.fromOffset(d, d)
	img.ImageTransparency = t
	img.Rotation = rot
	if f.cell ~= cell then
		f.cell = cell
		img.ImageRectOffset = Vector2.new(cell % 8 * CELL, cell // 8 * CELL)
	end
	-- the shots: a flash of 60 ms, a couple a second (a tank's gun, one every two seconds)
	local beat = if f.kind == TANK then 0.5 else 1.7
	local lit = shoots and (now * beat + seed * 7) % 1 < 0.06 * beat and alpha > 0.5
	if lit then
		show_fx(f, C_FLASH, 0.7, 1, if f.kind == PLANE then 1.05 else 1.12, 0.5)
	elseif f.lit then
		f.flash.Visible = false
	end
	f.lit = lit
	img.Visible = true
	-- the disc under it says whose it is
	local base = f.base
	if f.kind == PLANE or standing <= 0 then
		base.Visible = false
	else
		base.Position = UDim2.fromOffset(px, py)
		base.Size = UDim2.fromOffset(d * 1.02, d * 1.02)
		base.BackgroundTransparency = 1 - 0.85 * standing * (1 - t)
		base.Visible = true
	end
end

function TroopFx._draw_place(_self: any, p: Place, cam: any, sz: number, now: number, dt: number, fade: number)
	local x, y = cam:map_to_screen(p.u, p.v)
	local du, dv = p.tu - p.u, p.tv - p.v
	local turn = 1 - math.exp(-dt * 5)
	local moving = (du * du + dv * dv) * cam.scale * cam.scale > 9
	for _, f in p.figs do
		if f.walk > 0 then
			f.walk -= dt
		end
		local dead = f.dead
		if dead ~= nil then
			dead += dt
			f.dead = dead
			if dead >= TroopFx.FALL_S + TroopFx.GONE_S * (0.6 + f.seed) then
				revive(f)
				f.rot = nil
				f.walk = TroopFx.WALK_S
				f.seed = math.random()
			elseif dead >= TroopFx.FALL_S then
				f.img.Visible = false
				f.base.Visible = false
				continue
			end
		end
		if f.side == 1 then
			draw(f, cam, x, y, p.nx, p.ny, p.power, sz, now, fade, moving, p.fight, turn)
		else
			draw(f, cam, x + p.nx * sz * 0.5, y + p.ny * sz * 0.5, -p.nx, -p.ny, 1 - p.power, sz, now, fade, moving, true, turn)
		end
	end
	local g = p.glow
	if p.fight and not LowPower.on then
		g.Visible = true
		g.Position = UDim2.fromOffset(x, y)
		local gd = sz * 3
		g.Size = UDim2.fromOffset(gd, gd)
		g.ImageTransparency = 1 - fade * (0.22 + 0.07 * math.sin(now * 3 + p.figs[1].seed * 6))
	else
		g.Visible = false
	end
end

function TroopFx.tick(self: any, dt: number)
	local st = self._state
	if st == nil then
		return
	end
	self._poll -= dt
	if self._poll <= 0 then
		self._poll = TroopFx.POLL_S
		self:_poll_wars()
	end
	if self._n == 0 and #self._leaving == 0 then
		return
	end
	local now = FrameClock.now()
	local cam = self.view.rig
	local k = tonumber(st.map.k_lin) or 1
	local sz = math.clamp(cam.scale / k * 5, 15, 32)
	-- (they follow the line at a walk, and hurry when it runs away from them)
	local far = cam.scale / 30
	for _, p in self._places do
		local gu, gv = p.tu - p.u, p.tv - p.v
		local glide = 1 - math.exp(-dt * (1.5 + math.min(5, math.sqrt(gu * gu + gv * gv) * far)))
		p.u += (p.tu - p.u) * glide
		p.v += (p.tv - p.v) * glide
		p.age += dt
		self:_draw_place(p, cam, sz, now, dt, math.min(1, p.age * 2.5))
	end
	for i = #self._leaving, 1, -1 do
		local p = self._leaving[i]
		p.out = (p.out :: number) + dt
		if (p.out :: number) >= TroopFx.LEAVE_S then
			table.remove(self._leaving, i)
			self:_free(p)
		else
			self:_draw_place(p, cam, sz, now, dt, math.min(1, p.age * 2.5) * (1 - (p.out :: number) / TroopFx.LEAVE_S))
		end
	end
end

return TroopFx
