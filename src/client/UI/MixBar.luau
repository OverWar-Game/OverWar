--!nonstrict
-- The army's bar: how full it is (troops over room) in three stretches, soldiers, tanks and planes.
local UITheme = require("./UITheme")
local W = require("./Widgets")

local MixBar = W.class(W.Control)

--- The three types' colours everywhere in the interface: soldiers, tanks, planes.
MixBar.COLORS = { Color3.fromRGB(150, 200, 116), Color3.fromRGB(222, 170, 72), Color3.fromRGB(116, 182, 232) }
MixBar.ICONS = { "soldier", "tank", "plane" }

function MixBar.new(h: number?)
	local self = setmetatable({}, MixBar.__mt)
	W.Control._init(self)
	self.bar_height = h or 5.0
	self._f = 0.0
	self._ft = 0.0
	self._fa = 0.0
	self:set_min_size(Vector2.new(40, self.bar_height))
	self:set_mouse_filter(W.MOUSE_IGNORE)
	local function frame(z: number): Frame
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.AnchorPoint = Vector2.zero
		f.ZIndex = z
		f.Active = false
		f.Parent = self.gui
		return f
	end
	self._track = frame(1)
	self._track.BackgroundColor3 = Color3.new(1, 1, 1)
	self._track.BackgroundTransparency = 0.9
	self._segs = {}
	for i = 1, 3 do
		self._segs[i] = frame(2)
		self._segs[i].BackgroundColor3 = MixBar.COLORS[i]
	end
	return self
end

--- `f`: troops over room; `ft` / `fa`: tank and plane shares of them.
function MixBar.set_mix(self, f: number, ft: number, fa: number)
	self._f, self._ft, self._fa = math.clamp(f, 0, 1), ft, fa
	self:_redraw()
end

function MixBar._on_geometry(self)
	self:_redraw()
end

function MixBar._restyle(self)
	self:_redraw()
end

function MixBar._redraw(self)
	if self._geo == nil then
		return
	end
	local s = UITheme.scale
	local w, h = self.size.X * s, math.max(2, math.floor(self.bar_height * s + 0.5))
	local y = math.floor((self.size.Y * s - h) / 2 + 0.5)
	self._track.Position = UDim2.fromOffset(0, y)
	self._track.Size = UDim2.fromOffset(math.floor(w + 0.5), h)
	local x = 0
	local at = 0.0
	for i, share in { 1 - self._ft - self._fa, self._ft, self._fa } do
		at += share * self._f
		local x1 = math.floor(w * at + 0.5)
		local seg = self._segs[i]
		seg.Visible = x1 > x
		seg.Position = UDim2.fromOffset(x, y)
		seg.Size = UDim2.fromOffset(math.max(0, x1 - x), h)
		x = x1
	end
end

return MixBar
