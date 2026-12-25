--!nonstrict
-- La insignia de un rango de clasificatoria (Data/Ranks), del atlas de 8 dibujos blancos.
--   RankBadge.new(px) → nodo; :set_points(puntos | nil) la pinta (nil: escondida)

local UITheme = require("./UITheme")
local W = require("./Widgets")
local UICtx = require("./UICtx")

local RankBadge = {}

RankBadge.IMAGE = "rbxassetid://72735833301251"
RankBadge.CELL = 128

function RankBadge.new(px: number): any
	local img = Instance.new("ImageLabel")
	img.Name = "Rank"
	img.BackgroundTransparency = 1
	img.Image = RankBadge.IMAGE
	img.ImageRectSize = Vector2.new(RankBadge.CELL, RankBadge.CELL)
	img.ScaleType = Enum.ScaleType.Fit
	img.ZIndex = 20
	local n = W.wrap(img)
	n:_part(img, "ImageTransparency", 1.0)
	n:set_min_size(Vector2.new(px, px))
	n.size_flags_vertical = W.SHRINK_CENTER
	n:set_mouse_filter(W.MOUSE_IGNORE)
	n:set_visible(false)
	n._rank = 0
	function n.set_points(self, points: number?)
		local Ranks = UICtx.data("Ranks")
		local i = if points ~= nil then Ranks.index(points) else 0
		if i == self._rank then
			return
		end
		self._rank = i
		if i > 0 then
			img.ImageRectOffset = Vector2.new((i - 1) * RankBadge.CELL, 0)
			img.ImageColor3 = UITheme.color3(Ranks.LIST[i].color)
		end
		self:set_visible(i > 0)
	end
	return n
end

return RankBadge
