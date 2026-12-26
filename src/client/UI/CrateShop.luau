--!nonstrict
-- Las Cajas (2026-12-24; Data/Crates), lado a lado: lo que puede salir, y su precio en estrellas y en Robux (la
-- exclusiva, solo en Robux). "Detalles" enseña cada cosa con su probabilidad exacta, la de este jugador ahora mismo:
-- nunca sale algo que ya tiene. Al abrir una, CrateOpening la enseña con su ruleta.
-- Una caja pagada con Robux es un crédito guardado (Crates.credit): si algo falla antes de abrirla, espera aquí.
-- Donde Roblox restringe los objetos al azar de pago (inventory.crates_allowed) no se abren ni se ofrecen con Robux.
-- Señal: closed.

local Tr = (require("./Locale") :: any).t
local UITheme = require("./UITheme")
local W = require("./Widgets")
local UICtx = require("./UICtx")
local Kit = require("./ShopKit")
local Models = require("./Models")
local Prices = require("./Prices")

local CrateShop = W.class(W.Control)

CrateShop.WAIT_S = 20
--- Lo que se espera a que Roblox entregue una caja pagada (s).
CrateShop.ROBUX_WAIT_S = 180

local px, new = Kit.px, Kit.new
local rgb = Color3.fromRGB
local LEFT, CENTER, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Center, Enum.TextXAlignment.Right
--- Donde se enseña una probabilidad redondeada hay que decirlo (normas de Roblox): aquí y en Detalles.
local ROUNDED = "Probabilities are rounded; total of displayed individual probabilities may not equal 100%."
local KINDS = { skin = "Territory backgrounds", flag = "Flags", card = "Player card backgrounds", title = "Titles" }

local function local_dot(t: string): string
	return if Kit.num(1000) == "1.000" then (string.gsub(t, "%.", ",")) else t
end

local function pct(v: number): string
	local p = v * 100
	if p >= 9.95 or math.abs(p - math.floor(p + 0.5)) < 0.05 then
		return string.format("%d%%", math.floor(p + 0.5))
	end
	return local_dot(string.format("%.1f%%", p))
end

--- La probabilidad exacta: entera si cabe en dos decimales; si no, con cuatro decimales después de su primera cifra.
local function exact(v: number): string
	local p = v * 100
	local two = math.floor(p * 100 + 0.5) / 100
	local t
	if math.abs(p - two) < 1e-9 then
		t = string.format("%.2f", two)
		t = string.gsub(string.gsub(t, "0+$", ""), "%.$", "")
	else
		t = string.format("%." .. (4 + math.max(0, math.ceil(-math.log10(p)))) .. "f", p)
	end
	return local_dot(t) .. "%"
end

function CrateShop.new(c: any)
	local self = setmetatable({}, CrateShop.__mt)
	Kit.screen(self, c, "CRATES")
	self._cols = {}
	local R = UICtx.data("Catalog").RARITIES
	for i, crate in UICtx.data("Crates").LIST do
		local only = crate.stars == nil
		local col: any = { crate = crate, only = only }
		col.box = Kit.box(self.body)
		col.plate = Kit.plate(col.box, 1)
		if only then
			col.plate.color(rgb(34, 21, 32), 1, R.exclusive.color, 0.85)
		else
			col.plate.color(rgb(19, 29, 39), 1, Kit.LINE, 0.5)
		end
		col.glow = new("ImageLabel", {
			BackgroundTransparency = 1,
			Image = "rbxassetid://105030398601962",
			ImageColor3 = Models.CRATES[crate.id].glow,
			ImageTransparency = if only then 0.5 else 0.62,
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 3,
		}, col.box)
		col.stage = Kit.box(col.box, { ZIndex = 4 })
		col.view = Models.view(col.stage, "crate_" .. crate.id, 1)
		if only then
			col.tag = Kit.text(col.box, "EXCLUSIVE", 17, R.exclusive.color:Lerp(Color3.new(1, 1, 1), 0.2), { FontFace = Kit.HEAD, ZIndex = 6 })
		end
		col.name = Kit.text(col.box, crate.name, 27, Kit.WHITE, { FontFace = Kit.HEAD, TextXAlignment = CENTER, ZIndex = 5 })
		col.rows = {}
		for _, r in UICtx.data("Crates").ORDER do
			if crate.odds[r] ~= nil then
				local row: any = { rarity = r }
				row.name = Kit.text(col.box, R[r].name, 17, R[r].color:Lerp(Color3.new(1, 1, 1), 0.15), { ZIndex = 5 })
				row.pct = Kit.text(col.box, "", 18, Kit.WHITE, { FontFace = Kit.HEAD, TextXAlignment = RIGHT, ZIndex = 5 })
				row.bar = new("Frame", { BackgroundColor3 = rgb(35, 50, 64), ZIndex = 5 }, col.box)
				row.fill = new("Frame", { BackgroundColor3 = R[r].color }, row.bar)
				table.insert(col.rows, row)
			end
		end
		col.info = Kit.button(c, col.box, "dark", 7)
		col.info.reach()
		col.info.press = function()
			self:_details(crate)
		end
		col.btn = Kit.button(c, col.box, "gold", 6)
		col.btn.press = function()
			self:_press(crate)
		end
		col.rbx = Kit.button(c, col.box, "dark", 6)
		col.rbx.press = function()
			self:_press_robux(crate)
		end
		self._cols[i] = col
	end
	self._foot = Kit.text(self.body, "", 18, Kit.GREY, { TextXAlignment = CENTER })
	self._rounded = Kit.text(self.body, ROUNDED, 13, Kit.GREY, { TextXAlignment = CENTER })
	self:_build_details()
	game:GetService("MarketplaceService").PromptProductPurchaseFinished:Connect(function(_u, _id, bought)
		if self._buying ~= nil and not bought then
			self._buying = nil
			self:_refresh()
		end
	end)
	Prices.changed:Connect(function()
		self:_refresh()
	end)
	return self
end

function CrateShop.set_opening(self, o: any)
	self.opening = o
	o.again:Connect(function(id: string)
		local crate = UICtx.data("Crates").item(id)
		if self:_ready(crate) then
			self:_open(crate)
		else
			self:_press_robux(crate)
		end
	end)
	o.closed:Connect(function()
		self:_refresh()
	end)
end

function CrateShop.bind(self, s: any)
	if s == nil or self._bound == s then
		return
	end
	self._bound = s
	s.inventory_changed:Connect(function()
		self:_refresh()
		if self.opening ~= nil then
			self.opening:refresh()
		end
	end)
	s.credits_changed:Connect(function()
		local crate = self._buying and self._buying.crate
		if crate ~= nil and self:_credits(crate) > 0 then
			self._buying = nil
			if self.is_open then
				self:_open(crate) -- (recién pagada: se abre sola)
			end
		end
		self:_refresh()
	end)
	s.crate_result:Connect(function(ok: boolean, res: string)
		if self._pending == nil then
			return
		end
		self._pending = nil
		if ok then
			self.opening:resolve(res)
		else
			self:_failed(if res == "not enough"
				then "Not enough Stars."
				elseif res == "everything owned" then "You already have everything in this crate."
				elseif res == "swapped" then "You already have everything in this crate. You got Stars instead."
				elseif res == "not allowed" then "Crates aren't available in your region."
				else "The crate couldn't be opened. Nothing was spent.")
		end
		self:_refresh()
	end)
end

function CrateShop._failed(self, text: string)
	self.ctx:sfx("deny")
	self._say = text
	self.opening:close(true)
	self:_refresh()
end

--- Las aperturas de `crate` ya pagadas con Robux y sin gastar.
function CrateShop._credits(self, crate: any): number
	local s = self.ctx.session
	local c = if s ~= nil then s.credits else nil
	return if type(c) == "table" then tonumber(c[UICtx.data("Crates").credit(crate)]) or 0 else 0
end

--- ¿Se puede abrir ya (pagada, o con estrellas de sobra)?
function CrateShop._ready(self, crate: any): boolean
	return self:_credits(crate) > 0 or (crate.stars ~= nil and (Kit.inv(self).stars or 0) >= crate.stars)
end

function CrateShop._press(self, crate: any)
	self._say = nil
	if self:_credits(crate) > 0 or Kit.ask(self, crate.id) then
		self:_open(crate)
	end
	self:_refresh()
end

function CrateShop._press_robux(self, crate: any)
	local pr = UICtx.data("Products")[crate.product]
	if pr == nil or pr.id == 0 or self._pending ~= nil or self._buying ~= nil or Kit.inv(self).crates_allowed ~= true then
		return
	end
	if #UICtx.data("Crates").odds(crate, Kit.inv(self).owned) == 0 then
		return
	end
	self._say = nil
	self._buying = { crate = crate, at = os.clock() }
	local ok = pcall(function()
		game:GetService("MarketplaceService"):PromptProductPurchase(game:GetService("Players").LocalPlayer, pr.id)
	end)
	if not ok then
		self._buying = nil
		self._say = "Purchases aren't available right now."
	end
	self:_refresh()
end

function CrateShop._open(self, crate: any)
	local s = self.ctx.session
	if s == nil or self._pending ~= nil or not self:_ready(crate) then
		return
	end
	if s:open_crate(crate.id) then
		self._pending = { at = os.clock() }
		self:_hide_details()
		self.opening:play(crate.id)
	else
		self._say = "Couldn't reach the server. Try again in a moment."
	end
	self:_refresh()
end

function CrateShop._refresh(self)
	if not self.is_open then
		return
	end
	Kit.stars(self)
	local inv = Kit.inv(self)
	local allowed = inv.crates_allowed == true
	local stars = inv.stars or 0
	for _, col in self._cols do
		local crate = col.crate
		local odds = UICtx.data("Crates").odds(crate, inv.owned)
		local by = {}
		for _, e in odds do
			by[e.rarity] = e.odds
		end
		for _, row in col.rows do
			local v = by[row.rarity]
			Kit.set(row.pct, if v ~= nil then pct(v) else "—")
			row.fill.Size = UDim2.fromScale(if v ~= nil then math.max(0.012, v) else 0, 1)
		end
		col.info.set("Details")
		-- qué botones: uno (abrir la pagada, todo tuyo, o la que solo se paga de una forma) o dos
		local paid = self:_credits(crate) > 0
		local done = #odds == 0
		local two = not (done or paid or not allowed)
		local star_btn = crate.stars ~= nil or not two
		local rbx_btn = two
		if done and not paid then
			col.btn.set("ALL YOURS", { icon = "check", icon_color = Kit.GREEN, kind = "dark", on = false })
		elseif not allowed then
			col.btn.set(if crate.stars ~= nil then Kit.num(crate.stars) else "Not available", { icon = if crate.stars ~= nil then "star" else nil, kind = "dark", on = false })
		elseif self._pending ~= nil or self._buying ~= nil then
			col.btn.set("One moment…", { on = false })
		elseif paid then
			col.btn.set("OPEN", { kind = "gold", sub = "Yours to open" })
		elseif crate.stars ~= nil then
			local short = crate.stars - stars
			local price = Kit.num(crate.stars)
			if short > 0 then
				col.btn.set(price, { icon = "star", icon_color = Kit.AMBER_HI, on = false, sub = string.format("You need %s more", Kit.num(short)) })
			elseif Kit.asked(self, crate.id) then
				col.btn.set("OPEN IT?", { kind = "gold", sub = price .. " ★" })
			else
				col.btn.set(price, { icon = "star", kind = "gold" })
			end
		end
		if rbx_btn then
			local pr = UICtx.data("Products")[crate.product]
			local on = pr ~= nil and pr.id ~= 0
			col.rbx.set(Kit.num(Prices.robux(crate.product)), {
				icon = "robux",
				kind = if col.only and on then "gold" else "dark",
				on = on and self._pending == nil and self._buying == nil,
				sub = if on then nil else "Coming soon",
			})
		end
		col.btn.gui.Visible, col.rbx.gui.Visible = star_btn, rbx_btn
		if col.bw ~= nil then
			local gap = px(8)
			local half = math.floor((col.bw - gap) / 2)
			local w1 = if star_btn and rbx_btn then half else col.bw
			local fs = if star_btn and rbx_btn then 22 else 26
			col.btn.place(col.bx, col.by, w1, col.bh, fs)
			col.rbx.place(col.bx + col.bw - w1, col.by, w1, col.bh, fs)
		end
	end
	Kit.set(self._foot, self._say or (if allowed or inv.loaded ~= true then "Backgrounds, flags, cards and titles. Never a duplicate." else "Crates aren't available in your region."))
	self._foot.TextColor3 = if self._say ~= nil then Kit.RED else Kit.GREY
end

-- =============================================================================================
-- Detalles: cada cosa que puede salir, con su probabilidad
-- =============================================================================================

function CrateShop._build_details(self)
	local d: any = {}
	self._det = d
	d.gui = new("TextButton", {
		Name = "Detalles",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = rgb(4, 8, 12),
		BackgroundTransparency = 0.3,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 20,
	}, self.gui)
	d.gui.Activated:Connect(function()
		self:_hide_details()
	end)
	-- (para que un toque dentro no la cierre)
	d.box = new("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1 }, d.gui)
	d.plate = Kit.plate(d.box, 1)
	d.plate.color(rgb(19, 29, 39), 1, Kit.LINE, 0.7)
	d.title = Kit.text(d.box, "", 27, Kit.WHITE, { FontFace = Kit.HEAD, ZIndex = 5 })
	d.line = Kit.text(d.box, "Your odds right now. You never get something you already own.", 16, Kit.GREY, { ZIndex = 5 })
	d.x = Kit.button(self.ctx, d.box, "dark", 6)
	d.x.press = function()
		self:_hide_details()
	end
	d.sf = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarImageColor3 = Kit.AMBER,
		ScrollBarImageTransparency = 0.25,
		ZIndex = 5,
	}, d.box)
	d.list = new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, d.sf)
	d.pad = new("UIPadding", {}, d.sf)
	d.foot = Kit.text(d.box, ROUNDED, 13, Kit.GREY, {
		TextXAlignment = CENTER,
		TextTruncate = Enum.TextTruncate.None,
		TextWrapped = true,
		ZIndex = 5,
	})
end

function CrateShop._details(self, crate: any)
	self._det.crate = crate
	self._det.gui.Visible = true
	self._det.sf.CanvasPosition = Vector2.zero
	self:_fill_details()
end

function CrateShop._hide_details(self)
	self._det.gui.Visible = false
	self._det.crate = nil
end

function CrateShop._fill_details(self)
	local d = self._det
	local crate = d.crate
	if crate == nil then
		return
	end
	local compact = self.ctx.compact == true
	local vw, vh = self.bg.AbsoluteSize.X, self.bg.AbsoluteSize.Y
	local w, h = math.floor(math.min(px(760), vw - px(40))), math.floor(vh * (if compact then 0.92 else 0.8))
	Kit.place(d.box, (vw - w) / 2, (vh - h) / 2, w, h)
	d.plate.render(w, h, px(16))
	local pad = px(24)
	Kit.size(d.title)
	Kit.size(d.line)
	Kit.size(d.foot)
	Kit.set(d.title, crate.name)
	local bs = UITheme.tap(px(38), 40 * UITheme.scale)
	Kit.place(d.title, pad, px(14), w - pad * 2 - bs, px(36))
	Kit.place(d.line, pad, px(50), w - pad * 2 - bs, px(22))
	d.x.set("", { icon = "close" })
	d.x.place(w - bs - px(12), px(10), bs, bs, if bs > px(38) then 24 else 16)
	d.x.label.Visible = false
	local fh = px(36)
	Kit.place(d.foot, pad, h - fh - px(8), w - pad * 2, fh)
	local top = px(82)
	Kit.place(d.sf, pad, top, w - pad * 2, h - top - fh - px(14))
	d.sf.ScrollBarThickness = px(5)
	d.pad.PaddingRight = UDim.new(0, px(14))
	d.list.Padding = UDim.new(0, px(6))
	for _, i in d.sf:GetChildren() do
		if i:IsA("GuiObject") then
			i:Destroy()
		end
	end
	local R = UICtx.data("Catalog").RARITIES
	local n = 0
	local function row(props: { [string]: any }, text: string, size: number, color: Color3): any
		n += 1
		props.LayoutOrder = n
		return Kit.text(d.sf, text, size, color, props)
	end
	for _, e in UICtx.data("Crates").table(crate, Kit.inv(self).owned) do
		local r = R[e.rarity]
		local head = row({ FontFace = Kit.HEAD, Size = UDim2.new(1, 0, 0, px(34)), TextYAlignment = Enum.TextYAlignment.Bottom }, r.name, 22, r.color:Lerp(Color3.new(1, 1, 1), 0.15))
		local v = Kit.text(head, exact(e.odds), 22, Kit.WHITE, { FontFace = Kit.HEAD, Size = UDim2.fromScale(1, 1), TextXAlignment = RIGHT, TextYAlignment = Enum.TextYAlignment.Bottom })
		v.ZIndex = 2
		n += 1
		new("Frame", { BackgroundColor3 = r.color, BackgroundTransparency = 0.4, Size = UDim2.new(1, 0, 0, math.max(1, px(2))), LayoutOrder = n }, d.sf)
		for _, k in e.kinds do
			local sub = row({ Size = UDim2.new(1, 0, 0, px(22)) }, KINDS[k.kind], 17, Kit.WHITE)
			Kit.text(sub, string.format("%s each", exact(k.each)), 17, Kit.AMBER_HI, { Size = UDim2.fromScale(1, 1), TextXAlignment = RIGHT })
			local names = {}
			for _, it in k.items do
				table.insert(names, Tr(it.name))
			end
			row({
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.new(1, 0, 0, 0),
				TextTruncate = Enum.TextTruncate.None,
				TextWrapped = true,
				TextXAlignment = LEFT,
				TextYAlignment = Enum.TextYAlignment.Top,
			}, table.concat(names, "  ·  "), 15, Kit.GREY)
		end
	end
	if n == 0 then
		row({ Size = UDim2.new(1, 0, 0, px(40)) }, "You already have everything in this crate.", 18, Kit.GREY)
	end
end

-- =============================================================================================

function CrateShop.open(self)
	if self.is_open then
		return
	end
	self._pending, self._ask, self._say, self._buying = nil, nil, nil, nil
	self._t = 0
	self:_hide_details()
	Prices.fetch()
	Kit.show(self)
	Kit.report(self, "crate_shop")
	self:apply_layout()
end

CrateShop.close = Kit.hide

function CrateShop.frame(self, delta: number?)
	self._t = (self._t or 0) + (delta or 0)
	for i, col in self._cols do
		col.view.spin(math.sin(self._t * 0.7 + i * 1.3) * 14)
	end
end

function CrateShop.tick(self)
	if self._pending ~= nil and os.clock() - self._pending.at > CrateShop.WAIT_S then
		self._pending = nil
		self:_failed("The server is taking too long. If a crate was opened, what came out is already yours.")
	end
	if self._buying ~= nil and os.clock() - self._buying.at > CrateShop.ROBUX_WAIT_S then
		self._buying = nil
		self:_refresh()
	end
end

function CrateShop.apply_layout(self)
	local w, h, compact = Kit.layout(self)
	local n = #self._cols
	local gap = px(if compact then 12 else 16)
	local nt = px(18) -- (la línea de las probabilidades, debajo)
	local fh = px(if compact then 28 else 38) + nt
	local ch = h - fh
	local cw = math.floor(math.min((w - gap * (n - 1)) / n, px(360)))
	local x0 = math.floor((w - cw * n - gap * (n - 1)) / 2)
	local pad = px(if compact then 14 else 18)
	local rh = px(if compact then 23 else 29)
	local bh = px(if compact then 58 else 62)
	local rows = 4
	local nh = px(if compact then 30 else 38)
	for i, col in self._cols do
		Kit.place(col.box, x0 + (i - 1) * (cw + gap), 0, cw, ch)
		col.plate.render(cw, math.floor(ch), px(16))
		local by = ch - bh - px(if compact then 14 else 18)
		local ry = by - px(if compact then 8 else 16) - rh * rows
		local ny = ry - nh - px(if compact then 2 else 8)
		local top = px(if compact then 34 else 42)
		local vh = ny - top
		Kit.place(col.stage, px(8), top, cw - px(16), vh)
		col.view.fit((cw - px(16)) / vh, true)
		col.glow.Position = UDim2.fromOffset(cw // 2, top + vh // 2)
		col.glow.Size = UDim2.fromOffset(math.floor(cw * 1.05), math.floor(vh * 1.15))
		local iw, ih = px(if compact then 92 else 96), px(if compact then 34 else 32)
		col.info.place(cw - iw - px(10), px(10), iw, ih, if compact then 15 else 16)
		if col.tag ~= nil then
			Kit.size(col.tag)
			Kit.place(col.tag, pad, px(10), cw - iw - px(14) - pad, ih)
		end
		Kit.size(col.name, if compact then 21 else 25)
		Kit.place(col.name, px(8), ny, cw - px(16), nh)
		-- (de abajo arriba: todas terminan a la misma altura)
		for k, row in col.rows do
			local y = ry + (rows - #col.rows + k - 1) * rh
			Kit.size(row.name, if compact then 16 else 17)
			Kit.size(row.pct)
			local lw, pw = px(if compact then 82 else 92), px(52)
			Kit.place(row.name, pad, y, lw, rh)
			Kit.place(row.pct, cw - pad - pw, y, pw, rh)
			local bx = pad + lw + px(6)
			Kit.place(row.bar, bx, y + rh / 2 - px(3), cw - pad - pw - px(8) - bx, px(6))
		end
		col.bx, col.by, col.bw, col.bh = pad, by, cw - pad * 2, bh
	end
	Kit.size(self._foot)
	Kit.place(self._foot, 0, h - fh + px(8), w, fh - px(8) - nt)
	Kit.size(self._rounded)
	Kit.place(self._rounded, 0, h - nt, w, nt)
	self:_refresh()
	self:_fill_details()
end

return CrateShop
