--!nonstrict
-- Por países: la lista de países que sale al empezar (server: Sim.pick_country). Con su bandera, por
-- orden alfabético; los ya elegidos por otro jugador salen apagados. Pulsar uno lo elige y lleva la
-- cámara hasta él; también vale pulsarlo en el mapa (UIRules.primary).
--   CountryPicker.new(ctx) · apply_layout(top) · refresh()

local UITheme = require("./UITheme")
local W = require("./Widgets")
local GlassPanel = require("./GlassPanel")
local UICtx = require("./UICtx")
local Locale = require("./Locale") :: any
local Defs = UICtx.core("Defs")
local Countries = UICtx.core("Countries")

local CountryPicker = W.class(W.Control)

local function tr(s: string): string
	local f = Locale.tr or Locale.t
	return if type(f) == "function" then f(s) else s
end

function CountryPicker.new(c: any)
	local self = setmetatable({}, CountryPicker.__mt)
	W.Control._init(self)
	self.ctx = c
	self._sig = ""
	self._state = nil
	self:set_mouse_filter(W.MOUSE_IGNORE)
	self:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	local panel = GlassPanel.new(10.0, 10.0, UITheme.R_LG, true, 24)
	self.panel = panel
	self:add_child(panel)
	local v = UITheme.vbox(6)
	panel:add_child(v)
	self._title = UITheme.label("COUNTRIES", 12, 800, UITheme.TEXT, 1.5)
	v:add_child(self._title)
	local host = W.Control.new()
	self._host = host
	v:add_child(host)
	local sf = Instance.new("ScrollingFrame")
	sf.Name = "Countries"
	sf.BackgroundTransparency = 1
	sf.BorderSizePixel = 0
	sf.Active = true
	sf.Size = UDim2.fromScale(1, 1)
	sf.ScrollBarThickness = 5
	sf.ScrollBarImageColor3 = Color3.new(1, 1, 1)
	sf.ScrollBarImageTransparency = 0.6
	sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
	sf.CanvasSize = UDim2.new()
	sf.ScrollingDirection = Enum.ScrollingDirection.Y
	sf.ZIndex = 30
	sf.Parent = host.gui
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 3)
	list.Parent = sf
	self._sf = sf
	self._rows = {} :: { [number]: any }
	self:set_visible(false)
	return self
end

function CountryPicker.apply_layout(self, top: number)
	local ctx = self.ctx
	local compact = ctx.compact
	local w = if compact then 178.0 else 230.0
	local right = 12.0 + ctx.insets.z
	local h = math.min(ctx.vp.Y - ctx.insets.w - top - 12.0, if compact then 400.0 else 560.0)
	self._host:set_min_size(Vector2.new(w - 20.0, math.max(80.0, h - 42.0)))
	local p = self.panel
	p:set_anchors(1, 0, 1, 0)
	p.grow_horizontal = W.GROW_BEGIN
	p.grow_vertical = W.GROW_END
	p:set_offsets(-right, top, -right, top)
	p:reset_size()
end

function CountryPicker._build(self, s: any)
	for _, r in self._rows do
		r.b:Destroy()
	end
	table.clear(self._rows)
	self._state = s
	self._sig = ""
	local Cosmetics = UICtx.data("Cosmetics")
	local k = UITheme.scale
	local list = {}
	for id, nd in Countries.of(s.map.nations or {}) do
		local o = s:get_owner(id)
		if o ~= nil and (o.spawn_tile or -1) >= 0 then
			table.insert(list, { id = id, name = tr(tostring(nd.name)), flag = nd.flag, tile = o.spawn_tile })
		end
	end
	-- (las tildes no cuentan: Á con la A)
	local plain = { ["Á"] = "A", ["É"] = "E", ["Í"] = "I", ["Ó"] = "O", ["Ú"] = "U", ["á"] = "a", ["é"] = "e", ["í"] = "i", ["ó"] = "o", ["ú"] = "u" }
	for _, e in list do
		e.key = string.lower((string.gsub(e.name, utf8.charpattern, plain)))
	end
	table.sort(list, function(a, b)
		return if a.key ~= b.key then a.key < b.key else a.id < b.id
	end)
	local h = math.floor((if self.ctx.touch then 34 else 28) * k)
	for i, e in list do
		local b = Instance.new("TextButton")
		b.Name = "Country" .. e.id
		b.Text = ""
		b.AutoButtonColor = true
		b.BackgroundColor3 = Color3.fromRGB(40, 54, 70)
		b.BackgroundTransparency = 0.45
		b.BorderSizePixel = 0
		b.LayoutOrder = i
		b.Size = UDim2.new(1, -8, 0, h)
		b.ZIndex = 31
		-- su color en el mapa (y encima, la bandera)
		local sw = Instance.new("Frame")
		sw.BorderSizePixel = 0
		sw.BackgroundColor3 = UICtx.color3(s:owner_color(e.id))
		sw.AnchorPoint = Vector2.new(0.5, 0.5)
		sw.Position = UDim2.new(0, math.floor(18 * k), 0.5, 0)
		sw.Size = UDim2.fromOffset(math.floor(14 * k), math.floor(14 * k))
		sw.ZIndex = 31
		sw.Parent = b
		local it = if e.flag ~= nil then Cosmetics.item("flag_" .. string.lower(e.flag)) else nil
		local x = math.floor(6 * k)
		local fw = math.floor(24 * k)
		if it ~= nil then
			local img = Instance.new("ImageLabel")
			img.BackgroundTransparency = 1
			img.Image = Cosmetics.flag_image(it)
			img.ImageRectOffset = Vector2.new(it.x, it.y)
			img.ImageRectSize = Vector2.new(it.w, it.h)
			img.ScaleType = Enum.ScaleType.Fit
			img.AnchorPoint = Vector2.new(0, 0.5)
			img.Position = UDim2.new(0, x, 0.5, 0)
			img.Size = UDim2.fromOffset(fw, math.floor(16 * k))
			img.ZIndex = 32
			img.Parent = b
		end
		local l = Instance.new("TextLabel")
		l.Name = "CountryName"
		l.BackgroundTransparency = 1
		l.FontFace = UITheme.font(600)
		l.TextSize = math.floor(13 * k)
		l.TextColor3 = Color3.new(1, 1, 1)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextTruncate = Enum.TextTruncate.AtEnd
		l.Text = e.name
		l.Position = UDim2.fromOffset(x + fw + math.floor(8 * k), 0)
		l.Size = UDim2.new(1, -(x + fw + math.floor(12 * k)), 1, 0)
		l.ZIndex = 32
		l.Parent = b
		b.Activated:Connect(function()
			local o = s:get_owner(e.id)
			if o == nil or not o.alive or o.kind ~= Defs.KIND_NATION then
				self.ctx:sfx("deny", -4.0)
				return
			end
			self.ctx:send({ type = "spawn", tile = e.tile })
			self.ctx:sfx("spawn")
			self.ctx:world_call("focus_owner", { e.id })
		end)
		b.Parent = self._sf
		self._rows[e.id] = { b = b, l = l, name = e.name }
	end
end

--- A la vista mientras se elige; se rehace solo con una partida nueva.
function CountryPicker.refresh(self)
	local ctx = self.ctx
	local s = ctx.state
	local on = s ~= nil and ctx:by_countries() and s.phase == Defs.PHASE_SPAWN and ctx:me() ~= 0
	if on ~= self.visible then
		self:set_visible(on)
	end
	if not on then
		return
	end
	if self._state ~= s or next(self._rows) == nil then
		self:_build(s)
	end
	local me = ctx:my()
	-- (el mío: el que lleva ahora mi nombre)
	local mine = if me ~= nil and me.spawned then me.spawn_tile else -1
	for id, r in self._rows do
		local o = s:get_owner(id)
		local free = o ~= nil and o.alive and o.kind == Defs.KIND_NATION
		local own = not free and o ~= nil and o.spawn_tile == mine
		local st = if own then "own" elseif free then "free" else "taken"
		if r.st ~= st then
			r.st = st
			r.b.AutoButtonColor = free
			r.b.BackgroundColor3 = if own then UITheme.color3(UITheme.to_rgba(UITheme.AMBER)) else Color3.fromRGB(40, 54, 70)
			r.b.BackgroundTransparency = if own then 0.1 elseif free then 0.45 else 0.8
			r.l.TextColor3 = if own then Color3.fromRGB(16, 20, 26) else Color3.new(1, 1, 1)
			r.l.TextTransparency = if st == "taken" then 0.6 else 0
		end
	end
end

return CountryPicker
