--!nonstrict
-- Las piezas comunes de la Tienda, el Arsenal y las Cajas (2026-12-24): pantallas enteras con el estilo del
-- lobby (acero oscuro, líneas finas, ámbar). Todo son instancias sueltas colocadas en píxeles; Kit.u es lo que
-- mide una unidad de diseño (pantalla de 1280 x 720; en móviles, de 1000 x 500, para que se lea).
--   Kit.screen(self, ctx, título)   prepara `self` (un W.Control): fondo, cabecera con las estrellas y cerrar
--   Kit.show(self) / Kit.hide(self) / Kit.layout(self) -> x, y, w, h del cuerpo (en píxeles, dentro de self.body)
--   Kit.text / plate / button / price / tabs / grid / fx

local Locale = require("./Locale") :: any
local Tr = Locale.t
local TweenService = game:GetService("TweenService")
local UITheme = require("./UITheme")
local W = require("./Widgets")
local UICtx = require("./UICtx")
local LobbyMenu = require("./LobbyMenu")
local Signal = UITheme.core("Signal")

local Kit = {}

local rgb = Color3.fromRGB
Kit.AMBER = rgb(222, 170, 72)
Kit.AMBER_HI = rgb(240, 194, 104)
Kit.STEEL = rgb(17, 27, 37)
Kit.STEEL_HI = rgb(32, 47, 61)
Kit.LINE = rgb(126, 146, 162)
Kit.WHITE = rgb(240, 243, 246)
Kit.GREY = rgb(164, 178, 190)
Kit.INK = rgb(20, 25, 31)
Kit.GREEN = rgb(128, 214, 150)
Kit.RED = rgb(240, 110, 96)
Kit.HEAD = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
Kit.BODY = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
Kit.u = 1
Kit.MIN_TS = 11 -- la letra más pequeña (px): por debajo no se lee en un móvil

local L, R, CENTER = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextXAlignment.Center

function Kit.px(n: number): number
	return math.floor(n * Kit.u + 0.5)
end
local px = Kit.px

function Kit.new(class: string, props: { [string]: any }, parent: Instance?): any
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
local new = Kit.new

function Kit.box(parent: Instance, props: { [string]: any }?): any
	local f = new("Frame", { BackgroundTransparency = 1 }, nil)
	for k, v in props or {} do
		f[k] = v
	end
	f.Parent = parent
	return f
end

function Kit.place(g: any, x: number, y: number, w: number, h: number)
	g.Position = UDim2.fromOffset(math.floor(x), math.floor(y))
	g.Size = UDim2.fromOffset(math.floor(w), math.floor(h))
end

function Kit.tween(i: Instance, t: number, props: { [string]: any }, style: any?, dir: any?): Tween
	local tw = TweenService:Create(i, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

Kit.num = Locale.num -- 12.345 en español, 12,345 en los demás

--- Un texto (en el idioma del jugador). `size` en unidades de diseño: Kit.size(l) la aplica al colocar.
function Kit.text(parent: Instance, text: string, size: number, color: Color3, props: { [string]: any }?): any
	local l = new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = Kit.BODY,
		Text = Tr(text),
		TextColor3 = color,
		TextXAlignment = L,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, nil)
	for k, v in props or {} do
		l[k] = v
	end
	l:SetAttribute("fs", size)
	l.TextSize = math.max(Kit.MIN_TS, px(size))
	l.Parent = parent
	return l
end

function Kit.set(l: any, text: string)
	local t = Tr(text)
	if l.Text ~= t then
		l.Text = t
	end
end

function Kit.size(l: any, size: number?)
	if size ~= nil then
		l:SetAttribute("fs", size)
	end
	l.TextSize = math.max(Kit.MIN_TS, px(l:GetAttribute("fs")))
end

--- (LobbyMenu.plate anota sus transparencias en un nodo del kit: aquí se ponen tal cual)
local bare = {
	_part = function(_, inst: any, prop: string, a: number)
		inst[prop] = 1 - a
	end,
}
--- Una placa del lobby: .color(relleno, alfa, línea, alfa) · .render(w, h, corte)
function Kit.plate(parent: Instance, z: number): any
	return LobbyMenu.plate(bare, parent, z)
end

function Kit.icon(parent: Instance, name: string, color: Color3?, props: { [string]: any }?): any
	local i = new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = UITheme.icon(name) or "",
		ImageColor3 = color or Kit.WHITE,
		ScaleType = Enum.ScaleType.Fit,
	}, nil)
	for k, v in props or {} do
		i[k] = v
	end
	i.Parent = parent
	return i
end

-- =============================================================================================
-- Botón: una placa con [icono] texto y, debajo, una línea pequeña. kind: "gold" | "dark"
-- =============================================================================================

function Kit.button(ctx: any, parent: Instance, kind: string, z: number): any
	local b = { kind = kind, on = true, hover = false, press = nil :: any }
	b.gui = new("TextButton", { BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = z }, parent)
	local body = Kit.box(b.gui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1) })
	local scale = new("UIScale", {}, body)
	local plate = Kit.plate(body, 1)
	local row = Kit.box(body, { Size = UDim2.fromScale(1, 1), ZIndex = 5 })
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, row)
	b.icon = Kit.icon(row, "star", Kit.INK, { LayoutOrder = 1, Visible = false })
	b.label = Kit.text(row, "", 24, Kit.INK, {
		FontFace = Kit.HEAD,
		AutomaticSize = Enum.AutomaticSize.XY,
		TextTruncate = Enum.TextTruncate.None,
		LayoutOrder = 2,
	})
	b.sub = Kit.text(body, "", 13, Kit.GREY, { TextXAlignment = CENTER, ZIndex = 5, Visible = false })
	function b.paint()
		local gold = b.kind == "gold"
		local c, sc
		if gold and b.on then
			plate.color(if b.hover then Kit.AMBER_HI else Kit.AMBER, 1, Kit.AMBER_HI, 1)
			c, sc = Kit.INK, Kit.INK
		else
			local hi = b.on and b.hover
			plate.color(if hi then Kit.STEEL_HI else rgb(24, 36, 48), 1, if hi then Kit.AMBER else Kit.LINE, if b.on then 0.8 else 0.35)
			c, sc = if b.on then Kit.WHITE else Kit.GREY, Kit.GREY
		end
		b.label.TextColor3 = c
		b.sub.TextColor3 = sc
		b.icon.ImageColor3 = if gold and b.on then Kit.INK elseif b.icon_color ~= nil and b.on then b.icon_color else c
		if b.own then
			b.label.TextColor3, b.icon.ImageColor3 = Kit.GREEN, Kit.GREEN
		end
	end
	--- text; opts: { icon?, icon_color?, sub?, on?, kind?, own? (ya es suyo: en verde) }
	function b.set(text: string, o: any?)
		o = o or {}
		Kit.set(b.label, text)
		b.icon.Visible = o.icon ~= nil
		if o.icon ~= nil then
			b.icon.Image = UITheme.icon(o.icon) or ""
		end
		b.icon_color = o.icon_color
		b.sub.Visible = o.sub ~= nil
		Kit.set(b.sub, o.sub or "")
		b.on = o.on ~= false
		b.own = o.own == true
		b.kind = o.kind or b.kind
		if b.w ~= nil then
			b.place(b.x, b.y, b.w, b.h, b.fs)
		end
		b.paint()
	end
	--- en píxeles; `fs`: tamaño de letra en unidades de diseño
	function b.place(x: number, y: number, w: number, h: number, fs: number?)
		b.x, b.y, b.w, b.h, b.fs = x, y, w, h, fs or b.fs or 24
		Kit.place(b.gui, x, y, w, h)
		plate.render(math.floor(w), math.floor(h), math.min(px(12), h * 0.3))
		Kit.size(b.label, b.fs)
		b.icon.Size = UDim2.fromOffset(px(b.fs * 0.92), px(b.fs * 0.92))
		if b.sub.Visible then
			Kit.size(b.sub, math.max(11, b.fs * 0.52))
			local sh = px(math.max(11, b.fs * 0.52) * 1.25)
			local th = px(b.fs * 1.2)
			local top = math.floor((h - th - sh) / 2)
			row.Position = UDim2.fromOffset(0, top)
			row.Size = UDim2.new(1, 0, 0, th)
			b.sub.Position = UDim2.fromOffset(4, top + th - px(1))
			b.sub.Size = UDim2.new(1, -8, 0, sh)
		else
			row.Position = UDim2.new()
			row.Size = UDim2.fromScale(1, 1)
		end
	end
	b.gui.MouseEnter:Connect(function()
		b.hover = true
		b.paint()
	end)
	b.gui.MouseLeave:Connect(function()
		b.hover = false
		b.paint()
		Kit.tween(scale, 0.12, { Scale = 1 })
	end)
	b.gui.MouseButton1Down:Connect(function()
		if b.on then
			Kit.tween(scale, 0.07, { Scale = 0.965 })
		end
	end)
	b.gui.MouseButton1Up:Connect(function()
		Kit.tween(scale, 0.14, { Scale = 1 })
	end)
	local function go()
		if not b.on then
			ctx:sfx("deny", -6.0)
		elseif b.press ~= nil then
			ctx:sfx("click")
			b.press()
		end
	end
	b.gui.Activated:Connect(go)
	--- En táctiles, un botón pequeño se pulsa también un poco por fuera de lo que se ve.
	function b.reach()
		local side = UITheme.tap(0, 44 * UITheme.scale)
		if side <= 0 then
			return
		end
		local hit = new("TextButton", {
			Name = "Dedo",
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 9,
		}, b.gui)
		new("UISizeConstraint", { MinSize = Vector2.new(side, side) }, hit)
		hit.Activated:Connect(go)
	end
	b.paint()
	return b
end

-- =============================================================================================
-- Pestañas: texto con una línea ámbar debajo de la elegida
-- =============================================================================================

function Kit.tabs(ctx: any, parent: Instance, names: { string }, on_pick: (number) -> ()): any
	local t = { sel = 1, list = {} }
	t.gui = Kit.box(parent)
	t.bar = new("Frame", { BackgroundColor3 = Kit.AMBER, ZIndex = 3 }, t.gui)
	local function paint()
		for i, b in t.list do
			b.TextColor3 = if i == t.sel then Kit.WHITE elseif b:GetAttribute("hover") then Kit.AMBER_HI else Kit.GREY
		end
	end
	local function bar(quick: boolean?)
		local b = t.list[t.sel]
		local goal = {
			Position = UDim2.fromOffset(b.Position.X.Offset + px(10), t.h - px(3)),
			Size = UDim2.fromOffset(b.Size.X.Offset - px(20), px(3)),
		}
		if t.tween ~= nil then
			t.tween:Cancel()
			t.tween = nil
		end
		if quick then
			t.bar.Position, t.bar.Size = goal.Position, goal.Size
		else
			t.tween = Kit.tween(t.bar, 0.18, goal)
		end
	end
	for i, n in names do
		local b = new("TextButton", {
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			FontFace = Kit.HEAD,
			Text = Tr(n),
			ZIndex = 2,
		}, t.gui)
		b.MouseEnter:Connect(function()
			b:SetAttribute("hover", true)
			paint()
		end)
		b.MouseLeave:Connect(function()
			b:SetAttribute("hover", nil)
			paint()
		end)
		b.Activated:Connect(function()
			if t.sel ~= i then
				ctx:sfx("tab")
				t.pick(i)
				on_pick(i)
			end
		end)
		-- (la letra puede llegar después de colocarlas)
		b:GetPropertyChangedSignal("TextBounds"):Connect(function()
			local a = t.last
			if a ~= nil and not t.busy and math.abs(b.TextBounds.X - (t.widths[i] or 0)) > 1 then
				t.place(a[1], a[2], a[3], a[4], a[5])
			end
		end)
		t.list[i] = b
	end
	function t.pick(i: number)
		t.sel = i
		paint()
		if t.h ~= nil then
			bar()
		end
	end
	--- Las coloca desde (x, y) y dice dónde acaban.
	function t.place(x: number, y: number, h: number, fs: number, room: number): number
		t.h = h
		t.last, t.busy = { x, y, h, fs, room }, true
		local widths, total = {}, 0
		t.widths = widths
		for i, b in t.list do
			b.TextSize = math.max(10, px(fs))
			widths[i] = b.TextBounds.X
			total += widths[i]
		end
		local pad = math.min(px(30), (room - total) / #t.list)
		local at = 0
		for i, b in t.list do
			Kit.place(b, at, 0, widths[i] + pad, h)
			at += math.floor(widths[i] + pad)
		end
		Kit.place(t.gui, x, y, at, h)
		t.busy = false
		bar(true)
		paint()
		return x + at
	end
	return t
end

-- =============================================================================================
-- Rejilla: solo existen las casillas que se ven (las banderas son más de 250)
-- =============================================================================================

--- `make(b)` llena un TextButton vacío y devuelve su casilla; `fill(casilla, cosa, w, h)` le pone una cosa;
--- `pick(cosa)` al tocarla.
function Kit.grid(parent: Instance, make: (any) -> any, fill: (any, any, number, number) -> (), pick: (any) -> ()): any
	local g = { items = {}, cells = {}, cols = 1, cw = 10, ch = 10, gap = 4 }
	g.sf = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarImageColor3 = Kit.AMBER,
		ScrollBarImageTransparency = 0.25,
		VerticalScrollBarInset = Enum.ScrollBarInset.None,
	}, parent)
	local function cell(slot: number): any
		local c = g.cells[slot]
		if c == nil then
			local b = new("TextButton", { BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, g.sf)
			c = make(b)
			c.gui = b
			b.Activated:Connect(function()
				if c.item ~= nil then
					pick(c.item)
				end
			end)
			g.cells[slot] = c
		end
		return c
	end
	--- `all`: las repinta aunque no hayan cambiado de sitio
	function g.update(all: boolean?)
		local step = g.ch + g.gap
		local rows = math.ceil(g.sf.Size.Y.Offset / step) + 1
		local pool = rows * g.cols
		local first = math.max(0, math.floor((g.sf.CanvasPosition.Y - g.m) / step)) * g.cols
		for s = 1, math.max(pool, #g.cells) do
			local i = first + (s - 1 - first) % pool + 1
			local it = if s <= pool then g.items[i] else nil
			if it == nil then
				local c = g.cells[s]
				if c ~= nil then
					c.gui.Visible = false
					c.item, c.at = nil, nil
				end
			else
				local c = cell(s)
				if all or c.item ~= it or c.at ~= i then
					c.item, c.at = it, i
					c.gui.Visible = true
					Kit.place(c.gui, g.m + ((i - 1) % g.cols) * (g.cw + g.gap), g.m + ((i - 1) // g.cols) * step, g.cw, g.ch)
					fill(c, it, g.cw, g.ch)
				end
			end
		end
	end
	function g.set(items: { any }, keep: boolean?)
		g.items = items
		g.sf.CanvasSize = UDim2.fromOffset(0, math.ceil(#items / g.cols) * (g.ch + g.gap) + g.m)
		if not keep then
			g.sf.CanvasPosition = Vector2.zero
		end
		g.update(true)
	end
	--- `target`: ancho deseado de cada casilla; `tall(ancho)`: su alto
	function g.place(x: number, y: number, w: number, h: number, target: number, gap: number, tall: (number) -> number)
		-- (un margen: el borde de la elegida no se corta)
		g.m = px(3)
		g.sf.ScrollBarThickness = px(5)
		Kit.place(g.sf, x - g.m, y - g.m, w + g.m, h + g.m)
		local room = w - g.m - px(12)
		g.gap = gap
		g.cols = math.max(1, math.floor((room + gap) / (target + gap)))
		g.cw = math.floor((room - gap * (g.cols - 1)) / g.cols)
		g.ch = math.floor(tall(g.cw))
	end
	g.m = 2
	g.sf:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		g.update()
	end)
	return g
end

-- =============================================================================================
-- La pantalla
-- =============================================================================================

function Kit.screen(self: any, c: any, title: string)
	W.Control._init(self)
	self.ctx = c
	self.closed = Signal.new()
	self.is_open = false
	self:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	self:set_mouse_filter(W.MOUSE_STOP)
	self:set_visible(false)
	-- el fondo: acero oscuro con la cuadrícula de un mapa táctico
	self.bg = new("TextButton", {
		Name = "Fondo",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
	}, self.gui)
	new("UIGradient", {
		Rotation = 65,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(22, 33, 44)),
			ColorSequenceKeypoint.new(0.5, rgb(13, 21, 29)),
			ColorSequenceKeypoint.new(1, rgb(8, 13, 19)),
		}),
	}, self.bg)
	self._lines = {}
	self.page = Kit.box(self.gui, { Name = "Pagina", Size = UDim2.fromScale(1, 1), ZIndex = 2 })
	self.head = Kit.box(self.page, { Name = "Cabecera", ZIndex = 3 })
	self._mark = new("Frame", { BackgroundColor3 = Kit.AMBER }, self.head)
	self._title = Kit.text(self.head, title, 34, Kit.WHITE, { FontFace = Kit.HEAD, TextTruncate = Enum.TextTruncate.None })
	self._rule = new("Frame", { BackgroundColor3 = Kit.LINE, BackgroundTransparency = 0.75 }, self.head)
	-- las estrellas y cerrar
	self._wallet = Kit.box(self.head)
	self._wallet_plate = Kit.plate(self._wallet, 1)
	self._wallet_plate.color(Kit.STEEL, 1, Kit.LINE, 0.5)
	self._star = Kit.icon(self._wallet, "star", Kit.AMBER_HI, { ZIndex = 5 })
	self._stars = Kit.text(self._wallet, "0", 21, Kit.WHITE, { FontFace = Kit.HEAD, TextXAlignment = R, ZIndex = 5, TextTruncate = Enum.TextTruncate.None })
	local x = Kit.button(c, self.head, "dark", 2)
	x.label.Visible = false
	x.icon.Visible = true
	x.icon.Image = UITheme.icon("close") or ""
	x.press = function()
		self:close()
	end
	x.reach()
	self._x = x
	self.body = Kit.box(self.page, { Name = "Cuerpo", ZIndex = 2 })
	return self
end

--- El inventario del jugador (vacío hasta que llega).
function Kit.inv(self: any): any
	local s = self.ctx.session
	return if s ~= nil and s.inventory ~= nil then s.inventory else { owned = {}, equipped = {}, unlocks = {}, stars = 0 }
end

--- Las compras con estrellas se confirman con un segundo toque (unos segundos): ¿es ya el segundo?
function Kit.ask(self: any, key: string): boolean
	if Kit.asked(self, key) then
		self._ask = nil
		return true
	end
	self._ask = { key = key, till = os.clock() + 4 }
	task.delay(4.1, function()
		if self._ask ~= nil and os.clock() >= self._ask.till then
			self._ask = nil
			self:_refresh()
		end
	end)
	return false
end

function Kit.asked(self: any, key: string): boolean
	local a = self._ask
	return a ~= nil and a.key == key and os.clock() < a.till
end

function Kit.report(self: any, kind: string, a: any?, b: any?)
	local s = self.ctx.session
	if s ~= nil and type(s.report) == "function" then
		s:report(kind, a, b)
	end
end

function Kit.stars(self: any)
	Kit.set(self._stars, Kit.num(tonumber(Kit.inv(self).stars) or 0))
end

--- Coloca el fondo y la cabecera; devuelve el ancho y el alto del cuerpo (px) y si es una pantalla pequeña.
--- `self._head_x`: donde acaba el título; `self._head_r`: donde empiezan las estrellas (px, en la cabecera).
function Kit.layout(self: any): (number, number, boolean)
	local ctx = self.ctx
	local s = UITheme.scale
	local vw, vh = ctx.vp.X * s, ctx.vp.Y * s
	local a = ctx:clear_rect()
	local compact = ctx.compact == true
	local aw, ah = a.Width * s, a.Height * s
	Kit.u = if compact then math.min(aw / 920, ah / 460) else math.min(aw / 1240, ah / 690)
	-- la cuadrícula
	local step = px(64)
	local n = 0
	local function line(x: number, y: number, w: number, h: number)
		n += 1
		local l = self._lines[n]
		if l == nil then
			l = new("Frame", { BackgroundColor3 = Kit.LINE, BackgroundTransparency = 0.94, ZIndex = 2 }, self.bg)
			self._lines[n] = l
		end
		l.Visible = true
		Kit.place(l, x, y, w, h)
	end
	for x = step, vw, step do
		line(x, 0, 1, vh)
	end
	for y = step, vh, step do
		line(0, y, vw, 1)
	end
	for i = n + 1, #self._lines do
		self._lines[i].Visible = false
	end
	local pad = px(if compact then 16 else 30)
	local x0, y0 = a.Min.X * s + pad, a.Min.Y * s + px(if compact then 4 else 6)
	local w = aw - pad * 2
	local bs = px(if compact then 38 else 42)
	local xs = UITheme.tap(bs, 42 * s) -- cerrar: del tamaño de un dedo en táctiles
	local hh = math.max(px(if compact then 46 else 58), math.floor(xs) + 4)
	Kit.place(self.head, x0, y0, w, hh)
	Kit.place(self._mark, 0, hh * 0.24, px(4), hh * 0.5)
	Kit.size(self._title, if compact then 28 else 34)
	Kit.place(self._title, px(14), 0, px(300), hh)
	Kit.place(self._rule, 0, hh - 1, w, 1)
	local by = math.floor((hh - bs) / 2) - px(1)
	self._x.place(w - xs, math.floor((hh - xs) / 2) - px(1), xs, xs, if xs > bs then 24 else 17)
	self._x.label.Visible = false
	local ww = px(148)
	Kit.place(self._wallet, w - xs - px(10) - ww, by, ww, bs)
	self._wallet_plate.render(ww, bs, px(9))
	Kit.place(self._star, px(12), bs * 0.24, bs * 0.52, bs * 0.52)
	Kit.size(self._stars)
	Kit.place(self._stars, px(12), 0, ww - px(26), bs)
	self._head_h = hh
	self._head_x = px(14) + self._title.TextBounds.X
	self._head_r = w - xs - px(10) - ww
	local top = y0 + hh + px(if compact then 10 else 18)
	local h = (a.Max.Y * s) - top - px(if compact then 10 else 24)
	Kit.place(self.body, x0, top, w, h)
	return w, h, compact
end

function Kit.show(self: any)
	self.is_open = true
	self._gen = (self._gen or 0) + 1
	self:set_visible(true)
	self.page.Visible = true
	self.bg.BackgroundTransparency = 1
	Kit.tween(self.bg, 0.16, { BackgroundTransparency = 0 })
	self.page.Position = UDim2.fromOffset(0, px(26))
	Kit.tween(self.page, 0.26, { Position = UDim2.new() }, Enum.EasingStyle.Cubic)
	self.ctx:sfx("open")
end

function Kit.hide(self: any)
	if not self.is_open then
		return
	end
	self.is_open = false
	self.ctx:sfx("close")
	self.page.Visible = false
	local gen = self._gen
	Kit.tween(self.bg, 0.14, { BackgroundTransparency = 1 })
	task.delay(0.15, function()
		if self._gen == gen and not self.is_open then
			self:set_visible(false)
		end
	end)
	self.closed:Fire()
end

return Kit
