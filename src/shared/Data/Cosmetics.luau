--!strict
-- Lo que se lleva puesto en el mapa (2026-12-24): el fondo de tu territorio ("skin") y tu bandera ("flag").
-- Solo aspecto. Las fichas y los letreros están en Data/Cards; el catálogo entero de la tienda, en Data/Catalog.
--   fondos     Data/Lands (arte/territorios.py): cada uno con su color de suelo; el país se reconoce por la frontera
--   banderas   las propias (Assets/WarFlags, "war_<id>") y las de los países (Assets/Flags, "flag_<código>"), estas
--              solo con estrellas. Las dibuja client/UI/FlagArt.
-- Lo exclusivo es solo con Robux; el resto, con estrellas o con Robux (`stars`, `product`: Data/Products).
local IS_ROBLOX = typeof(game) == "Instance"
local Assets: any = if IS_ROBLOX then (game :: any):GetService("ReplicatedStorage"):WaitForChild("Airfront").Assets else nil
local Flags: any = if IS_ROBLOX then require(Assets.Flags) else require("../Assets/Flags")
local BotFaces: any = if IS_ROBLOX then require(Assets.BotFaces) else require("../Assets/BotFaces")
local WarFlags: any = if IS_ROBLOX then require(Assets.WarFlags) else require("../Assets/WarFlags")
local Lands: any = if IS_ROBLOX then require((script :: any).Parent.Lands) else require("./Lands")

local Cosmetics = {}

--- El precio de la bandera de un país (estrellas): unas cinco partidas, la meta de quien empieza.
Cosmetics.FLAG_STARS = 5000
--- Cuánto queda del color del jugador en el suelo de un fondo, y cuánto se aclara el del propio jugador (sin
--- fondo, Map/MapSurface.HOVER_LIFT).
Cosmetics.KEEP = 0.12
Cosmetics.LIFT = 0.06
--- Cuántas fotos de perfil dibujadas hay para los bots (Assets/BotFaces): `face` de 1 a este número.
Cosmetics.BOT_FACES = BotFaces.count

type Item = { id: string, kind: string, name: string, rarity: string, [string]: any }

local items: { [string]: Item } = {}
local order: { Item } = {}
local function add(it: any)
	items[it.id] = it
	table.insert(order, it)
end
for _, l in Lands do
	l.kind = "skin"
	add(l)
end
for i, f in WarFlags.flags do
	add({ id = "war_" .. f.id, kind = "flag", name = f.name, rarity = f.rarity, stars = f.stars, product = f.product, war = i })
end
for _, f in (Flags.flags or {}) :: { any } do
	local it: any = table.clone(f)
	it.id = "flag_" .. f.code
	it.kind = "flag"
	it.rarity = "common"
	it.stars = Cosmetics.FLAG_STARS
	add(it)
end

function Cosmetics.item(id: any): Item?
	return if type(id) == "string" then items[id] else nil
end

--- Todo: los fondos, las banderas de guerra y las de los países (por código).
function Cosmetics.all(): { Item }
	return order
end

--- La imagen (atlas) de la bandera de un país; "" en una de guerra, que se pinta en el juego.
function Cosmetics.flag_image(it: any): string
	local a = Flags.atlases or {}
	return if it and it.atlas then (a[it.atlas] or "") else ""
end

--- A player's Roblox head shot: the `face` of a match's cosmetics map is their user id (since
--- 2026-10-04 a little Roblox head picture shows next to each username). Up to BotFaces.count it is a bot's:
--- one of our own drawings (no player has an id that low).
--- Puts `face` on `img` (0: nothing); `size`: the head shot's pixels, 48 or 150.
function Cosmetics.set_face(img: any, face: number, size: number?)
	local bot = face > 0 and face <= BotFaces.count
	local c = BotFaces.cell
	img.ImageRectSize = if bot then Vector2.new(c, c) else Vector2.zero
	img.ImageRectOffset = if bot then Vector2.new((face - 1) % BotFaces.cols * c, (face - 1) // BotFaces.cols * c) else Vector2.zero
	img.Image = if bot then BotFaces.sheet
		elseif face > 0 then string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=%d&h=%d", face, size or 48, size or 48)
		else ""
end

local masks: { [any]: { any } } = {}
--- El dibujo de un fondo, un byte por casilla (0 = el color del dueño, k = su capa k), y su ancho y alto.
function Cosmetics.mask(skin: any): (buffer, number, number)
	local m = masks[skin]
	if m == nil then
		local rows = skin.mask
		local w, h = #rows[1], #rows
		local b = buffer.create(w * h)
		for y, row in rows do
			for x = 1, w do
				local c = string.byte(row, x)
				buffer.writeu8(b, (y - 1) * w + x - 1, if c >= 49 and c <= 57 then c - 48 else 0)
			end
		end
		m = { b, w, h }
		masks[skin] = m
	end
	return m[1], m[2], m[3]
end

local function tone(r: number, g: number, b: number, t: number): (number, number, number)
	if t >= 0 then
		return r + (1 - r) * t, g + (1 - g) * t, b + (1 - b) * t
	end
	return r * (1 + t), g * (1 + t), b * (1 + t)
end

local function rgb(c: number): (number, number, number)
	return (c // 65536) / 255, ((c // 256) % 256) / 255, (c % 256) / 255
end

--- El suelo (r, g, b de 0 a 1) de un país de color (r, g, b) que lleva `skin`.
function Cosmetics.ground(skin: any, r: number, g: number, b: number): (number, number, number)
	local x, y, z = rgb(skin.ground)
	local k = Cosmetics.KEEP
	return x + (r - x) * k, y + (g - y) * k, z + (b - z) * k
end

--- La capa `k` de `skin` sobre un país de color (r, g, b): (r, g, b, alfa 0..255 | nil = el del territorio).
function Cosmetics.layer(skin: any, k: number, r: number, g: number, b: number): (number, number, number, number?)
	local l = skin.layers[k]
	if l.accent ~= nil then
		local x, y, z = rgb(l.accent)
		return x, y, z, l.alpha
	end
	r, g, b = Cosmetics.ground(skin, r, g, b)
	local x, y, z = tone(r, g, b, l.tone)
	return x, y, z, nil
end

return Cosmetics
