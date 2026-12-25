--!strict
-- La presa del lobby: de vez en cuando un dron, un avión espía o (rara vez) un avión dorado cruza la
-- pantalla. Quien le dispara lo derriba y gana unas pocas estrellas (shared/Data/Prey; paga
-- server/Prey). LobbyShot le pasa los disparos; no sale con otra ventana abierta (tienda, ajustes...).
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local UITheme = require("./UITheme") :: any
local Data = require(game:GetService("ReplicatedStorage"):WaitForChild("Airfront").Data.Prey) :: any

local M = {}

local STUDIO = game:GetService("RunService"):IsStudio()

local SHEET = "rbxassetid://111884077203094"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local RECT = {
	drone = Vector2.new(0, 0),
	plane = Vector2.new(512, 0),
	gold = Vector2.new(0, 512),
	rotor = Vector2.new(512, 512),
} :: { [string]: Vector2 }
local CELL = Vector2.new(512, 512)
local AMBER_HI = Color3.fromRGB(240, 194, 104)
local F_HEAD = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)

local gui: any = nil
local ctx: any = nil
local rng = Random.new()
local cur: any = nil -- la presa que vuela
local wait_s = 0.0 -- segundos hasta la siguiente
local gold_at = -1e9
local fallen: { x: number, y: number, at: number }? = nil -- (dónde cayó la última, para su premio)
local loose: { [Instance]: boolean } = {} -- (lo que se está desvaneciendo)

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

local function tween(i: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	TweenService:Create(i, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props):Play()
end

local function drop(i: Instance, t: number)
	loose[i] = true
	task.delay(t, function()
		loose[i] = nil
		i:Destroy()
	end)
end

local function rest(range: { number })
	wait_s = rng:NextNumber(range[1], range[2])
end

function M.setup(c: any, g: Instance)
	ctx, gui = c, g
end

--- Se entra en el lobby: la primera tarda poco.
function M.enter()
	wait_s = math.max(wait_s, rng:NextNumber(Data.FIRST[1], Data.FIRST[2]))
end

local function pick(): string
	local total, gold_ok = 0, os.clock() - gold_at >= Data.GOLD_GAP_S
	for _, id in Data.ORDER do
		if id ~= "gold" or gold_ok then
			total += Data.KINDS[id].weight
		end
	end
	local r = rng:NextNumber() * total
	for _, id in Data.ORDER do
		if id ~= "gold" or gold_ok then
			r -= Data.KINDS[id].weight
			if r <= 0 then
				return id
			end
		end
	end
	return "drone"
end

function M.spawn(force: string?)
	if gui == nil or cur ~= nil then
		return
	end
	local kind = force or pick()
	if kind == "gold" then
		gold_at = os.clock()
	end
	local k = Data.KINDS[kind]
	local vp = gui.AbsoluteSize
	local size = if M.on_touch() then math.max(60, 104 * M.screen_scale()) else math.max(72, 104 * math.clamp(UITheme.scale, 0.55, 1.6))
	-- (el botón se queda con el clic: derribarla encima de un botón no lo pulsa)
	local root = new("ImageButton", {
		Name = "Presa",
		BackgroundTransparency = 1,
		ImageTransparency = 1,
		AutoButtonColor = false,
		Selectable = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		Position = UDim2.fromOffset(-size, -size),
		ZIndex = 4,
	}, gui)
	local shadow = new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = SHEET,
		ImageRectOffset = RECT[kind],
		ImageRectSize = CELL,
		ImageColor3 = Color3.new(0, 0, 0),
		ImageTransparency = 0.68,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, size * 0.16, 0.5, size * 0.3),
		Size = UDim2.fromScale(0.86, 0.86),
		ZIndex = 4,
	}, root)
	local body = new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = SHEET,
		ImageRectOffset = RECT[kind],
		ImageRectSize = CELL,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 5,
	}, root)
	local rotors = {}
	if kind == "drone" then
		for i = 0, 3 do
			rotors[i + 1] = new("ImageLabel", {
				BackgroundTransparency = 1,
				Image = SHEET,
				ImageRectOffset = RECT.rotor,
				ImageRectSize = CELL,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(if i % 2 == 0 then 0.2266 else 0.7734, if i < 2 then 0.2266 else 0.7734),
				Size = UDim2.fromScale(0.325, 0.325),
				Rotation = rng:NextInteger(0, 359),
				ZIndex = 6,
			}, body)
		end
	end
	-- lo que vale, debajo
	local fs = math.floor(math.max(14, size * 0.23))
	local tag = new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = F_HEAD,
		Text = "+" .. k.stars,
		TextColor3 = AMBER_HI,
		TextSize = fs,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(0.5, 4, 1, -2),
		Size = UDim2.fromOffset(60, fs + 4),
		ZIndex = 6,
	}, root)
	new("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 0.35, Thickness = 1.5 }, tag)
	new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = UITheme.icon("star") or "",
		ImageColor3 = AMBER_HI,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 4, 0.5, 0),
		Size = UDim2.fromOffset(fs * 0.85, fs * 0.85),
		ZIndex = 6,
	}, tag)
	local dir = if rng:NextNumber() < 0.5 then 1 else -1
	cur = {
		kind = kind,
		root = root,
		body = body,
		shadow = shadow,
		rotors = rotors,
		size = size,
		dir = dir,
		t = 0,
		d = 0, -- (recorrido, en puntos)
		speed = 1280 / k.speed * math.clamp(vp.X / 1280, 0.62, 1.5),
		-- (por la franja de en medio, sin pegarse a los bordes)
		y0 = vp.Y * rng:NextNumber(0.24, 0.62),
		slope = if kind == "drone" then 0 else rng:NextNumber(-0.16, 0.16),
		wave = vp.Y * (if kind == "drone" then rng:NextNumber(0.05, 0.11) else 0.025),
		freq = rng:NextNumber(0.8, 1.25) * (if kind == "drone" then 1.5 else 0.9),
		phase = rng:NextNumber(0, 6.28),
		x = -1e4,
		y = -1e4,
	}
	if kind ~= "drone" then
		ctx:sfx("front_plane", -17.0, 0.05)
	end
end

--- ¿Es un móvil o una tableta?
function M.on_touch(): boolean
	-- (un móvil puede tener también un ratón: manda su pantalla)
	return UserInputService.TouchEnabled and (not UserInputService.MouseEnabled or M.screen_scale() < 0.6)
end

--- Cuánto mide la pantalla al lado de la del diseño (1600 x 900). UITheme.scale no sirve para esto en
--- móviles y tabletas: allí nunca baja de 1.
function M.screen_scale(): number
	local vp = if gui ~= nil then gui.AbsoluteSize else Vector2.new(1600, 900)
	return math.min(vp.X / 1600, vp.Y / 900)
end

--- ¿Está (x, y) sobre la presa? Con el dedo hay más margen.
function M.near(x: number, y: number, touch: boolean?): boolean
	local c = cur
	if c == nil then
		return false
	end
	local r = c.size * 0.5 + (if touch then 18 else 5)
	return (x - c.x) ^ 2 + (y - c.y) ^ 2 <= r * r
end

--- Un disparo en (x, y): true si la derriba.
function M.hit(x: number, y: number, touch: boolean?): boolean
	local c = cur
	if c == nil then
		return false
	end
	if not M.near(x, y, touch) then
		-- (un tiro cerca la asusta: acelera)
		if (x - c.x) ^ 2 + (y - c.y) ^ 2 < (c.size * 1.7) ^ 2 then
			c.scare = 0.9
		end
		return false
	end
	cur = nil
	rest(Data.GAP)
	fallen = { x = c.x, y = c.y, at = os.clock() }
	ctx:sfx("explosion", -9.0, 0.08, 1.5)
	ctx:session_call("prey_hit", { c.kind })
	-- cae girando, encogiendo y echando humo
	local root, s = c.root, c.size
	root.Active = false
	root.Interactable = false
	for _, i in root:GetChildren() do
		if i:IsA("TextLabel") then
			i:Destroy()
		end
	end
	local fx, fy = c.x + c.dir * s * 1.5, c.y + s * 2.1
	tween(root, 1.0, { Position = UDim2.fromOffset(fx, fy), Size = UDim2.fromOffset(s * 0.45, s * 0.45) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	tween(c.body, 1.0, { Rotation = c.body.Rotation + c.dir * 420, ImageColor3 = Color3.fromRGB(70, 62, 56) })
	tween(c.shadow, 0.6, { ImageTransparency = 1 })
	for _, r in c.rotors do
		tween(r, 0.25, { ImageTransparency = 1 })
	end
	task.delay(0.75, function()
		if c.body.Parent ~= nil then
			tween(c.body, 0.25, { ImageTransparency = 1 })
		end
	end)
	drop(root, 1.05)
	local flash = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(255, 214, 140),
		BackgroundTransparency = 0.05,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(c.x, c.y),
		Size = UDim2.fromOffset(s * 0.4, s * 0.4),
		ZIndex = 8,
	}, gui)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, flash)
	tween(flash, 0.22, { Size = UDim2.fromOffset(s * 1.7, s * 1.7), BackgroundTransparency = 1 })
	drop(flash, 0.25)
	for i = 1, 14 do
		local a, d, z = rng:NextNumber(0, 6.28), s * rng:NextNumber(0.5, 1.5), s * rng:NextNumber(0.03, 0.08)
		local chip = new("Frame", {
			BackgroundColor3 = if i % 2 == 0 then Color3.fromRGB(255, 176, 74) else Color3.fromRGB(88, 94, 98),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(c.x, c.y),
			Size = UDim2.fromOffset(z * 1.6, z),
			Rotation = rng:NextInteger(0, 180),
			ZIndex = 7,
		}, gui)
		tween(chip, rng:NextNumber(0.4, 0.75), {
			Position = UDim2.fromOffset(c.x + math.cos(a) * d, c.y + math.sin(a) * d + s * 0.4),
			Rotation = chip.Rotation + rng:NextInteger(-360, 360),
			BackgroundTransparency = 1,
		})
		drop(chip, 0.8)
	end
	for i = 0, 7 do
		task.delay(i * 0.1, function()
			if root.Parent == nil then
				return
			end
			local p, z = root.Position, s * rng:NextNumber(0.35, 0.5)
			local sm = new("ImageLabel", {
				BackgroundTransparency = 1,
				Image = SMOKE,
				ImageColor3 = if i < 2 then Color3.fromRGB(120, 92, 66) else Color3.fromRGB(70, 70, 72),
				ImageTransparency = 0.3,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = p,
				Size = UDim2.fromOffset(z, z),
				Rotation = rng:NextInteger(0, 359),
				ZIndex = 3,
			}, gui)
			tween(sm, 1.0, {
				Position = p - UDim2.fromOffset(rng:NextNumber(-0.2, 0.2) * s, s * 0.5),
				Size = UDim2.fromOffset(z * 2.4, z * 2.4),
				ImageTransparency = 1,
			})
			drop(sm, 1.05)
		end)
	end
	return true
end

--- El servidor ha contestado: `amount` estrellas pagadas; `pause` > 0 = tope de la hora, sin presas.
function M.paid(amount: number, pause: number)
	if pause > 0 then
		wait_s = math.max(wait_s, pause)
	end
	local f = fallen
	fallen = nil
	if gui == nil or f == nil or amount <= 0 or os.clock() - f.at > 4 or not M.on then
		return
	end
	ctx:sfx("star_get", -2.0, 0.03)
	local fs = math.floor(math.max(26, 40 * math.clamp(UITheme.scale, 0.55, 1.6)))
	local l = new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = F_HEAD,
		Text = "+" .. amount,
		TextColor3 = AMBER_HI,
		TextSize = fs,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromOffset(math.clamp(f.x + fs * 0.3, fs * 2.2, gui.AbsoluteSize.X - fs * 1.2), f.y - fs * 0.6),
		Size = UDim2.fromOffset(140, fs + 6),
		ZIndex = 20,
	}, gui)
	local st = new("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 0.25, Thickness = 2 }, l)
	local star = new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = UITheme.icon("star") or "",
		ImageColor3 = AMBER_HI,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 5, 0.5, 0),
		Size = UDim2.fromOffset(fs * 0.8, fs * 0.8),
		ZIndex = 20,
	}, l)
	tween(l, 1.5, { Position = l.Position - UDim2.fromOffset(0, fs * 1.7) })
	task.delay(0.95, function()
		if l.Parent ~= nil then
			tween(l, 0.5, { TextTransparency = 1 })
			tween(st, 0.5, { Transparency = 1 })
			tween(star, 0.5, { ImageTransparency = 1 })
		end
	end)
	drop(l, 1.55)
end

--- Fuera del lobby: todo desaparece al instante.
function M.clear()
	if cur ~= nil then
		cur.root:Destroy()
		cur = nil
	end
	for i in loose do
		i:Destroy()
	end
	table.clear(loose)
	fallen = nil
end

M.on = false

--- Cada fotograma con el lobby a la vista. `calm`: ninguna ventana encima.
function M.step(dt: number, calm: boolean)
	local c = cur
	if c == nil then
		-- (con mando no hay mirilla con la que disparar)
		if not calm or UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			return
		end
		wait_s -= dt
		-- (Studio: el atributo AF_DEV_PREY = "drone" / "plane" / "gold" la saca ya)
		local dev = if STUDIO then workspace:GetAttribute("AF_DEV_PREY") else nil
		if dev ~= nil then
			workspace:SetAttribute("AF_DEV_PREY", nil)
			M.spawn((string.gsub(dev, "%*", "")))
			if string.find(dev, "%*") ~= nil and cur ~= nil then
				cur.speed *= 0.12 -- (con un * va muy despacio)
			end
			return
		end
		if wait_s <= 0 then
			rest(Data.GAP)
			M.spawn()
		end
		return
	end
	local vp = gui.AbsoluteSize
	if not calm then
		c.root:Destroy()
		cur = nil
		return
	end
	c.t += dt
	local v = c.speed
	if c.scare ~= nil then
		c.scare -= dt
		v *= 1.7
		if c.scare <= 0 then
			c.scare = nil
		end
	end
	if c.kind == "drone" then
		v *= 1 + 0.55 * math.sin(c.t * 1.7 + c.phase) -- (frena y acelera)
	end
	c.d += v * dt
	local span = vp.X + c.size * 1.6
	if c.d > span then
		c.root:Destroy()
		cur = nil
		return
	end
	local a = c.t * c.freq * 2 + c.phase
	local px, py = c.x, c.y
	c.x = if c.dir > 0 then c.d - c.size * 0.8 else vp.X + c.size * 0.8 - c.d
	c.y = c.y0 + (c.d - span * 0.5) * c.slope + math.sin(a) * c.wave
	c.root.Position = UDim2.fromOffset(c.x, c.y)
	if c.kind == "drone" then
		local tilt = c.dir * 10 + math.cos(a) * 7
		c.body.Rotation, c.shadow.Rotation = tilt, tilt
		for i, r in c.rotors do
			r.Rotation = (r.Rotation + dt * (if i % 2 == 0 then 1900 else -1900)) % 360
		end
	elseif px > -9e3 and dt > 0 then
		-- (el morro mira arriba en el dibujo)
		local h = math.deg(math.atan2(c.y - py, c.x - px)) + 90
		c.body.Rotation, c.shadow.Rotation = h, h
	end
end

return M
