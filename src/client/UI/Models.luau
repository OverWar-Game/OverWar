--!nonstrict
-- Las piezas en 3D de la tienda, hechas con Parts (sin mallas ni imágenes subidas): los artículos del Arsenal
-- (Data/Arsenal, por su `key`) y las cajas (Data/Crates, "crate_<id>").
--   Models.build(nombre) -> Model centrado en el origen, delante = -Z
--       las cajas: model.Lid (Model con el PrimaryPart en la bisagra) y model.Body
--   Models.view(parent, nombre, z) -> { vpf, model, spin(grados), destroy() }  un ViewportFrame que lo enseña entero

local Models = {}

local C = Color3.fromRGB
local MP, MM, MS = Enum.Material.Plastic, Enum.Material.Metal, Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon
local PI = math.pi
local cf, ang = CFrame.new, CFrame.Angles

local DARK = C(38, 44, 50)
local STEEL = C(96, 106, 116)
local LIGHT = C(176, 184, 190)
local OLIVE = C(86, 94, 62)
local OLIVE_D = C(62, 68, 46)
local OLIVE_L = C(112, 120, 80)
local RED = C(176, 52, 40)
local GOLD = C(222, 168, 66)
local GOLD_D = C(168, 118, 40)
local RUBBER = C(28, 30, 33)
local CONCRETE = C(120, 124, 126)
local GLASS = C(96, 140, 160)
local BLUE = C(90, 190, 255)

local function part(p: Instance, shape: Enum.PartType?, size: Vector3, at: CFrame, color: Color3, mat: Enum.Material?): Part
	local b = Instance.new("Part")
	b.Anchored = true
	b.CanCollide = false
	b.TopSurface = Enum.SurfaceType.Smooth
	b.BottomSurface = Enum.SurfaceType.Smooth
	if shape ~= nil then
		b.Shape = shape
	end
	b.Size = size
	b.CFrame = at
	b.Color = color
	b.Material = mat or MS
	b.Parent = p
	return b
end
local function box(p, sx, sy, sz, at, color, mat)
	return part(p, nil, Vector3.new(sx, sy, sz), at, color, mat)
end
--- Un cilindro de diámetro d y largo len, a lo largo de Y / X / Z.
local function cy(p, d, len, at, color, mat)
	return part(p, Enum.PartType.Cylinder, Vector3.new(len, d, d), at * ang(0, 0, PI / 2), color, mat)
end
local function cx(p, d, len, at, color, mat)
	return part(p, Enum.PartType.Cylinder, Vector3.new(len, d, d), at, color, mat)
end
local function cz(p, d, len, at, color, mat)
	return part(p, Enum.PartType.Cylinder, Vector3.new(len, d, d), at * ang(0, PI / 2, 0), color, mat)
end
--- Un elipsoide.
local function egg(p, sx, sy, sz, at, color, mat)
	local b = box(p, sx, sy, sz, at, color, mat)
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = b
	return b
end
local function wedge(p, sx, sy, sz, at, color, mat)
	local w = Instance.new("WedgePart")
	w.Anchored = true
	w.CanCollide = false
	w.Size = Vector3.new(sx, sy, sz)
	w.CFrame = at
	w.Color = color
	w.Material = mat or MS
	w.Parent = p
	return w
end
--- Un triángulo a, b, c con grosor t (dos cuñas).
local function tri(p, a: Vector3, b: Vector3, c: Vector3, t: number, color, mat)
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local h = math.abs(ab:Dot(up))
	wedge(p, t, h, math.abs(ab:Dot(back)), CFrame.fromMatrix((a + b) / 2, right, up, back), color, mat)
	wedge(p, t, h, math.abs(ac:Dot(back)), CFrame.fromMatrix((a + c) / 2, -right, up, -back), color, mat)
end

-- ---------------------------------------------------------------------------------------------

--- Un misil de pie, su base en y = 0; alto total ~ 10 * k.
local function missile(p, at: CFrame, k: number, body: Color3, nose: Color3, band: Color3, open: boolean?)
	local function a(x, y, z)
		return at * cf(x * k, y * k, z * k)
	end
	cy(p, 1.15 * k, 0.7 * k, a(0, 0.35, 0), DARK, MM)
	cy(p, 1.45 * k, 0.35 * k, a(0, 0.12, 0), RUBBER, MM)
	cy(p, 1.9 * k, 5.6 * k, a(0, 3.4, 0), body)
	cy(p, 1.96 * k, 0.32 * k, a(0, 1.1, 0), DARK, MM)
	cy(p, 1.96 * k, 0.5 * k, a(0, 5.5, 0), band)
	cy(p, 1.97 * k, 0.12 * k, a(0, 5.0, 0), DARK, MM)
	cy(p, 1.97 * k, 0.08 * k, a(0, 3.1, 0), DARK, MM)
	for i = 0, 3 do
		local r = at * ang(0, i * PI / 2 + PI / 4, 0)
		wedge(p, 0.16 * k, 1.7 * k, 1.05 * k, r * cf(0, 1.35 * k, -1.4 * k), band)
		box(p, 0.16 * k, 0.5 * k, 1.05 * k, r * cf(0, 0.25 * k, -1.4 * k), band)
		-- (un conducto por el costado)
		if i % 2 == 0 then
			box(p, 0.2 * k, 3.6 * k, 0.14 * k, r * cf(0, 3.4 * k, -0.97 * k), DARK, MM)
		end
	end
	if not open then
		egg(p, 1.9 * k, 6.2 * k, 1.9 * k, a(0, 6.2, 0), nose)
		cy(p, 0.16 * k, 0.8 * k, a(0, 9.45, 0), LIGHT, MM)
	end
end

local B: { [string]: (Instance) -> () } = {}

function B.mega(p)
	missile(p, cf(0, 0, 0), 1, C(74, 84, 66), C(196, 214, 64), C(196, 214, 64))
	-- la base de lanzamiento
	cy(p, 4.6, 0.35, cf(0, -0.35, 0), DARK, MM)
	cy(p, 5.2, 0.25, cf(0, -0.6, 0), CONCRETE)
	for i = 0, 3 do
		local r = ang(0, i * PI / 2, 0)
		box(p, 0.35, 1.5, 0.35, r * cf(0, 0.3, -1.75) * ang(0.35, 0, 0), GOLD_D, MM)
		box(p, 0.9, 0.12, 0.5, r * cf(0, -0.42, -2.1), GOLD)
	end
end

-- en vuelo (la escena de combate del Arsenal): sin la base de lanzamiento, y la de racimo con la cofia cerrada
function B.fly_mega(p)
	missile(p, cf(0, 0, 0), 1, C(74, 84, 66), C(196, 214, 64), C(196, 214, 64))
end

function B.fly_scatter(p)
	missile(p, cf(0, 0, 0), 1, C(104, 112, 118), LIGHT, GOLD)
end

function B.scatter(p)
	missile(p, cf(0, 0, 0), 1, C(104, 112, 118), RED, GOLD, true)
	cy(p, 2.3, 0.3, cf(0, 6.35, 0), DARK, MM)
	-- cinco cabezas
	local function head(at)
		cy(p, 0.72, 0.5, at * cf(0, 0.25, 0), DARK, MM)
		egg(p, 0.72, 2.7, 0.72, at * cf(0, 0.55, 0), RED)
		cy(p, 0.75, 0.12, at * cf(0, 0.62, 0), GOLD, MM)
	end
	head(cf(0, 6.8, 0))
	for i = 0, 3 do
		head(ang(0, i * PI / 2, 0) * cf(0, 6.45, -0.78) * ang(-0.24, 0, 0))
	end
	cy(p, 4.6, 0.35, cf(0, -0.35, 0), DARK, MM)
	cy(p, 5.2, 0.25, cf(0, -0.6, 0), CONCRETE)
end

local function wheel(p, at: CFrame, d: number, w: number)
	cx(p, d, w, at, RUBBER, MP)
	cx(p, d * 0.56, w + 0.08, at, OLIVE_D)
	cx(p, d * 0.2, w + 0.2, at, DARK, MM)
end

function B.reinforce(p)
	-- un camión de tropas: morro hacia -Z
	box(p, 3, 0.45, 11, cf(0, 1.75, 0.2), DARK, MM)
	for _, s in { -1, 1 } do
		wheel(p, cf(s * 1.6, 1.05, -3.7), 2.1, 0.8)
		wheel(p, cf(s * 1.6, 1.05, 2), 2.1, 0.8)
		wheel(p, cf(s * 1.6, 1.05, 4.3), 2.1, 0.8)
		box(p, 0.95, 0.22, 2.7, cf(s * 1.65, 2.3, -3.7), OLIVE_D)
		wedge(p, 0.95, 0.7, 0.6, cf(s * 1.65, 1.95, -5.3) * ang(0, PI, 0) * ang(0, PI, 0), OLIVE_D)
		-- faros
		cz(p, 0.5, 0.15, cf(s * 1.05, 2.75, -5.68), C(255, 236, 190), NEON)
		-- depósito y caja de herramientas
		cz(p, 0.9, 1.5, cf(s * 1.6, 1.55, -1.2), OLIVE_D)
	end
	-- capó, rejilla y parachoques
	box(p, 2.7, 1.35, 2.3, cf(0, 2.75, -4.5), OLIVE)
	box(p, 2.4, 0.12, 2.1, cf(0, 3.46, -4.45), OLIVE_L)
	box(p, 1.4, 0.9, 0.1, cf(0, 2.75, -5.67), RUBBER)
	for i = -2, 2 do
		box(p, 0.1, 0.9, 0.14, cf(i * 0.28, 2.75, -5.69), OLIVE_L)
	end
	box(p, 3.4, 0.4, 0.35, cf(0, 1.75, -5.95), DARK, MM)
	-- cabina
	box(p, 3.2, 1.6, 2.1, cf(0, 2.9, -2.4), OLIVE)
	box(p, 3.0, 1.15, 1.7, cf(0, 4.2, -2.2), OLIVE)
	box(p, 2.6, 0.8, 0.12, cf(0, 4.2, -3.07), GLASS)
	box(p, 0.12, 0.85, 0.2, cf(0, 4.2, -3.1), OLIVE)
	for _, s in { -1, 1 } do
		box(p, 0.12, 0.7, 1.0, cf(s * 1.5, 4.2, -2.2), GLASS)
		box(p, 0.08, 1.2, 1.2, cf(s * 1.62, 2.95, -2.4), OLIVE_L)
	end
	box(p, 3.2, 0.2, 2.1, cf(0, 4.85, -2.25), OLIVE_D)
	-- caja y lona con costillas
	box(p, 3.6, 0.3, 6.6, cf(0, 2.4, 2.45), OLIVE_D)
	for _, s in { -1, 1 } do
		box(p, 0.18, 1.1, 6.6, cf(s * 1.75, 3.05, 2.45), OLIVE)
		for i = 0, 4 do
			box(p, 0.12, 1.1, 0.16, cf(s * 1.88, 3.05, -0.6 + i * 1.52), OLIVE_L)
		end
	end
	box(p, 3.55, 1.5, 6.5, cf(0, 4.2, 2.45), C(108, 106, 78))
	cz(p, 3.55, 6.5, cf(0, 4.75, 2.45), C(108, 106, 78))
	for i = 0, 4 do
		cz(p, 3.68, 0.18, cf(0, 4.75, -0.6 + i * 1.52), C(88, 87, 64))
		box(p, 3.68, 1.5, 0.18, cf(0, 4.1, -0.6 + i * 1.52), C(88, 87, 64))
	end
	-- la estrella de la puerta: un disco dorado
	for _, s in { -1, 1 } do
		cx(p, 0.62, 0.1, cf(s * 1.68, 2.95, -2.4), GOLD)
	end
end

function B.artillery(p)
	-- un obús: la boca hacia -Z y arriba
	local up = cf(0, 2.6, 0) * ang(math.rad(28), 0, 0)
	cz(p, 0.72, 7.2, up * cf(0, 0, -4.2), OLIVE)
	cz(p, 0.95, 2.6, up * cf(0, 0, -1.4), OLIVE_D)
	cz(p, 1.1, 1.0, up * cf(0, 0, -8.0), DARK, MM)
	cz(p, 0.8, 0.25, up * cf(0, 0, -7.35), OLIVE_L)
	cz(p, 0.5, 1.12, up * cf(0, 0, -8.02), RUBBER)
	box(p, 1.35, 1.35, 1.7, up * cf(0, 0, 0.5), DARK, MM)
	box(p, 0.9, 0.5, 4.6, up * cf(0, -0.75, -1.3), OLIVE_D)
	cz(p, 0.5, 4.2, up * cf(0, 0.72, -1.4), OLIVE_D)
	-- afuste
	for _, s in { -1, 1 } do
		box(p, 0.3, 2.2, 1.7, cf(s * 0.95, 2.1, 0.2), OLIVE)
		wheel(p, cf(s * 2.35, 1.3, 0.2), 2.6, 0.75)
		-- escudo
		box(p, 1.7, 2.3, 0.16, cf(s * 1.6, 3.0, -0.9) * ang(0.18, 0, 0), OLIVE)
		box(p, 1.5, 0.14, 0.24, cf(s * 1.6, 3.4, -0.96) * ang(0.18, 0, 0), OLIVE_L)
		-- colas
		local tail = cf(s * 0.7, 1.15, 0.8) * ang(0, s * 0.42, 0) * ang(-0.13, 0, 0)
		box(p, 0.5, 0.6, 6.2, tail * cf(0, 0, 3.1), OLIVE)
		box(p, 0.55, 0.14, 6.0, tail * cf(0, 0.34, 3.1), OLIVE_L)
		box(p, 0.9, 1.3, 0.25, tail * cf(0, -0.25, 6.2), DARK, MM)
	end
	cx(p, 0.6, 4.6, cf(0, 1.3, 0.2), DARK, MM)
	-- proyectiles
	for i = 0, 2 do
		local at = cf(3.6 + i * 0.75, 0, 3.4 - i * 0.3)
		cy(p, 0.6, 1.3, at * cf(0, 0.65, 0), GOLD, MM)
		egg(p, 0.6, 1.7, 0.6, at * cf(0, 1.3, 0), STEEL, MM)
	end
end

function B.airfield(p)
	-- un bombardero: morro hacia -Z
	local G, GD, GL = C(132, 142, 150), C(90, 100, 108), C(166, 176, 184)
	cz(p, 1.7, 9, cf(0, 0, 0), G)
	egg(p, 1.7, 1.7, 5, cf(0, 0, -4.5), G)
	egg(p, 1.7, 1.7, 5.6, cf(0, 0, 4.4), G)
	egg(p, 1.05, 0.9, 2, cf(0, 0.62, -4.6), GLASS)
	cz(p, 1.74, 0.25, cf(0, 0, -3.2), GOLD)
	box(p, 1.1, 0.12, 4, cf(0, -0.84, 0.4), GD)
	for _, s in { -1, 1 } do
		-- ala en flecha
		local a, b = Vector3.new(s * 0.6, 0.35, -2.4), Vector3.new(s * 0.6, 0.35, 1.6)
		local c, d = Vector3.new(s * 9, 0.75, 2.6), Vector3.new(s * 9, 0.75, 3.9)
		tri(p, a, b, d, 0.3, G)
		tri(p, a, d, c, 0.3, G)
		-- (el borde de salida, más claro)
		local e, f = Vector3.new(s * 0.9, 0.5, 1.2), Vector3.new(s * 9, 0.92, 3.6)
		tri(p, e, Vector3.new(s * 0.9, 0.5, 1.7), f, 0.1, GL)
		cz(p, 0.34, 2.2, cf(s * 9, 0.75, 3.2), RED)
		-- motores de dos en dos
		for _, e2 in { { 3.2, 0.6 }, { 5.9, 1.7 } } do
			local at = cf(s * e2[1], -0.3, e2[2] - 1.4)
			box(p, 0.16, 0.8, 1.6, at * cf(0, 0.45, 0.4), GD)
			for _, o in { -0.34, 0.34 } do
				cz(p, 0.66, 2, at * cf(o, -0.1, -0.2), GL)
				cz(p, 0.5, 2.06, at * cf(o, -0.1, -0.2), RUBBER)
			end
		end
		-- estabilizador
		local h1, h2 = Vector3.new(s * 0.3, 0.3, 5.2), Vector3.new(s * 0.3, 0.3, 7)
		local h3, h4 = Vector3.new(s * 3.2, 0.45, 7), Vector3.new(s * 3.2, 0.45, 7.7)
		tri(p, h1, h2, h4, 0.18, G)
		tri(p, h1, h4, h3, 0.18, G)
	end
	-- deriva
	local v1, v2 = Vector3.new(0, 0.5, 4.6), Vector3.new(0, 0.5, 6.9)
	local v3, v4 = Vector3.new(0, 3.5, 6.7), Vector3.new(0, 3.5, 7.8)
	tri(p, v1, v2, v4, 0.22, GD)
	tri(p, v1, v4, v3, 0.22, GD)
	box(p, 0.3, 0.5, 1.2, cf(0, 3.2, 7.1), GOLD)
end

function B.fly_bomber(p)
	B.airfield(p)
end

function B.drop_truck(p)
	B.reinforce(p)
end

function B.railgun(p)
	-- torre
	cy(p, 6.4, 0.6, cf(0, 0.3, 0), CONCRETE)
	cy(p, 5.2, 0.9, cf(0, 0.95, 0), DARK, MM)
	cy(p, 5.3, 0.14, cf(0, 1.05, 0), BLUE, NEON)
	box(p, 3.4, 2.0, 4.4, cf(0, 2.3, 0.6), STEEL)
	wedge(p, 3.4, 2.0, 1.4, cf(0, 2.3, -2.3) * ang(0, 0, 0), STEEL)
	box(p, 3.6, 0.3, 3.4, cf(0, 3.35, 1.0), DARK, MM)
	for _, s in { -1, 1 } do
		box(p, 0.7, 2.4, 2.6, cf(s * 1.95, 2.6, 0.5), DARK, MM)
		box(p, 0.1, 0.3, 2.0, cf(s * 2.33, 2.9, 0.5), BLUE, NEON)
	end
	-- los dos raíles y las bobinas
	local up = cf(0, 3.9, 0.6) * ang(math.rad(13), 0, 0)
	for _, s in { -1, 1 } do
		box(p, 0.42, 0.95, 12.6, up * cf(s * 0.62, 0, -4.6), LIGHT, MM)
		box(p, 0.5, 0.25, 12.2, up * cf(s * 0.62, 0.5, -4.5), DARK, MM)
	end
	box(p, 0.5, 0.3, 12.4, up * cf(0, -0.05, -4.5), BLUE, NEON)
	for i = 0, 4 do
		local at = up * cf(0, 0, -1.0 - i * 2.0)
		box(p, 2.1, 1.75, 0.55, at, C(58, 66, 74), MM)
		box(p, 2.18, 0.2, 0.3, at * cf(0, 0.45, 0), GOLD)
	end
	box(p, 2.4, 1.9, 2.6, up * cf(0, 0, 2.2), DARK, MM)
	box(p, 1.4, 0.2, 1.8, up * cf(0, 1.02, 2.2), BLUE, NEON)
end

--- Una estrella de cinco puntas en el plano XY, de radio r.
local function star(p, at: CFrame, r: number, t: number, color: Color3, edge: Color3)
	local function pt(i: number, q: number, z: number): Vector3
		local a = PI / 2 + i * PI / 5
		return at * Vector3.new(math.cos(a) * q, math.sin(a) * q, z)
	end
	for _, side in { -1, 1 } do
		local tip = at * Vector3.new(0, 0, side * t)
		for i = 0, 9 do
			local q1, q2 = if i % 2 == 0 then r else r * 0.45, if i % 2 == 0 then r * 0.45 else r
			-- (caras alternas más claras y más oscuras: el facetado de una medalla)
			tri(p, pt(i, q1, 0), pt(i + 1, q2, 0), tip, 0.12, if (i % 2 == 0) == (side < 0) then color else edge, MS)
		end
	end
end

function B.stars2x(p)
	star(p, cf(1.5, 1.1, 1.3), 3.1, 0.9, C(196, 142, 50), C(146, 100, 32))
	star(p, cf(-1.1, -0.6, -0.6), 4.1, 1.2, C(250, 200, 88), C(206, 148, 50))
end

function B.reload2x(p)
	-- dos silos abiertos, uno con el misil fuera y el otro ya subiendo
	box(p, 11, 3.2, 6, cf(0, -1.6, 0), CONCRETE)
	box(p, 11.2, 0.4, 6.2, cf(0, -0.9, 0), DARK, MM)
	box(p, 11.2, 0.4, 6.2, cf(0, -3.1, 0), DARK, MM)
	for i, s in { -1, 1 } do
		local x = s * 2.7
		cy(p, 4.4, 0.5, cf(x, 0.2, 0), STEEL, MM)
		cy(p, 3.3, 0.56, cf(x, 0.2, 0), RUBBER)
		for k = 0, 7 do
			local r = cf(x, 0.48, 0) * ang(0, k * PI / 4, 0)
			box(p, 0.7, 0.08, 0.34, r * cf(0, 0, -1.93), if k % 2 == 0 then GOLD else DARK)
		end
		for _, d in { -1, 1 } do
			box(p, 3.8, 0.4, 1.9, cf(x, 1.0, d * 2.75) * ang(d * 1.15, 0, 0), DARK, MM)
			box(p, 3.0, 0.1, 1.1, cf(x, 1.0, d * 2.75) * ang(d * 1.15, 0, 0) * cf(0, 0.22, 0), GOLD_D)
		end
		missile(p, cf(x, if i == 1 then 0.9 else -2.2, 0), 0.82, C(206, 210, 208), RED, RED)
	end
end

-- ---------------------------------------------------------------------------------------------
-- Las cajas: 7 x 4 x 4.6, la tapa con su bisagra atrás
-- ---------------------------------------------------------------------------------------------

local CRATES = {
	campaign = { wall = C(98, 100, 66), panel = C(80, 82, 54), frame = C(58, 62, 44), trim = C(150, 146, 98), latch = STEEL, glow = C(214, 200, 140) },
	elite = { wall = C(62, 78, 96), panel = C(46, 60, 76), frame = C(150, 164, 176), trim = C(86, 160, 224), latch = C(190, 200, 208), glow = C(110, 190, 255) },
	command = { wall = C(34, 34, 38), panel = C(24, 24, 28), frame = C(214, 160, 62), trim = C(250, 204, 104), latch = C(250, 204, 104), glow = C(255, 206, 110) },
	overwar = { wall = C(112, 18, 34), panel = C(70, 10, 24), frame = C(226, 176, 78), trim = C(255, 226, 150), latch = C(255, 214, 120), glow = C(255, 96, 132) },
}

local function crate(p: Instance, id: string)
	local c = CRATES[id]
	local W, H, D = 7, 2.7, 4.6
	local body = Instance.new("Model")
	body.Name = "Body"
	body.Parent = p
	local lid = Instance.new("Model")
	lid.Name = "Lid"
	lid.Parent = p
	local metal = if id == "campaign" then MS else MM
	-- cuerpo (hueco, para verlo por dentro al abrir)
	box(body, W, 0.3, D, cf(0, 0.15, 0), c.panel)
	-- (la luz de dentro, más viva en el centro)
	for i, k in { 1, 0.86, 0.72, 0.56, 0.38 } do
		box(body, (W - 0.5) * k, 0.1, (D - 0.5) * k, cf(0, 0.33 + i * 0.02, 0), c.panel:Lerp(c.glow, i / 5), NEON)
	end
	for _, s in { -1, 1 } do
		box(body, W, H, 0.3, cf(0, H / 2, s * (D / 2 - 0.15)), c.wall)
		box(body, 0.3, H, D - 0.6, cf(s * (W / 2 - 0.15), H / 2, 0), c.wall)
		-- paneles hundidos, largueros y asas
		for _, x in { -1, 1 } do
			box(body, 2.35, 1.5, 0.1, cf(x * 1.75, H / 2, s * D / 2), c.panel)
			box(body, 0.42, H + 0.06, 0.42, cf(x * (W / 2 - 0.1), H / 2, s * (D / 2 - 0.1)), c.frame, metal)
		end
		box(body, 0.42, H, 0.16, cf(0, H / 2, s * D / 2), c.frame, metal)
		box(body, W + 0.1, 0.34, 0.2, cf(0, 0.17, s * D / 2), c.frame, metal)
		box(body, W + 0.1, 0.26, 0.2, cf(0, H - 0.13, s * D / 2), c.frame, metal)
		box(body, 0.2, 0.34, D, cf(s * W / 2, 0.17, 0), c.frame, metal)
		box(body, 0.2, 0.26, D, cf(s * W / 2, H - 0.13, 0), c.frame, metal)
		box(body, 0.3, 0.22, 1.7, cf(s * (W / 2 + 0.22), 1.6, 0), c.latch, MM)
		for _, z in { -0.75, 0.75 } do
			box(body, 0.4, 0.22, 0.2, cf(s * (W / 2 + 0.1), 1.6, z), c.latch, MM)
		end
	end
	-- patines
	for _, x in { -2.3, 2.3 } do
		box(body, 0.7, 0.35, D + 0.2, cf(x, -0.17, 0), c.frame, metal)
	end
	-- tapa: bisagra en (0, H, D/2)
	local hinge = box(lid, 0.2, 0.2, 0.2, cf(0, H, D / 2), c.panel)
	hinge.Transparency = 1
	lid.PrimaryPart = hinge
	box(lid, W + 0.16, 0.75, D + 0.16, cf(0, H + 0.38, 0), c.wall)
	box(lid, W - 0.7, 0.3, D - 0.7, cf(0, H + 0.86, 0), c.panel)
	for _, s in { -1, 1 } do
		box(lid, W + 0.3, 0.24, 0.24, cf(0, H + 0.14, s * (D / 2 + 0.06)), c.frame, metal)
		box(lid, 0.24, 0.24, D + 0.3, cf(s * (W / 2 + 0.06), H + 0.14, 0), c.frame, metal)
		box(lid, 0.42, 1.0, D + 0.34, cf(s * 2.3, H + 0.56, 0), c.frame, metal)
		for _, z in { -1, 1 } do
			box(lid, 0.5, 0.84, 0.5, cf(s * (W / 2 - 0.08), H + 0.4, z * (D / 2 - 0.08)), c.frame, metal)
		end
		-- cierres delanteros
		box(lid, 0.6, 0.9, 0.26, cf(s * 2.3, H + 0.02, -(D / 2 + 0.16)), c.latch, MM)
		box(body, 0.44, 0.5, 0.2, cf(s * 2.3, H - 0.55, -(D / 2 + 0.12)), c.latch, MM)
	end
	-- la insignia: una placa con su estrella (delante y en la tapa)
	cz(body, 1.5, 0.2, cf(0, H / 2, -(D / 2 + 0.06)), c.frame, metal)
	cz(body, 1.24, 0.26, cf(0, H / 2, -(D / 2 + 0.06)), c.panel)
	star(body, cf(0, H / 2, -(D / 2 + 0.2)), 0.56, 0.12, c.trim, c.trim:Lerp(Color3.new(), 0.25))
	star(lid, cf(0, H + 1.06, 0) * ang(PI / 2, 0, 0), 1.15, 0.2, c.trim, c.trim:Lerp(Color3.new(), 0.25))
	if id ~= "campaign" then
		-- una línea de luz en la junta, por los cuatro lados
		for _, s in { -1, 1 } do
			box(body, W + 0.12, 0.09, 0.16, cf(0, H - 0.02, s * (D / 2 - 0.02)), c.trim, NEON)
			box(body, 0.16, 0.09, D + 0.12, cf(s * (W / 2 - 0.02), H - 0.02, 0), c.trim, NEON)
		end
	end
	if id == "overwar" then
		-- la exclusiva: rombos de luz en los paneles y remates dorados en las esquinas de la tapa
		for _, x in { -1, 1 } do
			for _, s in { -1, 1 } do
				box(body, 0.62, 0.62, 0.12, cf(x * 1.75, H / 2, s * (D / 2 + 0.04)) * ang(0, 0, PI / 4), c.glow, NEON)
				box(body, 0.86, 0.86, 0.1, cf(x * 1.75, H / 2, s * (D / 2 + 0.02)) * ang(0, 0, PI / 4), c.frame, metal)
				local at = cf(x * (W / 2 - 0.08), H + 0.95, s * (D / 2 - 0.08))
				cy(lid, 0.44, 0.3, at, c.frame, metal)
				egg(lid, 0.5, 0.62, 0.5, at * cf(0, 0.34, 0), c.trim, MM)
			end
		end
	end
end
for id in CRATES do
	B["crate_" .. id] = function(p)
		crate(p, id)
	end
end
Models.CRATES = CRATES

function Models.build(name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	local f = B[name]
	if f ~= nil then
		f(m)
	end
	return m
end

--- Cómo se mira cada pieza: { giro inicial, altura de la cámara } (grados)
local LOOK = {
	fly_mega = { 25, 0 },
	fly_scatter = { 25, 0 },
	fly_bomber = { 72, 34 }, -- (morro a la derecha)
	drop_truck = { 118, 12 },
	mega = { 25, 8 },
	scatter = { 25, 8 },
	reinforce = { 145, 16 },
	artillery = { 118, 15 },
	airfield = { 145, 28 },
	railgun = { 118, 16 },
	stars2x = { 180, 4 },
	reload2x = { 160, 20 },
	crate_campaign = { 155, 22 },
	crate_elite = { 155, 22 },
	crate_command = { 155, 22 },
	crate_overwar = { 155, 22 },
}
Models.LOOK = LOOK

--- Un ViewportFrame que lo enseña entero y centrado: `fit(ancho / alto, vueltas?)` lo encuadra (con `vueltas`,
--- para que quepa gire lo que gire) y `spin(grados)` lo gira desde su postura. `zoom` > 1: más cerca.
function Models.view(parent: Instance, name: string, z: number?, zoom: number?): any
	local look = LOOK[name] or { 145, 15 }
	local vpf = Instance.new("ViewportFrame")
	vpf.Name = "Vista"
	vpf.BackgroundTransparency = 1
	vpf.Size = UDim2.fromScale(1, 1)
	vpf.ZIndex = z or 1
	vpf.Ambient = C(128, 134, 144)
	vpf.LightColor = C(255, 244, 226)
	local world = Instance.new("WorldModel")
	world.Parent = vpf
	local model = Models.build(name)
	model.Parent = world
	local cam = Instance.new("Camera")
	cam.FieldOfView = 24
	cam.Parent = vpf
	vpf.CurrentCamera = cam
	local corners = {}
	for _, b in model:GetDescendants() do
		if b:IsA("BasePart") and b.Transparency < 1 then
			local h = b.Size / 2
			for sx = -1, 1, 2 do
				for sy = -1, 1, 2 do
					for sz = -1, 1, 2 do
						table.insert(corners, b.CFrame * Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
					end
				end
			end
		end
	end
	local v = { vpf = vpf, model = model, camera = cam, pivot = (model:GetBoundingBox()).Position, dist = 20, angle = 0 }
	local function dir(deg: number): CFrame
		return CFrame.Angles(0, math.rad(look[1] + deg), 0) * CFrame.Angles(math.rad(-look[2]), 0, 0)
	end
	local tan = math.tan(math.rad(cam.FieldOfView / 2))
	function v.fit(aspect: number, turns: boolean?)
		local tx, ty = tan * math.max(aspect, 0.2), tan
		local pivot = (model:GetBoundingBox()).Position
		local d = 0
		if turns then
			for deg = 0, 315, 45 do
				local r = dir(deg)
				for _, p in corners do
					local q = r:VectorToObjectSpace(p - pivot)
					d = math.max(d, math.abs(q.X) / tx + q.Z, math.abs(q.Y) / ty + q.Z)
				end
			end
		else
			-- (se centra lo que se ve, no la caja que lo envuelve)
			local r = dir(0)
			for _ = 1, 4 do
				local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
				d = 0
				for _, p in corners do
					local q = r:VectorToObjectSpace(p - pivot)
					d = math.max(d, math.abs(q.X) / tx + q.Z, math.abs(q.Y) / ty + q.Z)
				end
				for _, p in corners do
					local q = r:VectorToObjectSpace(p - pivot)
					local k = d / (d - q.Z)
					x0, x1 = math.min(x0, q.X * k), math.max(x1, q.X * k)
					y0, y1 = math.min(y0, q.Y * k), math.max(y1, q.Y * k)
				end
				pivot += r:VectorToWorldSpace(Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, 0))
			end
		end
		v.pivot = pivot
		v.dist = d * 1.04 / (zoom or 1)
		v.spin(v.angle)
	end
	function v.spin(deg: number)
		v.angle = deg
		local r = dir(deg)
		cam.CFrame = CFrame.new(v.pivot) * r * CFrame.new(0, 0, v.dist)
		-- (la luz va con la cámara: la cara que se ve está siempre iluminada)
		vpf.LightDirection = r:VectorToWorldSpace(Vector3.new(-0.55, -0.75, -0.6))
	end
	function v.destroy()
		vpf:Destroy()
	end
	v.fit(1)
	vpf.Parent = parent
	return v
end

return Models
