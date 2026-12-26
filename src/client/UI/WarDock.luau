--!nonstrict
-- The war's orders and goals beside the map (left; phones: bottom right): the upgrade tree and what is
-- being researched, the switch that researches it on its own, the secret mission, the continent being taken and its FORM button, revenge on a traitor,
-- Blitz and Sabotage once unlocked, and the switch that shows how far the barracks supply.
-- It also plays the war's sounds, by what the map shows fighting (Map/TroopFx).
local UITheme = require("./UITheme")
local W = require("./Widgets")
local UICtx = require("./UICtx")
local Signal = UITheme.core("Signal")
local War = UICtx.core("War")
local Defs = UICtx.core("Defs")

local WarDock = W.class(W.Control)

--- A continent shows from this share of it.
WarDock.REGION_FROM = 0.4

function WarDock.new(c: any)
	local self = setmetatable({}, WarDock.__mt)
	W.Control._init(self)
	self.ctx = c
	--- the tree's button (or the mission's) was pressed
	self.tree_wanted = Signal.new()
	--- "sabotage" was pressed: pick a rival's barracks
	self.supply = false
	self._t = 0.0
	self._sound_t = 0.0
	self._rows = {}
	self._regions = nil
	self._perks = -1
	self:set_mouse_filter(W.MOUSE_IGNORE)
	self:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	self.panel = UITheme.vbox(6)
	self:add_child(self.panel)
	self:_row("tree", "tree", function()
		self.tree_wanted:Fire()
	end)
	self:_row("auto", "lab", function()
		self:toggle_auto()
	end)
	self:_row("mission", "mission", function()
		self.tree_wanted:Fire()
	end)
	self:_row("region", "globe", function()
		self:_form()
	end)
	self:_row("revenge", "betray", function()
		local t = self._revenge_on
		if t ~= nil then
			c:world_call("focus_owner", { t })
		end
	end)
	self:_row("blitz", "blitz", function()
		c:send({ type = "blitz" })
		c:sfx("confirm")
	end)
	self:_row("supply", "supply", function()
		self:toggle_supply()
	end)
	return self
end

function WarDock._row(self, key: string, icon: string, press: () -> ())
	local b = UITheme.button("", "DockButton", icon, 40.0)
	b:set_font_size(13)
	b.pressed:Connect(press)
	b:set_visible(false)
	self.panel:add_child(b)
	self._rows[key] = b
end

local function vary(b: any, v: string)
	if b.theme_type_variation ~= v then
		b.theme_type_variation = v
		b:_theme_changed()
		b:_restyle_label()
	end
end

--- Row `key` with its text (phones: the short one), shown.
function WarDock._put(self, key: string, long: string, short: string, variation: string?)
	local b = self._rows[key]
	b:set_text(if self.ctx.compact then short else long)
	vary(b, variation or "DockButton")
	if not b.visible then
		b:set_visible(true)
		self._moved = true
		W.pop_in(b, 0.0, 0.9, 0.2)
	end
end

function WarDock._hide(self, key: string)
	local b = self._rows[key]
	if b.visible then
		b:set_visible(false)
		self._moved = true
	end
end

function WarDock.toggle_supply(self)
	self.supply = not self.supply
	self.ctx:world_call("set_supply", { self.supply })
	self.ctx:sfx("click")
	self:refresh()
end

--- Automatic research, on or off (the Sim does it: SimWar._research_tick).
function WarDock.toggle_auto(self)
	local o = self.ctx:my()
	if o ~= nil then
		self.ctx:send({ type = "auto_perk", accept = not o.perk_auto })
		self.ctx:sfx("click")
	end
end

function WarDock._form(self)
	local r = self._region
	if r ~= nil and self._region_ready then
		self.ctx:send({ type = "continent", target = r })
		self.ctx:sfx("confirm")
	elseif r ~= nil then
		local e = self._regions.list[r]
		local W_ = self._regions_map.W
		self.ctx:world_call("focus_tile", { math.floor(e.cy) * W_ + math.floor(e.cx), -1.0, 0.8 })
	end
end

--- A new match (or none).
function WarDock.reset(self)
	self._perks = -1
	self._regions = nil
	self._regions_map = nil
	self.supply = false
	self.ctx:world_call("set_supply", { false })
end

--- The continent's name of region `r` (nil until the map's regions are worked out).
function WarDock.region(self, r: number): any
	local s = self.ctx.state
	if s == nil then
		return nil
	end
	if self._regions_map ~= s.map then
		self._regions_map = s.map
		self._regions = nil
		local map = s.map
		-- (a few hundredths of a second of work: off this frame)
		task.spawn(function()
			local got = War.build_regions(map)
			if self._regions_map == map then
				self._regions = got
			end
		end)
	end
	return if self._regions ~= nil then self._regions.list[r] else nil
end

local BONUS = { [0] = "gold", "soldiers", "tanks", "planes", "all troops" }
--- "+12% soldiers"
function WarDock.bonus_text(e: any): string
	return string.format("+%d%% %s", math.floor(e.bonus * 100 + 0.5), BONUS[e.kind])
end

--- Móvil: escondido mientras el menú de construir ocupa su sitio.
function WarDock.tuck(self, on: boolean)
	if on ~= (self._tucked == true) then
		self._tucked = on
		self:refresh()
	end
end

function WarDock.refresh(self)
	local ctx = self.ctx
	local s = ctx.state
	local o = ctx:my()
	local on = self.visible
		and not self._tucked
		and s ~= nil
		and o ~= nil
		and s.phase == Defs.PHASE_PLAYING
		and ctx:alive_player()
		and not (ctx.ui_tutorial ~= nil and ctx.ui_tutorial.active)
	self.panel:set_visible(on)
	if not on then
		return
	end
	self._moved = false
	local tick = s.tick
	local function secs(until_tick: number): number
		return math.max(0, math.ceil((until_tick - tick) / Defs.TICK_RATE))
	end
	-- upgrades
	if o.perk_now >= 0 then
		-- (what is being researched, and how long it still takes)
		local left = o.perk_end > 0 and secs(o.perk_end) or -1
		local t = if left >= 0 then UITheme.fmt_time(left) else "stopped"
		self:_put("tree", string.format("%s · %s", War.PERK_NAMES[o.perk_now], t), t)
	else
		local can = false
		for p = 0, War.PERK_COUNT - 1 do
			can = can or War.perk_block(o.perks, o.gold, o.labs, -1, p) == ""
		end
		self:_put("tree", "Upgrades", "", if can then "PrimaryButton" else "DockButton")
	end
	if self._perks >= 0 and o.perks ~= self._perks then
		ctx:sfx("star_get", -4)
		W.pop_in(self._rows.tree, 0.0, 0.8, 0.35)
	end
	self._perks = o.perks
	-- (once there is somewhere to research, and until there is nothing left to)
	if (o.perk_auto or o.labs > 0) and o.perks ~= War.PERK_ALL then
		self:_put(
			"auto",
			if o.perk_auto then "Auto-research: on" else "Auto-research: off",
			"Auto",
			if o.perk_auto then "PrimaryButton" else "DockButton"
		)
	else
		self:_hide("auto")
	end
	-- the mission
	local m = ctx.rules:mission(o)
	if m ~= nil then
		self:_put("mission", m.short .. " · " .. m.num, m.num)
	else
		self:_hide("mission")
	end
	-- the continent closest to being formed
	local best, bf = nil, WarDock.REGION_FROM
	for r, f in s.region_share do
		if f >= bf and (s.region_holder[r] or 0) == 0 and self:region(r) ~= nil then
			best, bf = r, f
		end
	end
	self._region = best
	self._region_ready = best ~= nil and bf >= War.REGION_FORM
	if best ~= nil then
		local e = self:region(best)
		if self._region_ready then
			if self._was_ready ~= best then
				self._was_ready = best
				ctx:sfx("unlock", -6)
			end
			self:_put("region", string.format("Form %s · %s", e.name, WarDock.bonus_text(e)), "95%", "PrimaryButton")
		else
			local pct = string.format("%d%%", math.floor(bf * 100))
			self:_put("region", string.format("%s · %s", e.name, pct), pct)
		end
	else
		self:_hide("region")
	end
	-- revenge
	local on_id, left = nil, 0
	for id, r in s.revenge do
		local v = secs(r.until_tick)
		if v > left then
			on_id, left = id, v
		end
	end
	self._revenge_on = on_id
	if on_id ~= nil then
		self:_put(
			"revenge",
			string.format("Revenge on %s · %ds", s:owner_name(on_id), left),
			string.format("%ds", left),
			"DockDangerButton"
		)
	else
		self:_hide("revenge")
	end
	-- blitz
	if War.has(o.perks, War.PERK.blitz) then
		local b = self._rows.blitz
		local active, wait = secs(o.blitz_until), secs(o.blitz_ready)
		if active > 0 then
			self:_put("blitz", string.format("Blitz · %ds", active), string.format("%ds", active), "PrimaryButton")
		elseif wait > 0 then
			self:_put("blitz", string.format("Blitz ready in %ds", wait), string.format("%ds", wait))
		else
			self:_put("blitz", "Blitz: advance faster", "", "PrimaryButton")
		end
		b:set_disabled(wait > 0)
	else
		self:_hide("blitz")
	end
	self:_put("supply", if self.supply then "Hide barracks areas" else "Show barracks areas", "", if self.supply then "PrimaryButton" else "DockButton")
	if self._moved then
		self:apply_layout()
	end
end

--- `top` / `bottom`: the free height at the left (phones: the right) edge.
function WarDock.apply_layout(self, top: number?, bottom: number?)
	local ctx = self.ctx
	self._top = top or self._top or 332
	self._bottom = bottom or self._bottom or ctx.vp.Y - 120
	local p = self.panel
	local h = if ctx.touch then 44.0 elseif self._bottom - self._top < 420 then 32.0 else 38.0
	for _, b in self._rows do
		b:set_min_size(Vector2.new(if ctx.compact then 58 else 200, h))
		-- (texts of any length start in line)
		b.alignment = if ctx.compact then W.ALIGN_CENTER else W.ALIGN_LEFT
	end
	local x = if ctx.compact then ctx.vp.X - ctx.insets.z - 8.0 else 16.0 + ctx.insets.x
	local side = if ctx.compact then 1.0 else 0.0
	p.anchor_left, p.anchor_right = side, side
	p.grow_horizontal = if ctx.compact then W.GROW_BEGIN else W.GROW_END
	local off = if ctx.compact then x - ctx.vp.X else x
	p.offset_left, p.offset_right = off, off
	if ctx.compact then
		p.anchor_top, p.anchor_bottom = 1.0, 1.0
		p.grow_vertical = W.GROW_BEGIN
		p.offset_top, p.offset_bottom = self._bottom - ctx.vp.Y, self._bottom - ctx.vp.Y
	else
		p.anchor_top, p.anchor_bottom = 0.0, 0.0
		p.grow_vertical = W.GROW_END
		p.offset_top, p.offset_bottom = self._top, self._top
	end
	p:reset_size()
end

--- The dock's lower edge (desktop: the news feed stays under it), or nil.
function WarDock.bottom_edge(self): number?
	if self.ctx.compact or not self.panel.visible or not self.visible then
		return nil
	end
	return self._top + self.panel:get_combined_minimum_size().Y
end

local GUNS = { "front_gun_1", "front_gun_2", "front_gun_3" }

function WarDock.update(self, dt: number)
	self._t -= dt
	if self._t <= 0 then
		self._t = 0.25
		self.ctx.rules:note_attacks()
		self:refresh()
	end
	-- the fronts on screen: a burst far off, very now and then (every second or so was far too much)
	self._sound_t -= dt
	if self._sound_t <= 0 and self.visible then
		local w = self.ctx.world
		local fx = if w ~= nil and w.layers ~= nil then w.layers.troops else nil
		local n = if fx ~= nil then fx.noise else 0
		if n > 0 then
			self.ctx:sfx(GUNS[math.random(1, 3)], -30 + math.min(n, 12) * 0.25, 0.12)
			self._sound_t = 10 + math.random() * 8
		else
			self._sound_t = 1
		end
	end
end

return WarDock
