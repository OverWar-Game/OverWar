--!nonstrict
-- One message of the war chat (EventFeed): the match clock, who sends it and the text, in typewriter
-- letters over a dark strip, typed letter by letter with the machine's sound (AudioDirector.typing).
-- The font is fixed-width, so the line breaks and the cursor are worked out here, not measured.
--
-- WarLine.new(category, text, clock, width, font_size, max_lines) -> node (a kit Control of its own height)
-- line:type(dt, speed) -> true while there is something left to type; line:finish(); line:set_count(n)

local Tr = (require("./Locale") :: any).t
local UITheme = require("./UITheme")
local W = require("./Widgets")

local WarLine = W.class(W.Control)

WarLine.CHARS_PER_S = 46.0
--- A breath after a full stop or a comma (in letters).
WarLine.PAUSE = { ["."] = 5, [","] = 3, [":"] = 4, ["!"] = 5 }

local INK = Color3.fromRGB(226, 232, 214)
local STAMP = "#8f9a86"
local GROUND = Color3.fromRGB(8, 12, 12)
local FONT = Enum.Font.RobotoMono

local function Defs(): any
	return UITheme.core("Defs")
end

--- Who sends a message of each category.
local function sender(category: number): string
	local D = Defs()
	if category == D.MSG_ALERT then
		return "ALERT"
	elseif category == D.MSG_BAD then
		return "FRONT"
	elseif category == D.MSG_ALLIANCE then
		return "ENVOY"
	end
	return "COMMAND"
end

local function esc(s: string): string
	s = string.gsub(s, "&", "&amp;")
	s = string.gsub(s, "<", "&lt;")
	s = string.gsub(s, ">", "&gt;")
	return s
end

local function chars_of(s: string): { string }
	local out = {}
	if utf8.len(s) == nil then
		s = string.gsub(s, "[\128-\255]", "?")
	end
	for _, c in utf8.codes(s) do
		table.insert(out, utf8.char(c))
	end
	return out
end

--- `chars` with a line break in place of the last space before each `cols` (a longer word is cut).
local function wrap(chars: { string }, cols: number): number
	local lines, start, space = 1, 1, 0
	local i = 1
	while i <= #chars do
		if chars[i] == "\n" then
			lines += 1
			start, space = i + 1, 0
		else
			if chars[i] == " " then
				space = i
			end
			if i - start + 1 > cols then
				if space > start then
					chars[space] = "\n"
					start = space + 1
				else
					table.insert(chars, i, "\n")
					start = i + 1
				end
				space = 0
				lines += 1
			end
		end
		i += 1
	end
	return lines
end

local widths: { [number]: number } = {}
local function char_width(ts: number): number
	local w = widths[ts]
	if w == nil then
		w = game:GetService("TextService"):GetTextSize(string.rep("M", 40), ts, FONT, Vector2.new(1e5, 1e5)).X / 40
		widths[ts] = w
	end
	return w
end

function WarLine.new(category: number, text: string, clock: string, width: number, font_size: number, max_lines: number?)
	local self = setmetatable({}, WarLine.__mt)
	W.Control._init(self)
	self:set_mouse_filter(W.MOUSE_IGNORE)
	local s = UITheme.scale
	local col = UITheme.color3(UITheme.msg_color(category))
	local ts = math.max(8, math.floor(font_size * s + 0.5))
	local cw = char_width(ts)
	local lh = math.floor(ts * 1.22 + 0.5)
	local px, py = math.floor(9 * s + 0.5), math.floor(4 * s + 0.5)
	local cols = math.max(12, math.floor((width * s - px * 2) / cw) - 1)
	local stamp = "[" .. clock .. "] "
	local who = Tr(sender(category)) .. ": "
	local n_stamp, n_who = #chars_of(stamp), #chars_of(who)
	local chars = chars_of(stamp .. who .. Tr(text))
	local lines = wrap(chars, cols)
	if max_lines ~= nil and lines > max_lines then
		-- (a phone: no more than so many lines)
		local seen = 1
		for i, c in chars do
			if c == "\n" then
				seen += 1
				if seen > max_lines then
					for j = #chars, i, -1 do
						chars[j] = nil
					end
					chars[#chars] = "…"
					break
				end
			end
		end
		lines = max_lines
	end
	local loud = category == Defs().MSG_ALERT
	local rich = string.format(
		'<font color="%s">%s</font><font color="#%s"><b>%s</b></font>%s',
		STAMP,
		esc(table.concat(chars, "", 1, math.min(n_stamp, #chars))),
		col:ToHex(),
		esc(table.concat(chars, "", n_stamp + 1, math.min(n_stamp + n_who, #chars))),
		esc(table.concat(chars, "", math.min(n_stamp + n_who, #chars) + 1))
	)
	self._chars = chars
	self._cw, self._lh, self._px, self._py = cw, lh, px, py
	self._at = 0.0
	self._rest = 0.0
	self._lines = lines
	self:set_min_size(Vector2.new(width, (lines * lh + py * 2) / s))
	local g = self.gui
	local ground = Instance.new("Frame")
	ground.Name = "Ground"
	ground.BorderSizePixel = 0
	ground.BackgroundColor3 = if loud then Color3.fromRGB(38, 8, 8) else GROUND
	ground.Size = UDim2.fromScale(1, 1)
	ground.Parent = g
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, math.floor(3 * s + 0.5))
	round.Parent = ground
	self:_part(ground, "BackgroundTransparency", 0.74)
	local mark = Instance.new("Frame")
	mark.Name = "Mark"
	mark.BorderSizePixel = 0
	mark.BackgroundColor3 = col
	mark.Size = UDim2.new(0, math.max(2, math.floor(3 * s + 0.5)), 1, 0)
	mark.ZIndex = 2
	mark.Parent = g
	self:_part(mark, "BackgroundTransparency", 0.95)
	local tl = Instance.new("TextLabel")
	tl.Name = "Text"
	tl.BackgroundTransparency = 1
	tl.Font = FONT
	tl.RichText = true
	tl.TextSize = ts
	tl.LineHeight = 1
	tl.TextColor3 = if loud then Color3.fromRGB(255, 214, 206) else INK
	tl.TextXAlignment = Enum.TextXAlignment.Left
	tl.TextYAlignment = Enum.TextYAlignment.Center
	tl.Position = UDim2.fromOffset(px, py)
	tl.Size = UDim2.new(1, 0, 1, -py * 2)
	tl.Text = rich
	tl.MaxVisibleGraphemes = 0
	tl.ZIndex = 2
	tl.Parent = g
	self:_part(tl, "TextTransparency", 1.0)
	self._tl = tl
	local cur = Instance.new("Frame")
	cur.Name = "Cursor"
	cur.BorderSizePixel = 0
	cur.BackgroundColor3 = col
	cur.Size = UDim2.fromOffset(math.max(3, math.floor(cw * 0.7)), math.floor(ts * 0.95))
	cur.ZIndex = 2
	cur.Parent = g
	self._cursor = cur
	self:_part(cur, "BackgroundTransparency", 0.9)
	local badge = Instance.new("TextLabel")
	badge.Name = "Count"
	badge.BackgroundTransparency = 1
	badge.Font = FONT
	badge.TextSize = ts
	badge.TextColor3 = col
	badge.Text = ""
	badge.TextXAlignment = Enum.TextXAlignment.Right
	badge.TextYAlignment = Enum.TextYAlignment.Bottom
	badge.Position = UDim2.fromOffset(0, py)
	badge.Size = UDim2.new(1, -math.floor(px * 0.6), 1, -py * 2)
	badge.ZIndex = 3
	badge.Parent = g
	self:_part(badge, "TextTransparency", 1.0)
	self._badge = badge
	self:_place_cursor(0)
	return self
end

--- The cursor after the first `n` letters.
function WarLine._place_cursor(self, n: number)
	local line, col = 0, 0
	for i = 1, n do
		if self._chars[i] == "\n" then
			line += 1
			col = 0
		else
			col += 1
		end
	end
	self._cursor.Position = UDim2.fromOffset(
		math.floor(self._px + col * self._cw + 1),
		self._py + line * self._lh + math.floor(self._lh * 0.1)
	)
end

--- Types on for `dt` seconds (`speed`: x the usual pace). False once it is all there.
function WarLine.type(self, dt: number, speed: number): boolean
	local n = #self._chars
	if self._at >= n then
		return false
	end
	local rate = WarLine.CHARS_PER_S * speed
	if self._rest > 0 then
		self._rest -= dt * rate
		return true
	end
	local before = math.floor(self._at)
	self._at = math.min(n, self._at + dt * rate)
	local now = math.floor(self._at)
	if now > before then
		self._tl.MaxVisibleGraphemes = now
		self:_place_cursor(now)
		if self._chars[now + 1] == " " then
			self._rest = WarLine.PAUSE[self._chars[now]] or 0
		end
	end
	if self._at >= n then
		self:finish()
		return false
	end
	return true
end

function WarLine.finish(self)
	self._at = #self._chars
	self._tl.MaxVisibleGraphemes = -1
	self._cursor.Visible = false
end

function WarLine.typed(self): boolean
	return self._at >= #self._chars
end

--- The same message again: how many times it has come.
function WarLine.set_count(self, n: number)
	self._badge.Text = string.format("×%d", n)
end

return WarLine
