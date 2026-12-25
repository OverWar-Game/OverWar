--!nonstrict
-- El jugador, dentro de la intro: su propio avatar, que UI/IntroScene coloca en cada toma.
--
-- No lo mueve ninguna animación: como el resto de la escena, su postura es función del tiempo. Aquí se
-- quitan las articulaciones y cada pieza se coloca a mano a partir de los puntos de unión del R15 (los
-- RigAttachment, iguales con cualquier tipo de articulación), con los brazos resueltos hacia un punto.
--
--   IntroHero.new(userId)               lo trae (cede); nil si no llega
--   hero:put(bp, bc, suelo, postura, manos)   apunta piezas y sitios para BulkMoveTo
--   IntroHero.stand / run / ...         posturas { articulación = giro }

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")

local IntroHero = {}
IntroHero.__index = IntroHero

--- Alto del avatar en la escena (la consola y el botón están hechos para este tamaño).
IntroHero.HEIGHT = 11.6

local V3 = Vector3.new
local CF = CFrame.new
local ANG = CFrame.Angles
local sin, cos = math.sin, math.cos

--- { articulación, de qué pieza sale, qué pieza mueve }
local JOINTS = {
	{ "Root", "HumanoidRootPart", "LowerTorso" },
	{ "Waist", "LowerTorso", "UpperTorso" },
	{ "Neck", "UpperTorso", "Head" },
	{ "LeftShoulder", "UpperTorso", "LeftUpperArm" },
	{ "LeftElbow", "LeftUpperArm", "LeftLowerArm" },
	{ "LeftWrist", "LeftLowerArm", "LeftHand" },
	{ "RightShoulder", "UpperTorso", "RightUpperArm" },
	{ "RightElbow", "RightUpperArm", "RightLowerArm" },
	{ "RightWrist", "RightLowerArm", "RightHand" },
	{ "LeftHip", "LowerTorso", "LeftUpperLeg" },
	{ "LeftKnee", "LeftUpperLeg", "LeftLowerLeg" },
	{ "LeftAnkle", "LeftLowerLeg", "LeftFoot" },
	{ "RightHip", "LowerTorso", "RightUpperLeg" },
	{ "RightKnee", "RightUpperLeg", "RightLowerLeg" },
	{ "RightAnkle", "RightLowerLeg", "RightFoot" },
}

local function fetch(user: number?): any
	local list = {}
	if user ~= nil and user > 0 then
		pcall(function()
			table.insert(list, Players:GetHumanoidDescriptionFromUserIdAsync(user))
		end)
	end
	table.insert(list, Instance.new("HumanoidDescription"))
	for _, d in list do
		local ok, m = pcall(function()
			return Players:CreateHumanoidModelFromDescriptionAsync(d, Enum.HumanoidRigType.R15)
		end)
		if ok and m ~= nil then
			return m
		end
	end
	return nil
end

function IntroHero.new(user: number?, shadow: boolean?): any
	local m = fetch(user)
	if m == nil then
		return nil
	end
	local self = setmetatable({ model = m, joints = {}, limbs = {}, extras = {}, cf = {} }, IntroHero)
	m.Name = "Comandante"
	local function limb(n: string): any
		local p = m:FindFirstChild(n)
		return if p ~= nil and p:IsA("BasePart") then p else nil
	end
	-- a su tamaño: lo que mide de pie, sin contar el pelo ni los sombreros
	local function measure(): boolean
		table.clear(self.joints)
		for _, j in JOINTS do
			local a, b = limb(j[2]), limb(j[3])
			local ra = if a then a:FindFirstChild(j[1] .. "RigAttachment") else nil
			local rb = if b then b:FindFirstChild(j[1] .. "RigAttachment") else nil
			if ra == nil or rb == nil then
				return false
			end
			table.insert(self.joints, { name = j[1], from = j[2], to = j[3], a = ra.CFrame, b = rb.CFrame:Inverse(), pa = ra.Position, pb = rb.Position })
			self.limbs[j[2]], self.limbs[j[3]] = a, b
		end
		return true
	end
	if not measure() then
		m:Destroy()
		return nil
	end
	self:_fk(CFrame.identity, {})
	local top = self.cf.Head.Position.Y + self.limbs.Head.Size.Y / 2
	local low = self.cf.LeftFoot.Position.Y - self.limbs.LeftFoot.Size.Y / 2
	m:ScaleTo(m:GetScale() * IntroHero.HEIGHT / math.max(top - low, 1))
	measure()
	self:_fk(CFrame.identity, {})
	self.hip = -(self.cf.LeftFoot.Position.Y - self.limbs.LeftFoot.Size.Y / 2)

	-- lo que lleva puesto: cada accesorio, respecto a la pieza a la que va soldado
	local is_limb = {}
	for n, p in self.limbs do
		is_limb[p] = n
	end
	local held = {}
	for _, w in m:GetDescendants() do
		if w:IsA("JointInstance") and w.Part0 ~= nil and w.Part1 ~= nil then
			if is_limb[w.Part1] and not is_limb[w.Part0] then
				held[w.Part0] = { is_limb[w.Part1], w.C1 * w.C0:Inverse() }
			elseif is_limb[w.Part0] and not is_limb[w.Part1] then
				held[w.Part1] = { is_limb[w.Part0], w.C0 * w.C1:Inverse() }
			end
		end
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = shadow == true
			if not is_limb[d] then
				local h = held[d]
				if h ~= nil then
					table.insert(self.extras, { part = d, to = h[1], off = h[2] })
				else
					d.Transparency = 1
				end
			end
		end
	end
	-- (las uniones se quedan: con todo anclado no mueven nada, pero la ropa de capas las necesita para
	-- seguir al cuerpo; sin ellas desaparecen las piernas)
	for _, d in m:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") then
			d:Destroy()
		end
	end
	local hum = m:FindFirstChildOfClass("Humanoid")
	if hum ~= nil then
		pcall(function()
			hum.RequiresNeck = false
			hum.BreakJointsOnDeath = false
			hum.EvaluateStateMachine = false
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end)
	end
	-- cara de pocos amigos, si la suya tiene gestos
	local face = m:FindFirstChildWhichIsA("FaceControls", true)
	if face ~= nil then
		pcall(function()
			face.LeftBrowLowerer = 0.8
			face.RightBrowLowerer = 0.8
			face.LeftEyeClosed = 0.12
			face.RightEyeClosed = 0.12
			face.JawDrop = 0
		end)
	end
	pcall(ContentProvider.PreloadAsync, ContentProvider, { m })
	return self
end

--- Coloca las piezas de dentro afuera: tronco, cabeza y miembros.
function IntroHero._fk(self: any, root: CFrame, pose: any)
	local cf = self.cf
	cf.HumanoidRootPart = root
	for _, j in self.joints do
		local r = pose[j.name]
		cf[j.to] = if r then cf[j.from] * j.a * r * j.b else cf[j.from] * j.a * j.b
	end
end

--- El giro que lleva la dirección `u` (con la bisagra `h`) a la dirección `wu` (con la bisagra `wh`).
local function turn(u: Vector3, h: Vector3, wu: Vector3, wh: Vector3): CFrame
	local a = u.Unit
	local c = a:Cross(h).Unit
	local b = c:Cross(a)
	local wa = wu.Unit
	local wc = wa:Cross(wh).Unit
	local wb = wc:Cross(wa)
	return CFrame.fromMatrix(Vector3.zero, wa, wb, wc) * CFrame.fromMatrix(Vector3.zero, a, b, c):Inverse()
end

--- Lleva la mano (`side`: "Right" o "Left") al sitio `hand`; el codo, hacia `pole`.
function IntroHero._arm(self: any, side: string, hand: CFrame, pole: Vector3)
	local cf = self.cf
	local sh, el, wr
	for _, j in self.joints do
		if j.name == side .. "Shoulder" then
			sh = j
		elseif j.name == side .. "Elbow" then
			el = j
		elseif j.name == side .. "Wrist" then
			wr = j
		end
	end
	local S = cf.UpperTorso * sh.pa
	local ua, la = el.pa - sh.pb, wr.pa - el.pb
	local l1, l2 = ua.Magnitude, la.Magnitude
	local d = (hand * wr.pb) - S
	local dist = math.clamp(d.Magnitude, math.abs(l1 - l2) + 0.05, (l1 + l2) * 0.998)
	local dir = d.Unit
	local n = pole - dir * pole:Dot(dir)
	n = if n.Magnitude > 1e-3 then n.Unit else V3(0, 1, 0)
	local ca = math.clamp((l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist), -1, 1)
	local E = S + dir * (l1 * ca) + n * (l1 * math.sqrt(1 - ca * ca))
	local W = S + dir * dist
	local hinge = (E - S):Cross(W - E)
	hinge = if hinge.Magnitude > 1e-3 then hinge.Unit else V3(1, 0, 0)
	local r1 = turn(ua, V3(1, 0, 0), E - S, hinge)
	cf[side .. "UpperArm"] = CF(S) * r1 * CF(-sh.pb)
	local r2 = turn(la, V3(1, 0, 0), W - E, hinge)
	cf[side .. "LowerArm"] = CF(E) * r2 * CF(-el.pb)
	cf[side .. "Hand"] = CF(W) * hand.Rotation * CF(-wr.pb)
end

--- `ground`: dónde pisa y hacia dónde mira (-Z). `hands`: { Right = { sitio, codo }, Left = ... }.
function IntroHero.put(self: any, bp: any, bc: any, ground: CFrame, pose: any, hands: any?)
	local cf = self.cf
	self:_fk(ground * CF(0, self.hip, 0) * (pose.body or CFrame.identity), pose)
	-- los pies, en el suelo
	local low = math.huge
	for _, n in { "LeftFoot", "RightFoot" } do
		low = math.min(low, cf[n].Position.Y - self.limbs[n].Size.Y / 2)
	end
	local lift = V3(0, ground.Position.Y - low + (pose.air or 0), 0)
	for n, c in cf do
		cf[n] = c + lift
	end
	if hands ~= nil then
		for side, h in hands do
			self:_arm(side, h[1], h[2])
		end
	end
	for n, p in self.limbs do
		table.insert(bp, p)
		table.insert(bc, cf[n])
	end
	for _, e in self.extras do
		table.insert(bp, e.part)
		table.insert(bc, cf[e.to] * e.off)
	end
	self.shown = true
end

--- Fuera de la vista.
function IntroHero.hide(self: any, bp: any, bc: any)
	if self.shown == false then
		return
	end
	self.shown = false
	local far = CF(0, -4000, 0)
	for _, p in self.limbs do
		table.insert(bp, p)
		table.insert(bc, far)
	end
	for _, e in self.extras do
		table.insert(bp, e.part)
		table.insert(bc, far)
	end
end

function IntroHero.destroy(self: any)
	if self.model ~= nil then
		self.model:Destroy()
		self.model = nil
	end
end

-- ---------------------------------------------------------------------------------------------
-- Posturas. Giro positivo en X: brazos y muslos hacia delante, cabeza hacia arriba.
-- ---------------------------------------------------------------------------------------------

--- De pie, firme. `look`: { cabeza arriba, cabeza al lado }.
function IntroHero.stand(c: number, up: number?, side: number?): any
	local b = sin(c * 1.9)
	return {
		Waist = ANG(0.02 + b * 0.014, 0, 0),
		Neck = ANG((up or 0) - b * 0.01, side or 0, 0),
		RightShoulder = ANG(-0.06, 0, 0.13 + b * 0.012),
		RightElbow = ANG(0.22, 0, 0),
		LeftShoulder = ANG(-0.06, 0, -0.13 - b * 0.012),
		LeftElbow = ANG(0.22, 0, 0),
		RightHip = ANG(0, -0.12, 0.13),
		RightAnkle = ANG(0, 0, -0.13),
		LeftHip = ANG(0, 0.12, -0.13),
		LeftAnkle = ANG(0, 0, 0.13),
	}
end

--- Corriendo; `p` es la fase de la zancada.
function IntroHero.run(p: number): any
	local s, k = sin(p), cos(p)
	return {
		body = ANG(-0.2, 0, 0),
		air = math.abs(k) * 0.35,
		Waist = ANG(-0.08, s * 0.18, 0),
		Neck = ANG(0.18, -s * 0.12, 0),
		RightShoulder = ANG(-s * 1.0, 0, 0.12),
		LeftShoulder = ANG(s * 1.0, 0, -0.12),
		RightElbow = ANG(1.45, 0, 0),
		LeftElbow = ANG(1.45, 0, 0),
		RightHip = ANG(0.25 + s * 0.85, 0, 0),
		LeftHip = ANG(0.25 - s * 0.85, 0, 0),
		RightKnee = ANG(-0.55 - math.max(k, 0) * 1.0, 0, 0),
		LeftKnee = ANG(-0.55 - math.max(-k, 0) * 1.0, 0, 0),
	}
end

--- Cubriéndose la cara con el brazo izquierdo, agachado contra la sacudida.
function IntroHero.brace(c: number): any
	local w = sin(c * 23) * 0.02
	return {
		body = ANG(0.05, 0, 0),
		Waist = ANG(-0.16 + w, 0.1, 0),
		Neck = ANG(-0.12, 0.25, 0),
		LeftShoulder = ANG(1.3 + w, 0, 0.3),
		LeftElbow = ANG(1.3, 0, 0),
		RightShoulder = ANG(-0.5, 0, 0.45),
		RightElbow = ANG(0.75, 0, 0),
		RightHip = ANG(-0.3, 0, 0.12),
		RightKnee = ANG(-0.35, 0, 0),
		RightAnkle = ANG(0.3, 0, 0),
		LeftHip = ANG(0.5, 0, -0.12),
		LeftKnee = ANG(-0.75, 0, 0),
		LeftAnkle = ANG(0.25, 0, 0),
	}
end

--- El brazo derecho extendido hacia el enemigo: ¡fuego! (`k`: 0 con el brazo abajo, 1 señalando).
function IntroHero.point(c: number, k: number): any
	local p = IntroHero.stand(c, 0.08)
	p.Waist = ANG(0.02, 0.28 * k, 0)
	p.Neck = ANG(0.08, -0.2 * k, 0)
	p.RightShoulder = ANG(0, -1.0 * k, 0) * ANG(-0.1 + 1.8 * k, 0, 0.2 * (1 - k))
	p.RightElbow = ANG(0.4 - 0.36 * k, 0, 0)
	return p
end

--- Echado sobre la consola; `k`: cuánto.
function IntroHero.lean(c: number, k: number): any
	local p = IntroHero.stand(c)
	p.body = ANG(-0.04 * k, 0, 0)
	p.Waist = ANG(-0.2 * k, 0.34 * k, 0)
	p.Neck = ANG(-0.1 * k, -0.2 * k, 0)
	p.RightHip = ANG(0.1 * k, -0.1, 0.12)
	p.LeftHip = ANG(0.32 * k, 0.1, -0.12)
	p.LeftKnee = ANG(-0.3 * k, 0, 0)
	return p
end

--- De la postura `a` a la `b`.
function IntroHero.blend(a: any, b: any, k: number): any
	if k <= 0 then
		return a
	elseif k >= 1 then
		return b
	end
	local out: any = { air = (a.air or 0) + ((b.air or 0) - (a.air or 0)) * k }
	for n, r in a do
		if n ~= "air" then
			out[n] = r:Lerp(b[n] or CFrame.identity, k)
		end
	end
	for n, r in b do
		if n ~= "air" and a[n] == nil then
			out[n] = CFrame.identity:Lerp(r, k)
		end
	end
	return out
end

return IntroHero
