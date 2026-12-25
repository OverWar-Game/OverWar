--!nonstrict
-- The custom attack: a share of each troop type (soldiers, tanks, planes), over the command bar
-- while the Attack mode is Custom (UICtx.custom). What it is left at is what every order sends until
-- the player changes it.
local UITheme = require("./UITheme")
local W = require("./Widgets")
local GlassPanel = require("./GlassPanel")
local MixBar = require("./MixBar")
local RatioSlider = require("./RatioSlider")

local SplitPanel = W.class(W.Control)

SplitPanel.STOPS = { 0.0, 0.25, 0.5, 0.75 }
SplitPanel.NAMES = { "Soldiers", "Tanks", "Planes" }

function SplitPanel.new(c: any)
	local self = setmetatable({}, SplitPanel.__mt)
	W.Control._init(self)
	self.ctx = c
	self:set_mouse_filter(W.MOUSE_IGNORE)
	self:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	local T = UITheme
	self.panel = GlassPanel.new(12.0, 8.0, T.R_LG, true, 18)
	self.panel:set_accent(T.AMBER)
	self:add_child(self.panel)
	local v = T.vbox(5)
	self.panel:add_child(v)
	--- folded away: the attack stays Custom, a small tab over the bar brings the sliders back
	self.folded = false
	local head = T.hbox(8)
	local title = T.caption("Custom attack")
	title.size_flags_horizontal = W.EXPAND_FILL
	title.size_flags_vertical = W.SHRINK_CENTER
	head:add_child(title)
	local hide = W.Button.new("Hide", "GlassButton")
	hide.pressed:Connect(function()
		self:fold(true)
	end)
	head:add_child(hide)
	self._hide = hide
	v:add_child(head)
	local tab = W.Button.new("", "GlassButton")
	tab:set_icon("layers")
	tab:set_visible(false)
	tab.pressed:Connect(function()
		self:fold(false)
	end)
	self:add_child(tab)
	self.tab = tab
	self._rows = {}
	for i = 1, 3 do
		local row = T.hbox(8)
		local ic = T.icon_rect(MixBar.ICONS[i], 16.0, MixBar.COLORS[i])
		ic.size_flags_vertical = W.SHRINK_CENTER
		row:add_child(ic)
		local name = T.label(SplitPanel.NAMES[i], 12, 700, T.TEXT_2)
		name.size_flags_vertical = W.SHRINK_CENTER
		row:add_child(name)
		local sl = RatioSlider.new(c, {
			stops = SplitPanel.STOPS,
			color = MixBar.COLORS[i],
			get = function()
				return c.split[i]
			end,
			set = function(r: number)
				c:set_split(i, r)
			end,
		})
		row:add_child(sl)
		local pct = T.label("0%", 12, 800, MixBar.COLORS[i])
		pct.size_flags_vertical = W.SHRINK_CENTER
		row:add_child(pct)
		local n = T.label("0", 12, 700, T.TEXT)
		n.size_flags_vertical = W.SHRINK_CENTER
		row:add_child(n)
		v:add_child(row)
		self._rows[i] = { name = name, slider = sl, count = n, pct = pct }
	end
	self.panel:set_visible(false)
	self:_connect(c.ratio_changed:Connect(function()
		self:refresh()
	end))
	return self
end

--- Folds the sliders away (the split stays as it is) or brings them back.
function SplitPanel.fold(self, on: boolean)
	self.folded = on
	self.ctx:sfx(if on then "close" else "open", -8)
	self:refresh()
end

--- `bottom`: distance from the screen's bottom edge to the panel's.
function SplitPanel.apply_layout(self, bottom: number)
	local ctx = self.ctx
	local T = UITheme
	local touch = ctx.touch
	for _, r in self._rows do
		T.fix_width(r.name, 62.0, W.ALIGN_LEFT, false)
		r.name:set_visible(not ctx.compact)
		r.slider:set_min_size(Vector2.new(if touch then 230 else 210, if touch then 42 else 36))
		r.slider.track_height = if touch then 26.0 else 21.0
		r.slider:queue_redraw()
		T.fix_width(r.pct, T.text_width("75%", 12, 800) + 2.0, W.ALIGN_RIGHT)
		T.fix_width(r.count, T.text_width("888.8K", 12, 700) + 2.0, W.ALIGN_RIGHT)
	end
	self._hide:set_font_size(if touch then 13 else 12)
	self._hide:set_min_size(Vector2.new(if touch then 84 else 64, if touch then 38 else 24))
	self.tab:set_font_size(if touch then 13 else 12)
	self.tab:set_min_size(Vector2.new(if touch then 190 else 180, if touch then 38 else 28))
	for _, p in { self.panel, self.tab } do
		p.anchor_left, p.anchor_right, p.anchor_top, p.anchor_bottom = 0.5, 0.5, 1.0, 1.0
		p.grow_horizontal = W.GROW_BOTH
		p.grow_vertical = W.GROW_BEGIN
		p.offset_left, p.offset_right = 0.0, 0.0
		p.offset_top, p.offset_bottom = -bottom, -bottom
		p:reset_size()
	end
	self:refresh()
end

function SplitPanel.refresh(self)
	local ctx = self.ctx
	local live = ctx.custom and ctx:alive_player()
	if not ctx.custom then
		self.folded = false
	end
	local on = live and not self.folded
	local tab_on = live and self.folded
	if tab_on ~= self.tab.visible then
		self.tab:set_visible(tab_on)
	end
	if tab_on then
		local s = ctx.split
		self.tab:set_text(string.format("Custom  ·  %d%% / %d%% / %d%%", s[1] * 100 + 0.5, s[2] * 100 + 0.5, s[3] * 100 + 0.5))
	end
	if on ~= self.panel.visible then
		self.panel:set_visible(on)
		if on then
			W.pop_in(self.panel, 0.0, 0.94, 0.2)
		end
	end
	if not on then
		return
	end
	local o = ctx:my()
	local army = if o ~= nil then o.army else nil
	for i, r in self._rows do
		r.pct:set_text(string.format("%d%%", math.floor(ctx.split[i] * 100 + 0.5)))
		r.count:set_text(UITheme.fmt_troops(if army ~= nil then army[i] * ctx.split[i] else 0))
	end
end

return SplitPanel
