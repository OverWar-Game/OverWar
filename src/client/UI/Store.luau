--!nonstrict
-- La Tienda (2026-12-24): todo lo que se lleva puesto (Data/Catalog), en una sola pantalla.
--   DESTACADO    lo de hoy (cambia sola a medianoche UTC) y las puertas de las Cajas y el Arsenal
--   TERRITORIO · BANDERAS · FICHAS · LETREROS    a la izquierda, las cosas (dibujo, nombre y una línea: precio,
--                "tuyo" o "puesto"); a la derecha, cómo queda la elegida y qué hacer con ella: comprarla (con estrellas
--                o con Robux), ponerla o quitarla
-- Señales: closed, open_crates, open_arsenal.

local Tr = (require("./Locale") :: any).t
local UITheme = require("./UITheme")
local W = require("./Widgets")
local UICtx = require("./UICtx")
local Kit = require("./ShopKit")
local ItemArt = require("./ItemArt")
local Models = require("./Models")
local PlayerCard = require("./PlayerCard")
local Prices = require("./Prices")
local Signal = UITheme.core("Signal")

local Store = W.class(W.Control)

Store.TABS = { "TODAY", "TERRITORY", "FLAGS", "CARDS", "TITLES" }
Store.KINDS = { false, "skin", "flag", "card", "title" }
Store.KIND_NAME = {
	skin = "Territory background",
	flag = "Flag next to your name",
	card = "Player card background",
	title = "Player card title",
}
Store.WAIT_S = 20

local px, new = Kit.px, Kit.new
local rgb = Color3.fromRGB

function Store.day(): number
	return os.time() // UICtx.data("Catalog").DAY_S
end

local function rarity(it: any): any
	return UICtx.data("Catalog").RARITIES[it.rarity]
end

--- Cómo se gana jugando, en una línea.
local function earn(it: any): string
	if it.vip then
		return "VIP PASS"
	elseif it.club then
		return "WEEKLY PASS"
	elseif it.wins ~= nil then
		return if it.wins == 1 then "Win 1 online match" else string.format("Win %d online matches", it.wins)
	elseif it.played ~= nil then
		return string.format("Play %d online matches", it.played)
	end
	return string.format("Reach %s in Ranked", UICtx.data("Ranks").of(it.points).name)
end

--- "owned" | "worn" | "stars" | "robux" | "earn"
function Store._state(self, it: any): string
	local inv = Kit.inv(self)
	local s = self.ctx.session
	if inv.equipped[it.kind] == it.id or (it.kind == "card" and inv.equipped.card == nil and it.id == UICtx.data("Cards").DEFAULT) then
		return "worn"
	elseif UICtx.data("Catalog").has(it, inv.owned, if s ~= nil then s.record else nil) then
		return "owned"
	elseif it.stars ~= nil then
		return "stars"
	end
	return if it.product ~= nil then "robux" else "earn"
end

-- =============================================================================================
-- Una casilla: dibujo, nombre y una línea
-- =============================================================================================

local function make_cell(b: any, big: boolean?): any
	local c: any = { gui = b }
	b.BackgroundTransparency = 0
	b.BackgroundColor3 = Color3.new(1, 1, 1)
	new("UICorner", { CornerRadius = UDim.new(0, 3) }, b)
	c.tint = new("UIGradient", { Rotation = 90 }, b)
	c.stroke = new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 1 }, b)
	c.art = ItemArt.new(b, 1, big)
	c.strip = new("Frame", { ZIndex = 3 }, b)
	c.name = Kit.text(b, "", 17, Kit.WHITE, { FontFace = Kit.HEAD, ZIndex = 3 })
	c.icon = Kit.icon(b, "star", Kit.AMBER_HI, { ZIndex = 3 })
	c.line = Kit.text(b, "", 15, Kit.WHITE, { ZIndex = 3 })
	-- (a la derecha, lo que cuesta en Robux si también se vende así)
	c.icon2 = Kit.icon(b, "robux", Kit.GREY, { ZIndex = 3, Visible = false })
	c.line2 = Kit.text(b, "", 15, Kit.GREY, { ZIndex = 3, TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.None, Visible = false })
	b.MouseEnter:Connect(function()
		c.hover = true
		c.glow()
	end)
	b.MouseLeave:Connect(function()
		c.hover = false
		c.glow()
	end)
	function c.glow()
		if c.item == nil then
			return
		end
		local on = c.sel == true
		c.stroke.Color = if on then Kit.AMBER_HI elseif c.hover then Kit.WHITE else rarity(c.item).color
		c.stroke.Transparency = if on then 0 elseif c.hover then 0.2 else 0.6
		c.stroke.Thickness = if on then 2 else 1
	end
	return c
end

function Store._fill(self, c: any, it: any, w: number, h: number)
	c.item = it
	c.sel = self._tab > 1 and self._sel == it
	local col = rarity(it).color
	local base = rgb(19, 29, 39)
	c.tint.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, base:Lerp(col, 0.1)),
		ColorSequenceKeypoint.new(1, base:Lerp(col, 0.26)),
	})
	local pad = px(9)
	local ns, ls = 18, 16
	-- (el dibujo de un letrero ya es su nombre)
	local plain_cell = it.kind == "title"
	local text_h = (if plain_cell then px(4) else px(ns * 1.3)) + px(ls * 1.35) + px(8)
	local strip = px(3)
	local art_h = h - text_h - strip
	c.art.set(it)
	c.art.place(0, 0, w, art_h)
	c.strip.BackgroundColor3 = col
	Kit.place(c.strip, 0, art_h, w, strip)
	Kit.size(c.name, ns)
	Kit.size(c.line, ls)
	c.name.Visible = not plain_cell
	Kit.set(c.name, it.name)
	Kit.place(c.name, pad, art_h + strip + px(3), w - pad * 2, px(ns * 1.3))
	local st = self:_state(it)
	local icon, color, text = nil, Kit.WHITE, ""
	if st == "worn" then
		text, color = "EQUIPPED", Kit.AMBER_HI
	elseif st == "owned" then
		text, color = "YOURS", Kit.GREEN
	elseif st == "stars" then
		icon, text = "star", Kit.num(it.stars)
		color = if (Kit.inv(self).stars or 0) >= it.stars then Kit.WHITE else Kit.GREY
	elseif st == "robux" then
		icon, text = "robux", Kit.num(Prices.robux(it.product))
	else
		text, color = earn(it), Kit.GREY
	end
	local ly, lh = art_h + strip + px(3) + (if plain_cell then px(3) else px(ns * 1.3)), px(ls * 1.35)
	c.icon.Visible = icon ~= nil
	local lx = pad
	if icon ~= nil then
		c.icon.Image = UITheme.icon(icon) or ""
		c.icon.ImageColor3 = if icon == "star" then Kit.AMBER_HI else Kit.WHITE
		Kit.place(c.icon, pad, ly + (lh - px(ls)) // 2, px(ls), px(ls))
		lx = pad + px(ls) + px(5)
	end
	Kit.set(c.line, text)
	c.line.TextColor3 = color
	local both = st == "stars" and it.product ~= nil
	c.icon2.Visible, c.line2.Visible = both, both
	if both then
		local t = Kit.num(Prices.robux(it.product))
		Kit.size(c.line2, ls)
		Kit.set(c.line2, t)
		local tw = px(ls * 0.56) * #t
		Kit.place(c.line2, w - pad - tw, ly, tw, lh)
		Kit.place(c.icon2, w - pad - tw - px(ls) - px(4), ly + (lh - px(ls)) // 2, px(ls), px(ls))
	end
	Kit.place(c.line, lx, ly, w - lx - pad, lh)
	c.glow()
end

-- =============================================================================================

function Store.new(c: any)
	local self = setmetatable({}, Store.__mt)
	Kit.screen(self, c, "SHOP")
	self.open_crates = Signal.new()
	self.open_offer = Signal.new() -- ("vip" | "club")
	self.open_arsenal = Signal.new()
	self._tab = 1
	self._picked = {} -- clase → la cosa elegida
	self._sel = nil
	self._tabs = Kit.tabs(c, self.head, Store.TABS, function(i)
		self:_go(i)
	end)
	self:_build_featured()
	self:_build_list()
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

function Store.bind(self, s: any)
	if s == nil or self._bound == s then
		return
	end
	self._bound = s
	local function fresh()
		local p = self._pending
		if p ~= nil and Kit.inv(self).owned[p.id] then
			self._pending = nil
		end
		self:_refresh()
	end
	s.inventory_changed:Connect(fresh)
	s.record_changed:Connect(fresh)
	s.card_result:Connect(function(id: any, ok: boolean, reason: string?)
		local p = self._pending
		if p == nil or p.id ~= id then
			return
		end
		self._pending = nil
		if ok then
			self.ctx:sfx("unlock")
			self:_flash()
		else
			self.ctx:sfx("deny")
			self._say = if reason == "not enough" then "Not enough Stars." else "It couldn't be bought. Nothing was spent."
		end
		self:_refresh()
	end)
end

-- =============================================================================================
-- DESTACADO
-- =============================================================================================

--- Una puerta a otra pantalla: una placa con su pieza en 3D, el nombre y una línea.
local function door(self: any, parent: any, model: string, title: string, line: string, go: () -> ()): any
	local d: any = {}
	d.gui = new("TextButton", { BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, parent)
	d.plate = Kit.plate(d.gui, 1)
	d.view_box = Kit.box(d.gui, { ZIndex = 4 })
	d.view = Models.view(d.view_box, model, 1)
	d.title = Kit.text(d.gui, title, 26, Kit.WHITE, { FontFace = Kit.HEAD, ZIndex = 5 })
	d.line = Kit.text(d.gui, line, 15, Kit.GREY, { ZIndex = 5, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextTruncate = Enum.TextTruncate.None })
	local function paint(on: boolean)
		d.plate.color(if on then Kit.STEEL_HI else rgb(21, 32, 43), 1, if on then Kit.AMBER else Kit.LINE, if on then 1 else 0.5)
	end
	paint(false)
	d.gui.MouseEnter:Connect(function()
		paint(true)
	end)
	d.gui.MouseLeave:Connect(function()
		paint(false)
	end)
	d.gui.Activated:Connect(function()
		self.ctx:sfx("click")
		go()
	end)
	function d.place(x: number, y: number, w: number, h: number)
		Kit.place(d.gui, x, y, w, h)
		d.plate.render(math.floor(w), math.floor(h), px(14))
		local vw = math.min(h * 1.45, w * 0.46)
		Kit.place(d.view_box, w - vw - px(8), px(5), vw, h - px(10))
		d.view.fit(vw / (h - px(10)))
		local tw = w - vw - px(26)
		Kit.size(d.title)
		Kit.size(d.line)
		local th, lh = px(32), px(38)
		local top = (h - th - lh) / 2
		Kit.place(d.title, px(18), top, tw, th)
		Kit.place(d.line, px(18), top + th, tw, lh)
	end
	return d
end

function Store._build_featured(self)
	local f = Kit.box(self.body, { Name = "Destacado", Size = UDim2.fromScale(1, 1) })
	self._feat = f
	local hero: any = {}
	self._hero = hero
	hero.gui = new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Kit.STEEL }, f)
	new("UICorner", { CornerRadius = UDim.new(0, 4) }, hero.gui)
	hero.stroke = new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 2 }, hero.gui)
	hero.scene = ItemArt.scene(hero.gui, 1)
	new("UICorner", { CornerRadius = UDim.new(0, 4) }, hero.scene.frame)
	hero.shade = new("Frame", { BackgroundColor3 = Color3.new(), Size = UDim2.fromScale(1, 1), ZIndex = 2 }, hero.gui)
	new("UICorner", { CornerRadius = UDim.new(0, 4) }, hero.shade)
	new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(0.22, 1),
			NumberSequenceKeypoint.new(0.55, 1),
			NumberSequenceKeypoint.new(1, 0.08),
		}),
	}, hero.shade)
	hero.top = Kit.text(hero.gui, "TODAY'S PICK", 17, Kit.AMBER_HI, { FontFace = Kit.HEAD, ZIndex = 3 })
	hero.clock = Kit.text(hero.gui, "", 16, Kit.WHITE, { ZIndex = 3, TextXAlignment = Enum.TextXAlignment.Right })
	hero.rar = Kit.text(hero.gui, "", 16, Kit.WHITE, { ZIndex = 3 })
	hero.name = Kit.text(hero.gui, "", 40, Kit.WHITE, { FontFace = Kit.HEAD, ZIndex = 3 })
	hero.btn = Kit.button(self.ctx, hero.gui, "gold", 4)
	local function go()
		self:_look(self._today[1])
	end
	hero.btn.press = go
	hero.gui.Activated:Connect(function()
		self.ctx:sfx("click")
		go()
	end)
	self._cards4 = {}
	for i = 1, 4 do
		local b = new("TextButton", { Text = "", AutoButtonColor = false }, f)
		local c = make_cell(b, true)
		b.Activated:Connect(function()
			self.ctx:sfx("click")
			self:_look(c.item)
		end)
		self._cards4[i] = c
	end
	self._doors = {
		door(self, f, "crate_elite", "CRATES", "Backgrounds, flags, cards and titles. Never a duplicate.", function()
			self.open_crates:Fire()
		end),
		door(self, f, "railgun", "ARSENAL", "New weapons for your matches.", function()
			self.open_arsenal:Fire()
		end),
	}
end

function Store._layout_featured(self, w: number, h: number, compact: boolean)
	local gap = px(14)
	local dh = px(if compact then 92 else 128)
	local top = h - dh - gap
	local hw = math.floor(w * 0.55)
	local hero = self._hero
	Kit.place(hero.gui, 0, 0, hw, top)
	hero.scene.place(0, 0, hw, top)
	local pad = px(18)
	for _, l in { hero.top, hero.clock, hero.rar, hero.name } do
		Kit.size(l)
	end
	Kit.place(hero.top, pad, px(10), hw / 2, px(24))
	Kit.place(hero.clock, hw / 2, px(10), hw / 2 - pad, px(24))
	local bw, bh = px(210), px(54)
	Kit.place(hero.name, pad, top - px(60), hw - bw - pad * 3, px(50))
	Kit.place(hero.rar, pad, top - px(82), hw - bw - pad * 3, px(22))
	hero.btn.place(hw - bw - pad, top - bh - pad, bw, bh, 25)
	local x0 = hw + gap
	local cw = math.floor((w - x0 - gap) / 2)
	local ch = math.floor((top - gap) / 2)
	for i, c in self._cards4 do
		c.w, c.h = cw, ch
		Kit.place(c.gui, x0 + ((i - 1) % 2) * (cw + gap), ((i - 1) // 2) * (ch + gap), cw, ch)
	end
	self._doors[1].place(0, h - dh, hw, dh)
	self._doors[2].place(x0, h - dh, w - x0, dh)
end

function Store._clock(self)
	local D = UICtx.data("Catalog").DAY_S
	local left = D - os.time() % D
	self._hero.clock.Text = string.format("%s %02d:%02d:%02d", Tr("Changes in"), left // 3600, left // 60 % 60, left % 60)
end

function Store._refresh_featured(self)
	local day = Store.day()
	if self._today == nil or self._today_n ~= day then
		self._today_n = day
		self._today = UICtx.data("Catalog").featured(day)
	end
	local it = self._today[1]
	local hero = self._hero
	local r = rarity(it)
	hero.stroke.Color = r.color
	hero.scene.set(it, UICtx.data("Cosmetics").item(Kit.inv(self).equipped.flag), self.ctx:username())
	Kit.set(hero.rar, r.name)
	hero.rar.TextColor3 = r.color:Lerp(Color3.new(1, 1, 1), 0.2)
	Kit.set(hero.name, it.name)
	local st = self:_state(it)
	if st == "stars" then
		hero.btn.set(Kit.num(it.stars), { icon = "star" })
	elseif st == "robux" then
		hero.btn.set(Kit.num(Prices.robux(it.product)), { icon = "robux" })
	else
		hero.btn.set(if st == "worn" then "EQUIPPED" else "YOURS")
	end
	for i, c in self._cards4 do
		if c.w ~= nil then
			self:_fill(c, self._today[i + 1], c.w, c.h)
		end
	end
	self:_clock()
end

-- =============================================================================================
-- Las pestañas: rejilla y vista previa
-- =============================================================================================

function Store._build_list(self)
	local f = Kit.box(self.body, { Name = "Lista", Size = UDim2.fromScale(1, 1), Visible = false })
	self._list = f
	self._grid = Kit.grid(f, make_cell, function(c, it, w, h)
		self:_fill(c, it, w, h)
	end, function(it)
		self.ctx:sfx("click")
		self:_select(it)
	end)
	-- buscar tu país
	local sb = Kit.box(f, { Visible = false })
	self._search_box = sb
	self._search_plate = Kit.plate(sb, 1)
	self._search_plate.color(rgb(21, 32, 43), 1, Kit.LINE, 0.5)
	self._search = new("TextBox", {
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		FontFace = Kit.BODY,
		PlaceholderColor3 = Kit.GREY,
		PlaceholderText = Tr("Search your country"),
		Text = "",
		TextColor3 = Kit.WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 5,
	}, sb)
	self._search:GetPropertyChangedSignal("Text"):Connect(function()
		if self._tab == 3 then
			self._grid.set(self:_items())
		end
	end)
	self._none = Kit.text(f, "No country with that name", 17, Kit.GREY, { TextXAlignment = Enum.TextXAlignment.Center, Visible = false })
	-- la vista previa
	local p: any = {}
	self._prev = p
	p.box = Kit.box(f)
	p.plate = Kit.plate(p.box, 1)
	p.plate.color(rgb(19, 29, 39), 1, Kit.LINE, 0.45)
	p.stage = Kit.box(p.box, { ClipsDescendants = true, ZIndex = 3 })
	p.scene = ItemArt.scene(p.stage, 1)
	p.dim = new("Frame", { BackgroundColor3 = rgb(8, 13, 19), BackgroundTransparency = 0.3, Size = UDim2.fromScale(1, 1), ZIndex = 2 }, p.stage)
	p.flag = ItemArt.new(p.stage, 3, true)
	p.card_host = W.Control.new()
	p.card_host:set_mouse_filter(W.MOUSE_IGNORE)
	p.card_box = Kit.box(p.stage, { ZIndex = 3 })
	p.card = PlayerCard.raw(p.card_host, p.card_box, 1)
	p.flash = new("Frame", { BackgroundColor3 = Kit.WHITE, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 9 }, p.stage)
	p.strip = new("Frame", { ZIndex = 4 }, p.box)
	p.rar = Kit.text(p.box, "", 15, Kit.WHITE, { ZIndex = 5 })
	p.name = Kit.text(p.box, "", 32, Kit.WHITE, { FontFace = Kit.HEAD, ZIndex = 5 })
	p.kind = Kit.text(p.box, "", 16, Kit.GREY, { ZIndex = 5 })
	p.btn = Kit.button(self.ctx, p.box, "gold", 6)
	p.btn.press = function()
		self:_act()
	end
	p.btn2 = Kit.button(self.ctx, p.box, "dark", 6)
	p.btn2.press = function()
		self:_buy_robux()
	end
end

local ACCENTS = { ["á"] = "a", ["é"] = "e", ["í"] = "i", ["ó"] = "o", ["ú"] = "u", ["ü"] = "u", ["ñ"] = "n", ["ç"] = "c", ["ã"] = "a", ["ô"] = "o", ["Á"] = "a", ["É"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ú"] = "u", ["Å"] = "a", ["å"] = "a", ["Ñ"] = "n" }
local function plain(s: string): string
	return string.lower((string.gsub(s, utf8.charpattern, ACCENTS)))
end

--- Lo que enseña la pestaña, en orden: las banderas de los países, por su nombre en el idioma del jugador.
function Store._items(self): { any }
	local kind = Store.KINDS[self._tab]
	local list = UICtx.data("Catalog").list(kind)
	if kind ~= "flag" then
		-- (lo de los pases, solo si es suyo o se puede conseguir ahora)
		local owned, out = Kit.inv(self).owned, {}
		for _, it in list do
			if UICtx.data("Catalog").shown(it, owned) then
				table.insert(out, it)
			end
		end
		return out
	end
	if self._flags == nil then
		self._flags, self._flag_key = {}, {}
		local countries = {}
		for _, it in list do
			self._flag_key[it] = plain(Tr(it.name)) .. "|" .. plain(it.name)
			table.insert(if it.war ~= nil then self._flags else countries, it)
		end
		table.sort(countries, function(a, b)
			return self._flag_key[a] < self._flag_key[b]
		end)
		table.move(countries, 1, #countries, #self._flags + 1, self._flags)
	end
	local q = plain(string.match(self._search.Text, "^%s*(.-)%s*$") :: string)
	local out = self._flags
	if q ~= "" then
		out = {}
		for _, it in self._flags do
			if string.find(self._flag_key[it], q, 1, true) ~= nil then
				table.insert(out, it)
			end
		end
	end
	self._none.Visible = #out == 0
	return out
end

function Store._layout_list(self, w: number, h: number, compact: boolean)
	local kind = Store.KINDS[self._tab]
	local gap = px(22)
	local pw = math.floor(math.clamp(w * 0.36, px(320), px(560)))
	local gw = w - pw - gap
	-- la vista previa
	local p = self._prev
	Kit.place(p.box, w - pw, 0, pw, h)
	p.plate.render(pw, math.floor(h), px(16))
	local info = px(if compact then 150 else 178)
	local pad = px(18)
	local sh = h - info
	Kit.place(p.stage, px(2), px(16), pw - px(4), sh - px(16))
	local sw = pw - px(4)
	sh = math.floor(sh - px(16))
	p.scene.place(0, 0, sw, sh)
	p.flag.place(0, 0, sw, sh)
	local cw = math.floor(sw * 0.92)
	local ch = math.floor(cw / 3.4)
	Kit.place(p.card_box, (sw - cw) / 2, (sh - ch) / 2, cw, ch)
	p.card:render(cw, ch)
	Kit.place(p.strip, px(2), h - info, pw - px(4), px(3))
	local y = h - info + px(if compact then 10 else 14)
	Kit.size(p.rar)
	Kit.size(p.name, if compact then 28 else 32)
	Kit.size(p.kind)
	Kit.place(p.name, pad, y, pw - pad * 2, px(40))
	Kit.place(p.rar, pad, y + px(41), pw - pad * 2, px(20))
	Kit.place(p.kind, pad + p.rar.TextBounds.X + px(10), y + px(41), pw - pad * 2 - p.rar.TextBounds.X - px(10), px(20))
	local bh = px(if compact then 54 else 62)
	p.bx, p.by, p.bw, p.bh = pad, h - bh - px(if compact then 14 else 18), pw - pad * 2, bh
	-- la rejilla
	local top = 0
	local find = kind == "flag"
	self._search_box.Visible = find
	if find then
		local bw, sh2 = math.min(px(380), gw - px(12)), px(40)
		Kit.place(self._search_box, 0, 0, bw, sh2)
		self._search_plate.render(math.floor(bw), sh2, px(9))
		Kit.place(self._search, px(16), 0, bw - px(32), sh2)
		self._search.TextSize = math.max(10, px(17))
		top = sh2 + px(12)
	end
	Kit.size(self._none)
	Kit.place(self._none, 0, top + px(30), gw, px(30))
	local text_h = (if kind == "title" then px(4) else px(18 * 1.3)) + px(16 * 1.35) + px(8) + px(3)
	local target = if kind == "card" then px(290) elseif kind == "title" then px(220) elseif kind == "flag" then px(150) else px(188)
	self._grid.place(0, top, gw, h - top, target, px(12), function(cw2: number): number
		local art = if kind == "card" then cw2 / 4 elseif kind == "title" then px(66) elseif kind == "flag" then cw2 * 0.6 else cw2 * 0.6
		return art + text_h
	end)
	self._grid.set(self:_items(), self._same)
end

--- Enseña `it` a la derecha.
function Store._select(self, it: any)
	self._say = nil
	self._sel = it
	self._picked[it.kind] = it
	self:_refresh()
end

function Store._refresh_preview(self)
	local it = self._sel
	if it == nil then
		return
	end
	local p = self._prev
	local r = rarity(it)
	local inv = Kit.inv(self)
	local Cos = UICtx.data("Cosmetics")
	local map = it.kind == "skin" or it.kind == "flag"
	p.scene.frame.Visible = map
	p.dim.Visible = it.kind == "flag"
	p.flag.frame.Visible = it.kind == "flag"
	p.card_box.Visible = not map
	if map then
		local flag = if it.kind == "flag" then it else Cos.item(inv.equipped.flag)
		local skin = if it.kind == "skin" then it else Cos.item(inv.equipped.skin)
		p.scene.set(skin, flag, self.ctx:username())
		if it.kind == "flag" then
			p.flag.set(it)
		end
	else
		local d = PlayerCard.mine(self.ctx)
		d[it.kind] = it.id
		d.me = true
		p.card:set(d)
	end
	p.strip.BackgroundColor3 = r.color
	Kit.set(p.rar, r.name)
	p.rar.TextColor3 = r.color:Lerp(Color3.new(1, 1, 1), 0.15)
	Kit.set(p.name, it.name)
	p.kind.TextColor3 = if self._say ~= nil then Kit.RED else Kit.GREY
	Kit.set(p.kind, self._say or Store.KIND_NAME[it.kind])
	p.kind.Position = UDim2.fromOffset(p.rar.Position.X.Offset + p.rar.TextBounds.X + px(10), p.rar.Position.Y.Offset)
	local st = self:_state(it)
	local b = p.btn
	-- (dos botones si se puede pagar de las dos formas)
	local both = st == "stars" and it.product ~= nil
	local bw = if both then math.floor((p.bw - px(10)) / 2) else p.bw
	b.place(p.bx, p.by, bw, p.bh, if both then 24 else 26)
	p.btn2.gui.Visible = both
	if both then
		p.btn2.place(p.bx + p.bw - bw, p.by, bw, p.bh, 24)
		local pr = UICtx.data("Products")[it.product]
		local on = pr ~= nil and pr.id ~= 0
		p.btn2.set(Kit.num(Prices.robux(it.product)), { icon = "robux", on = on and self._pending == nil, sub = if on then nil else "Coming soon" })
	end
	if self._pending ~= nil then
		b.set("One moment…", { on = false })
	elseif st == "worn" then
		local fixed = it.kind == "card" and it.id == UICtx.data("Cards").DEFAULT
		b.set(if fixed then "EQUIPPED" else "TAKE OFF", { kind = "dark", on = not fixed })
	elseif st == "owned" then
		b.set("EQUIP", { kind = "gold" })
	elseif st == "stars" then
		local short = it.stars - (inv.stars or 0)
		if short > 0 then
			b.set(Kit.num(it.stars), { icon = "star", icon_color = Kit.AMBER_HI, on = false, sub = string.format("You need %s more", Kit.num(short)) })
		elseif Kit.asked(self, it.id) then
			b.set(if both then "CONFIRM" else "CONFIRM PURCHASE", { kind = "gold", sub = Kit.num(it.stars) .. " ★" })
		else
			b.set(Kit.num(it.stars), { icon = "star", kind = "gold" })
		end
	elseif st == "robux" then
		local pr = UICtx.data("Products")[it.product]
		local on = pr ~= nil and pr.id ~= 0
		b.set(Kit.num(Prices.robux(it.product)), { icon = "robux", kind = if on then "gold" else "dark", on = on, sub = if on then nil else "Coming soon" })
	elseif it.vip or it.club then
		b.set(earn(it), { kind = "gold" })
	else
		b.set(earn(it), { kind = "dark", on = false, sub = "Earned by playing" })
	end
end

--- El botón de la derecha.
function Store._act(self)
	local it, s = self._sel, self.ctx.session
	if it == nil or s == nil or self._pending ~= nil then
		return
	end
	self._say = nil
	local st = self:_state(it)
	if st == "worn" or st == "owned" then
		local id = if st == "owned" then it.id else nil
		if s:equip(it.kind, id or false) then
			-- (se ve al instante; el servidor lo confirma con el inventario)
			Kit.inv(self).equipped[it.kind] = id
			if id ~= nil then
				self:_flash()
			end
		end
	elseif st == "stars" then
		if Kit.ask(self, it.id) and s:buy_card(it.id) then
			self._pending = { id = it.id, how = "stars", at = os.clock() }
		end
	elseif st == "robux" then
		self:_buy_robux()
		return
	elseif it.vip or it.club then
		self.open_offer:Fire(if it.vip then "vip" else "club")
		return
	end
	self:_refresh()
end

--- Comprar la elegida con Robux.
function Store._buy_robux(self)
	local it = self._sel
	local pr = if it ~= nil and it.product ~= nil then UICtx.data("Products")[it.product] else nil
	if pr == nil or pr.id == 0 or self._pending ~= nil then
		return
	end
	self._say = nil
	self._pending = { id = it.id, how = "robux", at = os.clock() }
	local ok = pcall(function()
		game:GetService("MarketplaceService"):PromptProductPurchase(game:GetService("Players").LocalPlayer, pr.id)
	end)
	if not ok then
		self._pending = nil
		self._say = "Purchases aren't available right now."
	end
	self:_refresh()
end

function Store._flash(self)
	local f = self._prev.flash
	f.BackgroundTransparency = 0.35
	Kit.tween(f, 0.5, { BackgroundTransparency = 1 })
end

-- =============================================================================================

function Store._refresh(self)
	if not self.is_open then
		return
	end
	Kit.stars(self)
	if self._tab == 1 then
		self:_refresh_featured()
	else
		self._grid.update(true)
		self:_refresh_preview()
	end
end

--- Cambia de pestaña.
function Store._go(self, i: number)
	self._tab = i
	self._say = nil
	local kind = Store.KINDS[i]
	self._sel = nil
	if kind then
		local worn = UICtx.data("Catalog").item(Kit.inv(self).equipped[kind])
		self._sel = self._picked[kind] or worn or self:_items()[1]
	end
	self._feat.Visible = i == 1
	self._list.Visible = i ~= 1
	self:apply_layout()
	if i ~= 1 then
		self._grid.sf.Position += UDim2.fromOffset(0, px(14))
		Kit.tween(self._grid.sf, 0.2, { Position = self._grid.sf.Position - UDim2.fromOffset(0, px(14)) })
	end
end

--- Va a la pestaña de `it` y lo enseña.
function Store._look(self, it: any)
	self._picked[it.kind] = it
	local i = table.find(Store.KINDS, it.kind) :: number
	self._tabs.pick(i)
	self:_go(i)
end

--- `kind`: la clase por la que se abre ("skin", "flag", "card", "title"); nada: lo destacado.
function Store.open(self, kind: string?)
	if self.is_open then
		return
	end
	self._pending, self._ask = nil, nil
	self._search.Text = ""
	table.clear(self._picked)
	Prices.fetch()
	Kit.show(self)
	Kit.report(self, "store")
	self.ctx:set_setting("store_day", Store.day())
	local i = if kind ~= nil then table.find(Store.KINDS, kind) or 1 else 1
	self._tabs.pick(i)
	self:_go(i)
end

Store.close = Kit.hide

function Store.tick(self)
	local p = self._pending
	if p ~= nil and os.clock() - p.at > (if p.how == "robux" then 180 else Store.WAIT_S) then
		self._pending = nil
		self:_refresh()
	end
	if self._tab == 1 then
		if self._today_n ~= Store.day() then
			self:_refresh()
		else
			self:_clock()
		end
	end
end

function Store.apply_layout(self)
	local w, h, compact = Kit.layout(self)
	local x = self._head_x + px(if compact then 14 else 26)
	self._tabs.place(x, 0, self._head_h, if compact then 23 else 21, self._head_r - x - px(8))
	if self._tab == 1 then
		self:_layout_featured(w, h, compact)
	else
		self:_layout_list(w, h, compact)
	end
	self:_refresh()
end

return Store
