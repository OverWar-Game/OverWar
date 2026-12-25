--!nonstrict
-- La parte 3D de la intro (UI/Intro la dirige): el mar de noche, la isla con su base, la flota enemiga,
-- la consola del botón, el silo, los cazas y la subida del misil por las nubes. No sabe nada de la
-- interfaz, de los textos ni del sonido.
--
-- Todo es función del tiempo: apply(t, c) coloca la cámara y cada cosa para el segundo `t` de la
-- historia (`c` es el reloj que nunca se para: olas, radar, bandera). Así la escena puede esperar al
-- jugador en el botón, y se puede mirar cualquier instante suelto al ajustarla.
--
-- El juego es 2D sobre un Workspace vacío: la escena vive en su carpeta, cambia la luz, el agua y la
-- cámara solo en este cliente y destroy() lo deja todo como estaba. Lo único que un LocalScript no puede
-- cambiar es Lighting.LightingStyle: está en Realistic en el lugar (fuera de aquí no se ve nada en 3D).
--
-- El protagonista es el avatar del jugador (UI/IntroHero): espera a la flota en el acantilado, aguanta los
-- disparos de aviso, y en la sala es su mano la que golpea el botón. `held` son los segundos que lleva la
-- escena parada esperando a que pulse (la pone el director): la sala sigue temblando mientras tanto.
--
-- opts: low (bajos recursos: menos barcos, menos nubes, sin sombras), phone (un móvil: a medio camino),
-- user (de quién es el avatar), tr (traduce los letreros de la consola). lighten() la aligera en marcha si
-- el aparato no puede.

local AssetService = game:GetService("AssetService")
local Lighting = game:GetService("Lighting")

local Art = require(game:GetService("ReplicatedStorage"):WaitForChild("Airfront").Assets.IntroArt)
local Hero = require("./IntroHero")

local IntroScene = {}
IntroScene.__index = IntroScene

--- Los cortes, en segundos. En `hold` se espera a que el jugador pulse; al pulsar se sigue en `press`.
IntroScene.CUT = {
	watch = 4.6,
	fleet = 8.0,
	count = 12.7,
	shells = 13.4,
	face = 15.9,
	console = 17.5,
	hold = 19.4,
	press = 19.65,
	isle = 20.2,
	silo = 23.0,
	jets = 25.2,
	rain = 27.0,
	climb = 30.0,
	white = 33.4,
	finish = 34.4,
}
local CUT = IntroScene.CUT

local V3 = Vector3.new
local CF = CFrame.new
local ANG = CFrame.Angles
local RGB = Color3.fromRGB
local rad, sin, cos, pi = math.rad, math.sin, math.cos, math.pi
local TURN = ANG(0, pi, 0)

local GOLD = RGB(255, 196, 96)
local AMBER = RGB(222, 170, 72)
local RED = RGB(255, 52, 40)

--- La base (el suelo de la isla está a 15 sobre el mar)
local GROUND = 15
local SILOS = { V3(0, GROUND, -84), V3(-54, GROUND, -78), V3(54, GROUND, -78) }
local FLAG = V3(16, GROUND, -117)
local ROOM = V3(3000, 300, 3000)
--- Dónde está el jugador: en el borde del acantilado, y de pie ante la consola
local CLIFF = V3(-3, GROUND, -118)
local STAND = V3(0, -2.2, 5.55)

--- Los disparos de aviso: { cuándo dispara, qué barco, dónde cae, cuándo cae }
local SHELLS = {
	{ CUT.fleet + 4.55, 5, V3(96, 0, -196), CUT.shells + 0.5 },
	{ CUT.fleet + 4.80, 7, V3(38, 0, -214), CUT.shells + 0.95 },
	{ CUT.fleet + 5.00, 6, V3(150, 0, -176), CUT.shells + 1.35 },
	{ CUT.fleet + 5.18, 5, V3(18, 0, -172), CUT.shells + 1.75 },
}
--- Los golpes que hacen temblar la sala (los del final, mientras espera al jugador).
IntroScene.HITS = { CUT.face + 0.5, CUT.console + 0.45, CUT.console + 1.75, CUT.console + 3.0, CUT.console + 4.1 }
local HITS = IntroScene.HITS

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
local function ease_out(k: number): number
	return 1 - (1 - k) * (1 - k)
end
local function seq(...: any): NumberSequence
	local p = { ... }
	local out = {}
	for i = 1, #p, 2 do
		table.insert(out, NumberSequenceKeypoint.new(p[i], p[i + 1]))
	end
	return NumberSequence.new(out)
end
local function cseq(...: any): ColorSequence
	local p = { ... }
	local out = {}
	for i = 1, #p, 2 do
		table.insert(out, ColorSequenceKeypoint.new(p[i], p[i + 1]))
	end
	return ColorSequence.new(out)
end

-- ---------------------------------------------------------------------------------------------
-- La luz del juego, guardada para devolverla
-- ---------------------------------------------------------------------------------------------

local LIGHT_PROPS = {
	"ClockTime",
	"GeographicLatitude",
	"Brightness",
	"Ambient",
	"OutdoorAmbient",
	"ColorShift_Top",
	"ColorShift_Bottom",
	"GlobalShadows",
	"FogStart",
	"FogEnd",
	"FogColor",
	"ExposureCompensation",
	"EnvironmentDiffuseScale",
	"EnvironmentSpecularScale",
}
local WATER_PROPS = { "WaterColor", "WaterReflectance", "WaterTransparency", "WaterWaveSize", "WaterWaveSpeed" }

local function read_props(inst: Instance, names: { string }): { [string]: any }
	local out = {}
	for _, n in names do
		pcall(function()
			out[n] = (inst :: any)[n]
		end)
	end
	return out
end
local function write_props(inst: Instance, props: { [string]: any })
	for n, v in props do
		pcall(function()
			(inst :: any)[n] = v
		end)
	end
end

-- ---------------------------------------------------------------------------------------------
-- Montaje
-- ---------------------------------------------------------------------------------------------

function IntroScene.new(opts: any?): any
	local o = opts or {}
	local self = setmetatable({}, IntroScene)
	self.low = o.low == true
	self.soft = self.low or o.phone == true
	-- (sin sombras, las luces de la base lo queman todo: más bajas)
	self._lum = if self.soft then 0.42 else 1
	--- cuántos: completa, en un móvil, con bajos recursos
	self._pick = function(full: number, phone: number, low: number): number
		return if self.low then low elseif self.soft then phone else full
	end
	self.tr = o.tr or function(s: string): string
		return s
	end
	self.ready = false
	self.failed = false
	self.camera = workspace.CurrentCamera
	self._cam_was = { self.camera.CameraType, self.camera.CFrame, self.camera.FieldOfView }
	self._tpl = {}
	self._bp = {}
	self._bc = {}
	self._lights = {}
	self._ships = {}
	self._jets = {}
	self._streaks = {}
	self._clouds = {}
	self._glows = {}
	self._events = {}
	self._t = -1
	self._rng = Random.new(41)
	self._shot = ""
	self._slice = os.clock()
	self.user = o.user
	self.held = 0
	return self
end

--- Entre trozos del montaje: no pasar de unos milisegundos por fotograma.
function IntroScene._breathe(self: any)
	if os.clock() - self._slice > 0.006 then
		task.wait()
		self._slice = os.clock()
	end
end

--- Trae los modelos (cede). false si alguno no llega: la intro sigue sin la parte 3D.
function IntroScene.load(self: any): boolean
	local left, bad = 0, false
	-- el avatar llega por su lado: sin él, la escena sigue
	task.spawn(function()
		local ok, h = pcall(Hero.new, self.user, not self.soft)
		self._hero_done = true
		if not ok or h == nil then
			return
		elseif self._gone then
			h:destroy()
			return
		end
		self.hero = h
		if self.root ~= nil then
			h.model.Parent = self.root
		end
	end)
	for name, m in Art.meshes do
		left += 1
		task.spawn(function()
			for try = 1, 2 do
				local ok, part = pcall(function()
					return AssetService:CreateMeshPartAsync(Content.fromAssetId(m[1]), {
						CollisionFidelity = Enum.CollisionFidelity.Box,
						RenderFidelity = Enum.RenderFidelity.Automatic,
					})
				end)
				if ok and part ~= nil then
					part.Name = name
					part.Size = m[2]
					part.Color = m[4]
					part.Material = if m[5] then Enum.Material.Neon else Enum.Material.SmoothPlastic
					part.Anchored = true
					part.CanCollide = false
					part.CanTouch = false
					part.CanQuery = false
					part.CastShadow = not self.soft
					self._tpl[name] = part
					break
				elseif try == 2 then
					bad = true
				else
					task.wait(0.5)
				end
			end
			left -= 1
		end)
	end
	local t0 = os.clock()
	while left > 0 and not bad and os.clock() - t0 < 12 do
		task.wait()
	end
	self.failed = bad or left > 0
	return not self.failed
end

local function plain(part: any)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

function IntroScene._part(self: any, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, parent: Instance?): any
	local p = Instance.new("Part")
	plain(p)
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.CastShadow = not self.soft
	p.Parent = parent or self.root
	return p
end

--- Un cilindro de pie (el eje de los cilindros de Roblox es X).
function IntroScene._disc(self: any, d: number, h: number, cf: CFrame, color: Color3, mat: Enum.Material?, parent: Instance?): any
	local p = self:_part(V3(h, d, d), cf * ANG(0, 0, pi / 2), color, mat, parent)
	p.Shape = Enum.PartType.Cylinder
	return p
end

--- Un modelo: sus piezas y dónde va cada una respecto a su centro. `mirror`: medias tapas del silo.
function IntroScene._rig(self: any, names: { string }, parent: Instance?): any
	local r = { parts = {}, offs = {}, by = {} }
	for _, n in names do
		local p = self._tpl[n]:Clone()
		p.Parent = parent or self.root
		table.insert(r.parts, p)
		table.insert(r.offs, CF(Art.meshes[n][3]) * TURN)
		r.by[n] = p
	end
	return r
end

function IntroScene._put(self: any, r: any, cf: CFrame)
	for i, p in r.parts do
		table.insert(self._bp, p)
		table.insert(self._bc, cf * r.offs[i])
	end
end

--- Un punto de brillo que mira siempre a la cámara (`size`, en studs).
function IntroScene._glow(self: any, at: Vector3, size: number, color: Color3, alpha: number?): any
	local a = Instance.new("Attachment")
	a.Position = at
	a.Parent = self.anchor
	local g = Instance.new("BillboardGui")
	g.Size = UDim2.fromScale(size, size)
	g.LightInfluence = 0
	g.Brightness = 2
	g.ClipsDescendants = false
	g.Adornee = a
	local im = Instance.new("ImageLabel")
	im.BackgroundTransparency = 1
	im.Size = UDim2.fromScale(1, 1)
	im.Image = Art.glow
	im.ImageColor3 = color
	im.ImageTransparency = 1 - (alpha or 1)
	im.Parent = g
	g.Parent = self.anchor
	return { att = a, gui = g, image = im, alpha = alpha or 1 }
end

--- Un haz de luz entre dos puntos de `anchor`.
function IntroScene._ray(self: any, w0: number, w1: number, color: ColorSequence, alpha: NumberSequence, segs: number?): any
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent = self.anchor
	a1.Parent = self.anchor
	local b = Instance.new("Beam")
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.Width0 = w0
	b.Width1 = w1
	b.Color = color
	b.Transparency = alpha
	b.LightEmission = 1
	b.LightInfluence = 0
	b.FaceCamera = true
	b.Segments = segs or 1
	b.Enabled = false
	b.Parent = self.anchor
	return { a0 = a0, a1 = a1, beam = b }
end

--- El haz de un foco: la mancha de brillo estirada, para que no tenga bordes.
function IntroScene._soft(self: any, r: any)
	r.beam.Texture = Art.glow
	r.beam.TextureMode = Enum.TextureMode.Stretch
	r.beam.TextureLength = 0.5
	r.beam.TextureSpeed = 0
end

--- Humo que solo sale a golpes (Emit).
function IntroScene._smoke(self: any, parent: any, props: any): any
	local e = Instance.new("ParticleEmitter")
	e.Texture = Art.smoke
	e.Enabled = false
	e.Rate = 0
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-30, 30)
	e.LightInfluence = 0
	e.EmissionDirection = Enum.NormalId.Top
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end

--- `go` se hace al pasar por el segundo `at` (no al saltar por encima de golpe).
function IntroScene._event(self: any, at: number, go: () -> ())
	table.insert(self._events, { at = at, go = go })
end

--- Una luz de la base: apagada (color oscuro) hasta el segundo `at`.
function IntroScene._lamp(self: any, part: any, at: number, color: Color3?, light: any?)
	local l = { part = part, at = at, color = color or GOLD, light = light, on = nil }
	table.insert(self._lights, l)
	return l
end

function IntroScene._sea(self: any)
	local T = workspace.Terrain
	self._water_was = read_props(T, WATER_PROPS)
	write_props(T, {
		WaterColor = RGB(44, 66, 94),
		WaterReflectance = 1,
		WaterTransparency = 0,
		WaterWaveSize = 0.6,
		WaterWaveSpeed = 14,
	})
	self._terrain = true
	local half = if self.low then 768 else 1024
	local step = 256
	for x = -half, half - step, step do
		for z = -half * 1.5, half * 0.5 - step, step do
			T:FillBlock(CF(x + step / 2, -8, z + step / 2), V3(step, 16, step), Enum.Material.Water)
			self:_breathe()
		end
	end
	-- más allá del agua, un fondo de su color hasta el horizonte (una pieza no pasa de 2048); la del centro
	-- queda justo bajo el agua y va honda, que si no asoma entre las olas
	local tile = half * 2
	for x = -3, 3 do
		for z = -3, 3 do
			local y = if x == 0 and z == 0 then -14 else -2.8
			local q = self:_part(V3(tile, 1, tile), CF(x * tile, y, z * tile - half * 0.5), RGB(9, 17, 31), Enum.Material.SmoothPlastic)
			q.Name = "Fondo"
			q.CastShadow = false
			q.Reflectance = 0
		end
	end
	-- el brillo de la luna en el agua: con gráficos bajos el agua no lo hace sola
	local p = self:_part(V3(320, 0.1, 900), CFrame.identity, RGB(0, 0, 0))
	p.Transparency = 1
	p.CastShadow = false
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Top
	g.LightInfluence = 0
	g.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	g.CanvasSize = Vector2.new(256, 512)
	g.MaxDistance = 0
	g.Adornee = p
	local im = Instance.new("ImageLabel")
	im.BackgroundTransparency = 1
	im.Size = UDim2.fromScale(1, 1)
	im.Image = Art.glow
	im.ImageColor3 = RGB(160, 186, 226)
	im.ImageTransparency = 0.5
	im.Parent = g
	g.Parent = p
	self.sheen = { part = p, gui = g, image = im }
end

--- El brillo va delante de la cámara, hacia donde está la luna.
local SHEEN: { [string]: number } = { island = 0.5, watch = 0.45, fleet = 0.4, rain = 0.24 }
function IntroScene._sheen_step(self: any, shot: string, eye: Vector3)
	local alpha = SHEEN[shot]
	self.sheen.gui.Enabled = alpha ~= nil
	if alpha ~= nil then
		self.sheen.image.ImageTransparency = 1 - alpha
		local m = Lighting:GetMoonDirection()
		local d = V3(m.X, 0, m.Z).Unit
		local at = V3(eye.X, 1.2, eye.Z) + d * 330
		table.insert(self._bp, self.sheen.part)
		table.insert(self._bc, CFrame.lookAt(at, at + d))
	end
end

function IntroScene._isle(self: any)
	local box = Instance.new("Model")
	box.Name = "Isla"
	local isle = self:_rig({ "isla_roca", "isla_llano", "isla_hierba" }, box)
	isle.by.isla_roca.Material = Enum.Material.Slate
	isle.by.isla_llano.Material = Enum.Material.Concrete
	isle.by.isla_hierba.Material = Enum.Material.Grass
	self:_put(isle, CFrame.identity)
	local base = self:_rig({ "base_muro", "base_techo", "base_luz" }, box)
	base.by.base_muro.Material = Enum.Material.Concrete
	base.by.base_techo.Material = Enum.Material.Metal
	base.by.base_luz.CastShadow = false
	self:_put(base, CF(12, GROUND, 6))
	self:_lamp(base.by.base_luz, CUT.isle + 0.45)

	-- la pista, con sus dos filas de luces
	self:_part(V3(214, 0.5, 20), CF(0, GROUND + 0.35, -38), RGB(30, 35, 43), Enum.Material.Asphalt, box)
	for i = 0, 10 do
		self:_part(V3(9, 0.1, 0.9), CF(-90 + i * 18, GROUND + 0.65, -38), RGB(150, 158, 168), nil, box)
	end
	local n = if self.low then 9 else 14
	for i = 0, n - 1 do
		local x = lerp(-104, 104, i / (n - 1))
		for _, z in { -49.5, -26.5 } do
			local p = self:_part(V3(1.3, 0.9, 1.3), CF(x, GROUND + 0.8, z), GOLD, nil, box)
			p.CastShadow = false
			self:_lamp(p, CUT.isle + 0.9 + i / n * 0.7, if i % 2 == 0 then GOLD else RGB(170, 205, 255))
		end
	end

	-- los tres silos: el brocal, la luz de dentro y las dos medias tapas
	self.silos = {}
	for i, at in SILOS do
		local cf = CF(at)
		local s = { at = at }
		self:_put(self:_rig({ "silo_brocal", "silo_franja" }, box), cf)
		s.glow = self:_disc(18.6, 0.4, cf * CF(0, 0.7, 0), GOLD, Enum.Material.SmoothPlastic, box)
		s.glow.CastShadow = false
		s.left = self:_rig({ "silo_tapa", "silo_tapa_franja" }, box)
		s.right = self:_rig({ "silo_tapa", "silo_tapa_franja" }, box)
		local light = Instance.new("PointLight")
		light.Color = GOLD
		light.Range = 46
		light.Brightness = 0
		light.Parent = s.glow
		s.light = light
		self:_lamp(s.glow, CUT.isle + 1.5 + i * 0.18)
		self.silos[i] = s
	end
	self:_breathe()

	-- luces de borde y focos que iluminan los edificios
	for i, p in {
		{ -62, 16, -8, 1 },
		{ 12, 22, -14, 0.55 },
		{ 60, 16, -12, 1.1 },
		{ 0, 24, -66, 1.7 },
	} do
		local lamp = self:_part(V3(1, 1, 1), CF(p[1], GROUND + p[2], p[3]), GOLD, nil, box)
		lamp.Transparency = 1
		local light = Instance.new("PointLight")
		light.Color = GOLD
		light.Range = 60
		light.Brightness = (if i == 4 then 1.3 else 2.4) * self._lum
		light.Enabled = false
		light.Parent = lamp
		self:_lamp(lamp, CUT.isle + p[4], GOLD, light)
	end

	-- radar
	self:_part(V3(3, 17, 3), CF(84, GROUND + 8.5, -10), RGB(66, 74, 86), Enum.Material.Metal, box)
	self:_part(V3(8, 2, 8), CF(84, GROUND + 1, -10), RGB(66, 74, 86), Enum.Material.Concrete, box)
	self.dish = self:_rig({ "radar_plato" }, box)

	-- la bandera: tiras de tela que ondean
	self:_part(V3(0.8, 46, 0.8), CF(FLAG + V3(0, 23, 0)), RGB(150, 160, 172), Enum.Material.Metal, box)
	self:_part(V3(6, 2, 6), CF(FLAG + V3(0, 1, 0)), RGB(80, 88, 100), Enum.Material.Concrete, box)
	self.flag = {}
	for i = 1, 14 do
		local p = self:_part(V3(1.95, 15, 0.25), CFrame.identity, RGB(30, 62, 122), nil, box)
		p.CastShadow = false
		table.insert(self.flag, p)
	end
	-- la franja dorada de la bandera
	self.flag_gold = {}
	for i = 1, 14 do
		local p = self:_part(V3(1.97, 3.4, 0.32), CFrame.identity, RGB(206, 140, 44), nil, box)
		p.CastShadow = false
		table.insert(self.flag_gold, p)
	end
	local lamp = self:_part(V3(2, 1.2, 2), CF(FLAG + V3(6, 2.2, -4)), GOLD, Enum.Material.Neon, box)
	local spot = Instance.new("PointLight")
	spot.Color = GOLD
	spot.Range = 58
	spot.Brightness = 1.6 * self._lum
	spot.Parent = lamp
	local up = self:_part(V3(0.5, 0.5, 0.5), CF(FLAG + V3(13, 30, -8)), GOLD, nil, box)
	up.Transparency = 1
	local wash = Instance.new("PointLight")
	wash.Color = GOLD
	wash.Range = 40
	wash.Brightness = 1.3 * self._lum
	wash.Parent = up
	table.insert(self._glows, self:_glow(FLAG + V3(6, 3.6, -4), 34, GOLD, 0.8))

	-- reflectores
	self.searchlights = {}
	for i, p in { V3(-104, GROUND, -20), V3(104, GROUND, -20), V3(-70, GROUND, -96), V3(74, GROUND, -94) } do
		self:_disc(5, 3, CF(p + V3(0, 1.5, 0)), RGB(60, 68, 80), Enum.Material.Metal, box)
		local r = self:_ray(
			3,
			46,
			cseq(0, RGB(255, 226, 168), 1, RGB(160, 190, 235)),
			seq(0, 0.2, 0.3, 0.55, 1, 1)
		)
		self:_soft(r)
		r.at = p + V3(0, 3, 0)
		r.on = CUT.isle + 1.2 + i * 0.16
		r.phase = i * 1.7
		self.searchlights[i] = r
	end
	box.Parent = self.root
end

local FLEET = {
	{ -62, -650, 0 },
	{ 62, -668, 1 },
	{ -128, -880, 0 },
	{ 126, -860, 1 },
	{ 4, -1035, 0 },
	{ -262, -1010, 1 },
	{ 258, -1030, 0 },
	{ -118, -1210, 1 },
	{ 132, -1225, 0 },
	{ -400, -1190, 0 },
	{ 396, -1180, 1 },
}

function IntroScene._fleet(self: any)
	local box = Instance.new("Model")
	box.Name = "Flota"
	local list = table.clone(FLEET)
	local far = self._pick(18, 10, 5)
	for i = 1, far do
		local x = lerp(-900, 900, (i - 0.5) / far) + self._rng:NextNumber(-40, 40)
		table.insert(list, { x, -1430 - (i * 7 % 5) * 95 - self._rng:NextNumber(0, 50), i % 2 })
	end
	for i, s in list do
		local near = i <= #FLEET
		local r = self:_rig(
			if near
				then { "barco_casco", "barco_torre", "barco_luz", "barco_rojo" }
				else { "barco_casco", "barco_torre", "barco_rojo" },
			box
		)
		r.x, r.z = s[1], s[2]
		r.near = near
		if near and (i <= 7 or not self.low) then
			-- las dos torretas de proa, que giran hacia la isla
			r.guns = {}
			for k, g in { CF(0, 14.4, -72), CF(0, 16.4, -55) } do
				local gun = self:_rig({ "barco_canon" }, box)
				gun.at, gun.yaw = g, (if s[3] == 0 then 1 else -1) * (0.75 + 0.3 * k)
				gun.by.barco_canon.CastShadow = false
				table.insert(r.guns, gun)
			end
		end
		r.side = if s[3] == 0 then -1 else 1
		r.phase = self._rng:NextNumber(0, 6)
		r.delay = self._rng:NextNumber(0, 0.9)
		for _, p in r.parts do
			if not near or p.Material == Enum.Material.Neon then
				p.CastShadow = false
			end
		end
		if near then
			r.by.barco_casco.Material = Enum.Material.Metal
			r.lamp = self:_glow(V3(0, 0, 0), 22, RED, 0.9)
			if i >= 5 and i <= 7 then
				r.flash = self:_glow(V3(0, 0, 0), 60, RGB(255, 232, 190), 0)
				r.puff = self:_smoke(r.flash.att, {
					Color = cseq(0, RGB(196, 190, 182), 1, RGB(84, 94, 112)),
					Size = seq(0, 7, 1, 30),
					Transparency = seq(0, 0.35, 0.5, 0.7, 1, 1),
					Lifetime = NumberRange.new(0.9, 1.6),
					Speed = NumberRange.new(14, 46),
					SpreadAngle = Vector2.new(50, 50),
					Drag = 2,
				})
			end
			if i <= 6 then
				-- la espuma de proa
				r.wake = {}
				for k = -1, 1, 2 do
					local w = self:_ray(3, 26, cseq(0, RGB(190, 210, 235), 1, RGB(90, 115, 150)), seq(0, 0.35, 0.3, 0.6, 1, 1))
					w.beam.FaceCamera = false
					w.beam.Texture = Art.smoke
					w.beam.TextureLength = 60
					w.beam.TextureMode = Enum.TextureMode.Static
					w.beam.TextureSpeed = 0.35
					w.beam.LightEmission = 0.3
					w.beam.Enabled = true
					w.k = k
					table.insert(r.wake, w)
				end
			end
			if i >= 3 and i <= 7 then
				r.beam = self:_ray(4, 70, cseq(0, RGB(225, 236, 255), 1, RGB(130, 165, 215)), seq(0, 0.2, 0.3, 0.6, 1, 1))
				self:_soft(r.beam)
			end
		end
		self._ships[i] = r
		self:_breathe()
	end
	box.Parent = self.root

	-- el rayo, al fondo
	self.bolt = {}
	local rng = Random.new(9)
	for k = 1, 2 do
		local x, y = if k == 1 then -430 else 380, 760
		local z = -2300
		while y > 0 do
			local nx, ny = x + rng:NextNumber(-60, 60), y - rng:NextNumber(50, 110)
			local a, b = V3(x, y, z), V3(nx, ny, z)
			local p = self:_part(V3(5, 5, (a - b).Magnitude + 3), CFrame.lookAt((a + b) / 2, b), RGB(214, 228, 255), Enum.Material.Neon)
			p.CastShadow = false
			p.Transparency = 1
			table.insert(self.bolt, { part = p, k = k })
			x, y = nx, ny
		end
		table.insert(self.bolt, { glow = self:_glow(V3(if k == 1 then -430 else 380, 480, -2280), 1500, RGB(120, 160, 230), 0), k = k })
	end
end

function IntroScene._air(self: any)
	-- cazas
	for i, off in { V3(0, 0, 0), V3(-34, 5, 44), V3(36, 3, 50) } do
		local r = self:_rig({ "caza_cuerpo", "caza_cristal" })
		r.by.caza_cuerpo.Material = Enum.Material.Metal
		r.off = off
		r.glow = {
			self:_glow(Vector3.zero, 13, RGB(150, 195, 255), 1),
			self:_glow(Vector3.zero, 13, RGB(150, 195, 255), 1),
		}
		r.trail = {
			self:_ray(0.3, 0.9, cseq(0, RGB(90, 130, 200), 1, RGB(170, 200, 240)), seq(0, 1, 1, 0.6)),
			self:_ray(0.3, 0.9, cseq(0, RGB(90, 130, 200), 1, RGB(170, 200, 240)), seq(0, 1, 1, 0.6)),
		}
		self._jets[i] = r
	end

	-- el misil de la historia
	self.missile = self:_rig({ "misil_cuerpo", "misil_oscuro", "misil_banda" })
	self.missile.glow = self:_glow(Vector3.zero, 46, RGB(255, 214, 150), 1)
	self.missile.core = self:_glow(Vector3.zero, 15, RGB(255, 246, 226), 1)
	local lamp = self:_part(V3(1, 1, 1), CFrame.identity, GOLD)
	lamp.Transparency = 1
	lamp.CastShadow = false
	local light = Instance.new("PointLight")
	light.Color = RGB(255, 206, 140)
	light.Range = 60
	light.Brightness = 0
	light.Parent = lamp
	self.missile.lamp, self.missile.light = lamp, light
	local tail = Instance.new("ParticleEmitter")
	tail.Texture = Art.smoke
	tail.Color = cseq(0, RGB(255, 206, 140), 0.07, RGB(170, 158, 148), 0.35, RGB(104, 118, 142), 1, RGB(60, 74, 98))
	tail.Size = seq(0, 5, 0.25, 15, 1, 34)
	tail.Transparency = seq(0, 0.15, 0.4, 0.45, 1, 1)
	tail.Lifetime = NumberRange.new(1.5, 2.3)
	tail.Rate = self._pick(70, 45, 26)
	tail.Speed = NumberRange.new(16, 30)
	tail.EmissionDirection = Enum.NormalId.Bottom
	tail.SpreadAngle = Vector2.new(13, 13)
	tail.Rotation = NumberRange.new(0, 360)
	tail.RotSpeed = NumberRange.new(-35, 35)
	tail.LightInfluence = 0
	tail.LightEmission = 0.12
	tail.Enabled = false
	tail.Parent = lamp
	self.missile.tail = tail
	-- el vapor que sale del silo al abrirse
	local vent = Instance.new("ParticleEmitter")
	vent.Texture = Art.smoke
	vent.Color = cseq(0, RGB(255, 190, 110), 0.35, RGB(190, 150, 108), 1, RGB(70, 84, 108))
	vent.Size = seq(0, 7, 1, 30)
	vent.Transparency = seq(0, 1, 0.12, 0.5, 0.5, 0.72, 1, 1)
	vent.Lifetime = NumberRange.new(1.3, 2.2)
	vent.Rate = self._pick(26, 18, 10)
	vent.Speed = NumberRange.new(16, 34)
	vent.EmissionDirection = Enum.NormalId.Top
	vent.SpreadAngle = Vector2.new(66, 66)
	vent.Rotation = NumberRange.new(0, 360)
	vent.RotSpeed = NumberRange.new(-25, 25)
	vent.LightInfluence = 0
	vent.LightEmission = 0.12
	vent.Drag = 1.4
	vent.Enabled = false
	vent.Parent = self.silos[1].glow
	self.vent = vent

	-- la lluvia de misiles sobre la flota: arcos de luz, sin explosiones
	local n = self._pick(42, 26, 14)
	for i = 1, n do
		local r = self:_ray(
			0.6,
			4.4,
			cseq(0, RGB(150, 84, 40), 0.6, RGB(255, 150, 54), 1, RGB(255, 226, 170)),
			seq(0, 1, 0.5, 0.5, 1, 0),
			10
		)
		local s = SILOS[1 + i % 3]
		r.p0 = s
		r.p2 = V3(self._rng:NextNumber(-430, 430), 20, self._rng:NextNumber(-1250, -560))
		r.p1 = V3(lerp(s.X, r.p2.X, 0.5) * 1.25, self._rng:NextNumber(760, 1250), lerp(s.Z, r.p2.Z, 0.42))
		r.start = CUT.jets + 0.2 + (i - 1) / n * 3.4
		r.dur = self._rng:NextNumber(3.0, 3.8)
		r.head = self:_glow(Vector3.zero, 30, RGB(255, 190, 100), 1)
		self._streaks[i] = r
	end
	self:_breathe()

	-- los disparos de aviso: el proyectil, y la columna de agua donde cae
	self._shells = {}
	for _, q in SHELLS do
		local f = FLEET[q[2]]
		local r = self:_ray(0.4, 3.2, cseq(0, RGB(120, 84, 60), 1, RGB(255, 236, 204)), seq(0, 1, 0.5, 0.6, 1, 0.05), 10)
		r.p0 = V3(f[1], 21, f[2] + (q[1] - 2.4) * 8 + 96)
		r.p2 = q[3]
		r.p1 = V3(lerp(r.p0.X, r.p2.X, 0.6), 250, lerp(r.p0.Z, r.p2.Z, 0.6))
		r.start, r.dur = q[1], q[4] - q[1]
		r.head = self:_glow(Vector3.zero, 11, RGB(255, 232, 196), 1)
		r.boom = self:_glow(q[3] + V3(0, 10, 0), 130, RGB(206, 222, 246), 0)
		table.insert(self._shells, r)
		local ship = self._ships[q[2]]
		self:_event(q[1], function()
			if ship.puff then
				ship.puff:Emit(self._pick(12, 8, 5))
			end
		end)
		local spot = Instance.new("Attachment")
		spot.Position = q[3]
		spot.Parent = self.anchor
		local column = self:_smoke(spot, {
			Color = cseq(0, RGB(226, 236, 248), 0.5, RGB(168, 186, 212), 1, RGB(108, 128, 160)),
			Size = seq(0, 5, 0.35, 12, 1, 20),
			Transparency = seq(0, 0.05, 0.4, 0.35, 1, 1),
			Lifetime = NumberRange.new(0.9, 1.9),
			Speed = NumberRange.new(30, 165),
			SpreadAngle = Vector2.new(7, 7),
			Acceleration = V3(0, -120, 0),
			Drag = 0.4,
			LightEmission = 0.1,
		})
		-- (las gotas que saltan)
		local drops = self:_smoke(spot, {
			Texture = Art.glow,
			Color = cseq(0, RGB(236, 244, 255), 1, RGB(150, 172, 206)),
			Size = seq(0, 2.6, 1, 1),
			Squash = seq(0, 1.6, 1, 0.8),
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Transparency = seq(0, 0.1, 0.7, 0.4, 1, 1),
			Lifetime = NumberRange.new(1.0, 2.0),
			Speed = NumberRange.new(60, 185),
			SpreadAngle = Vector2.new(20, 20),
			Acceleration = V3(0, -150, 0),
			Rotation = NumberRange.new(0, 0),
			RotSpeed = NumberRange.new(0, 0),
		})
		local skirt = self:_smoke(spot, {
			Color = cseq(0, RGB(206, 220, 238), 1, RGB(104, 124, 156)),
			Size = seq(0, 10, 1, 44),
			Transparency = seq(0, 0.2, 0.5, 0.6, 1, 1),
			Lifetime = NumberRange.new(0.9, 1.7),
			Speed = NumberRange.new(24, 62),
			SpreadAngle = Vector2.new(78, 78),
			Acceleration = V3(0, -30, 0),
			Drag = 1.6,
		})
		self:_event(q[4], function()
			column:Emit(self._pick(60, 36, 20))
			drops:Emit(self._pick(70, 36, 14))
			skirt:Emit(self._pick(20, 12, 7))
		end)
	end
end

function IntroScene._sky(self: any)
	-- nubes: tarjetas grandes que miran a la cámara. Unas rodean el camino del misil y otras hacen el
	-- mar de nubes que queda debajo al salir
	local function card(at: Vector3, w: number, color: Color3, alpha: number, near: number)
		local a = Instance.new("Attachment")
		a.Position = at
		a.Parent = self.anchor
		local g = Instance.new("BillboardGui")
		g.Size = UDim2.fromScale(w, w * 0.62)
		g.LightInfluence = 0
		g.Adornee = a
		g.Enabled = false
		local im = Instance.new("ImageLabel")
		im.BackgroundTransparency = 1
		im.Size = UDim2.fromScale(1, 1)
		im.Image = if self._rng:NextNumber() < 0.5 then Art.cloud1 else Art.cloud2
		im.ImageColor3 = color
		im.Rotation = self._rng:NextNumber(-14, 14)
		im.Parent = g
		g.Parent = self.anchor
		table.insert(self._clouds, { at = at, gui = g, image = im, alpha = alpha, near = near })
	end
	local rng = self._rng
	local x0, z0 = SILOS[1].X, SILOS[1].Z
	local column, deck = self._pick(18, 14, 9), self._pick(46, 32, 20)
	for i = 1, column do
		local a, r = i * 2.4, rng:NextNumber(60, 190)
		card(
			V3(x0 + cos(a) * r, lerp(960, 1580, (i - 0.5) / column) + rng:NextNumber(-20, 20), z0 + sin(a) * r),
			rng:NextNumber(190, 330),
			RGB(74, 94, 132),
			0.85,
			70
		)
	end
	for i = 1, deck do
		local a, r = i * 2.4, 90 + 1250 * math.sqrt(i / deck)
		card(
			V3(x0 + cos(a) * r, 1660 + rng:NextNumber(-60, 60), z0 + sin(a) * r),
			rng:NextNumber(620, 980),
			RGB(158, 178, 214):Lerp(RGB(92, 112, 152), rng:NextNumber()),
			0.95,
			120
		)
	end
	self:_breathe()
end

-- ---------------------------------------------------------------------------------------------
-- La consola
-- ---------------------------------------------------------------------------------------------

local FONT_HEAD = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
local FONT_BODY = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)

local function frame(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, alpha: number?): any
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 1 - (alpha or 1)
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end
local function ring(parent: Instance, x: number, y: number, d: number, color: Color3, alpha: number, thick: number)
	local f = frame(parent, x, y, d, d, color, 0)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Transparency = 1 - alpha
	s.Thickness = thick
	s.Parent = f
	return f
end
local function text(parent: Instance, x: number, y: number, w: number, h: number, str: string, size: number, color: Color3, head: boolean?): any
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = UDim2.fromOffset(x, y)
	l.Size = UDim2.fromOffset(w, h)
	l.FontFace = if head then FONT_HEAD else FONT_BODY
	l.TextSize = size
	l.TextColor3 = color
	l.Text = str
	l.Parent = parent
	return l
end

local function surface(part: any, w: number, h: number): any
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	g.CanvasSize = Vector2.new(w, h)
	g.LightInfluence = 0
	g.Brightness = 1.6
	g.Parent = part
	return g
end

function IntroScene._console(self: any)
	local box = Instance.new("Model")
	box.Name = "Consola"
	local R = CF(ROOM)
	local METAL, DARK = RGB(44, 53, 66), RGB(20, 26, 35)
	local function part(size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?)
		return self:_part(size, R * cf, color, mat or Enum.Material.Metal, box)
	end
	-- la sala
	part(V3(60, 1, 50), CF(0, -2.7, 0), RGB(16, 21, 29))
	part(V3(60, 1, 50), CF(0, 21, 0), RGB(12, 16, 23))
	part(V3(60, 24, 1), CF(0, 9, -13), RGB(34, 44, 60))
	part(V3(60, 24, 1), CF(0, 9, 24), RGB(10, 13, 19))
	part(V3(1, 24, 50), CF(-26, 9, 0), RGB(18, 24, 33))
	part(V3(1, 24, 50), CF(26, 9, 0), RGB(18, 24, 33))
	-- (detrás del jugador: tubos rojos, pilotos y tuberías, para que la sala no sea un pozo)
	for _, x in { -21, -13, 13, 21 } do
		part(V3(0.5, 13, 0.4), CF(x, 8, 23.3), RGB(190, 30, 22), Enum.Material.Neon).CastShadow = false
		part(V3(3.4, 17, 1.2), CF(x + 3.4 * math.sign(-x), 7.5, 23), RGB(30, 37, 48))
	end
	for _, y in { 15.6, 17.4 } do
		self:_disc(1.2, 50, R * CF(0, y, 21.6) * ANG(0, 0, pi / 2), RGB(44, 52, 64), Enum.Material.Metal, box)
	end
	for i = 0, 8 do
		local p = part(V3(1.3, 0.7, 0.3), CF(-7.2 + i * 1.8, 11 + (i % 3) * 1.5, 23.4), if i % 2 == 0 then RGB(96, 150, 205) else AMBER, Enum.Material.Neon)
		p.CastShadow = false
	end
	for x = -24, 24, 6 do
		part(V3(1.1, 24, 1.4), CF(x, 9, -12), RGB(52, 64, 84))
	end
	-- la mesa
	local desk = CF(0, 3, 0) * ANG(rad(13), 0, 0)
	part(V3(27, 1, 9), desk, METAL)
	part(V3(27.4, 0.5, 0.6), desk * CF(0, 0.45, 4.5), RGB(70, 82, 98))
	part(V3(26, 6, 1), CF(0, -1.2, 3.4), DARK)
	part(V3(27, 5, 1), CF(0, 4.6, -4.6) * ANG(rad(-14), 0, 0), RGB(32, 40, 51))
	for _, x in { -9.4, 9.4 } do
		part(V3(6.4, 0.25, 6), desk * CF(x, 0.6, 0), RGB(28, 35, 46))
	end
	-- pilotos y teclas de los lados
	self.pilots = {}
	local rng = Random.new(5)
	for _, side in { -1, 1 } do
		for i = 0, 5 do
			for j = 0, 3 do
				local at = desk * CF(side * (6.9 + i * 1.0), 0.8, -2.1 + j * 1.3)
				if j == 0 then
					local col = ({ GOLD, RED, RGB(110, 170, 235) })[rng:NextInteger(1, 3)]
					local p = part(V3(0.42, 0.22, 0.42), at, col, Enum.Material.Neon)
					p.CastShadow = false
					table.insert(self.pilots, { part = p, color = col, phase = rng:NextNumber(0, 6), rate = rng:NextNumber(1.4, 4) })
				else
					part(V3(0.7, 0.3, 0.8), at, RGB(62, 72, 88))
				end
			end
		end
	end
	-- la placa del botón, con franjas de peligro
	local spot = desk * CF(0, 0, 1.55)
	local plate = part(V3(7.2, 0.3, 5.8), spot * CF(0, 0.62, 0), RGB(26, 32, 42))
	local g = surface(plate, 400, 322)
	g.Face = Enum.NormalId.Top
	g.Brightness = 0.6
	g.ClipsDescendants = true
	for _, y in { 9, 313 } do
		local strip = frame(g, 200, y, 400, 26, RGB(18, 20, 24))
		strip.ClipsDescendants = true
		for i = -1, 9 do
			local s = frame(strip, i * 52, 22, 24, 110, AMBER)
			s.Rotation = 38
		end
	end
	-- el botón
	self:_disc(5.0, 0.7, R * spot * CF(0, 1.0, 0), RGB(58, 67, 82), Enum.Material.Metal, box)
	self.button_ring = self:_disc(4.5, 0.75, R * spot * CF(0, 1.06, 0), RGB(255, 150, 40), Enum.Material.Neon, box)
	self:_disc(4.1, 0.85, R * spot * CF(0, 1.08, 0), RGB(30, 36, 46), Enum.Material.Metal, box)
	self.button_at = R * spot * CF(0, 1.55, 0)
	self.desk_at = R * desk
	self.button = {
		self:_disc(3.5, 1.1, self.button_at, RGB(170, 78, 12), Enum.Material.SmoothPlastic, box),
		self:_disc(3.1, 1.36, self.button_at, RGB(206, 86, 16), Enum.Material.Neon, box),
	}
	local bl = Instance.new("PointLight")
	bl.Color = GOLD
	bl.Range = 13
	bl.Brightness = 2
	local holder = part(V3(0.2, 0.2, 0.2), spot * CF(0, 4.4, 0.4), GOLD)
	holder.Transparency = 1
	bl.Parent = holder
	self.button_light = bl

	-- la pantalla del radar
	part(V3(17.6, 9.6, 0.8), CF(0, 11.4, -7.4), RGB(34, 42, 54))
	local screen = part(V3(16.6, 8.6, 0.3), CF(0, 11.4, -6.9) * TURN, RGB(6, 10, 16))
	screen.Material = Enum.Material.SmoothPlastic
	local s = surface(screen, 960, 498)
	local bg = frame(s, 480, 249, 960, 498, RGB(7, 13, 21))
	bg.ClipsDescendants = true
	for i = 1, 11 do
		frame(bg, i * 80, 249, 1, 498, RGB(70, 104, 140), 0.25)
	end
	for i = 1, 6 do
		frame(bg, 480, i * 80 - 31, 960, 1, RGB(70, 104, 140), 0.25)
	end
	local cx, cy = 480, 430
	for i, d in { 220, 440, 660, 880 } do
		ring(bg, cx, cy, d, RGB(96, 140, 184), 0.65 - i * 0.1, 2)
	end
	local sweep = frame(bg, cx, cy, 900, 3, RGB(150, 200, 245), 1)
	local grad = Instance.new("UIGradient")
	grad.Transparency = seq(0, 0, 0.5, 0.4, 0.501, 1, 1, 1)
	grad.Parent = sweep
	self.sweep = sweep
	local home = frame(bg, cx, cy, 20, 20, GOLD)
	home.Rotation = 45
	ring(bg, cx, cy, 46, GOLD, 0.9, 2)
	self.dots = {}
	local rd = Random.new(12)
	for i = 1, 40 do
		local a = rad(200 + (i * 37 % 140) + rd:NextNumber(-3, 3))
		local r = 150 + (i * 53 % 230) + rd:NextNumber(-8, 8)
		local d = frame(bg, cx + cos(a) * r, cy + sin(a) * r, 11, 11, RED)
		d.Rotation = 45
		table.insert(self.dots, { frame = d, a = a })
	end
	text(bg, 104, 34, 190, 36, self.tr("ENEMY FLEET"), 28, RED, true)
	self.count = text(bg, 860, 58, 170, 92, "40", 84, RED, true)
	text(bg, 860, 112, 190, 28, self.tr("SHIPS"), 24, RGB(230, 150, 140))
	text(bg, cx, cy + 46, 200, 28, self.tr("OUR BASE"), 22, GOLD)
	local sl = Instance.new("PointLight")
	sl.Color = RGB(255, 96, 84)
	sl.Range = 24
	sl.Brightness = 1.5
	local sh = part(V3(0.2, 0.2, 0.2), CF(0, 10, -3), RED)
	sh.Transparency = 1
	sl.Parent = sh
	self.screen_light = sl
	self.fills = {}
	for _, x in { -11, 11 } do
		local h = part(V3(0.2, 0.2, 0.2), CF(x, 13, 3), RED)
		h.Transparency = 1
		local fill = Instance.new("PointLight")
		fill.Color = RGB(120, 165, 230)
		fill.Range = 32
		fill.Brightness = 3.4
		fill.Parent = h
		table.insert(self.fills, fill)
	end
	-- la alarma: la sala entera late en rojo y un faro da vueltas
	local top = part(V3(0.2, 0.2, 0.2), CF(0, 16.5, 9), RED)
	top.Transparency = 1
	local alarm = Instance.new("PointLight")
	alarm.Color = RGB(255, 44, 30)
	alarm.Range = 46
	alarm.Brightness = 0
	alarm.Parent = top
	self.alarm = alarm
	local rear = part(V3(0.2, 0.2, 0.2), CF(0, 10, 17), RED)
	rear.Transparency = 1
	local glow = alarm:Clone()
	glow.Range = 30
	glow.Parent = rear
	self.alarm_rear = glow
	self.beacons = {}
	for _, x in { -17, 17 } do
		self:_disc(1.8, 1.4, R * CF(x, 19.6, -9), RGB(255, 60, 44), Enum.Material.Neon, box).CastShadow = false
		if not self.soft then
			local b = part(V3(0.2, 0.2, 0.2), CF(x, 18.6, -8), RED)
			b.Transparency = 1
			local sp = Instance.new("SpotLight")
			sp.Color = RGB(255, 40, 28)
			sp.Range = 60
			sp.Angle = 64
			sp.Brightness = 9
			sp.Parent = b
			table.insert(self.beacons, { part = b, at = R * CF(x, 18.6, -8), s = if x < 0 then 1 else -1 })
		end
	end
	-- el polvo que cae del techo con cada golpe
	local dust = part(V3(30, 0.2, 16), CF(0, 19.6, 0), RED)
	dust.Transparency = 1
	dust.CastShadow = false
	self.dust = self:_smoke(dust, {
		Color = cseq(0, RGB(150, 146, 142), 1, RGB(96, 92, 92)),
		Size = seq(0, 0.5, 1, 3.2),
		Transparency = seq(0, 0.45, 0.6, 0.75, 1, 1),
		Lifetime = NumberRange.new(1.2, 2.2),
		Speed = NumberRange.new(3, 9),
		SpreadAngle = Vector2.new(18, 18),
		Acceleration = V3(0, -7, 0),
		EmissionDirection = Enum.NormalId.Bottom,
	})
	-- pantallas de los lados
	self.bars = {}
	for _, side in { -1, 1 } do
		local cf = CF(side * 13.6, 10, -4.6) * ANG(0, rad(-side * 34), 0)
		part(V3(8.4, 6.4, 0.6), cf * CF(0, 0, -0.4), RGB(34, 42, 54))
		local p = part(V3(7.6, 5.6, 0.2), cf * TURN, RGB(6, 10, 16), Enum.Material.SmoothPlastic)
		local sg = surface(p, 380, 280)
		local b = frame(sg, 190, 140, 380, 280, RGB(8, 15, 24))
		b.ClipsDescendants = true
		for i = 1, 9 do
			local bar = frame(b, 24 + i * 34, 252, 20, 60, if side < 0 then RGB(96, 150, 205) else AMBER, 0.85)
			bar.AnchorPoint = Vector2.new(0.5, 1)
			table.insert(self.bars, bar)
		end
		frame(b, 190, 256, 330, 2, RGB(120, 150, 180), 0.8)
	end
	box.Parent = self.root
	self:_breathe()
end

--- Monta la escena (cede entre trozos). Antes, load().
function IntroScene.build(self: any)
	self._slice = os.clock()
	local root = Instance.new("Folder")
	root.Name = "IntroEscena"
	self.root = root
	local anchor = self:_part(V3(0.1, 0.1, 0.1), CFrame.identity, RGB(0, 0, 0))
	anchor.Transparency = 1
	anchor.CastShadow = false
	self.anchor = anchor
	root.Parent = workspace
	self:_isle()
	self:_fleet()
	self:_air()
	self:_sky()
	self:_console()
	for _, at in HITS do
		self:_event(at, function()
			self.dust:Emit(self._pick(26, 16, 9))
		end)
	end
	self:_light()
	self:_sea()
	self:_flush()
	-- (un momento más para el avatar, si aún viene de camino)
	local t0 = os.clock()
	while not self._hero_done and os.clock() - t0 < 2.5 do
		task.wait()
	end
	if self.hero ~= nil then
		self.hero.model.Parent = root
	end
	self.ready = true
end

-- ---------------------------------------------------------------------------------------------
-- La luz de la noche
-- ---------------------------------------------------------------------------------------------

function IntroScene._light(self: any)
	self._light_was = read_props(Lighting, LIGHT_PROPS)
	self._fx_was = {}
	for _, c in Lighting:GetChildren() do
		if c:IsA("PostEffect") then
			table.insert(self._fx_was, { c, c.Enabled })
			c.Enabled = false
		end
	end
	write_props(Lighting, {
		GlobalShadows = not self.soft,
		Brightness = 3,
		Ambient = RGB(60, 74, 100),
		OutdoorAmbient = RGB(84, 98, 126),
		ColorShift_Top = RGB(0, 0, 0),
		ColorShift_Bottom = RGB(0, 0, 0),
		EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 1,
		FogStart = 0,
		FogEnd = 100000,
		ExposureCompensation = 0,
	})
	local function add(class: string, props: { [string]: any }): any
		local i = Instance.new(class)
		i.Name = "Intro" .. class
		write_props(i, props)
		i.Parent = Lighting
		table.insert(self._fx, i)
		return i
	end
	self._fx = {}
	self.sky = add("Sky", { StarCount = 5000, MoonAngularSize = 6, SunAngularSize = 0 })
	self.air = add("Atmosphere", {
		Density = 0.3,
		Offset = 0.1,
		Color = RGB(92, 106, 132),
		Decay = RGB(40, 52, 78),
		Glare = 0,
		Haze = 1.5,
	})
	self.bloom = add("BloomEffect", { Intensity = 0.8, Size = 26, Threshold = 1 })
	self.grade = add("ColorCorrectionEffect", { Contrast = 0.18, Saturation = -0.36, TintColor = RGB(250, 250, 255), Brightness = 0 })
end

--- La latitud y la hora ponen la luna (detrás de la isla, detrás de la flota o alumbrando la base de
--- frente); la bruma y la exposición cambian con la toma.
local MOOD = {
	island = { lat = 90, clock = 1.8, density = 0.3, haze = 1.5, exposure = 0.8 },
	fleet = { lat = -40, clock = 22.5, density = 0.32, haze = 1.6, exposure = 0.8 },
	console = { lat = 0, clock = 0, density = 0, haze = 0, exposure = 0.55 },
	watch = { lat = -40, clock = 22.5, density = 0.26, haze = 1.4, exposure = 1.0 },
	shells = { lat = -62, clock = 22, density = 0.3, haze = 1.5, exposure = 0.95 },
	base = { lat = -25, clock = 21.5, density = 0.28, haze = 1.2, exposure = 0.7 },
	rain = { lat = 90, clock = 3, density = 0.3, haze = 1.5, exposure = 0.8 },
	climb = { lat = -60, clock = 23, density = 0.34, haze = 1.4, exposure = 0.7 },
}

function IntroScene._mood(self: any, name: string)
	if self._mood_name == name then
		return
	end
	self._mood_name = name
	local m = MOOD[name]
	Lighting.GeographicLatitude = m.lat
	Lighting.ClockTime = m.clock
	-- (sin sombras ni luces finas, la sala queda más oscura)
	self._exposure = m.exposure + (if self.soft and name == "console" then 0.3 else 0)
	Lighting.ExposureCompensation = self._exposure
	self.air.Density = m.density
	self.air.Haze = m.haze
end

-- ---------------------------------------------------------------------------------------------
-- Cada fotograma
-- ---------------------------------------------------------------------------------------------

function IntroScene._flush(self: any)
	if #self._bp > 0 then
		workspace:BulkMoveTo(self._bp, self._bc, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(self._bp)
		table.clear(self._bc)
	end
end

local FAR = CF(0, -4000, 0)

local function wobble(c: number, amp: number, rate: number): CFrame
	return ANG(
		math.noise(c * rate, 1.3) * amp,
		math.noise(c * rate, 7.7) * amp,
		math.noise(c * rate, 13.1) * amp * 0.6
	)
end

--- Destellos del rayo: 0..1 en el segundo t (y qué rayo es).
local BOLTS = { { CUT.watch + 0.5, 1 }, { CUT.watch + 0.72, 1 }, { CUT.fleet + 2.4, 2 }, { CUT.fleet + 2.56, 2 } }
local function flash(t: number): (number, number)
	local f, k = 0, 0
	for _, b in BOLTS do
		local d = t - b[1]
		if d >= 0 and d < 0.6 then
			local v = math.exp(-d * 9)
			if v > f then
				f, k = v, b[2]
			end
		end
	end
	return f, k
end

--- La sacudida (0..1) en el segundo `s`, de una lista de golpes.
local function jolt(s: number, hits: { number }, decay: number): number
	local v = 0
	for _, h in hits do
		local d = s - h
		if d >= 0 and d < 1.4 then
			v = math.max(v, math.exp(-d * decay))
		end
	end
	return v
end
local SPLASHES = {}
for _, q in SHELLS do
	table.insert(SPLASHES, q[4])
end

local function bez(p0: Vector3, p1: Vector3, p2: Vector3, u: number): (Vector3, Vector3)
	local q = 1 - u
	return p0 * (q * q) + p1 * (2 * q * u) + p2 * (u * u), (p1 - p0) * (2 * q) + (p2 - p1) * (2 * u)
end

local function along(p: Vector3, d: Vector3): CFrame
	local x = d.Unit
	local up = if math.abs(x.Y) > 0.98 then V3(0, 0, 1) else V3(0, 1, 0)
	local z = x:Cross(up).Unit
	return CFrame.fromMatrix(p, x, z:Cross(x), z)
end

--- Un arco de luz entre los puntos u0 y u1 de su camino.
local function arc(r: any, u0: number, u1: number)
	local a, da = bez(r.p0, r.p1, r.p2, u0)
	local b, db = bez(r.p0, r.p1, r.p2, u1)
	r.a0.CFrame = along(a, da)
	r.a1.CFrame = along(b, db)
	r.beam.CurveSize0 = da.Magnitude * (u1 - u0) / 3
	r.beam.CurveSize1 = db.Magnitude * (u1 - u0) / 3
	return b
end

function IntroScene._ships_step(self: any, t: number, c: number, live: boolean)
	local go = (if t < CUT.isle then math.max(t - 2.4, 0) else t - 5) * 8
	for i, r in self._ships do
		local turn = smooth(CUT.rain + 0.7 + r.delay, CUT.rain + 4.6 + r.delay, t)
		local z = r.z + go
		local cf = CF(r.x + r.side * turn * 30, sin(c * 0.55 + r.phase) * 0.9 - 0.4, z)
			* ANG(0, pi + r.side * turn * 1.5, 0)
			* ANG(sin(c * 0.5 + r.phase) * 0.012, 0, sin(c * 0.4 + r.phase * 2) * 0.016 + r.side * math.sin(turn * pi) * 0.09)
		self:_put(r, cf)
		if r.guns then
			local aim = smooth(CUT.fleet + 1.2 + r.delay, CUT.fleet + 3.4 + r.delay, t)
			for _, g in r.guns do
				self:_put(g, cf * g.at * ANG(0, g.yaw * (1 - aim), 0))
			end
		end
		if r.flash then
			local f = 0
			for _, q in SHELLS do
				local d = t - q[1]
				if q[2] == i and d >= 0 and d < 0.7 then
					f = math.max(f, math.exp(-d * 8))
				end
			end
			r.flash.att.CFrame = cf * CF(0, 21, -84) * ANG(-pi / 2, 0, 0)
			r.flash.gui.Enabled = f > 0.02
			r.flash.image.ImageTransparency = 1 - f
		end
		if r.lamp then
			r.lamp.att.Position = (cf * CF(0, 61, -13)).Position
			r.lamp.image.ImageTransparency = if (c * 0.9 + r.phase) % 1.6 < 0.9 then 0.15 else 0.85
		end
		if r.wake then
			for _, w in r.wake do
				local p = cf * CF(w.k * 1.5, 0, -104)
				local q = cf * CF(w.k * 34, 0, 40)
				local a = V3(p.X, 0.7, p.Z)
				local b = V3(q.X, 0.7, q.Z)
				local x = (b - a).Unit
				w.a0.CFrame = CFrame.fromMatrix(a, x, V3(0, 1, 0), x:Cross(V3(0, 1, 0)))
				w.a1.CFrame = CFrame.fromMatrix(b, x, V3(0, 1, 0), x:Cross(V3(0, 1, 0)))
			end
		end
		if r.beam then
			local a = (cf * CF(0, 36, -20)).Position
			local yaw = sin(c * 0.7 + r.phase) * 0.5
			local d = (cf * ANG(0.42, yaw, 0)).LookVector
			r.beam.a0.Position = a
			r.beam.a1.Position = a + d * 420
			r.beam.beam.Enabled = live and turn < 0.4
		end
	end
end

function IntroScene._isle_step(self: any, t: number, c: number)
	for _, l in self._lights do
		local on = t >= l.at
		if on ~= l.on then
			l.on = on
			if l.part.Transparency < 1 then
				l.part.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
				l.part.Color = if on then l.color else RGB(34, 40, 50)
			end
			if l.light then
				l.light.Enabled = on
			end
		end
	end
	self:_put(self.dish, CF(84, GROUND + 24, -10) * ANG(0, c * 1.1, 0) * ANG(rad(-14), 0, 0))
	-- la bandera: cada tira sigue a la anterior
	local at = CF(FLAG + V3(0.5, 38, 0))
	for i, p in self.flag do
		local w = i / 14
		local yaw = sin(c * 4.6 - i * 0.55) * 0.42 * w + sin(c * 2.1) * 0.08
		at = at * ANG(0, yaw - (if i > 1 then self._flag_yaw or 0 else 0), 0)
		self._flag_yaw = yaw
		local cf = at * CF(0.95, sin(c * 3.1 - i * 0.5) * 0.35 * w, 0)
		table.insert(self._bp, p)
		table.insert(self._bc, cf)
		table.insert(self._bp, self.flag_gold[i])
		table.insert(self._bc, cf)
		at = at * CF(1.86, 0, 0)
	end
	for _, r in self.searchlights do
		local on = t >= r.on and t < CUT.climb
		r.beam.Enabled = on
		if on then
			local a = c * 0.55 + r.phase
			local d = V3(sin(a) * 0.55, 1, -0.45 + cos(a * 0.8) * 0.4).Unit
			r.a0.Position = r.at
			r.a1.Position = r.at + d * 430
		end
	end
end

--- Las tapas de los silos (0 cerradas, 1 abiertas).
function IntroScene._hatch(self: any, s: any, k: number)
	local e = k * k * (3 - 2 * k)
	local base = CF(s.at + V3(0, 2.45, 0))
	self:_put(s.right, base * CF(10.3, 0, 0) * ANG(0, 0, -e * rad(104)) * CF(-10.3, 0, 0))
	self:_put(s.left, base * ANG(0, pi, 0) * CF(10.3, 0, 0) * ANG(0, 0, -e * rad(104)) * CF(-10.3, 0, 0))
	s.light.Brightness = e * 3.4 * self._lum
end

function IntroScene._missile_step(self: any, cf: CFrame?, power: number, tail: boolean)
	local m = self.missile
	local on = cf ~= nil
	self:_put(m, cf or FAR)
	m.glow.gui.Enabled = on and power > 0
	m.core.gui.Enabled = on and power > 0
	m.light.Brightness = if on then power * 9 * self._lum else 0
	if m.tail.Enabled ~= tail then
		m.tail.Enabled = tail
	end
	if cf ~= nil then
		local n = cf * CF(0, -23, 0)
		table.insert(self._bp, m.lamp)
		table.insert(self._bc, n)
		m.glow.att.Position = (cf * CF(0, -25, 0)).Position
		m.core.att.Position = (cf * CF(0, -23, 0)).Position
		m.glow.image.ImageTransparency = 1 - power * 0.85
		m.core.image.ImageTransparency = 1 - power
	end
end

function IntroScene._jets_step(self: any, t: number, c: number): Vector3
	local d = t - CUT.jets
	local on = d > -0.4 and d < 1.8
	local lead = V3(12, 78, 585 - (d + 0.4) * 520)
	for i, r in self._jets do
		local p = lead + r.off
		local cf = if on
			then CF(p) * ANG(rad(3), 0, sin(c * 1.6 + i) * 0.12 + (if i == 2 then 0.1 elseif i == 3 then -0.1 else 0))
			else FAR
		self:_put(r, cf)
		for k = 1, 2 do
			local s = if k == 1 then -1.55 else 1.55
			local tip = if k == 1 then -17 else 17
			r.glow[k].gui.Enabled = on
			r.glow[k].att.Position = (cf * CF(s, 0.2, 23)).Position
			local w = r.trail[k]
			w.beam.Enabled = on
			w.a1.Position = (cf * CF(tip, 1, 6)).Position
			w.a0.Position = (cf * CF(tip, 1, 190)).Position
		end
	end
	return lead
end

function IntroScene._streaks_step(self: any, t: number)
	for _, r in self._streaks do
		local u = (t - r.start) / r.dur
		local on = u > 0.02 and u < 1 and t < CUT.climb
		r.beam.Enabled = on
		r.head.gui.Enabled = on
		if on then
			-- (desde la isla se ven de cerca: más finos)
			r.beam.Width1 = if t < CUT.rain then 1.4 else 4.4
			local b = arc(r, math.max(u - 0.15, 0), u)
			r.head.att.Position = b
		end
	end
end

function IntroScene._shells_step(self: any, t: number)
	for _, r in self._shells do
		local u = (t - r.start) / r.dur
		local on = u > 0.03 and u < 1
		r.beam.Enabled = on
		r.head.gui.Enabled = on
		if on then
			r.head.att.Position = arc(r, math.max(u - 0.12, 0), u)
		end
		local d = t - r.start - r.dur
		local f = if d >= 0 and d < 0.8 then math.exp(-d * 7) else 0
		r.boom.gui.Enabled = f > 0.02
		r.boom.image.ImageTransparency = 1 - f * 0.8
	end
end

--- El jugador, en cada toma.
function IntroScene._hero_step(self: any, shot: string, t: number, c: number)
	local h = self.hero
	if h == nil then
		return
	end
	local bp, bc = self._bp, self._bc
	if shot == "island" or shot == "watch" or shot == "fleet" then
		h:put(bp, bc, CF(CLIFF), Hero.stand(c, 0.03, 0.12 * sin(c * 0.5)))
	elseif shot == "shells" then
		-- mira caer los proyectiles, se cubre del agua y corre hacia la base
		local d = t - CUT.shells
		local pose = Hero.stand(c, 0.22 * (1 - smooth(0.4, 0.6, d)), -0.35)
		pose = Hero.blend(pose, Hero.brace(c), smooth(0.92, 1.12, d))
		local go = math.max(d - 1.62, 0)
		pose = Hero.blend(pose, Hero.run(go * 13), smooth(1.6, 1.8, d))
		local yaw = -2.5 * smooth(1.55, 1.95, d)
		h:put(bp, bc, CF(CLIFF) * ANG(0, yaw, 0) * CF(0, 0, -26 * go * go - 6 * go), pose)
	elseif shot == "face" or shot == "console" then
		local d = t - CUT.face
		local k = smooth(0, 0.6, d)
		local shake = jolt(t + self.held, HITS, 5)
		local lean = 0.3 + 0.7 * smooth(CUT.console - 0.9, CUT.console - 0.3, t)
		local slam = smooth(CUT.press - 0.02, CUT.press + 0.08, t)
		local pose = Hero.blend(Hero.run(d * 12), Hero.lean(c, lean + slam * 0.25), smooth(0.35, 0.75, d))
		if shot == "face" then
			-- (levanta la vista a la pantalla y la baja al botón)
			pose.Neck = ANG(lerp(0.16, -0.3, smooth(1.0, 1.3, d)) * smooth(0.35, 0.75, d), 0, 0)
		end
		local at = CF(ROOM + STAND + V3(sin(c * 31) * 0.07 * shake, 0, lerp(7, 0, k)))
		local hands = nil
		if d > 0.75 then
			local tremble = V3(sin(c * 17) * 0.03, sin(c * 21) * 0.04, 0)
			local PALM = CFrame.fromMatrix(Vector3.zero, V3(0, 1, 0), V3(0, 0, 1), V3(1, 0, 0))
			local up = self.button_at * CF(V3(0.8, 3.0 + 0.16 * sin(c * 2.2), 0.35) + tremble)
			local down = self.button_at * CF(0, 1.5 - 0.5 * slam, 0.35)
			local rest = self.desk_at * CF(3.3, 1.35, 3.5) * ANG(0, -0.25, 0)
			hands = {
				Right = { rest:Lerp(up, smooth(CUT.console - 0.15, CUT.console + 0.35, t)):Lerp(down, slam) * PALM, V3(1, 0.5 + slam, 0.5) },
				Left = { self.desk_at * CF(-3.3, 1.35, 3.5) * ANG(0, 0.25, 0) * CFrame.fromMatrix(Vector3.zero, V3(0, -1, 0), V3(0, 0, 1), V3(-1, 0, 0)), V3(-1, 0.4, 0.6) },
			}
		end
		h:put(bp, bc, at, pose, hands)
	elseif shot == "jets" then
		local d = t - CUT.jets
		h:put(bp, bc, CF(CLIFF) * ANG(0, 0.12, 0), Hero.point(c, smooth(0.25, 0.5, d)))
	else
		h:hide(bp, bc)
	end
end

function IntroScene._clouds_step(self: any, on: boolean, eye: Vector3)
	if on ~= self._clouds_on then
		self._clouds_on = on
		for _, k in self._clouds do
			k.gui.Enabled = on
		end
	end
	if on then
		for _, k in self._clouds do
			local d = (k.at - eye).Magnitude
			k.image.ImageTransparency = 1 - k.alpha * k01(k.near * 0.35, k.near * 1.6, d)
		end
	end
end

function IntroScene._console_step(self: any, t: number, c: number)
	local down = smooth(CUT.press, CUT.press + 0.09, t)
	for _, p in self.button do
		table.insert(self._bp, p)
		table.insert(self._bc, self.button_at * CF(0, -0.5 * down, 0) * ANG(0, 0, pi / 2))
	end
	local pulse = 0.5 + 0.5 * sin(c * 5.2)
	local call = smooth(CUT.console, CUT.console + 0.5, t)
	self.button_light.Brightness = lerp(0.2, 0.22 + pulse * 0.25, call) + down * 1.6
	self.button[2].Color = RGB(128, 48, 8):Lerp(RGB(214, 92, 18), lerp(0.35, 0.5 + pulse * 0.5, call))
	self.button_ring.Color = RGB(84, 40, 10):Lerp(RGB(232, 112, 26), lerp(0.3, 0.45 + pulse * 0.55, call))
	-- la alarma, y las luces que fallan con cada golpe
	local s = t + self.held
	local hit = jolt(s, HITS, 5)
	local cut = 1 - 0.7 * hit * (0.5 + 0.5 * math.sign(sin(c * 47)))
	local beat = 0.5 + 0.5 * sin(c * 7.4)
	self.alarm.Brightness = 0.2 + 0.45 * beat * beat
	self.alarm_rear.Brightness = 0.3 + 0.55 * beat * beat
	for _, f in self.fills do
		f.Brightness = 0.32 * cut
	end
	for _, b in self.beacons do
		table.insert(self._bp, b.part)
		table.insert(self._bc, b.at * ANG(0, c * 4.4 * b.s, 0) * ANG(-0.5, 0, 0))
	end
	self.screen_light.Brightness = (0.5 + sin(c * 9) * 0.05) * cut
	for _, p in self.pilots do
		p.part.Color = if (c * p.rate + p.phase) % 2 < 1.3 then p.color else RGB(30, 34, 42)
	end
	local a = (c * 1.9) % (2 * pi)
	self.sweep.Rotation = math.deg(a) + 180
	for _, d in self.dots do
		local since = (a - d.a) % (2 * pi)
		d.frame.BackgroundTransparency = math.clamp(since / 5.2, 0, 0.72)
	end
	for i, b in self.bars do
		b.Size = UDim2.fromOffset(20, 40 + 150 * math.abs(math.noise(c * 1.4, i * 3.7)))
	end
end

--- Coloca la escena entera en el segundo `t` de la historia. `c`: segundos desde que empezó, sin pausas.
function IntroScene.apply(self: any, t: number, c: number)
	if not self.ready then
		return
	end
	local shot = if t < CUT.watch
		then "island"
		elseif t < CUT.fleet then "watch"
		elseif t < CUT.shells then "fleet"
		elseif t < CUT.face then "shells"
		elseif t < CUT.console then "face"
		elseif t < CUT.isle then "console"
		elseif t < CUT.silo then "isle"
		elseif t < CUT.jets then "silo"
		elseif t < CUT.rain then "jets"
		elseif t < CUT.climb then "rain"
		else "climb"
	local cam, fov = CFrame.identity, 50
	local bright, bolt_k = 0, 0
	local missile_cf, power, tail = nil :: CFrame?, 0, false
	local hatch = 0

	if shot == "island" then
		self:_mood("island")
		local k = t / CUT.watch
		local eye = V3(lerp(-40, -4, k), lerp(5.5, 16, smooth(0, 1, k)), lerp(-560, -285, k))
		cam = CFrame.lookAt(eye, V3(lerp(10, 20, k), lerp(26, 44, k), -100)) * wobble(c, 0.012, 0.5)
		fov = 42
	elseif shot == "watch" then
		-- a la espalda del jugador, con la flota entera delante
		self:_mood("watch")
		local k = k01(CUT.watch, CUT.fleet, t)
		local e = ease_out(k)
		local eye = CLIFF + V3(lerp(12, 7.6, e), lerp(9.6, 12.2, e), lerp(38, 31, e))
		cam = CFrame.lookAt(eye, CLIFF + V3(lerp(2.6, 1.6, e), lerp(9.8, 9.4, e), -30)) * wobble(c, 0.01, 0.6)
		fov = lerp(31, 27, e)
		bright, bolt_k = flash(t)
	elseif shot == "fleet" then
		self:_mood("fleet")
		local k = k01(CUT.fleet, CUT.shells, t)
		local e = smooth(0, 1, k)
		local eye = V3(lerp(-16, 6, e), lerp(9, 58, k * k), lerp(-395, -780, ease_out(k) * 0.6 + k * 0.4))
		local boom = jolt(t, { SHELLS[1][1], SHELLS[2][1], SHELLS[3][1], SHELLS[4][1] }, 6)
		cam = CFrame.lookAt(eye, eye + V3(lerp(0.05, -0.03, e), lerp(0.13, -0.1, e), -1)) * wobble(c, 0.02 + boom * 0.05, 0.7 + boom * 12)
		fov = 58
		bright, bolt_k = flash(t)
	elseif shot == "shells" then
		-- de perfil: el agua salta por los aires delante del jugador
		self:_mood("shells")
		local k = k01(CUT.shells, CUT.face, t)
		local hit = jolt(t, SPLASHES, 3.4)
		local eye = CLIFF + V3(lerp(-17.5, -15.5, k), lerp(5.6, 6.4, k), lerp(1, 0, k))
		cam = CFrame.lookAt(eye, CLIFF + V3(9, 11, lerp(-12, -9, smooth(0.6, 1, k)))) * wobble(c, 0.014 + hit * 0.07, 0.8 + hit * 13)
		fov = 54
	elseif shot == "face" then
		self:_mood("console")
		local d = t - CUT.face
		local hit = jolt(t, HITS, 5)
		local e = smooth(0, 1.6, d)
		local eye = V3(lerp(3.2, 2.0, e), lerp(7.6, 7.9, e), lerp(-5.4, -4.2, e))
		cam = CFrame.lookAt(ROOM + eye, ROOM + V3(0, 7.3, 6)) * wobble(c, 0.014 + hit * 0.06, 0.6 + hit * 13)
		fov = 48
	elseif shot == "console" then
		self:_mood("console")
		local s = t + self.held
		local k = smooth(CUT.console, CUT.console + 1.2, t)
		local near = k01(CUT.console, CUT.hold + 3.3, s)
		local hit = if t < CUT.press then jolt(s, HITS, 5) else 0
		-- desde el otro lado de la mesa: el botón, la mano y la cara del jugador, los tres a la vez
		local eye = V3(lerp(-7.2, -6.0, k) + near * 0.5, lerp(9.6, 10.8, k), lerp(-3.4, -2.7, k) + near * 0.4)
		cam = CFrame.lookAt(ROOM + eye, ROOM + V3(lerp(0.4, 0.1, k), lerp(6.8, 6.3, k), lerp(3.0, 2.5, k))) * wobble(c, 0.012 + hit * 0.05, 0.5 + hit * 13)
		fov = lerp(54, 52, k) - near * 3
		if t >= CUT.press then
			local d = t - CUT.press
			cam = cam * wobble(c, 0.09 * math.exp(-d * 4), 16)
			fov -= 7 * ease_out(k01(0, 0.12, d))
		end
	elseif shot == "isle" then
		self:_mood("base")
		local k = k01(CUT.isle, CUT.silo, t)
		local a = lerp(-0.62, -0.18, ease_out(k))
		local r = lerp(272, 226, k)
		cam = CFrame.lookAt(V3(sin(a) * r, lerp(64, 104, k), -cos(a) * r), V3(4, 26, -14)) * wobble(c, 0.008, 0.5)
		fov = 50
	elseif shot == "silo" then
		self:_mood("base")
		local d = t - CUT.silo
		hatch = k01(0.05, 0.75, d)
		local up = math.max(d - 0.75, 0)
		local y = GROUND - 24 + 52 * up * up
		missile_cf = CF(SILOS[1].X, y, SILOS[1].Z)
		power = k01(0.6, 0.9, d)
		tail = d > 0.7
		local eye = V3(-40, lerp(27, 21, k01(0, 1, d)), -112)
		cam = CFrame.lookAt(eye, V3(0, lerp(20, 34, smooth(0.6, 1.4, d)) + math.max(y - 10, 0) * 0.7, SILOS[1].Z))
			* wobble(c, 0.012 + power * 0.03, 9)
		fov = 58
	elseif shot == "jets" then
		self:_mood("base")
		self:_jets_step(t, c)
		hatch = 1
		-- de frente y desde abajo: el jugador señala a la flota y los cazas le pasan por encima
		local k = k01(CUT.jets, CUT.rain, t)
		local eye = CLIFF + V3(lerp(-7.5, -5.5, k), 1.6, lerp(-15, -13.4, k))
		cam = CFrame.lookAt(eye, CLIFF + V3(2.4, lerp(11.5, 13.5, k), 0)) * wobble(c, 0.012 + 0.07 * math.exp(-math.abs(t - CUT.jets - 0.95) * 5), 12)
		fov = 66
	elseif shot == "rain" then
		self:_mood("rain")
		hatch = 1
		local k = k01(CUT.rain, CUT.climb, t)
		local eye = V3(lerp(-96, -60, k), lerp(46, 58, k), lerp(-1035, -1000, k))
		cam = CFrame.lookAt(eye, V3(10, lerp(210, 150, smooth(0, 1, k)), 0)) * wobble(c, 0.014, 0.8)
		fov = 60
	else
		self:_mood("climb")
		hatch = 1
		local d = t - CUT.climb
		local y = 900 + 340 * d + 20 * d * d
		local tilt = smooth(2.1, 4.0, d) * 1.1
		missile_cf = CF(SILOS[1].X, y, SILOS[1].Z) * ANG(-tilt, 0, 0)
		power, tail = 1, true
		local k = smooth(0.2, 3.0, d)
		local a = lerp(0.5, 2.5, k)
		local eye = missile_cf.Position + V3(sin(a) * 44, lerp(-46, 40, k), cos(a) * 44)
		local down = smooth(2.5, 3.9, d)
		cam = CFrame.lookAt(eye, missile_cf.Position + V3(0, lerp(8, -60, down), 0)) * wobble(c, 0.03, 8)
		fov = lerp(62, 72, down)
	end

	if shot ~= "jets" and self._shot ~= shot then
		self:_jets_step(-10, c)
	end
	if shot ~= self._shot then
		self._shot = shot
		if shot == "climb" or shot == "silo" then
			self.missile.tail:Clear()
		end
	end
	-- lo que pasa una sola vez (humo, columnas de agua, polvo)
	local s = t + self.held
	for _, e in self._events do
		if self._s ~= nil and self._s < e.at and s >= e.at and s - self._s < 0.6 then
			e.go()
		end
	end
	self._s = s
	self:_hero_step(shot, t, c)
	if shot ~= "console" and shot ~= "face" then
		self:_shells_step(t)
		self:_ships_step(t, c, shot == "fleet" or shot == "watch")
		self:_isle_step(t, c)
		self:_streaks_step(t)
		for i, s in self.silos do
			self:_hatch(s, if i == 1 then hatch elseif t >= CUT.jets then 1 else 0)
		end
	else
		self:_console_step(t, c)
	end
	self.vent.Enabled = shot == "silo" and hatch > 0.2
	self:_missile_step(missile_cf, power, tail)
	self:_clouds_step(shot == "climb", cam.Position)
	self:_sheen_step(shot, cam.Position)
	-- el rayo
	for _, b in self.bolt do
		local f = if b.k == bolt_k then bright else 0
		if b.part then
			b.part.Transparency = if f > 0.25 then 0 else 1
		else
			b.glow.image.ImageTransparency = 1 - f * 0.9
			b.glow.gui.Enabled = f > 0.02
		end
	end
	self.grade.Brightness = bright * 0.12
	Lighting.ExposureCompensation = self._exposure + bright * 1.6

	self:_flush()
	self.camera.CameraType = Enum.CameraType.Scriptable
	self.camera.FieldOfView = fov
	self.camera.CFrame = cam
	self.camera.Focus = cam * CF(0, 0, -60)
	self._t = t
end

--- El aparato va justo: fuera las sombras, los barcos del fondo y la mitad de los misiles.
function IntroScene.lighten(self: any)
	if not self.ready then
		return
	end
	Lighting.GlobalShadows = false
	for i = #self._ships, 1, -1 do
		local r = self._ships[i]
		if not r.near then
			for _, p in r.parts do
				p:Destroy()
			end
			table.remove(self._ships, i)
		end
	end
	for i = #self._streaks, 1, -2 do
		local r = table.remove(self._streaks, i)
		r.beam.Enabled = false
		r.head.gui.Enabled = false
	end
	self.missile.tail.Rate = 26
	self.vent.Rate = 10
end

--- Dónde está el botón en la pantalla (píxeles del viewport) y su radio, para el aviso de pulsar.
function IntroScene.button_on_screen(self: any): (Vector2, number)
	local cam = self.camera
	local p = cam:WorldToViewportPoint(self.button_at.Position)
	local q = cam:WorldToViewportPoint((self.button_at * CF(2.5, 0, 0)).Position)
	return Vector2.new(p.X, p.Y), math.abs(q.X - p.X)
end

--- Quita la escena y devuelve la luz, el agua y la cámara a como estaban.
function IntroScene.destroy(self: any)
	self.ready = false
	self._gone = true
	if self.hero then
		self.hero:destroy()
		self.hero = nil
	end
	if self.root then
		self.root:Destroy()
		self.root = nil
	end
	for _, p in self._tpl do
		p:Destroy()
	end
	table.clear(self._tpl)
	if self._fx then
		for _, i in self._fx do
			i:Destroy()
		end
		self._fx = nil
	end
	if self._fx_was then
		for _, e in self._fx_was do
			e[1].Enabled = e[2]
		end
		self._fx_was = nil
	end
	if self._light_was then
		write_props(Lighting, self._light_was)
		self._light_was = nil
	end
	if self._terrain then
		self._terrain = false
		workspace.Terrain:Clear()
		write_props(workspace.Terrain, self._water_was)
	end
	self.camera.CameraType, self.camera.CFrame, self.camera.FieldOfView = table.unpack(self._cam_was)
end

return IntroScene
