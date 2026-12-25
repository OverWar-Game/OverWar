--!nonstrict
-- La intro del juego (2026-12-25): la primera vez que alguien entra, su avatar está al mando de la
-- última base del mundo. La flota enemiga le da diez segundos y abre fuego; el botón lo pulsa el jugador
-- (si no, se pulsa solo al llegar la cuenta a cero); el misil sube a las nubes, y al abrirse está el mapa del mundo con la pregunta "¿Eres capaz de conquistar el mundo?". Las nubes
-- se cierran y se abren ya dentro de la partida con el tutorial.
--
--   Intro.new(ui)      ui: UIRoot
--   :play("first")     la primera vez. Acaba en la partida con el tutorial; si se salta, sigue en ella sin explicaciones
--   :play("replay")    desde Ajustes: igual, pero al saltar el tutorial se sale de la partida y vuelve al menú
--   :skip()            el botón SALTAR (desde el primer segundo)
--   .active            mientras se ve
--
-- La parte 3D es UI/IntroScene; aquí van el tiempo, los textos, el sonido, las nubes de la pantalla y el
-- paso al mapa y a la partida. Mientras se ve la parte 3D, el mapa y el mundo de fondo del lobby
-- duermen (MapView.asleep, Session.asleep). Si algo falla, se va derecho a la partida.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local IntroScene = require("./IntroScene")
local Locale = require("./Locale")
local UICtx = require("./UICtx")
local LowPower = require("../Map/LowPower")
local Art = require(game:GetService("ReplicatedStorage"):WaitForChild("Airfront").Assets.IntroArt)

local CUT = IntroScene.CUT
local RGB = Color3.fromRGB

local Intro = {}
Intro.__index = Intro

--- El mapa, la pregunta (con el último golpe de la música) y el cierre.
Intro.MAP = CUT.finish
Intro.QUESTION = CUT.press + 16.5
Intro.DIVE = Intro.QUESTION + 3.3
--- La cuenta atrás de la flota: si no pulsa el botón, se pulsa solo al llegar a cero.
Intro.COUNT_S = 10
Intro.AUTO_PRESS_S = Intro.COUNT_S - (CUT.hold - CUT.count)
Intro.LOAD_MAX_S = 9
Intro.STEP = "OverWarIntro"

local GOLD = RGB(240, 194, 104)
local AMBER = RGB(222, 170, 72)
local RED = RGB(255, 92, 78)
local WHITE = RGB(240, 243, 246)
local NIGHT = RGB(24, 35, 54)
local F_HEAD = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
local F_BODY = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)

--- { desde, hasta, quién habla, texto, su murmullo { cuál (IntroArt.murmurs), desde qué segundo } }
local LINES = {
	{ 0.7, 2.6, nil, "The whole world has fallen." },
	{ 2.85, 4.55, nil, "Only one base is left." },
	{ CUT.watch + 0.5, CUT.watch + 2.7, nil, "And you are in command." },
	{ CUT.fleet + 0.4, CUT.fleet + 2.9, "fleet", "Surrender. We have forty ships.", { 1, 0 } },
	{ CUT.fleet + 3.0, CUT.fleet + 4.9, "fleet", "You have ten seconds.", { 2, 0 } },
	{ CUT.shells + 0.2, CUT.shells + 2.2, "base", "Commander! They're firing at us!", { 3, 0 } },
	{ CUT.face + 0.15, CUT.face + 1.5, "fleet", "And what do you have?", { 1, 1.9 } },
	{ CUT.console + 0.15, CUT.press + 0.3, "you", "A button." },
	{ CUT.silo + 0.15, CUT.silo + 1.9, "base", "Launch confirmed.", { 1, 0 } },
	{ CUT.press + 7.65, CUT.press + 8.8, "fleet", "What is THAT?!", { 3, 0 } },
	{ CUT.press + 8.85, CUT.press + 10.55, "fleet", "Fall back! FALL BACK!", { 3, 1.7 } },
}
--- Si tarda en pulsar.
local HURRY = { 0, math.huge, "base", "Commander, now!", { 2, 0 } }
local HURRY_AT = 0.9
local WHO = {
	fleet = { "ENEMY FLEET", RED },
	base = { "OUR BASE", GOLD },
	you = { "YOU", GOLD },
}
--- Letras por segundo al escribirse una frase.
local TYPE_CPS = 22

--- { segundo, sonido, volumen (1 = el suyo) }
local CUES = {
	{ 0.5, "beep", 0.8 },
	{ 2.7, "beep", 0.8 },
	{ CUT.watch, "drone", 1 },
	{ CUT.watch + 0.5, "thunder", 0.9 },
	{ CUT.watch + 2.3, "horn", 1 },
	{ CUT.fleet + 0.2, "radio", 1 },
	{ CUT.fleet + 2.4, "thunder", 0.5 },
	{ CUT.fleet + 2.85, "radio", 0.8 },
	{ CUT.fleet + 4.55, "cannon", 1 },
	{ CUT.shells + 0.5, "splash", 0.8 },
	{ CUT.shells + 0.95, "splash", 0.7 },
	{ CUT.shells + 1.35, "splash", 0.7 },
	{ CUT.shells + 1.75, "splash", 1.1 },
	{ CUT.face, "klaxon", 0.9 },
	{ CUT.face + 0.05, "radio", 0.8 },
	{ CUT.console + 0.6, "klaxon", 0.7 },
	{ CUT.isle + 0.42, "switch", 1 },
	{ CUT.isle + 0.95, "switch", 0.8 },
	{ CUT.isle + 1.55, "switch", 0.8 },
	{ CUT.isle + 1.7, "klaxon", 1 },
	{ CUT.silo, "hatch", 1 },
	{ CUT.silo + 0.55, "launch", 1 },
	{ CUT.jets - 0.6, "jet", 1 },
	{ CUT.rain - 0.2, "whoosh", 1 },
	{ CUT.rain + 0.55, "static", 1 },
	{ CUT.climb - 0.1, "rise", 1 },
	{ Intro.QUESTION, "impact", 0.8 },
	{ Intro.DIVE, "dive", 1 },
}
--- Se oyen encima de sí mismos.
local MANY = { splash = true, cannon = true }

local function k01(a: number, b: number, x: number): number
	return math.clamp((x - a) / (b - a), 0, 1)
end
local function smooth(a: number, b: number, x: number): number
	local k = k01(a, b, x)
	return k * k * (3 - 2 * k)
end
local function lerp(a: number, b: number, k: number): number
	return a + (b - a) * k
end

local function new(class: string, props: any, parent: Instance?): any
	local i = Instance.new(class)
	for k, v in props do
		(i :: any)[k] = v
	end
	if parent then
		i.Parent = parent
	end
	return i
end

function Intro.new(ui: any): any
	local self = setmetatable({}, Intro)
	self.ui = ui
	self.ctx = ui.ctx
	self.active = false
	if RunService:IsStudio() then
		-- pruebas en Studio: el atributo AF_DEV_INTRO de Workspace ("first", "replay", "skip") la maneja
		workspace:GetAttributeChangedSignal("AF_DEV_INTRO"):Connect(function()
			local v = workspace:GetAttribute("AF_DEV_INTRO")
			if v == "skip" then
				self:skip()
			elseif v == "first" or v == "replay" then
				self:play(v)
			end
		end)
	end
	return self
end

-- ---------------------------------------------------------------------------------------------
-- La pantalla
-- ---------------------------------------------------------------------------------------------

function Intro._label(self: any, parent: Instance, size: number, color: Color3, font: Font): any
	local l = new("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		FontFace = font,
		TextSize = size,
		TextColor3 = color,
		Text = "",
		TextWrapped = true,
	}, parent)
	new("UIStroke", { Color = RGB(4, 8, 14), Transparency = 0.35, Thickness = 2 }, l)
	return l
end

function Intro._make_gui(self: any)
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = new("ScreenGui", {
		Name = "OverWarIntro",
		DisplayOrder = 90,
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.None,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	self.gui = gui
	-- (recoge los toques: nada de lo de debajo se entera)
	self.catch = new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Selectable = false,
		ZIndex = 1,
	}, gui)
	self.catch.Activated:Connect(function()
		self:_press()
	end)
	-- un velo para leer la pregunta sobre el mapa
	self.veil = new("Frame", { BackgroundColor3 = RGB(6, 11, 19), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 2 }, gui)
	-- las nubes
	local sky = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, ClipsDescendants = true }, gui)
	self.sky = sky
	self.fog = new("Frame", { BackgroundColor3 = NIGHT, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, sky)
	self.puffs = {}
	local rng = Random.new(3)
	local cols, rows = 5, 3
	if self.low then
		cols, rows = 3, 2
	end
	for i = 0, cols - 1 do
		for j = 0, rows - 1 do
			local x = (i + 0.5) / cols + rng:NextNumber(-0.06, 0.06)
			local y = (j + 0.5) / rows + rng:NextNumber(-0.06, 0.06)
			local im = new("ImageLabel", {
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Image = if (i + j) % 2 == 0 then Art.cloud1 else Art.cloud2,
				ImageColor3 = RGB(120, 142, 182):Lerp(RGB(74, 92, 128), rng:NextNumber()),
				ImageTransparency = 1,
				Rotation = rng:NextNumber(-25, 25),
				ZIndex = 2,
			}, sky)
			table.insert(self.puffs, { im = im, x = x, y = y, w = rng:NextNumber(0.95, 1.3) * 2.6 / cols })
		end
	end
	-- las franjas de cine
	self.top = new("Frame", { BackgroundColor3 = RGB(0, 0, 0), BorderSizePixel = 0, ZIndex = 5 }, gui)
	self.bottom = new("Frame", { BackgroundColor3 = RGB(0, 0, 0), BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), ZIndex = 5 }, gui)
	-- lo que se dice
	self.who = self:_label(gui, 20, RED, F_HEAD)
	self.who.ZIndex = 6
	self.line = self:_label(gui, 30, WHITE, F_BODY)
	self.line.ZIndex = 6
	-- el aviso del botón: un aro que late y PÚLSALO
	self.ring = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 6, Visible = false }, gui)
	new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, self.ring)
	self.ring_line = new("UIStroke", { Color = GOLD, Thickness = 4 }, self.ring)
	-- (el aviso va escrito en el propio botón)
	self.hint = self:_label(gui, 34, RGB(48, 22, 4), F_HEAD)
	self.hint.Text = Locale.t("PRESS IT")
	self.hint:FindFirstChildOfClass("UIStroke"):Destroy()
	self.hint.ZIndex = 6
	self.hint.Visible = false
	-- la pregunta
	local q = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 7, Visible = false }, gui)
	self.question = q
	self.q_scale = new("UIScale", {}, q)
	self.logo = self:_label(q, 30, WHITE, F_HEAD)
	self.logo.RichText = true
	self.logo.Text = 'OVER<font color="#DEAA48">WAR</font>'
	self.q1 = self:_label(q, 40, WHITE, F_HEAD)
	self.q1.Text = Locale.t("CAN YOU CONQUER")
	self.q2 = self:_label(q, 80, GOLD, F_HEAD)
	self.q2.Text = Locale.t("THE WORLD?")
	self.rule = new("Frame", { BackgroundColor3 = AMBER, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5) }, q)
	-- mientras se prepara la partida detrás de las nubes
	self.wait_text = self:_label(gui, 22, GOLD, F_HEAD)
	self.wait_text.Text = Locale.t("PREPARING THE BATTLE…")
	self.wait_text.ZIndex = 7
	self.wait_text.Visible = false
	-- quién es el jugador: su nombre, al verse a sí mismo por primera vez
	local card = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), ZIndex = 6, Visible = false }, gui)
	self.card = card
	self.card_bar = new("Frame", { BackgroundColor3 = AMBER, BorderSizePixel = 0 }, card)
	self.card_name = self:_label(card, 40, WHITE, F_HEAD)
	self.card_rank = self:_label(card, 18, GOLD, F_HEAD)
	for _, l in { self.card_name, self.card_rank } do
		l.AnchorPoint = Vector2.new(0, 0)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextWrapped = false
	end
	self.card_name.Text = Players.LocalPlayer.DisplayName
	self.card_rank.Text = Locale.t("COMMANDER OF THE LAST BASE")
	-- la cuenta atrás, y el rojo de la alarma por los lados
	self.count = self:_label(gui, 60, RED, F_HEAD)
	self.count.ZIndex = 6
	self.count.Visible = false
	self.alarm = {}
	for side = 0, 1 do
		local e = new("Frame", {
			BackgroundColor3 = RGB(255, 30, 20),
			BackgroundTransparency = 0.5,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(side, 0),
			Position = UDim2.fromScale(side, 0),
			Size = UDim2.fromScale(0.2, 1),
			ZIndex = 3,
			Visible = false,
		}, gui)
		new("UIGradient", {
			Rotation = side * 180,
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.7), NumberSequenceKeypoint.new(1, 1) }),
		}, e)
		self.alarm[side + 1] = e
	end
	-- el destello al pulsar, y el negro del principio
	self.flash = new("Frame", { BackgroundColor3 = RGB(255, 226, 170), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 8 }, gui)
	self.black = new("Frame", { BackgroundColor3 = RGB(0, 0, 0), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 4 }, gui)
	gui.Parent = pg

	-- SALTAR, dentro de la zona segura
	local top = new("ScreenGui", {
		Name = "OverWarIntroSkip",
		DisplayOrder = 91,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	self.skip_gui = top
	local b = new("TextButton", {
		AnchorPoint = Vector2.new(1, 1),
		AutoButtonColor = false,
		BackgroundColor3 = RGB(17, 27, 37),
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		FontFace = F_HEAD,
		TextColor3 = WHITE,
		Text = Locale.t("SKIP") .. "  »",
	}, top)
	new("UICorner", { CornerRadius = UDim.new(0, 2) }, b)
	local edge = new("UIStroke", { Color = RGB(126, 146, 162), Transparency = 0.45, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	b.MouseEnter:Connect(function()
		edge.Color = AMBER
		edge.Transparency = 0
	end)
	b.MouseLeave:Connect(function()
		edge.Color = RGB(126, 146, 162)
		edge.Transparency = 0.45
	end)
	b.Activated:Connect(function()
		self:skip()
	end)
	self.skip_btn = b
	top.Parent = pg

	-- teclado y mando: Espacio, Intro o A pulsan el botón; B salta la intro
	pcall(function()
		local ic = new("InputContext", { Name = "OverWarIntroInput", Priority = 5000, Sink = true })
		local function action(name: string, keys: { Enum.KeyCode }, go: () -> ())
			local a = new("InputAction", { Name = name, Type = Enum.InputActionType.Bool }, ic)
			for _, k in keys do
				new("InputBinding", { KeyCode = k }, a)
			end
			a.Pressed:Connect(go)
		end
		action("Press", { Enum.KeyCode.Space, Enum.KeyCode.Return, Enum.KeyCode.ButtonA }, function()
			self:_press()
		end)
		action("Skip", { Enum.KeyCode.ButtonB }, function()
			self:skip()
		end)
		ic.Parent = pg
		self.input = ic
	end)
	self:_layout()
end

--- Tamaños según la pantalla (también si cambia a mitad).
function Intro._layout(self: any)
	local s = self.gui.AbsoluteSize
	local w, h = math.max(s.X, 200), math.max(s.Y, 150)
	if self._w == w and self._h == h then
		return
	end
	self._w, self._h = w, h
	local text = math.clamp(math.floor(math.min(h * 0.056, w * 0.034)), 17, 44)
	self.line.TextSize = text
	self.line.Size = UDim2.fromOffset(w * 0.84, text * 2.4)
	self.who.TextSize = math.floor(text * 0.62)
	self.who.Size = UDim2.fromOffset(w * 0.8, text)
	self.wait_text.TextSize = math.floor(text * 0.8)
	self.wait_text.Size = UDim2.fromOffset(w * 0.8, text * 1.4)
	self.wait_text.Position = UDim2.fromScale(0.5, 0.5)
	local big = math.floor(math.min(h * 0.17, w * 0.078))
	local mid = math.floor(big * 0.52)
	self.logo.TextSize = math.floor(big * 0.36)
	self.logo.Size = UDim2.fromOffset(w * 0.5, big * 0.5)
	self.logo.Position = UDim2.new(0.5, 0, 0.5, -big * 1.28)
	self.q1.TextSize = mid
	self.q1.Size = UDim2.fromOffset(w * 0.96, mid * 1.3)
	self.q1.Position = UDim2.new(0.5, 0, 0.5, -big * 0.62)
	self.q2.TextSize = big
	self.q2.Size = UDim2.fromOffset(w * 0.98, big * 1.3)
	self.q2.Position = UDim2.new(0.5, 0, 0.5, big * 0.22)
	self.rule.Position = UDim2.new(0.5, 0, 0.5, big * 0.84)
	local name = math.floor(math.clamp(math.min(h * 0.085, w * 0.05), 24, 70))
	self.card.Size = UDim2.fromOffset(w * 0.6, name * 1.75)
	self.card_bar.Size = UDim2.new(0, 4, 1, 0)
	self.card_name.TextSize = name
	self.card_name.Size = UDim2.new(1, -name * 0.4, 0, name * 1.15)
	self.card_name.Position = UDim2.fromOffset(name * 0.4, 0)
	self.card_rank.TextSize = math.floor(name * 0.44)
	self.card_rank.Size = UDim2.new(1, -name * 0.4, 0, name * 0.6)
	self.card_rank.Position = UDim2.fromOffset(name * 0.4, name * 1.12)
	self.count.TextSize = math.floor(math.clamp(h * 0.115, 34, 100))
	self.count.Size = UDim2.fromOffset(w * 0.5, self.count.TextSize * 1.1)
	local bh = math.max(math.floor(h * 0.062), 38)
	self.skip_btn.TextSize = math.floor(bh * 0.46)
	self.skip_btn.Size = UDim2.fromOffset(bh * 3.1, bh)
	self.skip_btn.Position = UDim2.new(1, -math.floor(bh * 0.4), 1, -math.floor(bh * 0.4))
end

--- Las nubes de la pantalla: 0 abiertas, 1 cerradas del todo.
function Intro._cloud(self: any, k: number)
	if self._k == k then
		return
	end
	self._k = k
	self.sky.Visible = k > 0
	self.fog.BackgroundTransparency = 1 - smooth(0.5, 0.96, k)
	local w, h = self._w, self._h
	local out = 1 - k
	for _, p in self.puffs do
		local dx, dy = p.x - 0.5, p.y - 0.5
		local spread = 1 + out * 1.9
		local size = p.w * w * (1 + out * 0.9)
		p.im.Position = UDim2.fromOffset((0.5 + dx * spread) * w, (0.5 + dy * spread) * h)
		p.im.Size = UDim2.fromOffset(size, size * 0.62)
		p.im.ImageTransparency = 1 - math.min(k * 1.7, 1) * 0.96
	end
end

-- ---------------------------------------------------------------------------------------------
-- El sonido
-- ---------------------------------------------------------------------------------------------

function Intro._make_sounds(self: any)
	local root = SoundService:FindFirstChild("AirfrontAudio")
	self.sounds = {}
	local box = new("Folder", { Name = "OverWarIntroAudio" })
	self.sound_box = box
	local function make(name: string, def: any, group: string): any
		local s = new("Sound", {
			Name = name,
			SoundId = "rbxassetid://" .. tostring(def[1]),
			Volume = def[2],
			SoundGroup = if root then root:FindFirstChild(group) else nil,
		}, box)
		self.sounds[name] = { sound = s, volume = def[2], at = def[3] or 0 }
		return s
	end
	for name, def in Art.sounds do
		make(name, def, "SFX")
	end
	make("music", Art.music, "Music")
	-- los murmullos: la flota, grave y por una radio mala; la base, por el altavoz de la sala. Sin agudos,
	-- que son los que harían oír sílabas claras
	self.murmurs = {}
	for who, list in Art.murmurs do
		local fleet = who == "fleet"
		self.murmurs[who] = {}
		for i, def in list do
			local s = make("murmur_" .. who .. i, { def[1], if fleet then 0.85 else 1.5 }, "SFX")
			s.PlaybackSpeed = if fleet then 0.8 else 0.94
			new("EqualizerSoundEffect", {
				LowGain = if fleet then 2 else -8,
				MidGain = if fleet then 0 else 2,
				HighGain = -50,
				Priority = 2,
			}, s)
			if fleet then
				new("DistortionSoundEffect", { Level = 0.35, Priority = 1 }, s)
			end
			self.murmurs[who][i] = s
		end
	end
	self.keys = {}
	for _ = 1, 10 do
		for i, def in Art.keys do
			table.insert(self.keys, { sound = make("key" .. i, def, "SFX"), volume = def[2], at = def[3] })
		end
	end
	self._rng = Random.new()
	self.sounds.heart.sound.Looped = true
	self.sounds.sea.sound.Looped = true
	-- (la música, al volumen que tenga puesto el jugador; apagada, no suena)
	local audio = self.ctx.audio
	if audio ~= nil then
		local ok, v = pcall(function()
			return if audio:is_music_enabled() then audio.level_gain(audio:music_volume()) else 0
		end)
		if ok then
			self.sounds.music.volume *= v
		end
	end
	box.Parent = SoundService
end

function Intro._cue(self: any, name: string, gain: number?)
	local s = self.sounds[name]
	if s == nil then
		return
	end
	if MANY[name] and s.sound.Playing and self.sound_box ~= nil then
		local twin = s.sound:Clone()
		twin.Volume = s.volume * (gain or 1)
		twin.TimePosition = s.at
		twin.Parent = self.sound_box
		twin.Ended:Once(function()
			twin:Destroy()
		end)
		twin:Play()
		return
	end
	s.sound.Volume = s.volume * (gain or 1)
	s.sound.TimePosition = s.at
	s.sound:Play()
end

--- Una tecla, nunca dos veces igual.
function Intro._key(self: any)
	self.key_i = self.key_i % #self.keys + 1
	local k = self.keys[self.key_i]
	k.sound.PlaybackSpeed = self._rng:NextNumber(0.9, 1.14)
	k.sound.Volume = k.volume * self._rng:NextNumber(0.75, 1.1)
	k.sound.TimePosition = k.at
	k.sound:Play()
end

--- Quien habla murmura hasta que acaba de escribirse lo que dice; `sec`: lo que tarda.
function Intro._murmur(self: any, who: string?, def: any, sec: number)
	self:_quiet()
	if who == nil or def == nil or self.murmurs[who] == nil then
		return
	end
	local s = self.murmurs[who][def[1]]
	local full = self.sounds[s.Name].volume
	s.Volume = full
	s.TimePosition = def[2]
	s:Play()
	self.talking = { sound = s, full = full }
	self.talk = self.c + sec
end

--- Calla al que esté murmurando, sin chasquido.
function Intro._quiet(self: any)
	local m = self.talking
	if m ~= nil then
		self.talking = nil
		self.talk = 0
		TweenService:Create(m.sound, TweenInfo.new(0.09), { Volume = 0 }):Play()
		task.delay(0.1, function()
			if self.talking == nil or self.talking.sound ~= m.sound then
				m.sound:Stop()
			end
		end)
	end
end

--- Corta lo que sonaba antes de pulsar: el silencio hace más fuerte el golpe.
function Intro._cut(self: any)
	for _, n in { "drone", "heart", "klaxon" } do
		self.sounds[n].sound:Stop()
	end
	self:_quiet()
end

--- Dónde va el texto de arriba (parte del ancho): en la consola, a la izquierda, que a la derecha está la
--- cara del jugador.
function Intro._side(self: any): number
	return if self.t >= CUT.console then 0.25 else 0.5
end

--- El latido, los pitidos de la cuenta atrás y los golpes contra la sala, hasta que se pulsa el botón.
--- `s`: segundos de historia, contando los que lleva parada en el botón.
function Intro._tension(self: any, s: number)
	local left = Intro.COUNT_S - (s - CUT.count)
	local on = not self.pressed and left <= Intro.COUNT_S and self.t < CUT.press
	self.count.Visible = on
	local heart = self.sounds.heart
	if on then
		local n = math.max(math.ceil(left), 0)
		if n ~= self.count_n then
			self.count_n = n
			self.count_c = self.c
			self.count.Text = string.format("00:%02d", n)
			self.sounds.beep.sound.PlaybackSpeed = if n <= 3 then 1.5 else 1.2
			self:_cue("beep", if n <= 3 then 1.5 else 0.9)
		end
		local hit = math.exp(-(self.c - self.count_c) * 7)
		self.count.TextColor3 = RED:Lerp(WHITE, hit * 0.8)
		self.count.Position = UDim2.fromOffset(self._w * self:_side(), self.bar_h + self.count.TextSize * (0.72 + 0.06 * hit))
		if not heart.sound.Playing and s >= CUT.shells - 0.3 then
			self:_cue("heart", 0)
		end
		local k = k01(Intro.COUNT_S, 0, left)
		heart.sound.PlaybackSpeed = lerp(1, 1.55, k)
		heart.sound.Volume = heart.volume * lerp(0.4, 1.25, k)
		while IntroScene.HITS[self.hit_i] and s >= IntroScene.HITS[self.hit_i] do
			self.hit_i += 1
			self:_cue("cannon", 0.55)
		end
	end
	-- el rojo de la alarma, con el mismo pulso que las luces de la sala
	local red = not self.pressed and self.t >= CUT.face
	for _, e in self.alarm do
		e.Visible = red
		if red then
			local b = 0.5 + 0.5 * math.sin(self.c * 7.4)
			e.BackgroundTransparency = 1 - 0.55 * b * b
		end
	end
end

--- El nombre del jugador, la primera vez que se ve.
function Intro._name(self: any, t: number)
	local d = t - CUT.watch - 0.3
	local on = d >= 0 and t < CUT.fleet
	self.card.Visible = on
	if on then
		local k = smooth(0, 0.35, d)
		local a = 1 - k * (1 - smooth(CUT.fleet - 0.35, CUT.fleet - 0.05, t))
		self.card.Position = UDim2.fromOffset(self._w * (0.07 - 0.03 * (1 - k)), self._h * 0.74)
		self.card_bar.BackgroundTransparency = a
		self.card_name.TextTransparency = a
		self.card_rank.TextTransparency = a
	end
end

--- Baja todo el sonido de la intro en `sec` segundos.
function Intro._hush(self: any, sec: number)
	if self.sound_box == nil then
		return
	end
	local box = self.sound_box
	self.sound_box = nil
	for _, s in box:GetChildren() do
		if s.Playing then
			TweenService:Create(s, TweenInfo.new(sec), { Volume = 0 }):Play()
		end
	end
	task.delay(sec + 0.1, function()
		box:Destroy()
	end)
end

-- ---------------------------------------------------------------------------------------------
-- El juego de debajo
-- ---------------------------------------------------------------------------------------------

--- Esconde todas las pantallas del juego (y con `map`, también el mapa).
function Intro._hide_game(self: any)
	self.hidden, self.map_guis = {}, {}
	local world = self.ctx.world
	local maps = {}
	if world ~= nil and type(world._guis) == "table" then
		for _, g in world._guis do
			maps[g] = true
		end
	end
	for _, g in Players.LocalPlayer:WaitForChild("PlayerGui"):GetChildren() do
		if g:IsA("ScreenGui") and g ~= self.gui and g ~= self.skip_gui then
			table.insert(if maps[g] then self.map_guis else self.hidden, { g, g.Enabled })
			g.Enabled = false
		end
	end
	self:_sleep(true)
end

local function restore(list: any)
	for _, e in list or {} do
		if e[1].Parent ~= nil then
			e[1].Enabled = e[2]
		end
	end
end

function Intro._show_map(self: any)
	restore(self.map_guis)
	self.map_guis = nil
end

function Intro._show_game(self: any)
	restore(self.hidden)
	self.hidden = nil
end

--- El mapa y el mundo de fondo, quietos mientras no se ven.
function Intro._sleep(self: any, on: boolean)
	local ctx = self.ctx
	if ctx.world ~= nil then
		ctx.world.asleep = on
	end
	if ctx.session ~= nil then
		ctx.session.asleep = on
	end
end

function Intro._speed_back(self: any)
	if self.speed_was ~= nil and self.ctx.session ~= nil then
		self.ctx.session.local_speed = self.speed_was
	end
	self.speed_was = nil
end

function Intro._drop_scene(self: any)
	local s = self.scene
	self.scene = nil
	if s ~= nil then
		local ok, err = pcall(s.destroy, s)
		if not ok then
			warn("[Intro] al quitar la escena: " .. tostring(err))
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- En marcha
-- ---------------------------------------------------------------------------------------------

function Intro.play(self: any, mode: string): boolean
	if self.active then
		return false
	end
	local ctx = self.ctx
	self.active = true
	ctx.intro = true
	self.mode = mode
	self.phase = "load"
	self.low = LowPower.on
	self.t, self.c, self.since = 0, 0, 0
	self.cue_i = 1
	self.pressed, self.held = false, 0
	self.scene, self.failed = nil, false
	self._w, self._h, self._k = nil, nil, nil
	self.slow_n, self.slow_s, self.lightened = 0, 0, false
	self.pressed_c, self.line_i, self.speed_was = nil, nil, nil
	self.count_n, self.count_c, self.hit_i = nil, 0, 1
	self.talk, self.duck = 0, 1
	self.talking, self.key_i, self.typed, self.line_n, self.letters = nil, 0, 0, 0, {}
	self.started, self.ready_at = false, nil
	if ctx.audio ~= nil then
		pcall(ctx.audio.stop_music, ctx.audio, 0.6)
	end
	self:_make_gui()
	self:_make_sounds()
	self:_hide_game()
	self:_cloud(0)
	pcall(ctx.set_world_input, ctx, false)
	task.spawn(function()
		local list = { Art.cloud1, Art.cloud2, Art.smoke, Art.glow }
		for _, s in self.sounds do
			table.insert(list, s.sound)
		end
		pcall(ContentProvider.PreloadAsync, ContentProvider, list)
	end)
	local serial = {}
	self.serial = serial
	task.spawn(function()
		local scene = IntroScene.new({ low = self.low, phone = ctx.touch_device == true, tr = Locale.t, user = Players.LocalPlayer.UserId })
		local ok, err = pcall(function()
			if scene:load() and self.serial == serial then
				scene:build()
			end
		end)
		if not ok then
			warn("[Intro] la escena no se pudo montar: " .. tostring(err))
		end
		if self.serial ~= serial or self.phase ~= "load" or not scene.ready then
			-- (se ha saltado la intro mientras se montaba, o no ha llegado algún modelo)
			pcall(scene.destroy, scene)
			self.failed = true
			return
		end
		self.scene = scene
	end)
	local last = 0
	RunService:BindToRenderStep(Intro.STEP, Enum.RenderPriority.Camera.Value + 30, function(dt: number)
		local ok, err = pcall(self._step, self, math.min(dt, 0.25))
		if not ok and os.clock() - last > 1 then
			last = os.clock()
			warn("[Intro] " .. tostring(err))
			self:_abort()
		end
	end)
	return true
end

--- Algo ha fallado: fuera la intro, y a la partida del tutorial.
function Intro._abort(self: any)
	local due = self.phase ~= "open"
	self:_finish()
	if due and self.ui:screen() == "title" then
		pcall(self.ui.start_tutorial, self.ui, self.mode == "replay")
	end
end

function Intro._finish(self: any)
	if not self.active then
		return
	end
	self.serial = nil
	RunService:UnbindFromRenderStep(Intro.STEP)
	self:_drop_scene()
	self:_speed_back()
	self:_hush(0.5)
	if self.map_guis then
		self:_show_map()
	end
	if self.hidden then
		self:_show_game()
	end
	self:_sleep(false)
	for _, g in { self.gui, self.skip_gui, self.input } do
		if g then
			g:Destroy()
		end
	end
	self.active = false
	self.ctx.intro = false
	pcall(self.ui._update_input_gate, self.ui)
end

--- El botón de la consola (tocar la pantalla, Espacio, A).
function Intro._press(self: any)
	if self.phase ~= "run" or self.pressed or self.t < CUT.console + 0.35 or self.t >= CUT.press then
		return
	end
	self.pressed = true
	self.t = CUT.press
	while CUES[self.cue_i] and CUES[self.cue_i][1] < CUT.press do
		self.cue_i += 1
	end
	self.pressed_c = self.c
	if self.scene ~= nil then
		self.scene.held = 0
	end
	self:_cut()
	self:_cue("button")
	self:_cue("impact")
	self:_cue("music")
end

function Intro.skip(self: any)
	if not self.active or (self.phase ~= "run" and self.phase ~= "load") then
		return
	end
	if self.phase == "run" and self.t >= Intro.DIVE then
		return
	end
	self:_to("close", 0.5)
	self:_hush(0.6)
end

--- "close": las nubes se cierran en `sec`; "wait": detrás se prepara la partida; "open": se abren.
function Intro._to(self: any, phase: string, sec: number?)
	self.phase = phase
	self.since = 0
	self.sec = sec or 1
	self.from = self._k or 0
end

--- Lo que se dice en el segundo t.
function Intro._lines(self: any, t: number, on: boolean)
	local now = nil
	if on then
		for _, l in LINES do
			if t >= l[1] and t < l[2] then
				now = l
				break
			end
		end
		if now ~= nil and now[3] == "you" and self.held > HURRY_AT then
			-- (al pulsar después de la prisa, no se vuelve a escribir lo de antes)
			now = if self.pressed then nil else HURRY
		end
	end
	if now ~= self.line_i then
		self.line_i = now
		if now == nil then
			self:_quiet()
		end
		self.line.Visible = now ~= nil
		self.who.Visible = false
		if now ~= nil then
			local l = now
			local who = if l[3] then WHO[l[3]] else nil
			self.line.Text = Locale.t(l[4])
			self.line.TextColor3 = if l[3] == "you" then GOLD else WHITE
			self.line_c = self.c
			self.letters = {}
			for a, z in utf8.graphemes(self.line.Text) do
				table.insert(self.letters, string.sub(self.line.Text, a, z))
			end
			self.line_n = #self.letters
			self.typed = 0
			self:_murmur(l[3], l[5], self.line_n / TYPE_CPS)
			if who then
				self.who.Visible = true
				self.who.Text = Locale.t(who[1])
				self.who.TextColor3 = who[2]
			end
		end
	end
	if now ~= nil then
		local l = now
		local said = self.c - self.line_c
		local typed = math.min(math.floor(said * TYPE_CPS), self.line_n)
		self.line.MaxVisibleGraphemes = typed
		-- una tecla por letra (los espacios, en silencio)
		while self.typed < typed do
			self.typed += 1
			if self.letters[self.typed] ~= " " then
				self:_key()
			end
		end
		if self.talking ~= nil and self.c >= self.talk then
			self:_quiet()
		end
		local fade = if l[2] - t < 0.25 and not (l[3] == "you" and not self.pressed) then k01(0, 0.25, l[2] - t) else 1
		self.line.TextTransparency = 1 - fade
		self.who.TextTransparency = 1 - fade
		-- (en la consola va arriba, bajo la cuenta atrás: abajo está el botón)
		local room = l[3] == "you" or l == HURRY
		local x = self._w * (if room then self:_side() else 0.5)
		local y = if room then self.bar_h + self.count.TextSize * 1.3 + self.line.TextSize * 1.5 else self._h - self.bar_h - self.line.TextSize * 1.35
		self.line.Position = UDim2.fromOffset(x, y)
		self.who.Position = UDim2.fromOffset(x, y - self.line.TextSize * 1.05)
	end
end

function Intro._map_step(self: any, t: number)
	local ctx = self.ctx
	local world = ctx.world
	local rig = if world ~= nil then world.rig else nil
	if self.map_guis then
		-- las nubes están cerradas: fuera la escena, y el mapa detrás
		self:_drop_scene()
		self:_show_map()
		self:_sleep(false)
		self.black.Visible = false
		local s = self.ctx.session
		if s ~= nil and not s._warming then
			self.speed_was = s.local_speed
			s.local_speed = if ctx.touch_device or self.low then 2 else 4
		end
		if rig ~= nil then
			rig:look_at(rig.W * 0.52, rig.H * 0.4)
		end
	end
	if rig ~= nil then
		local k = k01(Intro.MAP, Intro.QUESTION + 0.6, t)
		local out = 1 - (1 - k) ^ 3
		local dive = k01(Intro.DIVE, Intro.DIVE + 1.1, t)
		rig:set_scale_immediate(rig:min_scale() * math.exp(lerp(math.log(3.4), math.log(1.16), out)) * (1 + 2.2 * dive * dive))
	end
	-- la pregunta entra de golpe
	local d = t - Intro.QUESTION
	self.question.Visible = d >= 0
	self.veil.BackgroundTransparency = 1 - 0.5 * smooth(-0.4, 0.3, d)
	if d >= 0 then
		local hit = math.exp(-d * 9)
		self.q_scale.Scale = 1 + 0.35 * hit + 0.012 * d
		local shake = hit * self._h * 0.012
		self.question.Position = UDim2.fromOffset(math.sin(d * 90) * shake - self._w * (self.q_scale.Scale - 1) * 0.5, math.cos(d * 77) * shake - self._h * (self.q_scale.Scale - 1) * 0.5)
		self.rule.Size = UDim2.fromOffset(self._w * 0.34 * smooth(0.1, 0.8, d), 3)
		local a = 1 - smooth(0, 0.12, d)
		for _, l in { self.logo, self.q1, self.q2 } do
			l.TextTransparency = a
		end
	end
end

function Intro._step(self: any, dt: number)
	self:_layout()
	self.c += dt
	self.since += dt
	local ui, ctx = self.ui, self.ctx
	local phase = self.phase

	-- va camino de una partida (ha entrado siguiendo a un amigo, por ejemplo): la intro no estorba
	if
		(phase == "load" or phase == "run" or phase == "close")
		and (ui._autostart ~= nil or ui._hop ~= nil or ctx:mode() ~= UICtx.MODE_TITLE or ctx:mp_waiting())
	then
		self:_finish()
		return
	end

	if phase == "load" then
		-- en negro hasta que la escena está montada y el jugador, delante (los anuncios del principio)
		local here = true
		pcall(function()
			here = Players.LocalPlayer.Presence == Enum.PlayerPresence.Connected or self.c > 45
		end)
		self.bar_h = self._h * 0.1
		if here and (self.scene ~= nil or self.failed or self.since > Intro.LOAD_MAX_S) then
			self:_to("run")
			if self.scene == nil then
				-- sin la parte 3D: directa al mapa y la pregunta
				self.serial = nil
				self.t = Intro.MAP
				self.pressed = true
				self:_cloud(1)
				self.black.Visible = false
				while CUES[self.cue_i] and CUES[self.cue_i][1] < self.t do
					self.cue_i += 1
				end
			else
				self.sounds.sea.sound.Volume = 0
				self.sounds.sea.sound:Play()
			end
		end
		return
	end

	if phase == "run" then
		-- el tiempo: se para en el botón hasta que lo pulsen
		local t = self.t + dt
		if not self.pressed and t >= CUT.hold then
			t = CUT.hold
			self.held += dt
			if self.held > Intro.AUTO_PRESS_S then
				self:_press()
				t = self.t
			end
		end
		self.t = t
		while CUES[self.cue_i] and t >= CUES[self.cue_i][1] do
			local q = CUES[self.cue_i]
			self.cue_i += 1
			self:_cue(q[2], q[3])
		end
		local s = if self.pressed then t else t + self.held
		if self.scene ~= nil then
			self.scene.held = s - t
		end
		self:_tension(s)
		self:_name(t)
		-- mientras alguien habla, lo demás baja
		self.duck += ((if self.c < self.talk then 0.6 else 1) - self.duck) * (1 - math.exp(-dt * 9))
		self.sounds.music.sound.Volume = self.sounds.music.volume * self.duck
		-- el mar, más bajo dentro de la sala y fuera al subir
		local sea = self.sounds.sea
		sea.sound.Volume = sea.volume
			* smooth(0, 1.5, t)
			* (if t < CUT.face or t >= CUT.isle then 1 else 0.2)
			* self.duck
			* (1 - smooth(CUT.climb, CUT.climb + 1, t))
		-- los cortes: un parpadeo negro mínimo al abrir, y las franjas de cine
		self.black.BackgroundTransparency = if t < 1.6 then smooth(0.2, 1.6, t) else 1
		local bars = 1 - smooth(Intro.MAP, Intro.MAP + 0.1, t)
		self.bar_h = self._h * 0.1
		self.top.Size = UDim2.new(1, 0, 0, self.bar_h * bars)
		self.bottom.Size = UDim2.new(1, 0, 0, self.bar_h * bars)
		self:_lines(t, true)

		if self.scene ~= nil and t < Intro.MAP then
			self.scene:apply(t, self.c)
			-- si el aparato no puede con todo, la escena se aligera sola
			if t > 1.5 and t < 9 and not self.lightened then
				self.slow_n += 1
				self.slow_s += dt
				if self.slow_n >= 40 then
					if self.slow_s / self.slow_n > 1 / 25 then
						self.lightened = true
						self.scene:lighten()
					end
					self.slow_n, self.slow_s = 0, 0
				end
			end
			self:_cloud(smooth(CUT.white, CUT.finish - 0.05, t))
			-- el mundo del lobby termina de prepararse durante la primera toma, y despierta antes de verse
			local s = ctx.session
			if s ~= nil then
				self:_sleep(not (s._warming == true and t < CUT.shells or t > CUT.climb + 2))
			end
		elseif t >= Intro.MAP then
			self:_map_step(t)
			if t < Intro.DIVE then
				self:_cloud(1 - smooth(Intro.MAP + 0.15, Intro.MAP + 1.7, t))
			else
				self:_to("close", 1.1)
			end
		end

		-- el aviso de pulsar
		local call = not self.pressed and t >= CUT.console + 0.6
		self.ring.Visible, self.hint.Visible = call, call
		if call and self.scene ~= nil then
			local p, r = self.scene:button_on_screen()
			local beat = (self.c * 0.9) % 1
			local size = r * 2 * lerp(1.02, 1.5, beat)
			self.ring.Position = UDim2.fromOffset(p.X, p.Y)
			self.ring.Size = UDim2.fromOffset(size, size)
			self.ring_line.Transparency = beat
			self.hint.Position = UDim2.fromOffset(p.X, p.Y - r * 0.12)
			self.hint.Size = UDim2.fromOffset(r * 2, r)
			self.hint.TextSize = math.floor(r * 0.4)
		end
		-- el destello del botón
		local f = if self.pressed_c then math.exp(-(self.c - self.pressed_c) * 5) else 0
		self.flash.BackgroundTransparency = 1 - 0.55 * f
		return
	end

	-- las nubes se cierran (al final, o al saltar)
	if phase == "close" then
		local k = k01(0, self.sec, self.since)
		if self.scene ~= nil and self.t < Intro.MAP then
			if self.pressed or self.t < CUT.hold then
				self.t = math.min(self.t + dt, Intro.MAP - 0.02)
			end
			self.scene:apply(self.t, self.c)
		elseif self.t >= Intro.MAP then
			self.t += dt
			self:_map_step(self.t)
		end
		self:_lines(0, false)
		self.count.Visible, self.card.Visible = false, false
		for _, e in self.alarm do
			e.Visible = false
		end
		self.ring.Visible, self.hint.Visible = false, false
		self.flash.BackgroundTransparency = 1
		self:_cloud(math.max(self.from, lerp(self.from, 1, smooth(0, 1, k))))
		if k >= 1 then
			self.serial = nil
			self:_drop_scene()
			self.black.Visible = false
			self.top.Visible, self.bottom.Visible = false, false
			self.skip_gui.Enabled = false
			self.question.Visible = false
			self.veil.BackgroundTransparency = 1
			if self.map_guis then
				self:_show_map()
			end
			self:_show_game()
			self:_sleep(false)
			self:_speed_back()
			self:_to("wait")
		end
		return
	end

	if phase == "wait" then
		-- detrás de las nubes se prepara la partida con el tutorial
		local ready
		if not self.started then
			if ctx:session_call("is_building") ~= true or self.since > 20 then
				self.started = true
				ui:start_tutorial(self.mode == "replay")
			end
			ready = false
		else
			local scr = ui:screen()
			if scr ~= "title" and self.ready_at == nil then
				self.ready_at = self.since
			end
			ready = (self.ready_at ~= nil and self.since > self.ready_at + 0.7) or self.since > 25
		end
		self.wait_text.Visible = self.since > 1.2 and not ready
		self.wait_text.TextTransparency = 0.35 + 0.3 * math.sin(self.c * 3)
		if ready then
			self.wait_text.Visible = false
			self:_hush(0.8)
			self:_to("open", 1.2)
		end
		return
	end

	if phase == "open" then
		local k = k01(0, self.sec, self.since)
		self:_cloud(1 - smooth(0, 1, k))
		self.catch.Visible = k < 0.35
		if k >= 1 then
			self:_finish()
		end
	end
end

return Intro
