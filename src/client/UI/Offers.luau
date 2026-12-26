--!nonstrict
-- Las ofertas del lobby, una ventana con lo que dan a la izquierda y, a la derecha, cómo se ve, el precio y el botón:
--   "starter"  el pack de iniciación (Data/Starter): un producto; con su cuenta atrás de verdad y lo que se ahorra
--              contado con los precios de Roblox (lo que cuesta suelto lo que aún no tiene)
--   "vip"      el pase VIP (Data/Passes): un pase, para siempre
--   "club"     el pase semanal (Data/Club): un producto que suma días; a quien lo tiene le dice cuántos le quedan y le
--              deja sumar más; con las probabilidades de su caja a mano
-- Solo se ofrece lo que está a la venta en Roblox (Offers.exists). Con `preview` (el panel del dueño) se ve igual, sin
-- poder comprar. Señales: closed, crate_odds (ver las probabilidades de la caja del pase semanal).
local Tr = (require("./Locale") :: any).t
local UITheme = require("./UITheme")
local W = require("./Widgets")
local UICtx = require("./UICtx")
local Kit = require("./ShopKit")
local Popup = require("./Popup")
local Models = require("./Models")
local ItemArt = require("./ItemArt")
local PlayerCard = require("./PlayerCard")
local Prices = require("./Prices")
local Signal = UITheme.core("Signal")

local Offers = W.class(W.Control)

--- Lo que se espera a que Roblox confirme una compra (s).
Offers.WAIT_S = 180

local px, new = Kit.px, Kit.new
local rgb = Color3.fromRGB
local CENTER = Enum.TextXAlignment.Center
local BW, BH = 900, 440

local mps = game:GetService("MarketplaceService")
local me = game:GetService("Players").LocalPlayer

--- Su producto (Data/Products): el pack y el pase semanal lo son; el VIP es un pase de Roblox.
local function product(kind: string): string?
	return if kind == "starter" then UICtx.data("Starter").PRODUCT elseif kind == "club" then UICtx.data("Club").PRODUCT else nil
end

--- ¿Está a la venta en Roblox?
function Offers.exists(kind: string): boolean
	return UICtx.data("OnSale").get(kind)
end

--- El precio del pase VIP que dice Roblox, cuando contesta.
local vip_robux: number? = nil
local vip_asked = -1e9

function Offers._fetch(self, kind: string)
	if kind ~= "vip" then
		Prices.fetch()
		return
	end
	if not Offers.exists(kind) or os.clock() - vip_asked < Prices.REFRESH_S then
		return
	end
	vip_asked = os.clock()
	task.spawn(function()
		local ok, info = pcall(function(): any
			return mps:GetProductInfoAsync(UICtx.data("Passes").VIP.id, Enum.InfoType.GamePass)
		end)
		if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
			vip_robux = info.PriceInRobux
			self:_refresh()
		else
			vip_asked = -1e9
		end
	end)
end

local function price(kind: string): number
	local key = product(kind)
	return if key ~= nil then Prices.robux(key) else vip_robux or UICtx.data("Passes").VIP.robux
end

--- Lo que cuesta suelto lo del pack que aún no tiene (`unlocks`), con los precios de Roblox.
local function loose(unlocks: any): number
	local n = 0
	for _, key in UICtx.data("Starter").ITEMS do
		if not unlocks[key] then
			n += Prices.robux(UICtx.data("Arsenal").item(key).product)
		end
	end
	return n
end

function Offers.new(c: any)
	local self = setmetatable({}, Offers.__mt)
	Popup.init(self, c, "Offers")
	self.crate_odds = Signal.new()
	self.kind = "starter"
	local f = self.card
	self._tag = Kit.text(f, "", 16, Kit.AMBER_HI, { ZIndex = 5 })
	self._title = Kit.text(f, "", 42, Kit.WHITE, { FontFace = Kit.HEAD, ZIndex = 5 })
	self._line = Kit.text(f, "", 17, Kit.GREY, { ZIndex = 5 })
	self._rows = {}
	for i = 1, 3 do
		local r: any = {}
		r.disc = new("Frame", { BackgroundColor3 = rgb(38, 52, 66), ZIndex = 4 }, f)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, r.disc)
		new("UIStroke", { Color = Kit.AMBER, Transparency = 0.45, Thickness = 1.5 }, r.disc)
		r.icon = Kit.icon(r.disc, "star", Kit.AMBER_HI, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.58, 0.58) })
		r.name = Kit.text(f, "", 21, Kit.WHITE, { ZIndex = 5 })
		-- (lo que cuesta suelto)
		r.loose = Kit.box(f, { ZIndex = 5 })
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, r.loose)
		r.robux = Kit.icon(r.loose, "robux", Kit.GREY, { LayoutOrder = 1 })
		r.price = Kit.text(r.loose, "", 17, Kit.GREY, { AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 2 })
		r.sub = Kit.text(f, "", 15, Kit.GREY, { ZIndex = 5, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		self._rows[i] = r
	end
	self._odds = Kit.button(c, f, "dark", 6)
	self._odds.set("Crate odds")
	self._odds.press = function()
		self:close()
		self.crate_odds:Fire()
	end
	-- la muestra
	self._side = Kit.plate(Kit.box(f, { Name = "Muestra", ZIndex = 3 }), 1)
	self._stage = Kit.box(f, { ClipsDescendants = true, ZIndex = 4 })
	self._pack = Kit.box(self._stage, { Size = UDim2.fromScale(1, 1), ZIndex = 2 })
	self._views = {}
	local items = UICtx.data("Starter").ITEMS
	for i, key in items do
		local b = Kit.box(self._pack, { Position = UDim2.fromScale((i - 1) / #items, 0.06), Size = UDim2.fromScale(1 / #items, 0.88) })
		self._views[i] = Models.view(b, key, 1)
	end
	self._scene = ItemArt.scene(self._stage, 1)
	self._card_host = W.Control.new()
	self._card_host:set_mouse_filter(W.MOUSE_IGNORE)
	self._card_box = Kit.box(self._stage, { ZIndex = 3 })
	self._mine = PlayerCard.raw(self._card_host, self._card_box, 1)
	self._month = Kit.text(self._stage, "", 17, Kit.WHITE, { ZIndex = 4, TextXAlignment = CENTER, BackgroundTransparency = 0.35, BackgroundColor3 = rgb(8, 13, 19) })
	-- el precio y el botón
	self._price = Kit.box(f, { ZIndex = 5 })
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, self._price)
	self._price_old = Kit.text(self._price, "", 17, Kit.GREY, { RichText = true, AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 1 })
	self._price_icon = Kit.icon(self._price, "robux", Kit.WHITE, { LayoutOrder = 2 })
	self._price_num = Kit.text(self._price, "", 30, Kit.WHITE, { FontFace = Kit.HEAD, AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 3 })
	self._price_off = Kit.text(self._price, "", 17, Kit.INK, { FontFace = Kit.HEAD, AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 4, BackgroundTransparency = 0, BackgroundColor3 = Kit.AMBER_HI })
	new("UICorner", { CornerRadius = UDim.new(0, 4) }, self._price_off)
	new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) }, self._price_off)
	self._btn = Kit.button(c, f, "gold", 6)
	self._btn.press = function()
		self:_buy()
	end
	self._foot = Kit.text(f, "", 14, Kit.GREY, { TextXAlignment = CENTER, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 5 })
	mps.PromptProductPurchaseFinished:Connect(function(_u, id, bought)
		for _, kind in { "starter", "club" } do
			if id == UICtx.data("Products")[product(kind)].id then
				self:_prompted(kind, bought)
			end
		end
	end)
	mps.PromptGamePassPurchaseFinished:Connect(function(_p, id, bought)
		if id == UICtx.data("Passes").VIP.id then
			self:_prompted("vip", bought)
		end
	end)
	Prices.changed:Connect(function()
		self:_refresh()
	end)
	return self
end

function Offers._prompted(self, kind: string, bought: boolean)
	if self._pending ~= nil and self._pending.kind == kind and not bought then
		self._pending = nil
		self:_refresh()
	end
end

function Offers.bind(self, s: any)
	if s == nil or self._bound == s then
		return
	end
	self._bound = s
	local function fresh()
		self:_check_done()
		self:_refresh()
	end
	s.inventory_changed:Connect(fresh)
	s.vip_changed:Connect(fresh)
	s.club_changed:Connect(fresh)
end

--- ¿Es ya suyo? (el pase semanal se puede comprar las veces que se quiera: suma días)
function Offers._owned(self, kind: string): boolean
	local s = self.ctx.session
	if s == nil or self.preview then
		return false
	end
	return if kind == "vip" then s.vip == true else kind == "starter" and self._bought == true
end

--- Lo que le queda al pase semanal (s).
function Offers._left(self): number
	local s = self.ctx.session
	return if s ~= nil then s:club_left() else 0
end

function Offers._check_done(self)
	local p = self._pending
	if p == nil then
		return
	end
	if p.kind == "starter" then
		-- (la oferta desaparece del inventario al entregarla)
		self._bought = not Kit.inv(self).starter and loose(Kit.inv(self).unlocks) == 0
	end
	-- (los días sumados ya se ven en lo que le queda)
	local added = p.kind == "club" and self:_left() > p.left + 3600
	if added then
		self._done = string.format("%d days added.", UICtx.data("Club").DAYS)
	end
	if added or self:_owned(p.kind) then
		self._pending = nil
		self.ctx:sfx("unlock")
	end
end

function Offers._buy(self)
	local kind = self.kind
	if self.preview or self._pending ~= nil or not Offers.exists(kind) or self:_owned(kind) then
		return
	end
	if kind == "starter" and not Kit.inv(self).starter then
		return
	end
	self._say, self._done = nil, nil
	self._pending = { kind = kind, at = os.clock(), left = self:_left() }
	Kit.report(self, kind, "clicked")
	local ok = pcall(function()
		local key = product(kind)
		if key == nil then
			mps:PromptGamePassPurchase(me, UICtx.data("Passes").VIP.id)
		else
			mps:PromptProductPurchase(me, UICtx.data("Products")[key].id)
		end
	end)
	if not ok then
		self._pending = nil
		self._say = "Purchases aren't available right now."
	end
	self:_refresh()
end

--- El territorio que enseña la ventana.
local function land_of(kind: string): any
	return UICtx.data("Catalog").item(if kind == "club" then UICtx.data("Club").skin_for(os.time()) else UICtx.data("Passes").VIP.items[1])
end

--- Lo que da: { icono, nombre, debajo, robux que cuesta suelto? } x 3
function Offers._perks(self): { { any } }
	local inv = Kit.inv(self)
	local x2 = inv.unlocks.stars2x == true
	if self.kind == "vip" then
		return {
			{ "globe", "Crown Jewels territory", "Your land and your troops, with a design that isn't sold on its own." },
			{ "crown", "Crown Jewels player card", "Purple and gold behind your name. It isn't sold on its own." },
			{ "star", string.format("+%d%% Stars every match", UICtx.data("Passes").VIP.STARS_BONUS * 100), if x2 then "On top of 2x Stars." else "For good, in every match." },
		}
	elseif self.kind == "club" then
		local Club = UICtx.data("Club")
		local no = inv.loaded == true and inv.crates_allowed ~= true
		return {
			if no
				then { "star", string.format("%s Stars every day", Kit.num(Club.DAILY_STARS)), "Play on any day to get them." }
				else { "crate", "A free crate every day", "A Campaign Crate for each day you play. Never a duplicate." },
			{ "star", string.format("+%d%% Stars every match", Club.STARS_BONUS * 100), if x2 then "On top of 2x Stars." else "In every match while the pass lasts." },
			{ "globe", "This month's territory", string.format("%s. It only comes with this pass, and it's yours to keep.", land_of("club").name) },
		}
	end
	local St = UICtx.data("Starter")
	local rows = {}
	for i, key in St.ITEMS do
		local it = UICtx.data("Arsenal").item(key)
		local mine = inv.unlocks[key] == true and not self._bought and not self.preview
		rows[i] = { it.icon, it.title, if mine then "Owned already: you get its price in Stars" else it.plain, if mine then nil else Prices.robux(it.product) }
	end
	return rows
end

local HEAD = {
	starter = { "ONE PER ACCOUNT", "STARTER PACK", "Three Arsenal items, yours for good." },
	vip = { "GAME PASS", "VIP PASS", "One payment, and it's yours for good." },
	club = { "7 DAYS · STACKABLE", "WEEKLY PASS", "Everything below, for 7 days." },
}

function Offers._refresh(self)
	if not self.is_open then
		return
	end
	local kind = self.kind
	local head = HEAD[kind]
	local club_left = if kind == "club" then self:_left() else 0
	Kit.set(self._tag, head[1])
	Kit.set(self._title, head[2])
	Kit.set(self._line, if club_left > 0 then UICtx.data("Club").left_text(club_left) else head[3])
	self._line.TextColor3 = if club_left > 0 then Kit.GREEN else Kit.GREY
	Kit.size(self._line, if club_left > 0 then 21 else 17)
	for i, p in self:_perks() do
		local r = self._rows[i]
		r.icon.Image = UITheme.icon(p[1]) or ""
		Kit.set(r.name, p[2])
		Kit.set(r.sub, p[3])
		r.loose.Visible = p[4] ~= nil
		if p[4] ~= nil then
			r.price.Text = Kit.num(p[4])
		end
	end
	local inv = Kit.inv(self)
	self._odds.gui.Visible = kind == "club" and inv.crates_allowed == true
	-- la muestra
	self._pack.Visible = kind == "starter"
	self._scene.frame.Visible = kind ~= "starter"
	self._card_box.Visible = kind == "vip"
	self._month.Visible = kind == "club"
	if kind ~= "starter" then
		local land = land_of(kind)
		self._scene.set(land, UICtx.data("Catalog").item(inv.equipped.flag), self.ctx:username())
		if kind == "vip" then
			local d = PlayerCard.mine(self.ctx)
			d.card = UICtx.data("Passes").VIP.items[2]
			self._mine:set(d)
		else
			self._month.Text = Tr("This month") .. ": " .. Tr(land.name)
		end
	end
	-- el precio
	local owned = self:_owned(kind)
	local n = price(kind)
	self._price_num.Text = Kit.num(n)
	-- (la rebaja, solo si la hay de verdad)
	local sum = if kind == "starter" and not owned then loose(if self.preview then {} else inv.unlocks) else 0
	self._price_old.Visible, self._price_off.Visible = sum > n, sum > n
	if sum > n then
		self._price_old.Text = Tr("Bought separately") .. " <s>" .. Kit.num(sum) .. "</s>"
		self._price_off.Text = string.format("−%d %%", math.floor((1 - n / sum) * 100))
	end
	-- el botón
	local left = if type(inv.starter) == "table" and inv.starter.ends_at ~= nil then inv.starter.ends_at - os.clock() else nil
	local over = kind == "starter" and not self.preview and not owned and (not inv.starter or (left ~= nil and left <= 0))
	if self.preview then
		self._btn.set("Coming soon", { kind = "dark", on = false })
	elseif owned then
		self._btn.set("YOURS", { icon = "check", kind = "dark", on = false, own = true })
	elseif over then
		self._btn.set("This offer has ended", { kind = "dark", on = false })
	elseif self._pending ~= nil then
		self._btn.set("One moment…", { kind = "dark", on = false })
	else
		self._btn.set(if club_left > 0 then "ADD 7 DAYS" else "BUY", { kind = "gold" })
	end
	local foot
	if self._say ~= nil or self._done ~= nil then
		foot = self._say or self._done
	elseif kind == "club" then
		foot = "It lasts 7 days. It stacks: each purchase adds 7 more days. It doesn't renew by itself."
	elseif kind == "vip" then
		foot = "It gives no advantage in battle."
	elseif owned or over then
		foot = ""
	elseif left ~= nil then
		foot = string.format("Ends in %s and doesn't come back.", Popup.clock(left))
	else
		foot = string.format("Available for %d hours from now.", UICtx.data("Starter").DURATION_S // 3600)
	end
	Kit.set(self._foot, foot)
	self._foot.TextColor3 = if self._say ~= nil then Kit.RED elseif self._done ~= nil then Kit.GREEN else Kit.GREY
end

function Offers.apply_layout(self)
	Popup.place(self, BW, BH)
	local m = px(34)
	local lw = px(436)
	for _, l in { self._tag, self._title, self._line, self._foot, self._price_old, self._price_num, self._price_off, self._month } do
		Kit.size(l)
	end
	Kit.place(self._tag, m, px(24), lw, px(20))
	Kit.place(self._title, m, px(42), lw, px(52))
	Kit.place(self._line, m, px(94), lw, px(28))
	for i, r in self._rows do
		local y = px(140 + (i - 1) * 78)
		local ds = px(50)
		Kit.place(r.disc, m, y, ds, ds)
		Kit.size(r.name)
		Kit.size(r.sub)
		Kit.size(r.price)
		local tx, tw = m + ds + px(16), lw - ds - px(16)
		Kit.place(r.name, tx, y - px(4), tw - (if self.kind == "starter" then px(74) else 0), px(27))
		Kit.place(r.sub, tx, y + px(23), tw, px(40))
		Kit.place(r.loose, tx + tw - px(74), y - px(4), px(74), px(27))
		r.price.Size = UDim2.new(0, 0, 1, 0)
		r.robux.Size = UDim2.fromOffset(px(15), px(15))
	end
	self._odds.place(m, px(382), px(190), px(36), 17)
	-- la derecha
	local rx = px(500)
	local rw = px(BW) - rx - m
	local top = px(60)
	local sh = px(212)
	local sbox = self.card:FindFirstChild("Muestra")
	Kit.place(sbox, rx, top, rw, sh)
	self._side.color(rgb(24, 36, 48), 1, Kit.LINE, 0.5)
	self._side.render(rw, sh, px(14))
	local in_ = px(5)
	local iw, ih = rw - in_ * 2, sh - in_ * 2
	Kit.place(self._stage, rx + in_, top + in_, iw, ih)
	self._scene.place(0, 0, iw, ih)
	for _, v in self._views do
		v.fit((iw / #self._views) / (ih * 0.88))
	end
	local cw = px(248)
	Kit.place(self._card_box, (iw - cw) // 2, ih - cw // 4 - px(8), cw, cw // 4)
	self._mine:render(cw, cw // 4)
	Kit.place(self._month, 0, ih - px(28), iw, px(28))
	Kit.place(self._price, rx, px(282), rw, px(38))
	self._price_icon.Size = UDim2.fromOffset(px(26), px(26))
	self._price_num.Size = UDim2.new(0, 0, 1, 0)
	self._price_old.Size = UDim2.new(0, 0, 1, 0)
	self._price_off.Size = UDim2.fromOffset(0, px(26))
	self._btn.place(rx, px(326), rw, px(56), 26)
	Kit.place(self._foot, rx, px(390), rw, px(40))
	self:_refresh()
end

function Offers.open(self, kind: string, from: string?, preview: boolean?)
	local real = Offers.exists(kind)
	if self.is_open or HEAD[kind] == nil or not (preview or real or (kind == "club" and self:_left() > 0)) then
		return
	end
	-- (el pack, para quien no lo tiene a la venta, también es solo una muestra)
	self.kind, self.preview = kind, not real or (preview == true and kind == "starter")
	self._say, self._done, self._pending, self._bought = nil, nil, nil, nil
	self._t = 0
	Popup.show(self)
	self:_fetch(kind)
	if not self.preview then
		Kit.report(self, kind, "opened", from)
		-- (la oferta ya está en su pantalla: el servidor pone en marcha su plazo, una sola vez)
		local st = Kit.inv(self).starter
		if kind == "starter" and type(st) == "table" and st.state == "ready" then
			self.ctx:session_call("starter_seen")
		end
	end
	self:apply_layout()
end

Offers.close = Popup.hide

function Offers.frame(self, delta: number)
	self._t = (self._t or 0) + delta
	if self.kind == "starter" then
		for i, v in self._views do
			v.spin(math.sin(self._t * 0.7 + i * 1.3) * 16)
		end
	end
end

--- Una vez por segundo.
function Offers.tick(self)
	if self._pending ~= nil and os.clock() - self._pending.at > Offers.WAIT_S then
		self._pending = nil
	end
	self:_refresh()
end

return Offers
