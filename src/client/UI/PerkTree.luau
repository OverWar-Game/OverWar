--!nonstrict
-- The upgrade tree: five branches of six hexagons, researched left to right for gold in the player's
-- research centers (Core/War: PERK, perk_cost, perk_block, lab_speed). A hexagon shows what it does on the
-- right; its button there (or a second press on the hexagon) starts it, or leaves it next in line while
-- another is being researched. The match goes on behind the window.
local Tr = (require("./Locale") :: any).t -- textos en el idioma del jugador
local UITheme = require("./UITheme")
local W = require("./Widgets")
local UICtx = require("./UICtx")
local Signal = UITheme.core("Signal")
local War = UICtx.core("War")
local Defs = UICtx.core("Defs")
local TweenService = game:GetService("TweenService")
local Tree = require(game:GetService("ReplicatedStorage").Airfront.Assets.MapSprites).tree

local PerkTree = W.class(W.Control)

--- The window's design size (px), scaled down to fit the screen.
local WW, WH = 950, 566
local HEX = 90
local COL_W = 92
local ROW_H = 79
--- The bottom strip: the mission (left) and what is being researched (right).
local FOOT_Y = 490

PerkTree.BRANCHES = {
	{ name = "ARMY", color = Color3.fromRGB(222, 96, 72) },
	{ name = "OFFENSIVE", color = Color3.fromRGB(240, 138, 58) },
	{ name = "DEFENSE", color = Color3.fromRGB(110, 178, 226) },
	{ name = "ECONOMY", color = Color3.fromRGB(226, 196, 78) },
	{ name = "INTELLIGENCE", color = Color3.fromRGB(176, 134, 232) },
}
--- What each upgrade does, by War.PERK (its name: War.PERK_NAMES).
PerkTree.TEXTS = {
	[0] = "Unlocks the Tank Base. A tank is worth 2.5 soldiers.",
	"Your barracks hold 10% more troops and train them faster.",
	"Unlocks the Air Base: planes worth 4.5 soldiers, and flights that carry troops. Your fighters fire missiles in pairs.",
	"You lose 15% fewer troops when your tanks fight.",
	"Your planes fight 15% harder, and your fighters hit 25% harder.",
	"Your whole army fights 10% harder.",
	"You take unclaimed land 30% faster.",
	"Unlocks an order: for 20 s your armies advance 30% faster. Ready again after 2 minutes.",
	"Enemy trenches and defense posts affect your attacks half as much.",
	"The circles of your barracks and bases reach 30% further.",
	"Your transports sail 40% faster, and you can have 3 more at sea.",
	"Your attacks hit 12% harder.",
	"You dig in after 10 s without attacking a rival, not 20 s. Dug in, you defend 25% better.",
	"Your defense posts reach 25% further.",
	"Rivals' planes fight 25% worse against you.",
	"You lose 20% fewer troops in every fight.",
	"You defend 10% better.",
	"You defend 30% better while you hold less than 70% of the most land you ever had.",
	"10% more gold from your land.",
	"Your ports, airports and trains earn 15% more.",
	"Barracks and Research Centers cost you 15% less.",
	"50% more gold from conquests.",
	"The rest of your buildings cost you 15% less.",
	"20% more gold from everything.",
	"Spying costs you 30% less.",
	"You research 25% faster.",
	"You see the military power of every rival, always. Your fighters see 40% further.",
	"Rivals see one spying level less of you.",
	"You see every attack on you 5 s before it moves.",
	"Unlocks an order: stop a rival's barracks for 30 s. Costs 150K gold.",
}

local FONT_T = UITheme.font(900)
local FONT_B = UITheme.font(700)
local FONT_R = UITheme.font(500)
local INK = Color3.fromRGB(16, 19, 22)
local GREY = Color3.fromRGB(120, 128, 134)
local WHITE = Color3.new(1, 1, 1)
local BLUE = Color3.fromRGB(126, 206, 244)

local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local i = Instance.new(class)
	for k, v in props do
		(i :: any)[k] = v
	end
	i.Parent = parent
	return i
end

local function text(parent: Instance, s: string, size: number, font: Font, col: Color3, x: number, y: number, w: number, h: number): TextLabel
	return new("TextLabel", {
		BackgroundTransparency = 1,
		Text = Tr(s),
		TextSize = size,
		FontFace = font,
		TextColor3 = col,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		ZIndex = 6,
	}, parent)
end

local function hex(parent: Instance, name: string, col: number, z: number): ImageLabel
	return new("ImageLabel", {
		Name = name,
		BackgroundTransparency = 1,
		Image = Tree.id,
		ImageRectOffset = Vector2.new(col * Tree.hex, Tree.hex_y),
		ImageRectSize = Vector2.new(Tree.hex, Tree.hex),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		ZIndex = z,
	}, parent)
end

local function glyph(l: ImageLabel, p: number)
	l.Image = Tree.id
	l.ImageRectOffset = Vector2.new(p % 8 * Tree.cell, p // 8 * Tree.cell)
	l.ImageRectSize = Vector2.new(Tree.cell, Tree.cell)
end

function PerkTree.new(c: any)
	local self = setmetatable({}, PerkTree.__mt)
	W.Control._init(self)
	self.ctx = c
	self.is_open = false
	self.opened = Signal.new()
	self.closed = Signal.new()
	self._sel = 0
	--- the hexagon pressed last (-1 none): pressed again, it is bought
	self._pin = -1
	self._t = 0.0
	self:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	self:set_mouse_filter(W.MOUSE_STOP)
	self:set_visible(false)
	self:_build()
	return self
end

function PerkTree._build(self)
	-- (a press outside the window closes it)
	local dim = new("TextButton", {
		Name = "Dim",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
	}, self.gui)
	dim.Activated:Connect(function()
		self:close()
	end)
	local win = new("TextButton", {
		Name = "Window",
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WW, WH),
		ZIndex = 2,
	}, self.gui)
	self._win = win
	self._scale = new("UIScale", {}, win)
	new("UIStroke", { Color = UITheme.AMBER, Transparency = 0.55, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, win)
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(170, 176, 184)),
	}, win)
	text(win, "UPGRADES", 30, FONT_T, WHITE, 28, 12, 300, 40)
	local sub = text(win, "Each one costs gold and takes time. More Research Centers, faster research", 14, FONT_R, GREY, 28, 48, 560, 20)
	sub.TextTruncate = Enum.TextTruncate.AtEnd
	self._sub = sub
	-- (researches on its own, the cheapest first; whatever is chosen by hand goes before)
	local auto = new("TextButton", {
		Name = "Auto",
		BorderSizePixel = 0,
		Text = "",
		TextSize = 20,
		FontFace = FONT_T,
		Position = UDim2.fromOffset(330, 12),
		Size = UDim2.fromOffset(250, 38),
		ZIndex = 6,
	}, win)
	new("UICorner", { CornerRadius = UDim.new(0, 6) }, auto)
	auto.Activated:Connect(function()
		local o = self.ctx:my()
		if o ~= nil then
			self.ctx:send({ type = "auto_perk", accept = not o.perk_auto })
			self.ctx:sfx("click", -4)
		end
	end)
	self._auto = auto
	-- (the research centers and how fast they work; the gold)
	local function chip(icon: string, col: Color3, cx: number, w: number): TextLabel
		new("ImageLabel", {
			BackgroundTransparency = 1,
			Image = UITheme.icon(icon) or "",
			ImageColor3 = col,
			Position = UDim2.fromOffset(cx, 21),
			Size = UDim2.fromOffset(28, 28),
			ZIndex = 6,
		}, win)
		return text(win, "", 22, FONT_T, col, cx + 34, 15, w, 40)
	end
	self._labs = chip("lab", BLUE, 610, 130)
	self._gold = chip("gold", UITheme.GOLD, 772, 90)
	local x = new("ImageButton", {
		BackgroundTransparency = 1,
		Image = UITheme.icon("close"),
		ImageColor3 = GREY,
		Position = UDim2.fromOffset(WW - 54, 16),
		Size = UDim2.fromOffset(36, 36),
		ZIndex = 7,
	}, win)
	x.Activated:Connect(function()
		self:close()
	end)
	self._x = x
	-- the hexagons
	self._hex = {}
	self._links = {}
	for b = 0, War.BRANCHES - 1 do
		local br = PerkTree.BRANCHES[b + 1]
		local cy = 80 + ROW_H * b + HEX / 2
		local x0 = 128 + (b % 2) * 14 + HEX / 2
		local l = text(win, br.name, 14, FONT_T, br.color, 20, cy - 18, 116, 36)
		l.TextWrapped = true
		for i = 0, War.BRANCH_SIZE - 1 do
			local p = b * War.BRANCH_SIZE + i
			local cx = x0 + i * COL_W
			if i > 0 then
				self._links[p] = new("Frame", {
					BorderSizePixel = 0,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromOffset(cx - COL_W / 2, cy),
					Size = UDim2.fromOffset(COL_W - HEX * 0.8, 4),
					ZIndex = 3,
				}, win)
			end
			local btn = new("TextButton", {
				Name = "Perk" .. p,
				BackgroundTransparency = 1,
				Text = "",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(cx, cy),
				Size = UDim2.fromOffset(HEX, HEX),
				ZIndex = 4,
			}, win)
			local sc = new("UIScale", {}, btn)
			local glow = hex(btn, "Glow", 2, 3)
			glow.Size = UDim2.fromScale(1.35, 1.35)
			glow.ImageColor3 = br.color
			local fill = hex(btn, "Fill", 0, 4)
			local edge = hex(btn, "Edge", 1, 5)
			local g = new("ImageLabel", {
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.47),
				Size = UDim2.fromScale(0.48, 0.48),
				ZIndex = 6,
			}, btn)
			glyph(g, p)
			local cost = text(btn, UITheme.fmt_cost(War.perk_cost(p)), 14, FONT_T, WHITE, 0, HEX * 0.7, HEX, 20)
			cost.TextXAlignment = Enum.TextXAlignment.Center
			btn.MouseEnter:Connect(function()
				if not self.ctx.touch then
					self:_select(p)
				end
			end)
			-- (what was pressed comes back when the pointer leaves: on its way to the button it
			-- crosses other hexagons)
			btn.MouseLeave:Connect(function()
				if not self.ctx.touch and self._sel == p and self._pin >= 0 and self._pin ~= p then
					self:_select(self._pin)
				end
			end)
			btn.SelectionGained:Connect(function()
				self:_select(p)
			end)
			btn.Activated:Connect(function()
				if self._pin == p then
					self:_buy()
				else
					self._pin = p
					self:_select(p)
					self.ctx:sfx("click", -4)
				end
			end)
			self._hex[p] = { scale = sc, glow = glow, fill = fill, edge = edge, glyph = g, cost = cost, state = "", col = br.color }
		end
	end
	-- what the chosen one does
	local card = new("Frame", {
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.95,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(706, 84),
		Size = UDim2.fromOffset(222, 392),
		ZIndex = 3,
	}, win)
	self._stripe = new("Frame", { BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3), ZIndex = 4 }, card)
	self._d_icon = new("ImageLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(18, 20),
		Size = UDim2.fromOffset(64, 64),
		ZIndex = 5,
	}, card)
	-- (its price and its time, beside the drawing)
	self._d_cost = text(card, "", 18, FONT_T, UITheme.GOLD, 96, 22, 118, 28)
	self._d_time = text(card, "", 17, FONT_B, BLUE, 96, 52, 118, 28)
	self._d_name = text(card, "", 22, FONT_T, WHITE, 18, 96, 190, 54)
	self._d_name.TextWrapped = true
	self._d_name.TextYAlignment = Enum.TextYAlignment.Top
	self._d_text = text(card, "", 17, FONT_R, Color3.fromRGB(214, 218, 222), 18, 154, 190, 158)
	self._d_text.TextWrapped = true
	self._d_text.TextYAlignment = Enum.TextYAlignment.Top
	local buy = new("TextButton", {
		BackgroundColor3 = UITheme.AMBER,
		BorderSizePixel = 0,
		Text = "",
		TextSize = 18,
		FontFace = FONT_T,
		TextColor3 = INK,
		TextWrapped = true,
		Position = UDim2.fromOffset(16, 324),
		Size = UDim2.fromOffset(190, 52),
		ZIndex = 5,
	}, card)
	buy.Activated:Connect(function()
		self:_buy()
	end)
	self._d_buy = buy
	-- the secret mission, and what is being researched
	new("Frame", {
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.88,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(28, FOOT_Y),
		Size = UDim2.fromOffset(WW - 56, 1),
		ZIndex = 3,
	}, win)
	new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = UITheme.icon("mission"),
		ImageColor3 = UITheme.AMBER,
		Position = UDim2.fromOffset(28, FOOT_Y + 16),
		Size = UDim2.fromOffset(38, 38),
		ZIndex = 5,
	}, win)
	text(win, "SECRET MISSION · 250K gold", 13, FONT_B, UITheme.AMBER, 76, FOOT_Y + 12, 300, 20)
	self._m_num = text(win, "", 16, FONT_T, WHITE, 350, FOOT_Y + 8, 116, 26)
	self._m_num.TextXAlignment = Enum.TextXAlignment.Right
	self._m_text = text(win, "", 17, FONT_B, WHITE, 76, FOOT_Y + 32, 390, 26)
	self._m_text.TextTruncate = Enum.TextTruncate.AtEnd
	new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = UITheme.icon("lab"),
		ImageColor3 = BLUE,
		Position = UDim2.fromOffset(498, FOOT_Y + 16),
		Size = UDim2.fromOffset(38, 38),
		ZIndex = 5,
	}, win)
	self._r_text = text(win, "", 17, FONT_B, WHITE, 546, FOOT_Y + 10, 300, 26)
	self._r_text.TextTruncate = Enum.TextTruncate.AtEnd
	self._r_time = text(win, "", 17, FONT_T, BLUE, 838, FOOT_Y + 10, 90, 26)
	self._r_time.TextXAlignment = Enum.TextXAlignment.Right
	local bar = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(52, 58, 64),
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(546, FOOT_Y + 38),
		Size = UDim2.fromOffset(382, 6),
		ZIndex = 4,
	}, win)
	self._r_bar = bar
	self._r_fill = new("Frame", { BackgroundColor3 = BLUE, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 5 }, bar)
	self._r_next = text(win, "", 13, FONT_R, GREY, 546, FOOT_Y + 46, 382, 18)
end

function PerkTree._select(self, p: number)
	if self._sel ~= p then
		self._sel = p
		self:refresh()
	end
end

--- War.perk_block for the player's own state.
local function block(o: any, p: number): string
	return War.perk_block(o.perks, o.gold, o.labs, o.perk_now, p)
end

--- Seconds upgrade `p` takes with the research centers there are (one, when there is none yet).
local function seconds(o: any, p: number): number
	return War.PERK_TICKS[p % War.BRANCH_SIZE] / War.lab_speed(math.max(o.labs, 1), o.perks) / Defs.TICK_RATE
end

--- What is being researched by `o`: share done 0..1 and seconds left (nil: stopped, no research center).
function PerkTree.progress(o: any, tick: number): (number, number?)
	if o.perk_end > 0 then
		local left = math.max(0, o.perk_end - tick) / Defs.TICK_RATE
		return math.clamp(1 - left / math.max(seconds(o, o.perk_now), 0.1), 0, 1), left
	end
	return math.clamp(o.perk_part, 0, 1), nil
end

function PerkTree._buy(self)
	local ctx = self.ctx
	local o = ctx:my()
	local p = self._sel
	local why = if o ~= nil then block(o, p) else "owned"
	-- (without the gold it still waits in line)
	if why ~= "" and why ~= "gold" then
		ctx:sfx("deny", -4)
		return
	end
	if self._sent == p then
		return -- (asked for already: it comes with the next events)
	end
	self._sent = p
	self._sent_t = 1.0
	ctx:send({ type = "perk", target = p })
	ctx:sfx("confirm")
	local h = self._hex[p]
	h.scale.Scale = 1.25
	TweenService:Create(h.scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

--- What is being researched (a few times a second: its bar and its seconds).
function PerkTree._research(self, o: any)
	local now = o.perk_now
	local tick = self.ctx.state.tick
	self._r_bar.Visible = now >= 0
	if now >= 0 then
		local f, left = PerkTree.progress(o, tick)
		self._r_text.Text = Tr("Researching") .. ": " .. Tr(War.PERK_NAMES[now])
		self._r_time.Text = if left ~= nil then UITheme.fmt_time(math.ceil(left)) else ""
		self._r_fill.Size = UDim2.fromScale(f, 1)
		self._r_next.Text = if left == nil
			then Tr("Stopped: you have no Research Center")
			elseif o.perk_next >= 0 then Tr("Next") .. ": " .. Tr(War.PERK_NAMES[o.perk_next])
			elseif o.perk_auto then Tr("Then the cheapest one, or the one you choose")
			else Tr("Choose the next one and it will wait in line")
	else
		self._r_time.Text = ""
		if o.perk_next >= 0 then
			self._r_text.Text = Tr("Next") .. ": " .. Tr(War.PERK_NAMES[o.perk_next])
			self._r_next.Text = Tr("Starts as soon as you have the gold")
		elseif o.perks == War.PERK_ALL then
			self._r_text.Text = Tr("Every upgrade is researched")
			self._r_next.Text = ""
		else
			self._r_text.Text = Tr(if o.labs > 0 then "Nothing being researched" else "Build a Research Center to start")
			self._r_next.Text = Tr(if o.labs > 0 and o.perk_auto then "The cheapest one starts as soon as you have the gold" elseif o.labs > 0 then "Choose an upgrade" else "It is in the build bar, beside the barracks")
		end
	end
end

function PerkTree.refresh(self)
	if not self.is_open then
		return
	end
	local o = self.ctx:my()
	if o == nil then
		return
	end
	local mask = o.perks
	if self._sent ~= nil and (War.has(mask, self._sent) or o.perk_now == self._sent or o.perk_next == self._sent) then
		self._sent = nil
	end
	self._gold.Text = UITheme.fmt_num(o.gold)
	self._auto.Visible = mask ~= War.PERK_ALL
	self._auto.Text = Tr(if o.perk_auto then "Auto-research: on" else "Auto-research: off")
	self._auto.BackgroundColor3 = if o.perk_auto then UITheme.AMBER else Color3.fromRGB(52, 58, 64)
	self._auto.TextColor3 = if o.perk_auto then INK else WHITE
	self._labs.Text = if o.labs > 0
		then string.format("%d · ×%s", o.labs, (string.gsub(string.format("%.2f", War.lab_speed(o.labs, mask)), "%.?0+$", "")))
		else "0"
	for p, h in self._hex do
		local why = block(o, p)
		local owned, open = why == "owned", why == ""
		local now, nxt = p == o.perk_now, p == o.perk_next
		-- (in its turn, whether or not there is gold or a research center for it)
		local turn = open or why == "gold" or why == "lab"
		local sel = p == self._sel
		h.fill.ImageColor3 = if owned then h.col elseif now then h.col:Lerp(INK, 0.55) else Color3.fromRGB(34, 39, 44)
		h.fill.ImageTransparency = if owned then 0.1 else 0.05
		h.edge.ImageColor3 = if sel then WHITE elseif now then BLUE elseif owned or turn or nxt then h.col else Color3.fromRGB(78, 85, 92)
		h.glyph.ImageColor3 = if owned then INK elseif turn or now or nxt then WHITE else GREY
		h.cost.Text = if owned or now then "" elseif nxt then Tr("NEXT") else UITheme.fmt_cost(War.perk_cost(p))
		h.cost.TextColor3 = if nxt then BLUE elseif open then UITheme.GOLD elseif why == "gold" then Color3.fromRGB(226, 120, 104) else GREY
		h.glow.ImageColor3 = if now then BLUE else h.col
		h.glow.ImageTransparency = if open or now then 0.45 elseif owned then 0.78 else 1
		h.open = open or now
		local l = self._links[p]
		if l ~= nil then
			local lit = War.has(mask, p - 1)
			l.BackgroundColor3 = if lit then h.col else Color3.fromRGB(70, 76, 82)
		end
	end
	local p = self._sel
	local col = self._hex[p].col
	glyph(self._d_icon, p)
	self._d_icon.ImageColor3 = col
	self._stripe.BackgroundColor3 = col
	self._d_name.Text = Tr(War.PERK_NAMES[p])
	self._d_text.Text = Tr(PerkTree.TEXTS[p])
	local why = block(o, p)
	self._d_cost.Text = Tr(UITheme.fmt_cost(War.perk_cost(p)) .. " gold")
	self._d_time.Text = UITheme.fmt_time(math.ceil(seconds(o, p)))
	self._d_time.Visible = why ~= "owned"
	local buy = self._d_buy
	local go = why == "" or why == "gold"
	local nxt = p == o.perk_next
	buy.BackgroundColor3 = if why == "" and not nxt then UITheme.AMBER else Color3.fromRGB(52, 58, 64)
	buy.TextColor3 = if why == "" and not nxt then INK else Color3.fromRGB(190, 196, 202)
	buy.TextSize = if why == "" and not nxt then 18 else 15
	buy.Text = if why == "owned"
		then Tr("RESEARCHED")
		elseif why == "active" then Tr("RESEARCHING")
		elseif why == "order" then Tr("First research") .. " " .. Tr(War.PERK_NAMES[p - 1])
		elseif why == "lab" then Tr("Build a Research Center first")
		elseif nxt then Tr("NEXT IN LINE · press to cancel")
		elseif go and o.perk_now >= 0 then Tr("RESEARCH NEXT")
		elseif why == "gold" then string.format(Tr("%s more gold needed"), UITheme.fmt_num(War.perk_cost(p) - o.gold))
		else Tr("RESEARCH")
	self:_research(o)
	local m = self.ctx.rules:mission(o)
	if m ~= nil then
		self._m_text.Text = Tr(m.text)
		self._m_num.Text = m.num
	else
		self._m_text.Text = Tr(
			if o.mission ~= nil and o.mission[5] >= War.MISSIONS_MAX
				then "All missions accomplished"
				else "The next mission is on its way"
		)
		self._m_num.Text = ""
	end
end

--- Open (if it isn't) on upgrade `p`: what a locked barracks asks for.
function PerkTree.show(self, p: number)
	self._sel = p
	self._pin = p
	if self.is_open then
		self:refresh()
	end
end

function PerkTree.apply_layout(self)
	local ctx = self.ctx
	local vp = ctx.vp
	local ins = ctx.insets
	self._scale.Scale = UITheme.scale
		* math.min(1.15, (vp.X - ins.x - ins.z - 16) / WW, (vp.Y - ins.y - ins.w - 12) / WH)
	-- (too small to read on a phone)
	self._sub.Visible = not ctx.compact
end

function PerkTree.open(self)
	if self.is_open then
		return
	end
	self.is_open = true
	self:set_visible(true)
	self:apply_layout()
	-- the one being chosen, or the first that can be started
	local o = self.ctx:my()
	if o ~= nil and self._pin < 0 and War.has(o.perks, self._sel) then
		for p = 0, War.PERK_COUNT - 1 do
			local why = block(o, p)
			if why == "" or why == "gold" then
				self._sel = p
				break
			end
		end
	end
	self:refresh()
	self:set_process(true)
	local k = self._scale.Scale
	self._scale.Scale = k * 0.92
	TweenService:Create(self._scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = k }):Play()
	self.ctx:sfx("open")
	self.opened:Fire()
end

function PerkTree.close(self)
	if not self.is_open then
		return
	end
	self.is_open = false
	self._sent = nil
	self._pin = -1
	self:set_visible(false)
	self:set_process(false)
	self.ctx:sfx("close", -6)
	self.closed:Fire()
end

function PerkTree._process(self, dt: number)
	-- what can be started breathes, and so does what is being researched
	self._t += dt
	if self._sent ~= nil then
		self._sent_t -= dt
		if self._sent_t <= 0 then
			self._sent = nil
		end
	end
	self._poll = (self._poll or 0) - dt
	if self._poll <= 0 then
		self._poll = 0.25
		self:refresh()
	end
	local k = 0.5 + 0.12 * math.sin(self._t * 4)
	for _, h in self._hex do
		if h.open then
			h.glow.ImageTransparency = k
		end
	end
end

return PerkTree
