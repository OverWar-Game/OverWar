--!nonstrict
local Tr = (require("./Locale") :: any).t -- textos en el idioma del jugador
-- El lobby de Overwar (estilo sala de mando): título, ONLINE / SOLITARIO / ÚLTIMA PARTIDA a la
-- izquierda, barra inferior (TIENDA, CAJAS, ARSENAL, AMIGOS) y estrellas arriba a la derecha.
-- TitleScreen guarda el estado y las señales; este módulo dibuja y coloca.
--   build(t) · layout(t) · show(t, panel | nil, quiet) · tick(t) · intro(t) · remember_public(t, mode)
-- Paneles (a la derecha del menú, uno a la vez): "online", "solo", "party". TIENDA, CAJAS y ARSENAL abren
-- su pantalla (UI/Store, UI/CrateShop, UI/Arsenal).

local SocialService = game:GetService("SocialService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UITheme = require("./UITheme")
local W = require("./Widgets")
local UICtx = require("./UICtx")
local GlassPanel = require("./GlassPanel")
local UIMaps = require("./UIMaps")
local Signal = UITheme.core("Signal")

local M = {}

local AMBER = Color3.fromRGB(222, 170, 72)
local AMBER_HI = Color3.fromRGB(240, 194, 104)
local STEEL = Color3.fromRGB(17, 27, 37)
local STEEL_HI = Color3.fromRGB(32, 47, 61)
local LINE = Color3.fromRGB(126, 146, 162)
local WHITE = Color3.fromRGB(240, 243, 246)
local GREY = Color3.fromRGB(164, 178, 190)
local INK = Color3.fromRGB(20, 25, 31)
local F_HEAD = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
local F_BODY = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Regular)
M.AMBER = AMBER
M.LINE = LINE
M.INK = INK

M.DIFFS = { [0] = "Relajado", "Normal", "Brutal" }
local MAPS = {
	any = "Aleatorio",
	world = "Mundo",
	europe = "Europa",
	asia = "Asia",
	africa = "África",
	northamerica = "Norteamérica",
	southamerica = "Sudamérica",
	oceania = "Oceanía",
	mediterranean = "Mediterráneo",
	middleeast = "Oriente Medio",
	unitedstates = "Estados Unidos",
	americas = "Toda América",
	theamericas = "Toda América",
	eurasia = "Europa y Asia",
	europeasia = "Europa y Asia",
	asiaoceania = "Asia y Oceanía",
	southatlantic = "África y Sudamérica",
	africasouthamerica = "África y Sudamérica",
	northatlantic = "Atlántico Norte",
	antarctica = "Antártida",
	random = "Aleatorio",
	randommap = "Aleatorio",
}

--- El nombre en español de un mapa (por su id o su nombre en inglés).
--- La flecha de "aquí se abre una lista"; `dropdown` la pone al final de un botón.
function M.arrow(size: number): any
	local ic = UITheme.icon_rect("chevron", size, AMBER)
	ic.size_flags_vertical = W.SHRINK_CENTER
	return ic
end

function M.dropdown(btn: any)
	local ic = UITheme.icon_rect("chevron", 16.0, AMBER)
	ic.anchor_left, ic.anchor_right, ic.anchor_top, ic.anchor_bottom = 1.0, 1.0, 0.5, 0.5
	ic.offset_left, ic.offset_right, ic.offset_top, ic.offset_bottom = -30.0, -14.0, -8.0, 8.0
	btn:add_child(ic)
end

function M.map_name(name: any): string
	local s = tostring(name or "")
	return MAPS[UIMaps.norm(s)] or s
end

local TEAMS = { Duos = "Dúos", Trios = "Tríos", Quads = "Cuartetos", ["Humans Vs Nations"] = "Humanos contra naciones", Countries = "Por países" }
function M.team_name(v: any): string
	local per = if type(v) == "string" then string.match(v, "^Provinces (%d+)$") else nil
	if per ~= nil then
		return "Equipos de " .. per
	end
	return TEAMS[v] or tostring(v)
end

local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local i = Instance.new(class)
	if i:IsA("GuiObject") then
		i.BorderSizePixel = 0
	end
	for k, v in props do
		(i :: any)[k] = v
	end
	i.Parent = parent
	return i
end

local function tween(inst: Instance, t: number, props: { [string]: any })
	TweenService:Create(inst, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

-- =============================================================================================
-- Placa: fondo translúcido con dos esquinas cortadas (arriba izquierda, abajo derecha) y línea fina
-- =============================================================================================

local function plate(node: any, parent: Instance, z: number)
	-- (piezas que no se solapan: el fondo es translúcido) 1 y 2 = las esquinas cortadas, medio cuadrado
	-- cada una; 3 a 5 = franjas
	local fills, lines = {}, {}
	for i = 1, 5 do
		fills[i] = new("Frame", { Name = "Fill", ZIndex = z }, parent)
	end
	for i = 1, 2 do
		local a, b = if i == 1 then 1 else 0, if i == 1 then 0 else 1
		new("UIGradient", {
			Rotation = 45,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, a),
				NumberSequenceKeypoint.new(0.495, a),
				NumberSequenceKeypoint.new(0.505, b),
				NumberSequenceKeypoint.new(1, b),
			}),
		}, fills[i])
	end
	for i = 1, 6 do
		lines[i] = new("Frame", { Name = "Line", ZIndex = z + 1 }, parent)
	end
	for i = 5, 6 do
		lines[i].AnchorPoint = Vector2.new(0.5, 0.5)
		lines[i].Rotation = -45
	end
	local p = {}
	function p.color(fill: Color3, fa: number, line: Color3, la: number)
		for _, f in fills do
			f.BackgroundColor3 = fill
			node:_part(f, "BackgroundTransparency", fa)
		end
		for _, l in lines do
			l.BackgroundColor3 = line
			node:_part(l, "BackgroundTransparency", la)
		end
	end
	function p.render(w: number, h: number, c: number)
		local th = math.max(1, math.floor(UITheme.scale + 0.5))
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

M.plate = plate

-- =============================================================================================
-- Iconos de línea (Path2D, en una caja de 32 x 32)
-- =============================================================================================

local function poly(...: number)
	return { kind = "poly", pts = { ... } }
end
local function loop(...: number)
	return { kind = "poly", closed = true, pts = { ... } }
end
local function circ(x: number, y: number, r: number)
	return { kind = "circ", x = x, y = y, r = r }
end
local ICONS = {
	store = { poly(2, 5, 7, 5, 11, 20, 25, 20, 29, 9, 8.2, 9), circ(13, 26, 2), circ(23, 26, 2) },
	crate = { loop(3, 12, 7, 6, 25, 6, 29, 12, 29, 26, 3, 26), poly(3, 14, 13, 14), poly(19, 14, 29, 14), loop(13, 11, 19, 11, 19, 18, 13, 18) },
	arsenal = { circ(16, 16, 10), circ(16, 16, 1.6), poly(16, 2, 16, 10), poly(16, 22, 16, 30), poly(2, 16, 10, 16), poly(22, 16, 30, 16) },
	friends = {
		circ(12, 10, 5),
		poly(3, 27, 3, 22, 7, 18, 17, 18, 21, 22, 21, 27),
		poly(20, 5.6, 23, 6, 25, 8.5, 25, 11.5, 23, 14, 20, 14.4),
		poly(24, 18.5, 29, 22, 29, 27),
	},
}

local function draw_icon(parent: Instance, name: string, color: Color3): { any }
	local out = {}
	for _, s in ICONS[name] or {} do
		local p = new("Path2D", { Color3 = color, Thickness = 2, ZIndex = 6 }, parent)
		local cps = {}
		if s.kind == "circ" then
			local k = s.r * 0.5523
			for _, d in { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } } do
				local tx, ty = -d[2] * k / 32, d[1] * k / 32
				table.insert(
					cps,
					Path2DControlPoint.new(
						UDim2.fromScale((s.x + d[1] * s.r) / 32, (s.y + d[2] * s.r) / 32),
						UDim2.fromScale(-tx, -ty),
						UDim2.fromScale(tx, ty)
					)
				)
			end
			p.Closed = true
		else
			for i = 1, #s.pts, 2 do
				table.insert(cps, Path2DControlPoint.new(UDim2.fromScale(s.pts[i] / 32, s.pts[i + 1] / 32)))
			end
			p.Closed = s.closed == true
		end
		p:SetControlPoints(cps)
		table.insert(out, p)
	end
	return out
end

-- =============================================================================================
-- Botón: kind = "primary" (ámbar), "panel" (oscuro) o "bar" (icono y texto, sin placa)
-- =============================================================================================

local Btn = W.class(W.Control)
M.Button = Btn

function Btn.new(c: any, kind: string, title: string, sub: string?, icon: string?)
	local self = setmetatable({}, Btn.__mt)
	W.Control._init(self)
	self.ctx = c
	self.kind = kind
	self.pressed = Signal.new()
	self.enabled = true
	self.selected = false
	self._hover = false
	self._fs, self._sfs = 40, 18
	self:set_mouse_filter(W.MOUSE_IGNORE)
	local body = new("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
	}, self.gui)
	self._scale_i = new("UIScale", {}, body)
	if kind ~= "bar" then
		self._plate = plate(self, body, 1)
	end
	if kind == "primary" then
		-- un destello que cruza el botón cada pocos segundos
		local clip = new("Frame", { BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.fromScale(1, 1), ZIndex = 3 }, body)
		self._sweep = new("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			Position = UDim2.fromScale(-1, 0),
			Size = UDim2.fromScale(0.3, 1),
			Visible = false,
		}, clip)
		new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}, self._sweep)
		self:_part(self._sweep, "BackgroundTransparency", 0.35)
		self._t = 0
		self:set_process(true)
	end
	local align = Enum.TextXAlignment.Left
	self._title = new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = F_HEAD,
		Text = Tr(title),
		TextXAlignment = align,
		AnchorPoint = Vector2.new(0, 0.5),
		ZIndex = 5,
	}, body)
	self._sub = new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = F_BODY,
		Text = Tr(sub or ""),
		TextXAlignment = align,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AnchorPoint = Vector2.new(0, 0.5),
		ZIndex = 5,
	}, body)
	if icon ~= nil then
		self._icon_box = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), ZIndex = 5 }, body)
		self._icon_paths = draw_icon(self._icon_box, icon, WHITE)
	end
	self._dot = new("Frame", {
		BackgroundColor3 = AMBER,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Rotation = 45,
		Visible = false,
		ZIndex = 7,
	}, body)
	-- esquinas ámbar (ratón encima o panel abierto); en la barra, una línea debajo
	self._marks = {}
	if kind == "bar" then
		self._marks[1] = new("Frame", { BackgroundColor3 = AMBER, AnchorPoint = Vector2.new(0.5, 1), ZIndex = 6 }, body)
	else
		for i = 1, 8 do
			self._marks[i] = new("Frame", { BackgroundColor3 = AMBER, ZIndex = 6 }, body)
		end
	end
	local hit = new("TextButton", {
		Name = "Hit",
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
	}, self.gui)
	self:_connect(hit.MouseEnter:Connect(function()
		self._hover = true
		self:_paint()
		if self.enabled and W.shot_hover ~= nil then
			W.shot_hover(self, true)
		end
		if self.enabled and W.button_sound ~= nil then
			W.button_sound("hover", self)
		end
	end))
	self:_connect(hit.MouseLeave:Connect(function()
		self._hover = false
		self:_paint()
		if W.shot_hover ~= nil then
			W.shot_hover(self, false)
		end
		tween(self._scale_i, 0.12, { Scale = 1 })
	end))
	self:_connect(hit.MouseButton1Down:Connect(function()
		if self.enabled then
			tween(self._scale_i, 0.07, { Scale = 0.965 })
		end
	end))
	self:_connect(hit.MouseButton1Up:Connect(function()
		tween(self._scale_i, 0.14, { Scale = 1 })
	end))
	self:_connect(hit.Activated:Connect(function(io: InputObject)
		-- (el botón de un panel ya abierto lo cierra: eso, al instante)
		if self.enabled and not self.selected and W.shot ~= nil and W.shot(self, io, function()
			if self.enabled then
				self.pressed:Fire()
			end
		end) then
			return
		end
		if self.enabled then
			self.ctx:sfx("click")
			self.pressed:Fire()
		end
	end))
	if kind == "bar" then
		self:_connect(self._title:GetPropertyChangedSignal("TextBounds"):Connect(function()
			self:_render()
		end))
	end
	self:_paint()
	return self
end

function Btn._paint(self)
	local on = self.enabled and (self._hover or self.selected)
	local ta = if self.enabled then 1 else 0.45
	local tc, sc = WHITE, GREY
	if self.kind == "primary" then
		self._plate.color(if self._hover then AMBER_HI else AMBER, 0.96, AMBER_HI, 1)
		tc, sc = INK, INK
	elseif self.kind == "panel" then
		self._plate.color(if on then STEEL_HI else STEEL, 0.78, LINE, if on then 0.9 else 0.5)
	elseif on then
		tc = AMBER_HI
	end
	self._title.TextColor3 = tc
	self._sub.TextColor3 = sc
	self:_part(self._title, "TextTransparency", ta)
	self:_part(self._sub, "TextTransparency", ta)
	for _, p in self._icon_paths or {} do
		p.Color3 = tc
	end
	for _, m in self._marks do
		self:_part(m, "BackgroundTransparency", if on then 1 else 0)
	end
	self:_part(self._dot, "BackgroundTransparency", 1)
end

--- (los scripts no pueden cambiar la transparencia de un Path2D: el icono aparece a mitad del fundido)
function Btn._propagate_alpha(self, parent_a: number)
	W.Control._propagate_alpha(self, parent_a)
	for _, p in self._icon_paths or {} do
		p.Visible = self._eff_a > 0.5
	end
end

function Btn.set_enabled(self, on: boolean)
	if on ~= self.enabled then
		self.enabled = on
		self:_paint()
	end
end

function Btn.set_selected(self, on: boolean)
	if on ~= self.selected then
		self.selected = on
		self:_paint()
	end
end

function Btn.set_sub(self, s: string)
	s = Tr(s)
	if self._sub.Text ~= s then
		self._sub.Text = s
	end
end

function Btn.set_dot(self, on: boolean)
	self._dot.Visible = on
end

--- Tamaño lógico y tamaños de letra (título, línea de abajo).
function Btn.set_dims(self, w: number, h: number, fs: number, sfs: number)
	self._fs, self._sfs = fs, sfs
	self:set_min_size(Vector2.new(w, h))
	self:_render()
end

function Btn._on_geometry(self)
	self:_render()
end

function Btn._restyle(self)
	self:_render()
end

function Btn._render(self)
	local w, h = self:px_size()
	if w <= 0 or h <= 0 then
		return
	end
	local s = UITheme.scale
	local fs, sfs = self._fs * s, self._sfs * s
	self._title.TextSize = math.min(100, fs)
	self._sub.TextSize = sfs
	if self.kind == "bar" then
		local ic = math.floor(fs * 1.12 + 0.5)
		local gap = math.floor(fs * 0.42)
		local tw = self._title.TextBounds.X
		if tw <= 0 then
			tw = #self._title.Text * fs * 0.42
		end
		local x = math.floor((w - ic - gap - tw) / 2)
		self._icon_box.Size = UDim2.fromOffset(ic, ic)
		self._icon_box.Position = UDim2.fromOffset(x, math.floor(h / 2))
		for _, p in self._icon_paths do
			p.Thickness = math.max(1.4, ic / 18)
		end
		self._title.Size = UDim2.fromOffset(tw + 4, h)
		self._title.Position = UDim2.fromOffset(x + ic + gap, math.floor(h / 2))
		self._dot.Size = UDim2.fromOffset(7 * s, 7 * s)
		self._dot.Position = UDim2.fromOffset(x + ic + gap + tw + 10 * s, h / 2 - fs * 0.26)
		self._marks[1].Size = UDim2.fromOffset(ic + gap + tw, math.max(2, 2 * s))
		self._marks[1].Position = UDim2.new(0.5, 0, 1, 0)
		return
	end
	self._plate.render(w, h, math.floor(h * 0.15))
	local pad = math.floor(h * 0.23)
	local both = self._sub.Text ~= ""
	self._title.Size = UDim2.fromOffset(w - pad * 2, h)
	self._title.Position = UDim2.fromOffset(pad, math.floor(h * (if both then 0.37 else 0.5)))
	self._sub.Size = UDim2.fromOffset(w - pad * 2, h * 0.4)
	self._sub.Position = UDim2.fromOffset(pad, math.floor(h * 0.73))
	self._dot.Size = UDim2.fromOffset(8 * s, 8 * s)
	self._dot.Position = UDim2.fromOffset(w - pad, pad)
	-- esquinas
	local o, l, th = math.floor(5 * s), math.floor(h * 0.24), math.max(1, math.floor(1.6 * s + 0.5))
	local x0, y0, x1, y1 = -o, -o, w + o, h + o
	local spec = {
		{ x0, y0, l, th }, { x0, y0, th, l },
		{ x1 - l, y0, l, th }, { x1 - th, y0, th, l },
		{ x0, y1 - th, l, th }, { x0, y1 - l, th, l },
		{ x1 - l, y1 - th, l, th }, { x1 - th, y1 - l, th, l },
	}
	for i, r in spec do
		self._marks[i].Position = UDim2.fromOffset(r[1], r[2])
		self._marks[i].Size = UDim2.fromOffset(r[3], r[4])
	end
end

function Btn._process(self, dt: number)
	if not self:is_visible_in_tree() then
		return
	end
	self._t = (self._t + dt) % 4.5
	local k = self._t / 0.9
	self._sweep.Visible = k < 1
	if k < 1 then
		self._sweep.Position = UDim2.fromScale(-0.3 + 1.3 * k, 0)
	end
end

-- =============================================================================================
-- Título y estrellas
-- =============================================================================================

-- El nombre del juego: para cambiarlo basta con estas dos mitades (blanca y ámbar). Solo letras lisas y una
-- raya fina, con un resplandor suave detrás (2026-12-24).
local NAME_A, NAME_B = "OVER", "WAR"

local Word = W.class(W.Control)

function Word.new()
	local self = setmetatable({}, Word.__mt)
	W.Control._init(self)
	self:set_mouse_filter(W.MOUSE_IGNORE)
	self._cap, self._one, self._t = 60, false, 0
	self._letters = {}
	local name = NAME_A .. NAME_B
	for i = 1, #name do
		local function label(z: number, col: Color3, alpha: number): any
			local l = new("TextLabel", {
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				FontFace = F_HEAD,
				Text = string.sub(name, i, i),
				TextSize = 100,
				TextColor3 = col,
				Size = UDim2.fromOffset(140, 150),
				ZIndex = z,
			}, self.gui)
			self:_part(l, "TextTransparency", alpha)
			return { l = l, k = new("UIScale", {}, l) }
		end
		-- (sin escala: solo mide lo que ocupa la letra)
		local ruler = new("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = F_HEAD,
			Text = string.sub(name, i, i),
			TextSize = 100,
			TextTransparency = 1,
			Size = UDim2.fromOffset(140, 150),
		}, self.gui)
		local e = {
			shade = label(2, Color3.fromRGB(4, 8, 13), 0),
			face = label(3, if i > #NAME_A then AMBER else WHITE, 0),
			ruler = ruler,
			x = 0,
		}
		self:_connect(ruler:GetPropertyChangedSignal("TextBounds"):Connect(function()
			self:_render()
		end))
		self._letters[i] = e
	end
	-- el resplandor: frío detrás de la mitad blanca, ámbar detrás de la otra; respira muy despacio
	self._glow = {}
	for i, col in { Color3.fromRGB(120, 176, 226), AMBER } do
		local g = new("ImageLabel", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Image = "rbxassetid://105030398601962", -- (arte/resplandor.png)
			ImageColor3 = col,
			ZIndex = 1,
		}, self.gui)
		self:_part(g, "ImageTransparency", 0)
		self._glow[i] = g
	end
	self._rule = new("Frame", { BackgroundColor3 = AMBER, ZIndex = 3 }, self.gui)
	self:_part(self._rule, "BackgroundTransparency", 0)
	self:set_process(true)
	return self
end

--- `cap`: alto de las mayúsculas (px lógicos) del diseño; `one`: pantalla pequeña.
function Word.set_dims(self, cap: number, one: boolean)
	self._cap, self._one = cap, one
	self:_render()
end

function Word._on_geometry(self)
	self:_render()
end

function Word._render(self)
	local s = UITheme.scale
	local cap = math.floor(self._cap * s * (if self._one then 1.12 else 1.5))
	-- Oswald: las mayúsculas miden 0,547 del alto de línea
	local k = cap / 54.7 * 0.92
	local x = 0
	for _, e in self._letters do
		local w = e.ruler.TextBounds.X * k
		if w <= 0 then
			w = cap * 0.62
		end
		e.x = x + w / 2
		x += w + cap * 0.09
		e.shade.k.Scale, e.face.k.Scale = k, k
	end
	self._px = cap
	-- (cada resplandor, centrado en su mitad y algo mayor que ella)
	local cut = self._letters[#NAME_A + 1].x - cap * 0.3
	for i, g in self._glow do
		local a, b = if i == 1 then 0 else cut, if i == 1 then cut else x
		g.Position = UDim2.fromOffset((a + b) / 2, cap * 0.52)
		g.Size = UDim2.fromOffset((b - a) * 1.9, cap * 3.1)
	end
	local h = math.max(2, math.floor(cap * 0.04))
	self._rule.Position = UDim2.fromOffset(1, math.floor(cap * (if self._one then 1.14 else 1.3)))
	self._rule.Size = UDim2.fromOffset(math.floor(cap * 0.9), h)
	self:_pose()
end

--- Al abrir el lobby las letras aparecen una tras otra subiendo un poco, y ahí se quedan.
function Word._pose(self)
	local cap = self._px or 60
	local t = self._t
	local n = #self._letters
	for i, e in self._letters do
		local f = math.clamp((t - 0.1 - (i - 1) * 0.05) / 0.4, 0, 1)
		local rest = (1 - f) ^ 3
		local y = cap * (0.5 + rest * 0.18)
		e.face.l.Position = UDim2.fromOffset(e.x, y)
		e.shade.l.Position = UDim2.fromOffset(e.x, y + cap * 0.035)
		self:_part(e.face.l, "TextTransparency", 1 - rest)
		self:_part(e.shade.l, "TextTransparency", (1 - rest) * 0.45)
	end
	self:_part(self._rule, "BackgroundTransparency", math.clamp((t - 0.3 - n * 0.05) / 0.4, 0, 1))
	self:_shine()
end

function Word._shine(self)
	local t = self._t
	local a = math.clamp((t - 0.35) / 0.9, 0, 1)
	for i, g in self._glow do
		self:_part(g, "ImageTransparency", a * ((if i == 1 then 0.34 else 0.36) + 0.07 * math.sin(t * 0.9 + i * 1.6)))
	end
end

function Word._process(self, dt: number)
	if not self:is_visible_in_tree() then
		return
	end
	self._t += math.min(dt, 0.1)
	if self._t > 2 then
		self:_shine()
	else
		self:_pose()
	end
end

local dots = (require("./Locale") :: any).num -- 12.345 en español, 12,345 en los demás

local Stars = W.class(W.Control)

function Stars.new(c: any)
	local self = setmetatable({}, Stars.__mt)
	W.Control._init(self)
	self:set_mouse_filter(W.MOUSE_IGNORE)
	self.ctx = c
	self._shown = 0
	self._fs = 34
	self._num = new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = F_HEAD,
		Text = "",
		TextColor3 = WHITE,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromScale(1, 1),
	}, self.gui)
	self:_part(self._num, "TextTransparency", 1)
	self._star = new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = UITheme.icon("star") or "",
		ImageColor3 = AMBER_HI,
		AnchorPoint = Vector2.new(1, 0.5),
	}, self.gui)
	self:_part(self._star, "ImageTransparency", 1)
	self:set_visible(false)
	return self
end

--- El contador sube hasta el saldo de estrellas de la sesión.
function Stars.step(self, dt: number)
	local s = self.ctx.session
	local inv = if s ~= nil then s.inventory else nil
	local ready = inv ~= nil and inv.loaded == true
	if ready ~= self.visible then
		self:set_visible(ready)
	end
	if not ready then
		return
	end
	local want = tonumber(inv.stars) or 0
	local d = want - self._shown
	self._shown = if math.abs(d) < 1 then want else self._shown + d * math.min(1, dt * 5)
	local txt = dots(self._shown)
	local k = UITheme.scale
	local fs = self._fs * k
	if txt ~= self._num.Text or self._num.TextSize ~= fs then
		self._num.Text = txt
		self._num.TextSize = fs
		local ic = fs * 0.72
		self._star.Size = UDim2.fromOffset(ic, ic)
		self._star.Position = UDim2.new(1, -(self._num.TextBounds.X + fs * 0.3), 0.5, 0)
	end
end

-- =============================================================================================
-- Estilo de los paneles (los botones y paneles del kit, rectos y oscuros)
-- =============================================================================================

function M.glass(p: any)
	p.radius = 2
	p:set_tint(UITheme.rgba(0.045, 0.07, 0.095, 0.86))
	p:set_border(UITheme.c(LINE, 0.45))
	p:set_sheen(false)
	p:set_accent(AMBER, 3)
	p:_restyle()
end

--- Un botón del kit, recto: "main" (ámbar), "card" (oscuro) o "chip" (elegido = ámbar).
function M.square(b: any, kind: string)
	local F, C = UITheme.flat, UITheme.c
	local mh = if kind == "chip" then 10.0 else 18.0
	local st
	if kind == "main" then
		st = {
			normal = F(AMBER, 2, UITheme.CLEAR, 0, mh, 8.0),
			hover = F(AMBER_HI, 2, UITheme.CLEAR, 0, mh, 8.0),
			pressed = F(C(AMBER, 0.75), 2, UITheme.CLEAR, 0, mh, 8.0),
			disabled = F(C(LINE, 0.2), 2, C(LINE, 0.3), 1, mh, 8.0),
		}
	else
		st = {
			normal = F(C(LINE, 0.1), 2, C(LINE, 0.35), 1, mh, 6.0),
			hover = F(C(LINE, 0.2), 2, C(AMBER, 0.85), 1, mh, 6.0),
			pressed = F(C(AMBER, 0.24), 2, AMBER, 1, mh, 6.0),
			disabled = F(C(LINE, 0.05), 2, C(LINE, 0.18), 1, mh, 6.0),
		}
	end
	st.hover_pressed = st.pressed
	for k, v in st do
		b:add_theme_stylebox_override(k, v)
	end
	b:_refresh_state()
end

--- Cabecera de un panel: título y botón de cerrar.
function M.header(t: any, text: string): any
	local head = UITheme.hbox(10)
	local title = UITheme.label(text, 17, 800, UITheme.TEXT, 2)
	title.size_flags_horizontal = W.EXPAND_FILL
	title.size_flags_vertical = W.SHRINK_CENTER
	head:add_child(title)
	local close = UITheme.button("", "GhostButton", "close", 36.0)
	close.expand_icon = true
	close.icon_alignment = W.ALIGN_CENTER
	close:add_theme_constant_override("icon_max_width", UITheme.tap(14, 18))
	close:add_theme_stylebox_override("normal", UITheme.empty_box(8, 8))
	close:add_theme_stylebox_override("hover", UITheme.flat(UITheme.FILL, 2, UITheme.CLEAR, 0, 8, 8))
	close:set_min_size(Vector2.new(UITheme.tap(40, 48), UITheme.tap(36)))
	close.pressed:Connect(function()
		M.show(t, nil)
	end)
	head:add_child(close)
	return head
end

-- =============================================================================================
-- Fondo: sombra a la izquierda (el menú se lee) y rejilla táctica muy tenue sobre el mapa
-- =============================================================================================

function M.build_backdrop(t: any)
	local dim = W.ColorRect.new(UITheme.rgba(0.01, 0.02, 0.035, 0.22))
	dim:set_mouse_filter(W.MOUSE_IGNORE)
	dim:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	t:add_child(dim)
	local g = new("Frame", { BackgroundColor3 = Color3.fromRGB(4, 8, 13) }, nil)
	new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.12),
			NumberSequenceKeypoint.new(0.45, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, g)
	local side = W.wrap(g)
	side:set_mouse_filter(W.MOUSE_IGNORE)
	side:_part(g, "BackgroundTransparency", 1)
	side:set_anchors(0, 0, 0.55, 1)
	t:add_child(side)
	local grid = W.Control.new()
	grid:set_mouse_filter(W.MOUSE_IGNORE)
	grid:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	for i = 1, 11 do
		local v = new("Frame", { BackgroundColor3 = LINE, Position = UDim2.fromScale(i / 12, 0), Size = UDim2.new(0, 1, 1, 0) }, grid.gui)
		grid:_part(v, "BackgroundTransparency", 0.1)
	end
	for i = 1, 6 do
		local h = new("Frame", { BackgroundColor3 = LINE, Position = UDim2.fromScale(0, i / 7), Size = UDim2.new(1, 0, 0, 1) }, grid.gui)
		grid:_part(h, "BackgroundTransparency", 0.1)
	end
	t:add_child(grid)
end

-- =============================================================================================
-- Montaje
-- =============================================================================================

function M.build(t: any)
	local c = t.ctx
	local m = W.Control.new()
	m:set_mouse_filter(W.MOUSE_IGNORE)
	m:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	t._menu = m
	t:add_child(m)
	t._panel_open = nil
	t._head = Word.new()
	m:add_child(t._head)
	t._stars = Stars.new(c)
	m:add_child(t._stars)
	m:add_child(t._greet)
	m:add_child(t:_build_my_card())

	t._b_online = Btn.new(c, "primary", "ONLINE", "Contra jugadores reales")
	t._b_online.pressed:Connect(function()
		M.toggle(t, "online")
	end)
	t._b_solo = Btn.new(c, "panel", "SOLITARIO", "Tú contra bots")
	t._b_solo.pressed:Connect(function()
		M.toggle(t, "solo")
	end)
	t._b_last = Btn.new(c, "panel", "ÚLTIMA PARTIDA", "")
	t._b_last.pressed:Connect(function()
		M.play_last(t)
	end)
	m:add_child(t._b_online)
	m:add_child(t._b_solo)
	m:add_child(t._b_last)

	-- debajo de la ficha: la recompensa diaria y lo que se pueda comprar ahora (M.extras)
	t._extras = {}
	for i, e in M.EXTRAS do
		local b = Btn.new(c, "panel", e.title, " ")
		b:set_visible(false)
		b.pressed:Connect(function()
			M.show(t, nil, true)
			if e.kind == "daily" then
				t.open_daily:Fire()
			else
				t.open_offer:Fire(e.kind)
			end
		end)
		m:add_child(b)
		t._extras[i] = b
	end

	-- la barra inferior
	local bar = W.Control.new()
	bar:set_mouse_filter(W.MOUSE_IGNORE)
	t._bar = bar
	local pl = plate(bar, bar.gui, 1)
	pl.color(STEEL, 0.8, LINE, 0.5)
	bar._on_geometry = function(self)
		local w, h = self:px_size()
		if w > 0 and h > 0 then
			pl.render(w, h, math.floor(h * 0.16))
		end
	end
	m:add_child(bar)
	local function item(title: string, icon: string, fn: () -> ()): any
		local b = Btn.new(c, "bar", title, nil, icon)
		b.pressed:Connect(fn)
		bar:add_child(b)
		return b
	end
	t._i_store = item("TIENDA", "store", function()
		M.show(t, nil, true)
		t.open_store:Fire()
	end)
	t._i_crates = item("CAJAS", "crate", function()
		M.show(t, nil, true)
		t.open_crates:Fire()
	end)
	t._i_arsenal = item("ARSENAL", "arsenal", function()
		M.show(t, nil, true)
		t.open_arsenal:Fire()
	end)
	t._i_friends = item("AMIGOS", "friends", function()
		if t._party.state ~= nil then
			M.toggle(t, "party")
		else
			pcall(function()
				SocialService:PromptGameInvite(Players.LocalPlayer)
			end)
		end
	end)
	t._bar_items = { t._i_store, t._i_crates, t._i_arsenal, t._i_friends }

	-- (los paneles, por encima del menú)
	for _, p in { t._dock, t._solo_panel, t._queue } do
		t:remove_child(p)
		t:add_child(p)
	end
	M.glass(t._dock)
	M.glass(t._solo_panel)
	M.glass(t._queue)
	t._dock:set_visible(false)
	M.tick(t)
end

-- =============================================================================================
-- Los botones de debajo de la ficha
-- =============================================================================================

M.EXTRAS = {
	{ kind = "daily", title = "RECOMPENSA DIARIA" },
	{ kind = "starter", title = "PACK DE INICIACIÓN" },
	{ kind = "vip", title = "PASE VIP" },
	{ kind = "club", title = "PASE SEMANAL" },
}

local function clock(s: number): string
	local n = math.max(0, math.ceil(s))
	return string.format("%d:%02d:%02d", n // 3600, n // 60 % 60, n % 60)
end

--- La línea de debajo de cada botón y si lleva punto; nil si no se enseña (solo se nombra lo que está a la venta).
local function extra(t: any, kind: string): (string?, boolean?)
	local s = t.ctx.session
	local inv = if s ~= nil then s.inventory else nil
	if inv == nil or inv.loaded ~= true then
		return nil
	end
	if kind == "daily" then
		local d = s:daily()
		if d == nil then
			return nil
		end
		return if d.ready then "Lista para recoger" else "La siguiente, en " .. clock(d.ends_at - os.clock()), d.ready
	elseif kind == "starter" then
		local st = inv.starter
		if type(st) ~= "table" or not UICtx.data("OnSale").get("starter") then
			return nil
		end
		local left = if st.ends_at ~= nil then st.ends_at - os.clock() else 1
		if left <= 0 then
			return nil
		end
		return if st.ends_at ~= nil then "Termina en " .. clock(left) else "Una vez por cuenta", st.ends_at == nil
	elseif kind == "vip" then
		return if s.vip then "Activo" elseif UICtx.data("OnSale").get("vip") then "Más estrellas y diseños" else nil, false
	end
	-- (a quien lo tiene, siempre lo que le queda)
	local Club = UICtx.data("Club")
	local left = s:club_left()
	return if left > 0 then Club.left_text(left) elseif Club.exists() then "Una caja cada día" else nil, false
end

--- ¿Tiene alguna caja suya sin abrir (del pase, de la recompensa diaria o comprada)?
function M.has_crates(t: any): boolean
	local s = t.ctx.session
	if s == nil or type(s.credits) ~= "table" or s.inventory.crates_allowed ~= true then
		return false
	end
	local Crates = UICtx.data("Crates")
	for _, c in Crates.LIST do
		if (tonumber(s.credits[Crates.credit(c)]) or 0) > 0 then
			return true
		end
	end
	return false
end

--- Los coloca uno debajo de otro; se quitan si un panel abierto llega hasta ellos.
function M.place_extras(t: any)
	local z = t._extra_zone
	if z == nil then
		return
	end
	local free = not t.ctx:mp_waiting() and (t._panel_open == nil or (not t.ctx.compact and t._zone.x + t._zone.w + 12.0 < z.x))
	local y = z.y
	for i, b in t._extras do
		local sub, dot = nil, false
		if free then
			sub, dot = extra(t, M.EXTRAS[i].kind)
		end
		if b.visible ~= (sub ~= nil) then
			b:set_visible(sub ~= nil)
		end
		if sub ~= nil then
			b:set_sub(sub)
			b:set_dot(dot == true)
			local key = string.format("%d,%d,%d,%d", z.x, y, z.w, z.h)
			if b._at ~= key then
				b._at = key
				b:set_offsets(z.x, y, z.x + z.w, y + z.h)
				b:set_dims(z.w, z.h, z.fs, z.sfs)
			end
			y += z.h + z.gap
		end
	end
end

-- =============================================================================================
-- Paneles
-- =============================================================================================

local function panel_node(t: any, name: string?): any
	return if name == "online" then t._dock
		elseif name == "solo" then t._solo_panel
		else nil
end

function M.toggle(t: any, name: string)
	M.show(t, if t._panel_open == name then nil else name)
end

function M.show(t: any, name: string?, quiet: boolean?)
	if t._panel_open == name then
		return
	end
	t._panel_open = name
	t._solo_open = name == "solo"
	for _, k in { "online", "solo" } do
		panel_node(t, k):set_visible(k == name)
	end
	-- (la sala de amigos es otra pantalla: el menú se quita mientras)
	t._menu:set_visible(name ~= "party")
	t._room:set_open(name == "party")
	t._b_online:set_selected(name == "online")
	t._b_solo:set_selected(name == "solo")
	t._i_friends:set_selected(name == "party")
	-- (móvil: el panel ocupa el sitio de las estrellas)
	local corner = if name ~= nil and t.ctx.compact then 0.0 else 1.0
	t._stars:set_modulate_a(corner)
	t._greet:set_modulate_a(corner)
	t._my_card:set_visible(corner > 0.0 and not t.ctx:mp_waiting())
	M.place_panels(t)
	M.place_extras(t)
	local n = panel_node(t, name)
	if n ~= nil then
		W.pop_in(n, 0.0, 0.97, 0.22)
	end
	if not quiet then
		t.ctx:sfx(if name ~= nil then "open" else "close", -6.0)
	end
end

local function place(n: any, x: number, y: number, bottom: number, top: number)
	local m = n:get_combined_minimum_size()
	local w, h = m.X, m.Y
	-- (nunca por debajo de la barra: sube lo que haga falta)
	local yy = math.max(top, math.min(y, bottom - h))
	if n._lobby_x == x and n._lobby_y == yy and n._lobby_h == h and n._lobby_w == w then
		return
	end
	n._lobby_x, n._lobby_y, n._lobby_w, n._lobby_h = x, yy, w, h
	n:set_anchors(0, 0, 0, 0)
	n.grow_horizontal = W.GROW_END
	n.grow_vertical = W.GROW_END
	n:set_offsets(x, yy, x, yy)
	n:reset_size()
end

function M.place_panels(t: any)
	local z = t._zone
	if z == nil then
		return
	end
	for _, k in { "online", "solo" } do
		place(panel_node(t, k), z.x, z.y, z.bottom, z.top)
	end
	-- (en la sala de espera no hay barra inferior: el panel y las fichas llegan hasta abajo)
	local floor = t.ctx.vp.Y - t.ctx.insets.w - (if t.ctx.compact then 16.0 else 34.0)
	local room = t._cards_room.visible
	place(t._queue, z.menu_x, if room then z.room_y else z.menu_y, floor, z.top)
	local qx = z.menu_x + math.max(t._queue:get_combined_minimum_size().X, 0.0) + (if t.ctx.compact then 12.0 else 28.0)
	t._cards_room:place(qx, z.room_y, math.min(z.right - qx, 1240.0), floor - z.room_y)
end

-- =============================================================================================
-- Colocación (px lógicos; el diseño está medido a 1600 x 900)
-- =============================================================================================

function M.layout(t: any)
	local ctx = t.ctx
	local vp, ins, compact = ctx.vp, ctx.insets, ctx.compact
	local top_bar = ctx.airship_bar.Max.Y
	local credits_h = if compact then 14.0 else 24.0
	local k = if compact then 1.0 else math.clamp(math.min(vp.X / 1600.0, vp.Y / 900.0), 0.6, 1.25)
	local mx = if compact then 20.0 else 82.0 * k
	local x = ins.x + mx
	local right = vp.X - ins.z - mx
	if not compact and ctx.reserved_top_left.Max.Y > top_bar + 20.0 then
		-- el chat está abierto arriba a la izquierda: el menú va a su lado
		x = math.max(x, ctx.reserved_top_left.Max.X + 24.0)
	end
	local bar_h = if compact then 44.0 else 80.0 * k
	local bar_top = vp.Y - ins.w - credits_h - bar_h
	local y0 = math.max(top_bar + (if compact then 6.0 else 16.0), ins.y + (if compact then 0.0 else 74.0 * k))
	local cap, head_h, bw, bh, gap
	if compact then
		cap = 24.0
		head_h = cap * 1.3 + 12.0
		gap = 8.0
		bw = math.clamp(vp.X * 0.3, 190.0, 260.0)
		bh = math.clamp((bar_top - y0 - head_h - gap * 3.0) / 3.0, 38.0, 64.0)
	else
		-- título 2,62 x 72 + aire 44 + tres botones de 102 con 22 entre ellos
		local need = 72.0 * 2.62 + 44.0 + 350.0
		k = math.min(k, (bar_top - y0 - 26.0) / need)
		cap = 72.0 * k
		head_h = cap * 2.62 + 44.0 * k
		gap = 22.0 * k
		bw, bh = 404.0 * k, 102.0 * k
	end
	t._head:set_offsets(x, y0, x + bw, y0 + head_h * 0.8)
	t._head:set_dims(cap, compact)
	local my = y0 + head_h
	for i, b in { t._b_online, t._b_solo, t._b_last } do
		local y = my + (i - 1) * (bh + gap)
		b:set_offsets(x, y, x + bw, y + bh)
		b:set_dims(bw, bh, bh * 0.42, math.max(12.0, bh * 0.2))
	end
	-- estrellas y saludo
	local sh = if compact then 26.0 else 44.0 * k
	t._stars._fs = sh
	t._stars:set_offsets(right - 260.0, y0, right, y0 + sh)
	t._greet:set_font_size(if compact then 11 else 13)
	t._greet:set_alignment(W.ALIGN_RIGHT)
	t._greet:set_offsets(right - 400.0, y0 + sh + 6.0, right, y0 + sh + 24.0)
	-- la ficha propia, debajo
	local cw = if compact then 176.0 else 320.0 * k
	local cy = y0 + sh + (if compact then 28.0 else 34.0)
	t._my_card:set_offsets(right - cw, cy, right, cy + math.floor(cw / 4.0))
	local ey = cy + math.floor(cw / 4.0) + (if compact then 10.0 else 18.0 * k)
	local eh = if compact then 37.0 else 62.0 * k
	t._extra_zone = {
		x = right - cw,
		y = ey,
		w = cw,
		h = eh,
		gap = if compact then 6.0 else 12.0 * k,
		fs = if compact then 15.0 else 24.0 * k,
		sfs = if compact then 12.0 else math.max(13.0, 17.0 * k),
	}
	-- barra inferior
	local bl = ins.x + mx
	local bar_w = right - bl
	t._bar:set_offsets(bl, bar_top, right, bar_top + bar_h)
	local inner = math.min(bar_w * 0.94, 1080.0)
	local iw = inner / #t._bar_items
	for i, b in t._bar_items do
		local ix = (bar_w - inner) * 0.5 + (i - 1) * iw
		b:set_offsets(ix, 0, ix + iw, bar_h)
		b:set_dims(iw, bar_h, if compact then 21.0 else 34.0 * k, 12.0)
	end
	-- la zona de los paneles, a la derecha del menú
	local px = x + bw + (if compact then 14.0 else 34.0 * k)
	local pw = math.clamp(right - px, 240.0, 560.0)
	t._zone = {
		x = px,
		y = if compact then y0 else my,
		w = pw,
		menu_x = x,
		right = right,
		menu_y = my,
		room_y = if compact then y0 else math.max(top_bar + 18.0, ins.y + 18.0),
		-- (móvil: el panel puede subir junto a los botones de arriba si no los pisa)
		top = if compact and px >= ctx.airship_bar.Max.X - 8.0 then ins.y + 6.0 else y0,
		bottom = bar_top - 8.0,
	}
	t._party.place = Vector2.new(px, t._zone.y)
	local pad = if compact then 12.0 else 20.0
	for _, p in { t._dock, t._solo_panel } do
		p:set_min_size(Vector2.new(pw, 0))
		p:set_padding(pad, if compact then 8.0 else 16.0, pad, if compact then 10.0 else 18.0)
	end
	t._queue:set_min_size(Vector2.new(if compact then 250.0 else math.max(bw, 360.0), 0))
	t._q_players:set_min_size(Vector2.new(if compact then 200.0 else 300.0, 0))
	-- (móvil: el panel de espera estrecho deja sitio a las fichas)
	t._queue:set_padding(if compact then 14.0 else 26.0, if compact then 12.0 else 22.0, if compact then 14.0 else 26.0, if compact then 12.0 else 22.0)
	t._q_icon:set_visible(not compact)
	t._q_title:set_font_size(if compact then 13 else 18)
	t._q_teams:set_min_size(Vector2.new(if compact then 200.0 else 300.0, 0))
	t._q_teams:set_font_size(if compact then 11 else 13)
	for _, b in { t._q_any, t._q_vote, t._q_leave, t._q_card } do
		b:set_font_size(if compact then 12 else 15)
	end
	local inner_w = pw - pad * 2.0
	t._diff_desc:set_min_size(Vector2.new(inner_w, 0))
	M.place_panels(t)
	M.place_extras(t)
end

-- =============================================================================================
-- Última partida (ajuste "last_match": { kind = "solo", map, difficulty } | { kind = "public", mode })
-- =============================================================================================

local MODES = { ffa = "Todos contra todos", team = "Por equipos", world = "Mundo", country = "Por países", ranked = "Clasificatoria" }
for _, n in { 2, 3, 5, 10, 15 } do
	MODES["prov" .. n] = "Por equipos"
end

function M.last(t: any): any
	local l = t.ctx:setting("last_match", nil)
	if type(l) ~= "table" then
		return nil
	end
	if l.kind == "solo" or (l.kind == "public" and MODES[l.mode] ~= nil) then
		return l
	end
	return nil
end

--- `map`: el que se pidió (nil: cualquiera).
function M.remember_public(t: any, mode: any, map: string?)
	if MODES[mode] == nil then
		return
	end
	t.ctx:set_setting("last_match", { kind = "public", mode = mode, map = map or "any" })
	t.ctx:_save_now() -- (el teletransporte puede llegar antes que el guardado normal)
end

function M.play_last(t: any)
	local l = M.last(t)
	if l == nil then
		return
	end
	if l.kind == "solo" then
		local id = UIMaps.valid(l.map)
		t.ctx:set_setting("map_id", id)
		t:set_map_name(UIMaps.name_of(id))
		t:set_difficulty(math.clamp(math.floor(tonumber(l.difficulty) or 1), 0, 2))
		t:set_solo_mode(if type(l.mode) == "number" then l.mode else 0)
		t.play_solo:Fire(t.difficulty)
		return
	end
	M.show(t, "online", true)
	local size = tonumber(string.match(tostring(l.mode), "^prov(%d+)$"))
	if size ~= nil then
		t:set_prov_size(size)
	end
	if l.mode == "ranked" then
		for _, card in t._cards do
			if card.mode == "ranked" and not card.btn.disabled then
				t:ask("ranked")
			end
		end
	elseif l.mode ~= "team" then
		-- ("world": la de antes, solo en el mapa del mundo)
		local map = if l.mode == "world" then "world" else l.map
		t:ask(if l.mode == "world" then "ffa" else l.mode, if type(map) == "string" and map ~= "any" and UIMaps.get(map) ~= nil then map else nil)
	end
end

-- =============================================================================================
-- Refresco (cada 0,25 s) y entrada
-- =============================================================================================

function M.tick(t: any)
	local l = M.last(t)
	t._b_last:set_enabled(l ~= nil and not t._building)
	t._b_last:set_sub(
		if l == nil then "Aún no has jugado ninguna"
			elseif l.kind == "solo" then string.format(
				(if l.mode == nil or l.mode == 0 then "Solitario" elseif l.mode == -1 then "Por países" else "Por equipos") .. " · %s · %s",
				M.map_name(UIMaps.name_of(l.map)),
				M.DIFFS[math.clamp(math.floor(tonumber(l.difficulty) or 1), 0, 2)]
			)
			elseif l.map == nil or l.map == "any" then "Online · " .. MODES[l.mode]
			else "Online · "
				.. (if l.mode ~= "ffa" and l.mode ~= "world" then MODES[l.mode] .. " · " else "")
				.. M.map_name(UIMaps.name_of(l.map))
	)
	-- (el punto de TIENDA: lo destacado de hoy aún no se ha visto; el de CAJAS: tiene alguna suya sin abrir)
	t._i_store:set_dot(t.ctx:setting("store_day", 0) ~= os.time() // 86400)
	t._i_crates:set_dot(M.has_crates(t))
	local ps = if t._party ~= nil then t._party.state else nil
	t._i_friends:set_dot(ps ~= nil and type(ps.invites) == "table" and #ps.invites > 0)
	if t._panel_open == "party" and t._party.state == nil then
		M.show(t, nil, true)
	end
	M.place_panels(t)
	M.place_extras(t)
end

--- La entrada: el mapa aparece y el menú entra desde la izquierda.
function M.intro(t: any)
	W.slide_in(t._head, Vector2.new(-30, 0), 0.35, 0.6)
	for i, b in { t._b_online, t._b_solo, t._b_last } do
		W.slide_in(b, Vector2.new(-46, 0), 0.5 + i * 0.09, 0.55)
	end
	W.slide_in(t._bar, Vector2.new(0, 40), 0.85, 0.55)
	t._stars._shown = 0
end

return M
