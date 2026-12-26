--!nonstrict
-- La apertura de una caja (Data/Crates), a pantalla completa: cae y espera cerrada, dando saltitos, hasta que el
-- jugador la toca (2026-12-25); entonces tiembla y se abre la tapa; de dentro sale la ruleta, que corre y se va frenando hasta lo que ha tocado; golpe de luz del color de su
-- rareza y se enseña en grande, con PONER / ABRIR OTRA / CERRAR. Después, tocar no hace nada: no se puede saltar
-- (the owner: alguno lo haría sin querer).
-- Lo que ha tocado lo decide el servidor antes de que corra; el resto de la ruleta sale con las mismas probabilidades.
--   :play(id de la caja) · :resolve(id de la cosa) · :refresh() · :close(quiet?) · señales: again(id), closed

local Tr = (require("./Locale") :: any).t
local W = require("./Widgets")
local UITheme = require("./UITheme")
local UICtx = require("./UICtx")
local Kit = require("./ShopKit")
local Models = require("./Models")
local ItemArt = require("./ItemArt")
local Prices = require("./Prices")
local FX = require(game:GetService("ReplicatedStorage"):WaitForChild("Airfront").Assets.ArsenalFx) :: any
local Signal = UITheme.core("Signal")

local CrateOpening = W.class(W.Control)

--- Lo que tiembla como poco antes de abrirse (s).
CrateOpening.SHAKE_S = 0.9
--- Mientras espera: cada cuánto da un salto y lo que dura (s).
CrateOpening.HOP_EVERY = 1.9
CrateOpening.HOP_S = 0.65
--- La ruleta (2026-12-25: más larga, más rápida al salir y mucho rato yendo lenta): FAST_S segundos a toda
--- velocidad (FAST fichas por segundo; a más, con 60 fotogramas parece que va hacia atrás) y BRAKE_S frenando. Al
--- frenar, lo que queda es CRAWL·x² + (el resto)·x⁵, con x de 1 a 0: el x⁵ quita la carrera pronto y el x² deja el
--- final lento, unas siete fichas en los últimos cuatro segundos y la última en segundo y medio.
CrateOpening.FAST_S = 1.4
CrateOpening.FAST = 29
CrateOpening.BRAKE_S = 8
CrateOpening.CRAWL = 24
CrateOpening.SPIN_S = CrateOpening.FAST_S + CrateOpening.BRAKE_S
--- (el resto sale de que no dé un tirón al empezar a frenar)
local BURST = (CrateOpening.FAST * CrateOpening.BRAKE_S - 2 * CrateOpening.CRAWL) / 5
local RUN = CrateOpening.FAST * CrateOpening.FAST_S + CrateOpening.CRAWL + BURST
--- En qué ficha se para.
CrateOpening.STOP_AT = 107
--- Las fichas que hay siempre hechas: las que caben a lo ancho y una de más a cada lado.
CrateOpening.CELLS = 11

--- Cuánto del camino lleva la ruleta (0..1) a los `t` segundos.
function CrateOpening.travel(t: number): number
	if t <= CrateOpening.FAST_S then
		return CrateOpening.FAST * t / RUN
	end
	local x = math.max(0, 1 - (t - CrateOpening.FAST_S) / CrateOpening.BRAKE_S)
	return 1 - (CrateOpening.CRAWL * x ^ 2 + BURST * x ^ 5) / RUN
end

local px, new = Kit.px, Kit.new
local rgb = Color3.fromRGB
local CENTER = Enum.TextXAlignment.Center
local MID = Vector2.new(0.5, 0.5)

function CrateOpening.new(c: any)
	local self = setmetatable({}, CrateOpening.__mt)
	W.Control._init(self)
	self.ctx = c
	self.again = Signal.new()
	self.closed = Signal.new()
	self.is_open = false
	self._gen = 0
	self:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	self:set_mouse_filter(W.MOUSE_STOP)
	self:set_visible(false)
	self.bg = new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1) }, self.gui)
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(rgb(14, 22, 31), rgb(6, 10, 15)) }, self.bg)
	self.bg.Activated:Connect(function()
		self:_tap()
	end)
	-- (con mando o teclado, sin apuntar a nada)
	game:GetService("UserInputService").InputBegan:Connect(function(i: InputObject)
		local k = i.KeyCode
		if self._idle and (k == Enum.KeyCode.ButtonA or k == Enum.KeyCode.Space or k == Enum.KeyCode.Return) then
			self:_tap()
		end
	end)
	local function glow(id: string, z: number): any
		return new("ImageLabel", { BackgroundTransparency = 1, Image = id, AnchorPoint = MID, ImageTransparency = 1, ZIndex = z }, self.gui)
	end
	self._halo = glow("rbxassetid://105030398601962", 2)
	self._ring = glow(FX.ring.id, 6)
	self._stage = Kit.box(self.gui, { AnchorPoint = MID, ZIndex = 3 })
	self._beam = glow(FX.glow.id, 4)
	-- (al salir el premio, la caja queda a oscuras detrás)
	self._veil = new("Frame", { BackgroundColor3 = rgb(6, 10, 15), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, self.gui)
	new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.4, 0.75),
		NumberSequenceKeypoint.new(0.62, 0.12),
		NumberSequenceKeypoint.new(1, 0.05),
	}) }, self._veil)
	-- mientras espera a que la toquen
	self._title = Kit.text(self.gui, "", 40, Kit.WHITE, { FontFace = Kit.HEAD, TextXAlignment = CENTER, ZIndex = 5, Visible = false })
	self._hint = Kit.text(self.gui, "TAP TO OPEN", 34, Kit.AMBER_HI, { FontFace = Kit.HEAD, TextXAlignment = CENTER, ZIndex = 5, Visible = false })
	-- la ruleta
	local r: any = { cells = {}, items = {}, p = 0 }
	self._reel = r
	r.box = Kit.box(self.gui, { AnchorPoint = MID, ClipsDescendants = true, ZIndex = 6, Visible = false })
	new("Frame", { BackgroundColor3 = rgb(7, 12, 17), BackgroundTransparency = 0.12, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, r.box)
	r.band = Kit.box(r.box, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), ZIndex = 2 })
	for i = 1, CrateOpening.CELLS do
		local f = new("Frame", { BackgroundColor3 = rgb(20, 30, 40), ClipsDescendants = true }, r.band)
		local cell: any = { gui = f }
		-- (la luz de la rareza sube desde la raya de abajo)
		cell.glow = new("Frame", { Size = UDim2.fromScale(1, 1), ZIndex = 1 }, f)
		new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.35, 0.92),
			NumberSequenceKeypoint.new(1, 0.45),
		}) }, cell.glow)
		cell.art = ItemArt.new(f, 2)
		cell.line = new("Frame", { ZIndex = 3 }, f)
		r.cells[i] = cell
	end
	-- (los lados se pierden en lo oscuro)
	for i = 0, 1 do
		local f = new("Frame", {
			BackgroundColor3 = rgb(7, 12, 17),
			AnchorPoint = Vector2.new(i, 0),
			Position = UDim2.fromScale(i, 0),
			Size = UDim2.fromScale(0.24, 1),
			ZIndex = 4,
		}, r.box)
		new("UIGradient", { Rotation = 180 * i, Transparency = NumberSequence.new(0, 1) }, f)
	end
	for i = 0, 1 do
		new("Frame", { BackgroundColor3 = Kit.LINE, BackgroundTransparency = 0.4, AnchorPoint = Vector2.new(0, i), Position = UDim2.fromScale(0, i), Size = UDim2.new(1, 0, 0, 2), ZIndex = 5 }, r.box)
	end
	r.mark = Kit.box(self.gui, { AnchorPoint = MID, ZIndex = 7, Visible = false })
	r.needle = new("Frame", { BackgroundColor3 = Kit.AMBER_HI, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0) }, r.mark)
	r.tips = {}
	for i = 0, 1 do
		r.tips[i + 1] = new("Frame", { BackgroundColor3 = Kit.AMBER_HI, AnchorPoint = MID, Position = UDim2.fromScale(0.5, i), Rotation = 45, ZIndex = 2 }, r.mark)
	end
	-- lo que ha salido
	local p: any = {}
	self._prize = p
	p.box = Kit.box(self.gui, { AnchorPoint = MID, ZIndex = 8, Visible = false })
	p.scale = new("UIScale", {}, p.box)
	p.frame = new("Frame", { BackgroundColor3 = rgb(16, 25, 34), AnchorPoint = Vector2.new(0.5, 1) }, p.box)
	new("UICorner", { CornerRadius = UDim.new(0, 4) }, p.frame)
	p.stroke = new("UIStroke", { Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p.frame)
	p.art = ItemArt.new(p.frame, 1, true)
	p.rar = Kit.text(p.box, "", 20, Kit.WHITE, { FontFace = Kit.HEAD, TextXAlignment = CENTER })
	p.name = Kit.text(p.box, "", 48, Kit.WHITE, { FontFace = Kit.HEAD, TextXAlignment = CENTER })
	p.kind = Kit.text(p.box, "", 18, Kit.GREY, { TextXAlignment = CENTER })
	self._flash = new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 9 }, self.gui)
	self._row = Kit.box(self.gui, { ZIndex = 10, Visible = false })
	self._wear = Kit.button(c, self._row, "gold", 1)
	self._again = Kit.button(c, self._row, "dark", 1)
	self._x = Kit.button(c, self._row, "dark", 1)
	self._wear.press = function()
		local it, s = self._item, c.session
		if it ~= nil and s ~= nil and s:equip(it.kind, it.id) then
			s.inventory.equipped[it.kind] = it.id
			self:refresh()
		end
	end
	self._again.press = function()
		self.again:Fire(self._crate.id)
	end
	self._x.press = function()
		self:close()
	end
	return self
end

--- Un toque: abre la caja que espera (y nada más).
function CrateOpening._tap(self)
	self._idle = false
end

--- Espera `t` segundos; false si esta apertura ya no es la que se ve.
function CrateOpening._wait(self, gen: number, t: number): boolean
	local till = os.clock() + t
	while os.clock() < till do
		task.wait()
		if self._gen ~= gen then
			return false
		end
	end
	return self._gen == gen
end

--- Cada fotograma durante `t` segundos: f(0..1).
function CrateOpening._over(self, gen: number, t: number, f: (number) -> ()): boolean
	local t0 = os.clock()
	while true do
		local k = math.min((os.clock() - t0) / t, 1)
		f(k)
		if k >= 1 then
			return true
		end
		task.wait()
		if self._gen ~= gen then
			return false
		end
	end
end

function CrateOpening.play(self, crate_id: string)
	self._gen += 1
	self._crate = UICtx.data("Crates").item(crate_id)
	self._got, self._item, self._idle = nil, nil, false
	self._title.Visible, self._hint.Visible = false, false
	Kit.set(self._title, self._crate.name)
	-- (lo que tenía antes de abrirla: con eso se llena la ruleta)
	self._had = table.clone(Kit.inv(self).owned)
	self._reel.box.Visible, self._reel.mark.Visible = false, false
	self.is_open = true
	self:set_visible(true)
	self._prize.box.Visible = false
	self._row.Visible = false
	self._veil.BackgroundTransparency = 1
	if self._view ~= nil then
		self._view.destroy()
	end
	self._view = Models.view(self._stage, "crate_" .. crate_id, 1)
	self:apply_layout()
	self._halo.ImageColor3 = Models.CRATES[crate_id].glow
	self._halo.ImageTransparency = 0.7
	self._beam.ImageTransparency = 1
	self._ring.ImageTransparency = 1
	task.spawn(self._run, self, self._gen)
end

function CrateOpening.resolve(self, id: string)
	self._got = id
end

function CrateOpening._run(self, gen: number)
	local st, v = self._stage, self._view
	local c = self._center
	local function out(k: number): number
		return 1 - (1 - k) ^ 3
	end
	-- cae y rebota un poco
	if not self:_over(gen, 0.42, function(k)
		local y = if k < 0.7 then -(1 - (k / 0.7) ^ 2) * self._h * 0.75 else -math.sin((k - 0.7) / 0.3 * math.pi) * self._h * 0.035
		st.Position = UDim2.fromOffset(c.X, c.Y + y)
	end) then
		return
	end
	-- espera cerrada: flota, se gira despacio y cada poco da un salto y se le escapa luz por la tapa
	local lid = v.model.Lid
	local hinge = lid:GetPivot()
	local sway = 0
	self._idle = true
	self._title.Visible, self._hint.Visible = true, true
	self._beam.ImageColor3 = self._halo.ImageColor3:Lerp(Color3.new(1, 1, 1), 0.35)
	local t0 = os.clock()
	while self._idle do
		local t = os.clock() - t0
		c = self._center
		local u = (t % CrateOpening.HOP_EVERY - (CrateOpening.HOP_EVERY - CrateOpening.HOP_S)) / CrateOpening.HOP_S
		local hop = if u > 0 then math.sin(u * math.pi) else 0
		sway = math.sin(t * 0.9) * 7
		v.spin(sway + math.sin(t * 40) * 2.4 * hop)
		st.Rotation = math.sin(t * 33) * 1.8 * hop
		lid:PivotTo(hinge * CFrame.Angles(math.rad(9 * hop * (0.7 + 0.3 * math.sin(t * 40))), 0, 0))
		st.Position = UDim2.fromOffset(c.X, c.Y - self._h * (0.008 * math.sin(t * 2.4) + 0.03 * hop))
		self._halo.ImageTransparency = 0.62 - 0.08 * math.sin(t * 2.4) - 0.2 * hop
		self._beam.Position = UDim2.fromOffset(c.X, c.Y - self._h * 0.09)
		self._beam.Size = UDim2.fromOffset(self._h * 0.5, self._h * 0.26)
		self._beam.ImageTransparency = 1 - 0.45 * hop
		local dim = 0.2 - 0.2 * math.cos(t * 3.4)
		self._hint.TextTransparency = dim
		task.wait()
		if self._gen ~= gen then
			return
		end
	end
	self._title.Visible, self._hint.Visible = false, false
	st.Rotation = 0
	lid:PivotTo(hinge)
	self._beam.ImageTransparency = 1
	self._beam.Position = UDim2.fromOffset(c.X, c.Y)
	-- la ha tocado: tiembla, cada vez más, hasta que el servidor dice qué ha salido
	t0 = os.clock()
	while self._got == nil or os.clock() - t0 < CrateOpening.SHAKE_S do
		local t = os.clock() - t0
		local a = math.min(t / CrateOpening.SHAKE_S, 1)
		v.spin(sway * (1 - a) + math.sin(t * 34) * 3.2 * a)
		st.Position = UDim2.fromOffset(c.X + math.sin(t * 41) * px(3) * a, c.Y)
		self._halo.ImageTransparency = 0.7 - 0.3 * a
		task.wait()
		if self._gen ~= gen then
			return
		end
	end
	local it = UICtx.data("Catalog").item(self._got)
	if it == nil then
		self:close()
		return
	end
	self._item = it
	local rar = UICtx.data("Catalog").RARITIES[it.rarity]
	local big = rar.order >= 3
	local H = self._h
	local r = self._reel
	st.Position = UDim2.fromOffset(c.X, c.Y)
	-- se abre y sale la ruleta, que se despliega; la caja baja y queda detrás
	self:_load_reel(it)
	self._flash.BackgroundTransparency = 0.6
	Kit.tween(self._flash, 0.4, { BackgroundTransparency = 1 })
	r.box.Visible, r.mark.Visible = true, true
	if not self:_over(gen, 0.5, function(k)
		local e = out(k)
		lid:PivotTo(hinge * CFrame.Angles(math.rad(112 * math.min(1, e * 1.12)), 0, 0))
		v.spin(0)
		st.Position = UDim2.fromOffset(c.X, c.Y + H * 0.24 * e)
		self._veil.BackgroundTransparency = 1 - 0.6 * k
		r.box.Size = UDim2.fromOffset(r.w, r.h * math.max(0.02, e))
		r.mark.Size = UDim2.fromOffset(r.mark.Size.X.Offset, r.h * math.max(0.02, e))
	end) then
		return
	end
	-- corre deprisa y se frena poco a poco; se para en cualquier punto de la ficha y se centra en ella
	local from, stop = r.p, CrateOpening.STOP_AT
	local at = stop + (math.random() - 0.5) * 0.84
	-- (un tic por cada ficha que cruza la aguja: seguidos al principio, sueltos y algo más fuertes al frenar)
	local under = math.floor(from + 0.5)
	if not self:_over(gen, CrateOpening.SPIN_S, function(k)
		local p = from + (at - from) * CrateOpening.travel(k * CrateOpening.SPIN_S)
		self:_roll_to(p)
		local now = math.floor(p + 0.5)
		if now ~= under then
			under = now
			self.ctx:sfx("reel_tick", 4 * k, 0.02)
		end
	end) then
		return
	end
	if not self:_over(gen, 0.32, function(k)
		self:_roll_to(at + (stop - at) * out(k))
	end) then
		return
	end
	if not self:_wait(gen, 0.3) then
		return
	end
	-- golpe de luz del color de la rareza, y lo que ha tocado crece hasta ponerse en medio
	self.ctx:sfx("unlock")
	self._halo.ImageColor3 = rar.color
	self._beam.ImageColor3 = rar.color:Lerp(Color3.new(1, 1, 1), 0.35)
	self._ring.ImageColor3 = rar.color
	self._flash.BackgroundTransparency = if big then 0.25 else 0.55
	Kit.tween(self._flash, 0.45, { BackgroundTransparency = 1 })
	self:_dress(it, rar)
	local p = self._prize
	p.box.Visible = true
	r.box.Visible, r.mark.Visible = false, false
	if not self:_over(gen, 0.55, function(k)
		local e = out(k)
		self._halo.ImageTransparency = 0.4 - 0.2 * e
		self._halo.Size = UDim2.fromOffset(H * (1.1 + 0.7 * e), H * (1.1 + 0.7 * e))
		self._beam.ImageTransparency = 0.1 + 0.5 * k
		self._beam.Size = UDim2.fromOffset(H * (0.3 + 0.9 * e), H * (0.3 + 0.9 * e))
		self._ring.ImageTransparency = 0.2 + 0.8 * k
		self._ring.Size = UDim2.fromOffset(H * 1.6 * e, H * 1.6 * e)
		st.Position = UDim2.fromOffset(c.X, c.Y + H * (0.24 + 0.06 * e))
		self._veil.BackgroundTransparency = 0.4 * (1 - k)
		p.scale.Scale = 0.55 + 0.45 * e
		p.box.Position = UDim2.fromOffset(c.X, self._prize_y + (r.y + r.h / 2 - self._prize_y) * (1 - e))
	end) then
		return
	end
	-- (un momento antes de los botones: un toque de más no abre otra)
	if not self:_wait(gen, 0.35) then
		return
	end
	self:refresh()
	self._row.Visible = true
	local at = self._row.Position
	self._row.Position = at + UDim2.fromOffset(0, px(20))
	Kit.tween(self._row, 0.2, { Position = at })
end

-- =============================================================================================
-- La ruleta
-- =============================================================================================

--- Echa las fichas: `it` en STOP_AT; las demás, con las probabilidades de la caja para este jugador.
function CrateOpening._load_reel(self, it: any)
	local r = self._reel
	local Crates = UICtx.data("Crates")
	table.clear(r.items)
	for i = 1, CrateOpening.STOP_AT + CrateOpening.CELLS do
		r.items[i] = Crates.roll(self._crate, self._had, math.random(), math.random(), math.random()) or it
	end
	r.items[CrateOpening.STOP_AT] = it
	for _, cell in r.cells do
		cell.at = nil
	end
	self:_roll_to(CrateOpening.CELLS / 2)
end

--- Pone la ficha `p` (con decimales) bajo la aguja. Las que se salen por un lado vuelven por el otro.
function CrateOpening._roll_to(self, p: number)
	local r = self._reel
	r.p = p
	if r.cw == nil then
		return
	end
	local n = #r.cells
	local first = math.floor(p - n / 2) + 1
	local R = UICtx.data("Catalog").RARITIES
	for i = first, first + n - 1 do
		local cell = r.cells[i % n + 1]
		local it = r.items[i]
		cell.gui.Visible = it ~= nil
		if it ~= nil then
			if cell.at ~= i then
				cell.at = i
				local color = R[it.rarity].color
				cell.line.BackgroundColor3, cell.glow.BackgroundColor3 = color, color
				cell.art.set(it)
				self:_place_art(cell, it)
			end
			cell.gui.Position = UDim2.fromOffset(math.floor(r.w / 2 + (i - p) * (r.cw + r.gap) - r.cw / 2), 0)
		end
	end
end

function CrateOpening._place_art(self, cell: any, it: any)
	local r = self._reel
	local lh = px(6)
	local w, h = r.cw, r.ch - lh
	-- (fichas y letreros son apaisados: en medio, con aire arriba y abajo)
	local ah = if it.kind == "card" then math.floor(w * 0.42) elseif it.kind == "title" then math.floor(w * 0.36) else h
	cell.art.place(0, math.floor((h - ah) / 2), w, ah)
end

function CrateOpening._place_reel(self, vw: number)
	local r = self._reel
	r.ch = px(164)
	r.cw, r.gap = math.floor(r.ch * 1.36), px(8)
	-- (en pantallas muy anchas la tira no llega a los lados)
	r.w = math.min(vw, math.floor((r.cw + r.gap) * (CrateOpening.CELLS - 2)))
	r.h = r.ch + px(28)
	r.y = math.floor(self._h * 0.17)
	r.box.Position = UDim2.fromOffset(self._center.X, r.y + r.h // 2)
	r.box.Size = UDim2.fromOffset(r.w, r.h)
	r.band.Size = UDim2.new(1, 0, 0, r.ch)
	r.mark.Position = r.box.Position
	r.mark.Size = UDim2.fromOffset(px(16), r.h)
	r.needle.Size = UDim2.new(0, math.max(2, px(3)), 1, 0)
	for _, t in r.tips do
		t.Size = UDim2.fromOffset(px(13), px(13))
	end
	for _, cell in r.cells do
		cell.gui.Size = UDim2.fromOffset(r.cw, r.ch)
		cell.line.Position = UDim2.new(0, 0, 1, -px(6))
		cell.line.Size = UDim2.new(1, 0, 0, px(6))
		local it = if cell.at ~= nil then r.items[cell.at] else nil
		if it ~= nil then
			self:_place_art(cell, it)
		end
	end
	if #r.items > 0 then
		self:_roll_to(r.p)
	end
end

-- =============================================================================================

--- Llena la tarjeta con lo que ha salido.
function CrateOpening._dress(self, it: any, rar: any)
	local p = self._prize
	p.stroke.Color = rar.color
	p.art.set(it)
	Kit.set(p.rar, rar.name)
	p.rar.TextColor3 = rar.color:Lerp(Color3.new(1, 1, 1), 0.15)
	Kit.set(p.name, it.name)
	Kit.set(p.kind, require("./Store").KIND_NAME[it.kind])
	self:_place_prize()
end

function CrateOpening._place_prize(self)
	local p, it = self._prize, self._item
	if it == nil then
		return
	end
	local w, h = px(390), px(254)
	if it.kind == "card" then
		w, h = px(640), px(160)
	elseif it.kind == "title" then
		w, h = px(460), px(110)
	end
	p.frame.Size = UDim2.fromOffset(w, h)
	p.frame.Position = UDim2.fromOffset(0, 0)
	p.art.place(0, 0, w, h)
	for _, l in { p.rar, p.name, p.kind } do
		Kit.size(l)
		l.AnchorPoint = Vector2.new(0.5, 0)
	end
	Kit.place(p.rar, 0, px(12), px(700), px(26))
	Kit.place(p.name, 0, px(36), px(800), px(56))
	Kit.place(p.kind, 0, px(92), px(700), px(24))
end

--- Los botones, según lo que tiene y lo que lleva puesto.
function CrateOpening.refresh(self)
	local it = self._item
	if not self.is_open or it == nil then
		return
	end
	local inv = Kit.inv(self)
	local worn = inv.equipped[it.kind] == it.id
	self._wear.set(if worn then "EQUIPPED" else "EQUIP", { kind = if worn then "dark" else "gold", on = not worn })
	local more = #UICtx.data("Crates").odds(self._crate, inv.owned) > 0
	local crate, s = self._crate, self.ctx.session
	local paid = s ~= nil and type(s.credits) == "table" and (s.credits[UICtx.data("Crates").credit(crate)] or 0) > 0
	local sub, on
	if paid then
		sub, on = "Yours to open", more
	elseif crate.stars ~= nil then
		sub, on = Kit.num(crate.stars) .. " ★", more and (inv.stars or 0) >= crate.stars
	else
		local pr = UICtx.data("Products")[crate.product]
		sub, on = Kit.num(Prices.robux(crate.product)) .. " Robux", more and pr ~= nil and pr.id ~= 0
	end
	self._again.set("OPEN ANOTHER", { sub = sub, on = on })
	self._x.set("CLOSE")
end

function CrateOpening.close(self, _quiet: boolean?)
	if not self.is_open then
		return
	end
	self._gen += 1
	self._idle = false
	self.is_open = false
	self:set_visible(false)
	self.closed:Fire()
end

function CrateOpening.apply_layout(self)
	if not self.is_open then
		return
	end
	local ctx = self.ctx
	local s = UITheme.scale
	local a = ctx:clear_rect()
	local aw, ah = a.Width * s, a.Height * s
	Kit.u = if ctx.compact == true then math.min(aw / 1000, ah / 500) else math.min(aw / 1240, ah / 690)
	local vw, vh = ctx.vp.X * s, ctx.vp.Y * s
	self._h = vh
	self._center = Vector2.new(math.floor(vw / 2), math.floor(vh * 0.5))
	local c = self._center
	local size = math.floor(vh * 0.56)
	self._stage.Size = UDim2.fromOffset(math.floor(size * 1.5), size)
	self._stage.Position = UDim2.fromOffset(c.X, c.Y)
	if self._view ~= nil then
		self._view.fit(1.5, true)
	end
	for _, g in { self._halo, self._beam, self._ring } do
		g.Position = UDim2.fromOffset(c.X, c.Y)
	end
	self._halo.Size = UDim2.fromOffset(math.floor(vh * 1.1), math.floor(vh * 1.1))
	self._prize_y = math.floor(vh * 0.5)
	Kit.size(self._title)
	Kit.size(self._hint)
	Kit.place(self._title, c.X - px(450), vh * 0.13, px(900), px(50))
	Kit.place(self._hint, c.X - px(450), vh * 0.83, px(900), px(40))
	self:_place_reel(vw)
	self._prize.box.Position = UDim2.fromOffset(c.X, self._prize_y)
	self:_place_prize()
	local bh, gap = px(58), px(14)
	local ws = { px(210), px(250), px(170) }
	local total = ws[1] + ws[2] + ws[3] + gap * 2
	Kit.place(self._row, c.X - total / 2, a.Max.Y * s - bh - px(18), total, bh)
	local x = 0
	for i, b in { self._wear, self._again, self._x } do
		b.place(x, 0, ws[i], bh, 23)
		x += ws[i] + gap
	end
end

return CrateOpening
