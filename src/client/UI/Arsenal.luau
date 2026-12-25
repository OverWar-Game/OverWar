--!nonstrict
-- El Arsenal (2026-12-24; Data/Arsenal): lo que se desbloquea para siempre, con estrellas o con Robux.
--   en grande    la pieza elegida en 3D, que gira (o, con "VER EN COMBATE", lo que hace en la partida)
--   a la derecha qué es, en una frase y dos datos, y cómo se consigue
--   abajo        las ocho piezas
-- Se abre desde el lobby, desde la barra de la partida (con la pieza que se tocó) y desde el resultado.
-- Señal: closed. UIRoot llama a frame() cada fotograma y a tick() cada segundo mientras está abierto.

local Tr = (require("./Locale") :: any).t
local W = require("./Widgets")
local UITheme = require("./UITheme")
local UICtx = require("./UICtx")
local Kit = require("./ShopKit")
local Models = require("./Models")
local ArsenalDemo = require("./ArsenalDemo")
local Prices = require("./Prices")

local Arsenal = W.class(W.Control)

Arsenal.WAIT_S = 20
Arsenal.KIND = { nuke = "MISSILE", structure = "STRUCTURE", call = "SUPPORT", boost = "PERMANENT BOOST" }

local px, new = Kit.px, Kit.new
local rgb = Color3.fromRGB
local CENTER = Enum.TextXAlignment.Center
local CENTER_H = Enum.HorizontalAlignment.Center

local function data(): any
	return UICtx.data("Arsenal")
end

--- La pieza con la que se abre: la pedida; si no, la primera que le llega con sus estrellas; si no, la primera
--- que no tiene.
function Arsenal.pick(inv: any, focus: string?): string
	if focus ~= nil and data().item(focus) ~= nil then
		return focus
	end
	local first = nil
	for _, it in data().ITEMS do
		if not (inv.unlocks or {})[it.key] then
			if it.stars ~= nil and (inv.stars or 0) >= it.stars then
				return it.key
			end
			first = first or it.key
		end
	end
	return first or data().ITEMS[1].key
end

local function wrap(l: any): any
	l.TextWrapped = true
	l.TextTruncate = Enum.TextTruncate.None
	l.TextYAlignment = Enum.TextYAlignment.Top
	return l
end

function Arsenal.new(c: any)
	local self = setmetatable({}, Arsenal.__mt)
	Kit.screen(self, c, "ARSENAL")
	self._sel = data().ITEMS[1].key
	self._seen = {}
	-- la pieza en grande
	local s: any = {}
	self._show = s
	s.box = Kit.box(self.body)
	s.plate = Kit.plate(s.box, 1)
	s.plate.color(rgb(19, 29, 39), 1, Kit.LINE, 0.45)
	s.glow = new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = "rbxassetid://105030398601962",
		ImageTransparency = 0.55,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		ZIndex = 3,
	}, s.box)
	s.stage = Kit.box(s.box, { ZIndex = 4 })
	s.demo_box = Kit.box(s.box, { ClipsDescendants = true, ZIndex = 5, Visible = false })
	s.flash = new("Frame", { BackgroundColor3 = Kit.WHITE, BackgroundTransparency = 1, ZIndex = 8 }, s.box)
	s.toggle = Kit.button(c, s.box, "dark", 9)
	s.toggle.press = function()
		self:_demo(self._demo_on ~= true)
	end
	-- qué es y cómo se consigue
	local i: any = {}
	self._info = i
	i.box = Kit.box(self.body)
	i.kind = Kit.text(i.box, "", 16, Kit.AMBER_HI, { FontFace = Kit.HEAD })
	i.name = Kit.text(i.box, "", 44, Kit.WHITE, { FontFace = Kit.HEAD })
	i.plain = wrap(Kit.text(i.box, "", 20, rgb(206, 215, 223)))
	i.facts = {}
	for k = 1, 2 do
		local f: any = { box = Kit.box(i.box) }
		f.plate = Kit.plate(f.box, 1)
		f.plate.color(rgb(26, 39, 51), 1, Kit.LINE, 0.4)
		f.text = Kit.text(f.box, "", 19, Kit.WHITE, { FontFace = Kit.HEAD, TextXAlignment = CENTER, Size = UDim2.fromScale(1, 1), ZIndex = 5 })
		i.facts[k] = f
	end
	i.bar = new("Frame", { BackgroundColor3 = rgb(35, 50, 64) }, i.box)
	i.bar_fill = new("Frame", { BackgroundColor3 = Kit.AMBER }, i.bar)
	i.note = Kit.text(i.box, "", 16, Kit.GREY, { TextXAlignment = CENTER })
	i.stars = Kit.button(c, i.box, "gold", 3)
	i.stars.press = function()
		self:_buy_stars()
	end
	i.robux = Kit.button(c, i.box, "dark", 3)
	i.robux.press = function()
		self:_buy_robux()
	end
	-- las ocho piezas
	self._cells = {}
	for n, it in data().ITEMS do
		local b = new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(1, 1, 1) }, self.body)
		new("UICorner", { CornerRadius = UDim.new(0, 3) }, b)
		local cell: any = { gui = b, it = it }
		cell.tint = new("UIGradient", { Rotation = 90 }, b)
		cell.stroke = new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		cell.view_box = Kit.box(b, { ZIndex = 1 })
		cell.name = Kit.text(b, it.title, 17, Kit.WHITE, { FontFace = Kit.HEAD, TextXAlignment = CENTER, ZIndex = 2 })
		cell.row = Kit.box(b, { ZIndex = 2 })
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = CENTER_H,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 5),
		}, cell.row)
		cell.icon = Kit.icon(cell.row, "star", Kit.AMBER_HI, { LayoutOrder = 1 })
		cell.line = Kit.text(cell.row, "", 16, Kit.WHITE, { LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.XY, TextTruncate = Enum.TextTruncate.None })
		b.MouseEnter:Connect(function()
			cell.hover = true
			self:_paint_cell(cell)
		end)
		b.MouseLeave:Connect(function()
			cell.hover = false
			self:_paint_cell(cell)
		end)
		b.Activated:Connect(function()
			c:sfx("tab")
			self:_select(it.key)
			if not self._seen[it.key] then
				self._seen[it.key] = true
				Kit.report(self, "arsenal_view", it.key)
			end
		end)
		self._cells[n] = cell
	end
	game:GetService("MarketplaceService").PromptProductPurchaseFinished:Connect(function(_u, _id, bought)
		local p = self._pending
		if p ~= nil and p.how == "robux" then
			if not bought then
				self._pending = nil
			end
			self:_refresh()
		end
	end)
	Prices.changed:Connect(function()
		self:_refresh()
	end)
	return self
end

function Arsenal.bind(self, s: any)
	if s == nil or self._bound == s then
		return
	end
	self._bound = s
	s.inventory_changed:Connect(function()
		self:_refresh()
	end)
	s.unlock_result:Connect(function(key: string, ok: boolean, reason: string?)
		local p = self._pending
		if ok or p == nil or p.key ~= key or p.how ~= "stars" then
			return -- (si va bien, sigue el inventario y llega `unlocked`)
		end
		self._pending = nil
		self.ctx:sfx("deny")
		self._say = if reason == "not enough" then "Not enough Stars." else "It couldn't be bought. Nothing was spent."
		self:_refresh()
	end)
	s.unlocked:Connect(function(key: string)
		if self._pending ~= nil and self._pending.key == key then
			self._pending = nil
		end
		if self.is_open then
			self.ctx:sfx("unlock")
			self:_select(key)
			local f = self._show.flash
			f.BackgroundTransparency = 0.3
			Kit.tween(f, 0.7, { BackgroundTransparency = 1 })
		end
	end)
end

function Arsenal._paint_cell(self, cell: any)
	local on = cell.it.key == self._sel
	local base = rgb(19, 29, 39)
	local top = if on then rgb(48, 58, 62) elseif cell.hover then rgb(34, 49, 63) else rgb(25, 37, 49)
	cell.tint.Color = ColorSequence.new(top, base)
	cell.stroke.Color = if on then Kit.AMBER_HI elseif cell.hover then Kit.WHITE else Kit.LINE
	cell.stroke.Transparency = if on then 0 elseif cell.hover then 0.2 else 0.65
	cell.stroke.Thickness = if on then 2 else 1
end

--- 12000 → "12K" (sin sitio para más en las piezas de abajo)
local function short(n: number): string
	return if n >= 10000 then string.format("%dK", n // 1000) else Kit.num(n)
end

function Arsenal._refresh(self)
	if not self.is_open then
		return
	end
	Kit.stars(self)
	local inv = Kit.inv(self)
	for _, c in self._cells do
		local it = c.it
		local has = inv.unlocks[it.key] == true
		c.icon.Visible = not has
		c.icon.Image = UITheme.icon(if it.stars ~= nil then "star" else "robux") or ""
		c.icon.ImageColor3 = if it.stars ~= nil then Kit.AMBER_HI else Kit.WHITE
		Kit.set(c.line, if has then "YOURS" elseif it.stars ~= nil then short(it.stars) else Kit.num(Prices.robux(it.product)))
		c.line.TextColor3 = if has then Kit.GREEN else Kit.WHITE
		self:_paint_cell(c)
	end
	local it = data().item(self._sel)
	local i = self._info
	Kit.set(i.kind, Arsenal.KIND[it.kind] or "")
	Kit.set(i.name, it.title)
	Kit.set(i.plain, it.plain)
	for k, f in i.facts do
		Kit.set(f.text, it.facts[k])
	end
	self:_place_facts()
	local has = inv.unlocks[it.key] == true
	local stars = inv.stars or 0
	local p = Prices.robux(it.product)
	local pr = UICtx.data("Products")[it.product]
	local on_sale = pr ~= nil and pr.id ~= 0
	local lacks = it.stars ~= nil and not has and stars < it.stars
	i.bar.Visible = lacks
	if lacks then
		i.bar_fill.Size = UDim2.fromScale(math.clamp(stars / it.stars, 0, 1), 1)
	end
	i.stars.gui.Visible = has or it.stars ~= nil
	i.robux.gui.Visible = not has
	if has then
		i.stars.set("YOURS", { icon = "check", own = true, kind = "dark", on = false, sub = "Ready in every match" })
	elseif self._pending ~= nil then
		i.stars.set("One moment…", { on = false })
		i.robux.set(Kit.num(p), { icon = "robux", on = false })
	else
		if it.stars ~= nil then
			if lacks then
				i.stars.set(Kit.num(it.stars), { icon = "star", icon_color = Kit.AMBER_HI, on = false, sub = string.format("You need %s more", Kit.num(it.stars - stars)) })
			elseif Kit.asked(self, it.key) then
				i.stars.set("CONFIRM PURCHASE", { kind = "gold", sub = Kit.num(it.stars) .. " ★" })
			else
				i.stars.set(Kit.num(it.stars), { icon = "star", kind = "gold" })
			end
		end
		i.robux.set(Kit.num(p), { icon = "robux", on = on_sale, sub = if on_sale then nil else "Coming soon" })
	end
	Kit.set(i.note, self._say or "")
	i.note.TextColor3 = Kit.RED
	self:_place_buttons(has or it.stars ~= nil, not has)
end

--- Los dos datos, justo debajo de la frase (de una a tres líneas).
function Arsenal._place_facts(self)
	local i = self._info
	if i.w == nil then
		return
	end
	local fw, fh = math.floor((i.w - px(12)) / 2), px(if self._compact then 40 else 52)
	local y = i.plain_y + math.min(i.plain.TextBounds.Y, i.plain.Size.Y.Offset) + px(if self._compact then 8 else 20)
	for k, f in i.facts do
		Kit.place(f.box, (k - 1) * (fw + px(12)), y, fw, fh)
		f.plate.render(fw, fh, px(10))
	end
end

--- Los botones, abajo del todo: uno a lo ancho o los dos en fila.
function Arsenal._place_buttons(self, stars: boolean, robux: boolean)
	local i = self._info
	if i.w == nil then
		return
	end
	local bh = px(if self._compact then 56 else 66)
	local gap = px(12)
	local y = i.h - bh
	if stars and robux then
		local w1 = math.floor((i.w - gap) * 0.58)
		i.stars.place(0, y, w1, bh, 26)
		i.robux.place(w1 + gap, y, i.w - w1 - gap, bh, 26)
	else
		(if stars then i.stars else i.robux).place(0, y, i.w, bh, 26)
	end
	Kit.place(i.bar, 0, y - px(14), i.w, px(5))
	Kit.place(i.note, 0, y - px(40), i.w, px(22))
end

--- La pieza en 3D de la elegida.
function Arsenal._model(self)
	local s = self._show
	if s.view ~= nil and s.view_key == self._sel then
		return
	end
	if s.view ~= nil then
		s.view.destroy()
	end
	s.view_key = self._sel
	s.view = Models.view(s.stage, self._sel, 1)
	if s.w ~= nil then
		s.view.fit(s.w / s.h, self._sel ~= "stars2x")
	end
	self._t = 0
	local col = data().item(self._sel).color[1]
	s.glow.ImageColor3 = Color3.fromHex(string.format("%06X", col)):Lerp(rgb(120, 140, 160), 0.35)
end

function Arsenal._demo(self, on: boolean)
	local s = self._show
	if s.demo ~= nil then
		s.demo:destroy()
		s.demo = nil
	end
	self._demo_on = on
	s.demo_box.Visible = on
	s.toggle.set(if on then "SEE THE MODEL" else "SEE IT IN COMBAT", { icon = if on then "eye" else "play" })
	if on and s.dw ~= nil then
		s.demo = ArsenalDemo.new(s.demo_box, data().item(self._sel), Vector2.new(s.dw, s.dh), s.dh / 190, 0)
	end
end

function Arsenal._select(self, key: string)
	self._sel = key
	self._say, self._ask = nil, nil
	self:_model()
	self:_demo(self._demo_on == true)
	self:_refresh()
end

function Arsenal._buy_stars(self)
	local it, s = data().item(self._sel), self.ctx.session
	local inv = Kit.inv(self)
	if s == nil or it.stars == nil or self._pending ~= nil or inv.unlocks[it.key] then
		return
	end
	self._say = nil
	if Kit.ask(self, it.key) then
		if s:buy_unlock(it.key) then
			Kit.report(self, "arsenal_click", it.key, "stars")
			self._pending = { key = it.key, how = "stars", at = os.clock() }
		else
			self._say = "Couldn't reach the server. Try again in a moment."
		end
	end
	self:_refresh()
end

function Arsenal._buy_robux(self)
	local it = data().item(self._sel)
	local pr = UICtx.data("Products")[it.product]
	if pr == nil or pr.id == 0 or self._pending ~= nil then
		return
	end
	Kit.report(self, "arsenal_click", it.key, "robux")
	self._say = nil
	self._pending = { key = it.key, how = "robux", at = os.clock() }
	local ok = pcall(function()
		game:GetService("MarketplaceService"):PromptProductPurchase(game:GetService("Players").LocalPlayer, pr.id)
	end)
	if not ok then
		self._pending = nil
		self._say = "Purchases aren't available right now."
	end
	self:_refresh()
end

--- `focus`: la pieza que se enseña; `from`: desde dónde ("title" / "match" / "locked" / "over" / "offer").
function Arsenal.open(self, focus: string?, from: string?)
	self._pending, self._ask, self._say = nil, nil, nil
	if not self.is_open then
		table.clear(self._seen)
		Prices.fetch()
		ArsenalDemo.preload()
		Kit.show(self)
		Kit.report(self, "arsenal_shop", from or "title")
	end
	self._demo_on = false
	self._sel = Arsenal.pick(Kit.inv(self), focus)
	self:_model()
	self:apply_layout()
end

function Arsenal.close(self)
	Kit.hide(self)
	self:_demo(false)
end

function Arsenal.frame(self, delta: number?)
	local s = self._show
	if s.demo ~= nil then
		s.demo:step(os.clock())
	elseif s.view ~= nil then
		self._t = (self._t or 0) + (delta or 0)
		-- (las estrellas se balancean: de canto no se verían)
		s.view.spin(if self._sel == "stars2x" then math.sin(self._t * 0.9) * 32 else self._t * 22)
	end
end

function Arsenal.tick(self)
	local p = self._pending
	if p ~= nil and os.clock() - p.at > (if p.how == "robux" then 180 else Arsenal.WAIT_S) then
		self._pending = nil
		self:_refresh()
	end
end

function Arsenal.apply_layout(self)
	local w, h, compact = Kit.layout(self)
	self._compact = compact
	local gap = px(16)
	local ch = px(if compact then 112 else 146)
	local top = h - ch - gap
	-- la pieza en grande
	local s = self._show
	local sw = math.floor(w * 0.55)
	Kit.place(s.box, 0, 0, sw, top)
	s.plate.render(sw, math.floor(top), px(18))
	s.glow.Size = UDim2.fromOffset(math.floor(top * 1.5), math.floor(top * 1.1))
	local m = px(16)
	s.w, s.h = sw - m * 2, top - m * 2
	Kit.place(s.stage, m, m, s.w, s.h)
	if s.view ~= nil then
		s.view.fit(s.w / s.h, self._sel ~= "stars2x")
	end
	Kit.place(s.flash, px(2), px(18), sw - px(4), top - px(36))
	s.dw, s.dh = sw - px(4), math.floor(top - px(36))
	Kit.place(s.demo_box, px(2), px(18), s.dw, s.dh)
	local tw, th = px(214), px(38)
	s.toggle.place(sw - tw - px(26), top - th - px(26), tw, th, 16)
	-- qué es
	local i = self._info
	local x = sw + px(if compact then 22 else 34)
	i.w, i.h = w - x, top
	Kit.place(i.box, x, 0, i.w, i.h)
	Kit.size(i.kind)
	Kit.size(i.name, if compact then 36 else 46)
	Kit.size(i.plain, if compact then 18 else 24)
	Kit.size(i.note)
	local y = px(if compact then 0 else 10)
	Kit.place(i.kind, 0, y, i.w, px(22))
	y += px(24)
	local nh = px(if compact then 44 else 58)
	Kit.place(i.name, 0, y, i.w, nh)
	y += nh + px(6)
	local plh = px((if compact then 18 else 24) * 1.2 * 3.2)
	Kit.place(i.plain, 0, y, i.w, plh)
	i.plain_y = y
	for _, f in i.facts do
		Kit.size(f.text, if compact then 17 else 21)
	end
	-- las piezas
	local n = #self._cells
	local cg = px(10)
	local cw = math.floor((w - cg * (n - 1)) / n)
	for k, c in self._cells do
		Kit.place(c.gui, (k - 1) * (cw + cg), h - ch, cw, ch)
		local vh = ch - px(51)
		Kit.place(c.view_box, px(6), px(5), cw - px(12), vh)
		if c.view == nil then
			c.view = Models.view(c.view_box, c.it.key, 1)
		end
		c.view.fit((cw - px(12)) / vh)
		Kit.size(c.name)
		Kit.size(c.line)
		Kit.place(c.name, px(4), ch - px(47), cw - px(8), px(22))
		Kit.place(c.row, 0, ch - px(25), cw, px(20))
		c.icon.Size = UDim2.fromOffset(px(15), px(15))
	end
	self:_demo(self._demo_on == true)
	self:_refresh()
end

return Arsenal
