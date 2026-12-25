--!nonstrict
-- Los textos del juego en el idioma de la cuenta de Roblox de cada jugador.
--   Locale.t(s)   el texto `s` en ese idioma (tal cual si no hay traducción)
--   Locale.lang   "es", "en", ...
-- El código escribe los textos en inglés (el lobby, en español) y se traducen al pintarlos: Widgets.Label,
-- las medidas de UITheme y los TextLabel sueltos pasan por aquí. La lógica sigue viendo el original.
-- Para añadir un idioma: un módulo como LocaleEs (inglés -> idioma) y su línea en LANGS. Los idiomas
-- que no están salen en inglés.
-- Plantillas: %d un número (con comas, K/M o reloj), %s un texto (se traduce también), %r un texto tal
-- cual (nombres), %l una lista separada por comas. En la traducción van en el mismo orden, o {1}, {2}...

local Lobby = require("./LocaleLobby")

local LANGS: { [string]: any } = {
	es = require("./LocaleEs"),
}

local Locale = {}

local CACHE_MAX = 4000

local ACCENTS = { ["á"] = "Á", ["é"] = "É", ["í"] = "Í", ["ó"] = "Ó", ["ú"] = "Ú", ["ñ"] = "Ñ", ["ü"] = "Ü" }
function Locale.upper(s: string): string
	for a, b in ACCENTS do
		s = string.gsub(s, a, b)
	end
	return string.upper(s)
end

local CLASS = { d = "([%+%-]?%d[%d%.,:]*[KMB]?)", s = "(.-)", r = "(.-)", l = "(.-)" }

local function compile(en: string, out: string): any
	local pat, kinds, lit = { "^" }, {}, 0
	local i = 1
	while i <= #en do
		local c = string.sub(en, i, i)
		if c == "%" then
			local k = string.sub(en, i + 1, i + 1)
			if CLASS[k] ~= nil then
				table.insert(pat, CLASS[k])
				table.insert(kinds, k)
				i += 2
				continue
			elseif k == "%" then
				i += 1
			end
		end
		table.insert(pat, if string.find(c, "%p") then "%" .. c else c)
		lit += 1
		i += 1
	end
	table.insert(pat, "$")
	-- la primera palabra fija descarta casi todas las plantillas sin probar el patrón
	local head = string.match(en, "^[^%%]+") or ""
	return { pat = table.concat(pat), kinds = kinds, lit = lit, out = out, head = head, nl = string.find(en, "\n", 1, true) ~= nil }
end

--- Una plantilla en mayúsculas, sin tocar sus marcas (%d, %s...).
local function upper_template(t: string): string
	t = string.gsub(t, "%%([dsrl%%])", function(k)
		return string.char(string.find("dsrl%", k, 1, true) :: number)
	end)
	t = Locale.upper(t)
	return (string.gsub(t, "[\1-\5]", function(c)
		return "%" .. string.sub("dsrl%", string.byte(c), string.byte(c))
	end))
end

--- Un traductor hecho de una tabla { [original] = traducción }.
local function translator(dict: { [string]: string }): (string) -> string
	local exact, caps, templates, caps_templates = {}, {}, {}, {}
	for en, out in dict do
		local bare = string.gsub(en, "%%%%", "")
		if string.find(bare, "%%[dsrl]") then
			table.insert(templates, compile(en, out))
			table.insert(caps_templates, compile(upper_template(en), upper_template(out)))
		else
			exact[en] = out
			caps[Locale.upper(en)] = Locale.upper(out)
		end
	end
	local function longest_first(a: any, b: any): boolean
		return if a.lit ~= b.lit then a.lit > b.lit else a.pat < b.pat
	end
	table.sort(templates, longest_first)
	table.sort(caps_templates, longest_first)
	local cache: { [string]: string } = {}
	local cached = 0
	local tr: (string) -> string

	local function parts(s: string, sep: string): string
		local list = string.split(s, sep)
		for i, p in list do
			list[i] = tr(p)
		end
		return table.concat(list, sep)
	end

	local function fill(list: { any }, s: string): string?
		-- (un texto de varios párrafos no es una frase suelta: "Build %s" se comía la tarjeta entera de la Ayuda)
		local nl = string.find(s, "\n", 1, true) ~= nil
		for _, e in list do
			if e.head ~= "" and string.sub(s, 1, #e.head) ~= e.head or nl and not e.nl then
				continue
			end
			local got = { string.match(s, e.pat) }
			if #got == 0 then
				continue
			end
			for i, k in e.kinds do
				if k == "s" then
					got[i] = tr(got[i])
				elseif k == "l" then
					got[i] = parts(got[i], ", ")
				end
			end
			local n = 0
			local out = string.gsub(e.out, "%%([dsrl%%])", function(k)
				if k == "%" then
					return "%"
				end
				n += 1
				return got[n]
			end)
			out = string.gsub(out, "{(%d)}", function(k)
				return got[tonumber(k) :: number]
			end)
			-- "El equipo rojo" va en minúscula en medio de la frase
			out = string.gsub(out, "(%l[,:]? )El equipo", "%1el equipo")
			return out
		end
		return nil
	end

	local function find(s: string): string
		local hit = exact[s] or caps[s]
		if hit == nil and s == Locale.upper(s) then
			hit = fill(caps_templates, s)
		end
		hit = hit or fill(templates, s)
		if hit ~= nil then
			return hit
		end
		for _, sep in { "\n", "  ·  ", " · " } do
			if string.find(s, sep, 1, true) then
				return parts(s, sep)
			end
		end
		return s
	end

	function tr(s: string): string
		local hit = cache[s]
		if hit ~= nil then
			return hit
		end
		if not string.find(s, "%a") then
			return s
		end
		local out = find(s)
		if cached >= CACHE_MAX then
			table.clear(cache)
			cached = 0
		end
		cache[s] = out
		cached += 1
		return out
	end
	return tr
end

local function pick(): string
	local id = "en"
	pcall(function()
		id = (game :: any):GetService("LocalizationService").RobloxLocaleId
		if (game :: any):GetService("RunService"):IsStudio() then
			-- pruebas en Studio: el atributo AF_LOCALE de Workspace ("en", "es") manda
			id = workspace:GetAttribute("AF_LOCALE") or id
		end
	end)
	local l = string.lower(string.match(tostring(id), "^%a+") or "en")
	return if LANGS[l] ~= nil then l else "en"
end

Locale.lang = pick()

local from_lobby = translator(Lobby)
local to_lang = if LANGS[Locale.lang] ~= nil then translator(LANGS[Locale.lang]) else nil

function Locale.t(s: any): any
	if type(s) ~= "string" or s == "" then
		return s
	end
	if Locale.lang == "es" then
		return (to_lang :: any)(s)
	end
	s = from_lobby(s)
	return if to_lang ~= nil then to_lang(s) else s
end

Locale._translator = translator

--- 12345 → "12,345" o, en español, "12.345".
function Locale.num(n: number): string
	local t = string.reverse((string.gsub(string.reverse(tostring(math.floor(n + 0.5))), "(%d%d%d)", "%1,")))
	t = string.gsub(t, "^,", "")
	return if Locale.lang == "es" then (string.gsub(t, ",", ".")) else t
end

return Locale
