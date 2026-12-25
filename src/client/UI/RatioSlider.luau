--!nonstrict
-- The Attack bar: the share of the army an order sends, bound to UICtx.ratio. The stops in one row
-- (UICtx.RATIO_STOPS), each one a labelled target, and under them a bar with a knob for any share in
-- between, 1% to 75%: tap a stop, or drag anywhere on the control (2026-12-24). The mouse wheel
-- moves it 5%.
--
-- It was a slider (a port of scripts/ui/ratio_slider.gd): 1% to 100% in steps of 1%, on a phone a
-- knob on a 96 px track, replaced 2026-10-08: it was too small and hard to drag to the right spot,
-- and a few fixed stops are simpler, at better breakpoints (10%, 25%, 35%,
-- 50%, 75%). The tutorial's step on it lost 19.4% of the players who reached it (Tutorial funnel,
-- 2026-10-07): what it asked for, 27% to 45%, was 17 px of that track.
--
-- A stop above UICtx.ratio_max (the tutorial stops at 50%) is drawn faint, and a tap on it sets the
-- highest stop allowed.

local UserInputService = game:GetService("UserInputService")

local UICtx = require("./UICtx") :: any
local UITheme = require("./UITheme")
local W = require("./Widgets")

local RatioSlider = W.class(W.Control)

--- The bar's ends, in from the control's (half a knob).
RatioSlider.BAR_INSET = 6.0
--- A press on a stop that moves this far is a drag of the bar.
RatioSlider.DRAG_PX = 7.0

--- `model` ({ stops, get, set, color }): another share than UICtx.ratio (the custom attack's rows).
function RatioSlider.new(c: any, model: any?)
	local self = setmetatable({}, RatioSlider.__mt)
	W.Control._init(self)
	self.ctx = c
	self.model = model
	self.stops = if model ~= nil then model.stops else UICtx.RATIO_STOPS
	self.gui.Name = "RatioSlider"
	--- The row's height (it sits in the middle of the control, whose whole rect takes input).
	self.track_height = 26.0
	--- The highest share the bar gives (its right end), the lowest, and the bar's room under the stops.
	self.top = self.stops[#self.stops]
	self.low = if model ~= nil then 0.0 else 0.01
	--- The stops' text.
	self.font_size = 12
	self._drag = false
	--- the finger or the mouse went down on a stop and has not moved yet (its x)
	self._tap_x = nil :: number?
	self._hover = -1
	--- Where the thumb is drawn: a stop's index, or between two while it moves; and the knob's share.
	self._shown = self:_at()
	self._shown_v = self:_value()
	self:set_min_size(Vector2.new(170, 26))
	self:set_mouse_filter(W.MOUSE_STOP)
	local g = self.gui
	local function frame(name: string, z: number): (Frame, UICorner)
		local f = Instance.new("Frame")
		f.Name = name
		f.BorderSizePixel = 0
		f.AnchorPoint = Vector2.zero
		f.ZIndex = z
		f.Active = false
		f.Parent = g
		local cr = Instance.new("UICorner")
		cr.Parent = f
		return f, cr
	end
	self._track, self._track_corner = frame("Track", 1)
	local ts = Instance.new("UIStroke")
	ts.Thickness = 1
	ts.Color = UITheme.color3(UITheme.LINE)
	ts.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ts.Parent = self._track
	self._track_stroke = ts
	self._glow, self._glow_corner = frame("Glow", 2)
	self._thumb, self._thumb_corner = frame("Thumb", 3)
	self._groove, self._groove_corner = frame("Groove", 1)
	self._groove.BackgroundColor3 = Color3.new(1, 1, 1)
	self._bar_fill, self._bar_fill_corner = frame("BarFill", 2)
	self._knob, self._knob_corner = frame("Knob", 4)
	local ks = Instance.new("UIStroke")
	ks.Thickness = 2
	ks.Color = Color3.fromRGB(10, 16, 23)
	ks.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ks.Parent = self._knob
	self._knob_stroke = ks
	self._labels = {}
	for i, stop in self.stops do
		local t = Instance.new("TextLabel")
		t.Name = "Stop" .. i
		t.BackgroundTransparency = 1
		t.BorderSizePixel = 0
		t.AnchorPoint = Vector2.zero
		t.RichText = false
		t.Active = false
		t.ZIndex = 4
		t.Text = string.format("%d%%", math.floor(stop * 100 + 0.5))
		t.TextXAlignment = Enum.TextXAlignment.Center
		t.TextYAlignment = Enum.TextYAlignment.Center
		t.Parent = g
		self._labels[i] = t
	end
	self:_connect(c.ratio_changed:Connect(function(_r)
		self:set_process(true)
		self:_redraw()
	end))
	self:_connect(g.MouseLeave:Connect(function()
		self._hover = -1
		self:_redraw()
	end))
	self:_connect(g.InputBegan:Connect(function(io: InputObject)
		local t = io.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			self._drag = true
			self._drag_input = io
			local p = W.screen_to_logical(W.input_pos(io), self) - self:get_global_position()
			if p.Y < self:_stops_bottom() then
				self._tap_x = p.X
				self:_put(self.stops[self:_stop_at(p.X)])
			else
				self._tap_x = nil
				self:_put(self:_share_at(p.X))
			end
			self.ctx:sfx("click", -10.0)
			self:_redraw()
		end
	end))
	self:_connect(g.InputChanged:Connect(function(io: InputObject)
		if io.UserInputType == Enum.UserInputType.MouseWheel and io.Position.Z ~= 0 then
			self:_put(self:_value() + (if io.Position.Z > 0 then 0.05 else -0.05))
		elseif io.UserInputType == Enum.UserInputType.MouseMovement then
			-- (the stop under the cursor reads brighter)
			local p = W.screen_to_logical(W.input_pos(io), self)
			p -= self:get_global_position()
			local i = if p.Y < self:_stops_bottom() then self:_stop_at(p.X) else -1
			if i ~= self._hover then
				self._hover = i
				self:_redraw()
			end
		end
	end))
	self:_connect(UserInputService.InputChanged:Connect(function(io: InputObject)
		if not self._drag then
			return
		end
		local t = io.UserInputType
		if t == Enum.UserInputType.MouseMovement or (t == Enum.UserInputType.Touch and io == self._drag_input) then
			local x = W.screen_to_logical(W.input_pos(io), self).X - self:get_global_position().X
			local from = self._tap_x
			if from ~= nil then
				if math.abs(x - from) < RatioSlider.DRAG_PX then
					return -- (still a tap on a stop)
				end
				self._tap_x = nil
			end
			local before = self:_passed()
			self:_put(self:_share_at(x))
			if self:_passed() ~= before then
				self.ctx:sfx("click", -14.0) -- (a tick for every stop the finger crosses)
			end
		end
	end))
	self:_connect(UserInputService.InputEnded:Connect(function(io: InputObject)
		if not self._drag then
			return
		end
		local t = io.UserInputType
		if t == Enum.UserInputType.MouseButton1 or (t == Enum.UserInputType.Touch and io == self._drag_input) then
			self._drag = false
			self._drag_input = nil
			self:_redraw()
		end
	end))
	return self
end

function RatioSlider._process(self, delta: number)
	local k = 1 - math.exp(-delta * 24.0)
	local target, v = self:_at(), self:_value()
	if target == 0 or self._shown == 0 then
		self._shown = target -- (between two stops there is no thumb to slide)
	else
		self._shown += (target - self._shown) * k
	end
	self._shown_v += (v - self._shown_v) * (if self._drag then 1 else k)
	if math.abs(self._shown - target) < 0.004 and math.abs(self._shown_v - v) < 0.001 then
		self._shown, self._shown_v = target, v
		self:set_process(false)
	end
	self:_redraw()
end

--- The share in use.
function RatioSlider._value(self): number
	return if self.model ~= nil then self.model.get() else self.ctx.ratio
end

--- The index of the stop in use, 0 when the share is between two.
function RatioSlider._at(self): number
	local v = self:_value()
	for i, s in self.stops do
		if math.abs(s - v) < 0.004 then
			return i
		end
	end
	return 0
end

--- How many stops the share has reached.
function RatioSlider._passed(self): number
	local v, n = self:_value() + 1e-4, 0
	for _, s in self.stops do
		if s <= v then
			n += 1
		end
	end
	return n
end

--- The bottom of the stops' row, local y (below it is the bar).
function RatioSlider._stops_bottom(self): number
	return math.min(self.track_height, self.size.Y)
end

--- The share under local x on the bar, by whole percents.
function RatioSlider._share_at(self, x: number): number
	local i = RatioSlider.BAR_INSET
	local f = math.clamp((x - i) / math.max(self.size.X - i * 2, 1.0), 0, 1)
	return f * self.top
end

--- Second-finger drags (UITouchRouter): position in logical screen coordinates.
function RatioSlider.drag_to_global(self, p: Vector2)
	self:_put(self:_share_at(p.X - self:get_global_position().X))
end

--- The stop (index in RATIO_STOPS) under local x.
function RatioSlider._stop_at(self, x: number): number
	local n = #self.stops
	return math.clamp(math.floor(x / math.max(self.size.X, 1.0) * n) + 1, 1, n)
end

function RatioSlider._put(self, share: number)
	local v = math.clamp(math.floor(share * 100 + 0.5) / 100, self.low, self.top)
	if self.model ~= nil then
		self.model.set(v)
	else
		self.ctx:set_custom(false)
		self.ctx:set_ratio(v)
	end
end

--- The rect of the stop for `ratio` in logical screen coordinates (the tutorial points at it), or
--- nil when the bar has no stop there.
function RatioSlider.stop_rect(self, ratio: number): any
	local stops = self.stops
	for i, stop in stops do
		if math.abs(stop - ratio) < 1e-6 then
			local r = self:get_global_rect()
			local cw = r.Width / #stops
			local h = math.min(self.track_height, r.Height)
			return Rect.new(r.Min.X + (i - 1) * cw, r.Min.Y, r.Min.X + i * cw, r.Min.Y + h)
		end
	end
	return nil
end

function RatioSlider._on_geometry(self)
	self:_redraw()
end

function RatioSlider._restyle(self)
	self:_redraw()
end

local function set_rect(f: GuiObject, x: number, y: number, w: number, h: number)
	local s = UITheme.scale
	local x0 = math.floor(x * s + 0.5)
	local y0 = math.floor(y * s + 0.5)
	local x1 = math.floor((x + w) * s + 0.5)
	local y1 = math.floor((y + h) * s + 0.5)
	f.Position = UDim2.fromOffset(x0, y0)
	f.Size = UDim2.fromOffset(math.max(0, x1 - x0), math.max(0, y1 - y0))
end

function RatioSlider._redraw(self)
	if self._geo == nil then
		return
	end
	local ctx = self.ctx
	local s = UITheme.scale
	local stops = self.stops
	local n = #stops
	local w = self.size.X
	local th = math.min(self.track_height, self.size.Y)
	local ty = 0.0
	local cw = w / n
	local at = self:_at()
	-- (the global bar is out of use while the custom attack is on)
	local idle = self.model == nil and ctx.custom
	if idle then
		at = 0
	end
	self._thumb.Visible = at > 0
	local radius = 2.0
	-- the row
	set_rect(self._track, 0, ty, w, th)
	self._track_corner.CornerRadius = UDim.new(0, math.floor(radius * s + 0.5))
	self._track.BackgroundColor3 = Color3.new(1, 1, 1)
	self:_part(self._track, "BackgroundTransparency", 0.07)
	self:_part(self._track_stroke, "Transparency", 0.45)
	-- the thumb, on the stop in use (and a soft edge around it while it is held)
	local inset = 2.0
	local x = (math.max(self._shown, 1) - 1) * cw + inset
	local hot = self._drag
	self._glow.Visible = hot and at > 0
	if hot and at > 0 then
		set_rect(self._glow, x - 2.0, ty + inset - 2.0, cw - inset * 2.0 + 4.0, th - inset * 2.0 + 4.0)
		self._glow_corner.CornerRadius = UDim.new(0, math.floor((radius - inset + 2.0) * s + 0.5))
		self._glow.BackgroundColor3 = UITheme.AMBER
		self:_part(self._glow, "BackgroundTransparency", 0.3)
	end
	set_rect(self._thumb, x, ty + inset, cw - inset * 2.0, th - inset * 2.0)
	self._thumb_corner.CornerRadius = UDim.new(0, math.floor((radius - inset) * s + 0.5))
	self._thumb.BackgroundColor3 = if self.model ~= nil
		then self.model.color
		elseif hot then UITheme.AMBER_HI
		else UITheme.AMBER
	self:_part(self._thumb, "BackgroundTransparency", 1.0)
	-- the bar under them, and its knob
	local room = self.size.Y - th
	local bar = room >= 8.0
	self._groove.Visible, self._bar_fill.Visible, self._knob.Visible = bar, bar and not idle, bar and not idle
	if bar then
		local bi = RatioSlider.BAR_INSET
		local cy = th + room * 0.5 + 1.0
		local kh = math.min(room - 2.0, 14.0)
		local kx = bi + math.clamp(self._shown_v / self.top, 0, 1) * (w - bi * 2)
		local kw = if hot then 12.0 else 10.0
		set_rect(self._groove, bi, cy - 2.0, w - bi * 2, 4.0)
		self:_part(self._groove, "BackgroundTransparency", 0.16)
		set_rect(self._bar_fill, bi, cy - 2.0, kx - bi, 4.0)
		set_rect(self._knob, kx - kw * 0.5, cy - kh * 0.5, kw, kh)
		self._groove_corner.CornerRadius = UDim.new(0, math.floor(2 * s + 0.5))
		self._bar_fill_corner.CornerRadius = self._groove_corner.CornerRadius
		self._knob_corner.CornerRadius = UDim.new(0, math.floor(3 * s + 0.5))
		self._bar_fill.BackgroundColor3 = self._thumb.BackgroundColor3
		self._knob.BackgroundColor3 = self._thumb.BackgroundColor3
		self:_part(self._bar_fill, "BackgroundTransparency", 0.9)
		self:_part(self._knob, "BackgroundTransparency", 1.0)
		self:_part(self._knob_stroke, "Transparency", 0.9)
	end
	-- the stops
	local ts = UITheme.text_size(self.font_size)
	local top = (if self.model ~= nil then 1.0 else ctx.ratio_max or 1.0) + 1e-6
	for i, t in self._labels do
		set_rect(t, (i - 1) * cw, ty, cw, th)
		t.TextSize = ts
		local on = i == at
		local locked = stops[i] > top
		t.FontFace = UITheme.font(if on then 800 else 700)
		if on then
			t.TextColor3 = UITheme.INK
			self:_part(t, "TextTransparency", 1.0)
		elseif locked then
			t.TextColor3 = UITheme.TEXT_3
			self:_part(t, "TextTransparency", 0.4)
		else
			t.TextColor3 = if i == self._hover then UITheme.TEXT else UITheme.TEXT_2
			self:_part(t, "TextTransparency", 1.0)
		end
	end
end

return RatioSlider
