--!native
-- Effects on the 2D map: a nuke's shockwave ring grows to its
-- blast radius (never past what it breaks: 2026-12-25) over 1.5 s behind a white flash, a destroyed ship / shot-down nuke pops a small
-- ring (0.8 s), and the camera shakes a little for nukes near the view. Pooled GUI circles.
-- Conquests by the local player: two swords fly in at the conquered name's place and clash in an X, a
-- spark where they meet (Assets/MapFx), and the gold taken ("+ 12.3K") below them; at most CONQUEST_MAX
-- at once, the oldest gives way. It keeps a minimum on-screen size, so a zoomed-out map still shows it.
-- Income (2026-10-07:
-- trains show the little money-increase popup as they pass through cities too): gold the local
-- player earned at a tile, a train's stop at a station, is a white "+ 25.0K" that starts 3 full-size tiles
-- above the tile, rises 3 tiles a second and fades out over 1.5 s (font 6 tiles). It keeps a minimum
-- size on screen and is not drawn on a map zoomed far out (and is never bigger than
-- 40 px).
-- Explosions are a flash and a ring, no fire (2026-12-24: the animated fireballs, flames and smoke were taken
-- out): a destroyed defense post or Arsenal structure, a plane hit or brought down leave a small ring; a nuke's
-- grows to its blast radius, and its crater starts red hot and cools (FalloutGlow).
-- Every pooled object remembers what it was last given and is written only what changed (2026-10-26,
-- phones' slow frames: a nuke's 240 debris sprites were written six properties each a frame, with the
-- view still and between their frames), and spent effects leave their lists in one pass, in order.
local ContentProvider = game:GetService("ContentProvider")
local RS = game:GetService("ReplicatedStorage")
local Airfront = RS:WaitForChild("Airfront")
local Defs = require(Airfront:WaitForChild("Core"):WaitForChild("Defs")) :: any
local Rules = require(Airfront:WaitForChild("Core"):WaitForChild("Rules")) :: any
-- Every sprite here is drawn for Rofront, rows of one atlas (tools/assets/make_map_fx.py; 2026-10-25:
-- all new art): the conquest's flag.
local MapFx = require(Airfront:WaitForChild("Assets"):WaitForChild("MapFx")) :: any
local FrameClock = require(script.Parent:WaitForChild("FrameClock")) :: any

local FxLayer = {}
FxLayer.__index = FxLayer

FxLayer.NUKE_SHOCK_S = 1.5
FxLayer.POP_S = 0.8
FxLayer.POP_RADIUS = 40 -- full-size tiles (the ring of a ship or nuke shot down)
FxLayer.Z = 16
FxLayer.CONQUEST_S = 1.7
--- (a country or a player: bigger, with the laurel behind, and longer)
FxLayer.CONQUEST_BIG_S = 3.0
FxLayer.CONQUEST_BIG = 1.55
FxLayer.CONQUEST_FADE_OUT = 0.76
FxLayer.CONQUEST_MAX = 3
--- the swords meet this long after they appear (s); how wide a sword is drawn (full-size tiles, px at least
--- and at most)
FxLayer.CLASH_S = 0.24
FxLayer.SWORD_WORLD = 26
FxLayer.SWORD_MIN_PX = 70
FxLayer.SWORD_MAX_PX = 140
FxLayer.GOLD_SIZE = 6 -- full-size tiles
FxLayer.GOLD_MIN_PX = 17
FxLayer.GOLD_FONT = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
--- Income popups: lifetime, rise (full-size tiles a second), where it starts
--- (tiles above the tile), the font (tiles; at least BONUS_MIN_PX on screen), the zoom (px per full-size
--- tile) under which none are drawn, and how many may be up at once.
FxLayer.BONUS_S = 1.5
FxLayer.BONUS_RISE = 3.0
FxLayer.BONUS_Y_OFFSET = -3.0
FxLayer.BONUS_SIZE = 6.0
FxLayer.BONUS_MIN_PX = 13
--- (on a map zoomed far in, 6 tiles of text would fill the screen)
FxLayer.BONUS_MAX_PX = 40
FxLayer.BONUS_CULL_ZOOM = 0.3
FxLayer.BONUS_MAX = 48
--- How thick a bomb of an air strike's row looks as it leaves the fighter (full-size tiles; the row itself:
--- Rules.RUN_*).
FxLayer.RUN_BOMB = 3.2

type Fx = { u: number, v: number, r0: number, r1: number, t0: number, dur: number, col: Color3, flash: boolean }
type Pop = { u: number, v: number, t0: number, big: boolean, text: string }
--- The pools' GUI objects, each with what it was last given (Roblox's own values, kept here: an object
--- shown for another effect still shows them, so nothing needs resetting; `vis` its Visible).
type FxGui = {
	frame: Frame,
	stroke: UIStroke,
	vis: boolean,
	x: number,
	y: number,
	d: number,
	col: Color3?,
	fill_t: number,
	stroke_col: Color3?,
	width: number,
	stroke_t: number,
}
type PopGui = { crown: ImageLabel, left: ImageLabel, right: ImageLabel, spark: ImageLabel, gold: TextLabel, stroke: UIStroke }
type Bonus = { u: number, v: number, t0: number, text: string }
type BonusGui = {
	label: TextLabel,
	stroke: UIStroke,
	vis: boolean,
	text: string?,
	size: number,
	x: number,
	y: number,
	text_t: number,
	width: number,
	stroke_t: number,
}

function FxLayer.new(parent: Instance, view: any)
	local self = setmetatable({}, FxLayer) :: any
	local root = Instance.new("Frame")
	root.Name = "Fx"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = FxLayer.Z
	root.Parent = parent
	self.root = root
	self.view = view
	self._state = nil :: any
	self._fx = {} :: { Fx }
	self._frames = {} :: { FxGui }
	self._pops = {} :: { Pop }
	self._pop_gui = {} :: { PopGui }
	self._bonus = {} :: { Bonus }
	self._bonus_gui = {} :: { BonusGui }
	--- the defense posts' shots in the air (post_shot)
	self._shots = {} :: { any }
	self._shot_gui = {} :: { any }
	--- an air strike's bombs that landed and the frames of those falling (bombs_step)
	self._bombs = {} :: { any }
	self._bomb_gui = {} :: { Frame }
	-- Fetch the atlas now: a cold download outlasts the 2.5 s conquest popup.
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({ MapFx.id })
		end)
	end)
	return self
end

function FxLayer.bind(self: any, state: any)
	self._state = state
	table.clear(self._fx)
	table.clear(self._pops)
	table.clear(self._bonus)
	table.clear(self._shots)
	table.clear(self._bombs)
end

function FxLayer.unbind(self: any)
	self._state = nil
	table.clear(self._shots)
	table.clear(self._bombs)
	for _, g in self._bomb_gui do
		g.Visible = false
	end
	for _, g in self._shot_gui do
		g.line.Visible, g.puff.Visible, g.label.Visible = false, false, false
	end
	table.clear(self._fx)
	table.clear(self._pops)
	table.clear(self._bonus)
	for _, g in self._frames do
		g.vis = false
		g.frame.Visible = false
	end
	for _, g in self._bonus_gui do
		g.vis = false
		g.label.Visible = false
	end
	for _, g in self._pop_gui do
		g.crown.Visible = false
		g.left.Visible, g.right.Visible, g.spark.Visible, g.gold.Visible = false, false, false, false
	end
end

function FxLayer.destroy(self: any)
	self:unbind()
	self.root:Destroy()
end

local function add_at(self: any, u: number, v: number, r0: number, r1: number, dur: number, col: Color3, flash: any)
	table.insert(self._fx, {
		u = u,
		v = v,
		r0 = r0,
		r1 = r1,
		t0 = FrameClock.now(),
		dur = dur,
		col = col,
		flash = flash,
	})
end

local function add(self: any, tile: number, r0: number, r1: number, dur: number, col: Color3, flash: boolean)
	local st = self._state
	if st == nil or tile < 0 then
		return
	end
	local W = st.map.W or Defs.W
	add_at(self, tile % W + 0.5, tile // W + 0.5, r0, r1, dur, col, flash)
end

--- GameState.nuke_detonated(uid, kind, tile, radius, owner).
function FxLayer.nuke(self: any, kind: number, tile: number, radius: number)
	-- a MIRV splitting into its warheads: nothing (no look radius of its own; a
	-- flash its spread wide whitened the screen)
	if kind == Defs.N_MIRV then
		return
	end
	local r = radius
	local VR = self.view.view_rules
	if VR then
		local _, outer = VR.nuke_radii(kind)
		if outer > 0 then
			r = outer
		end
	end
	if kind == Defs.N_AIRSTRIKE then
		return -- (bomb_hit draws it)
	end
	-- a strike (a shell, an air strike, a slug; Data/Arsenal) is a small burst: no flash, no shake
	-- for a shell, a nudge for the others
	if Rules.NUKE_FLAT ~= nil and Rules.NUKE_FLAT[kind] then
		local col = if kind == Defs.N_SLUG then Color3.new(0.75, 0.6, 1) else Color3.new(1, 0.72, 0.35)
		add(self, tile, 0, math.max(r, 2.5), if kind == Defs.N_SHELL then 0.45 else 0.8, col, false)
		if kind ~= Defs.N_SHELL then
			local cam = self.view.rig
			local x, y = cam:tile_to_screen(tile)
			if cam:on_screen(x, y, 200) then
				cam:add_shake(0.25)
			end
		end
		return
	end
	-- (a warhead's ring without the flash: 350 flashes a look radius
	-- wide whiten the screen)
	add(
		self,
		tile,
		0,
		r,
		FxLayer.NUKE_SHOCK_S,
		if kind == Defs.N_MEGA then Color3.new(0.8, 0.95, 0.45) else Color3.new(1, 0.92, 0.75),
		kind ~= Defs.N_WARHEAD
	)
	local cam = self.view.rig
	local x, y = cam:tile_to_screen(tile)
	if cam:on_screen(x, y, 200) then
		cam:add_shake(if kind == Defs.N_HYDROGEN or kind == Defs.N_MEGA then 0.9 else 0.5)
	end
end

--- A bomb of an air strike's row lands on `tile`: it goes off when the screen gets to that tick
--- (bombs_step, which also draws the bombs on their way down).
function FxLayer.bomb_hit(self: any, tile: number)
	local st = self._state
	if st == nil or tile < 0 then
		return
	end
	local W = st.map.W or Defs.W
	local _, r = self.view.view_rules.nuke_radii(Defs.N_AIRSTRIKE)
	table.insert(self._bombs, { u = tile % W + 0.5, v = tile // W + 0.5, r = r, tick = st.tick })
end

--- `text` fell on `tile` to a strike; `mine`: ours fired it.
function FxLayer.loss(self: any, tile: number, text: string, mine: boolean)
	local st = self._state
	if st == nil or tile < 0 or #self._shots >= FxLayer.SHOT_MAX then
		return
	end
	local W = st.map.W or Defs.W
	local u, v = tile % W + 0.5, tile // W + 0.5
	table.insert(self._shots, { u0 = u, v0 = v, u1 = u, v1 = v, t0 = FrameClock.now(), text = text, type = 0, mine = mine, loss = true })
end

--- A ship destroyed / a nuke shot down at `tile`.
function FxLayer.pop(self: any, tile: number, col: Color3?)
	local st = self._state
	local k = tonumber(st and st.map and st.map.k_lin) or Rules.K_LIN
	add(self, tile, 0, FxLayer.POP_RADIUS / k * 0.25, FxLayer.POP_S, col or Color3.new(1, 0.6, 0.25), false)
end

--- A plane hit at map position (u, v): a spark, bigger for a missile.
function FxLayer.hit(self: any, u: number, v: number, missile: boolean)
	local st = self._state
	if st == nil then
		return
	end
	local W = st.map.W or Defs.W
	local k = tonumber(st.map.k_lin) or Rules.K_LIN
	add(self, math.floor(v) * W + math.floor(u), 0, (if missile then 12 else 4) / k, if missile then 0.4 else 0.2, Color3.new(1, 0.8, 0.45), false)
end

--- A fighter brought down at map position (u, v): a flash and a ring.
function FxLayer.crash(self: any, u: number, v: number)
	local st = self._state
	if st == nil then
		return
	end
	local W = st.map.W or Defs.W
	local k = tonumber(st.map.k_lin) or Rules.K_LIN
	add(self, math.floor(v) * W + math.floor(u), 0, 26 / k, 0.6, Color3.new(1, 0.8, 0.45), true)
end

--- GameState.structure_removed (the structure is still in the state): the ones a capture destroys go
--- up in a small explosion (Sim._struct_tile_changed: a defense post, the Arsenal's structures).
function FxLayer.on_structure_removed(self: any, sid: number)
	local st = self._state
	local s = if st ~= nil then st.structures[sid] else nil
	if s == nil or not (s.kind == Defs.S_DEFENSE or s.kind == Defs.S_ANTITANK or s.kind == Defs.S_ANTIAIR or (s.kind >= Defs.S_ARTILLERY and s.kind <= Defs.S_RAILGUN)) then
		return
	end
	local W = st.map.W or Defs.W
	local k = tonumber(st.map.k_lin) or Rules.K_LIN
	add(self, s.tile, 0, 14 / k, 0.5, Color3.new(1, 0.7, 0.3), false)
end

--- Gold as a popup shows it: one decimal K / M (halves round up), whole numbers
--- below 1,000.
function FxLayer.format_gold(gold: number): string
	local function fixed1(v: number): string
		return string.format("%.1f", math.floor(v * 10 + 0.5) / 10)
	end
	if gold >= 1_000_000 then
		return fixed1(gold / 1_000_000) .. "M"
	elseif gold >= 1_000 then
		return fixed1(gold / 1_000) .. "K"
	end
	return tostring(math.floor(gold))
end

--- The local player conquered someone whose name sat at map tile (u, v) and took `gold`; `big`: a country
--- or a player, not a tribe.
function FxLayer.conquest(self: any, u: number, v: number, gold: number, big: boolean?)
	if self._state == nil then
		return
	end
	while #self._pops >= FxLayer.CONQUEST_MAX do
		table.remove(self._pops, 1)
	end
	table.insert(self._pops, {
		u = u,
		v = v,
		t0 = FrameClock.now(),
		big = big == true,
		text = if gold >= 1 then "+ " .. FxLayer.format_gold(gold) else "",
	})
end

--- The local player earned `gold` at `tile` (GameState.bonus: a train of theirs stopped at a station,
--- or someone's train at a station of theirs).
function FxLayer.bonus(self: any, tile: number, gold: number)
	local st = self._state
	if st == nil or tile < 0 or gold <= 0 then
		return
	end
	local W = st.map.W or Defs.W
	local list = self._bonus
	if #list >= FxLayer.BONUS_MAX then
		table.remove(list, 1)
	end
	table.insert(list, {
		u = tile % W + 0.5,
		v = tile // W + 0.5,
		t0 = FrameClock.now(),
		text = "+ " .. FxLayer.format_gold(gold),
	})
end

--- Drop a list's entries from n + 1 on (the spent ones were left behind as the live ones moved up).
local function truncate(list: { any }, n: number)
	for i = #list, n + 1, -1 do
		list[i] = nil
	end
end

local function bonus_step(self: any, cam: any, now: number)
	local st = self._state
	local k = tonumber(st and st.map and st.map.k_lin) or Rules.K_LIN
	local zoom = cam.scale / k -- px per full-size tile
	local n = 0
	local list = self._bonus
	local keep = 0
	for i = 1, #list do
		local b = list[i]
		local el = now - b.t0
		if el >= FxLayer.BONUS_S then
			continue
		end
		keep += 1
		list[keep] = b
		if zoom < FxLayer.BONUS_CULL_ZOOM then
			continue
		end
		local fs = math.clamp(FxLayer.BONUS_SIZE * zoom, FxLayer.BONUS_MIN_PX, FxLayer.BONUS_MAX_PX)
		-- (offset and rise are in tiles; under the minimum size they keep pace with the text)
		local unit = fs / FxLayer.BONUS_SIZE
		local x, y = cam:map_to_screen(b.u, b.v)
		y += (FxLayer.BONUS_Y_OFFSET - FxLayer.BONUS_RISE * el) * unit
		if not cam:on_screen(x, y, fs * 4) then
			continue
		end
		n += 1
		local g = self._bonus_gui[n]
		if g == nil then
			local label = Instance.new("TextLabel")
			label.Name = "Income"
			label.BackgroundTransparency = 1
			label.AnchorPoint = Vector2.new(0.5, 0.5)
			label.AutomaticSize = Enum.AutomaticSize.XY
			label.Size = UDim2.fromOffset(0, 0)
			label.FontFace = FxLayer.GOLD_FONT
			label.TextColor3 = Color3.new(1, 1, 1)
			label.ZIndex = FxLayer.Z + 1
			label.Parent = self.root
			local stroke = Instance.new("UIStroke")
			stroke.Color = Color3.new(0, 0, 0)
			stroke.LineJoinMode = Enum.LineJoinMode.Round
			stroke.Parent = label
			g = {
				label = label,
				stroke = stroke,
				vis = true,
				text = nil,
				size = -1,
				x = math.huge,
				y = math.huge,
				text_t = -1,
				width = -1,
				stroke_t = -1,
			}
			self._bonus_gui[n] = g
		end
		local t = el / FxLayer.BONUS_S
		local label = g.label
		if not g.vis then
			g.vis = true
			label.Visible = true
		end
		-- (the text and its size seldom change: each write of them makes Roblox measure the text again)
		if g.text ~= b.text then
			g.text = b.text
			label.Text = b.text
		end
		if g.size ~= fs then
			g.size = fs
			label.TextSize = fs
		end
		if g.x ~= x or g.y ~= y then
			g.x, g.y = x, y
			label.Position = UDim2.fromOffset(x, y)
		end
		if g.text_t ~= t then
			g.text_t = t
			label.TextTransparency = t
		end
		local width = math.max(1.5, fs * 0.12)
		if g.width ~= width then
			g.width = width
			g.stroke.Thickness = width
		end
		if g.stroke_t ~= t then
			g.stroke_t = t
			g.stroke.Transparency = t
		end
	end
	truncate(list, keep)
	for j = n + 1, #self._bonus_gui do
		local g = self._bonus_gui[j]
		if g.vis then
			g.vis = false
			g.label.Visible = false
		end
	end
end

local function pop_gui(self: any, n: number): PopGui
	local g = self._pop_gui[n]
	if g ~= nil then
		return g
	end
	local function layer(name: string, cell: any, z: number): ImageLabel
		local l = Instance.new("ImageLabel")
		l.Name = name
		l.BackgroundTransparency = 1
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.Image = MapFx.id
		l.ImageRectOffset = Vector2.new(cell.x, cell.y)
		l.ImageRectSize = Vector2.new(cell.w, cell.h)
		l.ZIndex = FxLayer.Z + z
		l.Parent = self.root
		return l
	end
	local gold = Instance.new("TextLabel")
	gold.Name = "ConquestGold"
	gold.BackgroundTransparency = 1
	gold.AnchorPoint = Vector2.new(0.5, 0)
	gold.AutomaticSize = Enum.AutomaticSize.XY
	gold.Size = UDim2.fromOffset(0, 0)
	gold.FontFace = FxLayer.GOLD_FONT
	gold.TextColor3 = Color3.fromRGB(255, 214, 96)
	gold.ZIndex = FxLayer.Z + 4
	gold.Parent = self.root
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = gold
	g = {
		crown = layer("ConquestCrown", MapFx.crown, 0),
		left = layer("ConquestSword", MapFx.sword, 1),
		right = layer("ConquestSword", MapFx.sword, 2),
		spark = layer("ConquestSpark", MapFx.spark, 3),
		gold = gold,
		stroke = stroke,
	}
	self._pop_gui[n] = g
	return g :: PopGui
end

local function pops_step(self: any, cam: any, now: number)
	local st = self._state
	local k = tonumber(st and st.map and st.map.k_lin) or Rules.K_LIN
	local n = 0
	local list = self._pops
	local keep = 0
	for i = 1, #list do
		local p = list[i]
		local el = now - p.t0
		local life = if p.big then FxLayer.CONQUEST_BIG_S else FxLayer.CONQUEST_S
		if el >= life then
			continue
		end
		keep += 1
		list[keep] = p
		local x, y = cam:map_to_screen(p.u, p.v)
		local w = math.clamp(FxLayer.SWORD_WORLD / k * cam.scale, FxLayer.SWORD_MIN_PX, FxLayer.SWORD_MAX_PX)
			* (if p.big then FxLayer.CONQUEST_BIG else 1)
		if not cam:on_screen(x, y, w * 2) then
			continue
		end
		n += 1
		local g = pop_gui(self, n)
		local t = el / life
		local fade = math.clamp((t - FxLayer.CONQUEST_FADE_OUT) / (1 - FxLayer.CONQUEST_FADE_OUT), 0, 1)
		-- they swing in faster and faster; at the clash they spring back a little and settle in the X
		local c = el / FxLayer.CLASH_S
		local out, turn, alpha = 0.0, 45.0, 1 - fade
		local after = el - FxLayer.CLASH_S
		if c < 1 then
			local far = 1 - c * c
			out, turn, alpha = far * 0.95, 45 + 60 * far, math.min(1, c * 2.5)
		else
			local shake = math.exp(-after * 11) * math.sin(after * 34)
			out, turn = shake * 0.07, 45 + shake * 13
		end
		local size = UDim2.fromOffset(w, w)
		local left, right, spark, gold = g.left, g.right, g.spark, g.gold
		left.Size, right.Size = size, size
		left.Position = UDim2.fromOffset(x - out * w, y)
		right.Position = UDim2.fromOffset(x + out * w, y)
		left.Rotation, right.Rotation = turn, -turn
		left.ImageTransparency, right.ImageTransparency = 1 - alpha, 1 - alpha
		left.Visible, right.Visible = true, true
		-- the laurel opens behind them at the clash, a little too far, and breathes
		local crown = g.crown
		crown.Visible = p.big and after >= 0
		if crown.Visible then
			local b = math.min(1, after / 0.34)
			local e = b - 1
			local cw = w * (1 + e * e * (2.7 * e + 1.7)) * (1.04 + 0.02 * math.sin(after * 3.2))
			crown.Size = UDim2.fromOffset(cw, cw)
			crown.Position = UDim2.fromOffset(x, y)
			crown.ImageTransparency = 1 - math.min(1, after / 0.16) * (1 - fade)
		end
		local s = after / (if p.big then 0.5 else 0.32)
		spark.Visible = s >= 0 and s < 1
		if spark.Visible then
			local sw = w * (0.45 + 0.75 * (1 - (1 - s) ^ 3))
			spark.Size = UDim2.fromOffset(sw, sw)
			spark.Position = UDim2.fromOffset(x, y)
			spark.Rotation = s * 24
			spark.ImageTransparency = s * s
		end
		-- the gold rises into place once they have met
		gold.Visible = after > 0 and p.text ~= ""
		if gold.Visible then
			local up = 1 - math.min(1, after / 0.18)
			local fs = math.clamp(w * (if p.big then 0.17 else 0.24), FxLayer.GOLD_MIN_PX, 38)
			gold.Text = p.text
			gold.TextSize = fs
			gold.Position = UDim2.fromOffset(x, y + w * (if p.big then 0.5 else 0.44) + up * fs * 0.6)
			local tt = math.max(fade, up)
			gold.TextTransparency = tt
			g.stroke.Thickness = math.max(1.5, fs * 0.1)
			g.stroke.Transparency = tt
		end
	end
	truncate(list, keep)
	for j = n + 1, #self._pop_gui do
		local g = self._pop_gui[j]
		g.crown.Visible = false
		g.left.Visible, g.right.Visible, g.spark.Visible, g.gold.Visible = false, false, false, false
	end
end

FxLayer.SHOT_S = 1.1
FxLayer.SHOT_FLY = 0.22
FxLayer.SHOT_MAX = 14
--- By what the post is for: soldiers (tracers), tanks (a shell), planes (flak).
local SHOT_COL = { [0] = Color3.fromRGB(255, 226, 120), Color3.fromRGB(255, 150, 60), Color3.fromRGB(150, 226, 255) }
local SHOT_W = { [0] = 2, 4, 3 }

--- A defense post (map tile `from`) shoots at the attackers on `tile` and kills `text` of them: a shot
--- across, a small burst, and how many fell. `mine`: the post is ours.
function FxLayer.post_shot(self: any, from: number, tile: number, text: string, type_: number, mine: boolean)
	local st = self._state
	if st == nil or from < 0 or tile < 0 or #self._shots >= FxLayer.SHOT_MAX then
		return
	end
	local W = st.map.W or Defs.W
	table.insert(self._shots, {
		u0 = from % W + 0.5,
		v0 = from // W + 0.5,
		u1 = tile % W + 0.5,
		v1 = tile // W + 0.5,
		t0 = FrameClock.now(),
		text = text,
		type = type_,
		mine = mine,
	})
end

local function shots_step(self: any, cam: any, now: number)
	local list = self._shots
	local keep, n = 0, 0
	local k = tonumber(self._state and self._state.map and self._state.map.k_lin) or Rules.K_LIN
	for i = 1, #list do
		local e = list[i]
		local age = now - e.t0
		if age >= FxLayer.SHOT_S then
			continue
		end
		keep += 1
		list[keep] = e
		local x1, y1 = cam:map_to_screen(e.u1, e.v1)
		if cam.scale / k < (if e.loss then 0.3 else 0.8) or not cam:on_screen(x1, y1, 60) then
			continue
		end
		n += 1
		local g = self._shot_gui[n]
		if g == nil then
			local line = Instance.new("Frame")
			line.Name = "Shot"
			line.AnchorPoint = Vector2.new(0.5, 0.5)
			line.BorderSizePixel = 0
			line.ZIndex = FxLayer.Z + 1
			line.Parent = self.root
			local puff = Instance.new("Frame")
			puff.AnchorPoint = Vector2.new(0.5, 0.5)
			puff.BorderSizePixel = 0
			puff.ZIndex = FxLayer.Z + 1
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0.5, 0)
			c.Parent = puff
			puff.Parent = self.root
			local l = Instance.new("TextLabel")
			l.BackgroundTransparency = 1
			l.AnchorPoint = Vector2.new(0.5, 0.5)
			l.AutomaticSize = Enum.AutomaticSize.XY
			l.FontFace = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
			l.TextSize = 15
			l.ZIndex = FxLayer.Z + 2
			local s = Instance.new("UIStroke")
			s.Thickness = 1.5
			s.Parent = l
			l.Parent = self.root
			g = { line = line, puff = puff, label = l, stroke = s }
			self._shot_gui[n] = g
		end
		local col = SHOT_COL[e.type] or SHOT_COL[0]
		local x0, y0 = cam:map_to_screen(e.u0, e.v0)
		local dx, dy = x1 - x0, y1 - y0
		local len = math.sqrt(dx * dx + dy * dy)
		local f = age / FxLayer.SHOT_FLY
		g.line.Visible = f < 1 and not e.loss
		if f < 1 and not e.loss then
			-- (a streak a third of the way long, from the post to the attackers)
			local a, b = math.max(0, f - 0.33), f
			local mid = (a + b) * 0.5
			g.line.BackgroundColor3 = col
			g.line.Size = UDim2.fromOffset(math.max(6, len * (b - a)), SHOT_W[e.type] or 2)
			g.line.Position = UDim2.fromOffset(x0 + dx * mid, y0 + dy * mid)
			g.line.Rotation = math.deg(math.atan2(dy, dx))
		end
		local q = (age - FxLayer.SHOT_FLY) / 0.35
		g.puff.Visible = q >= 0 and q < 1 and not e.loss
		if q >= 0 and q < 1 then
			local d = 8 + 22 * (1 - (1 - q) ^ 2)
			g.puff.BackgroundColor3 = col
			g.puff.BackgroundTransparency = 0.25 + 0.75 * q
			g.puff.Size = UDim2.fromOffset(d, d)
			g.puff.Position = UDim2.fromOffset(x1, y1)
		end
		local w = (age - FxLayer.SHOT_FLY) / (FxLayer.SHOT_S - FxLayer.SHOT_FLY)
		g.label.Visible = w >= 0
		if w >= 0 then
			g.label.Text = e.text
			g.label.TextColor3 = if e.mine then Color3.fromRGB(134, 239, 150) else Color3.fromRGB(255, 120, 110)
			g.label.Position = UDim2.fromOffset(x1, y1 - 14 - 16 * w)
			local t = math.max(0, w - 0.6) / 0.4
			g.label.TextTransparency = t
			g.stroke.Transparency = 0.2 + 0.8 * t
		end
	end
	truncate(list, keep)
	for j = n + 1, #self._shot_gui do
		local g = self._shot_gui[j]
		g.line.Visible, g.puff.Visible, g.label.Visible = false, false, false
	end
end

--- The air strikes' bombs: those that landed go off; those let go fall where they will land, one after
--- another as the fighter passes (a dark speck getting smaller).
local function bombs_step(self: any, cam: any)
	local st = self._state
	local n = 0
	if st ~= nil then
		local rt = st.render_tick or st.tick
		local list = self._bombs
		local keep = 0
		for i = 1, #list do
			local e = list[i]
			if rt < e.tick then
				keep += 1
				list[keep] = e
				continue
			end
			add_at(self, e.u, e.v, e.r * 0.4, e.r, 0.7, Color3.fromRGB(255, 176, 84), "slow")
			add_at(self, e.u, e.v, e.r * 0.2, e.r * 0.55, 0.4, Color3.fromRGB(255, 240, 205), "slow")
			local x, y = cam:map_to_screen(e.u, e.v)
			if cam:on_screen(x, y, 200) then
				cam:add_shake(0.12)
			end
		end
		truncate(list, keep)
		local W = st.map.W or Defs.W
		local k = tonumber(st.map.k_lin) or Rules.K_LIN
		for _, nk in st.nukes do
			if nk.kind ~= Defs.N_AIRSTRIKE then
				continue
			end
			local pts = nk._run
			if pts == nil then
				pts = (st.rules or Rules).run_points(W, nk.from_tile, nk.to_tile)
				nk._run = pts
			end
			local rot = math.deg(math.atan2(pts[#pts][2] - pts[1][2], pts[#pts][1] - pts[1][1]))
			for _, p in pts do
				local q = (rt - nk.launch_tick - math.floor(p[3] * nk.flight_ticks + 0.5)) / Rules.RUN_FALL_TICKS
				if q < 0 or q >= 1 then
					continue
				end
				local x, y = cam:map_to_screen(p[1], p[2])
				if not cam:on_screen(x, y, 40) then
					continue
				end
				n += 1
				local g = self._bomb_gui[n]
				if g == nil then
					g = Instance.new("Frame")
					g.Name = "Bomb"
					g.AnchorPoint = Vector2.new(0.5, 0.5)
					g.BackgroundColor3 = Color3.fromRGB(28, 30, 32)
					g.BorderSizePixel = 0
					g.ZIndex = FxLayer.Z - 1
					local c = Instance.new("UICorner")
					c.CornerRadius = UDim.new(0.5, 0)
					c.Parent = g
					g.Parent = self.root
					self._bomb_gui[n] = g
				end
				local d = math.max(3, FxLayer.RUN_BOMB / k * cam.scale * (1 - 0.5 * q))
				g.Size = UDim2.fromOffset(d * 2, d * 0.85)
				g.Rotation = rot
				g.Position = UDim2.fromOffset(x, y)
				g.Visible = true
			end
		end
	end
	for j = n + 1, #self._bomb_gui do
		self._bomb_gui[j].Visible = false
	end
end

function FxLayer.tick(self: any, _dt: number)
	local cam = self.view.rig
	local now = FrameClock.now()
	bombs_step(self, cam)
	local n = 0
	local list = self._fx
	local keep = 0
	for i = 1, #list do
		local fx = list[i]
		local t = (now - fx.t0) / fx.dur
		if t >= 1 then
			continue
		end
		keep += 1
		list[keep] = fx
		local x, y = cam:map_to_screen(fx.u, fx.v)
		local e = 1 - (1 - t) ^ 3
		local r = (fx.r0 + (fx.r1 - fx.r0) * e) * cam.scale
		if not cam:on_screen(x, y, r) then
			continue
		end
		n += 1
		local g = self._frames[n]
		if g == nil then
			local f = Instance.new("Frame")
			f.Name = "Fx"
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.BorderSizePixel = 0
			f.ZIndex = FxLayer.Z
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0.5, 0)
			c.Parent = f
			-- (kept with the frame: it was looked up among the frame's children every frame)
			local s = Instance.new("UIStroke")
			s.Parent = f
			f.Parent = self.root
			g = {
				frame = f,
				stroke = s,
				vis = true,
				x = math.huge,
				y = math.huge,
				d = -1,
				col = nil,
				fill_t = -1,
				stroke_col = nil,
				width = -1,
				stroke_t = -1,
			}
			self._frames[n] = g
		end
		local f, s = g.frame, g.stroke
		if not g.vis then
			g.vis = true
			f.Visible = true
		end
		if g.x ~= x or g.y ~= y then
			g.x, g.y = x, y
			f.Position = UDim2.fromOffset(x, y)
		end
		if g.d ~= r * 2 then
			g.d = r * 2
			f.Size = UDim2.fromOffset(r * 2, r * 2)
		end
		if g.col ~= fx.col then
			g.col = fx.col
			f.BackgroundColor3 = fx.col
		end
		-- the flash fills the disc early on; the ring stays ("slow": a small blast, full until it fades)
		local fill_t = if fx.flash == "slow" then math.clamp(0.08 + t * 0.92, 0, 1) elseif fx.flash then math.clamp(0.25 + t * 3, 0, 1) else 0.8 + 0.2 * t
		if g.fill_t ~= fill_t then
			g.fill_t = fill_t
			f.BackgroundTransparency = fill_t
		end
		if g.stroke_col ~= fx.col then
			g.stroke_col = fx.col
			s.Color = fx.col
		end
		local width = math.max(1.5, r * 0.04)
		if g.width ~= width then
			g.width = width
			s.Thickness = width
		end
		if g.stroke_t ~= t then
			g.stroke_t = t
			s.Transparency = t
		end
	end
	truncate(list, keep)
	for j = n + 1, #self._frames do
		local g = self._frames[j]
		if g.vis then
			g.vis = false
			g.frame.Visible = false
		end
	end
	shots_step(self, cam, now)
	pops_step(self, cam, now)
	bonus_step(self, cam, now)
end

return FxLayer
