--!nonstrict
-- La sala de amigos (Online > CON AMIGOS y AMIGOS en la barra): un hueco por jugador del grupo
-- (server/Party, hasta 8) con su avatar, invitar en los huecos libres, y lo que elige el líder: partida
-- pública (juntos contra más gente) o privada (unos contra otros), modo, jugadores por equipo y mapa.
-- Los demás ven lo elegido (Party.set_room). El mapa es el de Online (TitleScreen.online_map).
--   FriendsRoom.new(title) · set_open(on) · refresh() · apply_layout()

local Players = game:GetService("Players")
local UITheme = require("./UITheme")
local W = require("./Widgets")
local GlassPanel = require("./GlassPanel")
local LobbyMenu = require("./LobbyMenu") :: any
local UIMaps = require("./UIMaps")

local FriendsRoom = W.class(W.Control)

FriendsRoom.SLOTS = 8
FriendsRoom.COLUMNS = 4
FriendsRoom.SIZES = { 2, 3, 5, 10, 15 }

local function chip(text: string, fn: () -> ()): any
	local b = UITheme.button(text, "ChipButton", "", 36.0)
	b.toggle_mode = true
	LobbyMenu.square(b, "chip")
	b:set_font_size(12)
	b.size_flags_horizontal = W.EXPAND_FILL
	b.pressed:Connect(fn)
	return b
end

function FriendsRoom.new(t: any)
	local self = setmetatable({}, FriendsRoom.__mt)
	W.Control._init(self)
	local T = UITheme
	self.t = t
	self.ctx = t.ctx
	self.is_open = false
	self._sig_now = ""
	self:set_mouse_filter(W.MOUSE_IGNORE)
	self:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	local p = GlassPanel.new(20.0, 16.0, 2, true, 28)
	self._panel = p
	LobbyMenu.glass(p)
	self:add_child(p)
	local v = T.vbox(12)
	self._v = v
	p:add_child(v)
	local head = LobbyMenu.header(t, "SALA DE AMIGOS")
	v:add_child(head)

	local body = T.hbox(20)
	self._body = body
	v:add_child(body)
	-- los huecos
	local left = T.vbox(8)
	self._rows = {}
	for i = 1, math.ceil(FriendsRoom.SLOTS / FriendsRoom.COLUMNS) do
		self._rows[i] = T.hbox(8)
		left:add_child(self._rows[i])
	end
	self._hint = T.label("", 12, 500, T.TEXT_2)
	self._hint:set_autowrap(true)
	left:add_child(self._hint)
	body:add_child(left)

	-- lo que se elige
	local r = T.vbox(8)
	r.size_flags_horizontal = W.EXPAND_FILL
	self._right = r
	body:add_child(r)
	self._invites = T.vbox(6)
	r:add_child(self._invites)
	local function row(list: { any }): any
		local h = T.hbox(8)
		for _, b in list do
			h:add_child(b)
		end
		r:add_child(h)
		return h
	end
	self._public = chip("Pública", function()
		self:_choose({ private = false })
	end)
	self._private = chip("Privada", function()
		self:_choose({ private = true })
	end)
	row({ self._public, self._private })
	self._ffa = chip("Contra todos", function()
		self:_choose({ size = 0 })
	end)
	self._teams = chip("Por equipos", function()
		self:_choose({ size = t:prov_size() })
	end)
	self._countries = chip("Por países", function()
		self:_choose({ size = -1 })
	end)
	row({ self._ffa, self._teams, self._countries })
	self._sizes = {}
	local list = {}
	for _, n in FriendsRoom.SIZES do
		local b = chip(tostring(n), function()
			if not self:_locked() then
				self.ctx:set_setting("prov_size", n)
			end
			self:_choose({ size = n })
		end)
		self._sizes[n] = b
		table.insert(list, b)
	end
	self._size_caption = T.caption("Jugadores por equipo")
	r:add_child(self._size_caption)
	self._size_row = row(list)
	local mb = T.button("", "GlassButton", "globe", 40.0)
	mb.alignment = W.ALIGN_LEFT
	mb:set_font_size(13)
	LobbyMenu.square(mb, "card")
	mb.pressed:Connect(function()
		t.pick_online_map:Fire("room")
	end)
	LobbyMenu.dropdown(mb)
	self._map = mb
	r:add_child(mb)
	self._desc = T.label("", 12, 500, T.TEXT_2)
	self._desc:set_autowrap(true)
	r:add_child(self._desc)
	local play = T.button("JUGAR", "PrimaryButton", "play", 50.0)
	play:set_font_size(17)
	LobbyMenu.square(play, "main")
	play.pressed:Connect(function()
		self:_play()
	end)
	self._go = play
	r:add_child(play)
	local leave = T.button("Salir de la sala", "GlassButton", "exit", 36.0)
	leave:set_font_size(12)
	LobbyMenu.square(leave, "card")
	leave.pressed:Connect(function()
		t.party_action:Fire("leave")
	end)
	self._leave = leave
	r:add_child(leave)
	self:set_visible(false)
	return self
end

--- Lo elegido: { private, size (0: todos contra todos, -1: por países), map }. Un invitado ve lo del líder.
function FriendsRoom.choice(self): { [string]: any }
	local st = self.t._party.state
	if self.t._in_party and not self.t._party_leader then
		local r = if type(st) == "table" and type(st.room) == "table" then st.room else {}
		return { private = r.private == true, size = tonumber(r.size) or 0, map = r.map }
	end
	local size = tonumber(self.ctx:setting("room_size", 0)) or 0
	return {
		private = self.ctx:setting("room_private", false) == true,
		size = if size == -1 or table.find(FriendsRoom.SIZES, size) ~= nil then size else 0,
		map = self.t:online_map(),
	}
end

function FriendsRoom._locked(self): boolean
	return self.t._public.state ~= "idle" or (self.t._in_party and not self.t._party_leader) == true
end

function FriendsRoom._choose(self, set: { [string]: any })
	if not self:_locked() then
		if set.private ~= nil then
			self.ctx:set_setting("room_private", set.private)
		end
		if set.size ~= nil then
			self.ctx:set_setting("room_size", set.size)
		end
		self.ctx:sfx("click")
	end
	self:refresh()
end

function FriendsRoom._play(self)
	local t = self.t
	local pub = t._public
	if pub.state == "line" then
		t.leave_line:Fire()
		return
	end
	if self:_locked() then
		return
	end
	local c = self:choice()
	local mode = if c.private
		then (if c.size > 0 then "priv" .. c.size elseif c.size < 0 then "privc" else "priv")
		else (if c.size > 0 then "prov" .. c.size elseif c.size < 0 then "country" else "ffa")
	t:ask(mode, c.map)
end

local function clear(box: any)
	for _, ch in ipairs(box:get_children()) do
		box:remove_child(ch)
		ch:queue_free()
	end
end

--- Un hueco: el jugador `m` (nil: libre, con el botón de invitar).
function FriendsRoom._slot(self, m: any, can_kick: boolean): any
	local T = UITheme
	local compact = self.ctx.compact
	local w, h = self._slot_w, self._slot_h
	local box = W.Control.new()
	box:set_min_size(Vector2.new(w, h))
	box:set_mouse_filter(W.MOUSE_IGNORE)
	if m == nil then
		local b = T.button("INVITAR", "GlassButton", "", h)
		LobbyMenu.square(b, "card")
		b:set_font_size(if compact then 10 else 12)
		b:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
		b.pressed:Connect(function()
			self.t._party:open_list()
		end)
		box:add_child(b)
		return box
	end
	local bg = W.Panel.new()
	bg:set_mouse_filter(W.MOUSE_IGNORE)
	bg:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	bg:add_theme_stylebox_override(
		"panel",
		T.flat(T.c(LobbyMenu.AMBER, 0.08), 2, T.c(LobbyMenu.AMBER, if m.leader then 0.7 else 0.3), 1, 0.0, 0.0)
	)
	box:add_child(bg)
	local name_h = if compact then 18.0 else 24.0
	local face = W.Control.new()
	face:set_mouse_filter(W.MOUSE_IGNORE)
	face:set_anchors(0, 0, 1, 1)
	face:set_offsets(4, 4, -4, -(name_h * (if m.leader then 1.7 else 1.0)) - 4)
	local img = Instance.new("ImageLabel")
	img.Name = "Avatar"
	img.BackgroundTransparency = 1
	img.ScaleType = Enum.ScaleType.Fit
	img.Size = UDim2.fromScale(1, 1)
	img.Image = string.format("rbxthumb://type=AvatarBust&id=%d&w=150&h=150", tonumber(m.uid) or 0)
	img.ZIndex = 20
	img.Parent = face.gui
	face:_part(img, "ImageTransparency", 1.0)
	box:add_child(face)
	local nm = T.label(tostring(m.name), if compact then 11 else 13, 700, T.TEXT)
	nm:set_alignment(W.ALIGN_CENTER)
	nm.text_overrun_behavior = W.OVERRUN_ELLIPSIS
	nm.clip_text = true
	nm:set_anchors(0, 1, 1, 1)
	local up = if m.leader then name_h * 0.7 else 0.0
	nm:set_offsets(4, -name_h - up - 2, -4, -up - 2)
	box:add_child(nm)
	if m.leader then
		local l = T.label("LÍDER", if compact then 9 else 10, 800, LobbyMenu.AMBER, 1)
		l:set_alignment(W.ALIGN_CENTER)
		l:set_anchors(0, 1, 1, 1)
		l:set_offsets(4, -name_h * 0.7 - 4, -4, -4)
		box:add_child(l)
	end
	if can_kick then
		local k = T.button("", "GhostButton", "close", 28.0)
		k.expand_icon = true
		k.icon_alignment = W.ALIGN_CENTER
		k:add_theme_constant_override("icon_max_width", 10)
		local ks = T.tap(28, 40)
		k:set_min_size(Vector2.new(ks, ks))
		k:set_anchors(1, 0, 1, 0)
		k:set_offsets(-ks - 2, 2, -2, ks + 2)
		k.pressed:Connect(function()
			self.t.party_action:Fire("kick", m.uid)
		end)
		box:add_child(k)
	end
	return box
end

function FriendsRoom._refresh_people(self)
	local t = self.t
	local st = if type(t._party.state) == "table" then t._party.state else {}
	local members = if type(st.members) == "table" and #st.members >= 2 then st.members else nil
	if members == nil then
		local me = Players.LocalPlayer
		members = { { uid = me.UserId, name = if me.DisplayName ~= "" then me.DisplayName else me.Name, leader = true } }
	end
	local invites = if type(st.invites) == "table" then st.invites else {}
	self.count = #members
	local kick = t._in_party and t._party_leader
	-- (solo se rehace si algo ha cambiado)
	local sig = { tostring(self._slot_w), tostring(self._slot_h), tostring(kick) }
	for _, m in members do
		table.insert(sig, string.format("%s%s%s", tostring(m.uid), tostring(m.name), tostring(m.leader)))
	end
	for _, i in invites do
		table.insert(sig, "i" .. tostring(i.uid))
	end
	local s = table.concat(sig, "|")
	if s == self._sig_now then
		return
	end
	self._sig_now = s
	for i, row in self._rows do
		clear(row)
		for c = 1, FriendsRoom.COLUMNS do
			local m = members[(i - 1) * FriendsRoom.COLUMNS + c]
			row:add_child(self:_slot(m, kick == true and m ~= nil and not m.leader))
		end
	end
	clear(self._invites)
	for _, inv in invites do
		local h = UITheme.hbox(6)
		local who = UITheme.label(tostring(inv.name) .. " te ha invitado", 12, 600, LobbyMenu.AMBER)
		who.text_overrun_behavior = W.OVERRUN_ELLIPSIS
		who.clip_text = true
		who.size_flags_horizontal = W.EXPAND_FILL
		who.size_flags_vertical = W.SHRINK_CENTER
		h:add_child(who)
		local yes = UITheme.button("UNIRSE", "PrimaryButton", "", 32.0)
		yes:set_font_size(12)
		LobbyMenu.square(yes, "main")
		yes.pressed:Connect(function()
			t.party_action:Fire("accept", inv.uid)
		end)
		h:add_child(yes)
		local no = UITheme.button("NO", "GhostButton", "", 32.0)
		no:set_font_size(12)
		no.pressed:Connect(function()
			t.party_action:Fire("decline", inv.uid)
		end)
		h:add_child(no)
		self._invites:add_child(h)
	end
	self._invites:set_visible(#invites > 0)
end

--- Lo que ve todo el grupo: el líder manda lo elegido cuando cambia.
function FriendsRoom._share(self, c: { [string]: any })
	local t = self.t
	if not (t._in_party and t._party_leader) then
		self._shared = nil
		return
	end
	local st = t._party.state
	local key = string.format("%s/%d/%s/%d", tostring(c.private), c.size, tostring(c.map), if st then #st.members else 0)
	if self._shared ~= key then
		self._shared = key
		t.party_action:Fire("room", { private = c.private, size = c.size, map = c.map })
	end
end

function FriendsRoom.refresh(self)
	local t = self.t
	local c = self:choice()
	self:_share(c)
	if not self.is_open then
		return
	end
	self:_refresh_people()
	local compact = self.ctx.compact
	local locked = self:_locked()
	local follower = t._in_party and not t._party_leader
	self._public:set_pressed_no_signal(not c.private)
	self._private:set_pressed_no_signal(c.private)
	self._ffa:set_pressed_no_signal(c.size == 0)
	self._teams:set_pressed_no_signal(c.size > 0)
	self._countries:set_pressed_no_signal(c.size < 0)
	-- (lo elegido solo se distingue con el botón activo: a un invitado se le apaga lo no elegido)
	for b, on in { [self._public] = not c.private, [self._private] = c.private, [self._ffa] = c.size == 0, [self._teams] = c.size > 0, [self._countries] = c.size < 0, [self._map] = false } do
		b:set_disabled(locked and not on)
	end
	self._size_row:set_visible(c.size > 0)
	self._size_caption:set_visible(c.size > 0 and not compact)
	for n, b in self._sizes do
		b:set_pressed_no_signal(n == c.size)
		b:set_disabled(locked and n ~= c.size)
	end
	self._map:set_text("Mapa:  " .. LobbyMenu.map_name(c.map or UIMaps.RANDOM))
	local text
	if c.size < 0 then
		text = if c.private
			then "Solo tu sala: cada uno elige un país y la IA lleva los demás."
			else "Entráis juntos y cada uno elige un país. La IA lleva los que queden libres."
	elseif c.private then
		text = if c.size == 0
			then "Solo tu sala: unos contra otros, con las naciones de la IA."
			elseif compact then "Antes de empezar eliges con quién vas."
			else "Solo tu sala: antes de empezar eliges con quién vas; los bots llenan los huecos."
	elseif c.size == 0 then
		text = "Entráis juntos en una partida con más gente, cada uno por su cuenta."
	elseif self.count > c.size then
		text = "Sois más de los que caben en un equipo: antes de empezar elegís con quién va cada uno."
	else
		text = "Vais en el mismo equipo contra otros equipos."
	end
	self._desc:set_text(text)
	self._hint:set_visible(not compact)
	self._hint:set_text(
		if follower then "El líder de la sala elige la partida." else "Pulsa un hueco libre para invitar a un amigo."
	)
	local pub = t._public
	self._go:set_text(
		if pub.state == "line" then "SALIR DE LA COLA"
			elseif pub.state == "joining" then "Buscando sitio…"
			elseif pub.state == "going" then "Entrando…"
			elseif follower then "ESPERANDO AL LÍDER"
			else "JUGAR"
	)
	self._go:set_disabled(follower == true or pub.state == "joining" or pub.state == "going")
	self._leave:set_visible(t._in_party == true and pub.state == "idle")
	self:_place()
end

function FriendsRoom._place(self)
	local p = self._panel
	local clr = self.ctx:clear_rect()
	local h = p:get_combined_minimum_size().Y
	local x = math.floor((clr.Min.X + clr.Max.X - self._w) * 0.5)
	local y = math.floor(math.max(clr.Min.Y + 4.0, (clr.Min.Y + clr.Max.Y - h) * 0.5))
	if self._x == x and self._y == y and self._h == h then
		return
	end
	self._x, self._y, self._h = x, y, h
	p:set_anchors(0, 0, 0, 0)
	p.grow_horizontal = W.GROW_END
	p.grow_vertical = W.GROW_END
	p:set_offsets(x, y, x, y)
	p:reset_size()
end

function FriendsRoom.apply_layout(self)
	local ctx = self.ctx
	if ctx.vp == nil then
		return
	end
	local compact = ctx.compact
	local clr = ctx:clear_rect()
	self._w = math.min(clr.Max.X - clr.Min.X - 24.0, 960.0)
	local pad = if compact then 12.0 else 22.0
	local gap = if compact then 6.0 else 8.0
	local right = if compact then math.max(250.0, self._w * 0.42) else math.max(300.0, self._w * 0.36)
	local body_gap = if compact then 12.0 else 22.0
	local left = self._w - pad * 2.0 - body_gap - right
	self._slot_w = math.floor((left - gap * (FriendsRoom.COLUMNS - 1)) / FriendsRoom.COLUMNS)
	self._slot_h = if compact then math.clamp((clr.Max.Y - clr.Min.Y - 90.0) / 2.0, 84.0, 112.0) else 156.0
	self._panel:set_padding(pad, if compact then 8.0 else 16.0, pad, if compact then 10.0 else 20.0)
	self._panel:set_min_size(Vector2.new(self._w, 0))
	self._body:set_separation(body_gap)
	self._v:set_separation(if compact then 6 else 14)
	self._right:set_separation(if compact then 5 else 10)
	self._right:set_min_size(Vector2.new(right, 0))
	self._desc:set_min_size(Vector2.new(right, 0))
	self._desc:set_font_size(if compact then 11 else 12)
	self._hint:set_min_size(Vector2.new(left, 0))
	for _, row in self._rows do
		row:set_separation(gap)
	end
	local ch = if compact then 34.0 else 40.0
	for _, b in { self._public, self._private, self._ffa, self._teams, self._countries, self._map } do
		b:set_min_size(Vector2.new(0, ch))
	end
	for _, b in { self._ffa, self._teams, self._countries } do
		b:set_font_size(if compact then 11 else 12)
	end
	for _, b in self._sizes do
		b:set_min_size(Vector2.new(0, ch))
	end
	self._go:set_min_size(Vector2.new(0, if compact then 42 else 54))
	self._leave:set_min_size(Vector2.new(0, if compact then 32 else 38))
	self._x = nil
	self:refresh()
end

function FriendsRoom.set_open(self, on: boolean)
	if self.is_open == on then
		return
	end
	self.is_open = on
	self:set_visible(on)
	if on then
		self:apply_layout()
		W.pop_in(self._panel, 0.0, 0.97, 0.22)
	else
		self.t._party:close_list()
	end
end

return FriendsRoom
