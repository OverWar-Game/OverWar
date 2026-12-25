--!nonstrict
local Tr = (require("./Locale") :: any).t -- textos en el idioma del jugador
-- A new player's first match, step by step (Data/Tutorial: the steps and why; 2026-10-04: a new
-- tutorial for new players, made for phones first). One small goal at a time:
--   * a card at the top of the screen: "2 / 6", one short line, a bar for a goal with progress, and
--     "Skip tutorial". Short enough to read at a glance on a phone; it never covers the map's middle
--     or the command bar;
--   * a tap mark where to tap (two rings closing on a dot, with "Tap here" under it): the map spot or
--     the control the step is about. It hides while the player is busy and comes back after
--     Data/Tutorial.NUDGE_S without an order;
--   * a finished step turns the card green for a moment, with a sound, then the next one comes.
--   * an info step (gold, troops, alliances, how to win) is a card with a Next button;
--   * "Skip tutorial" is there from the first step and asks before it does it, with "Keep going" where
--     the finger was: nobody skips by mistake (2026-12-25). Skipping leaves the player in the same
--     match, with no more tips in it; whoever came from "Watch the intro" goes back to the menu.
-- The spawn step's card stands under the spawn banner; its mark is on a roomy spot, which
-- is taken for the player after AUTO_SPAWN_S. The City step tops the player's gold up to a City's
-- price. A step nobody finishes in STEP_MAX_S is passed over. While it runs the coach's tips are
-- off (UIRoot); they take over afterwards. While it runs the Attack bar starts at its default and
-- stops at Data.RATIO_CAP. Nothing is held back at home (2026-12-23): what is sent is the player's choice.
--
--   Tutorial.new(ctx, ui)
--   :begin(replay)           the tutorial match was asked for (replay: from Settings, by someone who has
--                            played already; UIRoot leaves the match when they skip)
--   :stop(how)               "done" | "skipped" | "left"
--   .active, .finished (Signal: how), .step_done (Signal: funnel step, name), .closed (Signal: the
--   last card is gone)
local UITheme = require("./UITheme")
local W = require("./Widgets")
local GlassPanel = require("./GlassPanel")
local UICtx = require("./UICtx")
local Signal = UITheme.core("Signal")
local Defs = UICtx.core("Defs")
local Data = UICtx.data("Tutorial")

local Tutorial = W.class(W.Control)

--- The card stays green this long after a step, and the last card this long.
Tutorial.DONE_S = 0.9
Tutorial.END_S = 9.0
--- The green card of a step with something to say (Data.STEPS[i].done) stays this long.
Tutorial.TOLD_S = 4.5
--- "Skip the tutorial?": its Yes does nothing this soon (a double tap), and it goes by itself after ASK_S.
Tutorial.ASK_MIN_S = 0.45
Tutorial.ASK_S = 8.0
--- Spawn spots tried for the roomiest one.
Tutorial.SPAWN_TRIES = 240
--- Free land this far (tiles) from every nation is roomy enough.
Tutorial.SPAWN_ROOM = 35.0
--- Land wanted around it: rings (tiles) of eight points, and what each point of sea takes off.
Tutorial.SPAWN_RINGS = { 7, 15, 24 }
Tutorial.SPAWN_SEA = 5.0
--- How far past the border the mark goes on land to take (tiles).
Tutorial.MARK_DEEP = 4
--- The camera shows the suggested spot with tiles this many px across.
Tutorial.SPAWN_PX = 5.0

function Tutorial.new(c: any, ui: any)
	local self = setmetatable({}, Tutorial.__mt)
	W.Control._init(self)
	self.ctx = c
	self.ui = ui
	self.active = false
	self.finished = Signal.new()
	self.step_done = Signal.new()
	--- the last card (the reward) is gone: the screen is the coach's again
	self.closed = Signal.new()
	self._i = 0
	self._t = 0.0
	self._step_t = 0.0
	self._flash = 0.0
	self._ending = 0.0
	self._sent = 0
	self._idle = 0.0
	self._ask = nil
	self.replay = false
	self:set_mouse_filter(W.MOUSE_IGNORE)
	self:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	-- the tap mark
	self._mark = UICtx.canvas(self.gui, "TutorialMark")
	self._mark.ZIndex = 1
	self._ring_a = UICtx.ring(self._mark, Vector2.zero, 10, 3, UITheme.AMBER, 1)
	self._ring_b = UICtx.ring(self._mark, Vector2.zero, 10, 2, UITheme.AMBER, 1)
	self._dot = UICtx.circle(self._mark, Vector2.zero, 6, UITheme.AMBER, 0)
	self._tap = UICtx.make("TextLabel", {
		BackgroundColor3 = Color3.fromRGB(15, 24, 33),
		BackgroundTransparency = 0.15,
		Text = Tr("Tap here"),
		FontFace = UITheme.font(700),
		TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1),
		AutomaticSize = Enum.AutomaticSize.XY,
		AnchorPoint = Vector2.new(0.5, 0),
	}, self._mark)
	UICtx.make("UICorner", { CornerRadius = UDim.new(0, 2) }, self._tap)
	UICtx.make("UIPadding", {
		PaddingLeft = UDim.new(0, 9),
		PaddingRight = UDim.new(0, 9),
		PaddingTop = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 4),
	}, self._tap)
	self._mark.Visible = false
	-- the card
	local card = GlassPanel.new(12.0, 8.0, UITheme.R_MD, true, 18)
	card:set_accent(UITheme.AMBER)
	card:set_border(UITheme.c(UITheme.AMBER, 0.5))
	self._card = card
	local h = UITheme.hbox(10)
	card:add_child(h)
	self._count = UITheme.label("1 / 6", 12, 800, UITheme.AMBER)
	self._count.size_flags_vertical = W.SHRINK_CENTER
	h:add_child(self._count)
	local v = UITheme.vbox(5)
	v.size_flags_horizontal = W.EXPAND_FILL
	v.size_flags_vertical = W.SHRINK_CENTER
	self._text = UITheme.label("", 14, 700, UITheme.TEXT)
	self._text:set_autowrap(true)
	self._text:set_min_size(Vector2.new(220, 0))
	v:add_child(self._text)
	-- (a goal with progress: a thin bar under the line)
	local bar = UICtx.make("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.85,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 5),
	})
	UICtx.make("UICorner", { CornerRadius = UDim.new(0, 0) }, bar)
	self._fill = UICtx.make("Frame", {
		BackgroundColor3 = UITheme.AMBER,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
	}, bar)
	UICtx.make("UICorner", { CornerRadius = UDim.new(0, 0) }, self._fill)
	self._bar = W.wrap(bar)
	self._bar:set_min_size(Vector2.new(0, 5))
	self._bar:set_mouse_filter(W.MOUSE_IGNORE)
	v:add_child(self._bar)
	-- (an info step's Next)
	self._next = UITheme.button("Next", "PrimaryButton", "", 34.0)
	self._next:set_font_size(13)
	self._next.size_flags_horizontal = W.SHRINK_BEGIN
	self._next.pressed:Connect(function()
		self._go = true
	end)
	self._next:set_visible(false)
	v:add_child(self._next)
	h:add_child(v)
	self._main = v
	self._skip = UITheme.button("Skip tutorial", "GlassButton", "", 36.0)
	self._skip:set_font_size(12)
	self._skip.size_flags_vertical = W.SHRINK_CENTER
	self._skip.pressed:Connect(function()
		if self._ending > 0.0 then
			self:_close()
		else
			self:_question(true)
		end
	end)
	h:add_child(self._skip)
	-- "Skip the tutorial?" takes the step's place; "Keep going" is on the right, where Skip was
	local q = UITheme.vbox(6)
	q.size_flags_horizontal = W.EXPAND_FILL
	q.size_flags_vertical = W.SHRINK_CENTER
	self._ask_text = UITheme.label("", 14, 700, UITheme.TEXT)
	self._ask_text:set_autowrap(true)
	q:add_child(self._ask_text)
	local qh = UITheme.hbox(10)
	qh.size_flags_horizontal = W.EXPAND_FILL
	self._yes = UITheme.button("Yes, skip", "DangerButton", "", 36.0)
	self._yes:set_font_size(12)
	self._yes.pressed:Connect(function()
		if self._ask ~= nil and self._ask >= Tutorial.ASK_MIN_S then
			self:stop("skipped")
		end
	end)
	qh:add_child(self._yes)
	local gap = W.Control.new()
	gap.size_flags_horizontal = W.EXPAND_FILL
	gap:set_mouse_filter(W.MOUSE_IGNORE)
	qh:add_child(gap)
	self._no = UITheme.button("Keep going", "PrimaryButton", "", 36.0)
	self._no:set_font_size(12)
	self._no.pressed:Connect(function()
		self:_question(false)
	end)
	qh:add_child(self._no)
	q:add_child(qh)
	q:set_visible(false)
	h:add_child(q)
	self._ask_box = q
	self:add_child(card)
	card:set_visible(false)
	self:set_process(true)
	return self
end

--- The tutorial match was asked for: the steps begin with its spawn phase.
function Tutorial.begin(self, replay: boolean?)
	self.active = true
	self.replay = replay == true
	self:_question(false)
	self._go = false
	self._shown = nil
	self._spawn_y = nil
	self._i = 1
	self._step_t = 0.0
	self._flash = 0.0
	self._ending = 0.0
	self._idle = 0.0
	self._spot = nil
	self._spot_state = nil
	self._picked = false
	self._base = nil
	self._neighbour = nil
	self:_aim_at_nothing()
	self._gold_given = false
	self._sent = #self.ctx.sent_log
	self._card:set_visible(false)
	self._started = false
	-- the Attack bar: from its default, never past the cap
	local ctx = self.ctx
	ctx.ratio_max = 1.0
	ctx:set_ratio(UICtx.DEFAULT_RATIO)
	ctx:set_ratio_max(Data.RATIO_CAP)
	ctx.troop_floor = nil
end

function Tutorial.stop(self, how: string)
	if not self.active then
		return
	end
	self:_question(false)
	self.active = false
	self._mark.Visible = false
	self.ctx:set_ratio_max(1.0)
	self.ctx.troop_floor = nil
	if how == "done" then
		-- the last card: the reward, and where it goes
		self._ending = Tutorial.END_S
		self._count:set_text("★")
		self._text:set_text(
			string.format("Tutorial complete! +%s Stars\nSpend them in the ARSENAL", UICtx.commas(Data.STARS))
		)
		self._bar:set_visible(false)
		self._next:set_visible(false)
		self._skip:set_text("OK")
		self:_tint(UITheme.GREEN)
		self._card:set_visible(true)
		self:_place()
		self.ctx:sfx("unlock", -4.0)
	else
		self._card:set_visible(false)
	end
	self.finished:Fire(how)
	if how ~= "done" then
		self.closed:Fire()
	end
end

function Tutorial._close(self)
	self._ending = 0.0
	self._card:set_visible(false)
	self.closed:Fire()
end

--- "Skip the tutorial?" in the step's place, or the step back. The steps stand still meanwhile.
function Tutorial._question(self, on: boolean)
	if on == (self._ask ~= nil) then
		return
	end
	self._ask = if on then 0.0 else nil
	self._main:set_visible(not on)
	self._count:set_visible(not on)
	self._skip:set_visible(not on)
	self._ask_box:set_visible(on)
	if on then
		self._mark.Visible = false
		self._ask_text:set_text(
			if self.replay
				then "Skip the tutorial? You go back to the menu"
				else "Skip the tutorial? You keep playing this match"
		)
	end
	if self._card.visible then
		self:_place()
	end
end

function Tutorial._tint(self, col: any)
	self._card:set_accent(col)
	self._card:set_border(UITheme.c(col, 0.5))
	UITheme.set_font_color(self._count, col)
end

function Tutorial.apply_layout(self)
	if self._card.visible then
		self:_place()
	end
end

--- The card: top centre, under Roblox's top bar row and the match's status pill.
function Tutorial._place(self)
	local ctx = self.ctx
	local vp, ins = ctx.vp, ctx.insets
	local c = ctx.compact
	self._text:set_font_size(if c then 13 else 15)
	self._ask_text:set_font_size(if c then 13 else 15)
	-- (the reward's two lines are a little longer than a step's, and an explanation is longer still)
	local step = Data.STEPS[self._i]
	local long = self.active and step ~= nil and (step.info or step.done ~= nil)
	local w = if self._ending > 0.0 then 256 elseif long then (if c then 250 else 330) elseif c then 200 else 260
	self._text:set_min_size(Vector2.new(w, 0))
	self._ask_text:set_min_size(Vector2.new(if c then 250 else 300, 0))
	-- (a finger's size on touch screens)
	local bh = if ctx.touch then 44 else 36
	self._skip:set_min_size(Vector2.new(if self._ending > 0.0 then 52 else 104, bh))
	self._next:set_min_size(Vector2.new(120, bh))
	self._yes:set_min_size(Vector2.new(96, bh))
	self._no:set_min_size(Vector2.new(120, bh))
	self._card:reset_size()
	local sz = self._card:get_combined_minimum_size()
	local x = math.clamp((vp.X - sz.X) * 0.5, ins.x + 8.0, math.max(ins.x + 8.0, vp.X - ins.z - sz.X - 8.0))
	local y = ins.y + (if c then 62.0 else 74.0)
	if self.active and self._i == 1 and self.ui.spawn.visible then
		-- (the spawn banner is up there: under it)
		y = math.max(y, self.ui.spawn:bottom_edge() + 8.0)
	elseif not c and self.ui.top.visible then
		y = math.max(y, self.ui.top:bottom_edge() + 8.0)
	end
	UICtx.move_node(self._card, Vector2.new(math.floor(x), math.floor(y)))
end

-- ---------------------------------------------------------------------------------------------
-- What the player did
-- ---------------------------------------------------------------------------------------------

--- The orders sent since the last look: any, an attack on a neighbour, on empty land.
function Tutorial._orders(self): (boolean, boolean, boolean)
	local log = self.ctx.sent_log
	local s = self.ctx.state
	local any, on_owner, on_land = false, false, false
	-- (the log is a window of the last orders: after it wraps, count from its end)
	if self._sent > #log then
		self._sent = 0
	end
	for i = self._sent + 1, #log do
		local it = log[i].intent
		if type(it) == "table" and (it.type == "attack" or it.type == "boat") then
			any = true
			local target = tonumber(it.target)
			if target == nil and type(it.tile) == "number" and s ~= nil then
				target = s:tile_owner(it.tile)
			end
			if target ~= nil and target > 0 then
				on_owner = true
			else
				on_land = true
			end
		end
	end
	self._sent = #log
	return any, on_owner, on_land
end

--- A roomy place to start: of SPAWN_TRIES free land tiles, one far from every nation's start
--- (SPAWN_ROOM tiles is far enough) and away from the map's top and bottom edges (the first pick on
--- the world map was the middle of Antarctica: empty, and nothing to see).
function Tutorial._find_spot(self): number?
	local s = self.ctx.state
	local map = s and s.map
	if map == nil or type(map.land_tile) ~= "function" or (map.land_count or 0) <= 0 then
		return nil
	end
	local starts = {}
	for _, o in s.owners do
		if type(o.spawn_tile) == "number" and o.spawn_tile >= 0 then
			table.insert(starts, o.spawn_tile)
		end
	end
	local best, best_d = nil, -math.huge
	for _ = 1, Tutorial.SPAWN_TRIES do
		local t = map:land_tile(math.random(0, map.land_count - 1))
		if map:is_contestable(t) and s:tile_owner(t) == 0 and not map:is_coastal(t) then
			local d = math.huge
			for _, o in starts do
				d = math.min(d, Defs.tile_distance(t, o))
			end
			d = math.min(d, Tutorial.SPAWN_ROOM)
			local W, H = map.W or Defs.W, map.H or Defs.H
			local off = math.abs((t // W) / H - 0.45)
			d -= math.max(0.0, off - 0.27) * 300.0
			-- (and on a mainland: a small island has no neighbour to attack)
			local sea = 0
			for _, r in Tutorial.SPAWN_RINGS do
				for k = 0, 7 do
					local a = k * math.pi / 4
					local x = t % W + math.floor(math.cos(a) * r + 0.5)
					local y = t // W + math.floor(math.sin(a) * r + 0.5)
					if x < 0 or x >= W or y < 0 or y >= H or not map:is_contestable(y * W + x) then
						sea += 1
					end
				end
			end
			d -= sea * Tutorial.SPAWN_SEA
			if d > best_d then
				best, best_d = t, d
			end
		end
	end
	return best
end

--- A tile past our border to point at: free land (`free`) or a neighbour's (not an ally's). A few
--- tiles in, so that a thumb hits it; the one nearest the middle of what the card and the command bar
--- leave in sight. Returns the tile (nil: there is none) and whether it is in sight.
function Tutorial._find_border(self, free: boolean): (number?, boolean)
	local ctx = self.ctx
	local s = ctx.state
	local me = ctx:me()
	local map = s.map
	local total = (map.W or Defs.W) * (map.H or Defs.H)
	if free and not ctx.borders:borders_owner(0) or not free and #ctx.borders:neighbour_ids() == 0 then
		return nil, false
	end
	local top, bottom = self._card:get_global_rect().Max.Y + 16.0, self.ui.bar:top_edge() - 16.0
	local mid = Vector2.new(ctx.vp.X * 0.5, (top + bottom) * 0.5)
	local best, best_d, best_seen = nil, math.huge, false
	for t in ctx.borders.border do
		for _, nb in map:neighbors4(t) do
			local o = s:tile_owner(nb)
			local ok = if free
				then o == 0 and map:is_contestable(nb)
				else o > 0 and o ~= me and s:get_owner(o) ~= nil and not s:are_allies(me, o)
			if ok then
				local at, step, short = nb, nb - t, Tutorial.MARK_DEEP
				for _ = 1, Tutorial.MARK_DEEP do
					local nxt = at + step
					if nxt < 0 or nxt >= total or s:tile_owner(nxt) ~= o or not map:is_contestable(nxt) then
						break
					end
					at = nxt
					short -= 1
				end
				local p = ctx:tile_screen_pos(at)
				local seen = p.Y > top and p.Y < bottom and p.X > 24.0 and p.X < ctx.vp.X - 24.0
				-- (a nook of the border is no place for a thumb: each tile it lacks counts as 60 px further)
				local d = (p - mid).Magnitude + short * 60.0
				if (seen and not best_seen) or (seen == best_seen and d < best_d) then
					best, best_d, best_seen = at, d, seen
				end
			end
		end
	end
	return best, best_seen
end

function Tutorial._aim_at_nothing(self)
	self._at = nil
	self._at_owner = nil
	self._look_t = 0.0
	self._moved = false
end

--- That tile, kept while its owner is the same; if it is out of sight the camera goes there, once a step.
function Tutorial._aim(self, free: boolean): number?
	local ctx = self.ctx
	local s = ctx.state
	if self._t >= self._look_t and (self._at == nil or s:tile_owner(self._at) ~= self._at_owner) then
		self._look_t = self._t + 0.3
		local at, seen = self:_find_border(free)
		self._at = at
		if at ~= nil then
			self._at_owner = s:tile_owner(at)
			if not seen and not self._moved then
				self._moved = true
				ctx:world_call("focus_tile", { at, -1.0, 0.9 })
			end
		end
	end
	return self._at
end

function Tutorial._say(self, i: number, arg: string?)
	local step = Data.STEPS[i]
	local txt = if self.ctx.touch then step.touch else step.desktop
	if string.find(txt, "%s", 1, true) then
		txt = string.format(txt, arg or "them")
	end
	self._count:set_text(string.format("%d / %d", i, #Data.STEPS))
	self._text:set_text(txt)
	self._bar:set_visible(step.bar == true)
	self._next:set_visible(step.info == true)
	self._go = false
	self._fill.Size = UDim2.fromScale(0, 1)
	self._fill.BackgroundColor3 = UITheme.AMBER
	self._fill_f = 0.0
	self._skip:set_text("Skip tutorial")
	self:_tint(UITheme.AMBER)
	self._card:set_visible(true)
	self:_place()
	UICtx.pop_in(self._card, 0.0, 0.94, 0.3, true)
end

--- Step `i` is finished (`passed`: nobody did it in time, it is passed over without a tick).
function Tutorial._advance(self, passed: boolean?)
	local step = Data.STEPS[self._i]
	if not passed then
		self.step_done:Fire(Data.funnel_step(step.id), Data.FUNNEL[Data.funnel_step(step.id)])
		if not step.info then
			self.ctx:sfx("confirm", -4.0)
			if step.done ~= nil then
				-- (the card had stepped aside for the building in hand)
				self._card:set_visible(true)
			end
			if self._card.visible then
				self:_tint(UITheme.GREEN)
				self._text:set_text(step.done or "Nice!")
				self._bar:set_visible(false)
				self._flash = if step.done ~= nil then Tutorial.TOLD_S else Tutorial.DONE_S
				self:_place()
			end
		end
	end
	self._i += 1
	self._step_t = 0.0
	self._idle = 0.0
	self._shown = nil
	if self._i > #Data.STEPS then
		self.step_done:Fire(#Data.FUNNEL, Data.FUNNEL[#Data.FUNNEL])
		self:stop("done")
	end
end

-- ---------------------------------------------------------------------------------------------
-- Per frame
-- ---------------------------------------------------------------------------------------------

function Tutorial._process(self, delta: number)
	self._t += delta
	-- (phones: alliance offers and the war chat come up on the left, where the card would cover them)
	local under = if self._card.visible and self.ctx.compact then math.floor(self._card:get_global_rect().Max.Y) + 6 else 0
	local feed = self.ui.feed
	if feed ~= nil and feed.under ~= under then
		feed.under = under
		feed:apply_layout(feed._bottom)
	end
	if self._ending > 0.0 then
		self._ending -= delta
		if self._ending <= 0.0 then
			self:_close()
		end
		return
	end
	if not self.active then
		return
	end
	local ctx = self.ctx
	local ui = self.ui
	local s = ctx.state
	if s == nil or ctx:mode() ~= UICtx.MODE_SOLO then
		return
	end
	if s.phase == Defs.PHASE_OVER then
		self:stop("left")
		return
	end
	if self._ask ~= nil then
		self._ask += delta
		if self._ask > Tutorial.ASK_S then
			self:_question(false)
		end
		return
	end
	-- a finished step's green card stands a moment before the next line
	if self._flash > 0.0 then
		self._flash -= delta
		self._mark.Visible = false
		if self._flash > 0.0 then
			return
		end
	end
	local i = self._i
	local step = Data.STEPS[i]
	local o = ctx:my()
	local any, on_owner, on_land = self:_orders()
	self._step_t += delta
	if not self._started and self._step_t > 1.0 then
		-- the match is up (and reported: the server logs a step for a match it knows of)
		self._started = true
		self.step_done:Fire(1, Data.FUNNEL[1])
	end
	self._idle = if any then 0.0 else self._idle + delta
	local point = Vector2.new(-1, -1)
	--- (a control's radius, when the mark is for one: it goes around it)
	local around: number? = nil
	--- (what the mark says, when not the step's own word)
	local word: string? = nil
	local id = step.id
	if id == "spawn" then
		if o ~= nil and o.spawned then
			self:_advance()
			return
		end
		if self._shown ~= i and ui.spawn.visible then
			self._shown = i
			self:_say(i)
		end
		-- (the banner's height changes with its text)
		if self._card.visible and ui.spawn.visible then
			local y = ui.spawn:bottom_edge()
			if y ~= self._spawn_y then
				self._spawn_y = y
				self:_place()
			end
		end
		if self._spot == nil or self._spot_state ~= s then
			self._spot = self:_find_spot()
			self._spot_state = s
			self._step_t = 0.0
			if self._spot ~= nil then
				-- the camera goes there, close enough that a thumb hits the land around it
				local w = ctx.world
				local d = if w ~= nil and w.rig ~= nil and type(w.rig.scale_to_distance) == "function"
					then w.rig:scale_to_distance(Tutorial.SPAWN_PX)
					else -1.0
				ctx:world_call("focus_tile", { self._spot, d, 0.9 })
			end
		end
		if self._spot ~= nil then
			point = ctx:tile_screen_pos(self._spot)
			if self._step_t > Data.AUTO_SPAWN_S and not self._picked and s:tile_owner(self._spot) == 0 then
				-- nobody picked: this spot is theirs
				self._picked = true
				ctx:send({ type = "spawn", tile = self._spot })
			end
		end
	elseif o ~= nil and o.spawned and o.alive == false then
		self:stop("left") -- (conquered: the result screen takes over)
		return
	elseif o == nil or not ctx:alive_player() or s.phase ~= Defs.PHASE_PLAYING then
		self._mark.Visible = false
		return
	else
		if self._shown ~= i then
			-- the step's line (and what it needs) once, when it comes up
			self._shown = i
			self:_aim_at_nothing()
			if id == "grow" then
				self._taps = 0
				self._ready = nil
				self._refill = nil
				self._line = nil
				-- (an order sent while "expand"'s card was green was that step's second tap)
				any = false
			elseif id == "attack" then
				self._neighbour = nil
			elseif id == "ratio" then
				self._ratio_ok = 0.0
				self._ratio_high = false
			elseif id == "city" and not self._gold_given then
				self._gold_given = true
				local sim = ctx:session_call("local_sim")
				local cost = ctx.rules:cost("city")
				if sim ~= nil and type(sim.o_gold) == "table" and cost > 0 and (sim.o_gold[ctx:me()] or 0) < cost then
					sim.o_gold[ctx:me()] = cost
				end
			end
			self:_say(i, if self._neighbour ~= nil then s:owner_name(self._neighbour) else nil)
		end
		if step.info then
			if self._go then
				self:_advance()
				return
			end
			if id == "gold" or id == "army" then
				local c = self:_shown_of(if id == "gold" then { ui.bar._gold_box, ui.bar._m_gold } else { ui.bar._troops_box, ui.bar._m_troops })
				if c ~= nil then
					local r = c:get_global_rect()
					point = UICtx.rect_center(r)
					around = math.max(r.Width, r.Height) * 0.5
					word = if id == "gold" then "Your gold" else "Your troops"
				end
			end
		elseif id == "expand" then
			if any then
				self:_advance()
				return
			end
			local at = self:_aim(true)
			if at ~= nil then
				point = ctx:tile_screen_pos(at)
			elseif self._step_t > Data.NO_LAND_S then
				self:_advance(true) -- (boxed in: no free land left)
				return
			end
		elseif id == "grow" then
			-- let the troops refill (Data.GROW_READY: the bar fills towards ready), then expand. An
			-- expansion sent before counts too: its card says to let the bar fill next time
			if any then
				local early = not self._ready
				self._taps += 1
				if early then
					-- (it spent the refill: the bar drops)
					self._refill = nil
				end
				if self._taps >= Data.GROW_TAPS then
					self:_advance()
					if early and self._card.visible then
						self._text:set_text(step.early)
						self._flash = Data.EARLY_S
					end
					return
				end
			end
			local cap = o.max_troops or 0
			local f = if cap > 0 then Data.refill(o.troops, cap, self._refill) else 1.0
			self._refill = f
			-- (a full bar stays full, so ready stays ready while the cap climbs under it)
			local ready = f >= 1.0
			if ready ~= self._ready then
				if ready and self._ready == false then
					-- refilled: the card says so, so eyes on the troop count come back up
					ctx:sfx("tick", -6.0)
					UICtx.pop_in(self._card, 0.0, 0.97, 0.25, true)
				end
				self._ready = ready
				self._fill.BackgroundColor3 = if ready then UITheme.GREEN else UITheme.AMBER
			end
			local line = if ready then (if ctx.touch then step.touch else step.desktop) else step.wait
			if line ~= self._line then
				self._line = line
				self._text:set_text(line)
			end
			if math.abs(f - (self._fill_f or 0.0)) >= 0.005 or (ready and self._fill_f ~= 1.0) then
				self._fill_f = f
				self._fill.Size = UDim2.fromScale(f, 1)
			end
			if not ready then
				-- the troop count, filling
				local tc = self:_troops_control()
				if tc ~= nil then
					local r = tc:get_global_rect()
					point = UICtx.rect_center(r)
					around = math.max(r.Width, r.Height) * 0.5
					word = "Refilling"
				end
			else
				local at = self:_aim(true)
				if at == nil and self._step_t > Data.NO_LAND_S then
					self:_advance(true) -- (boxed in: no free land left)
					return
				elseif at ~= nil and (self._taps == 0 or self._idle > Data.NUDGE_S) then
					point = ctx:tile_screen_pos(at)
				end
			end
		elseif id == "ratio" then
			-- a moderate share, and left there: never a push to send everything
			local r = ctx.ratio
			if r >= Data.RATIO_LOW and r <= Data.RATIO_HIGH then
				self._ratio_ok = (self._ratio_ok or 0.0) + delta
				if self._ratio_ok >= Data.RATIO_HOLD_S then
					self:_advance()
					return
				end
			else
				self._ratio_ok = 0.0
			end
			local high = r > Data.RATIO_HIGH
			if high ~= self._ratio_high then
				self._ratio_high = high
				self._text:set_text(
					if high then Data.RATIO_TOO_MUCH elseif ctx.touch then step.touch else step.desktop
				)
				self:_tint(if high then UITheme.RED else UITheme.AMBER)
			end
			-- the mark goes around the stop to tap
			local sl = ui.bar._slider
			if sl ~= nil and sl:is_visible_in_tree() then
				local r = sl:stop_rect(Data.RATIO_GOAL) or sl:get_global_rect()
				point = UICtx.rect_center(r)
				around = math.min(r.Width, r.Height) * 0.5
			end
		elseif id == "attack" then
			if on_owner then
				self:_advance()
				return
			end
			local at = self:_aim(false)
			-- (phones: the first tap opens that country's card, often over the mark: on to its Attack)
			local tc = ui.target_card
			if tc ~= nil and tc.is_open and tc.owner_id > 0 and not s:are_allies(ctx:me(), tc.owner_id) and tc._go:is_visible_in_tree() then
				-- (around its icon, on the left: the troops it sends stay readable)
				local r = tc._go:get_global_rect()
				around = r.Height * 0.5
				point = Vector2.new(r.Min.X + around + 8.0, r.Min.Y + around)
			elseif at ~= nil then
				point = ctx:tile_screen_pos(at)
				if self._at_owner ~= self._neighbour then
					self._neighbour = self._at_owner
					self:_say(i, s:owner_name(self._neighbour))
				end
			elseif self._step_t > Data.CONTACT_WAIT_S then
				self:_advance(true) -- nobody to attack yet
				return
			else
				-- no neighbour yet: keep growing towards one
				self._text:set_text("Keep growing until you meet a neighbour")
				self._neighbour = nil
				if self._idle > Data.NUDGE_S then
					point = ui.advisor:frontier_point()
				end
			end
		elseif id == "city" then
			for _, st in s.structures do
				if st.owner == ctx:me() and st.kind == Defs.S_CITY then
					self:_advance()
					return
				end
			end
			local cb = ui.bar:button("city")
			local b = if cb ~= nil and cb:is_visible_in_tree() then cb else ui.bar._tray_btn
			local pc = ui.place_confirm
			local placing = ui.interact.aim_kind == "city"
			-- (while the City is in hand the game's own line stands where the card does: the card
			-- steps aside and only the mark leads on)
			if self._card.visible == placing then
				self._card:set_visible(not placing)
			end
			if pc ~= nil and pc.is_open and pc._ok:is_visible_in_tree() then
				-- a spot is picked: the tick builds it
				local r = pc._ok:get_global_rect()
				point = UICtx.rect_center(r)
				around = math.max(r.Width, r.Height) * 0.5
			elseif placing then
				-- the City is in hand: the mark moves to the player's land
				point = ctx:tile_screen_pos(s:label_tile(ctx:me()))
			elseif b ~= nil and b:is_visible_in_tree() then
				local r = b:get_global_rect()
				point = UICtx.rect_center(r)
				around = math.max(r.Width, r.Height) * 0.5
			end
		end
		if self._step_t > (step.max_s or (if step.info then Data.INFO_MAX_S else Data.STEP_MAX_S)) then
			self:_advance(true)
			return
		end
	end
	self:_draw_mark(point, word or step.mark, around)
end

--- The first of `list` that is on screen, or nil.
function Tutorial._shown_of(_self, list: { any }): any
	for _, c in list do
		if c ~= nil and c:is_visible_in_tree() then
			return c
		end
	end
	return nil
end

--- The command bar's troop count as it shows (phones' compact bar has its own), or nil.
function Tutorial._troops_control(self): any
	local bar = self.ui.bar
	return if bar ~= nil then self:_shown_of({ bar._troops_box, bar._m_troops }) else nil
end

--- The tap mark at logical point `p` ((-1, -1): none); `word`: what it says instead of "Tap here".
--- `around`: the mark is for a control of this radius, and goes around it, not on it (on the
--- confirm tick the dot and rings sat on the icon, which looked bad; 2026-10-04).
--- Without it (a spot on the map) two rings close on a dot.
function Tutorial._draw_mark(self, p: Vector2, word: string?, around: number?)
	local ctx = self.ctx
	local mark = self._mark
	if p.X < 0.0 or p.Y < 0.0 or p.X > ctx.vp.X or p.Y > ctx.vp.Y then
		mark.Visible = false
		return
	end
	ctx:fit_canvas(mark)
	mark.Visible = true
	-- two rings closing on the dot, half a beat apart: a finger coming down
	local k1 = (self._t % 1.1) / 1.1
	local k2 = ((self._t + 0.55) % 1.1) / 1.1
	-- (a control: the rings close from outside onto its edge and stop there, and there is no dot)
	local inner = if around ~= nil then around + 4.0 else 12.0
	local outer = inner + (if around ~= nil then 16.0 else 22.0)
	UICtx.set_circle(self._ring_a, p, outer - (outer - inner) * k1)
	UICtx.set_circle(self._ring_b, p, outer - (outer - inner) * k2);
	(self._ring_a:FindFirstChild("Stroke") :: UIStroke).Transparency = 1 - k1 * 0.95;
	(self._ring_b:FindFirstChild("Stroke") :: UIStroke).Transparency = 1 - k2 * 0.95
	self._dot.Visible = around == nil
	UICtx.set_circle(self._dot, p, 6.0)
	self._tap.Text = Tr(word or (if ctx.touch then "Tap here" else "Click here"))
	-- (under the mark; over it when the mark is near the bottom of the screen, on the command bar)
	local gap = outer + 6.0
	local below = p.Y + gap + 26 < ctx.vp.Y - ctx.insets.w
	self._tap.AnchorPoint = Vector2.new(0.5, if below then 0 else 1)
	self._tap.Position = UDim2.fromOffset(p.X, if below then p.Y + gap else p.Y - gap)
end

return Tutorial
