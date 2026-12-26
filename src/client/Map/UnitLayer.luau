--!native
-- Units on the 2D map:
--   * sprites from the unit atlas (13 x 13 px, drawn 13 full-size tiles wide, so they
--     scale with the map), recoloured: light pixels in the owner's territory
--     colour, dark pixels in its border colour (two tinted mask layers, Pixelated);
--   * ships / trains follow their path tile to tile (the sim's timing: start_tick +
--     ticks_per_tile); warships interpolate prev_tile -> current over a second;
--   * a train is drawn as the engine, TRAIN_CARRIAGES carriages and a
--     tail engine, TRAIN_SPACING full-size tiles apart along the rails behind it (the sim moves one
--     unit; the cars are cosmetic);
--   * nukes fly a cubic Bezier (Rules.nuke_arc: control points a quarter / three quarters
--     along, raised by max(dist / 3, 50 full-size tiles) toward the top, clamped to the map; the
--     Sim flies the same arc), leave a trail in the owner's colour (alpha 0.588) and mark their
--     target with a pulsing blast ring;
--   * shells and SAM missiles are small sprites flying straight to their target;
--   * transport ships leave a wake: the way sailed so far,
--     one full-size tile wide in the owner's territory colour at alpha 0.588, gone with the ship.
--     The ship and its wake follow the route with its corners rounded (Map/WakeRoute: the Sim's
--     paths are straight legs meeting at sharp corners, and the wake was a few straight bars until
--     2026-10-07, when it was made to curve smoothly), drawn as short straight bars.
--
-- What it costs (2026-10-08; players on Windows had stutter bad enough to quit, ten minutes into a
-- match). Twenty minutes into a World match there are 700 units, and with the
-- whole map in view this layer was the frame's biggest cost: 2.9 of the map's 3.5 ms of script a frame,
-- about 3,000 GUI objects and some 9,000 Position writes a second for Roblox to lay out again
-- (docs/performance.md has the trace). So:
--   * a train's cars are drawn only where they can be told apart (CARS_MIN_ZOOM, where the rails fade
--     in too): 2 full-size tiles apart, seven 13-tile sprites are one blob on a map zoomed out, yet
--     they were six of every seven sprites that moved;
--   * a sprite is one image (Sprites.units_one: both of the sprite's colours in one tint) once that atlas
--     has loaded, and until then two, the second inside the first; it was two inside a frame;
--   * while the camera stands still and many sprites are on screen, the whole layer is redrawn 20 to
--     30 times a second, not every frame (THROTTLE_*): at that zoom a ship moves a fraction of a
--     pixel a frame, and a frame in which nothing here changes costs Roblox nothing (MapView's
--     header);
--   * the pools keep a few spares and destroy the rest (POOL_SPARE): every object in this ScreenGui
--     is gone over on each frame something moved, shown or not, and the pools had grown to 7,700.
local RS = game:GetService("ReplicatedStorage")
local Airfront = RS:WaitForChild("Airfront")
local Defs = require(Airfront:WaitForChild("Core"):WaitForChild("Defs")) :: any
local Rules = require(Airfront:WaitForChild("Core"):WaitForChild("Rules")) :: any
local Sprites = require(Airfront:WaitForChild("Assets"):WaitForChild("MapSprites")) :: any
local WakeRoute = require(script.Parent:WaitForChild("WakeRoute")) :: any
local TrailBudget = require(script.Parent:WaitForChild("TrailBudget")) :: any
local FrameClock = require(script.Parent:WaitForChild("FrameClock")) :: any
local LowPower = require(script.Parent:WaitForChild("LowPower")) :: any
local SkinTroops = require(script.Parent:WaitForChild("SkinTroops")) :: any

--- The one-image sprites (Sprites.units_one) are used once the atlas is known to have loaded: an image
--- still in moderation would leave every unit invisible.
local ONE: any = Sprites.units_one
local one_ready = false
if ONE ~= nil then
	(require(script.Parent:WaitForChild("AtlasReady")) :: any).watch(ONE.id, function()
		one_ready = true
	end)
end

local UnitLayer = {}
UnitLayer.__index = UnitLayer

UnitLayer.UNIT_SIZE = 13 -- full-size tiles
UnitLayer.MIN_PX = 5
UnitLayer.TRAIL_ALPHA = 0.588
UnitLayer.TRAIL_STEP = 2.0 -- full-size tiles between a trail's points
UnitLayer.TRAIL_WIDTH = 0.9 -- a nuke trail's width, map tiles
--- ship wakes: the least a wake is wide on screen (the route's shape: Map/WakeRoute)
UnitLayer.TRAIL_MIN_PX = 1.5
--- Trains: 5 cars, 2 tiles between cars, the nearest car 2 tiles
--- behind the engine and the tail engine last.
UnitLayer.TRAIN_CARRIAGES = 5
UnitLayer.TRAIN_SPACING = 2.0
--- A train's cars are drawn from this zoom on (device px per full-size tile, with
--- RoadLayer's device ratio, where the rails start to fade in): below it the engine stands for the train.
UnitLayer.CARS_MIN_ZOOM = 3.0
UnitLayer.DEVICE_RATIO = 2.0
--- With the camera still and this many unit sprites on screen, the layer is redrawn no sooner than
--- THROTTLE_S after the last time (every second frame at 60 a second); from THROTTLE_3 on,
--- THROTTLE_3_S (every third). While a munition flies or a unit is selected, THROTTLE_S at most.
UnitLayer.THROTTLE_FROM = 160
UnitLayer.THROTTLE_3 = 480
UnitLayer.THROTTLE_S = 0.030
UnitLayer.THROTTLE_3_S = 0.045
--- Sprites, wake bars and trail dots kept hidden for reuse; the rest are destroyed.
UnitLayer.POOL_SPARE = 48
UnitLayer.Z = 14

-- unit atlas columns
local COL_TRANSPORT, COL_TRADE, COL_WARSHIP = 0, 1, 2
local COL_ATOM, COL_HYDROGEN, COL_MIRV, COL_SAM, COL_SHELL, COL_WARHEAD, COL_TRAIN = 3, 4, 5, 6, 7, 8, 9
local COL_CARRIAGE = 10
local COL_RADIO = 12
local WHITE = Color3.new(1, 1, 1)
local UNIT_COL = {
	[Defs.U_TRANSPORT] = COL_TRANSPORT,
	[Defs.U_TRADE] = COL_TRADE,
	[Defs.U_WARSHIP] = COL_WARSHIP,
	[Defs.U_TRUCK] = COL_TRAIN,
}
local NUKE_COL = {
	[Defs.N_ATOM] = COL_ATOM,
	[Defs.N_HYDROGEN] = COL_HYDROGEN,
	[Defs.N_MIRV] = COL_MIRV,
	[Defs.N_WARHEAD] = COL_WARHEAD,
	-- the Arsenal's munitions (Data/Arsenal): the radioactive bomb its own; a scattershot wears the MIRV's,
	-- a railgun slug the shell's (an air strike is a fighter: _strike_jet)
	[Defs.N_MEGA] = COL_RADIO,
	[Defs.N_SCATTER] = COL_MIRV,
	[Defs.N_SHELL] = COL_SHELL,
	[Defs.N_SLUG] = COL_SHELL,
}
--- Munitions drawn without a trail and a target ring (a battery's shells: there are many).
local NUKE_PLAIN = { [Defs.N_SHELL] = true }
--- Munitions drawn bigger than the others.
local NUKE_SCALE = { [Defs.N_MEGA] = 1.25, [Defs.N_SHELL] = 0.75, [Defs.N_SLUG] = 1.2 }

type Sprite = {
	frame: ImageLabel,
	fill: ImageLabel,
	--- nil: a one-image sprite
	rim: ImageLabel?,
	col: number,
	--- drawn from the ships' sheet
	ship: boolean?,
	--- its owner's land: the look (SkinTroops) and the sheet it is drawn from
	look: any,
	sheet: string?,
	owner: number,
	px: number,
	x: number,
	y: number,
	rot: number,
}

-- Sprite keys are numbers (a string per sprite per frame churned the GC in late games): id * 16 +
-- the kind of sprite (a unit 0, its train cars 1..6, a nuke 8, a shell 9, a SAM missile 10).
local KEY_NUKE, KEY_SHELL, KEY_SAM = 8, 9, 10

--- Ships and cargo planes: a sheet of their own (Sprites.ships), seen from above with the bow to the
--- right, turned to where they are heading. A column of it is given to _sprite as SHIP + column.
local SHIP = 100
local SHIP_COL = {
	[Defs.U_TRANSPORT] = SHIP,
	[Defs.U_TRADE] = SHIP + 1,
	[Defs.U_WARSHIP] = SHIP + 2,
	[Defs.U_CARGO] = SHIP + 3,
	[Defs.U_FIGHTER] = SHIP + 4,
	--- (troops by air: the cargo plane, bigger, with a trail)
	[Defs.U_AIRLIFT] = SHIP + 3,
}
--- The column of a unit in the third row of a land's own sheet (Assets/SkinSprites).
local SKIN_COL: { [number]: number } = {
	[SHIP] = 0,
	[SHIP + 1] = 1,
	[SHIP + 2] = 2,
	[SHIP + 3] = 3,
	[SHIP + 4] = 4,
	[COL_TRAIN] = 5,
	[COL_CARRIAGE] = 6,
}
--- Their size (x the other sprites') and the least they measure on screen (px).
--- (small: a match well under way has hundreds of things on the map; a transport also has its wake)
local SHIP_SCALE = { [Defs.U_TRANSPORT] = 1.05, [Defs.U_TRADE] = 1.05, [Defs.U_WARSHIP] = 2.0, [Defs.U_CARGO] = 1.3, [Defs.U_FIGHTER] = 1.9, [Defs.U_AIRLIFT] = 2.3 }
local SHIP_MIN_PX = { [Defs.U_TRANSPORT] = 9, [Defs.U_TRADE] = 8, [Defs.U_WARSHIP] = 16, [Defs.U_CARGO] = 10, [Defs.U_FIGHTER] = 16, [Defs.U_AIRLIFT] = 19 }
--- How fast they turn (share of the way per second, exponential) and the steps written (degrees).
local TURN_RATE = 3.0
--- A fighter's trail in the air: points kept, seconds between them and seconds one lasts.
local CONTRAIL_N = 16
local CONTRAIL_S = 0.08
local CONTRAIL_LIFE = 1.5
local NO_HP = {}
--- Planes as they are seen (_fly): ticks ahead of the Sim's spot they aim for, the most they come round in a
--- tick (radians), how far off they are put back at once, their size on the ground and where they start to
--- come down (full-size tiles).
local PLANE_LEAD = 5.0
local PLANE_TURN = 0.24
local PLANE_LOST = 90.0
local PLANE_GROUND = 0.5
local PLANE_DOWN = 34.0
--- An air strike's fighter: its size (x a fighter's on patrol), how far it flies on past its bombs, how it
--- comes round and how fast it goes home (full-size tiles, radians a tile, tiles a second), and how long it
--- may take at most.
local JET_SCALE = 1.1
local JET_ON = 14.0
local JET_TURN = 0.075
local JET_SPEED = 52.0
local JET_MAX_S = 14.0
local CONTRAIL = Color3.fromRGB(236, 242, 248)
local SMOKE = Color3.fromRGB(46, 42, 44)
local TRACER = Color3.fromRGB(255, 232, 130)
local FLAME = Color3.fromRGB(255, 142, 40)
local MISSILE = Color3.fromRGB(250, 250, 250)
local SHADOW = Color3.fromRGB(8, 10, 14)
local TURN_STEP = 1
--- A ship points along its route from this far behind it to this far ahead (full-size tiles): its
--- course does not follow every small bend.
local COURSE_REACH = 6.0
--- A ship on a new course is eased onto it from where it was seen up to this far (full-size tiles), and a
--- captured merchant is known by the one that vanished there up to LOST_S ago.
local SHIFT_MAX = 14.0
local LOST_S = 0.6
--- Routes (Map/WakeRoute) built in one redraw, transports aside: many merchants may sail at once.
local ROUTES_A_FRAME = 10

local function border_of(c: Color3): Color3
	local h, s, v = c:ToHSV()
	-- HSL lightness - 0.125 approximated in HSV (value drop keeps hue / saturation)
	return Color3.fromHSV(h, s, math.max(0, v - 0.16))
end

function UnitLayer.new(parent: Instance, view: any)
	local self = setmetatable({}, UnitLayer) :: any
	local root = Instance.new("Frame")
	root.Name = "Units"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = UnitLayer.Z
	root.Parent = parent
	self.root = root
	self.view = view
	self._state = nil :: any
	self._sprites = {} :: { [number]: Sprite }
	self._seen = {} :: { [number]: boolean }
	self._pool = {} :: { Sprite }
	self._dots = {} :: { Frame }
	self._dots_used = 0
	--- wake bars: the Frame and what it was last given (a still camera writes nothing)
	self._bars = {} :: { { [string]: any } }
	self._bars_used = 0
	--- uid -> the ship's path (to notice a new one), its smooth route (WakeRoute) and where the
	--- ship is on it this frame (map tiles)
	self._wakes = {} :: { [number]: { path: { number }, route: any, x: number, y: number, kind: number, fresh: boolean } }
	self._rings = {} :: { [number]: Frame }
	self._selected = -1
	self._sel_ring = self:_ring(root, "Selected", UnitLayer.Z + 3)
	--- uid -> screen pos this frame, of the units a press can pick (warships, transports)
	self._screen = {} :: { [number]: Vector2 }
	--- uid -> where a ship points (degrees, clockwise from the right)
	self._heading = {} :: { [number]: number }
	--- uid -> the last points a fighter was drawn at (_contrail)
	self._trails = {} :: { [number]: { { number } } }
	--- uid -> how a plane is flying as it is seen (_fly); `_rt`: the render tick of the last redraw
	self._planes = {} :: { [number]: any }
	self._rt = 0.0
	self._gone = {} :: { any }
	--- air strikes' fighters on their way home (fly_home)
	self._homing = {} :: { any }
	--- uid -> how far off its course a ship is drawn (map tiles, and the course that is for), and where it
	--- was last drawn (_shifted); merchants gone a moment ago (_adopt)
	self._shift = {} :: { [number]: { any } }
	self._shown = {} :: { [number]: { number } }
	self._lost = {} :: { { x: number, y: number, h: number, at: number } }
	--- the throttle: the camera's version and the sprite size last frame, the unit sprites drawn then,
	--- and when
	self._cam_seen = -1
	self._px_seen = -1
	self._drawn = 0
	self._drawn_at = 0.0
	return self
end

function UnitLayer.bind(self: any, state: any)
	self:unbind()
	self._state = state
end

function UnitLayer.unbind(self: any)
	self._state = nil
	table.clear(self._homing)
	table.clear(self._trails)
	for key, s in self._sprites do
		self:_release(s)
		self._sprites[key] = nil
	end
	for uid, r in self._rings do
		r:Destroy()
		self._rings[uid] = nil
	end
	for _, d in self._dots do
		d.Visible = false
	end
	for _, b in self._bars do
		b.shown = false
		b.f.Visible = false
	end
	table.clear(self._wakes)
	table.clear(self._heading)
	table.clear(self._shift)
	table.clear(self._shown)
	table.clear(self._lost)
	self._sel_ring.Visible = false
	table.clear(self._screen)
end

function UnitLayer.destroy(self: any)
	self:unbind()
	self.root:Destroy()
end

function UnitLayer.set_selected(self: any, uid: number)
	self._selected = uid
end

-- ---------------------------------------------------------------------------------------------
-- Pools
-- ---------------------------------------------------------------------------------------------

function UnitLayer._ring(_self: any, parent: Instance, name: string, z: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundTransparency = 1
	f.ZIndex = z
	f.Visible = false
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	local s = Instance.new("UIStroke")
	s.Thickness = 2
	s.Color = Color3.new(1, 1, 1)
	s.Parent = f
	f.Parent = parent
	return f
end

local function mask(parent: Instance, name: string, row: number, z: number): ImageLabel
	local l = Instance.new("ImageLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Image = Sprites.units.id
	l.ImageRectSize = Vector2.new(Sprites.units.cell, Sprites.units.cell)
	l.ImageRectOffset = Vector2.new(0, row * Sprites.units.cell)
	l.Size = UDim2.fromScale(1, 1)
	l.ZIndex = z
	l.Parent = parent
	return l
end

function UnitLayer._acquire(self: any): Sprite
	local s = table.remove(self._pool)
	if s then
		s.frame.Visible = true
		return s
	end
	-- (one object a sprite; two, the rim inside the fill, while the one-image atlas isn't here)
	local fill = mask(nil :: any, "Unit", 0, UnitLayer.Z)
	fill.AnchorPoint = Vector2.new(0.5, 0.5)
	local rim: ImageLabel? = nil
	if one_ready then
		fill.Image = ONE.id
	else
		rim = mask(fill, "Rim", 1, UnitLayer.Z + 1)
	end
	fill.Parent = self.root
	return { frame = fill, fill = fill, rim = rim, col = -1, owner = -1, px = -1, x = -1e9, y = -1e9, rot = 0 }
end

function UnitLayer._release(self: any, s: Sprite)
	if #self._pool >= UnitLayer.POOL_SPARE then
		s.frame:Destroy()
		return
	end
	s.frame.Visible = false
	s.col = -1
	s.owner = -1
	s.x, s.y = -1e9, -1e9
	table.insert(self._pool, s)
end

function UnitLayer._sprite(
	self: any,
	key: number,
	col: number,
	owner: number,
	x: number,
	y: number,
	px: number,
	seen: { [number]: boolean },
	heading: number?,
	bank: number?
)
	seen[key] = true
	local s = self._sprites[key]
	if s == nil then
		s = self:_acquire()
		self._sprites[key] = s
	end
	local look = SkinTroops.of(self._state, owner)
	local skin_col = if look ~= nil and look.sheet ~= nil then SKIN_COL[col] else nil
	local sheet: string? = if skin_col ~= nil then look.sheet else nil
	if s.col ~= col or s.sheet ~= sheet then
		local ship = col >= SHIP
		if ship or s.rot ~= 0 or s.ship or s.sheet ~= sheet then
			-- (a pooled sprite changes sheet)
			local c = if ship or sheet ~= nil then Sprites.ships.cell else Sprites.units.cell
			s.fill.Image = if sheet ~= nil then sheet elseif ship then Sprites.ships.id elseif s.rim == nil then ONE.id else Sprites.units.id
			s.fill.ImageRectSize = Vector2.new(c, c)
			s.ship = ship
			if s.rim ~= nil then
				s.rim.Visible = not ship and sheet == nil
			end
			s.rot = 0
			s.frame.Rotation = 0
		end
		s.col = col
		if s.sheet ~= sheet then
			s.sheet = sheet
			s.owner = -1
		end
		local cell = if ship then Sprites.ships.cell else Sprites.units.cell
		if ship then
			col -= SHIP
		end
		s.fill.ImageRectOffset = if skin_col ~= nil then Vector2.new(skin_col, 2) * Sprites.ships.cell else Vector2.new(col * cell, 0)
		if s.rim ~= nil then
			s.rim.ImageRectOffset = Vector2.new(col * cell, cell)
		end
	end
	if s.owner ~= owner or s.look ~= look then
		s.owner = owner
		s.look = look
		local c = if sheet ~= nil then WHITE elseif look ~= nil then look.color else self._state:owner_color(owner)
		s.fill.ImageColor3 = c
		if s.rim ~= nil then
			s.rim.ImageColor3 = border_of(c)
		end
	end
	if s.px ~= px or s.bank ~= bank then
		s.px, s.bank = px, bank
		s.frame.Size = UDim2.fromOffset(px, px * (bank or 1))
	end
	if bank ~= nil then
		-- (a plane in the air: every fraction of a pixel and of a degree, or it jerks)
		local size = self._root_size
		s.x, s.y, s.root = x, y, size
		s.frame.Position = UDim2.fromScale(x / size.X, y / size.Y)
		s.rot = heading
		s.frame.Rotation = heading
		return
	end
	if heading ~= nil then
		-- (a ship on a slant, moved by whole pixels, wobbles across its course: placed by halves of
		-- a pixel, which only a scale can say; and it turns only when it is a whole step off, never
		-- back and forth between two)
		local rx, ry = math.round(x * 2) / 2, math.round(y * 2) / 2
		local size = self._root_size
		if rx ~= s.x or ry ~= s.y or size ~= s.root then
			s.x, s.y, s.root = rx, ry, size
			s.frame.Position = UDim2.fromScale(rx / size.X, ry / size.Y)
		end
		if math.abs((heading - s.rot + 180) % 360 - 180) >= TURN_STEP then
			s.rot = heading
			s.frame.Rotation = heading
		end
		return
	end
	-- (a GUI property write per sprite per frame adds up: only when it moved a pixel)
	local rx, ry = math.round(x), math.round(y)
	if rx ~= s.x or ry ~= s.y or s.root ~= nil then
		s.x, s.y, s.root = rx, ry, nil
		s.frame.Position = UDim2.fromOffset(rx, ry)
	end
end

--- Where ship `uid` is drawn, for a course that puts it at (x, y). A new course (`path`) starts at the
--- Sim's tile, not where the ship was seen: what is between the two is kept and fades, so it never jumps
--- (`f`: the share that goes in this redraw; `far`: tiles past which it is not worth hiding).
---   * Until 2026-12-23 the drawn ship trailed the Sim's by a share of the gap and was put back on it at 8
---     tiles: a warship hunting a merchant went faster than that caught up, so it jumped again and again.
function UnitLayer._shifted(self: any, uid: number, path: any, x: number, y: number, far: number, f: number): (number, number)
	local s = self._shift[uid]
	local shown = self._shown[uid]
	if s == nil then
		s = { 0, 0, path }
		self._shift[uid] = s
	elseif s[3] ~= path then
		s[3] = path
		if shown ~= nil then
			s[1], s[2] = shown[1] - x, shown[2] - y
			if math.abs(s[1]) + math.abs(s[2]) > far then
				s[1], s[2] = 0, 0
			end
		end
	end
	s[1] -= s[1] * f
	s[2] -= s[2] * f
	x += s[1]
	y += s[2]
	if shown == nil then
		self._shown[uid] = { x, y }
	else
		shown[1], shown[2] = x, y
	end
	return x, y
end

--- A merchant just seen at (x, y): when one vanished beside it a moment ago it is the same ship, taken by
--- a warship (the Sim removes it and adds the captor's). It goes on from where it was seen, turning.
function UnitLayer._adopt(self: any, uid: number, x: number, y: number, far: number)
	local best, bd = 0, far
	for i, l in self._lost do
		local d = math.abs(l.x - x) + math.abs(l.y - y)
		if d < bd then
			best, bd = i, d
		end
	end
	if best > 0 then
		local l = table.remove(self._lost, best)
		self._heading[uid] = l.h
		self._shift[uid] = { l.x - x, l.y - y, nil }
		self._shown[uid] = { l.x, l.y }
	end
end

--- Ship `uid` turns towards (dx, dy) (no movement: it keeps its course); `f`: the share of the turn made
--- in this redraw. Returns its heading.
function UnitLayer._turn(self: any, uid: number, dx: number, dy: number, f: number): number
	local h = self._heading[uid]
	if dx == 0 and dy == 0 then
		return h or 0
	end
	local want = math.deg(math.atan2(dy, dx))
	if h == nil then
		h = want
	else
		h += ((want - h + 180) % 360 - 180) * f
	end
	self._heading[uid] = h
	return h
end

--- The shadow of a bomb in the air, on the ground under it: where it really is (Rules.nuke_ground_at), and what
--- a SAM's circle is about. The bomb is drawn further up the map the higher it flies.
function UnitLayer._shadow(self: any, x: number, y: number, px: number)
	self._dots_used += 1
	local d = self._dots[self._dots_used]
	if d == nil then
		d = Instance.new("Frame")
		d.Name = "Shadow"
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.BorderSizePixel = 0
		d.BackgroundColor3 = SHADOW
		d.BackgroundTransparency = 0.45
		d.ZIndex = UnitLayer.Z - 1
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = d
		-- (a pale rim, or it is lost on the open sea)
		local rim = Instance.new("UIStroke")
		rim.Color = WHITE
		rim.Transparency = 0.35
		rim.Thickness = 1
		rim.Parent = d
		d.Parent = self.root
		self._dots[self._dots_used] = d
	end
	d.Visible = true
	d.Size = UDim2.fromOffset(px, math.max(2, math.round(px * 0.62)))
	d.Position = UDim2.fromOffset(math.round(x), math.round(y))
end

--- A straight wake bar between two screen points, `w` px thick.
function UnitLayer._bar(self: any, x0: number, y0: number, x1: number, y1: number, w: number, col: Color3, alpha: number?)
	self._bars_used += 1
	local b = self._bars[self._bars_used]
	if b == nil then
		local f = Instance.new("Frame")
		f.Name = "Wake"
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BorderSizePixel = 0
		f.BackgroundTransparency = 1 - UnitLayer.TRAIL_ALPHA
		f.ZIndex = UnitLayer.Z - 1
		f.Parent = self.root
		b = { f = f, shown = true }
		self._bars[self._bars_used] = b
	end
	local f: Frame = b.f
	if not b.shown then
		b.shown = true
		f.Visible = true
	end
	if b.col ~= col then
		b.col = col
		f.BackgroundColor3 = col
	end
	if b.a ~= alpha then
		b.a = alpha
		f.BackgroundTransparency = 1 - (alpha or UnitLayer.TRAIL_ALPHA)
	end
	if b.x0 ~= x0 or b.y0 ~= y0 or b.x1 ~= x1 or b.y1 ~= y1 or b.w ~= w then
		b.x0, b.y0, b.x1, b.y1, b.w = x0, y0, x1, y1, w
		local dx, dy = x1 - x0, y1 - y0
		local len = math.sqrt(dx * dx + dy * dy)
		f.Position = UDim2.fromOffset((x0 + x1) * 0.5, (y0 + y1) * 0.5)
		f.Size = UDim2.fromOffset(math.max(len, w), w)
		f.Rotation = if len > 0 then math.deg(math.atan2(dy, dx)) else 0
	end
end

--- Where plane `uid` is seen (map tiles), its heading (degrees), its bank (its wings' width, 1 level) and its
--- size (small on the ground). The Sim flies it in straight stretches; here it is flown after them: it always
--- goes where its nose points, comes round little by little, leans into the turn, and climbs and comes down.
--- `dt`: ticks since the last redraw; `K`: Rules.K_LIN of the map.
function UnitLayer._fly(self: any, uid: number, u: any, rt: number, dt: number, K: number): (number, number, number, number, number)
	local st = self._state
	local sx, sy = UnitLayer.unit_uv(st, u, rt)
	local dx, dy = UnitLayer.unit_course(st, u, rt, nil)
	local len = math.sqrt(dx * dx + dy * dy)
	local left = 0.0
	local speed = 0.0
	if len > 0 then
		dx, dy = dx / len, dy / len
		-- (tiles a tick, and tiles to go)
		speed = len * 100 / math.max(u.ticks_per_tile_x100, 1)
		left = len * (1 - math.clamp(UnitLayer.path_done(u, rt) / (#u.path - 1), 0, 1))
		if left <= 0 then
			speed = 0.0
		end
	end
	local p = self._planes[uid]
	if p == nil or math.abs(p.x - sx) + math.abs(p.y - sy) > PLANE_LOST / K or dt > 40 then
		local h = if len > 0 then math.atan2(dy, dx) else 0.0
		local lift = if p ~= nil then p.lift else PLANE_GROUND
		p = { x = sx, y = sy, h = h, w = 0.0, v = speed, lift = lift }
		self._planes[uid] = p
	end
	-- (it chases a point ahead of where the Sim has it, so it flies about where that is)
	local lead = math.max(speed * PLANE_LEAD, 3 / K)
	local ax, ay = sx + dx * lead, sy + dy * lead
	local n = math.clamp(math.ceil(dt), 1, 40)
	local h = dt / n
	for _ = 1, if dt > 0 then n else 0 do
		local ex, ey = ax - p.x, ay - p.y
		local d = math.sqrt(ex * ex + ey * ey)
		local want = speed * math.clamp(d / lead, 0.55, 1.9)
		if speed <= 0 then
			want = math.min(d * 0.12, 3 / K)
		end
		p.v += (want - p.v) * (1 - math.exp(-h * 0.35))
		local turn = 0.0
		if d > 0.6 / K then
			local off = (math.atan2(ey, ex) - p.h + math.pi) % (2 * math.pi) - math.pi
			turn = math.clamp(off * 0.34, -PLANE_TURN, PLANE_TURN)
		end
		p.w += (turn - p.w) * (1 - math.exp(-h * 0.55))
		p.h += p.w * h
		p.x += math.cos(p.h) * p.v * h
		p.y += math.sin(p.h) * p.v * h
	end
	local lift = 1.0
	if u.kind == Defs.U_FIGHTER then
		if u.state == 2 then
			lift = PLANE_GROUND
		end
	elseif left * K < PLANE_DOWN then
		lift = PLANE_GROUND + (1 - PLANE_GROUND) * left * K / PLANE_DOWN
	end
	p.lift += (lift - p.lift) * (1 - math.exp(-dt * 0.16))
	local bank = 1 - 0.42 * math.min(1, math.abs(p.w) / PLANE_TURN)
	return p.x, p.y, math.deg(p.h), bank, p.lift
end

--- Where unit `uid` is seen (map tiles), when it is on the screen.
function UnitLayer.seen_uv(self: any, uid: number): (number?, number?)
	local p = self._shown[uid]
	if p == nil then
		return nil, nil
	end
	return p[1], p[2]
end

--- The trail of fighter `uid`, drawn at map position (x, y): white, and thick black smoke when it is badly hit.
function UnitLayer._contrail(self: any, uid: number, u: any, x: number, y: number, clock: number, px: number)
	local cam = self.view.rig
	local tr = self._trails[uid]
	if tr == nil then
		tr = {}
		self._trails[uid] = tr
	end
	local last = tr[#tr]
	if last == nil or clock - last[3] >= CONTRAIL_S then
		if last == nil or math.abs(last[1] - x) + math.abs(last[2] - y) > 0.01 then
			table.insert(tr, { x, y, clock })
		end
		while #tr > CONTRAIL_N or (tr[1] ~= nil and clock - tr[1][3] > CONTRAIL_LIFE) do
			table.remove(tr, 1)
		end
	end
	local hurt = (u.max_hp or 0) > 0 and (u.hp or 0) < u.max_hp * 0.5
	local w = math.max(1.5, px * (if hurt then 0.42 else 0.2))
	local x1, y1 = cam:map_to_screen(x, y)
	for i = #tr, 1, -1 do
		local p = tr[i]
		local x0, y0 = cam:map_to_screen(p[1], p[2])
		local a = 1 - (clock - p[3]) / CONTRAIL_LIFE
		if a > 0.05 then
			self:_bar(x0, y0, x1, y1, w * (if hurt then 1.7 - 0.7 * a else 1), if hurt then SMOKE else CONTRAIL, a * (if hurt then 0.7 else 0.42))
		end
		x1, y1 = x0, y0
	end
end

--- Frame `f` (a round one) as the strip the bombs of an air strike cover: `pts` Rules.run_points, `r` the
--- radius of each in tiles.
function UnitLayer.place_strip(cam: any, f: Frame, pts: { any }, r: number)
	local a, b = pts[1], pts[#pts]
	local x0, y0 = cam:map_to_screen(a[1], a[2])
	local x1, y1 = cam:map_to_screen(b[1], b[2])
	local d = math.max(8, r * 2 * cam.scale)
	f.Position = UDim2.fromOffset((x0 + x1) / 2, (y0 + y1) / 2)
	f.Size = UDim2.fromOffset(math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) + d, d)
	f.Rotation = math.deg(math.atan2(y1 - y0, x1 - x0))
end

--- The fighter of an air strike at map position (x, y), nose `h` (degrees): small on its runway, full size in
--- the air (`lift` 0..1), rolling into a turn (`bank`).
function UnitLayer._strike_jet(self: any, uid: number, owner: number, x: number, y: number, h: number, lift: number, bank: number, clock: number, px: number, seen: any)
	local cam = self.view.rig
	local sx, sy = cam:map_to_screen(x, y)
	local spx = math.max(SHIP_MIN_PX[Defs.U_FIGHTER], px * SHIP_SCALE[Defs.U_FIGHTER]) * JET_SCALE * (PLANE_GROUND + (1 - PLANE_GROUND) * lift)
	if lift > 0.5 then
		self:_contrail(uid, NO_HP, x, y, clock, px)
	end
	if cam:on_screen(sx, sy, spx) then
		self:_sprite(uid * 16 + KEY_NUKE, SHIP + 4, owner, sx, sy, spx, seen, h, bank)
	end
end

--- Air strike `n` let its bombs go: its fighter flies on, comes round and goes back to its strip.
function UnitLayer.fly_home(self: any, uid: number, n: any)
	local st = self._state
	if st == nil then
		return
	end
	local W = st.map.W or Defs.W
	local ax, ay = n.from_tile % W + 0.5, n.from_tile // W + 0.5
	local bx, by = n.to_tile % W + 0.5, n.to_tile // W + 0.5
	-- (from where it is by now: it flew on while its last bomb fell)
	local s = ((st.render_tick or st.tick) - n.launch_tick) / math.max(n.flight_ticks, 1)
	if s > 1 then
		bx, by = ax + (bx - ax) * s, ay + (by - ay) * s
	end
	table.insert(self._homing, {
		uid = uid,
		owner = n.owner,
		x = bx,
		y = by,
		h = math.atan2(by - ay, bx - ax),
		hx = ax,
		hy = ay,
		on = 0.0,
		side = if uid % 2 == 0 then 1 else -1,
		roll = 0.0,
		at = FrameClock.now(),
		t0 = FrameClock.now(),
	})
end

function UnitLayer._homing_step(self: any, k: number, clock: number, px: number, seen: any)
	local list = self._homing
	for i = #list, 1, -1 do
		local j = list[i]
		local d = JET_SPEED / k * math.clamp(clock - j.at, 0, 0.25)
		j.at = clock
		j.on += d
		local dx, dy = j.hx - j.x, j.hy - j.y
		local left = math.sqrt(dx * dx + dy * dy)
		if left < 3 / k + d or clock - j.t0 > JET_MAX_S then
			self._trails[j.uid] = nil
			table.remove(list, i)
			continue
		end
		local roll = 0.0
		if j.on > JET_ON / k then
			local off = (math.atan2(dy, dx) - j.h + math.pi) % (2 * math.pi) - math.pi
			-- (always round the same way until it nearly faces home)
			if math.abs(off) > 2.2 then
				off = math.abs(off) * j.side
			end
			local most = JET_TURN * k * d
			local by = math.clamp(off, -most, most)
			j.h += by
			roll = if most > 0 then by / most else 0
		end
		j.roll += (math.abs(roll) - j.roll) * math.min(1, d * k * 0.12)
		j.x += math.cos(j.h) * d
		j.y += math.sin(j.h) * d
		self:_strike_jet(j.uid, j.owner, j.x, j.y, math.deg(j.h), math.clamp(left * k / PLANE_DOWN, 0, 1), 1 - 0.42 * j.roll, clock, px, seen)
	end
end

--- A fighter's burst: three tracers one after another; `t` 0..1 of the way.
function UnitLayer._tracers(self: any, ax: number, ay: number, bx: number, by: number, t: number, px: number)
	local w = math.max(1.5, px * 0.16)
	for i = 0, 2 do
		local a = t * 1.5 - i * 0.24
		if a > 0 and a < 1 then
			local e = math.min(1, a + 0.13)
			self:_bar(ax + (bx - ax) * a, ay + (by - ay) * a, ax + (bx - ax) * e, ay + (by - ay) * e, w, TRACER, 0.95)
		end
	end
end

--- A fighter's missile: out to a side and round onto the target, its smoke behind it.
function UnitLayer._missile(self: any, id: number, ax: number, ay: number, bx: number, by: number, t: number, px: number)
	local side = if id % 2 == 0 then 0.28 else -0.28
	local nx, ny = -(by - ay) * side, (bx - ax) * side
	local function at(s: number): (number, number)
		local c = math.sin(math.pi * s)
		return ax + (bx - ax) * s + nx * c, ay + (by - ay) * s + ny * c
	end
	local x1, y1 = at(t)
	local hx, hy = at(math.max(0, t - 0.05))
	local w = math.max(2, px * 0.26)
	for i = 1, 6 do
		local s = t - 0.05 - i * 0.07
		if s < 0 then
			break
		end
		local x0, y0 = at(s)
		self:_bar(x0, y0, hx, hy, w * (0.8 + i * 0.12), CONTRAIL, 0.62 - i * 0.09)
		hx, hy = x0, y0
	end
	hx, hy = at(math.max(0, t - 0.05))
	self:_bar(hx, hy, (hx + x1) * 0.5, (hy + y1) * 0.5, w * 1.2, FLAME, 1)
	self:_bar((hx + x1) * 0.5, (hy + y1) * 0.5, x1, y1, w, MISSILE, 1)
end

--- A route's straight runs (Map/WakeRoute.runs).
UnitLayer.wake_runs = WakeRoute.runs

-- ---------------------------------------------------------------------------------------------
-- Poses (map tiles)
-- ---------------------------------------------------------------------------------------------

local function centre(t: number, W: number): (number, number)
	return t % W + 0.5, t // W + 0.5
end

--- Tiles of its path a unit has moved through at `rt` (fractional).
function UnitLayer.path_done(u: any, rt: number): number
	return math.max(0.0, (rt - u.start_tick) * 100.0 / math.max(u.ticks_per_tile_x100, 1))
end

--- Map position of a moving unit at `rt` (fractional ticks).
function UnitLayer.unit_uv(st: any, u: any, rt: number): (number, number)
	local path = u.path
	local n = #path
	if u.kind == Defs.U_WARSHIP and (u.prev_tile or -1) >= 0 then
		local W = st.map.W or Defs.W
		local cx, cy = centre(if n > 0 then path[1] else 0, W)
		local ax, ay = centre(u.prev_tile, W)
		local f = math.clamp((rt - (u.move_tick or 0)) / Defs.TICK_RATE, 0, 1)
		return ax + (cx - ax) * f, ay + (cy - ay) * f
	end
	if (u.kind == Defs.U_CARGO or u.kind == Defs.U_FIGHTER or u.kind == Defs.U_AIRLIFT) and n > 1 then
		-- (a plane flies straight; its path is its two ends)
		local W = st.map.W or Defs.W
		local ax, ay = centre(path[1], W)
		local bx, by = centre(path[n], W)
		local f = math.clamp(UnitLayer.path_done(u, rt) / (n - 1), 0, 1)
		return ax + (bx - ax) * f, ay + (by - ay) * f
	end
	return UnitLayer.path_uv(st, u, UnitLayer.path_done(u, rt))
end

--- Where a ship or plane is heading at `rt` (map tiles, any length; 0, 0: it stands still).
function UnitLayer.unit_course(st: any, u: any, rt: number, wake: any): (number, number)
	local W = st.map.W or Defs.W
	local path = u.path
	local n = #path
	if u.kind == Defs.U_WARSHIP then
		-- (it sails along a path, Ev.UNIT_PATH, like the rest; a lone tile, UNIT_MOVE: from the one before)
		if n == 1 and (u.prev_tile or -1) >= 0 then
			local ax, ay = centre(u.prev_tile, W)
			local bx, by = centre(path[1], W)
			return bx - ax, by - ay
		end
	end
	if n < 2 then
		return 0, 0
	end
	if u.kind == Defs.U_CARGO or u.kind == Defs.U_FIGHTER or u.kind == Defs.U_AIRLIFT then
		local ax, ay = centre(path[1], W)
		local bx, by = centre(path[n], W)
		return bx - ax, by - ay
	end
	if wake == nil then
		return 0, 0
	end
	local reach = math.max(1.5, COURSE_REACH / (tonumber(st.map.k_lin) or Rules.K_LIN))
	local done = math.min(UnitLayer.path_done(u, rt), n - 1)
	local ax, ay = WakeRoute.at(wake.route, done - reach)
	local bx, by = WakeRoute.at(wake.route, done + reach)
	return bx - ax, by - ay
end

--- Map position `done` tiles along a unit's path (clamped to its ends).
function UnitLayer.path_uv(st: any, u: any, done: number): (number, number)
	local W = st.map.W or Defs.W
	local path = u.path
	local n = #path
	if n < 2 then
		return centre(if n > 0 then path[1] else 0, W)
	end
	done = math.max(0.0, done)
	local seg = math.min(math.floor(done), n - 2)
	local f = math.clamp(done - seg, 0, 1)
	local ax, ay = centre(path[seg + 1], W)
	local bx, by = centre(path[seg + 2], W)
	return ax + (bx - ax) * f, ay + (by - ay) * f
end

--- What a redraw draws for the munitions in `nukes` (GameState.nukes): the trail dots each one keeps
--- and whether MIRV warheads get their target rings (Map/TrailBudget: hundreds fly at once).
function UnitLayer.trail_allowance(nukes: { [number]: any }): (number, boolean)
	local flying = 0
	for _, n in nukes do
		if not NUKE_PLAIN[n.kind] then
			flying += 1
		end
	end
	return TrailBudget.allowance(flying)
end

--- A nuke's position at flight fraction t: its arc (Rules.nuke_arc, a Bezier toward the top,
--- constant speed along it). SAMs intercept it over the ground under it, not here. Built once per nuke.
function UnitLayer.nuke_uv(st: any, n: any, t: number): (number, number)
	local R = st.rules or Rules
	local arc = n._arc
	if arc == nil then
		-- (a shell, an air strike and a slug fly straight: Rules.munition_arc)
		arc = R.munition_arc(st.map.W or Defs.W, st.map.H or Defs.H, n.from_tile, n.to_tile, n.kind)
		n._arc = arc
	end
	return R.nuke_arc_at(arc, t)
end

--- The map position under a nuke at flight fraction t (after nuke_uv, which works out its arc).
function UnitLayer.nuke_ground_uv(st: any, n: any, t: number): (number, number)
	if n._arc == nil then
		UnitLayer.nuke_uv(st, n, t)
	end
	return (st.rules or Rules).nuke_ground_at(n._arc, t)
end

-- ---------------------------------------------------------------------------------------------
-- Frame
-- ---------------------------------------------------------------------------------------------

function UnitLayer.tick(self: any, _dt: number)
	local st = self._state
	if st == nil then
		return
	end
	local cam = self.view.rig
	local rt = st.render_tick or st.tick or 0
	local k = tonumber(st.map and st.map.k_lin) or Rules.K_LIN
	local px = math.max(UnitLayer.MIN_PX, math.round(UnitLayer.UNIT_SIZE / k * cam.scale))
	-- a still camera over a crowded map: not every frame (see the header)
	local still = cam.version == self._cam_seen and px == self._px_seen and (cam._shake or 0) <= 0.01
	self._cam_seen, self._px_seen = cam.version, px
	local clock = FrameClock.now()
	if still and (LowPower.on or self._drawn >= UnitLayer.THROTTLE_FROM) then
		local lively = self._selected >= 0
			or next(st.nukes) ~= nil
			or next(st.shells) ~= nil
			or next(st.sam_missiles) ~= nil
			or #self._homing > 0
		local wait_s = if LowPower.on
			then 0.07
			elseif self._drawn >= UnitLayer.THROTTLE_3 and not lively
			then UnitLayer.THROTTLE_3_S
			else UnitLayer.THROTTLE_S
		if clock - self._drawn_at < wait_s then
			return
		end
	end
	local since = math.min(clock - self._drawn_at, 0.5)
	local turn = 1 - math.exp(-since * TURN_RATE)
	-- (a warship on patrol is given a new course again and again: it comes about slowly)
	local turn_slow = 1 - math.exp(-since * 2.4)
	local glide = 1 - math.exp(-since * 4)
	self._root_size = self.root.AbsoluteSize
	self._drawn_at = clock
	local seen = self._seen
	table.clear(seen)
	self._dots_used = 0
	self._bars_used = 0
	table.clear(self._screen)
	local cars_shown = cam.scale / k * UnitLayer.DEVICE_RATIO >= UnitLayer.CARS_MIN_ZOOM
	local drawn = 0
	-- transport ships' wakes (under the sprites)
	local map = st.map
	local W0 = map.W or Defs.W
	local wake_w = math.max(UnitLayer.TRAIL_MIN_PX, cam.scale / k)
	-- (a merchant that is gone, for a moment: a warship may have taken it, _adopt)
	local lost = self._lost
	local now0 = FrameClock.now()
	for i = #lost, 1, -1 do
		if now0 - lost[i].at > LOST_S then
			table.remove(lost, i)
		end
	end
	for uid, w in self._wakes do
		local u = st.units[uid]
		if u == nil or u.path ~= w.path then
			self._wakes[uid] = nil
			local h = self._heading[uid]
			if u == nil and w.kind == Defs.U_TRADE and h ~= nil then
				local s = self._shift[uid]
				table.insert(lost, { x = w.x + (if s ~= nil then s[1] else 0), y = w.y + (if s ~= nil then s[2] else 0), h = h, at = now0 })
			end
		end
	end
	local builds = ROUTES_A_FRAME
	for uid, u in st.units do
		if (u.kind ~= Defs.U_TRANSPORT and u.kind ~= Defs.U_TRADE and u.kind ~= Defs.U_WARSHIP) or #u.path < 2 then
			continue
		end
		local w = self._wakes[uid]
		if w == nil then
			if u.kind ~= Defs.U_TRANSPORT then
				if builds <= 0 then
					continue
				end
				builds -= 1
			end
			-- (a curve may not pass over land: the map's water bodies, 0 on land)
			local wb, N0 = map.water_body, map.N or 0
			local is_water = if wb ~= nil
				then function(t: number): boolean
					return t >= 0 and t < N0 and buffer.readu16(wb, t * 2) ~= 0
				end
				else nil
			w = { path = u.path, route = WakeRoute.build(u.path, W0, k, is_water), x = 0, y = 0, seg = 1, kind = u.kind, fresh = true }
			self._wakes[uid] = w
		end
		local route = w.route
		local ux, uy, seg = WakeRoute.at(route, UnitLayer.path_done(u, rt))
		w.x, w.y, w.seg = ux, uy, seg
		if u.kind ~= Defs.U_TRANSPORT then
			continue
		end
		local c = SkinTroops.color(st, u.owner)
		local xs, ys = route.xs, route.ys
		local sx0, sy0 = cam:map_to_screen(xs[1], ys[1])
		for j = 1, seg do
			local sx1, sy1
			if j < seg then
				sx1, sy1 = cam:map_to_screen(xs[j + 1], ys[j + 1])
			else
				sx1, sy1 = cam:map_to_screen(ux, uy)
			end
			local half = math.abs(sx1 - sx0) + math.abs(sy1 - sy0)
			if half > 0 and cam:on_screen((sx0 + sx1) * 0.5, (sy0 + sy1) * 0.5, half * 0.5 + wake_w) then
				self:_bar(sx0, sy0, sx1, sy1, wake_w, c)
			end
			sx0, sy0 = sx1, sy1
		end
	end
	-- ships / trains
	local U_TRUCK, U_TRANSPORT, U_WARSHIP, U_FIGHTER = Defs.U_TRUCK, Defs.U_TRANSPORT, Defs.U_WARSHIP, Defs.U_FIGHTER
	local U_AIRLIFT = Defs.U_AIRLIFT
	for uid in self._heading do
		if st.units[uid] == nil then
			self._heading[uid] = nil
			self._trails[uid] = nil
		end
	end
	-- (a cargo plane gone in the air, for a moment: a fighter may have taken it, below)
	for uid, p in self._planes do
		if st.units[uid] == nil then
			self._planes[uid] = nil
			self._shown[uid] = nil
			self._trails[uid] = nil
			if p.lift > 0.8 then
				p.at = now0
				table.insert(self._gone, p)
			end
		end
	end
	for i = #self._gone, 1, -1 do
		if now0 - self._gone[i].at > LOST_S then
			table.remove(self._gone, i)
		end
	end
	local dt = math.clamp(rt - self._rt, 0, 60)
	self._rt = rt
	for uid in self._shift do
		if st.units[uid] == nil then
			self._shift[uid] = nil
			self._shown[uid] = nil
		end
	end
	local far = SHIFT_MAX / k
	local cars = UnitLayer.TRAIN_CARRIAGES
	for uid, u in st.units do
		local kind = u.kind
		local ship = SHIP_COL[kind]
		local col = ship or UNIT_COL[kind]
		if col == nil then
			continue
		end
		local pick = kind == U_TRANSPORT or kind == U_WARSHIP or kind == U_FIGHTER or kind == U_AIRLIFT
		if kind == U_TRUCK and cars_shown then
			-- the cars behind the engine, back to front (the engine is drawn last, on top)
			local done = UnitLayer.path_done(u, rt)
			local step = UnitLayer.TRAIN_SPACING / k
			for j = cars + 1, 1, -1 do
				local cx, cy = cam:map_to_screen(UnitLayer.path_uv(st, u, done - j * step))
				if cam:on_screen(cx, cy, px) then
					self:_sprite(uid * 16 + j, if j > cars then COL_TRAIN else COL_CARRIAGE, u.owner, cx, cy, px, seen)
					drawn += 1
				end
			end
		end
		-- (a ship rides its smoothed route: a transport at the head of its wake)
		local wake = if ship ~= nil then self._wakes[uid] else nil
		local x, y
		local bank, lift, nose = nil, 1.0, 0.0
		if kind == U_FIGHTER or kind == Defs.U_CARGO or kind == U_AIRLIFT then
			if self._planes[uid] == nil and kind == Defs.U_CARGO and #self._gone > 0 then
				local ux, uy = UnitLayer.unit_uv(st, u, rt)
				local best, bd = 0, 30 / k
				for i, g in self._gone do
					local d = math.abs(g.x - ux) + math.abs(g.y - uy)
					if d < bd then
						best, bd = i, d
					end
				end
				if best > 0 then
					self._planes[uid] = table.remove(self._gone, best)
				end
			end
			local mu, mv
			mu, mv, nose, bank, lift = self:_fly(uid, u, rt, dt, k)
			local shown = self._shown[uid]
			if shown == nil then
				self._shown[uid] = { mu, mv }
			else
				shown[1], shown[2] = mu, mv
			end
			x, y = cam:map_to_screen(mu, mv)
			if kind ~= Defs.U_CARGO and lift > 0.7 and cam:on_screen(x, y, px * 2) then
				if not LowPower.on then
					self:_contrail(uid, u, mu, mv, clock, px)
				end
			end
		elseif kind == U_WARSHIP then
			local mu, mv
			if wake ~= nil then
				mu, mv = wake.x, wake.y
			else
				mu, mv = UnitLayer.unit_uv(st, u, rt)
			end
			local sx, sy = self:_shifted(uid, u.path, mu, mv, far, glide)
			x, y = cam:map_to_screen(sx, sy)
		elseif wake ~= nil and kind == Defs.U_TRADE then
			if wake.fresh then
				wake.fresh = false
				if self._heading[uid] == nil then
					self:_adopt(uid, wake.x, wake.y, far)
				end
			end
			local sx, sy = self:_shifted(uid, u.path, wake.x, wake.y, far, glide)
			x, y = cam:map_to_screen(sx, sy)
		elseif wake ~= nil then
			x, y = cam:map_to_screen(wake.x, wake.y)
		else
			x, y = cam:map_to_screen(UnitLayer.unit_uv(st, u, rt))
		end
		if not cam:on_screen(x, y, px * 2) then
			continue
		end
		if pick then
			self._screen[uid] = Vector2.new(x, y)
		end
		if ship ~= nil then
			local spx = math.max(SHIP_MIN_PX[kind], math.round(px * SHIP_SCALE[kind]))
			if bank ~= nil then
				self:_sprite(uid * 16, col, u.owner, x, y, spx * lift, seen, nose, bank)
			else
				local dx, dy = UnitLayer.unit_course(st, u, rt, wake)
				self:_sprite(uid * 16, col, u.owner, x, y, spx, seen, self:_turn(uid, dx, dy, if kind == U_WARSHIP then turn_slow else turn))
			end
		else
			self:_sprite(uid * 16, col, u.owner, x, y, px, seen)
		end
		drawn += 1
	end
	self._drawn = drawn
	-- nukes: trail, sprite, target ring
	local now = FrameClock.now()
	local rings_seen = {}
	self:_homing_step(k, clock, px, seen)
	local trail_dots, rings_for_warheads = UnitLayer.trail_allowance(st.nukes)
	for uid, n in st.nukes do
		local t = math.clamp((rt - n.launch_tick) / math.max(n.flight_ticks, 1), 0, 1)
		local col = NUKE_COL[n.kind] or COL_ATOM
		local npx = px * (NUKE_SCALE[n.kind] or 1)
		if NUKE_PLAIN[n.kind] then
			local sx0, sy0 = cam:map_to_screen(UnitLayer.nuke_uv(st, n, t))
			if cam:on_screen(sx0, sy0, npx) then
				self:_sprite(uid * 16 + KEY_NUKE, col, n.owner, sx0, sy0, npx, seen)
			end
			continue
		end
		local c = SkinTroops.color(st, n.owner)
		-- trail: the curve flown so far, a line through points every TRAIL_STEP full-size tiles, up to
		-- the munition (it was a dot at each point, spaced wider than a dot: a broken line that looked
		-- glitchy; solid since 2026-10-12)
		local W = st.map.W or Defs.W
		local sx, sy = centre(n.from_tile, W)
		local dx, dy = centre(n.to_tile, W)
		local len = math.sqrt((dx - sx) ^ 2 + (dy - sy) ^ 2) * 1.4 + 1
		local steps = math.clamp(math.floor(len * k / UnitLayer.TRAIL_STEP), 2, TrailBudget.MAX)
		local thick = math.max(2, math.round(cam.scale * UnitLayer.TRAIL_WIDTH))
		local mx, my = UnitLayer.nuke_uv(st, n, t)
		local x, y = cam:map_to_screen(mx, my)
		local jet = n.kind == Defs.N_AIRSTRIKE
		local run = nil
		if jet then
			run = (st.rules or Rules).run_points(W, n.from_tile, n.to_tile)
			local s = (rt - n.launch_tick) / math.max(n.flight_ticks, 1)
			if s > 1 then
				-- (past the last bomb's point while that falls)
				mx, my = sx + (dx - sx) * s, sy + (dy - sy) * s
			end
			-- (a fighter takes off and flies there; its contrail instead of the coloured line)
			local flown = math.sqrt((mx - sx) ^ 2 + (my - sy) ^ 2) * k
			self:_strike_jet(uid, n.owner, mx, my, math.deg(math.atan2(dy - sy, dx - sx)), math.clamp(flown / PLANE_DOWN, 0, 1), 1, clock, px, seen)
		end
		-- (the newest `trail_dots` points: the whole trail unless many munitions fly at once)
		local newest = math.floor(steps * t)
		local px0, py0 = nil, nil
		for i = if jet then newest + 2 else math.max(0, newest - trail_dots + 1), newest + 1 do
			local tx, ty
			if i > newest then
				tx, ty = x, y
			else
				tx, ty = cam:map_to_screen(UnitLayer.nuke_uv(st, n, i / steps))
			end
			if px0 ~= nil and (cam:on_screen(tx, ty, thick) or cam:on_screen(px0, py0, thick)) then
				self:_bar(px0, py0, tx, ty, thick, c)
			end
			px0, py0 = tx, ty
		end
		if not jet and n.kind ~= Defs.N_WARHEAD then
			-- (a MIRV's warheads: hundreds, over in a moment)
			local gx, gy = cam:map_to_screen(UnitLayer.nuke_ground_uv(st, n, t))
			if cam:on_screen(gx, gy, npx) then
				self:_shadow(gx, gy, math.max(5, math.round(npx * 0.6)))
			end
		end
		if not jet and cam:on_screen(x, y, npx) then
			self:_sprite(uid * 16 + KEY_NUKE, col, n.owner, x, y, npx, seen)
		end
		if n.kind == Defs.N_WARHEAD and not rings_for_warheads then
			continue
		end
		-- (none for a MIRV itself, rings only for the atom, the
		-- hydrogen bomb and the warhead; a ring as wide as its spread, 1,500 full-size tiles, tinted
		-- the whole screen for the seconds it flew, 2026-10-12)
		if n.kind == Defs.N_MIRV then
			continue
		end
		-- target: the blast ring, pulsing (red when it hits the local player)
		local ViewRules = self.view.view_rules
		local _, outer = 0, 12
		if ViewRules then
			_, outer = ViewRules.nuke_radii(n.kind)
		end
		local ring = self._rings[uid]
		if ring == nil then
			ring = self:_ring(self.root, "NukeTarget", UnitLayer.Z - 2)
			self._rings[uid] = ring
		end
		rings_seen[uid] = true
		local rx, ry = cam:tile_to_screen(n.to_tile)
		local d = math.max(8, outer * 2 * cam.scale)
		ring.Size = UDim2.fromOffset(d, d)
		ring.Position = UDim2.fromOffset(math.round(rx), math.round(ry))
		if run ~= nil then
			UnitLayer.place_strip(cam, ring, run, outer)
		end
		local mine = st:tile_owner(n.to_tile) == st.local_owner and st.local_owner ~= 0
		local rc = if mine then Color3.new(1, 0.16, 0.12) else c
		local stroke = ring:FindFirstChildOfClass("UIStroke") :: UIStroke
		stroke.Color = rc
		stroke.Transparency = 0.2 + 0.3 * (0.5 + 0.5 * math.sin(now * 6))
		ring.BackgroundColor3 = rc
		ring.BackgroundTransparency = 0.85
		ring.Visible = true
	end
	for uid, r in self._rings do
		if not rings_seen[uid] then
			r:Destroy()
			self._rings[uid] = nil
		end
	end
	-- shells: from the shooter's tile to the target unit, arriving at impact_tick
	local W = st.map.W or Defs.W
	for id, sh in st.shells do
		local target = st.units[sh.target_uid]
		if target == nil then
			continue
		end
		local t = math.clamp((rt - sh.fire_tick) / math.max(sh.impact_tick - sh.fire_tick, 1), 0, 1)
		if sh.shooter_kind >= 2 then
			-- (a fighter's: from it, or where it fired, to where its target is seen)
			local from = if sh.shooter_kind == 2 then self._shown[sh.shooter_id] else nil
			local to = self._shown[sh.target_uid]
			if to == nil then
				-- (a transport ship: at the head of its wake)
				local w = self._wakes[sh.target_uid]
				if w ~= nil then
					to = { w.x, w.y }
				else
					to = { UnitLayer.unit_uv(st, target, rt) }
				end
			end
			if to ~= nil then
				local fx, fy
				if from ~= nil then
					fx, fy = from[1], from[2]
				else
					fx, fy = centre(sh.from_tile, W)
				end
				local x0, y0 = cam:map_to_screen(fx, fy)
				local x1, y1 = cam:map_to_screen(to[1], to[2])
				if cam:on_screen(x0, y0, px * 4) or cam:on_screen(x1, y1, px * 4) then
					if sh.shooter_kind == 2 then
						self:_tracers(x0, y0, x1, y1, t, px)
					else
						self:_missile(id, x0, y0, x1, y1, t, px)
					end
				end
			end
			continue
		end
		local ax, ay = centre(sh.from_tile, W)
		local bx, by = UnitLayer.unit_uv(st, target, sh.impact_tick)
		local x, y = cam:map_to_screen(ax + (bx - ax) * t, ay + (by - ay) * t)
		if cam:on_screen(x, y, px) then
			local owner = if sh.shooter_kind == 0 and st.units[sh.shooter_id]
				then st.units[sh.shooter_id].owner
				else st:tile_owner(sh.from_tile)
			self:_sprite(id * 16 + KEY_SHELL, COL_SHELL, owner, x, y, px, seen)
		end
	end
	-- SAM missiles: from the SAM to the nuke's position at the intercept
	for nuke_uid, m in st.sam_missiles do
		local n = st.nukes[nuke_uid]
		local sam = st.structures[m.sam_sid]
		if n == nil or sam == nil then
			continue
		end
		local t = math.clamp((rt - m.fire_tick) / math.max(m.intercept_tick - m.fire_tick, 1), 0, 1)
		local ax, ay = centre(sam.tile, W)
		local ti = math.clamp((m.intercept_tick - n.launch_tick) / math.max(n.flight_ticks, 1), 0, 1)
		local bx, by = UnitLayer.nuke_uv(st, n, ti)
		local x, y = cam:map_to_screen(ax + (bx - ax) * t, ay + (by - ay) * t)
		if cam:on_screen(x, y, px) then
			self:_sprite(nuke_uid * 16 + KEY_SAM, COL_SAM, sam.owner, x, y, px, seen)
		end
	end
	for key, s in self._sprites do
		if not seen[key] then
			self:_release(s)
			self._sprites[key] = nil
		end
	end
	-- (the pools: a few spares stay hidden, the rest go)
	local spare = UnitLayer.POOL_SPARE
	for i = #self._dots, self._dots_used + 1, -1 do
		local d = self._dots[i]
		if i > self._dots_used + spare then
			d:Destroy()
			self._dots[i] = nil
		elseif d.Visible then
			d.Visible = false
		end
	end
	for i = #self._bars, self._bars_used + 1, -1 do
		local b = self._bars[i]
		if i > self._bars_used + spare then
			b.f:Destroy()
			self._bars[i] = nil
		elseif b.shown then
			b.shown = false
			b.f.Visible = false
		end
	end
	-- selection ring
	local sp = self._screen[self._selected]
	if sp then
		local ring = self._sel_ring
		local d = math.max(px * 2.6, 26)
		ring.Size = UDim2.fromOffset(d, d)
		ring.Position = UDim2.fromOffset(math.round(sp.X), math.round(sp.Y))
		ring.Visible = true
	else
		self._sel_ring.Visible = false
	end
end

--- The warship or transport drawn nearest `pos` within `radius_px`, or -1.
function UnitLayer.unit_at_screen(self: any, pos: Vector2, radius_px: number): number
	local st = self._state
	if st == nil then
		return -1
	end
	local best, best_d = -1, radius_px
	for uid, p in self._screen do
		local u = st.units[uid]
		if u and (u.kind == Defs.U_WARSHIP or u.kind == Defs.U_TRANSPORT or u.kind == Defs.U_AIRLIFT) then
			local d = (p - pos).Magnitude
			if d <= best_d then
				best, best_d = uid, d
			end
		end
	end
	return best
end

return UnitLayer
