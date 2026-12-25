--!strict
local Tr = (require("./Locale") :: any).t -- textos en el idioma del jugador
-- Port of scripts/ui/ui_theme.gd
-- AIRFRONT design system: colour tokens, the 8 px spacing scale, Rubik weights, text metrics, the
-- icon cache, style factories and widget helpers. Everything is static so any component can use it.
--
-- Roblox notes (see build/notes/ui-kit.md):
--   * Colours: tokens are Color3; a translucent colour is an RGBA {color: Color3, alpha: number}
--     made with UITheme.c(col, a) (= Godot `Color(col, a)`) or UITheme.rgba(r, g, b, a). Every kit
--     function accepts Color3 or RGBA (or a Core RGBA8 int).
--   * Sizes are Godot logical px. The kit renders them at `UITheme.scale` (set by Widgets.Root).
--   * Godot font size S (em px) -> Roblox TextSize round(S * 1.185 * scale): Roblox TextSize is the
--     line height (ascent + descent), Rubik's is 1.185 em (verified: TextBounds == TTF advances).
--   * Text is measured synchronously with a hidden TextLabel once the Rubik weights are loaded
--     (UITheme.init() yields until they are); Lune falls back to approximate metrics.

local IS_ROBLOX = (game :: any) ~= nil

local UITheme = {}

UITheme.IS_ROBLOX = IS_ROBLOX

--- Shared Core module by name (ReplicatedStorage.Airfront.Core in Roblox, src/shared/Core in Lune),
--- required once and kept. A require later in a session can fail: in some live sessions every require
--- after some moment errors "Cannot require a RobloxScript module from a non RobloxScript context"
--- (from 2026-10-10, 34.6K a day by 10-23), so the client asks for what it needs at start
--- (UICtx.prime) and the kept module answers from then on.
local _core: { [string]: any } = {}
local function core(name: string): any
	local m = _core[name]
	if m ~= nil then
		return m
	end
	if IS_ROBLOX then
		local rs = game:GetService("ReplicatedStorage")
		m = require((rs:WaitForChild("Airfront") :: any):WaitForChild("Core"):WaitForChild(name))
	else
		m = (require :: any)("../../shared/Core/" .. name)
	end
	_core[name] = m
	return m
end
UITheme.core = core

local _Defs: any = nil
local function Defs(): any
	if _Defs == nil then
		local ok, d = pcall(core, "Defs")
		_Defs = if ok then d else false
	end
	return if _Defs then _Defs else nil
end

-- =============================================================================================
-- Colours
-- =============================================================================================

export type RGBA = { color: Color3, alpha: number }

local RGBA_MT = { __type = "RGBA" }
RGBA_MT.__index = RGBA_MT

local function rgba_of(c: Color3, a: number): RGBA
	return setmetatable({ color = c, alpha = a }, RGBA_MT) :: any
end

--- Color(r, g, b, a) with components 0..1.
function UITheme.rgba(r: number, g: number, b: number, a: number?): RGBA
	return rgba_of(Color3.new(r, g, b), if a == nil then 1.0 else a)
end

--- Godot `Color(col, alpha)`: the same colour with another alpha.
function UITheme.c(col: any, alpha: number): RGBA
	return rgba_of(UITheme.color3(col), alpha)
end

function UITheme.is_rgba(x: any): boolean
	return type(x) == "table" and getmetatable(x) == RGBA_MT
end

--- Color3 of any colour value (Color3 | RGBA | RGBA8 int).
function UITheme.color3(x: any): Color3
	if typeof(x) == "Color3" then
		return x
	end
	if type(x) == "table" and x.color ~= nil then
		return x.color
	end
	if type(x) == "number" then
		local r = bit32.band(bit32.rshift(x, 24), 255)
		local g = bit32.band(bit32.rshift(x, 16), 255)
		local b = bit32.band(bit32.rshift(x, 8), 255)
		return Color3.fromRGB(r, g, b)
	end
	return Color3.new(1, 1, 1)
end

--- Alpha (0..1) of any colour value.
function UITheme.alpha(x: any): number
	if type(x) == "table" and x.alpha ~= nil then
		return x.alpha
	end
	if type(x) == "number" then
		return bit32.band(x, 255) / 255.0
	end
	return 1.0
end

function UITheme.to_rgba(x: any): RGBA
	if UITheme.is_rgba(x) then
		return x
	end
	return rgba_of(UITheme.color3(x), UITheme.alpha(x))
end

--- Godot Color.lerp (alpha included). Returns a Color3 when both inputs are opaque Color3s.
function UITheme.lerp(a: any, b: any, t: number): any
	local ca, cb = UITheme.color3(a), UITheme.color3(b)
	local c = Color3.new(ca.R + (cb.R - ca.R) * t, ca.G + (cb.G - ca.G) * t, ca.B + (cb.B - ca.B) * t)
	if typeof(a) == "Color3" and typeof(b) == "Color3" then
		return c
	end
	local aa, ab = UITheme.alpha(a), UITheme.alpha(b)
	return rgba_of(c, aa + (ab - aa) * t)
end

--- Godot Color.get_luminance().
function UITheme.luminance(x: any): number
	local c = UITheme.color3(x)
	return 0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B
end

function UITheme.equal(a: any, b: any): boolean
	if a == b then
		return true
	end
	if a == nil or b == nil then
		return false
	end
	local ca, cb = UITheme.color3(a), UITheme.color3(b)
	return math.abs(ca.R - cb.R) < 1e-4
		and math.abs(ca.G - cb.G) < 1e-4
		and math.abs(ca.B - cb.B) < 1e-4
		and math.abs(UITheme.alpha(a) - UITheme.alpha(b)) < 1e-4
end

-- --- colour tokens (same as ui_theme.gd) ------------------------------------------------------
-- (Dominio Global: sala de mando; acero oscuro, líneas finas, ámbar solo para lo importante)
UITheme.GLASS = UITheme.rgba(15 / 255, 24 / 255, 33 / 255, 0.86)
UITheme.GLASS_SOLID = UITheme.rgba(12 / 255, 19 / 255, 27 / 255, 0.96)
UITheme.GLASS_RAISED = UITheme.rgba(32 / 255, 47 / 255, 61 / 255, 0.94)
UITheme.LINE = UITheme.rgba(126 / 255, 146 / 255, 162 / 255, 0.36)
UITheme.LINE_2 = UITheme.rgba(150 / 255, 170 / 255, 186 / 255, 0.65)
UITheme.FILL = UITheme.rgba(126 / 255, 146 / 255, 162 / 255, 0.1)
UITheme.FILL_2 = UITheme.rgba(126 / 255, 146 / 255, 162 / 255, 0.22)
UITheme.TEXT = Color3.fromRGB(240, 243, 246)
UITheme.TEXT_2 = Color3.fromRGB(172, 186, 198)
UITheme.TEXT_3 = Color3.fromRGB(124, 140, 154)
UITheme.AMBER = Color3.fromRGB(222, 170, 72) -- #ffb547 primary actions
UITheme.AMBER_HI = Color3.fromRGB(240, 194, 104)
UITheme.AMBER_LO = Color3.fromRGB(150, 108, 36)
UITheme.CYAN = Color3.fromRGB(132, 180, 206) -- info
UITheme.GREEN = Color3.fromRGB(134, 192, 130)
UITheme.RED = Color3.fromRGB(222, 78, 68)
--- the solid SurrenderButton's fill, hover and lip
UITheme.SURRENDER_RED = Color3.fromRGB(152, 38, 34)
UITheme.SURRENDER_RED_HI = Color3.fromRGB(184, 52, 46)
UITheme.SURRENDER_RED_LO = Color3.fromRGB(92, 22, 20)
UITheme.ORANGE = Color3.fromRGB(224, 134, 76)
UITheme.VIOLET = Color3.fromRGB(164, 152, 210)
UITheme.GOLD = Color3.fromRGB(230, 192, 106)
UITheme.INK = Color3.fromRGB(20, 25, 31) -- text on amber
UITheme.WHITE = Color3.new(1, 1, 1)
UITheme.BLACK = Color3.new(0, 0, 0)
UITheme.CLEAR = UITheme.rgba(0, 0, 0, 0)

-- --- spacing / radii (8 px scale with a 4 px half step) -----------------------------------------
UITheme.S1 = 4
UITheme.S2 = 8
UITheme.S3 = 12
UITheme.S4 = 16
UITheme.S5 = 24
UITheme.S6 = 32
UITheme.S7 = 48
UITheme.R_SM = 2
UITheme.R_MD = 2
UITheme.R_LG = 2
--- Tope del radio de cualquier estilo plano (paneles y botones rectos).
UITheme.R_MAX = 2

--- No backdrop blur in Roblox: glass panels take the GDScript no-frost path (tint alpha + 0.08,
--- "a slightly more opaque tint reads just as well" -- what the original used on phones) plus the
--- frost path's top sheen. Without the blur a lower alpha lets map icons / roads show through
--- sharply; 0.08 keeps the territory colour tinting the glass while hiding that detail.
UITheme.GLASS_BOOST = 0.08
--- Top sheen of the frosted glass (frost shader `sheen`, 0.045 when on).
UITheme.GLASS_SHEEN = 0.045

--- Frosted (screen-sampling) glass is unavailable in Roblox (kept for API parity).
UITheme.frost_enabled = false
--- Minimum text size applied to new labels (12 on phones, 0 = off).
UITheme.min_font_size = 0

--- Current UI scale (render px per logical px). Set by Widgets.Root / UITheme.set_scale.
UITheme.scale = 1.0

-- =============================================================================================
-- Fonts & text metrics
-- =============================================================================================

UITheme.FONT_ID = 12187365977
--- Line height of Rubik in em (hhea ascender 935 + descender 250).
UITheme.LINE_EM = 1.185
--- Baseline from the top of a line, in em.
UITheme.ASCENT_EM = 0.935

local WEIGHT_ENUM: { [number]: any } = {}
if IS_ROBLOX then
	WEIGHT_ENUM = {
		[100] = Enum.FontWeight.Thin,
		[200] = Enum.FontWeight.ExtraLight,
		[300] = Enum.FontWeight.Light,
		[400] = Enum.FontWeight.Regular,
		[500] = Enum.FontWeight.Medium,
		[600] = Enum.FontWeight.SemiBold,
		[700] = Enum.FontWeight.Bold,
		[800] = Enum.FontWeight.ExtraBold,
		[900] = Enum.FontWeight.Heavy,
	}
end

local function snap_weight(w: number?): number
	local v = math.clamp(math.floor(((w or 500) + 50) / 100) * 100, 100, 900)
	return v
end
UITheme.snap_weight = snap_weight

local _fonts: { [number]: any } = {}

--- Rubik at a weight (100..900). (GDScript font(weight, spacing, tabular): spacing and tabular
--- digits are properties of the label in the kit, see Widgets.Label.)
function UITheme.font(weight: number?): any
	local w = snap_weight(weight)
	local f = _fonts[w]
	if f == nil and IS_ROBLOX then
		-- las del lobby: Oswald en titulares y cifras (800+), Roboto Condensed en lo demás. Las tablas ADV
		-- de abajo son sus anchos (medidos a TextSize 100, en em de LINE_EM).
		f = if w >= 800
			then Font.new("rbxasset://fonts/families/Oswald.json", if w >= 900 then Enum.FontWeight.Bold else Enum.FontWeight.SemiBold)
			else Font.new(
				"rbxasset://fonts/families/RobotoCondensed.json",
				if w >= 600 then Enum.FontWeight.Bold else Enum.FontWeight.Regular
			)
		_fonts[w] = f
	end
	return f
end

--- Roblox TextSize (render px) for a Godot font size (logical em px) at the current scale.
function UITheme.text_size(size: number): number
	return math.max(1, math.floor(size * UITheme.LINE_EM * UITheme.scale + 0.5))
end

--- Line height in logical px of a label of font size `size` (Godot Label min height). Godot takes
--- the font's ascent / descent from FreeType's size metrics, rounded outwards to whole pixels
--- (verified on the original's captures: a 10 px caption is 13 px tall, 11 px -> 14, 12 px -> 15).
function UITheme.line_height(size: number): number
	return math.ceil(size * UITheme.ASCENT_EM - 1e-6) + math.ceil(size * (UITheme.LINE_EM - UITheme.ASCENT_EM) - 1e-6)
end

--- Baseline offset in logical px from the top of a line (Godot: ceil(ascent)).
function UITheme.ascent(size: number): number
	return math.ceil(size * UITheme.ASCENT_EM - 1e-6)
end

--- Rubik's tabular figures (OpenType "tnum") are 0.975x as wide as its proportional "0" at every
--- weight (663 vs 680 units at 700); the kit centres each digit in a cell of that width.
UITheme.TNUM_RATIO = 0.975

--- Where Roblox puts the baseline inside a TextLabel line of TextSize `ts` (fraction of ts).
UITheme.RBX_BASELINE = 0.935 / 1.185

-- Approximate Rubik advances (em/1000) for Lune / before fonts load: digits, upper, lower, other.
local APPROX = {
	[400] = { d = 581, u = 640, l = 530, o = 330 },
	[500] = { d = 608, u = 655, l = 545, o = 335 },
	[600] = { d = 621, u = 665, l = 552, o = 340 },
	[700] = { d = 636, u = 680, l = 560, o = 345 },
	[800] = { d = 659, u = 697, l = 575, o = 350 },
	[900] = { d = 682, u = 714, l = 590, o = 355 },
}

local function approx_width(text: string, px_em: number, weight: number): number
	local t = APPROX[math.clamp(weight, 400, 900)] or APPROX[500]
	local w = 0
	for _, cp in utf8.codes(text) do
		local k
		if cp >= 48 and cp <= 57 then
			k = t.d
		elseif cp >= 65 and cp <= 90 then
			k = t.u
		elseif cp >= 97 and cp <= 122 then
			k = t.l
		else
			k = t.o
		end
		w += k
	end
	return w * px_em / 1000.0
end

-- BEGIN GENERATED METRICS (tools/uikit/make_metrics.py) --
-- Rubik advances in em/1000: ADV[weight] = {codepoint -> advance}; TNUM[weight] = tabular digit.
local ADV: { [number]: { [number]: number } } = {}
local TNUM: { [number]: number } = {}
ADV[400] = {
	[32] = 234,
	[33] = 251,
	[34] = 276,
	[35] = 559,
	[36] = 504,
	[37] = 646,
	[38] = 555,
	[39] = 127,
	[40] = 321,
	[41] = 325,
	[42] = 440,
	[43] = 507,
	[44] = 200,
	[45] = 254,
	[46] = 269,
	[47] = 272,
	[48] = 504,
	[49] = 504,
	[50] = 504,
	[51] = 504,
	[52] = 504,
	[53] = 504,
	[54] = 504,
	[55] = 504,
	[56] = 504,
	[57] = 504,
	[58] = 238,
	[59] = 207,
	[60] = 455,
	[61] = 489,
	[62] = 470,
	[63] = 431,
	[64] = 786,
	[65] = 588,
	[66] = 557,
	[67] = 579,
	[68] = 583,
	[69] = 507,
	[70] = 491,
	[71] = 603,
	[72] = 633,
	[73] = 255,
	[74] = 494,
	[75] = 556,
	[76] = 485,
	[77] = 771,
	[78] = 632,
	[79] = 613,
	[80] = 566,
	[81] = 613,
	[82] = 542,
	[83] = 529,
	[84] = 539,
	[85] = 574,
	[86] = 572,
	[87] = 778,
	[88] = 562,
	[89] = 544,
	[90] = 534,
	[91] = 256,
	[92] = 377,
	[93] = 256,
	[94] = 379,
	[95] = 414,
	[96] = 316,
	[97] = 489,
	[98] = 504,
	[99] = 472,
	[100] = 507,
	[101] = 478,
	[102] = 323,
	[103] = 503,
	[104] = 494,
	[105] = 234,
	[106] = 229,
	[107] = 460,
	[108] = 234,
	[109] = 768,
	[110] = 494,
	[111] = 513,
	[112] = 504,
	[113] = 511,
	[114] = 310,
	[115] = 465,
	[116] = 302,
	[117] = 494,
	[118] = 437,
	[119] = 664,
	[120] = 449,
	[121] = 425,
	[122] = 449,
	[123] = 313,
	[124] = 249,
	[125] = 313,
	[126] = 602,
	[161] = 236,
	[191] = 430,
	[193] = 588,
	[201] = 507,
	[205] = 255,
	[209] = 632,
	[211] = 613,
	[218] = 574,
	[220] = 574,
	[225] = 489,
	[233] = 478,
	[237] = 240,
	[241] = 494,
	[243] = 513,
	[250] = 494,
	[252] = 494,
	[183] = 248,
	[215] = 481,
	[8230] = 603,
	[8722] = 510,
	[177] = 480,
	[8217] = 148,
	[8220] = 290,
	[8221] = 294,
	[8212] = 693,
	[8211] = 585,
	[8226] = 344,
}
TNUM[400] = 504
ADV[500] = ADV[400]
TNUM[500] = 504
ADV[600] = {
	[32] = 235,
	[33] = 265,
	[34] = 309,
	[35] = 539,
	[36] = 517,
	[37] = 652,
	[38] = 591,
	[39] = 147,
	[40] = 330,
	[41] = 330,
	[42] = 464,
	[43] = 485,
	[44] = 251,
	[45] = 371,
	[46] = 297,
	[47] = 220,
	[48] = 517,
	[49] = 517,
	[50] = 517,
	[51] = 517,
	[52] = 517,
	[53] = 517,
	[54] = 517,
	[55] = 517,
	[56] = 517,
	[57] = 517,
	[58] = 280,
	[59] = 260,
	[60] = 456,
	[61] = 514,
	[62] = 464,
	[63] = 457,
	[64] = 782,
	[65] = 610,
	[66] = 573,
	[67] = 582,
	[68] = 577,
	[69] = 501,
	[70] = 485,
	[71] = 597,
	[72] = 627,
	[73] = 276,
	[74] = 501,
	[75] = 565,
	[76] = 488,
	[77] = 774,
	[78] = 625,
	[79] = 616,
	[80] = 581,
	[81] = 616,
	[82] = 565,
	[83] = 552,
	[84] = 562,
	[85] = 583,
	[86] = 590,
	[87] = 765,
	[88] = 571,
	[89] = 562,
	[90] = 542,
	[91] = 269,
	[92] = 389,
	[93] = 269,
	[94] = 399,
	[95] = 408,
	[96] = 338,
	[97] = 481,
	[98] = 505,
	[99] = 470,
	[100] = 506,
	[101] = 488,
	[102] = 334,
	[103] = 514,
	[104] = 502,
	[105] = 257,
	[106] = 251,
	[107] = 488,
	[108] = 257,
	[109] = 757,
	[110] = 502,
	[111] = 508,
	[112] = 505,
	[113] = 508,
	[114] = 338,
	[115] = 464,
	[116] = 313,
	[117] = 502,
	[118] = 459,
	[119] = 646,
	[120] = 462,
	[121] = 456,
	[122] = 462,
	[123] = 304,
	[124] = 259,
	[125] = 304,
	[126] = 569,
	[161] = 277,
	[191] = 456,
	[193] = 610,
	[201] = 501,
	[205] = 276,
	[209] = 625,
	[211] = 616,
	[218] = 583,
	[220] = 583,
	[225] = 481,
	[233] = 488,
	[237] = 268,
	[241] = 502,
	[243] = 508,
	[250] = 502,
	[252] = 502,
	[183] = 290,
	[215] = 479,
	[8230] = 677,
	[8722] = 494,
	[177] = 482,
	[8217] = 212,
	[8220] = 378,
	[8221] = 381,
	[8212] = 674,
	[8211] = 559,
	[8226] = 367,
}
TNUM[600] = 517
ADV[700] = ADV[600]
TNUM[700] = 517
ADV[800] = {
	[32] = 202,
	[33] = 200,
	[34] = 274,
	[35] = 423,
	[36] = 393,
	[37] = 793,
	[38] = 467,
	[39] = 130,
	[40] = 265,
	[41] = 254,
	[42] = 338,
	[43] = 356,
	[44] = 183,
	[45] = 300,
	[46] = 187,
	[47] = 332,
	[48] = 438,
	[49] = 315,
	[50] = 409,
	[51] = 409,
	[52] = 416,
	[53] = 405,
	[54] = 429,
	[55] = 345,
	[56] = 417,
	[57] = 428,
	[58] = 211,
	[59] = 218,
	[60] = 318,
	[61] = 353,
	[62] = 318,
	[63] = 392,
	[64] = 759,
	[65] = 434,
	[66] = 464,
	[67] = 447,
	[68] = 463,
	[69] = 354,
	[70] = 340,
	[71] = 462,
	[72] = 485,
	[73] = 234,
	[74] = 274,
	[75] = 435,
	[76] = 345,
	[77] = 561,
	[78] = 447,
	[79] = 465,
	[80] = 441,
	[81] = 465,
	[82] = 468,
	[83] = 398,
	[84] = 354,
	[85] = 467,
	[86] = 422,
	[87] = 569,
	[88] = 411,
	[89] = 395,
	[90] = 347,
	[91] = 270,
	[92] = 332,
	[93] = 260,
	[94] = 379,
	[95] = 293,
	[96] = 243,
	[97] = 376,
	[98] = 398,
	[99] = 369,
	[100] = 396,
	[101] = 371,
	[102] = 230,
	[103] = 392,
	[104] = 400,
	[105] = 207,
	[106] = 216,
	[107] = 418,
	[108] = 213,
	[109] = 595,
	[110] = 398,
	[111] = 380,
	[112] = 398,
	[113] = 396,
	[114] = 299,
	[115] = 334,
	[116] = 278,
	[117] = 396,
	[118] = 334,
	[119] = 481,
	[120] = 348,
	[121] = 352,
	[122] = 309,
	[123] = 289,
	[124] = 207,
	[125] = 296,
	[126] = 383,
	[161] = 187,
	[191] = 392,
	[193] = 434,
	[201] = 354,
	[205] = 234,
	[209] = 447,
	[211] = 465,
	[218] = 467,
	[220] = 467,
	[225] = 376,
	[233] = 371,
	[237] = 216,
	[241] = 398,
	[243] = 380,
	[250] = 396,
	[252] = 396,
	[183] = 174,
	[215] = 375,
	[8230] = 517,
	[8722] = 367,
	[177] = 371,
	[8217] = 181,
	[8220] = 342,
	[8221] = 342,
	[8212] = 796,
	[8211] = 402,
	[8226] = 367,
}
TNUM[800] = 438
ADV[900] = {
	[32] = 207,
	[33] = 207,
	[34] = 290,
	[35] = 431,
	[36] = 392,
	[37] = 812,
	[38] = 460,
	[39] = 137,
	[40] = 273,
	[41] = 265,
	[42] = 341,
	[43] = 361,
	[44] = 192,
	[45] = 312,
	[46] = 197,
	[47] = 341,
	[48] = 444,
	[49] = 314,
	[50] = 415,
	[51] = 415,
	[52] = 423,
	[53] = 411,
	[54] = 434,
	[55] = 354,
	[56] = 421,
	[57] = 434,
	[58] = 225,
	[59] = 230,
	[60] = 321,
	[61] = 357,
	[62] = 321,
	[63] = 390,
	[64] = 767,
	[65] = 444,
	[66] = 475,
	[67] = 454,
	[68] = 473,
	[69] = 361,
	[70] = 346,
	[71] = 470,
	[72] = 492,
	[73] = 243,
	[74] = 281,
	[75] = 444,
	[76] = 351,
	[77] = 568,
	[78] = 453,
	[79] = 473,
	[80] = 454,
	[81] = 473,
	[82] = 481,
	[83] = 402,
	[84] = 359,
	[85] = 475,
	[86] = 425,
	[87] = 562,
	[88] = 416,
	[89] = 398,
	[90] = 350,
	[91] = 268,
	[92] = 341,
	[93] = 261,
	[94] = 384,
	[95] = 297,
	[96] = 248,
	[97] = 384,
	[98] = 408,
	[99] = 378,
	[100] = 406,
	[101] = 379,
	[102] = 235,
	[103] = 403,
	[104] = 411,
	[105] = 214,
	[106] = 223,
	[107] = 437,
	[108] = 221,
	[109] = 608,
	[110] = 409,
	[111] = 390,
	[112] = 408,
	[113] = 407,
	[114] = 309,
	[115] = 342,
	[116] = 286,
	[117] = 407,
	[118] = 340,
	[119] = 482,
	[120] = 357,
	[121] = 361,
	[122] = 316,
	[123] = 302,
	[124] = 212,
	[125] = 306,
	[126] = 388,
	[161] = 191,
	[191] = 390,
	[193] = 444,
	[201] = 361,
	[205] = 243,
	[209] = 453,
	[211] = 473,
	[218] = 475,
	[220] = 475,
	[225] = 384,
	[233] = 379,
	[237] = 226,
	[241] = 409,
	[243] = 390,
	[250] = 407,
	[252] = 407,
	[183] = 182,
	[215] = 392,
	[8230] = 536,
	[8722] = 382,
	[177] = 390,
	[8217] = 184,
	[8220] = 350,
	[8221] = 350,
	[8212] = 801,
	[8211] = 403,
	[8226] = 386,
}
TNUM[900] = 444
-- END GENERATED METRICS --

-- Pair kerning (tools/uikit/make_kern.py -> UIKern.luau): Godot shaped letter-spaced text with the
-- font's kerning (HarfBuzz), so the per-glyph renderer applies the same pairs ("MULTIPLAYER": L|T).
local KERN_SRC: any = require("./UIKern")
local KERN: { [number]: { [number]: number } } = {}

local function kern_table(weight: number): { [number]: number }
	local w = math.clamp(weight, 400, 900)
	local t = KERN[w]
	if t ~= nil then
		return t
	end
	t = {}
	local src = nil :: any -- (UIKern es de Rubik; las fuentes nuevas van sin pares)
	if type(src) == "string" then
		for i = 1, #src - 5, 6 do
			local a, b = string.byte(src, i, i + 1)
			local v = tonumber(string.sub(src, i + 2, i + 5))
			if v ~= nil then
				t[a * 128 + b] = v
			end
		end
	end
	KERN[w] = t
	return t
end

--- Pair kerning between code points `a` and `b` in em/1000 at `weight` (0 when none).
function UITheme.kern(a: number, b: number, weight: number?): number
	if a < 32 or a > 127 or b < 32 or b > 127 then
		return 0
	end
	return kern_table(snap_weight(weight))[a * 128 + b] or 0
end

--- Exact width (em/1000 sum, tabular digits optional) from the font's own advances, or nil when a
--- character is not in the table. Proportional text includes the font's pair kerning (tabular
--- templates do not: fixed-width number boxes, like the original's tnum shaping).
local function table_width(text: string, weight: number, tabular: boolean?): number?
	local adv = ADV[math.clamp(weight, 400, 900)]
	if adv == nil then
		return nil
	end
	local tn = TNUM[math.clamp(weight, 400, 900)]
	local kt = if tabular then nil else kern_table(weight)
	local t = 0
	local prev = -1
	for _, cp in utf8.codes(text) do
		if tabular and cp >= 48 and cp <= 57 then
			t += tn
		else
			local a = adv[cp]
			if a == nil then
				return nil
			end
			t += a
		end
		if kt ~= nil and prev >= 32 and prev < 128 and cp < 128 then
			t += kt[prev * 128 + cp] or 0
		end
		prev = cp
	end
	return t
end

local _measure_label: any = nil
local _fonts_ready = false
local _cache: { [string]: number } = {}
local _cache_n = 0

local function measure_label(): any
	if _measure_label ~= nil or not IS_ROBLOX then
		return _measure_label
	end
	local holder = Instance.new("ScreenGui")
	holder.Name = "AirfrontTextMeasure"
	holder.Enabled = false
	holder.ResetOnSpawn = false
	local l = Instance.new("TextLabel")
	l.Name = "Measure"
	l.Visible = false
	l.TextWrapped = false
	l.RichText = false
	l.Size = UDim2.fromOffset(100000, 100000)
	l.Parent = holder
	local ok, pg = pcall(function()
		local lp = game:GetService("Players").LocalPlayer
		return if lp ~= nil then lp:FindFirstChildOfClass("PlayerGui") else nil
	end)
	holder.Parent = if ok and pg ~= nil then pg else game:GetService("StarterGui")
	_measure_label = l
	return l
end

--- Load the Rubik weights (yields). Call once at startup before building UI; afterwards all text
--- metrics are exact and synchronous.
-- Width of "0" at TextSize 100 per weight when Rubik is really loaded (Roblox falls back to
-- another font's metrics until it is): used to verify the load.
local PROBE_0 = { [400] = 43, [500] = 43, [600] = 44, [700] = 44, [800] = 37, [900] = 37 }
local _init_running = false

--- Fired once the Rubik weights are loaded and text metrics become exact (Widgets re-lays out
--- every tree then). UITheme.init() may be called by the app at startup (recommended: it yields
--- ~1-2 s once); if it is not, the kit starts it in the background on the first measurement and
--- uses approximate metrics until it completes -- never caching them.
UITheme.fonts_loaded = nil :: any

local function probe_ok(): boolean
	local l = measure_label()
	if l == nil then
		return false
	end
	for w, want in pairs(PROBE_0) do
		l.FontFace = UITheme.font(w)
		l.TextSize = 100
		l.TextWrapped = false
		l.Size = UDim2.fromOffset(1000000, 100000)
		l.Text = "0"
		if math.abs(l.TextBounds.X - want) > 2 then
			return false
		end
	end
	return true
end

--- Load the Rubik weights (yields). Afterwards all text metrics are exact and synchronous.
function UITheme.init()
	if _fonts_ready or not IS_ROBLOX then
		return
	end
	if _init_running then
		while _init_running do
			task.wait()
		end
		return
	end
	_init_running = true
	local TS = game:GetService("TextService")
	for attempt = 1, 20 do
		for _, w in ipairs({ 400, 500, 600, 700, 800, 900 }) do
			local p = Instance.new("GetTextBoundsParams")
			p.Text = "0"
			p.Font = UITheme.font(w)
			p.Size = 20
			pcall(function()
				TS:GetTextBoundsAsync(p)
			end)
		end
		measure_label()
		if probe_ok() then
			break
		end
		if attempt == 20 and IS_ROBLOX and game:GetService("RunService"):IsStudio() then
			-- (live: a slow font download, nothing to act on — it filled the error report)
			warn("[UITheme] Rubik metrics could not be verified; text layout may be approximate")
		end
		task.wait(0.25)
	end
	_fonts_ready = true
	_init_running = false
	table.clear(_cache)
	_cache_n = 0
	if UITheme.fonts_loaded ~= nil then
		UITheme.fonts_loaded:Fire()
	end
end

function UITheme.fonts_ready(): boolean
	return _fonts_ready
end

--- Raw width in render px of `text` at Roblox TextSize `ts` and `weight` (kerning included).
UITheme.REF_TS = 100

--- Width of `text` at Roblox TextSize REF_TS (100) in `weight`, kerning included (cached). Large
--- sizes are free of the small-size advance rounding, so scaling this down gives the font's true
--- (Godot-like, fractional) advances.
function UITheme.measure_ref(text: string, weight: number): number
	if text == "" then
		return 0
	end
	local w = snap_weight(weight)
	local key = w .. "|" .. text
	local v = _cache[key]
	if v ~= nil then
		return v
	end
	local l = if _fonts_ready then measure_label() else nil
	if l ~= nil then
		l.FontFace = UITheme.font(w)
		l.TextSize = UITheme.REF_TS
		l.TextWrapped = false
		l.Size = UDim2.fromOffset(1000000, 100000)
		-- Roblox sometimes returns a stale TextBounds (e.g. a trailing "r" missing) when the text
		-- changes from a prefix of itself; clearing it first always gives the right value.
		l.Text = ""
		l.Text = text
		v = l.TextBounds.X
	else
		-- fonts not loaded yet: approximate, do not cache, load in the background
		if IS_ROBLOX and not _init_running then
			task.spawn(UITheme.init)
		end
		return approx_width(text, UITheme.REF_TS / UITheme.LINE_EM, w)
	end
	if _cache_n > 4000 then
		table.clear(_cache)
		_cache_n = 0
	end
	_cache[key] = v
	_cache_n += 1
	return v :: number
end

--- Width in render px of `text` at Roblox TextSize `ts` (true advances, see measure_ref).
function UITheme.measure_px(text: string, ts: number, weight: number): number
	return UITheme.measure_ref(text, weight) * ts / UITheme.REF_TS
end

--- Height in logical px of `text` wrapped at `width` logical px (autowrap labels).
function UITheme.wrapped_height(text: string, size: number, weight: number, width: number): number
	return UITheme.line_height(size) * UITheme.wrapped_lines(text, size, weight, width)
end

--- Las etiquetas que miden texto partido, una por ancho: al cambiarle el tamaño a una sola, Roblox seguía
--- midiendo con el ancho de antes hasta el siguiente fotograma y los párrafos salían con menos líneas (la Ayuda, cortada).
local _wrap_labels: { [number]: any } = {}
local _wrap_labels_n = 0
local function wrap_label(holder: any, wpx: number): any
	local l = _wrap_labels[wpx]
	if l == nil then
		if _wrap_labels_n >= 40 then
			for _, old in _wrap_labels do
				old:Destroy()
			end
			table.clear(_wrap_labels)
			_wrap_labels_n = 0
		end
		l = Instance.new("TextLabel")
		l.Name = "Wrap" .. wpx
		l.Visible = false
		l.RichText = false
		l.TextWrapped = true
		l.Size = UDim2.fromOffset(wpx, 100000)
		l.Parent = holder
		_wrap_labels[wpx] = l
		_wrap_labels_n += 1
	end
	return l
end

--- Number of lines `text` takes when word-wrapped at `width` logical px.
function UITheme.wrapped_lines(text: string, size: number, weight: number, width: number): number
	text = Tr(text)
	local ts = UITheme.text_size(size)
	local s = UITheme.scale
	if text == "" then
		return 1
	end
	local l = if _fonts_ready then measure_label() else nil
	if l == nil then
		local w = approx_width(text, ts / UITheme.LINE_EM, snap_weight(weight)) / s
		return math.max(1, math.ceil(w / math.max(width, 1)))
	end
	local wpx = math.max(1, math.floor(width * s))
	local key = "wrap|" .. snap_weight(weight) .. "|" .. ts .. "|" .. wpx .. "|" .. text
	local v = _cache[key]
	if v == nil then
		local wl = wrap_label(l.Parent, wpx)
		wl.FontFace = UITheme.font(weight)
		wl.TextSize = ts
		wl.Text = ""
		wl.Text = text
		local b = wl.TextBounds
		if b.X > wpx + 1 then
			-- (medido sin partir: Roblox aún no le ha dado su ancho) a mano, sin guardarlo
			v = 0
			for _, par in string.split(text, "\n") do
				v += math.max(1, math.ceil(UITheme.measure_px(par, ts, weight) * 1.08 / wpx))
			end
			return v :: number
		end
		v = math.max(1, math.floor(b.Y / ts + 0.5))
		_cache[key] = v
		_cache_n += 1
	end
	return v :: number
end

--- Width in logical px of `text` rendered like a kit Label: Rubik at `size` / `weight`, `spacing`
--- px after every glyph, `tabular` digits (each digit as wide as "0", no kerning).
function UITheme.measure_text(text: string, size: number, weight: number?, spacing: number?, tabular: boolean?): number
	text = Tr(text)
	local w = weight or 500
	-- design-space em: layout widths do not depend on the render scale / TextSize rounding
	local k = size * UITheme.LINE_EM / UITheme.REF_TS
	local px
	-- Tabular templates ("888.8M"): the font's own advances + the tnum width (exact, what Godot's
	-- tnum shaping gives; no kerning applies between figures). Other text: Roblox's kerned width
	-- at TextSize 100, scaled (kerning like HarfBuzz); the table when fonts are not loaded / Lune.
	-- (letter-spaced text renders per glyph from the same table, so it measures from it too)
	local exact = if tabular
			or (spacing or 0) ~= 0
			or not _fonts_ready
		then table_width(text, snap_weight(w), tabular)
		else nil
	if exact ~= nil then
		px = exact / 1000 * size
	elseif tabular then
		local dw = UITheme.measure_ref("0", w) * UITheme.TNUM_RATIO
		px = 0
		for _, cp in utf8.codes(text) do
			if cp >= 48 and cp <= 57 then
				px += dw
			else
				px += UITheme.measure_ref(utf8.char(cp), w)
			end
		end
		px *= k
	else
		px = UITheme.measure_ref(text, w) * k
	end
	local sp = spacing or 0
	-- Roblox ensancha las letras pequeñas (cerca de 0.9 px por cada em de avance) y redondea TextSize:
	-- el hueco sale del tamaño que de verdad se dibuja, para que el texto no se salga del panel
	if IS_ROBLOX and sp == 0 then
		local ts = UITheme.text_size(size)
		px *= math.max(1, ts / (size * UITheme.LINE_EM * UITheme.scale)) * (1 + 0.9 / ts)
	end
	if sp ~= 0 then
		px += sp * math.max(0, utf8.len(text) or 0)
	end
	return math.ceil(px - 0.01)
end

--- Advance in render px of one character at Roblox TextSize `ts` (the font's own advances;
--- `tabular` digits take the tnum width). Used for tabular glyph layout.
function UITheme.char_adv_px(ch: string, ts: number, weight: number, tabular: boolean?): number
	local w = snap_weight(weight)
	local em = ts / UITheme.LINE_EM
	local cp = utf8.codepoint(ch)
	if tabular and cp >= 48 and cp <= 57 then
		local tn = TNUM[math.clamp(w, 400, 900)]
		if tn then
			return tn / 1000 * em
		end
	end
	local adv = ADV[math.clamp(w, 400, 900)]
	local a = adv and adv[cp]
	if a then
		return a / 1000 * em
	end
	return UITheme.measure_px(ch, ts, w)
end

--- GDScript text_width(template, size, weight = 700): width in logical px of `template` in Rubik
--- with tabular digits (templates like "888.8M" size fixed-width number boxes).
function UITheme.text_width(template: string, size: number, weight: number?, spacing: number?): number
	return UITheme.measure_text(template, size, weight or 700, spacing, true)
end

--- Pen positions (render px, fractional) of every glyph of `text` at TextSize `ts`: {x0, x1, ...}
--- (1-based, one per UTF-8 character) and the total advance. From the font's own advances plus its
--- pair kerning, like HarfBuzz shaped the original (Roblox's TextBounds of prefixes is not reliable).
function UITheme.glyph_positions(text: string, ts: number, weight: number): ({ number }, number)
	local xs = {}
	local x = 0
	local em = ts / UITheme.LINE_EM
	local kt = kern_table(snap_weight(weight))
	local prev = -1
	for _, cp in utf8.codes(text) do
		if prev >= 32 and prev < 128 and cp < 128 then
			local k = kt[prev * 128 + cp]
			if k ~= nil then
				x += k / 1000 * em
			end
		end
		table.insert(xs, x)
		x += UITheme.char_adv_px(utf8.char(cp), ts, weight, false)
		prev = cp
	end
	return xs, x
end

-- =============================================================================================
-- Scale
-- =============================================================================================

UITheme.DESIGN_W = 1600
UITheme.DESIGN_H = 900

--- UI scale for a viewport (render px). The original laid the HUD out in logical px on a 1600x900
--- design (Airship desktop); desktop screens scale that design to fit (1920x1080 -> 1.2,
--- 1366x768 -> 0.853, clamped to [0.75, 2.5]). Touch devices (phones / tablets) keep 1:1 points
--- like the original (so the phone layout rules apply) and only scale up on very large screens.
function UITheme.ui_scale(viewport: Vector2, touch_device: boolean?): number
	local s = math.min(viewport.X / UITheme.DESIGN_W, viewport.Y / UITheme.DESIGN_H)
	if touch_device then
		return math.clamp(s, 1.0, 2.0)
	end
	return math.clamp(s, 0.75, 2.5)
end

function UITheme.set_scale(s: number)
	UITheme.scale = s
end

-- =============================================================================================
-- Icons
-- =============================================================================================

local _icons: any = nil

--- Asset id of a white UI glyph (assets/icons/ui, assets/ui, "hud_*", "app_icon"), or nil when
--- the assets manifest does not have it (callers degrade gracefully: no icon).
--- Icons every Roblox client ships (rbxasset textures, white: tint with ImageColor3).
UITheme.BUILTIN_ICONS = {
	robux = "rbxasset://textures/ui/common/robux@3x.png",
}

local _crate_art: any = nil
--- The cosmetic crate's 2D art (Assets/CrateArt: white masks; the chest itself is 3D, ChestView).
function UITheme.crate_art(): any
	if _crate_art == nil then
		_crate_art = {}
		local ok, m = pcall(function()
			if IS_ROBLOX then
				return require((game:GetService("ReplicatedStorage"):WaitForChild("Airfront") :: any).Assets.CrateArt) :: any
			end
			return (require :: any)("../../shared/Assets/CrateArt")
		end)
		if ok and type(m) == "table" then
			_crate_art = m
		end
	end
	return _crate_art
end

function UITheme.icon(icon_name: string): string?
	local builtin = UITheme.BUILTIN_ICONS[icon_name]
	if builtin ~= nil then
		return builtin
	end
	if icon_name == "crate" then
		return UITheme.crate_art().icon
	end
	if _icons == nil then
		_icons = {}
		if IS_ROBLOX then
			local ok, m = pcall(function()
				local rs = game:GetService("ReplicatedStorage")
				local assets = (rs:WaitForChild("Airfront") :: any):FindFirstChild("Assets")
				local mod = assets and assets:FindFirstChild("UiIcons")
				return if mod then require(mod) :: any else nil
			end)
			if ok and type(m) == "table" then
				_icons = table.clone(m)
			end
			-- the Arsenal's glyphs (Assets/ArsenalArt.ui: artillery, mega, star, lock...)
			local ok2, a = pcall(function()
				local rs = game:GetService("ReplicatedStorage")
				local assets = (rs:WaitForChild("Airfront") :: any):FindFirstChild("Assets")
				local mod = assets and assets:FindFirstChild("ArsenalArt")
				return if mod then require(mod) :: any else nil
			end)
			if ok2 and type(a) == "table" and type(a.ui) == "table" then
				for k, v in a.ui do
					if _icons[k] == nil then
						_icons[k] = v
					end
				end
			end
			-- the structures' and units' glyphs as the map draws them (Assets/MapSprites.ui: city, port,
			-- warship, atom...), over the ones above, so the build bar and the menus show what the map
			-- shows (2026-10-25)
			local ok3, s = pcall(function()
				local rs = game:GetService("ReplicatedStorage")
				local assets = (rs:WaitForChild("Airfront") :: any):FindFirstChild("Assets")
				local mod = assets and assets:FindFirstChild("MapSprites")
				return if mod then require(mod) :: any else nil
			end)
			if ok3 and type(s) == "table" and type(s.ui) == "table" then
				for k, v in s.ui do
					_icons[k] = v
				end
			end
		else
			local ok, m = pcall(function()
				return (require :: any)("../../shared/Assets/UiIcons")
			end)
			if ok and type(m) == "table" then
				_icons = m
			end
		end
	end
	local id = _icons[icon_name]
	return if type(id) == "string" and id ~= "" then id else nil
end

-- =============================================================================================
-- Colours by meaning
-- =============================================================================================

function UITheme.msg_color(category: number): Color3
	local D = Defs()
	local good, bad, alert, alliance = 1, 2, 3, 4
	if D then
		good, bad, alert, alliance = D.MSG_GOOD, D.MSG_BAD, D.MSG_ALERT, D.MSG_ALLIANCE
	end
	if category == good then
		return UITheme.GREEN
	elseif category == bad then
		return UITheme.ORANGE
	elseif category == alert then
		return UITheme.RED
	elseif category == alliance then
		return UITheme.VIOLET
	end
	return UITheme.CYAN
end

function UITheme.msg_icon(category: number): string
	local D = Defs()
	local good, bad, alert, alliance = 1, 2, 3, 4
	if D then
		good, bad, alert, alliance = D.MSG_GOOD, D.MSG_BAD, D.MSG_ALERT, D.MSG_ALLIANCE
	end
	if category == good then
		return "crown"
	elseif category == bad then
		return "attack"
	elseif category == alert then
		return "target"
	elseif category == alliance then
		return "alliance"
	end
	return "info"
end

--- A readable UI variant of a nation colour (lifted when very dark). Accepts Color3 / RGBA8 int.
function UITheme.owner_ui_color(col: any): Color3
	local c = UITheme.color3(col)
	local l = UITheme.luminance(c)
	if l < 0.32 then
		return UITheme.lerp(c, UITheme.WHITE, 0.32 - l + 0.1)
	end
	return c
end

-- =============================================================================================
-- Style factories (StyleBoxFlat equivalents, drawn by Widgets)
-- =============================================================================================

export type Style = {
	kind: string, -- "flat" | "empty"
	bg: RGBA,
	radius: number,
	border: RGBA,
	bw: number,
	bw_bottom: number?, -- extra bottom border ("lip")
	mh: number,
	mv: number,
	margin: { number }?, -- explicit content margins {left, top, right, bottom}
	draw_center: boolean,
	shadow: { size: number, alpha: number, offset_y: number }?,
}

function UITheme.flat(bg: any, radius: number?, border: any?, bw: number?, mh: number?, mv: number?): Style
	return {
		kind = "flat",
		bg = UITheme.to_rgba(bg),
		radius = math.min(radius or UITheme.R_MD, UITheme.R_MAX),
		border = if border ~= nil then UITheme.to_rgba(border) else UITheme.CLEAR,
		bw = bw or 0,
		mh = mh or 0,
		mv = mv or 0,
		draw_center = true,
	}
end

function UITheme.empty_box(mh: number?, mv: number?): Style
	return {
		kind = "empty",
		bg = UITheme.CLEAR,
		radius = 0,
		border = UITheme.CLEAR,
		bw = 0,
		mh = mh or 0,
		mv = mv or 0,
		draw_center = false,
	}
end

function UITheme.shadow_box(radius: number, size: number?, alpha: number?, offset_y: number?): Style
	local s = UITheme.empty_box()
	s.kind = "flat"
	s.radius = math.min(radius, UITheme.R_MAX)
	s.shadow = { size = size or 18, alpha = alpha or 0.45, offset_y = offset_y or 6.0 }
	return s
end

--- Copy of a style (StyleBoxFlat.duplicate()).
function UITheme.dup(s: Style): Style
	local t = table.clone(s) :: any
	if s.margin then
		t.margin = table.clone(s.margin)
	end
	if s.shadow then
		t.shadow = table.clone(s.shadow)
	end
	return t
end

--- Content margins of a style: left, top, right, bottom.
function UITheme.margins(s: Style?): (number, number, number, number)
	if s == nil then
		return 0, 0, 0, 0
	end
	if s.margin then
		return s.margin[1], s.margin[2], s.margin[3], s.margin[4]
	end
	return s.mh, s.mv, s.mh, s.mv
end

-- =============================================================================================
-- Theme (button variations: normal / hover / pressed / hover_pressed / disabled styles + colours)
-- =============================================================================================

local _theme: any = nil

local function button_styles(
	t: any,
	typ: string,
	n: any,
	h: any,
	p: any,
	border: any,
	border_h: any,
	fg: Color3,
	weight: number,
	radius: number?,
	mh: number?
)
	local r = radius or UITheme.R_MD
	local m = mh or 16.0
	local nb, hb = UITheme.to_rgba(border), UITheme.to_rgba(border_h)
	local na = UITheme.to_rgba(n)
	local v = {
		styles = {
			normal = UITheme.flat(n, r, nb, if nb.alpha > 0 then 1 else 0, m, 8.0),
			hover = UITheme.flat(h, r, hb, if hb.alpha > 0 then 1 else 0, m, 8.0),
			pressed = UITheme.flat(p, r, hb, if hb.alpha > 0 then 1 else 0, m, 8.0),
			hover_pressed = UITheme.flat(p, r, hb, if hb.alpha > 0 then 1 else 0, m, 8.0),
			disabled = UITheme.flat(
				UITheme.c(na.color, na.alpha * 0.5),
				r,
				UITheme.c(nb.color, nb.alpha * 0.5),
				if nb.alpha > 0 then 1 else 0,
				m,
				8.0
			),
		},
		colors = {
			font_color = fg,
			font_hover_color = UITheme.TEXT,
			font_pressed_color = UITheme.TEXT,
			font_hover_pressed_color = UITheme.TEXT,
			font_disabled_color = UITheme.c(fg, 0.35),
			icon_normal_color = fg,
			icon_hover_color = UITheme.TEXT,
			icon_pressed_color = UITheme.TEXT,
			icon_hover_pressed_color = UITheme.TEXT,
			icon_disabled_color = UITheme.c(fg, 0.35),
		},
		font_weight = weight,
		font_spacing = 1,
		font_size = 15,
		h_separation = 10,
	}
	t[typ] = v
	return v
end

--- Button variations (GDScript theme(): PrimaryButton, GlassButton, GhostButton, DangerButton,
--- ChipButton; "Button" = glass look).
function UITheme.theme(): any
	if _theme ~= nil then
		return _theme
	end
	local t = {}
	button_styles(
		t,
		"Button",
		UITheme.FILL,
		UITheme.FILL_2,
		UITheme.rgba(1, 1, 1, 0.03),
		UITheme.LINE,
		UITheme.LINE_2,
		UITheme.TEXT,
		600
	)
	button_styles(
		t,
		"GlassButton",
		UITheme.FILL,
		UITheme.FILL_2,
		UITheme.rgba(1, 1, 1, 0.03),
		UITheme.LINE,
		UITheme.LINE_2,
		UITheme.TEXT,
		600
	)
	-- the dock beside the map (WarDock): a dark plate nothing shows through, whatever country is under it
	local dock = button_styles(
		t,
		"DockButton",
		UITheme.rgba(11 / 255, 18 / 255, 26 / 255, 0.95),
		UITheme.rgba(30 / 255, 44 / 255, 58 / 255, 0.98),
		UITheme.rgba(6 / 255, 11 / 255, 17 / 255, 0.98),
		UITheme.rgba(150 / 255, 170 / 255, 186 / 255, 0.6),
		UITheme.AMBER,
		UITheme.TEXT,
		700
	)
	dock.colors.icon_normal_color = UITheme.AMBER_HI
	dock.colors.icon_hover_color = UITheme.AMBER_HI
	dock.colors.font_disabled_color = UITheme.TEXT_2
	dock.colors.icon_disabled_color = UITheme.TEXT_2
	dock.styles.disabled = dock.styles.normal
	local alarm = button_styles(
		t,
		"DockDangerButton",
		UITheme.rgba(92 / 255, 22 / 255, 26 / 255, 0.96),
		UITheme.rgba(124 / 255, 30 / 255, 34 / 255, 0.98),
		UITheme.rgba(70 / 255, 16 / 255, 20 / 255, 0.98),
		UITheme.RED,
		UITheme.RED,
		UITheme.TEXT,
		700
	)
	alarm.styles.disabled = alarm.styles.normal
	-- the next public match (title): glass with a cyan accent so it stands out next to Play Solo
	button_styles(
		t,
		"PublicButton",
		UITheme.c(UITheme.CYAN, 0.1),
		UITheme.c(UITheme.CYAN, 0.18),
		UITheme.c(UITheme.CYAN, 0.06),
		UITheme.c(UITheme.CYAN, 0.55),
		UITheme.c(UITheme.CYAN, 0.9),
		UITheme.TEXT,
		600
	)
	local ghost = button_styles(
		t,
		"GhostButton",
		UITheme.rgba(1, 1, 1, 0.0),
		UITheme.FILL,
		UITheme.rgba(1, 1, 1, 0.03),
		UITheme.CLEAR,
		UITheme.CLEAR,
		UITheme.TEXT_2,
		600
	)
	ghost.colors.font_hover_color = UITheme.TEXT
	ghost.colors.icon_hover_color = UITheme.TEXT
	button_styles(
		t,
		"DangerButton",
		UITheme.c(UITheme.RED, 0.14),
		UITheme.c(UITheme.RED, 0.26),
		UITheme.c(UITheme.RED, 0.08),
		UITheme.c(UITheme.RED, 0.45),
		UITheme.c(UITheme.RED, 0.8),
		Color3.new(1.0, 0.78, 0.8),
		700
	)
	local chip = button_styles(
		t,
		"ChipButton",
		UITheme.rgba(1, 1, 1, 0.04),
		UITheme.FILL_2,
		UITheme.c(UITheme.AMBER, 0.2),
		UITheme.LINE,
		UITheme.LINE_2,
		UITheme.TEXT_2,
		600,
		999,
		14.0
	)
	chip.styles.hover_pressed = UITheme.flat(UITheme.c(UITheme.AMBER, 0.26), 999, UITheme.AMBER, 1, 14.0, 6.0)
	chip.styles.pressed = UITheme.flat(UITheme.c(UITheme.AMBER, 0.2), 999, UITheme.c(UITheme.AMBER, 0.9), 1, 14.0, 6.0)
	chip.colors.font_pressed_color = UITheme.AMBER_HI
	chip.colors.font_hover_pressed_color = UITheme.AMBER_HI
	chip.font_size = 13

	-- Primary: warm amber with a darker lip.
	local pn = UITheme.flat(UITheme.AMBER, UITheme.R_MD, UITheme.AMBER_HI, 1, 22.0, 10.0)
	local ph = UITheme.dup(pn)
	ph.bg = UITheme.to_rgba(UITheme.AMBER_HI)
	local pp =
		UITheme.flat(UITheme.lerp(UITheme.AMBER_LO, UITheme.AMBER, 0.5), UITheme.R_MD, UITheme.CLEAR, 0, 22.0, 10.0)
	local pd = UITheme.flat(UITheme.rgba(1, 1, 1, 0.08), UITheme.R_MD, UITheme.LINE, 1, 22.0, 10.0)
	t.PrimaryButton = {
		styles = { normal = pn, hover = ph, pressed = pp, hover_pressed = pp, disabled = pd },
		colors = {
			font_color = UITheme.INK,
			font_hover_color = UITheme.INK,
			font_pressed_color = UITheme.INK,
			font_hover_pressed_color = UITheme.INK,
			font_disabled_color = UITheme.TEXT_3,
			icon_normal_color = UITheme.INK,
			icon_hover_color = UITheme.INK,
			icon_pressed_color = UITheme.INK,
			icon_hover_pressed_color = UITheme.INK,
			icon_disabled_color = UITheme.INK,
		},
		font_weight = 800,
		font_spacing = 2,
		font_size = 17,
		h_separation = 10,
	}
	-- Surrender: solid red with a darker lip, shaped like Primary (the game menu's SURRENDER, made big and
	-- red on 2026-10-19). DangerButton is only a red tint.
	local sn = UITheme.flat(UITheme.SURRENDER_RED, UITheme.R_MD, UITheme.c(UITheme.RED, 0.8), 1, 22.0, 10.0)
	local sh = UITheme.dup(sn)
	sh.bg = UITheme.to_rgba(UITheme.SURRENDER_RED_HI)
	local sp = UITheme.flat(
		UITheme.lerp(UITheme.SURRENDER_RED_LO, UITheme.SURRENDER_RED, 0.5),
		UITheme.R_MD,
		UITheme.CLEAR,
		0,
		22.0,
		10.0
	)
	local white = Color3.new(1, 1, 1)
	t.SurrenderButton = {
		styles = { normal = sn, hover = sh, pressed = sp, hover_pressed = sp, disabled = pd },
		colors = {
			font_color = white,
			font_hover_color = white,
			font_pressed_color = white,
			font_hover_pressed_color = white,
			font_disabled_color = UITheme.TEXT_3,
			icon_normal_color = white,
			icon_hover_color = white,
			icon_pressed_color = white,
			icon_hover_pressed_color = white,
			icon_disabled_color = UITheme.TEXT_3,
		},
		font_weight = 800,
		font_spacing = 2,
		font_size = 17,
		h_separation = 10,
	}
	_theme = t
	return t
end

-- =============================================================================================
-- Widget helpers (return Widgets nodes; see Widgets.luau)
-- =============================================================================================

local _W: any = nil
local function W(): any
	if _W == nil then
		_W = require("./Widgets") :: any
	end
	return _W
end

function UITheme.label(text: string, size: number?, weight: number?, color: any?, spacing: number?): any
	local l = W().Label.new(text)
	l:set_mouse_filter(W().MOUSE_IGNORE)
	UITheme.style_label(l, size or 15, weight or 500, if color ~= nil then color else UITheme.TEXT, spacing or 0)
	return l
end

function UITheme.style_label(l: any, size: number, weight: number?, color: any?, spacing: number?)
	l:set_font(weight or 500, spacing or 0)
	l.base_fs = size
	l:set_font_size(math.max(size, UITheme.min_font_size))
	l:set_color(if color ~= nil then color else UITheme.TEXT)
end

--- Small upper-case caption ("TROOPS", "GOLD"...).
function UITheme.caption(text: string, size: number?, color: any?): any
	return UITheme.label(string.upper(text), size or 11, 700, if color ~= nil then color else UITheme.TEXT_3, 1)
end

--- Only re-applies a colour that really changed (GDScript set_font_color).
function UITheme.set_font_color(c: any, col: any, _prop: string?)
	if c.set_color then
		c:set_color(col)
	end
end

--- Lock a label to a fixed width: it clips instead of growing its container and (tabular) draws
--- digits in equal-width cells so animated numbers do not jitter.
function UITheme.fix_width(l: any, w: number, align: number?, tabular: boolean?)
	local tab = if tabular == nil then true else tabular
	l.clip_text = true
	l.text_overrun_behavior = if tab then W().OVERRUN_NONE else W().OVERRUN_ELLIPSIS
	l:set_min_size(Vector2.new(w, l.custom_minimum_size.Y))
	l.size_flags_horizontal = W().SHRINK_BEGIN
	l.horizontal_alignment = align or W().ALIGN_LEFT
	-- Roblox cannot use Rubik's tabular glyphs (its "1" has a foot there); equal-width digit
	-- cells are only used where numbers roll (CountLabel, clocks: `l.rolling = true`), which
	-- keeps them from jittering; static numbers render proportionally.
	l:set_tabular(tab and l.rolling == true)
	if tab and l.spacing ~= 0 then
		-- GDScript swaps in font(weight, 0, tabular): tabular labels lose their letter spacing
		l:set_font(l.weight, 0)
	end
	l:update_minimum_size()
end

function UITheme.icon_rect(icon_name: string, px: number, color: any?): any
	local r = W().Icon.new(icon_name)
	r:set_min_size(Vector2.new(px, px))
	r:set_color(if color ~= nil then color else UITheme.TEXT)
	r:set_mouse_filter(W().MOUSE_IGNORE)
	return r
end

function UITheme.hbox(sep: number?): any
	local b = W().Box.new(false)
	b.separation = if sep == nil then UITheme.S2 else sep
	b:set_mouse_filter(W().MOUSE_IGNORE)
	return b
end

function UITheme.vbox(sep: number?): any
	local b = W().Box.new(true)
	b.separation = if sep == nil then UITheme.S1 else sep
	b:set_mouse_filter(W().MOUSE_IGNORE)
	return b
end

--- Button in one of the theme variations: PrimaryButton, GlassButton, GhostButton, DangerButton,
--- ChipButton.
function UITheme.button(text: string, variation: string?, icon_name: string?, min_h: number?): any
	local b = W().Button.new(text, variation or "GlassButton")
	b:set_min_size(Vector2.new(0, min_h or 44.0))
	if icon_name ~= nil and icon_name ~= "" then
		b:set_icon(icon_name)
		b.expand_icon = false
		b:add_theme_constant_override("icon_max_width", 20)
	end
	return b
end

local _finger: boolean? = nil
--- El lado de un botón pequeño (cerrar, expulsar...): `n`, o lo que pide un dedo en pantallas táctiles.
function UITheme.tap(n: number, finger: number?): number
	if _finger == nil then
		local UIS = if IS_ROBLOX then game:GetService("UserInputService") else nil
		local cam = if IS_ROBLOX then workspace.CurrentCamera else nil
		-- (un móvil con ratón conectado sigue siendo pequeño)
		_finger = UIS ~= nil and UIS.TouchEnabled and (not UIS.MouseEnabled or cam ~= nil and cam.ViewportSize.Y < 500)
	end
	return if _finger then math.max(n, finger or 44) else n
end

--- A thin vertical divider line.
function UITheme.vdivider(h: number?): any
	local d = W().ColorRect.new(UITheme.LINE)
	d:set_min_size(Vector2.new(1.0, h or 36.0))
	d.size_flags_vertical = W().SHRINK_CENTER
	d:set_mouse_filter(W().MOUSE_IGNORE)
	return d
end

function UITheme.hdivider(): any
	local d = W().ColorRect.new(UITheme.LINE)
	d:set_min_size(Vector2.new(0.0, 1.0))
	d:set_mouse_filter(W().MOUSE_IGNORE)
	return d
end

--- Rounded colour swatch (nation colour chip).
function UITheme.swatch(c: any, px: number?, radius: number?): any
	local p = W().Panel.new()
	local s = px or 12.0
	p:set_min_size(Vector2.new(s, s))
	p.size_flags_vertical = W().SHRINK_CENTER
	p:set_mouse_filter(W().MOUSE_IGNORE)
	p:add_theme_stylebox_override("panel", UITheme.flat(c, radius or 3, UITheme.rgba(1, 1, 1, 0.35), 1))
	return p
end

function UITheme.set_swatch_color(p: any, c: any)
	local sb = p:get_theme_stylebox("panel")
	if sb ~= nil and not UITheme.equal(sb.bg, c) then
		local n = UITheme.dup(sb)
		n.bg = UITheme.to_rgba(c)
		p:add_theme_stylebox_override("panel", n)
	end
end

-- =============================================================================================
-- Formatting
-- =============================================================================================

local function round(x: number): number
	return if x >= 0 then math.floor(x + 0.5) else -math.floor(-x + 0.5)
end

local function format_troops(value: number): string
	local D = Defs()
	if D and D.format_troops then
		return D.format_troops(value)
	end
	local v = math.abs(value)
	local s
	if v >= 1000000 then
		s = if v < 10000000 then string.format("%.2fM", v / 1000000) else string.format("%.1fM", v / 1000000)
	elseif v >= 1000 then
		s = if v < 100000 then string.format("%.1fK", v / 1000) else string.format("%dK", math.floor(v / 1000))
	else
		s = tostring(math.floor(v))
	end
	return (if value < 0 then "-" else "") .. s
end

function UITheme.fmt_num(v: number): string
	return format_troops(v)
end

--- Troops as players see them (Core/NumberFormat: render_troops = the internal count / 10, floored
--- like render_number, so a 25,000-troop start reads "2.50K"). Gold and other numbers use fmt_num.
function UITheme.fmt_troops(v: number): string
	return core("NumberFormat").render_troops(v)
end

--- Compact price: 50K, 125K, 1M, 1.5M, 25M.
function UITheme.fmt_cost(v: number): string
	if v >= 1000000 then
		local m = v / 1000000
		return if math.abs(m - round(m)) < 0.05 then string.format("%dM", round(m)) else string.format("%.1fM", m)
	end
	if v >= 1000 then
		local k = v / 1000
		return if (k >= 10 or math.abs(k - round(k)) < 0.05)
			then string.format("%dK", round(k))
			else string.format("%.1fK", k)
	end
	return tostring(math.floor(v))
end

function UITheme.fmt_pct(share: number): string
	local p = share * 100
	if p >= 10 then
		return string.format("%.1f%%", p)
	end
	return if p > 0 and p < 1 then string.format("%.2f%%", p) else string.format("%.1f%%", p)
end

function UITheme.fmt_time(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	if s >= 3600 then
		return string.format("%d:%02d:%02d", s // 3600, (s // 60) % 60, s % 60)
	end
	return string.format("%d:%02d", s // 60, s % 60)
end

function UITheme.fmt_rate(v: number): string
	if math.abs(v) < 0.5 then
		return "±0/s"
	end
	return (if v > 0 then "+" else "−") .. format_troops(math.abs(v)) .. "/s"
end

return UITheme
