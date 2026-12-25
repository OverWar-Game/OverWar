--!nonstrict
-- Dibuja una bandera del catálogo (Data/Cosmetics) en un ImageLabel.
--   FlagArt.show(img, it)     en pequeño (mapa, listas, casillas): la de un país, de su atlas; las propias, de una
--                             EditableImage que el juego pinta una sola vez con Assets/WarFlags
--   FlagArt.big(img, it)      en grande (vista previa, lo destacado, los premios): la pequeña y, encima, la hoja
--                             nítida en cuanto se descarga (Assets/FlagsBig, WarFlags.big)
--   FlagArt.aspect(it) -> ancho / alto
local Airfront = game:GetService("ReplicatedStorage"):WaitForChild("Airfront") :: any
local Cosmetics = require(Airfront.Data.Cosmetics) :: any
local War = require(Airfront.Assets.WarFlags) :: any
local Big = require(Airfront.Assets.FlagsBig) :: any

local FlagArt = {}

local COLS = 4
local W, H = War.W, War.H
--- (un píxel de margen alrededor de cada bandera: la de al lado no asoma)
local CW, CH = W + 2, H + 2
local atlas: any = nil

local function build(): any
	local rows = math.ceil(#War.flags / COLS)
	local img = game:GetService("AssetService"):CreateEditableImage({ Size = Vector2.new(CW * COLS, CH * rows) })
	if img == nil then
		return false
	end
	for i, f in War.flags do
		local pal = {}
		for k, c in f.pal do
			pal[k] = (c // 65536) + ((c // 256) % 256) * 256 + (c % 256) * 65536 + 0xFF000000
		end
		local flat = buffer.create(W * H * 4)
		local at = 0
		for letter, n in string.gmatch(f.px, "(%a)(%d*)") do
			local c = pal[string.byte(letter) - 96]
			for _ = 1, tonumber(n) or 1 do
				buffer.writeu32(flat, at * 4, c)
				at += 1
			end
		end
		local b = buffer.create(CW * CH * 4)
		for y = 0, CH - 1 do
			local sy = math.clamp(y - 1, 0, H - 1)
			buffer.copy(b, (y * CW + 1) * 4, flat, sy * W * 4, W * 4)
			buffer.copy(b, y * CW * 4, flat, sy * W * 4, 4)
			buffer.copy(b, (y * CW + CW - 1) * 4, flat, (sy * W + W - 1) * 4, 4)
		end
		img:WritePixelsBuffer(Vector2.new((i - 1) % COLS * CW, (i - 1) // COLS * CH), Vector2.new(CW, CH), b)
	end
	return img
end

function FlagArt.show(img: any, it: any)
	if it.war ~= nil then
		if atlas == nil then
			local ok, a = pcall(build)
			atlas = if ok then a else false
		end
		if atlas then
			img.ImageContent = Content.fromObject(atlas)
		else
			img.Image = ""
		end
		img.ImageRectOffset = Vector2.new((it.war - 1) % COLS * CW + 1, (it.war - 1) // COLS * CH + 1)
		img.ImageRectSize = Vector2.new(W, H)
		return
	end
	img.Image = Cosmetics.flag_image(it)
	img.ImageRectOffset = Vector2.new(it.x, it.y)
	img.ImageRectSize = Vector2.new(it.w, it.h)
end

function FlagArt.big(img: any, it: any)
	FlagArt.show(img, it)
	local top = img:FindFirstChild("Grande")
	if top == nil then
		top = Instance.new("ImageLabel")
		top.Name = "Grande"
		top.BackgroundTransparency = 1
		top.BorderSizePixel = 0
		top.Size = UDim2.fromScale(1, 1)
		top.ZIndex = img.ZIndex
		top.Parent = img
	end
	if it.war ~= nil then
		local r = War.big[it.war]
		top.Image = War.sheets[r[1]]
		top.ImageRectOffset = Vector2.new(r[2], r[3])
		top.ImageRectSize = Vector2.new(War.BW, War.BH)
		return
	end
	local r = Big.rects[it.code]
	if r == nil then
		top.Image = ""
		return
	end
	top.Image = Big.atlases[r[1]]
	top.ImageRectOffset = Vector2.new(r[2], r[3])
	top.ImageRectSize = Vector2.new(r[4], r[5])
end

function FlagArt.aspect(it: any): number
	return if it.war ~= nil then W / H else it.w / it.h
end

return FlagArt
