--!nonstrict
-- Port of scripts/ui/glass_panel.gd (UIGlass)
-- Frosted-glass panel: navy tint, 1 px light border, a top sheen line and a soft drop shadow.
-- Lays out its children like a PanelContainer (inside the padding).
--
-- Roblox has no backdrop blur, so the glass is drawn as the GDScript no-frost path does (a flat
-- translucent tint, UITheme.GLASS_BOOST more opaque) plus the frost shader's top sheen gradient.
-- Parts: shadow (9-slice, Assets/UIKit shadows) < tint (UICorner + inner UIStroke border)
-- < sheen gradient < sheen line / accent stripe < content.

local UITheme = require("./UITheme")
local W = require("./Widgets")

local GlassPanel = W.class(W.Panel)

-- Placa de la sala de mando (la misma que los botones del lobby): fondo plano translúcido con dos
-- esquinas cortadas a 45 grados y una línea fina alrededor. Las piezas no se solapan.
local CUT = 9.0 -- px lógicos

local function plate(node: any, parent: Instance)
	local fills, lines = {}, {}
	local function frame(name: string, z: number): Frame
		local f = Instance.new("Frame")
		f.Name = name
		f.BorderSizePixel = 0
		f.AnchorPoint = Vector2.zero
		f.ZIndex = z
		f.Active = false
		f.Parent = parent
		return f
	end
	for i = 1, 5 do
		fills[i] = frame("Glass", 2)
	end
	for i = 1, 2 do
		local a, b = 2 - i, i - 1
		local gr = Instance.new("UIGradient")
		gr.Rotation = 45
		gr.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, a),
			NumberSequenceKeypoint.new(0.495, a),
			NumberSequenceKeypoint.new(0.505, b),
			NumberSequenceKeypoint.new(1, b),
		})
		gr.Parent = fills[i]
	end
	for i = 1, 6 do
		lines[i] = frame("Line", 4)
	end
	for i = 5, 6 do
		lines[i].AnchorPoint = Vector2.new(0.5, 0.5)
		lines[i].Rotation = -45
	end
	local p = { cut = 0 }
	function p.fill(c: Color3, alpha: number)
		for _, f in fills do
			f.BackgroundColor3 = c
			node:_part(f, "BackgroundTransparency", alpha)
		end
	end
	function p.line(c: Color3, alpha: number)
		for _, l in lines do
			l.BackgroundColor3 = c
			node:_part(l, "BackgroundTransparency", alpha)
		end
	end
	local lw, lh, ls = -1, -1, -1
	function p.render(w: number, h: number, s: number)
		if w == lw and h == lh and s == ls then
			return
		end
		lw, lh, ls = w, h, s
		local c = math.max(2, math.floor(math.min(CUT * s, math.min(w, h) * 0.28)))
		local th = math.max(1, math.floor(s + 0.5))
		p.cut = c
		local function put(f: any, x: number, y: number, fw: number, fh: number)
			f.Position = UDim2.fromOffset(x, y)
			f.Size = UDim2.fromOffset(math.max(0, fw), math.max(0, fh))
		end
		put(fills[1], 0, 0, c, c)
		put(fills[2], w - c, h - c, c, c)
		put(fills[3], c, 0, w - c, c)
		put(fills[4], 0, c, w, h - c * 2)
		put(fills[5], 0, h - c, w - c, c)
		put(lines[1], c, 0, w - c, th)
		put(lines[2], w - th, th, th, h - c - th)
		put(lines[3], 0, h - th, w - c, th)
		put(lines[4], 0, c, th, h - c - th)
		local len = c * math.sqrt(2)
		put(lines[5], c / 2, c / 2, len, th)
		put(lines[6], w - c / 2, h - c / 2, len, th)
	end
	return p
end

--- UIGlass.new(pad_h = 16, pad_v = 12, r = R_LG, frost = true, shadow_size = 18)
function GlassPanel.new(pad_h: number?, pad_v: number?, r: number?, frost: boolean?, shadow_size: number?)
	local self = setmetatable({}, GlassPanel.__mt)
	W.Control._init(self)
	W.Panel._init_panel(self)
	self.radius = r or UITheme.R_LG
	self.tint = UITheme.GLASS
	self.border_color = UITheme.LINE
	--- Optional accent stripe on the left edge (alliance cards, alerts...). Alpha 0 = none.
	self.accent = UITheme.CLEAR
	self.accent_width = 3.0
	self.sheen = true
	self._frost = if frost == nil then true else frost
	self._shadow_size = if shadow_size == nil then 18 else shadow_size
	local ph, pv = pad_h or 16.0, pad_v or 12.0
	self._pad4 = { ph, pv, ph, pv }
	self:set_mouse_filter(W.MOUSE_STOP)
	self._shadow = W.StyleView.new(self, 1)
	if self._shadow_size > 0 then
		self._shadow:set(UITheme.shadow_box(self.radius, self._shadow_size * 0.6, 0.35, 4.0))
	end
	local g = self.gui
	self._plate = plate(self, g)
	local acc = Instance.new("Frame")
	acc.Name = "Accent"
	acc.BorderSizePixel = 0
	acc.AnchorPoint = Vector2.zero
	acc.ZIndex = 4
	acc.Active = false
	acc.Visible = false
	acc.Parent = g
	self._accent = acc
	self:restyle()
	return self
end

function GlassPanel._pad(self): (number, number, number, number)
	local p = self._pad4
	return p[1], p[2], p[3], p[4]
end

function GlassPanel.set_padding(self, left: number, top: number, right: number, bottom: number)
	self._pad4 = { left, top, right, bottom }
	self:update_minimum_size()
end

function GlassPanel.set_tint(self, c)
	self.tint = c
	self:restyle()
end

function GlassPanel.set_border(self, c)
	self.border_color = c
	local b = UITheme.to_rgba(c)
	self._plate.line(b.color, b.alpha)
end

function GlassPanel.set_accent(self, c, width: number?)
	self.accent = c
	if width then
		self.accent_width = width
	end
	self:restyle()
end

function GlassPanel.set_sheen(self, on: boolean)
	self.sheen = on
	self:restyle()
end

--- The panel's content margins changed / tint changed: redraw every part.
function GlassPanel.restyle(self)
	local t = UITheme.to_rgba(self.tint)
	local a = t.alpha
	if self._frost and a < 0.97 then
		a = math.clamp(a + UITheme.GLASS_BOOST, 0, 0.97)
	end
	self._plate.fill(t.color, a)
	self:set_border(self.border_color)
	local acc = UITheme.to_rgba(self.accent)
	self._accent.Visible = acc.alpha > 0
	self._accent.BackgroundColor3 = acc.color
	self:_part(self._accent, "BackgroundTransparency", acc.alpha)
	self:_render()
end

function GlassPanel._on_geometry(self)
	self:_render()
end

function GlassPanel._restyle(self)
	if self._shadow_size > 0 then
		self._shadow:set(UITheme.shadow_box(self.radius, self._shadow_size * 0.6, 0.35, 4.0))
	end
	self:_render()
end

function GlassPanel._theme_changed(self)
	self:update_minimum_size()
end

function GlassPanel._render(self)
	local w, h = self:px_size()
	if w <= 0 or h <= 0 then
		return
	end
	local s = UITheme.scale
	self._plate.render(w, h, s)
	local acc = UITheme.to_rgba(self.accent)
	if acc.alpha > 0 then
		-- franja recta bajo la esquina cortada
		local c = self._plate.cut
		self._accent.Position = UDim2.fromOffset(0, c)
		self._accent.Size = UDim2.fromOffset(math.floor(self.accent_width * s + 0.5), math.max(2, h - c))
	end
	self._shadow:render()
end

return GlassPanel
