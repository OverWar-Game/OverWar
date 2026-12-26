--!nonstrict
-- La recompensa diaria (Data/Daily): los siete días de la semana en curso, el de hoy marcado, y un botón para cobrarlo.
-- Quién puede cobrar y qué toca lo dice el servidor (inventory.daily; server/Purchases.claim_daily). Señales: closed,
-- open_crates (abrir la caja del séptimo día).
local UITheme = require("./UITheme")
local W = require("./Widgets")
local UICtx = require("./UICtx")
local Kit = require("./ShopKit")
local Popup = require("./Popup")
local Models = require("./Models")
local Signal = UITheme.core("Signal")

local DailyReward = W.class(W.Control)

--- Lo que se espera la respuesta del servidor (s).
DailyReward.WAIT_S = 12

local px, new = Kit.px, Kit.new
local rgb = Color3.fromRGB
local CENTER = Enum.TextXAlignment.Center
local BW, BH = 880, 410

function DailyReward.new(c: any)
	local self = setmetatable({}, DailyReward.__mt)
	Popup.init(self, c, "DailyReward")
	self.open_crates = Signal.new()
	local f = self.card
	self._tag = Kit.text(f, "FREE", 16, Kit.AMBER_HI, { ZIndex = 5 })
	self._title = Kit.text(f, "DAILY REWARD", 38, Kit.WHITE, { FontFace = Kit.HEAD, ZIndex = 5 })
	self._line = Kit.text(f, "The reward grows with each day in a row.", 17, Kit.GREY, { ZIndex = 5 })
	self._tiles = {}
	for i = 1, UICtx.data("Daily").DAYS do
		local t: any = { box = Kit.box(f, { ZIndex = 4 }) }
		t.plate = Kit.plate(t.box, 1)
		t.day = Kit.text(t.box, "", 15, Kit.GREY, { TextXAlignment = CENTER, ZIndex = 6 })
		t.star = Kit.icon(t.box, "star", Kit.AMBER_HI, { ZIndex = 5, AnchorPoint = Vector2.new(0.5, 0.5) })
		t.num = Kit.text(t.box, "", 24, Kit.WHITE, { FontFace = Kit.HEAD, TextXAlignment = CENTER, ZIndex = 6 })
		t.check = Kit.icon(t.box, "check", Kit.GREEN, { ZIndex = 8, AnchorPoint = Vector2.new(0.5, 0.5), Visible = false })
		self._tiles[i] = t
	end
	local last = self._tiles[#self._tiles]
	last.stage = Kit.box(last.box, { ZIndex = 5 })
	last.view = Models.view(last.stage, "crate_" .. UICtx.data("Daily").CRATE, 1)
	last.crate = Kit.text(last.box, "", 14, Kit.GREY, { TextXAlignment = CENTER, ZIndex = 6 })
	self._btn = Kit.button(c, f, "gold", 6)
	self._btn.press = function()
		self:_press()
	end
	self._crate = Kit.button(c, f, "dark", 6)
	self._crate.set("OPEN THE CRATE")
	self._crate.press = function()
		self:close()
		self.open_crates:Fire()
	end
	self._foot = Kit.text(f, "", 15, Kit.GREY, { TextXAlignment = CENTER, ZIndex = 5 })
	return self
end

function DailyReward.bind(self, s: any)
	if s == nil or self._bound == s then
		return
	end
	self._bound = s
	s.inventory_changed:Connect(function()
		self:_refresh()
	end)
	s.credits_changed:Connect(function()
		self:_refresh()
	end)
	s.daily_result:Connect(function(given: any, why: string?)
		if self._pending == nil then
			return
		end
		self._pending = nil
		if given ~= nil then
			self.ctx:sfx("unlock")
			self:_flash(UICtx.data("Daily").step(given.n))
		else
			self.ctx:sfx("deny")
			self._say = if why == "claimed" then "You already claimed today's reward." else "It couldn't be claimed. Try again in a moment."
		end
		self:_refresh()
	end)
end

function DailyReward._press(self)
	local s = self.ctx.session
	self._say = nil
	if s == nil or self._pending ~= nil then
		return
	end
	if s:claim_daily() then
		self._pending = os.clock()
	else
		self._say = "Couldn't reach the server. Try again in a moment."
	end
	self:_refresh()
end

function DailyReward._flash(self, step: number)
	local t = self._tiles[step]
	local fl = new("Frame", { BackgroundColor3 = Kit.AMBER_HI, BackgroundTransparency = 0.2, Size = UDim2.fromScale(1, 1), ZIndex = 9 }, t.box)
	Kit.tween(fl, 0.7, { BackgroundTransparency = 1 })
	task.delay(0.75, function()
		fl:Destroy()
	end)
end

function DailyReward._refresh(self)
	if not self.is_open then
		return
	end
	local Daily = UICtx.data("Daily")
	local s = self.ctx.session
	local inv = Kit.inv(self)
	local d = if s ~= nil then s:daily() else nil
	local ready, n = d ~= nil and d.ready, if d ~= nil then d.n else 1
	local step = Daily.step(n)
	local first = n - step -- (los días de las semanas anteriores)
	local crates = inv.crates_allowed == true or inv.loaded ~= true
	for i, t in self._tiles do
		local stars, crate = Daily.reward(first + i, crates)
		local done = i < step or (i == step and not ready and d ~= nil)
		local today = i == step and ready
		t.plate.color(if today then rgb(62, 48, 24) else rgb(24, 36, 48), if done then 0.6 else 1, if today then Kit.AMBER_HI else Kit.LINE, if today then 1 else 0.35)
		Kit.set(t.day, if today then "FOR TODAY" else string.format("DAY %d", i))
		t.day.TextColor3 = if today then Kit.AMBER_HI else Kit.GREY
		Kit.set(t.num, Kit.num(stars))
		t.num.TextTransparency = if done then 0.5 else 0
		t.star.ImageTransparency = if done then 0.7 else 0
		t.check.Visible = done
		if t.view ~= nil then
			t.stage.Visible = crate
			t.view.vpf.ImageTransparency = if done then 0.6 else 0
			t.crate.Visible = crate
			Kit.set(t.crate, "Campaign Crate")
		end
	end
	local streak = if d == nil then 0 elseif ready then n - 1 else n
	Kit.set(self._line, if streak > 1 then string.format("%d days in a row", streak) else "The reward grows with each day in a row.")
	if self._pending ~= nil or d == nil then
		self._btn.set("One moment…", { kind = "dark", on = false })
	elseif ready then
		self._btn.set("CLAIM", { kind = "gold" })
	else
		self._btn.set(string.format("Next one in %s", Popup.clock(d.ends_at - os.clock())), { kind = "dark", on = false })
	end
	local c = if s ~= nil and type(s.credits) == "table" then s.credits else {}
	local key = UICtx.data("Crates").credit(UICtx.data("Crates").item(Daily.CRATE))
	local has = inv.crates_allowed == true and not ready and (tonumber(c[key]) or 0) > 0
	if has ~= self._two then
		self._two = has
		self:_place_buttons()
	end
	Kit.set(self._foot, self._say or "Missing one day doesn't break your streak.")
	self._foot.TextColor3 = if self._say ~= nil then Kit.RED else Kit.GREY
end

function DailyReward._place_buttons(self)
	local two = self._two == true
	local w, gap = px(290), px(14)
	local x = math.floor((px(BW) - (if two then w * 2 + gap else w)) / 2)
	self._btn.place(x, px(306), w, px(54), if two then 22 else 25)
	self._crate.gui.Visible = two
	self._crate.place(x + w + gap, px(306), w, px(54), 22)
	if two then
		self._crate.set("OPEN THE CRATE", { kind = "gold" })
	end
end

function DailyReward.apply_layout(self)
	Popup.place(self, BW, BH)
	local m = px(32)
	local w = px(BW) - m * 2
	for _, l in { self._tag, self._title, self._line, self._foot } do
		Kit.size(l)
	end
	Kit.place(self._tag, m, px(20), w - px(60), px(20))
	Kit.place(self._title, m, px(38), w - px(60), px(46))
	Kit.place(self._line, m, px(84), w, px(22))
	local gap, big = px(8), px(168)
	local n = #self._tiles
	local tw = math.floor((w - big - gap * (n - 1)) / (n - 1))
	local th = px(164)
	for i, t in self._tiles do
		local ww = if i == n then big else tw
		Kit.place(t.box, m + (i - 1) * (tw + gap), px(122), ww, th)
		t.plate.render(ww, th, px(12))
		for _, l in { t.day, t.num, t.crate } do
			Kit.size(l)
		end
		Kit.place(t.day, 0, px(10), ww, px(20))
		if i < n then
			t.star.Position = UDim2.fromOffset(ww // 2, px(78))
			t.star.Size = UDim2.fromOffset(px(30 + i * 4), px(30 + i * 4))
			Kit.place(t.num, 0, px(118), ww, px(32))
			t.check.Position = UDim2.fromOffset(ww // 2, px(78))
		else
			local vh = px(82)
			Kit.place(t.stage, px(10), px(30), ww - px(20), vh)
			t.view.fit((ww - px(20)) / vh)
			Kit.place(t.crate, 0, px(110), ww, px(20))
			t.star.Position = UDim2.fromOffset(ww // 2 - px(38), px(145))
			t.star.Size = UDim2.fromOffset(px(22), px(22))
			Kit.place(t.num, px(16), px(130), ww - px(16), px(30))
			t.check.Position = UDim2.fromOffset(ww // 2, px(74))
		end
		t.check.Size = UDim2.fromOffset(px(46), px(46))
	end
	self:_place_buttons()
	Kit.place(self._foot, m, px(368), w, px(24))
	self:_refresh()
end

function DailyReward.open(self, from: string?)
	if self.is_open then
		return
	end
	self._pending, self._say = nil, nil
	Popup.show(self)
	Kit.report(self, "daily_open", from)
	self:apply_layout()
end

DailyReward.close = Popup.hide

--- Una vez por segundo.
function DailyReward.tick(self)
	if self._pending ~= nil and os.clock() - self._pending > DailyReward.WAIT_S then
		self._pending = nil
		self._say = "Couldn't reach the server. Try again in a moment."
	end
	self:_refresh()
end

return DailyReward
