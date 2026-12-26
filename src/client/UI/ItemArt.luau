--!native
--!optimize 2
-- Los dibujos de la tienda (Data/Catalog):
--   ItemArt.new(parent, z, big?) -> { frame, set(cosa), place(x, y, w, h) }   una cosa cualquiera en un hueco (px);
--       `big`: un hueco grande (la bandera, de su hoja nítida)
--   ItemArt.scene(parent, z) -> { frame, set(fondo | nil, bandera | nil, nombre), place(x, y, w, h, u) }
--       un trozo de mapa con el país del jugador en medio, pintado como en la partida (Map/MapSurface)
--   ItemArt.front(img, columna)   el suelo de UI/ArsenalDemo: a la izquierda de `columna`, el país del jugador
-- Los fondos salen de sus hojas (Assets/LandsBig); el mapa y el frente se pintan en el juego la primera vez que hacen
-- falta, a varios píxeles por casilla: en grande no se ven cuadros.
local RS = game:GetService("ReplicatedStorage"):WaitForChild("Airfront") :: any
local AssetService = game:GetService("AssetService")
local Cards = require(RS.Data.Cards) :: any
local LandsBig = require(RS.Assets.LandsBig) :: any
local FlagArt = require("./FlagArt") :: any
local Tr = (require("./Locale") :: any).t

local ItemArt = {}

local F_HEAD = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
local WHITE = Color3.new(1, 1, 1)

--- El color del país del jugador en los dibujos (en la partida es el que le toque).
local ME = { 0.29, 0.52, 0.80 }
local OTHERS = {
	{ 0.80, 0.42, 0.34 },
	{ 0.45, 0.66, 0.42 },
	{ 0.80, 0.66, 0.36 },
	{ 0.58, 0.44, 0.72 },
	{ 0.36, 0.64, 0.66 },
	{ 0.76, 0.52, 0.62 },
}
-- (los mismos números que Map/MapSurface: TERRITORY_ALPHA, HOVER_ALPHA, HOVER_LIFT, SATURATION, FILL_VALUE)
local ALPHA, ALPHA_ME, LIFT, SAT, VALUE = 205 / 255, 228 / 255, 0.2, 0.95, 0.84
local PLAIN = { 0x34 / 255, 0x3E / 255, 0x47 / 255 }

local function pack(r: number, g: number, b: number): number
	return math.floor(r * 255 + 0.5) + math.floor(g * 255 + 0.5) * 256 + math.floor(b * 255 + 0.5) * 65536 + 0xFF000000
end
local function over(r: number, g: number, b: number, a: number): number
	return pack(
		PLAIN[1] + (r - PLAIN[1]) * a,
		PLAIN[2] + (g - PLAIN[2]) * a,
		PLAIN[3] + (b - PLAIN[3]) * a
	)
end
local function fill_of(c: { number }): (number, number, number)
	local l = c[1] * 0.299 + c[2] * 0.587 + c[3] * 0.114
	return (l + (c[1] - l) * SAT) * VALUE, (l + (c[2] - l) * SAT) * VALUE, (l + (c[3] - l) * SAT) * VALUE
end
local function lit(v: number): number
	return v + (1 - v) * LIFT
end

--- Un campo suave: `f(x, y)` calculada una vez por casilla y repartida entre los `k` píxeles de cada una.
local function field(w: number, h: number, k: number, f: (number, number) -> number): (number, number) -> number
	local W = w + 2
	local b = buffer.create(W * (h + 2) * 4)
	for y = 0, h + 1 do
		for x = 0, w + 1 do
			buffer.writef32(b, (y * W + x) * 4, f(x, y))
		end
	end
	return function(px: number, py: number): number
		local u, v = px / k, py / k
		local x0, y0 = math.floor(u), math.floor(v)
		local fx, fy = u - x0, v - y0
		local i = (y0 * W + x0) * 4
		local a, c = buffer.readf32(b, i), buffer.readf32(b, i + 4)
		local d, e = buffer.readf32(b, i + W * 4), buffer.readf32(b, i + W * 4 + 4)
		return (a + (c - a) * fx) * (1 - fy) + (d + (e - d) * fx) * fy
	end
end

local function image(w: number, h: number): any
	local ok, img = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(w, h) })
	end)
	return if ok then img else nil
end

-- ---------------------------------------------------------------------------------------------
-- Una cosa en un hueco
-- ---------------------------------------------------------------------------------------------

--- Las casillas de cada fondo en su hoja.
local LW, LH = 96, 64
--- Pone en `img` el trozo (x, y, w, h), en casillas, del fondo `id`.
local function land_rect(img: ImageLabel, id: string, x: number, y: number, w: number, h: number)
	local r = LandsBig.rects[id]
	local k = LandsBig.w / LW
	img.Image = LandsBig.atlases[r[1]] or ""
	img.ImageRectOffset = Vector2.new(r[2] + x * k, r[3] + y * k)
	img.ImageRectSize = Vector2.new(w * k, h * k)
end

function ItemArt.new(parent: Instance, z: number, big: boolean?): any
	local a = { item = nil :: any, w = 0, h = 0 }
	local f = Instance.new("Frame")
	f.Name = "Dibujo"
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.ZIndex = z
	f.ClipsDescendants = true
	f.Parent = parent
	a.frame = f
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.ZIndex = 2
	img.Parent = f
	a.img = img
	local txt = Instance.new("TextLabel")
	txt.BackgroundTransparency = 1
	txt.FontFace = F_HEAD
	txt.Size = UDim2.fromScale(1, 1)
	txt.TextWrapped = true
	txt.ZIndex = 2
	txt.Parent = f
	a.txt = txt
	local function render()
		local it, w, h = a.item, a.w, a.h
		if it == nil or w <= 0 or h <= 0 then
			return
		end
		if it.kind == "skin" then
			img.Size = UDim2.fromScale(1, 1)
			-- (el trozo del centro con la forma del hueco)
			local k = math.min(LW / w, LH / h)
			land_rect(img, it.id, (LW - w * k) / 2, (LH - h * k) / 2, w * k, h * k)
		elseif it.kind == "flag" then
			local r = FlagArt.aspect(it)
			local fh = math.min(h * 0.74, w * 0.78 / r)
			img.Size = UDim2.fromOffset(math.floor(fh * r), math.floor(fh))
		elseif it.kind == "card" then
			img.Size = UDim2.fromScale(1, 1)
			img.ImageRectOffset, img.ImageRectSize = Cards.rect(it, w / h)
		else
			txt.TextSize = math.floor(math.min(h * 0.4, w * 0.13))
		end
	end
	function a.set(it: any)
		if a.item == it then
			return
		end
		a.item = it
		local sheet = img:FindFirstChild("Grande")
		if sheet ~= nil then
			sheet.Visible = it.kind == "flag"
		end
		img.Visible = it.kind ~= "title"
		txt.Visible = it.kind == "title"
		if it.kind == "flag" then
			local show = if big then FlagArt.big else FlagArt.show
			show(img, it)
		elseif it.kind == "card" then
			img.Image = Cards.image(it)
		elseif it.kind == "title" then
			txt.Text = Tr(string.upper(it.name))
			txt.TextColor3 = Cards.RARITIES[it.rarity].color:Lerp(WHITE, 0.25)
		end
		render()
	end
	function a.place(x: number, y: number, w: number, h: number)
		f.Position = UDim2.fromOffset(x, y)
		f.Size = UDim2.fromOffset(w, h)
		if a.w ~= w or a.h ~= h then
			a.w, a.h = w, h
			render()
		end
	end
	return a
end

-- ---------------------------------------------------------------------------------------------
-- El trozo de mapa
-- ---------------------------------------------------------------------------------------------

--- (en casillas; la imagen tiene SHARP píxeles por casilla)
local MW, MH = 256, 168
local SHARP = 3
local map: any = nil
--- lo que ocupa el país del jugador, que en la imagen es un hueco (casillas: x, y, ancho, alto)
local hole = { MW, MH, 0, 0 }

local function build_map()
	local K = SHARP
	local W, H = MW * K, MH * K
	map = image(W, H) or false
	local map_buf = buffer.create(W * H * 4)
	-- (el país del jugador, en medio y el más grande; los demás alrededor)
	local seeds = {
		{ 128, 84, 34 },
		{ 34, 46, 0 },
		{ 60, 140, 2 },
		{ 112, 4, -4 },
		{ 208, 26, 2 },
		{ 226, 104, 4 },
		{ 156, 164, -6 },
	}
	local noise = math.noise
	local wx = field(MW, MH, K, function(x, y)
		return x + noise(x / 34, y / 34, 3.7) * 26 + noise(x / 11, y / 11, 9.1) * 7
	end)
	local wy = field(MW, MH, K, function(x, y)
		return y + noise(x / 34, y / 34, 21.3) * 26 + noise(x / 11, y / 11, 15.9) * 7
	end)
	local land = field(MW, MH, K, function(x, y)
		local dx, dy = (x - 128) / 150, (y - 84) / 104
		return 1 - dx * dx - dy * dy * 0.9 + noise(x / 48, y / 48, 40.2) * 0.9 + noise(x / 9, y / 9, 7.7) * 0.12
	end)
	local own = buffer.create(W * H)
	for y = 0, H - 1 do
		for x = 0, W - 1 do
			if land(x, y) > 0.34 then
				local ux, uy = wx(x, y), wy(x, y)
				local best, who = 1e9, 0
				for i, s in seeds do
					local ax, ay = ux - s[1], uy - s[2]
					local d = math.sqrt(ax * ax + ay * ay) - s[3]
					if d < best then
						best, who = d, i
					end
				end
				buffer.writeu8(own, y * W + x, who)
			end
		end
	end
	local sea = pack(0x10 / 255, 0x20 / 255, 0x2E / 255)
	local shallow = pack(0x18 / 255, 0x2C / 255, 0x3C / 255)
	local fills, borders = {}, {}
	for i, c in OTHERS do
		local r, g, b = fill_of(c)
		fills[i + 1] = over(r, g, b, ALPHA)
		borders[i + 1] = pack(c[1], c[2], c[3])
	end
	local line = pack(0.80, 0.90, 1)
	--- los ocho puntos a `r` píxeles
	local function ring(r: number): { { number } }
		local out = {}
		for k = 0, 7 do
			local a = k * math.pi / 4
			table.insert(out, { math.floor(math.cos(a) * r + 0.5), math.floor(math.sin(a) * r + 0.5) })
		end
		return out
	end
	local far, thick, thin = ring(6), ring(4), ring(2)
	--- ¿hay otro dueño (o, en el mar, tierra) en alguno de esos puntos? El borde de la imagen no cuenta.
	local function near(x: number, y: number, o: number, at: { { number } }): boolean
		for _, d in at do
			local nx, ny = x + d[1], y + d[2]
			if nx >= 0 and ny >= 0 and nx < W and ny < H and buffer.readu8(own, ny * W + nx) ~= o then
				return true
			end
		end
		return false
	end
	local x0, y0, x1, y1 = W, H, 0, 0
	for y = 0, H - 1 do
		for x = 0, W - 1 do
			local i = y * W + x
			local o = buffer.readu8(own, i)
			local col
			if o == 0 then
				col = if near(x, y, 0, far) then shallow else sea
			elseif o == 1 then
				col = line
				if not near(x, y, 1, thick) then
					col = line - 0xFF000000 -- (transparente: debajo va el fondo)
				end
				x0, y0, x1, y1 = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y)
			else
				col = if near(x, y, o, thin) then borders[o] else fills[o]
			end
			buffer.writeu32(map_buf, i * 4, col)
		end
	end
	hole = { math.floor(x0 / K), math.floor(y0 / K), math.ceil((x1 - x0) / K) + 1, math.ceil((y1 - y0) / K) + 1 }
	if map then
		map:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), map_buf)
	end
end

function ItemArt.scene(parent: Instance, z: number): any
	local s = {}
	local f = Instance.new("Frame")
	f.Name = "Mapa"
	f.BackgroundColor3 = Color3.fromRGB(16, 32, 46)
	f.BorderSizePixel = 0
	f.ClipsDescendants = true
	f.ZIndex = z
	f.Parent = parent
	s.frame = f
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.ZIndex = 2
	img.Parent = f
	-- el país del jugador, debajo del hueco del mapa: su color o el fondo, a trozos que empalman
	local under = Instance.new("Frame")
	under.BackgroundTransparency = 1
	under.AnchorPoint = Vector2.new(0.5, 0.5)
	under.Position = UDim2.fromScale(0.5, 0.5)
	under.ZIndex = 1
	under.Parent = f
	local plain = Instance.new("Frame")
	plain.BorderSizePixel = 0
	do
		local r, g, b = fill_of(ME)
		local c = over(lit(r), lit(g), lit(b), ALPHA_ME)
		plain.BackgroundColor3 = Color3.fromRGB(c % 256, c // 256 % 256, c // 65536 % 256)
	end
	plain.Parent = under
	local tiles: { ImageLabel } = {}
	local land: any = nil
	--- `k`: píxeles por casilla
	local function lay(k: number)
		under.Size = UDim2.fromOffset(math.ceil(MW * k), math.ceil(MH * k))
		local hx, hy, hw, hh = hole[1], hole[2], hole[3], hole[4]
		plain.Visible = land == nil
		plain.Position = UDim2.fromOffset(math.floor(hx * k), math.floor(hy * k))
		plain.Size = UDim2.fromOffset(math.ceil(hw * k), math.ceil(hh * k))
		local n = 0
		if land ~= nil then
			local r = LandsBig.rects[land.id]
			-- (cada trozo, con el dibujo entero un número exacto de veces)
			local tw, th = LW // r[4] * r[4], LH // r[5] * r[5]
			for ty = 0, math.ceil(hh / th) - 1 do
				for tx = 0, math.ceil(hw / tw) - 1 do
					n += 1
					local t = tiles[n]
					if t == nil then
						t = Instance.new("ImageLabel")
						t.BackgroundTransparency = 1
						t.BorderSizePixel = 0
						t.Parent = under
						tiles[n] = t
					end
					t.Visible = true
					local x0, y0 = math.floor((hx + tx * tw) * k), math.floor((hy + ty * th) * k)
					t.Position = UDim2.fromOffset(x0, y0)
					t.Size = UDim2.fromOffset(math.floor((hx + (tx + 1) * tw) * k) - x0, math.floor((hy + (ty + 1) * th) * k) - y0)
					land_rect(t, land.id, 0, 0, tw, th)
				end
			end
		end
		for i = n + 1, #tiles do
			tiles[i].Visible = false
		end
	end
	-- el nombre encima del país, como en la partida: [bandera] nombre, y las tropas debajo
	local tag = Instance.new("Frame")
	tag.BackgroundTransparency = 1
	tag.AnchorPoint = Vector2.new(0.5, 0.5)
	tag.Position = UDim2.fromScale(0.5, 0.49)
	tag.AutomaticSize = Enum.AutomaticSize.X
	tag.ZIndex = 3
	tag.Parent = f
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = tag
	local flag = Instance.new("ImageLabel")
	flag.BackgroundTransparency = 1
	flag.BorderSizePixel = 0
	flag.LayoutOrder = 1
	flag.Parent = tag
	local function label(font: Font): TextLabel
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.FontFace = font
		l.TextColor3 = WHITE
		local k = Instance.new("UIStroke")
		k.Color = Color3.fromRGB(8, 16, 24)
		k.Parent = l
		return l
	end
	local bold = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
	local name = label(bold)
	name.AutomaticSize = Enum.AutomaticSize.X
	name.LayoutOrder = 2
	name.Parent = tag
	local troops = label(bold)
	troops.Text = "48.2K"
	troops.AnchorPoint = Vector2.new(0.5, 0)
	troops.ZIndex = 3
	troops.Parent = f
	local flag_it: any = nil
	function s.set(skin: any, flag_item: any, who: string)
		if map == nil then
			build_map()
		end
		land = skin
		if map then
			img.ImageContent = Content.fromObject(map)
		end
		flag_it = flag_item
		flag.Visible = flag_item ~= nil
		if flag_item ~= nil then
			FlagArt.show(flag, flag_item)
		end
		name.Text = who
		if s.w ~= nil then
			s.place(s.x, s.y, s.w, s.h)
		end
	end
	function s.place(x: number, y: number, w: number, h: number)
		s.x, s.y, s.w, s.h = x, y, w, h
		f.Position = UDim2.fromOffset(x, y)
		f.Size = UDim2.fromOffset(w, h)
		-- (llena el hueco sin deformarse)
		local k = math.max(w / MW, h / MH)
		img.Size = UDim2.fromOffset(math.ceil(MW * k), math.ceil(MH * k))
		lay(k)
		local ts = math.floor(13 * k)
		tag.Size = UDim2.fromOffset(0, ts)
		list.Padding = UDim.new(0, math.floor(ts * 0.3))
		name.TextSize = ts
		name.Size = UDim2.fromOffset(0, ts)
		if flag_it ~= nil then
			flag.Size = UDim2.fromOffset(math.floor(ts * 0.85 * FlagArt.aspect(flag_it)), math.floor(ts * 0.85))
		end
		troops.TextSize = math.floor(ts * 0.75)
		troops.Size = UDim2.fromOffset(200, math.floor(ts * 0.8))
		troops.Position = UDim2.new(0.5, 0, 0.49, math.floor(ts * 0.55))
		for _, l in { name, troops } do
			(l:FindFirstChildOfClass("UIStroke") :: UIStroke).Thickness = math.max(1, ts * 0.085)
		end
	end
	return s
end

-- ---------------------------------------------------------------------------------------------
-- El frente: el país del jugador a la izquierda y el enemigo a la derecha
-- ---------------------------------------------------------------------------------------------

--- (en casillas, como `at`; la imagen tiene SHARP píxeles por casilla)
ItemArt.FRONT = Vector2.new(240, 112)
local front: any = nil
local front_buf: buffer
local front_at: number? = nil
--- lo que no cambia: 0 mar, 1 orilla, 2 y 3 tierra (dos tonos: el relieve), 4 la costa
local front_base: buffer
--- lo que se aparta la frontera en cada fila (px)
local front_off: { number } = {}

local function build_front(W: number, H: number)
	local K = SHARP
	local FW, FH = ItemArt.FRONT.X, ItemArt.FRONT.Y
	local noise = math.noise
	-- (mar en las esquinas de abajo a la izquierda y de arriba a la derecha)
	local land = field(FW, FH, K, function(x, y)
		local n = noise(x / 26, y / 26, 5.5) * 20 + noise(x / 7, y / 7, 1.3) * 5
		local a = math.sqrt((x + 6) ^ 2 + ((FH - y) * 1.1 + 4) ^ 2) + n - 30
		local b = math.sqrt((FW - x + 4) ^ 2 + (y * 1.3 + 6) ^ 2) + n - 34
		return math.min(a, b)
	end)
	local relief = field(FW, FH, K, function(x, y)
		return noise(x / 13, y / 13, 31.7)
	end)
	front_base = buffer.create(W * H)
	for y = 0, H - 1 do
		for x = 0, W - 1 do
			-- (el campo es una distancia en casillas: la orilla y la costa son franjas de su mismo grosor)
			local d = land(x, y)
			buffer.writeu8(
				front_base,
				y * W + x,
				if d < -1.6 then 0 elseif d < 0 then 1 elseif d < 0.9 then 4 elseif relief(x, y) > 0.12 then 3 else 2
			)
		end
		front_off[y] = (noise(y / K / 17, 2.6) * 11 + noise(y / K / 5, 8.2) * 4) * K
	end
	front_off[-1], front_off[H] = front_off[0], front_off[H - 1]
end

--- Pinta en `img` el frente con la frontera en la columna `at` (de FRONT.X); en FRONT.X o más, todo es suyo.
function ItemArt.front(img: any, at: number)
	local K = SHARP
	local W, H = ItemArt.FRONT.X * K, ItemArt.FRONT.Y * K
	if front == nil then
		front = image(W, H) or false
		front_buf = buffer.create(W * H * 4)
		if front then
			build_front(W, H)
		end
	end
	if not front then
		return
	end
	at = math.floor(at * K + 0.5)
	if front_at ~= at then
		front_at = at
		local sea = pack(0x10 / 255, 0x20 / 255, 0x2E / 255)
		local shallow = pack(0x18 / 255, 0x2C / 255, 0x3C / 255)
		local mr, mg, mb = fill_of(ME)
		local er, eg, eb = fill_of(OTHERS[1])
		local ours = {
			[0] = sea,
			shallow,
			over(lit(mr), lit(mg), lit(mb), ALPHA_ME),
			over(lit(mr) * 0.93, lit(mg) * 0.93, lit(mb) * 0.93, ALPHA_ME),
			pack(0.80, 0.90, 1),
		}
		local theirs = {
			[0] = sea,
			shallow,
			over(er, eg, eb, ALPHA),
			over(er * 0.92, eg * 0.92, eb * 0.92, ALPHA),
			pack(OTHERS[1][1], OTHERS[1][2], OTHERS[1][3]),
		}
		local all = at >= W
		for y = 0, H - 1 do
			local e = if all then 1e9 else at + front_off[y]
			-- (la línea sigue a la frontera también donde da un salto de una fila a otra)
			local e0 = if all then e else math.min(e, at + front_off[y - 1], at + front_off[y + 1]) - K
			local e1 = if all then e else math.max(e, at + front_off[y - 1], at + front_off[y + 1]) + K
			for x = 0, W - 1 do
				local i = y * W + x
				local c = buffer.readu8(front_base, i)
				local pal = if x < e then ours else theirs
				if c >= 2 and x >= e0 and x < e1 then
					c = 4
				end
				buffer.writeu32(front_buf, i * 4, pal[c])
			end
		end
		front:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), front_buf)
	end
	img.ImageContent = Content.fromObject(front)
end

return ItemArt
