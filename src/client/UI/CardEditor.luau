--!nonstrict
-- "Tu ficha" (Data/Cards): cambiar el fondo y el letrero de la ficha del jugador.
--   arriba   la ficha como la verán los demás, con lo que se está mirando, y a su lado qué es, cómo se
--            consigue y el botón
--   abajo    Fondos / Letreros: lo que ya se tiene se pone al tocarlo; lo demás se prueba en la ficha y se
--            compra con estrellas, se gana jugando o, si tiene producto (Data/Products), con Robux
-- Señal: closed.

local Tr = (require("./Locale") :: any).t
local UITheme = require("./UITheme")
local W = require("./Widgets")
local GlassPanel = require("./GlassPanel")
local UICtx = require("./UICtx")
local PlayerCard = require("./PlayerCard")
local LobbyMenu = require("./LobbyMenu")
local Prices = require("./Prices")
local Signal = UITheme.core("Signal")

local CardEditor = W.class(W.Control)

CardEditor.TABS = { { "Backgrounds", "card" }, { "Titles", "title" } }
CardEditor.WAIT_S = 20

local F_HEAD = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
local F_BODY = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
local AMBER = Color3.fromRGB(240, 194, 104)
local GREY = Color3.fromRGB(164, 178, 190)
local make = UICtx.make


local exact = (require("./ShopKit") :: any).num

function CardEditor.new(c: any)
	local self = setmetatable({}, CardEditor.__mt)
	W.Control._init(self)
	self.ctx = c
	self.closed = Signal.new()
	self.open_offer = Signal.new() -- ("vip")
	self.is_open = false
	self._tab = 1
	self._look = {} -- lo que se está probando: { card?, title? } (false: ninguno)
	self._cells = {}
	self:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	self:set_mouse_filter(W.MOUSE_STOP)
	self:set_visible(false)
	self._dim = W.ColorRect.new(UITheme.rgba(0.01, 0.015, 0.03, 0.78))
	self._dim:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	self._dim.gui_input:Connect(function(e)
		if e.pressed and not self._panel:has_global_point(e.global_position) then
			self:close()
		end
	end)
	self:add_child(self._dim)
	self._panel = GlassPanel.new(22.0, 18.0, 2, true, 30)
	LobbyMenu.glass(self._panel)
	self._panel:set_tint(UITheme.rgba(0.045, 0.07, 0.095, 0.97))
	self:add_child(self._panel)
	local v = UITheme.vbox(12)
	self._v = v
	self._panel:add_child(v)
	local head = UITheme.hbox(10)
	local title = UITheme.label("YOUR CARD", 19, 800, UITheme.TEXT, 2)
	title.size_flags_horizontal = W.EXPAND_FILL
	title.size_flags_vertical = W.SHRINK_CENTER
	head:add_child(title)
	local star = UITheme.icon_rect("star", 16.0, UITheme.GOLD)
	star.size_flags_vertical = W.SHRINK_CENTER
	head:add_child(star)
	self._stars = UITheme.label("0", 16, 800, UITheme.TEXT)
	self._stars.size_flags_vertical = W.SHRINK_CENTER
	head:add_child(self._stars)
	local close = UITheme.button("", "GhostButton", "close", 36.0)
	close.expand_icon = true
	close.icon_alignment = W.ALIGN_CENTER
	close:add_theme_constant_override("icon_max_width", UITheme.tap(14, 18))
	close:add_theme_stylebox_override("normal", UITheme.empty_box(8, 8))
	close:add_theme_stylebox_override("hover", UITheme.flat(UITheme.FILL, 2, UITheme.CLEAR, 0, 8, 8))
	close:set_min_size(Vector2.new(UITheme.tap(40, 48), UITheme.tap(36)))
	close.pressed:Connect(function()
		self:close()
	end)
	head:add_child(close)
	v:add_child(head)
	-- la ficha y lo que se está mirando
	local top = UITheme.hbox(18)
	self._top = top
	self._card = PlayerCard.node()
	self._card.size_flags_vertical = W.SHRINK_CENTER
	top:add_child(self._card)
	local info = UITheme.vbox(4)
	info.size_flags_horizontal = W.EXPAND_FILL
	info.size_flags_vertical = W.SHRINK_CENTER
	self._name = UITheme.label("", 18, 800, UITheme.TEXT)
	info:add_child(self._name)
	self._sub = UITheme.label("", 13, 600, UITheme.TEXT_2)
	info:add_child(self._sub)
	self._act = UITheme.button("", "PrimaryButton", "", 42.0)
	LobbyMenu.square(self._act, "main")
	self._act.pressed:Connect(function()
		self:_act_pressed()
	end)
	self._act.size_flags_horizontal = W.EXPAND_FILL
	-- (lo que cuesta estrellas se puede pagar también con Robux)
	self._act2 = UITheme.button("", "PrimaryButton", "", 42.0)
	LobbyMenu.square(self._act2, "main")
	self._act2.pressed:Connect(function()
		self:_act_pressed(true)
	end)
	self._act2.size_flags_horizontal = W.EXPAND_FILL
	local acts = UITheme.hbox(8)
	acts:add_child(self._act)
	acts:add_child(self._act2)
	info:add_child(acts)
	top:add_child(info)
	v:add_child(top)
	local tabs = UITheme.hbox(6)
	self._tabs = {}
	for i, t in CardEditor.TABS do
		local chip = UITheme.button(t[1], "ChipButton", "", 34.0)
		LobbyMenu.square(chip, "chip")
		chip.toggle_mode = true
		chip:set_font_size(13)
		chip:set_pressed_no_signal(i == 1)
		chip.pressed:Connect(function()
			self._tab = i
			for j, ch in self._tabs do
				ch:set_pressed_no_signal(j == i)
			end
			self._sf.CanvasPosition = Vector2.zero
			self:_rebuild()
			self:_refresh()
		end)
		self._tabs[i] = chip
		tabs:add_child(chip)
	end
	v:add_child(tabs)
	local host = W.Control.new()
	host:set_mouse_filter(W.MOUSE_PASS)
	self._host = host
	v:add_child(host)
	self._sf = make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = AMBER,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 4,
	}, host.gui)
	host:_part(self._sf, "ScrollBarImageTransparency", 0.7)
	game:GetService("MarketplaceService").PromptProductPurchaseFinished:Connect(function(_u, _id, bought)
		if self._pending ~= nil and self._pending.how == "robux" then
			if not bought then
				self._pending = nil
			end
			self:_refresh()
		end
	end)
	return self
end

function CardEditor.bind(self, s: any)
	if s == nil or self._bound == s then
		return
	end
	self._bound = s
	local function fresh()
		if self.is_open then
			self:_on_inventory()
		end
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
		else
			self.ctx:sfx("deny")
			self._say = if reason == "not enough" then "Not enough Stars." else "It couldn't be bought. Nothing was spent."
		end
		self:_refresh()
	end)
end

function CardEditor._inv(self): any
	local s = self.ctx.session
	return if s ~= nil and s.inventory ~= nil then s.inventory else { owned = {}, equipped = {}, stars = 0 }
end

function CardEditor._has(self, it: any): boolean
	local s = self.ctx.session
	return self:_inv().owned[it.id] == true or UICtx.data("Cards").earned(it, if s ~= nil then s.record else nil)
end

--- Lo que se ve en la ficha en `slot`: lo que se prueba o, si no, lo puesto.
function CardEditor._shown(self, slot: string): string?
	local l = self._look[slot]
	if l ~= nil then
		return l or nil
	end
	return self:_inv().equipped[slot]
end

local function product(it: any): any
	return if it.product ~= nil then UICtx.data("Products")[it.product] else nil
end

local function robux(it: any): string
	return if product(it) ~= nil then exact(Prices.robux(it.product)) .. " Robux" else "Coming soon"
end

--- Cómo se consigue `it`, en una línea.
local function how(it: any): string
	if it.stars ~= nil then
		return exact(it.stars) .. " ★"
	elseif it.wins ~= nil then
		return if it.wins == 1 then "Win 1 online match" else string.format("Win %d online matches", it.wins)
	elseif it.played ~= nil then
		return string.format("Play %d online matches", it.played)
	elseif it.points ~= nil then
		return string.format("Reach %s in Ranked", UICtx.data("Ranks").of(it.points).name)
	elseif it.product ~= nil then
		return robux(it)
	elseif it.vip then
		return "VIP PASS"
	end
	return "Free"
end

--- El catálogo de la pestaña.
function CardEditor._list(self): { any }
	local out = {}
	for _, it in UICtx.data("Catalog").list(CardEditor.TABS[self._tab][2]) do
		if UICtx.data("Catalog").shown(it, self:_inv().owned) then
			table.insert(out, it)
		end
	end
	return out
end

function CardEditor._pick(self, slot: string, it: any)
	self._say = nil
	local id = if it ~= nil then it.id else nil
	if it == nil or self:_has(it) then
		self._look[slot] = nil
		if self:_inv().equipped[slot] ~= id then
			local s = self.ctx.session
			if s ~= nil and s:equip(slot, id or false) then
				-- (se ve al instante; el servidor lo confirma con el inventario)
				self:_inv().equipped[slot] = id
			end
		end
		self._picked = nil
	else
		self._look[slot] = id
		self._picked = it
	end
	self.ctx:sfx("click")
	self:_refresh()
end

function CardEditor._act_pressed(self, with_robux: boolean?)
	local it = self._picked
	if it == nil or self._pending ~= nil or self:_has(it) then
		return
	end
	if it.vip then
		self.open_offer:Fire("vip")
		return
	end
	local s = self.ctx.session
	self._say = nil
	if it.stars ~= nil and not with_robux then
		if s ~= nil and s:buy_card(it.id) then
			self._pending = { id = it.id, how = "stars", at = os.clock() }
		end
	else
		local p = product(it)
		if p == nil or p.id == 0 then
			return
		end
		self._pending = { id = it.id, how = "robux", at = os.clock() }
		local ok = pcall(function()
			game:GetService("MarketplaceService"):PromptProductPurchase(game:GetService("Players").LocalPlayer, p.id)
		end)
		if not ok then
			self._pending = nil
			self._say = "Purchases aren't available right now."
		end
	end
	self:_refresh()
end

function CardEditor._on_inventory(self)
	for slot, id in table.clone(self._look) do
		if id and self:_inv().owned[id] then
			self._look[slot] = nil -- (comprada: ya está puesta)
			if self._pending ~= nil and self._pending.id == id then
				self._pending = nil
			end
			if self._picked ~= nil and self._picked.id == id then
				self._picked = nil
			end
		end
	end
	self:_refresh()
end

function CardEditor._refresh(self)
	if not self.is_open then
		return
	end
	local Cards = UICtx.data("Cards")
	local inv = self:_inv()
	local stars = tonumber(inv.stars) or 0
	self._stars:set_text(exact(stars))
	local d = PlayerCard.mine(self.ctx)
	d.card, d.title = self:_shown("card"), self:_shown("title")
	d.me = true
	self._card:set(d)
	local slot = CardEditor.TABS[self._tab][2]
	local it = self._picked
	if it ~= nil and it.kind ~= slot then
		it = nil
	end
	local act, on = nil, true
	local act2, on2 = nil, false
	if it == nil then
		local worn = Cards.item(inv.equipped[slot]) or (if slot == "card" then Cards.card(nil) else nil)
		self._name:set_text(if worn ~= nil then worn.name else "Your rank")
		self._sub:set_text("Equipped")
	else
		self._name:set_text(it.name)
		self._sub:set_text(Cards.RARITIES[it.rarity].name)
		if self._pending ~= nil then
			act, on = "One moment…", false
		elseif it.stars ~= nil then
			local short = it.stars - stars
			act = how(it)
			on = short <= 0
			local p = product(it)
			if p ~= nil then
				act2, on2 = robux(it), p.id ~= 0
				if not on2 then
					act2 ..= "  ·  " .. Tr("Coming soon")
				end
			end
		else
			local p = product(it)
			on = it.product == nil or (p ~= nil and p.id ~= 0)
			act = if on then how(it) else how(it) .. "  ·  " .. Tr("Coming soon")
		end
	end
	if self._say ~= nil then
		self._sub:set_text(self._say)
	end
	-- (siempre ocupa su sitio: la ventana no salta al elegir)
	self._act:set_text(act or "Equipped")
	self._act:set_disabled(act == nil or not on)
	self._act:set_modulate_a(if act == nil then 0.0 else 1.0)
	self._act2:set_text(act2 or "")
	self._act2:set_disabled(not on2)
	self._act2:set_visible(act2 ~= nil)
	for _, c in self._cells do
		self:_paint(c)
	end
end

function CardEditor._paint(self, c: any)
	local slot = CardEditor.TABS[self._tab][2]
	local it = c.it
	local inv = self:_inv()
	local id = if it ~= nil then it.id else nil
	local worn = inv.equipped[slot] == id or (slot == "card" and inv.equipped.card == nil and id == UICtx.data("Cards").DEFAULT)
	local looking = self._picked ~= nil and self._picked == it
	local has = it == nil or self:_has(it)
	local rar = if it ~= nil then UICtx.data("Cards").RARITIES[it.rarity].color else GREY
	c.stroke.Color = if worn or looking then AMBER else rar
	c.stroke.Thickness = if worn or looking then 2 else 1
	self._host:_part(c.stroke, "Transparency", if worn or looking then 1 else 0.5)
	c.sub.Text = Tr(if worn then "Equipped" elseif has then "Owned" else how(it))
	c.sub.TextColor3 = if worn then AMBER elseif has then Color3.fromRGB(128, 214, 150) else GREY
	if c.img ~= nil then
		self._host:_part(c.img, "ImageTransparency", if has or looking then 1 else 0.55)
	end
end

function CardEditor._rebuild(self)
	for _, c in self._cells do
		for _, i in c.frame:GetDescendants() do
			self._host:_drop_part(i)
		end
		self._host:_drop_part(c.frame)
		c.frame:Destroy()
	end
	table.clear(self._cells)
	local Cards = UICtx.data("Cards")
	local slot = CardEditor.TABS[self._tab][2]
	local s = UITheme.scale
	local compact = self.ctx.compact
	local gap = math.floor((if compact then 8 else 12) * s)
	local gw = math.floor(self._gw * s) - math.floor(12 * s)
	local cols = if gw >= 620 * s then 3 else 2
	local cw = math.floor((gw - gap * (cols - 1) - 4) / cols)
	local ih = if slot == "card" then math.floor(cw / 4) else math.floor((if compact then 24 else 34) * s)
	local th = math.floor((if compact then 13 else 15) * s)
	local ch = ih + math.floor(th * 1.75)
	local list = table.clone(self:_list())
	if slot == "title" then
		table.insert(list, 1, false) -- (el rango)
	end
	for i, e in list do
		local it = e or nil
		local b = make("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = Color3.fromRGB(18, 28, 38),
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(2 + ((i - 1) % cols) * (cw + gap), 2 + ((i - 1) // cols) * (ch + gap)),
			Size = UDim2.fromOffset(cw, ch),
			ZIndex = 5,
		}, self._sf)
		self._host:_part(b, "BackgroundTransparency", 0.95)
		make("UICorner", { CornerRadius = UDim.new(0, 3) }, b)
		local cell = { frame = b, it = it }
		cell.stroke = make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		if slot == "card" then
			local off, size = Cards.rect(it, cw / ih)
			cell.img = make("ImageLabel", {
				BackgroundTransparency = 1,
				Image = Cards.image(it),
				ImageRectOffset = off,
				ImageRectSize = size,
				Size = UDim2.fromOffset(cw, ih),
				ZIndex = 6,
			}, b)
			make("UICorner", { CornerRadius = UDim.new(0, 3) }, cell.img)
		else
			local l = make("TextLabel", {
				BackgroundTransparency = 1,
				FontFace = F_HEAD,
				Text = Tr(if it ~= nil then string.upper(it.name) else "YOUR RANK"),
				TextColor3 = if it ~= nil then Cards.RARITIES[it.rarity].color:Lerp(Color3.new(1, 1, 1), 0.25) else Color3.new(1, 1, 1),
				TextSize = math.floor(ih * 0.58),
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(4, 0),
				Size = UDim2.fromOffset(cw - 8, ih),
				ZIndex = 6,
			}, b)
			self._host:_part(l, "TextTransparency", 1)
		end
		local pad = math.floor(8 * s)
		if slot == "card" then
			local n = make("TextLabel", {
				BackgroundTransparency = 1,
				FontFace = F_BODY,
				Text = Tr((it :: any).name),
				TextColor3 = Color3.fromRGB(240, 243, 246),
				TextSize = th,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(pad, ih),
				Size = UDim2.fromOffset(math.floor(cw * 0.55) - pad, ch - ih),
				ZIndex = 6,
			}, b)
			self._host:_part(n, "TextTransparency", 1)
		end
		cell.sub = make("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = F_BODY,
			TextSize = math.floor(th * 0.9),
			TextXAlignment = if slot == "card" then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(if slot == "card" then math.floor(cw * 0.5) else pad, ih),
			Size = UDim2.fromOffset(if slot == "card" then math.ceil(cw * 0.5) - pad else cw - pad * 2, ch - ih),
			ZIndex = 6,
		}, b)
		self._host:_part(cell.sub, "TextTransparency", 1)
		b.MouseEnter:Connect(function()
			b.BackgroundColor3 = Color3.fromRGB(34, 50, 65)
			self.ctx:sfx("hover", -8.0)
		end)
		b.MouseLeave:Connect(function()
			b.BackgroundColor3 = Color3.fromRGB(18, 28, 38)
		end)
		b.Activated:Connect(function()
			self:_pick(slot, it)
		end)
		table.insert(self._cells, cell)
	end
	self._sf.CanvasSize = UDim2.fromOffset(0, math.ceil(#list / cols) * (ch + gap) + 4)
end

function CardEditor.open(self)
	if self.is_open then
		return
	end
	self.is_open = true
	self._look = {}
	self._picked = nil
	self._pending = nil
	self._say = nil
	self:set_visible(true)
	self:apply_layout()
	self._dim:set_modulate_a(0.0)
	W.fade(self._dim, 1.0, 0.2)
	self._panel:set_modulate_a(1.0)
	UICtx.pop_in(self._panel, 0.0, 0.95, 0.28)
	self.ctx:sfx("open")
end

function CardEditor.close(self)
	if not self.is_open then
		return
	end
	self.is_open = false
	self.ctx:sfx("close")
	local t = self:create_tween():set_parallel(true)
	t:tween_property(self._dim, "modulate:a", 0.0, 0.15)
	t:tween_property(self._panel, "modulate:a", 0.0, 0.15)
	t:chain():tween_callback(function()
		if not self.is_open then
			self:set_visible(false)
		end
	end)
	self.closed:Fire()
end

--- Una compra sin respuesta no deja el botón parado (UIRoot, una vez por segundo).
function CardEditor.tick(self)
	local p = self._pending
	if p ~= nil and os.clock() - p.at > (if p.how == "robux" then 180 else CardEditor.WAIT_S) then
		self._pending = nil
		self:_refresh()
	end
end

function CardEditor.apply_layout(self)
	local ctx = self.ctx
	local area = ctx:clear_rect()
	local compact = ctx.compact
	local w = math.min(area.Width - (if compact then 16 else 60), 860)
	local px, py = if compact then 12 else 22, if compact then 8 else 18
	self._panel:set_padding(px, py, px, py)
	self._v:set_separation(if compact then 6 else 12)
	self._gw = w - px * 2
	local cw = math.floor(self._gw * (if compact then 0.42 else 0.52))
	self._card:set_min_size(Vector2.new(cw, math.floor(cw / 4)))
	self._name:set_font_size(if compact then 14 else 18)
	self._sub:set_font_size(if compact then 11 else 13)
	self._act:set_min_size(Vector2.new(0, if compact then 32 else 42))
	self._act:set_font_size(if compact then 11 else 14)
	self._act2:set_min_size(Vector2.new(0, if compact then 32 else 42))
	self._act2:set_font_size(if compact then 11 else 14)
	for _, ch in self._tabs do
		ch:set_min_size(Vector2.new(if compact then 90 else 120, if ctx.touch then 38 else 34))
	end
	self._host:set_min_size(Vector2.new(self._gw, 60))
	local rest = area.Height - (if compact then 8 else 40) - self._panel:get_combined_minimum_size().Y
	self._host:set_min_size(Vector2.new(self._gw, math.clamp(60 + rest, 80, 430)))
	self:_rebuild()
	self:_refresh()
	local pn = self._panel
	local sz = pn:get_combined_minimum_size()
	local p = area.Min + (Vector2.new(area.Width, area.Height) - sz) * 0.5
	pn:set_offsets(math.floor(p.X), math.floor(math.max(p.Y, area.Min.Y + 2)), math.floor(p.X), math.floor(math.max(p.Y, area.Min.Y + 2)))
	pn:reset_size()
end

return CardEditor
