--!strict
-- El disparo del lobby: en ordenador el cursor es una mirilla y pulsar en cualquier punto (también en
-- la sala de amigos) dispara: suena un tiro y queda el agujero, con sus grietas y humo, LIFE segundos.
-- (menos si tapa un botón o letras: LIFE_TEXT). Un botón que abre otra pantalla la abre DELAY segundos después; los de ajustes, los deslizadores y
-- cerrar responden al instante. En móvil no hay mirilla: el agujero sale donde toca el dedo. Dentro de
-- una partida no hay nada de esto. La presa que cruza de vez en cuando está en UI/LobbyPrey.
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UITheme = require("./UITheme") :: any
local W = require("./Widgets") :: any
local LobbyPrey = require("./LobbyPrey") :: any

local LowPower = require("../Map/LowPower")

local M = {}

--- Ajustes: sin mirilla, disparos ni presas (los botones responden al momento).
M.enabled = true
M.DELAY = 0.5
M.MAX_HOLES = 14
--- Lo que dura una marca antes de borrarse, y lo que tarda en irse (segundos).
M.LIFE = 3.0
M.FADE = 0.8
--- Encima de un botón o de unas letras se va enseguida, para poder leerlo (2026-12-23).
M.LIFE_TEXT = 0.55
M.FADE_TEXT = 0.25
local HOLE = "rbxassetid://113213033022962"
local CROSS_OUT = "rbxassetid://136976661372941"
local CROSS_IN = "rbxassetid://72364131053897"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local AMBER = Color3.fromRGB(255, 206, 110)
local RED = Color3.fromRGB(255, 92, 70)

local gui: ScreenGui? = nil
local ctx: any = nil
local active = false
-- Un puntero transparente: aunque Roblox vuelva a encender el suyo (sobre un botón, al volver a la ventana),
-- en el lobby solo se ve la mirilla.
local EMPTY_CURSOR = "rbxassetid://96338044252915"
local hiding = false
local pending = false
local holes: { any } = {}
local cross: any = nil
local spread, spread_v = 0, 0 -- (retroceso de la mirilla)
local twist, twist_v, focus = 0, 0, 0 -- (giro del aro, y cuánto apunta a algo)
local over: any = nil
local looked = 0 -- (la última vez que se miró qué tapan las marcas)
local last = { x = -1e4, y = -1e4, at = -1e9 } -- (el último disparo)

local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local i = Instance.new(class)
	for k, v in props do
		(i :: any)[k] = v
	end
	if i:IsA("GuiObject") then
		i.BorderSizePixel = 0
	end
	i.Parent = parent
	return i
end

local function tween(i: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?)
	TweenService:Create(i, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

local function build_cross(parent: Instance)
	local root = new("Frame", {
		Name = "Crosshair",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(0, 0),
		Visible = false,
		ZIndex = 50,
	}, parent)
	local function img(id: string, z: number): any
		return new("ImageLabel", {
			BackgroundTransparency = 1,
			Image = id,
			ImageColor3 = AMBER,
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = z,
		}, root)
	end
	local outer, inner = img(CROSS_OUT, 51), img(CROSS_IN, 52)
	local dot = new("Frame", {
		BackgroundColor3 = RED,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(4, 4),
		ZIndex = 53,
	}, root)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
	new("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 0.35, Thickness = 1 }, dot)
	return { root = root, outer = outer, inner = inner, dot = dot }
end

local function clear_hole(h: any, t: number)
	if h.gone then
		return
	end
	h.gone = true
	for _, i in h.parts do
		if i.Parent ~= nil then
			tween(i, t, if i:IsA("ImageLabel") then { ImageTransparency = 1 } else { BackgroundTransparency = 1 })
		end
	end
	task.delay(t + 0.05, function()
		h.root:Destroy()
	end)
end

--- El tamaño del disparo en este aparato: en ordenador el de la interfaz; en móviles y tabletas en
--- proporción a su pantalla (2026-12-23: en el móvil
--- la marca ocupaba más de media pantalla).
M.TOUCH = 0.9
M.PHONE = 1.0
local function shot_scale(): number
	if not LobbyPrey.on_touch() then
		return math.clamp(UITheme.scale, 0.55, 1.6)
	end
	local s = LobbyPrey.screen_scale()
	return math.clamp(s * (if s < 0.6 then M.PHONE else M.TOUCH), 0.24, 1.2)
end

--- ¿Tapa un botón o algún texto un agujero en (x, y) de la pantalla? Mira el centro y dos aros.
local RING = { { 0, 0 } }
for i = 0, 7 do
	local a = i * math.pi / 4
	table.insert(RING, { math.cos(a) * 26, math.sin(a) * 26 })
	table.insert(RING, { math.cos(a) * 52, math.sin(a) * 52 })
end
local function covers_text(x: number, y: number): boolean
	local g = gui
	local pg: any = if g ~= nil then g.Parent else nil
	if g == nil or pg == nil or not pg:IsA("PlayerGui") then
		return false
	end
	local org, wide = g.AbsolutePosition, g.AbsoluteSize.X * 0.7
	local s = shot_scale()
	for _, o in RING do
		for _, i in pg:GetGuiObjectsAtPosition(x + org.X + o[1] * s, y + org.Y + o[2] * s) do
			if i.AbsoluteSize.X < wide and not i:IsDescendantOf(g) then
				if i:IsA("GuiButton") or ((i:IsA("TextLabel") or i:IsA("TextBox")) and i.Text ~= "" and i.TextTransparency < 0.9) then
					return true
				end
			end
		end
	end
	return false
end

--- El agujero, el fogonazo, las esquirlas y el humo en (x, y) de la pantalla.
function M.hole(x: number, y: number)
	local g = gui
	if g == nil then
		return
	end
	local s = shot_scale()
	local root = new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(0, 0),
		ZIndex = 10,
	}, g)
	local parts = {}
	local size = 250 * s
	local hole = new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = HOLE,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size * 0.55, size * 0.55),
		Rotation = math.random(0, 359),
		ZIndex = 11,
	}, root)
	tween(hole, 0.09, { Size = UDim2.fromOffset(size, size) }, Enum.EasingStyle.Back)
	table.insert(parts, hole)
	-- fogonazo
	local flash = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(255, 236, 190),
		BackgroundTransparency = 0.05,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(34 * s, 34 * s),
		ZIndex = 14,
	}, root)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, flash)
	tween(flash, 0.13, { Size = UDim2.fromOffset(96 * s, 96 * s), BackgroundTransparency = 1 })
	-- esquirlas
	for i = 1, if LowPower.on then 4 else 12 do
		local a = math.random() * math.pi * 2
		local d = (45 + math.random() * 95) * s
		local z = math.random(3, 7) * s
		local chip = new("Frame", {
			BackgroundColor3 = if i % 3 == 0 then AMBER else Color3.fromRGB(150, 146, 136),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(z, z * 0.6),
			Rotation = math.random(0, 180),
			ZIndex = 13,
		}, root)
		local t = 0.32 + math.random() * 0.22
		tween(chip, t, {
			Position = UDim2.fromOffset(math.cos(a) * d, math.sin(a) * d + 26 * s),
			Rotation = chip.Rotation + math.random(-300, 300),
			BackgroundTransparency = 1,
		})
	end
	-- humo
	for i = 1, if LowPower.on then 0 else 4 do
		local z = (42 + math.random(0, 22)) * s
		local sm = new("ImageLabel", {
			BackgroundTransparency = 1,
			Image = SMOKE,
			ImageColor3 = Color3.fromRGB(205, 205, 205),
			ImageTransparency = 0.45,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(math.random(-8, 8) * s, math.random(-6, 6) * s),
			Size = UDim2.fromOffset(z, z),
			Rotation = math.random(0, 359),
			ZIndex = 12,
		}, root)
		tween(sm, 0.75 + i * 0.12, {
			Position = UDim2.fromOffset(math.random(-34, 34) * s, -(50 + i * 22) * s),
			Size = UDim2.fromOffset(z * 2.7, z * 2.7),
			Rotation = sm.Rotation + math.random(-70, 70),
			ImageTransparency = 1,
		})
	end
	local h = { root = root, parts = parts, gone = false, at = os.clock(), x = x, y = y, text = covers_text(x, y) }
	table.insert(holes, h)
	while #holes > M.MAX_HOLES do
		clear_hole(table.remove(holes, 1), 0.2)
	end
end

local function clear_all(t: number)
	for _, h in holes do
		clear_hole(h, t)
	end
	table.clear(holes)
end

--- Un disparo en (x, y): derriba la presa o deja su agujero. `soft`: no ha sido un botón del menú.
local function fire(x: number, y: number, touch: boolean, soft: boolean)
	last = { x = x, y = y, at = os.clock() }
	spread_v = 260
	twist_v += 900
	ctx:sfx("lobby_shot", if soft then -5.0 else 0.0, 0.07)
	if not LobbyPrey.hit(x, y, touch) then
		M.hole(x, y)
	end
end

--- Un botón de navegación del lobby se ha pulsado. true = se encarga este módulo (y llamará a `go`).
function M.shoot(btn: any, io: InputObject?, go: () -> ()): boolean
	local g = gui
	if not active or g == nil then
		return false
	end
	-- dónde: la posición del ratón o del dedo; con mando, el centro del botón
	local org = g.AbsolutePosition
	local b = btn.gui :: GuiObject
	local p0, sz = b.AbsolutePosition, b.AbsoluteSize
	local x, y = p0.X + sz.X * 0.5, p0.Y + sz.Y * 0.5
	local touch = false
	if io ~= nil and (io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch) then
		local p = io.Position
		touch = io.UserInputType == Enum.UserInputType.Touch
		if p.X >= p0.X - 4 and p.X <= p0.X + sz.X + 4 and p.Y >= p0.Y - 4 and p.Y <= p0.Y + sz.Y + 4 then
			x, y = p.X, p.Y
		end
	end
	x, y = x - org.X, y - org.Y
	-- (el disparo ya ha sonado al apretar; con mando, o si no se vio, suena ahora)
	local ago = os.clock() - last.at
	if ago > 1.2 or math.abs(last.x - x) > 60 or math.abs(last.y - y) > 60 then
		fire(x, y, touch, false)
		ago = 0
	end
	-- (disparar otra vez mientras se abre solo hace otro agujero)
	if not pending then
		pending = true
		task.delay(math.max(M.DELAY - ago, 0.25), function()
			pending = false
			if active and b.Parent ~= nil then
				go()
			end
		end)
	end
	return true
end

--- Los disparos en cualquier punto del lobby: el ratón al apretar; el dedo al tocar (arrastrar para
--- mover una lista no dispara), salvo sobre la presa, que se derriba al momento.
local function listen(g: ScreenGui)
	local touches: { [InputObject]: { x: number, y: number, at: number } } = {}
	local function at(io: InputObject): (number, number)
		local o = g.AbsolutePosition
		return io.Position.X - o.X, io.Position.Y - o.Y
	end
	UserInputService.InputBegan:Connect(function(io: InputObject)
		if not active or GuiService.MenuIsOpen then
			return
		end
		local x, y = at(io)
		if io.UserInputType == Enum.UserInputType.MouseButton1 then
			fire(x, y, false, over == nil)
		elseif io.UserInputType == Enum.UserInputType.Touch then
			if LobbyPrey.near(x, y, true) then
				fire(x, y, true, true)
			else
				touches[io] = { x = x, y = y, at = os.clock() }
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(io: InputObject)
		local t = touches[io]
		if t == nil then
			return
		end
		touches[io] = nil
		local x, y = at(io)
		local now = os.clock()
		if not active or GuiService.MenuIsOpen or now - t.at > 0.6 or math.abs(x - t.x) + math.abs(y - t.y) > 16 then
			return
		end
		-- (el botón que hay debajo puede haber disparado ya)
		if now - last.at > 0.2 or math.abs(last.x - x) + math.abs(last.y - y) > 60 then
			fire(x, y, true, true)
		end
	end)
end

--- La monta UIRoot una vez, con su PlayerGui.
function M.setup(c: any, parent: Instance)
	ctx = c
	local g = Instance.new("ScreenGui")
	g.Name = "DominioDisparo"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = true
	g.ScreenInsets = Enum.ScreenInsets.None
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.DisplayOrder = 60
	g.Parent = parent
	gui = g
	cross = build_cross(g)
	LobbyPrey.setup(c, g)
	listen(g)
	UserInputService:GetPropertyChangedSignal("MouseIconEnabled"):Connect(function()
		if hiding and UserInputService.MouseIconEnabled then
			UserInputService.MouseIconEnabled = false
		end
	end)
	W.shot = function(btn: any, io: InputObject?, go: () -> ()): boolean
		return M.shoot(btn, io, go)
	end
	W.shot_hover = function(btn: any, on: boolean)
		if on then
			over = btn
		elseif over == btn then
			over = nil
		end
	end
end

--- Lo que ha pagado el servidor por la última presa.
function M.paid(amount: number, pause: number)
	LobbyPrey.paid(amount, pause)
end


local function hide_pointer(on: boolean)
	if on ~= hiding then
		hiding = on
		UserInputService.MouseIcon = if on then EMPTY_CURSOR else ""
	end
	if UserInputService.MouseIconEnabled == on then
		UserInputService.MouseIconEnabled = not on
	end
end

--- Cada fotograma (UIRoot): `on` = se ve el lobby; `calm` = sin ninguna ventana encima.
function M.step(on: boolean, dt: number, calm: boolean)
	if gui == nil then
		return
	end
	on = on and M.enabled
	if on ~= active then
		active = on
		LobbyPrey.on = on
		over = nil
		if on then
			LobbyPrey.enter()
		else
			clear_all(0.15)
			LobbyPrey.clear()
			cross.root.Visible = false
			hide_pointer(false)
		end
	end
	if not on then
		return
	end
	local now = os.clock()
	-- (una ventana puede abrirse encima de una marca del mapa: se vuelve a mirar cuatro veces por segundo)
	local look = now - looked > 0.25
	if look then
		looked = now
	end
	for i = #holes, 1, -1 do
		local h = holes[i]
		if look and not h.text then
			h.text = covers_text(h.x, h.y)
		end
		if now - h.at > (if h.text then M.LIFE_TEXT else M.LIFE) then
			clear_hole(table.remove(holes, i), if h.text then M.FADE_TEXT else M.FADE)
		end
	end
	LobbyPrey.step(dt, calm)
	local show = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		and UserInputService.MouseEnabled
		and not GuiService.MenuIsOpen
	if cross.root.Visible ~= show then
		cross.root.Visible = show
	end
	-- (cada fotograma: otros scripts de Roblox vuelven a encender el puntero. Mientras llega el dibujo de la
	-- mirilla se ve su punto rojo)
	hide_pointer(show)
	if not show then
		return
	end
	-- muelles: el retroceso abre la mirilla y le da un giro al aro
	local sdt = math.min(dt, 1 / 20)
	spread_v += (-spread * 420 - spread_v * 24) * sdt
	spread = math.max(-3, spread + spread_v * sdt)
	local m = UserInputService:GetMouseLocation()
	local prey = LobbyPrey.near(m.X, m.Y)
	local aim = over ~= nil or prey
	twist_v += ((if aim then 90 else 0) - twist) * 170 * sdt - twist_v * 17 * sdt
	twist += twist_v * sdt
	focus += ((if aim then 1 else 0) - focus) * math.min(1, dt * 16)
	cross.root.Position = UDim2.fromOffset(m.X, m.Y)
	local k = math.clamp(UITheme.scale, 0.8, 1.5)
	local so = (82 - 10 * focus + spread * 1.2) * k
	local si = (82 - 20 * focus + spread * 3.2) * k
	cross.outer.Size = UDim2.fromOffset(so, so)
	cross.outer.Rotation = twist
	cross.inner.Size = UDim2.fromOffset(si, si)
	local col = AMBER:Lerp(RED, focus)
	cross.outer.ImageColor3, cross.inner.ImageColor3 = col, col
	cross.dot.BackgroundColor3 = if prey then Color3.new(1, 1, 1) else RED
end

return M
