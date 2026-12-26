--!nonstrict
local Tr = (require("./Locale") :: any).t -- textos en el idioma del jugador
-- Port of scripts/ui/title_screen.gd (UITitleScreen)
-- Title screen over the live attract-mode globe: AIRFRONT wordmark, Play Solo with difficulty
-- chips, Multiplayer with live server status, How to Play, credits. Also shows the "joining
-- multiplayer" queue card while a match is being prepared.
--
-- Also defines GradientText (the wordmark / game-over headline): per-glyph Rubik Heavy with letter
-- spacing, the WORD_SHADER vertical gradient, the diagonal shine sweep and the fat drop shadow.
-- Roblox caps TextSize at 100, so glyphs render at a smaller TextSize under a UIScale.

local UITheme = require("./UITheme")
local W = require("./Widgets")
local GlassPanel = require("./GlassPanel")
local UIMaps = require("./UIMaps")
local UICtx = require("./UICtx")
local PartyPanel = require("./PartyPanel")
local FriendsRoom = require("./FriendsRoom")
local LobbyMenu = require("./LobbyMenu")
local RankBadge = require("./RankBadge")
local PlayerCard = require("./PlayerCard")
local RoomCards = require("./RoomCards")
local Signal = UITheme.core("Signal")

local TitleScreen = W.class(W.Control)

-- =============================================================================================
-- GradientText
-- =============================================================================================

local GradientText = W.class(W.Control)
TitleScreen.GradientText = GradientText
--- The original's desktop top-left reserve for the wordmark (Airship chat panel; ui_layout_probe.gd).
TitleScreen.DESKTOP_WORD_RESERVE = 440.0
--- The wordmark is at most this share of the screen's width: the width the old name had ("ROWORLD",
--- since 2026-10-25, is wider than "ROFRONT" and reached under the Arsenal and crate buttons, top right).
TitleScreen.WORD_MAX_W = 0.35
--- The credits line under the dock (desktop, phones). It points at the help window by its top-bar name
--- (2026-10-25: "See Help & Credits" instead of "see How to play"; 2026-10-26: no map credit, the World
--- map is RoWorld's own, made from public-domain data).
TitleScreen.CREDITS = "© OpenFront and Contributors  ·  Music by APM Music  ·  "
	.. "GNU AGPL v3, no warranty: See Help & Credits"
TitleScreen.CREDITS_SHORT = "© OpenFront and Contributors  ·  Music: APM Music  ·  GNU AGPL v3"

local SHINE_HALF = 70.0 -- smoothstep(0, 70, |x - sweep - (y - y0) * 0.35|)

function GradientText.new(text: string, px: number, weight: number?)
	local self = setmetatable({}, GradientText.__mt)
	W.Control._init(self)
	self:set_mouse_filter(W.MOUSE_IGNORE)
	self.text = Tr(text)
	self.px = px
	self.weight = weight or 900
	self.spacing = 0
	self.top_color = Color3.new(1, 1, 1)
	self.bottom_color = Color3.new(1.0, 0.8, 0.52)
	self.y0 = 0.0 -- gradient start (logical px from the top of the line)
	self.span = 100.0
	self.sweep = -10000.0 -- shine centre x (logical px), off by default
	self.shine = 0.4
	self.shadow = { color = Color3.new(0.0, 0.02, 0.08), alpha = 0.55, offset_y = 6, outline = 14 }
	local canvas = UICtx.canvas(self.gui, "Word")
	canvas.ZIndex = 1
	self._canvas = canvas
	local inner = UICtx.frame(canvas)
	inner.Name = "Inner"
	self._inner = inner
	self._inner_scale = UICtx.make("UIScale", { Scale = 1 }, inner)
	self._glyphs = {}
	self._ts = 1
	self:_rebuild()
	return self
end

--- Roblox TextSize used for the glyphs and the extra scale to reach the Godot font size.
function GradientText._sizes(self): (number, number)
	local want = self.px * UITheme.LINE_EM
	local ts = math.clamp(math.floor(want + 0.5), 1, 100)
	return ts, want / ts
end

function GradientText._rebuild(self)
	for _, g in ipairs(self._glyphs) do
		for _, inst in ipairs({ g.shadow, g.text, g.shine, g.shadow_stroke }) do
			self:_drop_part(inst)
		end
		g.shadow:Destroy()
		g.text:Destroy()
		g.shine:Destroy()
	end
	table.clear(self._glyphs)
	local ts = self:_sizes()
	self._ts = ts
	for _, cp in utf8.codes(self.text) do
		local ch = utf8.char(cp)
		local function lab(z: number): TextLabel
			return UICtx.make("TextLabel", {
				BackgroundTransparency = 1,
				Text = ch,
				FontFace = UITheme.font(self.weight),
				TextSize = ts,
				TextColor3 = Color3.new(1, 1, 1),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				ZIndex = z,
			}, self._inner)
		end
		local g = { ch = ch, shadow = lab(1), text = lab(2), shine = lab(3) }
		local sst = UICtx.make("UIStroke", { Thickness = 1, LineJoinMode = Enum.LineJoinMode.Round }, g.shadow)
		g.shadow_stroke = sst
		-- Register as parts so the node's modulate (fades) reaches them.
		self:_part(g.text, "TextTransparency", 1.0)
		self:_part(g.shine, "TextTransparency", 1.0)
		self:_part(g.shadow, "TextTransparency", self.shadow.alpha)
		self:_part(sst, "Transparency", self.shadow.alpha)
		g.grad = UICtx.make("UIGradient", { Rotation = 90 }, g.text)
		g.shine_grad = UICtx.make("UIGradient", {}, g.shine)
		table.insert(self._glyphs, g)
	end
	self:update_minimum_size()
	self:_redraw()
end

function GradientText.set_text(self, t: string)
	t = Tr(t)
	if t == self.text then
		return
	end
	self.text = t
	self:_rebuild()
end

function GradientText.set_px(self, px: number)
	if px == self.px then
		return
	end
	self.px = px
	local ts = self:_sizes()
	if ts ~= self._ts then
		self:_rebuild()
	else
		self:update_minimum_size()
		self:_redraw()
	end
end

function GradientText.set_colors(self, top: Color3, bottom: Color3)
	self.top_color = top
	self.bottom_color = bottom
	self:_redraw()
end

--- Glyph pen positions in logical px (kerning of the whole string, + spacing after each glyph).
function GradientText._pens(self): ({ number }, number)
	local ts, k = self:_sizes()
	local xs = {}
	local prefix = ""
	local n = 0
	for _, cp in utf8.codes(self.text) do
		n += 1
		table.insert(xs, UITheme.measure_px(prefix, ts, self.weight) * k + (n - 1) * self.spacing)
		prefix ..= utf8.char(cp)
	end
	local total = UITheme.measure_px(self.text, ts, self.weight) * k + n * self.spacing
	return xs, total
end

function GradientText._get_minimum_size(self): Vector2
	local _, total = self:_pens()
	return Vector2.new(math.ceil(total), self.px * UITheme.LINE_EM)
end

function GradientText._on_geometry(self)
	self:_redraw()
end

function GradientText._restyle(self)
	self:_redraw()
end

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

function GradientText._redraw(self)
	local canvas = self._canvas
	canvas.Size = UDim2.fromOffset(self.size.X, self.size.Y);
	(canvas:FindFirstChild("Scale") :: UIScale).Scale = UITheme.scale
	local ts, k = self:_sizes()
	self._inner_scale.Scale = k
	local line_h = self.px * UITheme.LINE_EM
	local xs, total = self:_pens()
	-- Centre the word horizontally in the node (Label HORIZONTAL_ALIGNMENT_CENTER).
	local x0 = math.floor((self.size.X - total) * 0.5 + 0.5)
	-- Vertical gradient from y0 to y0 + span (WORD_SHADER): keypoints in the glyph's own [0, 1].
	local a = clamp01(self.y0 / line_h)
	local b = clamp01((self.y0 + self.span) / line_h)
	if b <= a then
		b = math.min(1, a + 0.001)
	end
	local cseq = ColorSequence.new({
		ColorSequenceKeypoint.new(0, self.top_color),
		ColorSequenceKeypoint.new(a, self.top_color),
		ColorSequenceKeypoint.new(b, self.bottom_color),
		ColorSequenceKeypoint.new(1, self.bottom_color),
	})
	local sh = self.shadow
	for i, g in ipairs(self._glyphs) do
		local gx = x0 + xs[i]
		local next_x = if i < #self._glyphs then x0 + xs[i + 1] - self.spacing else x0 + total - self.spacing
		local gw = math.max(1, next_x - gx)
		-- Inner units: logical / k.
		local ix, iw, ih = gx / k, gw / k + ts * 0.3, ts
		for _, lab in ipairs({ g.text, g.shadow, g.shine }) do
			lab.Position = UDim2.fromOffset(ix, 0)
			lab.Size = UDim2.fromOffset(iw, ih)
		end
		g.grad.Color = cseq
		-- Shadow: offset down, expanded by an outline (Godot shadow_outline_size).
		g.shadow.Position = UDim2.fromOffset(ix, sh.offset_y / k)
		g.shadow.TextColor3 = sh.color
		self:_part(g.shadow, "TextTransparency", sh.alpha)
		g.shadow_stroke.Color = sh.color
		g.shadow_stroke.Thickness = math.max(0, sh.outline * 0.5 / k)
		self:_part(g.shadow_stroke, "Transparency", sh.alpha)
		-- Shine band: + shine * (1 - smoothstep(0, 70, |x - sweep - (y - y0) * 0.35|)), drawn as a
		-- white copy whose transparency gradient is that band in this glyph's box (rotated by the
		-- 0.35 shear converted to the box's aspect).
		local rel = self.sweep - gx -- band centre at the glyph's y0 row, in glyph logical px
		if rel < -SHINE_HALF - gw - line_h or rel > gw + SHINE_HALF + line_h then
			g.shine.Visible = false
		else
			g.shine.Visible = true
			local W_px, H_px = iw * k, ih * k
			-- isolines x - 0.35 y = c  ->  gradient axis along (1, -0.35) in px; in UV space the
			-- direction becomes (1 / W, -0.35 / H) scaled by the box: angle = atan2(-0.35 H, W)...
			local ang = math.deg(math.atan2(-0.35 * H_px, W_px))
			g.shine_grad.Rotation = ang
			-- Distance along the gradient axis per unit t: project the box onto the axis.
			local c, s = math.cos(math.rad(ang)), math.sin(math.rad(ang))
			local L = math.abs(W_px * c) + math.abs(H_px * s) -- px spanned by t = 0..1
			local half_t = SHINE_HALF / math.max(L, 1) * math.sqrt(1 + 0.35 * 0.35)
			-- centre of the band: pixel (rel + y0*0.35 ... ) -> t of the band line through (rel, y0)
			local px_c = rel + 0.35 * self.y0
			local tc = 0.5 + ((px_c - W_px * 0.5) * c + (0 - H_px * 0.5) * s) / L
			local pts = {}
			local function kp(t: number, v: number)
				if t > 0.0005 and t < 0.9995 then
					table.insert(pts, NumberSequenceKeypoint.new(t, v))
				end
			end
			table.insert(pts, NumberSequenceKeypoint.new(0, 1))
			for j = -4, 4 do
				local d = j / 4 -- -1..1 of the half width
				local sm = 1
					- (function(x)
						local u = clamp01(x)
						return u * u * (3 - 2 * u)
					end)(math.abs(d))
				kp(tc + d * half_t, 1 - self.shine * sm)
			end
			table.insert(pts, NumberSequenceKeypoint.new(1, 1))
			table.sort(pts, function(p, q)
				return p.Time < q.Time
			end)
			-- NumberSequence needs strictly increasing times.
			local clean = {}
			local last = -1
			for _, p in ipairs(pts) do
				if p.Time > last + 1e-4 then
					table.insert(clean, p)
					last = p.Time
				end
			end
			if clean[#clean].Time < 1 then
				table.insert(clean, NumberSequenceKeypoint.new(1, 1))
			end
			g.shine_grad.Transparency = NumberSequence.new(clean)
		end
	end
end

-- =============================================================================================
-- Title screen
-- =============================================================================================

--- A lobby card goes when its countdown here reaches this (the server closes joins at
--- LobbyRules.JOIN_CLOSE_S = 6 s; the card's whole seconds round up).
TitleScreen.JOIN_CLOSE_S = 5
TitleScreen.DIFFS = LobbyMenu.DIFFS
TitleScreen.DIFF_BLURB = {
	[0] = "IA suave: crece despacio y te deja tranquilo al principio.",
	"Pelea justa: las naciones respetan una breve paz inicial.",
	"IA agresiva: crece rápido y va a por ti desde el principio.",
}

local INK = Color3.new(0.01, 0.015, 0.05)

--- string.upper con las tildes del español.
local ACCENTS = { ["á"] = "Á", ["é"] = "É", ["í"] = "Í", ["ó"] = "Ó", ["ú"] = "Ú", ["ñ"] = "Ñ" }
local function utf8_upper(s: string): string
	for a, b in ACCENTS do
		s = string.gsub(s, a, b)
	end
	return string.upper(s)
end

--- Full-rect image node (radial gradient textures), alpha follows modulate.
local function image_node(image: string, color: Color3?, alpha: number?)
	local g = Instance.new("ImageLabel")
	g.BackgroundTransparency = 1
	g.BorderSizePixel = 0
	g.ScaleType = Enum.ScaleType.Stretch
	g.Image = image or ""
	g.ImageColor3 = color or Color3.new(1, 1, 1)
	local n = W.wrap(g)
	n:set_mouse_filter(W.MOUSE_IGNORE)
	n:_part(g, "ImageTransparency", alpha or 1.0)
	return n
end

--- Full-rect vertical gradient node: colour c, alpha keypoints {t, a}.
local function vgrad_node(c: Color3, keys: { { number } })
	local g = Instance.new("Frame")
	g.BorderSizePixel = 0
	g.BackgroundColor3 = c
	local seq = {}
	for _, kpt in ipairs(keys) do
		table.insert(seq, NumberSequenceKeypoint.new(kpt[1], 1 - kpt[2]))
	end
	UICtx.make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(seq) }, g)
	local n = W.wrap(g)
	n:set_mouse_filter(W.MOUSE_IGNORE)
	n:_part(g, "BackgroundTransparency", 1.0)
	return n
end

--- Horizontal amber hairline fading to one side (tag lines).
local function tag_line(flip: boolean)
	local g = Instance.new("Frame")
	g.BorderSizePixel = 0
	g.BackgroundColor3 = UITheme.AMBER
	local seq = if flip
		then NumberSequence.new({ NumberSequenceKeypoint.new(0, 1 - 0.85), NumberSequenceKeypoint.new(1, 1) })
		else NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 1 - 0.85) })
	UICtx.make("UIGradient", { Transparency = seq }, g)
	local n = W.wrap(g)
	n:set_mouse_filter(W.MOUSE_IGNORE)
	n:_part(g, "BackgroundTransparency", 1.0)
	n:set_min_size(Vector2.new(72, 2))
	n.size_flags_vertical = W.SHRINK_CENTER
	return n
end

function TitleScreen.new(c: any)
	local self = setmetatable({}, TitleScreen.__mt)
	W.Control._init(self)
	self.ctx = c
	self.play_solo = Signal.new()
	--- the map button: UIRoot opens the map picker
	self.pick_map = Signal.new()
	--- el botón de mapa de Online
	self.pick_online_map = Signal.new()
	self.play_multi = Signal.new()
	self.show_help = Signal.new()
	self.leave_queue = Signal.new()
	--- the waiting room's vote-to-start toggle
	self.vote_start = Signal.new()
	self.team_pick = Signal.new()
	--- (lobby_id) a public lobby card was clicked
	self.join_lobby = Signal.new()
	--- (mode) Quick Play: a seat in the soonest public match of that kind ("ffa" | "team")
	self.join_public = Signal.new()
	--- Quick Play: leave the line
	self.leave_line = Signal.new()
	--- la barra del lobby: UIRoot abre la Tienda, las Cajas o el Arsenal
	self.open_store = Signal.new()
	self.open_crates = Signal.new()
	--- la ficha propia (lobby y sala de espera): UIRoot abre UI/CardEditor
	self.open_card = Signal.new()
	self.open_arsenal = Signal.new()
	--- la recompensa diaria, y las ofertas ("starter" | "vip" | "club": UI/Offers)
	self.open_daily = Signal.new()
	self.open_offer = Signal.new()
	--- (action, user_id?) the party panel (Session.party_action)
	self.party_action = Signal.new()
	self.difficulty =
		math.clamp(tonumber(c:setting("difficulty", UICtx.DEFAULT_DIFFICULTY)) or UICtx.DEFAULT_DIFFICULTY, 0, 2)
	self._lobby = {}
	self._lobby_msec = 0
	self._lobbies = nil :: { any }?
	self._lobbies_msec = 0
	self._joining = nil :: string?
	self._joining_msec = 0
	--- the kinds of public match the hub offers (nil: not said yet)
	self._kinds = nil :: { string }?
	--- Quick Play (Session.public): asking / in line / on the way, and since when (UICtx.msec)
	self._public = { state = "idle" } :: { [string]: any }
	self._public_msec = 0
	self._public_since = 0
	--- the map asked for with it (nil: any)
	self._ask_map = nil :: string?
	self._accum = 0.0
	self._tick_sec = -1
	self._hide_tween = nil
	self._chips = {}
	self:set_mouse_filter(W.MOUSE_IGNORE)
	self:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	self:_build_backdrop()
	self:_build_dock()
	self:_build_queue()
	self:_build_solo_menu()
	-- credits: the copyright notice the code's licence asks to keep visible, APM Music'
	-- soundtrack (Orchestral Ambients) and the licence (2026-10-25: the full
	-- notices are in How to play, HelpOverlay.LEGAL); phones get the short line (apply_layout)
	self._credits = UITheme.label(
		TitleScreen.CREDITS,
		11,
		500,
		UITheme.c(UITheme.TEXT_3, 0.85),
		1
	)
	self._credits:set_alignment(W.ALIGN_CENTER)
	self:add_child(self._credits)
	LobbyMenu.build(self)
	-- la sala de amigos (bajo la lista de invitar del grupo)
	self._room = FriendsRoom.new(self)
	self:add_child(self._room)
	-- the party (team games on: staging only for now; hidden until the server sends one)
	self._party = PartyPanel.new(c)
	self._party.on_action = function(action: string, uid: number?)
		self.party_action:Fire(action, uid)
	end
	self:add_child(self._party)
	--- in a party, and whether this player leads it (only the leader picks a public match)
	self._in_party = false
	self._party_leader = true
	self:set_process(true)
	return self
end

--- The player's party (server/Party.state), or nil (parties are off).
function TitleScreen.set_party(self, st: any)
	self._party:set_state(st)
	local n = if type(st) == "table" and type(st.members) == "table" then #st.members else 0
	self._in_party = n >= 2
	self._party_leader = not self._in_party or st.leader == true
	local inv = if type(st) == "table" and type(st.invites) == "table" then #st.invites else 0
	local new_invite = inv > (self._invites_seen or 0)
	self._invites_seen = inv
	if new_invite and self._panel_open ~= "party" and not self.ctx:mp_waiting() then
		LobbyMenu.show(self, "party", true) -- (ha llegado una invitación)
	end
	self:_refresh_mp()
end

function TitleScreen._build_backdrop(self)
	local S = UICtx.shapes()
	self._vignette = image_node(S.title_vignette, INK, 1.0)
	self._vignette:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	self:add_child(self._vignette)
	self._bottom_shade = vgrad_node(INK, { { 0, 0.0 }, { 1, 0.7 } })
	self._bottom_shade:set_anchors(0, 0.6, 1, 1)
	self:add_child(self._bottom_shade)
	self._top_shade = vgrad_node(Color3.new(0.005, 0.01, 0.035), { { 0, 0.6 }, { 1, 0.0 } })
	self._top_shade:set_anchors(0, 0, 1, 0.22)
	self:add_child(self._top_shade)
	LobbyMenu.build_backdrop(self)
	self._fade = W.ColorRect.new(UITheme.rgba(0.005, 0.008, 0.03, 0.72))
	self._fade:set_mouse_filter(W.MOUSE_IGNORE)
	self._fade:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	self._fade:set_modulate_a(0.0)
	self:add_child(self._fade)
end

function TitleScreen._build_dock(self)
	local ctx = self.ctx
	self._dock = GlassPanel.new(20.0, 18.0, 18, true, 28)
	self:add_child(self._dock)
	local v = UITheme.vbox(12)
	self._dock_v = v
	self._dock:add_child(v)
	self._greet = UITheme.label("", 13, 500, UITheme.TEXT_2)
	self._greet:set_alignment(W.ALIGN_CENTER)

	v:add_child(LobbyMenu.header(self, "PARTIDAS ONLINE"))
	-- Provincias: jugadores por equipo (ajuste "prov_size"). En el móvil, un botón que va pasando
	-- tamaños junto a POR EQUIPOS; en el resto, una fila bajo las tarjetas.
	local sb = UITheme.button("", "GlassButton", "", 40.0)
	sb:set_font_size(12)
	LobbyMenu.square(sb, "card")
	sb.pressed:Connect(function()
		local i = table.find(TitleScreen.PROV_SIZES, self:prov_size()) or 0
		self:set_prov_size(TitleScreen.PROV_SIZES[i % #TitleScreen.PROV_SIZES + 1])
	end)
	sb:set_visible(false)
	self._prov_btn = sb

	-- the solo map (from the map list; UIRoot.set_map_name keeps the label current)
	local mb = UITheme.button("", "GlassButton", "globe", 42.0)
	mb.alignment = W.ALIGN_LEFT
	mb:set_font_size(14)
	LobbyMenu.square(mb, "card")
	mb.pressed:Connect(function()
		self.pick_map:Fire()
	end)
	LobbyMenu.dropdown(mb)
	self._map_btn = mb
	self:set_map_name("World")

	local dr = UITheme.hbox(8)
	self._diff_row = dr
	self._diff_caption = UITheme.caption("Dificultad")
	self._diff_caption.size_flags_vertical = W.SHRINK_CENTER
	self._diff_caption:set_min_size(Vector2.new(84, 0))
	dr:add_child(self._diff_caption)
	for i = 0, 2 do
		local chip = UITheme.button(TitleScreen.DIFFS[i], "ChipButton", "", 34.0)
		chip.toggle_mode = true
		LobbyMenu.square(chip, "chip")
		chip.size_flags_horizontal = W.EXPAND_FILL
		chip:set_pressed_no_signal(i == self.difficulty)
		chip.pressed:Connect(function()
			self:set_difficulty(i)
			ctx:set_setting("difficulty", i)
		end)
		table.insert(self._chips, chip)
		dr:add_child(chip)
	end
	self._diff_desc = UITheme.label("", 12, 500, UITheme.TEXT_2)
	self._diff_desc:set_alignment(W.ALIGN_CENTER)
	self._diff_desc:set_autowrap(true)
	self._diff_desc:set_min_size(Vector2.new(360, 0))
	self:_refresh_diff()
	-- JUGAR (a la sala en espera con más gente), ELEGIR MAPA (a la sala de ese mapa, nueva si no hay) y,
	-- en pequeño, los demás modos. Mientras no llega la lista de salas, la primera tarjeta enseña el
	-- estado del servidor.
	self._cards = {}
	for i in TitleScreen.CARDS do
		self._cards[i] = self:_lobby_card(i, if i == 1 then "hero" elseif i == 2 then "wide" else "small")
	end
	-- (la clasificatoria: la insignia del jugador en vez del icono)
	local rc = self._cards[6]
	rc.badge = RankBadge.new(28)
	rc.content:add_child(rc.badge)
	rc.content:move_child(rc.badge, 0)
	rc.icon:set_visible(false)
	local cv = UITheme.vbox(12)
	self._cards_v = cv
	v:add_child(cv)
	cv:add_child(self._cards[1].btn)
	cv:add_child(self._cards[2].btn)
	self._modes_l = UITheme.caption("Otros modos")
	cv:add_child(self._modes_l)
	local r1, r2 = UITheme.hbox(8), UITheme.hbox(8)
	r1:add_child(self._cards[3].btn)
	r1:add_child(sb)
	r1:add_child(self._cards[4].btn)
	r2:add_child(self._cards[5].btn)
	r2:add_child(self._cards[6].btn)
	cv:add_child(r1)
	cv:add_child(r2)
	self._mode_rows = { r1, r2 }
	local pr = UITheme.hbox(8)
	local pc = UITheme.caption("Jugadores por equipo")
	pc.size_flags_vertical = W.SHRINK_CENTER
	pr:add_child(pc)
	self._prov_chips = {}
	for _, n in TitleScreen.PROV_SIZES do
		local chip = UITheme.button(tostring(n), "ChipButton", "", 30.0)
		chip.toggle_mode = true
		LobbyMenu.square(chip, "chip")
		chip.size_flags_horizontal = W.EXPAND_FILL
		chip.pressed:Connect(function()
			self:set_prov_size(n)
		end)
		self._prov_chips[n] = chip
		pr:add_child(chip)
	end
	pr:set_visible(false)
	self._prov_row = pr
	cv:add_child(pr)
end

--- La dificultad elegida (un solo botón queda marcado).
function TitleScreen.set_difficulty(self, i: number)
	self.difficulty = i
	for j, ch in ipairs(self._chips) do
		ch:set_pressed_no_signal(j - 1 == i)
	end
	self:_refresh_diff()
end

--- Lo que se juega en solitario: 0 todos contra todos, -1 por países, n por equipos de n.
function TitleScreen.solo_mode(self): number
	local n = tonumber(self.ctx:setting("solo_mode", 0)) or 0
	return if n == -1 or table.find(TitleScreen.PROV_SIZES, n) ~= nil then n else 0
end

function TitleScreen.set_solo_mode(self, n: number)
	self.ctx:set_setting("solo_mode", n)
	self:_refresh_solo_mode()
end

--- Las opciones de Session.start_solo para lo elegido.
function TitleScreen.solo_opts(self): any
	local n = self:solo_mode()
	return if n == -1 then { countries = true } elseif n > 0 then { team_size = n } else nil
end

function TitleScreen._refresh_solo_mode(self)
	local n = self:solo_mode()
	self._solo_ffa:set_pressed_no_signal(n == 0)
	self._solo_teams:set_pressed_no_signal(n > 0)
	self._solo_countries:set_pressed_no_signal(n == -1)
	self._solo_sizes:set_visible(n > 0)
	for size, chip in self._solo_size do
		chip:set_pressed_no_signal(size == n)
	end
	LobbyMenu.place_panels(self)
end

--- The solo map's name on the map button.
function TitleScreen.set_map_name(self, name: string)
	self._map_btn:set_text("Mapa:  " .. LobbyMenu.map_name(name))
end

--- Las tarjetas del panel Online, en orden.
TitleScreen.CARDS = { "ffa", "map", "prov", "country", "friends", "ranked" }

--- Pide sitio en una partida pública de `mode`; `map`: solo en ese mapa (nil: cualquiera). El servidor
--- lleva a la sala en espera con más gente, o abre una; nunca a una partida empezada.
function TitleScreen.ask(self, mode: string, map: string?)
	if self._public.state ~= "idle" or self._joining ~= nil or (self._in_party and not self._party_leader) then
		return
	end
	self._ask_map = map
	self:set_public({ state = "joining", mode = mode })
	self.join_public:Fire(mode, map)
end

--- Los jugadores que esperan ahora en cada mapa (salas de todos contra todos que aún admiten gente).
function TitleScreen.waiting_by_map(self): { [string]: number }
	local out = {}
	for _, lb in self:_open_rooms() do
		if lb.mode == nil or lb.mode == "ffa" or lb.mode == "world" then
			out[lb.map] = (out[lb.map] or 0) + (tonumber(lb.players) or 0)
		end
	end
	return out
end

--- El mapa elegido en la sala de amigos (nil: uno al azar).
function TitleScreen.online_map(self): string?
	local id = self.ctx:setting("online_map", UIMaps.RANDOM)
	local m = if type(id) == "string" and id ~= "any" and id ~= UIMaps.RANDOM then UIMaps.get(id) else nil
	return if m ~= nil then m.id else nil
end

function TitleScreen.set_online_map(self, id: string?)
	self.ctx:set_setting("online_map", if id ~= nil and UIMaps.get(id) ~= nil then id else UIMaps.RANDOM)
	self:_refresh_mp()
end

--- Provincias (LobbyRules.PROV_SIZES): jugadores por equipo que se pueden elegir.
TitleScreen.PROV_SIZES = { 2, 3, 5, 10, 15 }

function TitleScreen.prov_size(self): number
	local n = tonumber(self.ctx:setting("prov_size", 5))
	return if n ~= nil and table.find(TitleScreen.PROV_SIZES, n) ~= nil then n else 5
end

function TitleScreen.set_prov_size(self, n: number)
	-- (con una búsqueda en marcha no se cambia)
	if self._public.state == "idle" and table.find(TitleScreen.PROV_SIZES, n) ~= nil then
		self.ctx:set_setting("prov_size", n)
	end
	self:_refresh_mp()
end

--- El selector de tamaño, a la vista mientras haya tarjeta de Provincias.
function TitleScreen._refresh_prov(self, on: boolean)
	local compact = self.ctx.compact
	local n = self:prov_size()
	local off = self._public.state ~= "idle" or (self._in_party and not self._party_leader) == true
	self._modes_l:set_visible(on and not compact)
	for _, r in self._mode_rows do
		r:set_visible(on)
	end
	self._prov_row:set_visible(on and not compact)
	self._prov_btn:set_visible(on and compact)
	self._prov_btn:set_text("De " .. n)
	self._prov_btn:set_disabled(off)
	for k, chip in self._prov_chips do
		chip:set_pressed_no_signal(k == n)
		chip:set_disabled(off)
	end
end

--- Una tarjeta: icono, título y una línea de estado. `look`: "hero" (JUGAR, ámbar), "wide" o "small".
function TitleScreen._lobby_card(self, index: number, look: string): { [string]: any }
	local hero, small = look == "hero", look == "small"
	local btn = W.Button.new("", if hero then "PrimaryButton" else "GlassButton")
	btn.shot = true
	LobbyMenu.square(btn, if hero then "main" else "card")
	btn.size_flags_horizontal = W.EXPAND_FILL
	local card: { [string]: any } = { btn = btn, hero = hero, small = small }
	btn.pressed:Connect(function()
		local kind = card.mode
		if kind == nil then
			if hero then
				self.play_multi:Fire()
			end
		elseif kind == "friends" then
			LobbyMenu.show(self, "party")
		elseif self._public.state == "line" and self:_mine(kind) then
			self.leave_line:Fire()
		elseif self._public.state == "idle" and kind == "map" then
			self.pick_online_map:Fire("play")
		else
			self:ask(kind)
		end
	end)
	local mm = W.Margin.new()
	mm:set_mouse_filter(W.MOUSE_IGNORE)
	mm:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	mm:add_theme_constant_override("margin_left", if small then 10 else 16)
	mm:add_theme_constant_override("margin_right", if small then 8 else 14)
	btn:add_child(mm)
	local mh = UITheme.hbox(if small then 9 else 14)
	mm:add_child(mh)
	card.icon = UITheme.icon_rect(
		if hero then "play" elseif index == 2 then "globe" else "users",
		if hero then 26.0 elseif small then 18.0 else 22.0,
		if hero then LobbyMenu.INK else LobbyMenu.AMBER
	)
	card.icon.size_flags_vertical = W.SHRINK_CENTER
	mh:add_child(card.icon)
	local mv = UITheme.vbox(if hero then 0 else 1)
	mv.size_flags_vertical = W.SHRINK_CENTER
	mv.size_flags_horizontal = W.EXPAND_FILL
	card.title = UITheme.label("JUGAR", if hero then 26 elseif small then 13 else 16, 800, UITheme.TEXT, if small then 1 else 2)
	card.status = UITheme.label("Conectando…", if hero then 13 else 12, if hero then 600 else 500, UITheme.TEXT_2)
	for _, l in { card.title, card.status } do
		l.text_overrun_behavior = W.OVERRUN_ELLIPSIS
		l.clip_text = true
		mv:add_child(l)
	end
	mh:add_child(mv)
	if index == 2 and not hero then
		-- (ELEGIR MAPA abre la lista de mapas)
		mh:add_child(LobbyMenu.arrow(if small then 14.0 else 18.0))
	end
	card.content = mh
	return card
end

--- Lo que enseña una tarjeta; `on`: se puede pulsar.
function TitleScreen._set_card(self, card: { [string]: any }, title: string, status: string, on: boolean)
	card.title:set_text(title)
	card.status:set_text(status)
	card.btn:set_disabled(not on)
	if card.hero then
		-- (sobre el ámbar, letra oscura; apagado, el botón es oscuro)
		card.title:set_color(if on then LobbyMenu.INK else UITheme.TEXT_2)
		card.status:set_color(if on then LobbyMenu.INK else UITheme.TEXT_2)
		card.icon:set_color(if on then LobbyMenu.INK else UITheme.TEXT_2)
	else
		card.title:set_color(if on then UITheme.TEXT else UITheme.TEXT_2)
	end
end

--- True si la petición en marcha es la de esta tarjeta (con mapa elegido, la de ELEGIR MAPA).
function TitleScreen._mine(self, kind: string): boolean
	local pub = self._public
	if pub.state == "idle" then
		return false
	elseif kind == "map" or kind == "ffa" then
		return pub.mode == "ffa" and (self._ask_map ~= nil) == (kind == "map")
	end
	return pub.mode == kind
end

--- The game-wide public lobbies ({id, map, map_name, max, players, starts_in, joinable}, soonest
--- first) from the hub server, and the kinds of public match it offers (Quick Play).
function TitleScreen.set_lobbies(self, list: { any }?, kinds: { string }?)
	self._lobbies = list
	self._lobbies_msec = UICtx.msec()
	if kinds ~= nil then
		self._kinds = kinds
	end
	if self._joining ~= nil and UICtx.msec() - (self._joining_msec or 0) > 20000 then
		self._joining = nil -- the teleport never happened (a notice explains why)
	end
	-- asking, or seated and on the way, with no word for 20 s: the teleport never happened
	local st = self._public.state
	if (st == "joining" or st == "going") and UICtx.msec() - self._public_msec > 20000 then
		self._public = { state = "idle" }
		self._ask_map = nil
	end
	self:_refresh_mp()
end

--- Quick Play's state from the hub (Session.public): { state = "joining" | "line" | "going" |
--- "idle", mode, info = { map, map_name }? }.
function TitleScreen.set_public(self, st: { [string]: any })
	local prev = self._public.state
	self._public = table.clone(st)
	if st.state == "going" and prev ~= "going" then
		LobbyMenu.remember_public(self, st.mode, self._ask_map)
	elseif st.state == "idle" then
		self._ask_map = nil
	end
	if st.state ~= prev then
		self._public_msec = UICtx.msec()
		if prev == "idle" then
			self._public_since = UICtx.msec()
		end
	end
	self:_refresh_mp()
end

--- True while asking for, waiting for, or on the way to a public match.
function TitleScreen.public_busy(self): boolean
	return self._public.state ~= "idle"
end

--- A join attempt ended without a teleport (the server said why).
function TitleScreen.join_failed(self)
	self._joining = nil
	if self._public.state == "joining" then
		self._public = { state = "idle" }
		self._ask_map = nil
	end
	self:_refresh_mp()
end

--- Las fichas de la sala de espera (Session.room; UI/RoomCards).
function TitleScreen.set_room(self, list: any)
	self._cards_room:set_room(list)
	self:_refresh_mp()
end

--- Lo que lleva puesto el jugador, sus victorias o su nombre han cambiado: su ficha del lobby.
function TitleScreen.refresh_card(self)
	local d = PlayerCard.mine(self.ctx)
	local key = table.concat({ d.name, d.wins, d.played, d.points, d.card or "", d.title or "" }, "|")
	if key ~= self._my_card_key then
		self._my_card_key = key
		self._my_card.face:set(d)
	end
end

--- La ficha propia en el lobby: tocarla abre "Tu ficha".
function TitleScreen._build_my_card(self)
	local b = W.Button.new("", "GhostButton")
	for _, k in { "normal", "hover", "pressed" } do
		b:add_theme_stylebox_override(k, UITheme.empty_box(0, 0))
	end
	local c = PlayerCard.node()
	c:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	b.face = c
	b:add_child(c)
	b.pressed:Connect(function()
		self.open_card:Fire()
	end)
	self._my_card = b
	self:refresh_card()
	return b
end

function TitleScreen._build_queue(self)
	self._queue = GlassPanel.new(26.0, 22.0, 18, true, 28)
	self:add_child(self._queue)
	local v = UITheme.vbox(10)
	self._queue:add_child(v)
	local h = UITheme.hbox(12)
	local uic = UITheme.icon_rect("users", 26.0, LobbyMenu.AMBER)
	uic.size_flags_vertical = W.SHRINK_CENTER
	h:add_child(uic)
	self._q_icon = uic
	self._q_title = UITheme.label("ENTRANDO EN LÍNEA", 18, 800, UITheme.TEXT, 2)
	self._q_title.size_flags_vertical = W.SHRINK_CENTER
	h:add_child(self._q_title)
	v:add_child(h)
	self._q_status = UITheme.label("Contactando con el servidor…", 14, 600, UITheme.AMBER)
	v:add_child(self._q_status)
	self._q_players = UITheme.label("", 12, 500, UITheme.TEXT_2)
	self._q_players:set_autowrap(true)
	self._q_players:set_min_size(Vector2.new(340, 0))
	v:add_child(self._q_players)
	-- (por equipos: con quién quiere ir; tocando fichas o "Aleatorio")
	self._q_teams = UITheme.label("", 13, 600, UITheme.TEXT_2)
	self._q_teams:set_autowrap(true)
	self._q_teams:set_visible(false)
	v:add_child(self._q_teams)
	local any = UITheme.button("Aleatorio", "GlassButton", "users", 44.0)
	self._q_any = any
	LobbyMenu.square(any, "card")
	any.pressed:Connect(function()
		self.ctx:sfx("click")
		self.team_pick:Fire(if self._lobby.pick == "any" then false else "any")
	end)
	any:set_visible(false)
	v:add_child(any)
	local vote = UITheme.button("Votar para empezar", "PrimaryButton", "play", 44.0)
	self._q_vote = vote
	LobbyMenu.square(vote, "main")
	vote.pressed:Connect(function()
		self.vote_start:Fire()
	end)
	vote:set_visible(false)
	v:add_child(vote)
	local leave = UITheme.button("Salir de la cola", "GlassButton", "exit", 44.0)
	self._q_leave = leave
	LobbyMenu.square(leave, "card")
	leave.pressed:Connect(function()
		self.leave_queue:Fire()
	end)
	v:add_child(leave)
	local mine = UITheme.button("Cambiar mi ficha", "GlassButton", "", 44.0)
	self._q_card = mine
	LobbyMenu.square(mine, "card")
	mine.pressed:Connect(function()
		self.open_card:Fire()
	end)
	v:add_child(mine)
	v:move_child(leave, v:get_child_count() - 1)
	self._queue:set_visible(false)
	self._cards_room = RoomCards.new(self.ctx)
	self._cards_room.edit:Connect(function()
		self.open_card:Fire()
	end)
	self._cards_room.pick:Connect(function(uid: any)
		self.ctx:sfx("click")
		self.team_pick:Fire(uid)
	end)
	self._cards_room:set_visible(false)
	self:add_child(self._cards_room)
end

-- ---------------------------------------------------------------------------------------------
-- Layout & state
-- ---------------------------------------------------------------------------------------------

function TitleScreen.apply_layout(self)
	local ctx = self.ctx
	local compact = ctx.compact
	self:_refresh_prov(self._prov_on == true)
	self._prov_btn:set_min_size(Vector2.new(52, 42))
	for i, card in self._cards do
		local h = if i == 1 then (if compact then 54 else 78) elseif i == 2 then (if compact then 42 else 58) else (if compact then 42 else 50)
		card.btn:set_min_size(Vector2.new(0, h))
		card.title:set_font_size(
			if card.hero then (if compact then 21 else 28) elseif card.small then (if compact then 12 else 14) else (if compact then 14 else 17)
		)
		card.status:set_font_size(if card.hero then (if compact then 12 else 14) else (if compact then 11 else 12))
		-- (móvil: en las pequeñas, solo la letra)
		if card.small and card.badge == nil then
			card.icon:set_visible(not compact)
		end
	end
	self._diff_caption:set_visible(not compact)
	self._solo_v:set_separation(if compact then 7 else 12)
	self._dock_v:set_separation(if compact then 6 else 12)
	self._cards_v:set_separation(if compact then 6 else 12)
	self._map_btn:set_min_size(Vector2.new(0, if compact then 38 else 42))
	self._start:set_min_size(Vector2.new(0, if compact then 44 else 56))
	for _, b in self._solo_modes:get_children() do
		b:set_min_size(Vector2.new(0, if compact then 34 else 38))
	end
	for _, b in self._solo_size do
		b:set_min_size(Vector2.new(0, if compact then 34 else 36))
	end
	-- (en el móvil, sin la frase de la dificultad: no cabe todo)
	self._diff_desc:set_visible(not compact)
	self._start:set_font_size(if compact then 16 else 19)
	for _, ch in ipairs(self._chips) do
		ch:set_min_size(Vector2.new(if compact then 64 else 0, if ctx.touch then 44 else 36))
		ch:set_font_size(if compact then 12 else 13)
	end
	self._diff_desc:set_font_size(if compact then 11 else 12)
	-- (el aviso de autoría y licencia, siempre visible: una línea bajo la barra)
	self._credits:set_text(if compact then TitleScreen.CREDITS_SHORT else TitleScreen.CREDITS)
	self._credits:set_font_size(if compact then 9 else 11)
	self._credits:set_anchors(0, 1, 1, 1)
	self._credits:set_offsets(0, -(ctx.insets.w + (if compact then 13.0 else 20.0)), 0, -(ctx.insets.w + 2.0))
	self:_refresh_diff()
	LobbyMenu.layout(self)
	self._party:apply_layout()
	self._room:apply_layout()
end

function TitleScreen._refresh_greeting(self)
	local n = self.ctx:username()
	local s0 = self.ctx.session
	local rec = if s0 ~= nil then s0.record else nil
	local rank = if rec ~= nil and rec.ranked > 0 then Tr(UICtx.data("Ranks").of(rec.points).name) else "Comandante"
	local text = if n ~= "Commander" and n ~= "" then (rank .. " " .. n) else rank
	if rec ~= nil and rec.wins > 0 then
		text ..= if rec.wins == 1 then "  ·  1 victoria" else string.format("  ·  %d victorias", rec.wins)
	end
	-- game admins (the server told this client which players are bots): say so, so it's easy to check
	local s = self.ctx.session
	if s ~= nil and s.admin_bots ~= nil then
		text ..= "  ·  Admin"
	end
	self._greet:set_text(text)
end

--- The PLAY SOLO menu: map, difficulty and START (it takes the dock's place while open).
function TitleScreen._build_solo_menu(self)
	local T = UITheme
	local p = GlassPanel.new(20.0, 18.0, 18, true, 28)
	self._solo_panel = p
	self._solo_open = false
	self:add_child(p)
	local v = T.vbox(12)
	self._solo_v = v
	p:add_child(v)
	v:add_child(LobbyMenu.header(self, "SOLITARIO"))
	self._map_btn.size_flags_horizontal = W.FILL
	v:add_child(self._map_btn)
	-- contra todos, por equipos (de cuántos) o por países
	local function chip(text: string, fn: () -> ()): any
		local b = T.button(text, "ChipButton", "", 34.0)
		b.toggle_mode = true
		b:set_font_size(12)
		LobbyMenu.square(b, "chip")
		b.size_flags_horizontal = W.EXPAND_FILL
		b.pressed:Connect(function()
			self.ctx:sfx("click")
			fn()
		end)
		return b
	end
	local modes = T.hbox(8)
	self._solo_modes = modes
	self._solo_ffa = chip("Contra todos", function()
		self:set_solo_mode(0)
	end)
	self._solo_teams = chip("Por equipos", function()
		local n = tonumber(self.ctx:setting("solo_size", 5)) or 5
		self:set_solo_mode(if table.find(TitleScreen.PROV_SIZES, n) ~= nil then n else 5)
	end)
	self._solo_countries = chip("Por países", function()
		self:set_solo_mode(-1)
	end)
	for _, b in { self._solo_ffa, self._solo_teams, self._solo_countries } do
		modes:add_child(b)
	end
	v:add_child(modes)
	local sizes = T.hbox(8)
	self._solo_sizes = sizes
	self._solo_size = {}
	local cap = T.caption("Jugadores por equipo")
	cap.size_flags_vertical = W.SHRINK_CENTER
	sizes:add_child(cap)
	for _, n in TitleScreen.PROV_SIZES do
		local b = chip(tostring(n), function()
			self.ctx:set_setting("solo_size", n)
			self:set_solo_mode(n)
		end)
		self._solo_size[n] = b
		sizes:add_child(b)
	end
	v:add_child(sizes)
	self._diff_row.size_flags_horizontal = W.FILL
	v:add_child(self._diff_row)
	v:add_child(self._diff_desc)
	local start = T.button("¡JUGAR YA!", "PrimaryButton", "play", 58.0)
	start:add_theme_constant_override("icon_max_width", 18)
	start:set_font_size(19)
	start.shot = true
	LobbyMenu.square(start, "main")
	start.pressed:Connect(function()
		self.play_solo:Fire(self.difficulty)
	end)
	self._start = start
	v:add_child(start)
	p:set_visible(false)
	self:_refresh_solo_mode()
end

function TitleScreen.open_solo_menu(self)
	self:_refresh_solo_mode()
	LobbyMenu.show(self, "solo")
end

--- Cierra el panel abierto (`quiet`: sin sonido, p. ej. cuando el lobby se va).
function TitleScreen.close_solo_menu(self, quiet: boolean?)
	LobbyMenu.show(self, nil, quiet)
end

function TitleScreen._refresh_diff(self)
	local txt = TitleScreen.DIFF_BLURB[self.difficulty]
	local grace = self.ctx:rules_call("human_grace_ticks", { self.difficulty })
	if type(grace) == "number" then
		local secs = grace / 10.0
		if secs > 0.0 and not self.ctx.compact then
			txt ..= "  Paz inicial: " .. UITheme.fmt_time(secs) .. "."
		end
	end
	self._diff_desc:set_text(txt)
end

function TitleScreen.on_show(self)
	self:_refresh_greeting()
	if self._hide_tween ~= nil then
		self._hide_tween:kill()
		self._hide_tween = nil
	end
	self:_refresh_queue_mode()
	self:_refresh_mp()
	self:set_modulate_a(1.0)
	self:_refresh_diff()
	-- la entrada: el mapa sale de la sombra y el menú entra desde la izquierda
	local t = self:create_tween():set_parallel(true)
	self._fade:set_modulate_a(1.0)
	t:tween_property(self._fade, "modulate:a", 0.0, 1.4):set_trans(W.TRANS_SINE):set_ease(W.EASE_OUT)
	self._credits:set_modulate_a(0.0)
	t:tween_property(self._credits, "modulate:a", 1.0, 0.8):set_delay(1.4)
	W.slide_in(self._queue, Vector2.new(0, 36), 0.3, 0.5)
	LobbyMenu.intro(self)
end

--- Play Solo was pressed: the new world is being built in the background.
function TitleScreen.set_building(self, on: boolean)
	self._building = on
	self._start:set_disabled(on)
	self._start:set_text(if on then "DESPLEGANDO…" else "¡JUGAR YA!")
	for _, ch in ipairs(self._chips) do
		ch:set_disabled(on)
	end
end

function TitleScreen.hide_animated(self)
	if not self.visible or (self._hide_tween ~= nil and self._hide_tween:is_running()) then
		return
	end
	self._hide_tween = self:create_tween()
	self._hide_tween:tween_property(self, "modulate:a", 0.0, 0.3):set_trans(W.TRANS_CUBIC):set_ease(W.EASE_IN)
	self._hide_tween:tween_callback(function()
		self:set_visible(false)
		self:set_modulate_a(1.0)
		-- next time the title shows, it opens on the dock again
		self:close_solo_menu(true)
	end)
end

function TitleScreen.set_lobby(self, info: any)
	self._lobby = info or {}
	self._lobby_msec = UICtx.msec()
	self:_refresh_mp()
end

function TitleScreen._refresh_queue_mode(self)
	local waiting = self.ctx:mp_waiting()
	if waiting and not self._was_waiting then
		self.ctx:sfx("queue_start") -- (Airship BedWars' queue sound: the waiting room opens)
	end
	self._was_waiting = waiting
	if waiting then
		self:close_solo_menu(true)
	end
	self._queue:set_visible(waiting)
	self._b_online:set_visible(not waiting)
	self._b_solo:set_visible(not waiting)
	self._b_last:set_visible(not waiting)
	self._bar:set_visible(not waiting)
	-- (la sala de espera de una partida pública enseña las fichas de todos)
	local room = waiting and self._lobby.kind == "match"
	-- (móvil: un panel abierto ocupa el sitio de las estrellas, el saludo y la ficha)
	local corner = not room and not (self.ctx.compact and self._panel_open ~= nil)
	self._stars:set_modulate_a(if corner then 1.0 else 0.0)
	self._greet:set_visible(corner)
	self._my_card:set_visible(corner and not waiting)
	-- (las fichas ocupan el sitio del título)
	self._head:set_visible(not room)
	if self._cards_room.visible ~= room then
		self._cards_room:set_visible(room)
		LobbyMenu.place_panels(self)
	end
	self._q_card:set_visible(room)
end

function TitleScreen._countdown(self): number
	local cd = tonumber(self._lobby.countdown_s) or 0.0
	return math.max(0.0, cd - (UICtx.msec() - self._lobby_msec) / 1000.0)
end

--- Las salas en espera con hueco, la que antes empieza primero.
function TitleScreen._open_rooms(self): { any }
	local elapsed = (UICtx.msec() - self._lobbies_msec) / 1000.0
	local open = {}
	for _, lb in self._lobbies or {} do
		if
			not lb.live
			and ((tonumber(lb.max) or 0) <= 0 or (tonumber(lb.players) or 0) < (tonumber(lb.max) or 0))
			and lb.joinable ~= false
			and math.ceil((tonumber(lb.starts_in) or 0) - elapsed) > TitleScreen.JOIN_CLOSE_S
		then
			table.insert(open, lb)
		end
	end
	return open
end

--- Las tarjetas, según la lista de salas del servidor.
function TitleScreen._refresh_lobby_cards(self)
	-- por modo, la sala con más gente: la misma que elige el servidor (LobbyDirectory._open_of; con los
	-- mismos jugadores, la que antes empieza)
	local best: { [string]: any } = {}
	for _, lb in self:_open_rooms() do
		local k = if lb.mode == nil or lb.mode == "world" then "ffa" else lb.mode
		if best[k] == nil or (tonumber(lb.players) or 0) > (tonumber(best[k].players) or 0) then
			best[k] = lb
		end
	end
	for i, card in self._cards do
		local kind = TitleScreen.CARDS[i]
		if kind == "prov" then
			-- Provincias: la tarjeta es la del tamaño elegido ("prov5")
			kind = "prov" .. self:prov_size()
		end
		card.mode = kind
		card.btn:set_visible(true)
		if kind == "friends" then
			self:_refresh_plain_card(card)
		elseif kind == "ranked" then
			self:_refresh_rank_card(card)
		else
			self:_refresh_kind_card(card, kind, best[kind])
		end
	end
	self._prov_on = true
	self:_refresh_prov(true)
end

--- "Buscando sala…", "En cola…" o "Entrando…": lo que hace la petición en marcha.
function TitleScreen._ask_text(self): string
	local pub = self._public
	if pub.state == "line" then
		local w = UITheme.fmt_time(math.max(0, math.floor((UICtx.msec() - self._public_since) / 1000)))
		return "Buscando sala  ·  " .. w .. "  ·  toca para salir"
	end
	local map = if type(pub.info) == "table" and pub.info.map ~= nil
		then pub.info.map_name or pub.info.map
		elseif self._ask_map ~= nil then UIMaps.name_of(self._ask_map)
		else nil
	local name = if map ~= nil then LobbyMenu.map_name(map) else nil
	if pub.state == "going" then
		return if name ~= nil then "Entrando en " .. name .. "…" else "Entrando…"
	end
	return if name ~= nil then "Buscando sala en " .. name .. "…" else "Buscando sala…"
end

--- CLASIFICATORIA: el rango del jugador y sus puntos, o las partidas que le faltan para entrar.
function TitleScreen._refresh_rank_card(self, card: { [string]: any })
	local Ranks = UICtx.data("Ranks")
	local s = self.ctx.session
	local rec = if s ~= nil then s.record else nil
	local mine = self:_mine("ranked")
	local points = if rec ~= nil then rec.points else 0
	local need = if rec ~= nil then math.max(0, Ranks.UNLOCK - rec.online) else Ranks.UNLOCK
	if UICtx.IS_ROBLOX and game:GetService("RunService"):IsStudio() then
		need = 0 -- (en Studio, siempre abierta: el servidor hace lo mismo)
	end
	card.badge:set_points(points)
	local text
	if mine then
		text = self:_ask_text()
	elseif self._in_party then
		text = "Se juega en solitario, sin sala"
	elseif need > 0 then
		text = if need == 1 then "Juega 1 partida online más" else string.format("Juega %d partidas online más", need)
	else
		local _, nx = Ranks.progress(points)
		text = Ranks.of(points).name .. "  ·  " .. (if nx ~= nil then string.format("%d / %d puntos", points, nx) else string.format("%d puntos", points))
	end
	local open = need <= 0 and not self._in_party and self._public.state == "idle" and self._joining == nil
	self:_set_card(card, "CLASIFICATORIA", text, mine or open)
end

--- La tarjeta que no busca partida: CON AMIGOS (abre la sala).
function TitleScreen._refresh_plain_card(self, card: { [string]: any })
	local n = if self._in_party then #self._party.state.members else 0
	self:_set_card(
		card,
		"CON AMIGOS",
		if (self._invites_seen or 0) > 0 then "Tienes una invitación"
			elseif n >= 2 then string.format("Tu sala: %d jugadores", n)
			else "Crea tu sala",
		self._public.state == "idle" and self._party.state ~= nil
	)
end

--- JUGAR, ELEGIR MAPA, POR EQUIPOS y POR PAÍSES. `l`: la sala a la que llevaría ahora (nil: se abre una).
function TitleScreen._refresh_kind_card(self, card: { [string]: any }, kind: string, l: any?)
	local mine = self:_mine(kind)
	local follower = self._in_party and not self._party_leader
	local people = if l ~= nil then tonumber(l.players) or 0 else 0
	local per = string.match(kind, "^prov(%d+)$")
	local text
	if mine then
		text = self:_ask_text()
	elseif follower and card.hero then
		text = "El líder de la sala elige la partida."
	elseif kind == "map" then
		text = "Entras en la sala de ese mapa"
	elseif kind ~= "ffa" then
		text = (if per ~= nil then "Equipos de " .. per else "Elige un país")
			.. (if people > 0 then "  ·  " .. string.format("%d esperando", people) else "")
	elseif l ~= nil then
		local left = math.max(0, math.ceil((tonumber(l.starts_in) or 0) - (UICtx.msec() - self._lobbies_msec) / 1000.0))
		text = LobbyMenu.map_name(l.map_name or l.map)
			.. (if people > 0 then "  ·  " .. string.format("%d / %d jugadores", people, tonumber(l.max) or 0) else "")
			.. "  ·  empieza en "
			.. UITheme.fmt_time(left)
	else
		text = "Se abre una partida al unirte"
	end
	self:_set_card(
		card,
		if kind == "ffa" then "JUGAR" elseif kind == "map" then "ELEGIR MAPA" elseif per ~= nil then "POR EQUIPOS" else "POR PAÍSES",
		text,
		mine or (not follower and self._public.state == "idle" and self._joining == nil)
	)
end

function TitleScreen._refresh_mp(self)
	local ctx = self.ctx
	self._room:refresh()
	if self._lobbies ~= nil and not ctx:mp_waiting() then
		self:_refresh_lobby_cards()
		return
	end
	-- no lobby list (yet): the first card shows the server status
	for i, card in self._cards do
		card.btn:set_visible(i == 1)
		card.mode = nil
	end
	self._prov_on = false
	self:_refresh_prov(false)
	local mpa = ctx:session_call("multiplayer_available")
	local st = ctx:session_call("multiplayer_status")
	local status = if type(st) == "string" then st else (if mpa == true then "connected" else "offline")
	local stage = tostring(self._lobby.stage or "idle")
	local players = self._lobby.players or {}
	local n = #players
	local title, text = "JUGAR", ""
	if status == "connecting" then
		text = if ctx.compact then "Conectando…" else "Conectando con el servidor…"
	elseif status ~= "connected" then
		title = "REINTENTAR"
		text = if ctx.compact then "Sin conexión" else "Sin conexión  ·  juega en solitario mientras"
	elseif stage == "lobby" then
		local cd = UITheme.fmt_time(math.ceil(self:_countdown()))
		text = if ctx.compact then ("Próxima en " .. cd) else string.format("Próxima partida en %s  ·  %d en cola", cd, n)
	elseif stage == "spawn" or stage == "playing" then
		local el = (tonumber(self._lobby.elapsed_s) or 0.0) + (UICtx.msec() - self._lobby_msec) / 1000.0
		text = if ctx.compact
			then string.format("%d en línea  ·  %s", n, UITheme.fmt_time(el))
			else string.format("%d comandante%s  ·  en curso %s", n, if n == 1 then "" else "s", UITheme.fmt_time(el))
	elseif stage == "over" then
		text = "Acabando la partida  ·  otra pronto"
	else
		text = "Servidor en línea  ·  empieza una partida"
	end
	self:_set_card(self._cards[1], title, text, status ~= "connecting")
	-- Queue card
	if ctx:mp_waiting() and self._lobby.kind == "match" then
		-- a public lobby's own server: the waiting room until the match starts
		local e = UIMaps.get(self._lobby.map_id)
		-- a team game says so: "TEAM GAME · 4 TEAMS · FOUR ISLANDS"
		local tm = self._lobby.teams
		local kind = if self._lobby.private == true
			then "PARTIDA PRIVADA" .. (if tm ~= nil then "  ·  " .. utf8_upper(LobbyMenu.team_name(tm)) else "")
			elseif tm == nil then "TODOS CONTRA TODOS"
			elseif tm == "Countries" then "POR PAÍSES"
			elseif type(tm) == "number" then string.format("POR EQUIPOS  ·  %d EQUIPOS", tm)
			elseif string.match(tm, "^Provinces %d+$") then "POR EQUIPOS  ·  " .. utf8_upper(LobbyMenu.team_name(tm))
			else "POR EQUIPOS  ·  " .. utf8_upper(LobbyMenu.team_name(tm))
		if self._lobby.ranked == true then
			kind = "CLASIFICATORIA"
		end
		self._q_title:set_text(kind .. "  ·  " .. utf8_upper(LobbyMenu.map_name(if e then e.name else "World")))
		local maxp = tonumber(self._lobby.max) or 0
		local votes = tonumber(self._lobby.votes) or 0
		local need = math.max(tonumber(self._lobby.votes_needed) or 1, 1)
		local started = self._lobby.vote_started == true
		if stage == "lobby" then
			self._q_status:set_text(
				(if started then "Votado  ·  empieza en " else "La partida empieza en ")
					.. UITheme.fmt_time(math.ceil(self:_countdown()))
			)
		elseif stage == "spawn" or stage == "playing" then
			self._q_status:set_text("Entrando en la partida…")
		else
			self._q_status:set_text("Preparando la partida…")
		end
		local names = {}
		for _, p in ipairs(players) do
			table.insert(names, tostring(p))
		end
		local head = if maxp > 0 then string.format("%d / %d jugadores", n, maxp) else string.format("%d jugadores", n)
		self._q_players:set_text(head)
		local psize = if stage == "lobby" and self._lobby.spectating ~= true then tonumber(self._lobby.pick_size) else nil
		self._cards_room:set_info(names, n, maxp, psize ~= nil, self._lobby.pick, self._lobby.faces)
		-- (en móvil no caben las cinco filas: "Salir" tiene que verse, y la lista ya dice "elige con quién vas")
		self._q_teams:set_visible(psize ~= nil and not ctx.compact)
		self._q_card:set_visible(psize == nil or not ctx.compact)
		self._q_any:set_visible(psize ~= nil)
		if psize ~= nil then
			self._q_teams:set_text(
				string.format("Equipos de %d: toca la ficha de quien quieras en tu equipo. Si varios eligen a la misma persona, van primero sus amigos de Roblox.", psize)
			)
			self._q_any:set_text(if self._lobby.pick == "any" then "Aleatorio  ·  elegido" else "Aleatorio")
		end
		self._q_leave:set_text("Salir de la partida")
		-- vote to start: two thirds of the players here start the match in 10 s (MatchServer.VOTE_SHARE)
		local can_vote = stage == "lobby" and self._lobby.spectating ~= true
		self._q_vote:set_visible(can_vote)
		if can_vote then
			local tally = string.format("%d / %d", math.min(votes, need), need)
			local min_players = tonumber(self._lobby.vote_min_players) or 2
			local lonely = (tonumber(self._lobby.vote_players) or n) < min_players
			-- alone: a lone vote may start the match after a short wait (MatchServer.VOTE_SOLO_AFTER_S)
			local solo_in = tonumber(self._lobby.vote_solo_in)
			if solo_in ~= nil then
				solo_in = math.max(0, math.ceil(solo_in - (UICtx.msec() - self._lobby_msec) / 1000.0))
			end
			self._q_vote:set_text(
				if started
					then "Empezando…"
					elseif lonely and solo_in ~= nil then "Votar para empezar en " .. UITheme.fmt_time(solo_in)
					elseif lonely then string.format("Para votar hacen falta %d jugadores", min_players)
					elseif self._lobby.voted == true then "Votado  ·  " .. tally .. (if ctx.compact then "" else "  (toca para quitarlo)")
					else "Votar para empezar  ·  " .. tally
			)
			self._q_vote:set_disabled(started or (lonely and self._lobby.voted ~= true))
		end
		-- (el ancho del panel depende de sus textos: las fichas se apartan)
		LobbyMenu.place_panels(self)
	elseif ctx:mp_waiting() then
		self._q_vote:set_visible(false)
		self._q_teams:set_visible(false)
		self._q_card:set_visible(true)
		self._q_any:set_visible(false)
		self._q_title:set_text("ENTRANDO EN LÍNEA")
		self._q_leave:set_text("Salir de la cola")
		if stage == "lobby" then
			self._q_status:set_text("La partida empieza en " .. UITheme.fmt_time(math.ceil(self:_countdown())))
		elseif stage == "spawn" or stage == "playing" then
			self._q_status:set_text("Entrando en la partida en curso…")
		elseif stage == "over" then
			self._q_status:set_text("Acabando la partida anterior…")
		else
			self._q_status:set_text("Contactando con el servidor…")
		end
		local names = {}
		for _, p in ipairs(players) do
			table.insert(names, tostring(p))
		end
		self._q_players:set_text(
			if n > 0 then ("Comandantes: " .. table.concat(names, ", ")) else "Eres el primer comandante aquí."
		)
	end
end

function TitleScreen._process(self, delta: number)
	if not self.visible then
		return
	end
	self._stars:step(delta)
	self._accum += delta
	if self._accum >= 0.25 then
		self._accum = 0.0
		self:_refresh_queue_mode()
		self:_refresh_mp()
		self:_refresh_greeting()
		LobbyMenu.tick(self)
		-- the party: on the title itself, not over the waiting room
		local party_on = self._party.state ~= nil and not self.ctx:mp_waiting()
		if self._party.visible ~= party_on then
			self._party:set_visible(party_on)
		end
	end
	self:_countdown_ticks()
end

TitleScreen.TICK_FROM_S = 10

--- Public-match waiting room: BedWars' countdown — its tick each second over the last TICK_FROM_S
--- before the match starts, its numbered ticks over the last five, its start sound at zero.
function TitleScreen._countdown_ticks(self)
	local ctx = self.ctx
	if not ctx:mp_waiting() or tostring(self._lobby.stage) ~= "lobby" then
		self._tick_sec = -1
		return
	end
	local sec = math.ceil(self:_countdown())
	local prev = self._tick_sec or -1
	if sec == prev then
		return
	end
	self._tick_sec = sec
	-- (the first reading only arms it; a countdown that jumps back up doesn't tick)
	if prev < 0 or sec >= prev or sec > TitleScreen.TICK_FROM_S then
		return
	end
	if sec <= 0 then
		ctx:sfx("countdown_gamestart", -2.0, 0.0)
	elseif sec <= 5 then
		ctx:sfx("countdown_tick_" .. sec, -2.0, 0.0)
	else
		ctx:sfx("tick", -6.0, 0.0)
	end
end

return TitleScreen
