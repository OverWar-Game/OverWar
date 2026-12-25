--!nonstrict
-- Al empezar una partida online: la tarjeta del jugador con más victorias, el rival a batir.
-- Sale abajo mientras se elige sitio y se va sola. Si nadie tiene victorias, la tuya; en Solitario,
-- también la tuya (con las victorias que llevas online).

local UITheme = require("./UITheme")
local W = require("./Widgets")
local GlassPanel = require("./GlassPanel")
local UICtx = require("./UICtx")
local PlayerCard = require("./PlayerCard")

local BestPlayer = W.class(W.Control)

BestPlayer.SHOW_S = 9
BestPlayer.DELAY_S = 1.2

function BestPlayer.new(c: any)
	local self = setmetatable({}, BestPlayer.__mt)
	W.Control._init(self)
	self.ctx = c
	self._left = 0.0
	self._wait = 0.0
	self._shown_for = nil
	self:set_mouse_filter(W.MOUSE_IGNORE)
	self:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	local p = GlassPanel.new(16.0, 12.0, 4, true, 24)
	p:set_mouse_filter(W.MOUSE_IGNORE)
	p:set_border(UITheme.c(UITheme.GOLD, 0.7))
	p:set_accent(UITheme.GOLD, 3)
	self.panel = p
	self:add_child(p)
	local v = UITheme.vbox(6)
	p:add_child(v)
	local k = UITheme.hbox(6)
	local crown = UITheme.icon_rect("crown", 14.0, UITheme.GOLD)
	crown.size_flags_vertical = W.SHRINK_CENTER
	k:add_child(crown)
	self._kicker = UITheme.label("PLAYER TO BEAT", 11, 800, UITheme.GOLD, 2)
	k:add_child(self._kicker)
	v:add_child(k)
	-- (su ficha: UI/PlayerCard)
	self._card = PlayerCard.node()
	v:add_child(self._card)
	p:set_visible(false)
	self:set_process(true)
	return self
end

--- El dueño con más victorias online de la partida y cuántas (Leaderboard también lo pregunta).
function BestPlayer.of(state: any): (number, number)
	local best, wins = 0, 0
	if state == nil then
		return best, wins
	end
	for id, cz in state.cosmetics or {} do
		local n = cz.wins or 0
		if n > wins or (n == wins and n > 0 and id < best) then
			best, wins = id, n
		end
	end
	return best, wins
end

--- Empieza una partida: la tarjeta sale en un momento (cuando ya han llegado las caras).
function BestPlayer.arm(self)
	if self.ctx.state == nil or self._shown_for == self.ctx.state then
		return
	end
	self._shown_for = self.ctx.state
	self._wait = BestPlayer.DELAY_S
end

function BestPlayer.hide(self)
	self._wait = 0.0
	self._left = 0.0
	self.panel:set_visible(false)
end

function BestPlayer._open(self)
	local ctx = self.ctx
	local s = ctx.state
	local id, wins = BestPlayer.of(s)
	local solo = ctx:mode() ~= UICtx.MODE_MULTI
	local points = nil
	if id == 0 or solo then
		id = ctx:me()
		local rec = if ctx.session ~= nil then ctx.session.record else nil
		wins = if rec ~= nil then rec.wins or 0 else 0
	end
	local o = if id ~= 0 and s ~= nil then s:get_owner(id) else nil
	if o == nil then
		return
	end
	local cz = (s.cosmetics or {})[id] or {}
	if not solo then
		points = cz.points
	end
	self._kicker:set_text(if solo then "YOUR COMMANDER" elseif id == ctx:me() then "YOU ARE THE PLAYER TO BEAT" else "PLAYER TO BEAT")
	local d = if solo then PlayerCard.mine(ctx) else { points = points }
	d.name, d.uid, d.wins, d.card, d.title = o.name, cz.face, wins, cz.card, cz.title
	self._card:set(d)
	self.panel:set_visible(true)
	self:apply_layout()
	self._left = BestPlayer.SHOW_S
	UICtx.pop_in(self.panel, 0.0, 0.9, 0.4)
	ctx:sfx("open", -4.0)
end

function BestPlayer.apply_layout(self)
	local ctx = self.ctx
	local compact = ctx.compact
	self._card:set_min_size(if compact then Vector2.new(196, 49) else Vector2.new(320, 80))
	self.panel:set_padding(if compact then 10.0 else 16.0, if compact then 7.0 else 12.0, if compact then 10.0 else 16.0, if compact then 9.0 else 14.0)
	local p = self.panel
	p:set_anchors(0.5, 1, 0.5, 1)
	p.grow_horizontal = W.GROW_BOTH
	p.grow_vertical = W.GROW_BEGIN
	local y = -(ctx.insets.w + (if compact then 14.0 else 56.0))
	p:set_offsets(0, y, 0, y)
	p:reset_size()
end

function BestPlayer._process(self, dt: number)
	if self._wait > 0 then
		self._wait -= dt
		if self._wait <= 0 then
			self:_open()
		end
	elseif self._left > 0 then
		self._left -= dt
		if self._left <= 0 then
			W.fade(self.panel, 0.0, 0.4)
			task.delay(0.45, function()
				if self._left <= 0 then
					self.panel:set_visible(false)
					self.panel:set_modulate_a(1.0)
				end
			end)
		end
	end
end

return BestPlayer
