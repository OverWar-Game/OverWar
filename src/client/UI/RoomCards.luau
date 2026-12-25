--!nonstrict
-- La sala de espera de una partida pública, a la derecha de su panel: arriba, fijo, el top 3 de mejores
-- comandantes de la sala; debajo, las fichas de todos en una lista que se desplaza.
--   RoomCards.new(ctx) · :set_room(lista de Session.room) · :set_info(jugadores, n, max)
--   :place(x, y, w, h) en px lógicos · señal `edit` (tocar la ficha propia)
--   por equipos (set_info con `picking`): tocar la de otro lo elige para tu equipo, señal `pick(uid | false)`

local Tr = (require("./Locale") :: any).t
local UITheme = require("./UITheme")
local W = require("./Widgets")
local UICtx = require("./UICtx")
local PlayerCard = require("./PlayerCard")
local Signal = UITheme.core("Signal")

local RoomCards = W.class(W.Control)

local F_HEAD = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
local AMBER = Color3.fromRGB(240, 194, 104)
local make = UICtx.make

function RoomCards.new(c: any)
	local self = setmetatable({}, RoomCards.__mt)
	W.Control._init(self)
	self.ctx = c
	self.edit = Signal.new()
	self.pick = Signal.new()
	self._room = {}
	self._names = {}
	self._cards = {}
	self:set_mouse_filter(W.MOUSE_IGNORE)
	local crown = make("ImageLabel", { BackgroundTransparency = 1, Image = UITheme.icon("crown") or "", ImageColor3 = AMBER, ZIndex = 2 }, self.gui)
	self._crown = crown
	self:_part(crown, "ImageTransparency", 1)
	local function head(text: string, color: Color3): TextLabel
		local l = make("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = F_HEAD,
			Text = Tr(text),
			TextColor3 = color,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 2,
		}, self.gui)
		self:_part(l, "TextTransparency", 1)
		return l
	end
	self._top_l = head("TOP 3 COMMANDERS HERE", AMBER)
	self._top = {}
	for i = 1, 3 do
		self._top[i] = PlayerCard.raw(self, self.gui, 2)
		self:_hit(self._top[i])
	end
	-- la lista
	self._box = make("Frame", { BackgroundColor3 = Color3.fromRGB(11, 18, 24), BorderSizePixel = 0, ZIndex = 1 }, self.gui)
	self:_part(self._box, "BackgroundTransparency", 0.86)
	make("UICorner", { CornerRadius = UDim.new(0, 2) }, self._box)
	local st = make("UIStroke", { Color = Color3.fromRGB(126, 146, 162) }, self._box)
	self:_part(st, "Transparency", 0.45)
	self._list_l = head("PLAYERS", Color3.fromRGB(240, 243, 246))
	self._sf = make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = AMBER,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 2,
	}, self.gui)
	self:_part(self._sf, "ScrollBarImageTransparency", 0.7)
	return self
end

--- Tocar una ficha: la propia abre "Tu ficha"; por equipos, la de otro lo elige (otra vez: lo quita).
function RoomCards._hit(self, c: any)
	local hit = make("TextButton", { BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 9 }, c.frame)
	hit.Activated:Connect(function()
		local d = c.data
		if d.me then
			self.edit:Fire()
		elseif self._picking and (tonumber(d.uid) or 0) > 0 then
			self.pick:Fire(if self._want == d.uid then false else d.uid)
		end
	end)
end

local INK = Color3.fromRGB(24, 20, 14)
local GREEN = Color3.fromRGB(122, 201, 118)
local BLUE = Color3.fromRGB(122, 184, 232)
local DARK = Color3.fromRGB(38, 52, 66)
local PALE = Color3.fromRGB(214, 223, 232)

--- Con quién quiere ir el de la ficha `e`, visto por el jugador `me` (que quiere ir con self._want).
function RoomCards._badge_of(self, e: any, me: number, names: { [number]: string }): any
	if not self._picking then
		return nil
	end
	local mine = self._want
	if e.uid ~= me and mine == e.uid then
		return if e.want == me
			then { text = Tr("TOGETHER"), color = GREEN, ink = INK, mark = true }
			else { text = Tr("YOUR PICK"), color = AMBER, ink = INK, mark = true }
	end
	local want = if e.uid == me then mine else e.want
	if want == "any" then
		return { text = Tr("RANDOM"), color = DARK, ink = PALE }
	elseif want == me and e.uid ~= me then
		return { text = Tr("PICKED YOU"), color = BLUE, ink = INK, mark = true }
	elseif type(want) == "number" and names[want] ~= nil then
		local nm = names[want]
		return { text = "+ " .. (if #nm > 14 then string.sub(nm, 1, utf8.offset(nm, 13) and utf8.offset(nm, 13) - 1 or 12) .. "…" else nm), color = DARK, ink = PALE }
	end
	return nil
end

--- Las fichas de la sala, de mejor a peor (server/MatchServer._room_list).
function RoomCards.set_room(self, list: any)
	self._room = if type(list) == "table" then list else {}
	self._dirty = true
end

--- Los nombres de la sala (Session.lobby.players): quien aún no tiene ficha sale con una lisa.
function RoomCards.set_info(self, players: { any }, n: number, max: number, picking: boolean?, want: any, faces: { [string]: number }?)
	self._faces = faces or {}
	if self._picking ~= (picking == true) or self._want ~= want then
		self._picking = picking == true
		self._want = want
		self._dirty = true
	end
	local key = table.concat(players, "|")
	if key ~= self._names_key then
		self._names_key = key
		self._names = players
		self._dirty = true
	end
	self._list_l.Text = Tr("PLAYERS") .. "  " .. (if max > 0 then n .. " / " .. max else tostring(n))
		.. (if self._picking then "  ·  " .. Tr("CHOOSE WHO YOU PLAY WITH") else "")
	if self._dirty and self._lw ~= nil then
		self:_fill()
	end
end

function RoomCards._fill(self)
	self._dirty = false
	local me = game:GetService("Players").LocalPlayer.UserId
	local all = {}
	local names_of: { [number]: string } = {}
	for _, e in self._room do
		names_of[e.uid] = tostring(e.name)
	end
	local count: { [string]: number } = {}
	for i, e in self._room do
		local d = table.clone(e)
		d.me = e.uid == me
		d.badge = self:_badge_of(e, me, names_of)
		all[i] = d
		count[tostring(e.name)] = (count[tostring(e.name)] or 0) + 1
	end
	for i = 1, 3 do
		local e = self._room[i]
		local d = if e ~= nil then table.clone(e) else { empty = true }
		d.place = i
		if e ~= nil then
			d.me = e.uid == me
			-- (en móvil estas fichas son pequeñas y la marca taparía el título: está en la lista)
			d.badge = if self.ctx.compact then nil else self:_badge_of(e, me, names_of)
		end
		self._top[i]:set(d)
	end
	for _, name in self._names do
		local k = tostring(name)
		if (count[k] or 0) > 0 then
			count[k] -= 1
		else
			table.insert(all, { name = k, uid = self._faces[k] or 0, plain = true })
		end
	end
	for i, d in all do
		local c = self._cards[i]
		if c == nil then
			c = PlayerCard.raw(self, self._sf, 2)
			self._cards[i] = c
			self:_hit(c)
		end
		c:set(d)
	end
	for i = #self._cards, #all + 1, -1 do
		self._cards[i]:destroy()
		self._cards[i] = nil
	end
	self:_place_list()
end

function RoomCards._place_list(self)
	local s = UITheme.scale
	local gap = math.floor(8 * s)
	local w = self._lw - math.floor(10 * s)
	local cols = if w >= 640 * s then 2 else 1
	local cw = math.floor((w - gap * (cols - 1) - gap) / cols)
	local ch = math.floor(math.clamp(cw / 5.4, 46 * s, (if self.ctx.compact then 58 else 78) * s))
	local edge = math.floor(gap / 2)
	for i, c in self._cards do
		c.frame.Position = UDim2.fromOffset(edge + ((i - 1) % cols) * (cw + gap), edge + ((i - 1) // cols) * (ch + gap))
		c:render(cw, ch)
	end
	self._sf.CanvasSize = UDim2.fromOffset(0, math.ceil(#self._cards / cols) * (ch + gap) + edge)
end

function RoomCards.place(self, x: number, y: number, w: number, h: number)
	local s = UITheme.scale
	local key = table.concat({ x, y, w, h, s }, ",")
	if key == self._place_key then
		return
	end
	self._place_key = key
	self:set_anchors(0, 0, 0, 0)
	self:set_offsets(x, y, x + w, y + h)
	local compact = self.ctx.compact
	w, h = math.floor(w * s), math.floor(h * s)
	local hs = math.floor((if compact then 13 else 21) * s)
	local gap = math.floor((if compact then 6 else 14) * s)
	self._crown.Size = UDim2.fromOffset(hs, hs)
	self._crown.Position = UDim2.fromOffset(0, math.floor(hs * 0.2))
	self._top_l.TextSize = hs
	self._top_l.Position = UDim2.fromOffset(math.floor(hs * 1.4), 0)
	self._top_l.Size = UDim2.fromOffset(w, math.floor(hs * 1.4))
	-- el podio: el primero en medio y más grande
	local y0 = math.floor(hs * 1.4 + gap * 0.7)
	local w1 = math.floor((w - gap * 2) * (if compact then 0.36 else 0.38))
	local w2 = math.floor((w - gap * 2 - w1) / 2)
	local aspect = if compact then 2.7 else 3.5
	local h1 = math.floor(math.min(w1 / aspect, 128 * s, h * 0.24))
	local h2 = math.floor(h1 * w2 / w1)
	for i, r in {
		{ w2 + gap, 0, w1, h1 },
		{ 0, h1 - h2, w2, h2 },
		{ w2 + w1 + gap * 2, h1 - h2, w2, h2 },
	} do
		self._top[i].frame.Position = UDim2.fromOffset(r[1], y0 + r[2])
		self._top[i]:render(r[3], r[4])
	end
	local ly = y0 + h1 + gap
	local pad = math.floor((if compact then 6 else 12) * s)
	self._box.Position = UDim2.fromOffset(0, ly)
	self._box.Size = UDim2.fromOffset(w, math.max(0, h - ly))
	local ls = math.floor((if compact then 12 else 17) * s)
	self._list_l.TextSize = ls
	self._list_l.Position = UDim2.fromOffset(pad, ly + math.floor(pad * 0.6))
	self._list_l.Size = UDim2.fromOffset(w - pad * 2, math.floor(ls * 1.4))
	local sy = ly + math.floor(pad * 1.1 + ls * 1.4)
	self._sf.Position = UDim2.fromOffset(pad, sy)
	self._sf.Size = UDim2.fromOffset(w - pad * 2, math.max(0, h - sy - math.floor(pad * 0.7)))
	self._lw = w - pad * 2
	self:_fill()
end

return RoomCards
