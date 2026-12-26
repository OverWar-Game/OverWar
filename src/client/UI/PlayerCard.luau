--!nonstrict
-- La ficha de un jugador (Data/Cards): fondo, cara, nombre, letrero (o su rango) y victorias / partidas.
--   PlayerCard.raw(host, parent, z) -> ficha suelta; `host` es el nodo cuyo fundido sigue
--       :set(datos) · :render(w, h) en píxeles · :destroy() · .frame
--   PlayerCard.node() -> nodo del kit con una ficha que lo llena (:set(datos), :set_min_size)
--   PlayerCard.mine(ctx) -> los datos de la ficha del propio jugador
-- datos: { uid, name, wins, played, points, card?, title?, place? (1..3), me?, badge? ({ text, color, ink, mark? }), plain? (sin datos), empty? }

local Tr = (require("./Locale") :: any).t
local UITheme = require("./UITheme")
local W = require("./Widgets")
local UICtx = require("./UICtx")
local RankBadge = require("./RankBadge")

local TweenService = game:GetService("TweenService")

local PlayerCard = {}
PlayerCard.__index = PlayerCard

local F_NAME = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
local F_BODY = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local AMBER = Color3.fromRGB(240, 194, 104)
--- oro, plata y bronce
PlayerCard.MEDALS = { Color3.fromRGB(255, 200, 72), Color3.fromRGB(206, 216, 226), Color3.fromRGB(214, 142, 88) }

local make = UICtx.make

local function label(parent: Instance, font: Font, color: Color3, z: number): TextLabel
	return make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = font,
		Text = "",
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = z,
	}, parent)
end

function PlayerCard.raw(host: any, parent: Instance, z: number): any
	local self = setmetatable({}, PlayerCard)
	self.host = host
	self._parts = {}
	local f = make("Frame", { Name = "Ficha", BackgroundColor3 = Color3.fromRGB(16, 24, 33), BorderSizePixel = 0, ZIndex = z }, parent)
	self.frame = f
	make("UICorner", { CornerRadius = UDim.new(0, 3) }, f)
	self._stroke = make("UIStroke", { Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, f)
	self._bg = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = UICtx.data("Cards").IMAGE,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
	}, f)
	make("UICorner", { CornerRadius = UDim.new(0, 3) }, self._bg)
	-- (sombra a la izquierda: el nombre se lee sobre cualquier fondo)
	self._shade = make("Frame", { BackgroundColor3 = BLACK, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 2 }, f)
	make("UICorner", { CornerRadius = UDim.new(0, 3) }, self._shade)
	make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.55, 0.4),
			NumberSequenceKeypoint.new(0.85, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, self._shade)
	self._face = make("ImageLabel", { BackgroundColor3 = Color3.fromRGB(28, 41, 54), BorderSizePixel = 0, ZIndex = 4 }, f)
	make("UICorner", { CornerRadius = UDim.new(0, 3) }, self._face)
	self._face_stroke = make("UIStroke", { Thickness = 1.5 }, self._face)
	self._name = label(f, F_NAME, WHITE, 5)
	self._name_stroke = make("UIStroke", { Thickness = 1, Color = BLACK }, self._name)
	self._rank = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = RankBadge.IMAGE,
		ImageRectSize = Vector2.new(RankBadge.CELL, RankBadge.CELL),
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 5,
	}, f)
	self._title = label(f, F_BODY, WHITE, 5)
	self._title.AutomaticSize = Enum.AutomaticSize.X
	self._title.TextTruncate = Enum.TextTruncate.None
	self._title.BackgroundColor3 = BLACK
	self._title.BorderSizePixel = 0
	make("UICorner", { CornerRadius = UDim.new(0, 2) }, self._title)
	self._title_pad = make("UIPadding", {}, self._title)
	self._stats = label(f, F_BODY, Color3.fromRGB(226, 233, 240), 5)
	self._stats_stroke = make("UIStroke", { Thickness = 1, Color = BLACK }, self._stats)
	self._tag = label(f, F_NAME, Color3.fromRGB(24, 20, 14), 7)
	self._tag.TextXAlignment = Enum.TextXAlignment.Center
	self._tag.BorderSizePixel = 0
	make("UICorner", { CornerRadius = UDim.new(0, 3) }, self._tag)
	self._badge = label(f, F_NAME, WHITE, 7)
	self._badge.TextXAlignment = Enum.TextXAlignment.Center
	self._badge.TextTruncate = Enum.TextTruncate.None
	self._badge.AutomaticSize = Enum.AutomaticSize.X
	self._badge.AnchorPoint = Vector2.new(1, 1)
	self._badge.BorderSizePixel = 0
	make("UICorner", { CornerRadius = UDim.new(0, 2) }, self._badge)
	self._badge_pad = make("UIPadding", {}, self._badge)
	self._empty = label(f, F_BODY, Color3.fromRGB(150, 164, 178), 5)
	self._empty.TextXAlignment = Enum.TextXAlignment.Center
	self._empty.Size = UDim2.fromScale(1, 1)
	self:set({ empty = true })
	return self
end

function PlayerCard._a(self, inst: Instance, prop: string, a: number)
	self._parts[inst] = true
	self.host:_part(inst, prop, a)
end

--- Un destello que cruza las fichas legendarias y exclusivas cada pocos segundos.
function PlayerCard._shine(self, on: boolean)
	if on == (self._sweep ~= nil) then
		return
	end
	if not on then
		self._sweep_tween:Cancel()
		self.host:_drop_part(self._sweep)
		self._parts[self._sweep] = nil
		self._sweep.Parent:Destroy()
		self._sweep = nil
		return
	end
	local clip = make("Frame", { BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.fromScale(1, 1), ZIndex = 3 }, self.frame)
	local s = make("Frame", {
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(-0.3, 0),
		Size = UDim2.fromScale(0.22, 1),
	}, clip)
	make("UIGradient", {
		Rotation = 18,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, s)
	self._sweep = s
	self:_a(s, "BackgroundTransparency", 0.4)
	self._sweep_tween = TweenService:Create(
		s,
		TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, 3.2),
		{ Position = UDim2.fromScale(1.1, 0) }
	)
	self._sweep_tween:Play()
end

function PlayerCard.set(self, d: any)
	self.data = d
	local Cards = UICtx.data("Cards")
	local Ranks = UICtx.data("Ranks")
	local empty = d.empty == true
	local plain = d.plain == true
	-- (en una partida no siempre se sabe su rango: sin insignia)
	local ranked = not plain and d.points ~= nil
	local card = Cards.card(d.card)
	self._card = card
	self._bg.Image = Cards.image(card)
	local rar = Cards.RARITIES[card.rarity]
	local medal = if d.place ~= nil then PlayerCard.MEDALS[d.place] else nil
	for _, i in { self._bg, self._shade, self._face, self._name, self._title } do
		i.Visible = not empty
	end
	self._rank.Visible = not empty and ranked
	self._stats.Visible = not empty and not plain
	self._empty.Visible = empty
	self._empty.Text = Tr("Free spot")
	self:_a(self.frame, "BackgroundTransparency", if empty then 0.55 else 1)
	self:_a(self._empty, "TextTransparency", 0.8)
	self:_a(self._bg, "ImageTransparency", 1)
	self:_a(self._shade, "BackgroundTransparency", 1)
	self:_a(self._face, "BackgroundTransparency", 1)
	self:_a(self._face, "ImageTransparency", 1)
	self:_a(self._name, "TextTransparency", 1)
	self:_a(self._name_stroke, "Transparency", 0.55)
	self:_a(self._rank, "ImageTransparency", 1)
	self:_a(self._title, "TextTransparency", 1)
	self:_a(self._title, "BackgroundTransparency", 0.72)
	self:_a(self._stats, "TextTransparency", 1)
	self:_a(self._stats_stroke, "Transparency", 0.5)
	self._stroke.Color = if d.me then AMBER elseif medal ~= nil then medal elseif empty then Color3.fromRGB(126, 146, 162) else rar.color
	self._stroke.Thickness = if d.me or medal ~= nil then 2 else 1.25
	self:_a(self._stroke, "Transparency", if empty then 0.4 elseif d.me or medal ~= nil then 1 else 0.75)
	self._tag.Visible = medal ~= nil and not empty
	if medal ~= nil then
		self._tag.Text = tostring(d.place)
		self._tag.BackgroundColor3 = medal
		self:_a(self._tag, "BackgroundTransparency", 1)
		self:_a(self._tag, "TextTransparency", 1)
	end
	-- (sala por equipos: con quién va; UI/RoomCards)
	local badge = if empty then nil else d.badge
	self._badge.Visible = badge ~= nil
	if badge ~= nil then
		self._badge.Text = badge.text
		self._badge.TextColor3 = badge.ink
		self._badge.BackgroundColor3 = badge.color
		self:_a(self._badge, "BackgroundTransparency", 0.94)
		self:_a(self._badge, "TextTransparency", 1)
		if badge.mark and not d.me then
			self._stroke.Color = badge.color
			self._stroke.Thickness = 2.5
			self:_a(self._stroke, "Transparency", 1)
		end
	end
	self:_shine(not empty and Cards.RARITIES[card.rarity].order >= 4)
	if empty then
		return
	end
	self._face_stroke.Color = medal or rar.color
	self:_a(self._face_stroke, "Transparency", 0.9)
	local uid = tonumber(d.uid) or 0
	UICtx.data("Cosmetics").set_face(self._face, uid, 150)
	self._name.Text = tostring(d.name or "")
	local points = tonumber(d.points) or 0
	local ri = Ranks.index(points)
	self._rank.ImageRectOffset = Vector2.new((ri - 1) * RankBadge.CELL, 0)
	self._rank.ImageColor3 = Ranks.LIST[ri].color
	local t = Cards.item(d.title)
	if t ~= nil and t.kind == "title" then
		self._title.Text = string.upper(Tr(string.upper(t.name)))
		self._title.TextColor3 = Cards.RARITIES[t.rarity].color:Lerp(WHITE, 0.25)
	else
		self._title.Text = Tr(string.upper(if not ranked then "Commander" else Ranks.LIST[ri].name))
		self._title.TextColor3 = if not ranked then Color3.fromRGB(190, 202, 214) else Ranks.LIST[ri].color:Lerp(WHITE, 0.35)
	end
	local wins, played = tonumber(d.wins) or 0, tonumber(d.played) or 0
	self._stats_long = Tr(if wins == 1 then "1 win" else string.format("%d wins", wins))
	if d.played ~= nil then
		self._stats_long ..= "  ·  " .. Tr(if played == 1 then "1 match" else string.format("%d matches", played))
	end
	if self._w ~= nil then
		self:render(self._w, self._h)
	end
end

function PlayerCard.render(self, w: number, h: number)
	self._w, self._h = w, h
	if w <= 0 or h <= 0 then
		return
	end
	self.frame.Size = UDim2.fromOffset(w, h)
	local s = UITheme.scale
	local pad = math.floor(h * 0.1)
	-- (muy baja: sin la tercera línea, que no se leería)
	local short = h < 54 * s
	local px = h - pad * 2
	local off, size = UICtx.data("Cards").rect(self._card, w / h)
	self._bg.ImageRectOffset, self._bg.ImageRectSize = off, size
	self._face.Position = UDim2.fromOffset(pad, pad)
	self._face.Size = UDim2.fromOffset(px, px)
	local x = pad + px + math.floor(h * 0.13)
	local tw = math.max(10, w - x - pad)
	local ns = math.floor(h * (if short then 0.36 else 0.29))
	self._name.TextSize = ns
	self._name.Position = UDim2.fromOffset(x, math.floor(h * (if short then 0.07 else 0.07)))
	self._name.Size = UDim2.fromOffset(tw, math.floor(ns * 1.3))
	local th = math.floor(h * (if short then 0.32 else 0.22))
	local ty = math.floor(h * (if short then 0.57 else 0.47))
	local rs = if self._rank.Visible then math.floor(th * 1.15) else 0
	self._rank.Size = UDim2.fromOffset(rs, rs)
	self._rank.Position = UDim2.fromOffset(x, ty - math.floor((rs - th) / 2))
	self._title.TextSize = math.floor(th * 0.78)
	self._title.Size = UDim2.fromOffset(0, th)
	self._title.Position = UDim2.fromOffset(x + (if rs > 0 then rs + math.floor(h * 0.06) else 0), ty)
	self._title_pad.PaddingLeft = UDim.new(0, math.floor(th * 0.35))
	self._title_pad.PaddingRight = UDim.new(0, math.floor(th * 0.35))
	self._stats.Visible = not short and self.data.empty ~= true and self.data.plain ~= true
	self._stats.Text = self._stats_long or ""
	self._stats.TextSize = math.floor(h * 0.165)
	self._stats.Position = UDim2.fromOffset(x, math.floor(h * 0.74))
	self._stats.Size = UDim2.fromOffset(tw, math.floor(h * 0.2))
	local tag = math.floor(h * 0.3)
	self._tag.TextSize = math.floor(tag * 0.86)
	self._tag.Size = UDim2.fromOffset(tag, tag)
	self._tag.Position = UDim2.fromOffset(-math.floor(tag * 0.25), -math.floor(tag * 0.25))
	local bh = math.floor(math.max(h * 0.25, 13 * s))
	self._badge.TextSize = math.floor(bh * 0.74)
	self._badge.Size = UDim2.fromOffset(0, bh)
	self._badge.Position = UDim2.fromOffset(w - math.floor(h * 0.07), h - math.floor(h * 0.07))
	self._badge_pad.PaddingLeft = UDim.new(0, math.floor(bh * 0.35))
	self._badge_pad.PaddingRight = UDim.new(0, math.floor(bh * 0.35))
	self._empty.TextSize = math.floor(math.clamp(h * 0.2, 9 * s, 15 * s))
end

function PlayerCard.destroy(self)
	self:_shine(false)
	for i in self._parts do
		self.host:_drop_part(i)
	end
	self.frame:Destroy()
end

function PlayerCard.node(): any
	local n = W.Control.new()
	n:set_mouse_filter(W.MOUSE_IGNORE)
	local c = PlayerCard.raw(n, n.gui, 1)
	n.card = c
	function n._on_geometry(self2, w: number?, h: number?)
		local pw, ph = self2:px_size()
		c:render(w or pw, h or ph)
	end
	function n.set(_, d: any)
		c:set(d)
	end
	return n
end

--- La ficha del propio jugador, con lo que lleva puesto.
function PlayerCard.mine(ctx: any): any
	local s = ctx.session
	local rec = if s ~= nil then s.record else nil
	local eq = if s ~= nil and s.inventory ~= nil then s.inventory.equipped or {} else {}
	return {
		uid = game:GetService("Players").LocalPlayer.UserId,
		name = ctx:username(),
		wins = if rec ~= nil then rec.wins else 0,
		played = if rec ~= nil then math.max(rec.online, rec.wins) else 0,
		points = if rec ~= nil then rec.points else 0,
		card = eq.card,
		title = eq.title,
	}
end

return PlayerCard
