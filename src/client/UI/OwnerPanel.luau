--!nonstrict
-- El panel de pruebas del dueño (2026-12-25): dinero, tropas, mejoras... en la partida, y todo desbloqueado,
-- estrellas y cajas en la cuenta. Solo lo abre el botón de la fila de arriba que ve quien tiene el atributo AF_Owner,
-- que pone el servidor; y el servidor comprueba de nuevo quién es en cada orden (ServerMain, OP.OWNER_CMD), así que
-- abrirlo sin permiso no sirve de nada. Solo en español: no lo ve nadie más.
--   OwnerPanel.new(playergui, session, ui) · :toggle() · :say(texto)
local UITheme = require("./UITheme")

local OwnerPanel = {}
OwnerPanel.__index = OwnerPanel

local F_HEAD = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
local F_BODY = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
local AMBER = Color3.fromRGB(240, 194, 104)
local TEXT = Color3.fromRGB(230, 236, 242)
local DIM = Color3.fromRGB(160, 174, 188)
local W, H = 372, 470

local BUTTONS = {
	{ "EN LA PARTIDA" },
	{ { "+1 M de dinero", "gold", 1e6 }, { "+10 M", "gold", 1e7 }, { "+100 M", "gold", 1e8 } },
	{ { "Tropas al máximo", "troops" }, { "Terminar obras", "build" } },
	{ { "Todas las mejoras", "perks" }, { "Todo el arsenal", "arsenal" } },
	{ { "Nadie me ataca (5 min)", "shield" }, { "Mi región entera", "region" } },
	{ { "Conquistar al vecino", "conquer" }, { "Ganar la partida", "win" } },
	{ { "Velocidad ×1", "speed", 1 }, { "×3", "speed", 3 }, { "×10", "speed", 10 } },
	{ "EN TU CUENTA" },
	{ { "Desbloquear todo", "unlock" }, { "Quitármelo todo", "clear", nil, "Toca otra vez: te quedas sin nada, como un jugador nuevo" } },
	{ { "+100.000 estrellas", "stars", 100000 }, { "10 cajas de cada una", "crates", 10 } },
	{ "RECOMPENSA DIARIA, PACK Y PASES" },
	{ { "Ver recompensa diaria", "see", "daily" }, { "Ver pack de iniciación", "see", "starter" } },
	{ { "Ver pase VIP", "see", "vip" }, { "Ver pase semanal", "see", "club" } },
	{ { "Pasar al día siguiente", "daily_next" }, { "Diaria desde el día 1", "daily_reset" } },
	{ { "Poner o quitar el VIP", "test_vip" }, { "Pase semanal: +7 días", "club_add" } },
	{ { "Pase semanal: que queden 2 h", "club_hour" }, { "Quitar el pase semanal", "club_off" } },
	{ "COMO LO VEN LOS DEMÁS" },
	{ { "Entrar como jugador nuevo", "new_player" } },
}

--- Lo que se puede escribir en la barra.
local WORDS = {
	dinero = "gold", oro = "gold", tropas = "troops", obras = "build", mejoras = "perks", arsenal = "arsenal",
	proteger = "shield", region = "region", ["región"] = "region", conquistar = "conquer", ganar = "win",
	velocidad = "speed", estrellas = "stars", cajas = "crates", desbloquear = "unlock", quitar = "clear", vaciar = "clear", nuevo = "new_player",
}

local function new(class: string, props: any, parent: any): any
	local i = Instance.new(class)
	for k, v in props do
		i[k] = v
	end
	i.Parent = parent
	return i
end

local function box(inst: any, color: Color3, stroke: Color3, t: number?)
	inst.BackgroundColor3 = color
	inst.BackgroundTransparency = t or 0
	inst.BorderSizePixel = 0
	new("UICorner", { CornerRadius = UDim.new(0, 2) }, inst)
	return new("UIStroke", { Color = stroke, Transparency = 0.45, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, inst)
end

--- "5m", "2,5 k", "1000" → número.
local function amount(s: string?): number?
	if s == nil then
		return nil
	end
	local num, unit = string.match(string.lower(s), "^([%d%.,]+)%s*([km]?)")
	if num == nil then
		return nil
	end
	-- (con unidad, la coma o el punto son decimales; sin ella, separan miles)
	local v = tonumber((string.gsub(num, if unit == "" then "[%.,]" else ",", if unit == "" then "" else ".")))
	return if v == nil then nil else v * (if unit == "k" then 1e3 elseif unit == "m" then 1e6 else 1)
end

function OwnerPanel.new(playergui: Instance, session: any, ui: any): any
	local self = setmetatable({}, OwnerPanel)
	self.session = session
	self.ui = ui
	self.is_open = false
	local gui = new("ScreenGui", {
		Name = "PanelDueno",
		ResetOnSpawn = false,
		DisplayOrder = 60,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
	}, playergui)
	self.gui = gui
	local f = new("Frame", { Position = UDim2.fromOffset(14, 8), Size = UDim2.fromOffset(W, H), Active = true }, gui)
	box(f, Color3.fromRGB(11, 18, 24), AMBER, 0.06)
	local scale = new("UIScale", {}, f)
	local function fit()
		local s = gui.AbsoluteSize
		if s.Y > 0 then
			-- (en un móvil no cabe entero: los botones se quedan de un tamaño que se puede tocar y la lista se desplaza)
			local k = math.clamp(math.min((s.Y - 16) / H, (s.X - 28) / W), 0.85, 1.15)
			scale.Scale = k
			f.Size = UDim2.fromOffset(W, math.min(H, (s.Y - 16) / k))
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	local function text(t: string, size: number, color: Color3, font: Font, props: any): any
		local l = new("TextLabel", { BackgroundTransparency = 1, Text = t, TextSize = size, TextColor3 = color, FontFace = font, TextXAlignment = Enum.TextXAlignment.Left }, f)
		for k, v in props do
			l[k] = v
		end
		return l
	end
	text("PANEL DE PRUEBAS", 18, TEXT, F_HEAD, { Position = UDim2.fromOffset(14, 8), Size = UDim2.fromOffset(200, 26) })
	text("Solo lo ves tú", 13, DIM, F_BODY, { Position = UDim2.fromOffset(160, 9), Size = UDim2.fromOffset(150, 26) })
	local x = new("TextButton", { Text = "×", TextSize = 22, TextColor3 = TEXT, FontFace = F_BODY, Position = UDim2.fromOffset(W - 42, 6), Size = UDim2.fromOffset(34, 30), BackgroundTransparency = 1 }, f)
	x.Activated:Connect(function()
		self:toggle()
	end)
	-- la barra
	local bar = new("TextBox", {
		Text = "",
		PlaceholderText = "Escribe una orden: dinero 5m",
		PlaceholderColor3 = DIM,
		TextColor3 = TEXT,
		TextSize = 16,
		FontFace = F_BODY,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
		Position = UDim2.fromOffset(14, 40),
		Size = UDim2.fromOffset(W - 28, 34),
	}, f)
	box(bar, Color3.fromRGB(24, 35, 46), AMBER)
	new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, bar)
	bar.FocusLost:Connect(function(enter: boolean)
		if enter and bar.Text ~= "" then
			self:_type(bar.Text)
			bar.Text = ""
		end
	end)
	self._say = text("Escribe o toca un botón. Órdenes: dinero 5m, estrellas 1000, velocidad 3…", 13, DIM, F_BODY, {
		Position = UDim2.fromOffset(14, 78),
		Size = UDim2.fromOffset(W - 28, 32),
		TextWrapped = true,
	})
	local list = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 112),
		Size = UDim2.new(1, 0, 1, -120),
		CanvasSize = UDim2.fromOffset(0, H - 120),
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = AMBER,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, f)
	local y = 2
	for _, row in BUTTONS do
		if type(row[1]) == "string" then
			text(row[1], 13, AMBER, F_HEAD, { Position = UDim2.fromOffset(14, y), Size = UDim2.fromOffset(W - 28, 22), Parent = list })
			y += 25
			continue
		end
		-- (en las de tres, la primera más ancha)
		local gap = 6
		local free = W - 28 - gap * (#row - 1)
		local bx = 14
		for i, b in row do
			local w = if #row == 1 then free elseif #row == 3 then (if i == 1 then free * 0.44 else free * 0.28) else free / 2
			local btn = new("TextButton", { Text = b[1], TextSize = 14, TextColor3 = TEXT, FontFace = F_BODY, TextWrapped = true, Position = UDim2.fromOffset(bx, y), Size = UDim2.fromOffset(w, 32) }, list)
			box(btn, Color3.fromRGB(28, 41, 54), Color3.fromRGB(126, 146, 162))
			local armed = 0
			btn.Activated:Connect(function()
				if b[4] ~= nil and os.clock() - armed > 4 then
					armed = os.clock()
					self:say(b[4])
					return
				end
				armed = 0
				self:run(b[2], b[3])
			end)
			bx += w + gap
		end
		y += 38
	end
	list.CanvasSize = UDim2.fromOffset(0, y)
	return self
end

function OwnerPanel.say(self, t: string)
	self._say.Text = t
	self._say.TextColor3 = AMBER
end

function OwnerPanel.run(self, name: string, value: any)
	if name == "new_player" then
		-- la intro y el tutorial de la primera vez, sin tocar la cuenta (el panel se cierra antes: la intro guarda lo que hay abierto y lo devuelve al acabar)
		self.gui.Enabled = false
		local why = self.ui:play_as_new()
		self.is_open = why ~= nil
		self.gui.Enabled = self.is_open
		if why ~= nil then
			self:say(why)
		end
		return
	end
	if name == "see" then
		-- las ventanas de las ofertas, solo para verlas (las de verdad salen cuando existan en Roblox)
		if self.ui._screen ~= "title" or self.ui.ctx:mp_waiting() then
			self:say("Vuelve al menú principal y toca otra vez.")
			return
		end
		self:toggle()
		if value == "daily" then
			self.ui:open_daily("button")
		else
			self.ui:open_offer(value, "owner", true)
		end
		return
	end
	self:say("Un momento…")
	if not self.session:owner_cmd(name, value) then
		self:say("Sin conexión con el servidor.")
	end
end

function OwnerPanel._type(self, line: string)
	local word, rest = string.match(string.lower(line), "^%s*/?(%S+)%s*(.-)%s*$")
	local name = if word ~= nil then WORDS[word] else nil
	if name == nil then
		self:say("No conozco esa orden. Hay: dinero, tropas, mejoras, arsenal, obras, proteger, región, conquistar, ganar, velocidad, estrellas, cajas, desbloquear, quitar, nuevo.")
		return
	end
	local n = amount(rest)
	if n == nil and (name == "gold" or name == "stars" or name == "speed") then
		self:say("Falta la cantidad. Por ejemplo: " .. word .. (if name == "speed" then " 3" else " 5m"))
		return
	end
	self:run(name, n)
end

function OwnerPanel.toggle(self)
	self.is_open = not self.is_open
	self.gui.Enabled = self.is_open
end

return OwnerPanel
