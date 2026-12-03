-- Locale.lua: NeverQuest's own text in the player's language (1.28.25).
--
-- Text is written in English in the code and looked up here: L["Turn in"] is the client's
-- language when Locales/<language>.lua has it, else the English. Formatted text goes through
-- ns.Lf(format, ...), which falls back to the English format if a translation's placeholders
-- don't fit, so a translation can never cause an error.
--
-- Not translated on purpose: /nq check and /nq report (they're read by whoever helps you, in
-- English), and the help pages for now. Quest, NPC, item and place names are shown as the game
-- and QuestieDB give them.

local ADDON, ns = ...

local L = setmetatable({}, { __index = function(_, k) return k end })
ns.L = L
-- The client's language: what the game itself shows (zone, NPC and item names).
ns.locale = GetLocale and GetLocale() or "enUS"
if ns.locale == "enGB" then ns.locale = "enUS" end
-- NeverQuest's own language: the client's unless you pick another (Options or the setup wizard).
ns.language = ns.locale

-- Every Locales/*.lua hands its table here, whatever the client: you can pick any of them.
ns.localeTables = {}
function ns.AddLocale(codes, t)
	for code in codes:gmatch("%S+") do ns.localeTables[code] = t end
	if ns.localeTables[ns.language] == t then
		for en, tr in pairs(t) do
			if type(en) == "string" and type(tr) == "string" and tr ~= "" then rawset(L, en, tr) end
		end
	end
end

-- What you can pick, each in its own language. "auto" is the game's language.
ns.LANGUAGES = {
	{ "auto", "" }, { "enUS", "English" }, { "deDE", "Deutsch" }, { "frFR", "Français" },
	{ "esES", "Español" }, { "ptBR", "Português" }, { "ruRU", "Русский" },
}
function ns.LanguageName(code)
	for _, v in ipairs(ns.LANGUAGES) do if v[1] == code and v[2] ~= "" then return v[2] end end
	return code
end

-- Switch NeverQuest's own text to another language ("auto" or nil: the game's).
function ns.SetLanguage(code)
	if not code or code == "auto" then code = ns.locale end
	if code == "esMX" then code = "esES" end
	if code == "ptPT" then code = "ptBR" end
	if code ~= "enUS" and not ns.localeTables[code] then code = "enUS" end
	for k in pairs(L) do rawset(L, k, nil) end
	local t = ns.localeTables[code]
	if t then
		for en, tr in pairs(t) do
			if type(en) == "string" and type(tr) == "string" and tr ~= "" then rawset(L, en, tr) end
		end
	end
	ns.language = code
	return code
end

-- The choices for a Language setting.
function ns.LanguageChoices()
	local out = { { "auto", ns.Lf("Game language (%s)", ns.LanguageName(ns.locale == "esMX" and "esES" or ns.locale)) } }
	for _, v in ipairs(ns.LANGUAGES) do if v[2] ~= "" then out[#out + 1] = v end end
	return out
end

-- A text kept in English where it's stored (a saved key may be built from it, or it's read
-- before your language choice is known) and translated where it's shown: TR[text].
function ns.Mark(s) return s end

-- string.format with the translated format, or the English one if the translation's
-- placeholders don't fit what's passed.
function ns.Lf(fmt, ...)
	local tr = L[fmt]
	if tr ~= fmt then
		local ok, s = pcall(string.format, tr, ...)
		if ok then return s end
	end
	return string.format(fmt, ...)
end

-- A count in a sentence: ns.Pl(count, singular format, plural format, ...). Each form is a whole
-- sentence, so every language words both its own way.
function ns.Pl(n, one, many, ...)
	return ns.Lf(n == 1 and one or many, ...)
end

-- How many of NeverQuest's texts this client has in its language (for /nq check).
function ns.LocaleCount()
	local n = 0
	for _ in pairs(L) do n = n + 1 end
	return n
end
