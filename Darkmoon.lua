-- NeverQuest: the Darkmoon Faire (/nq faire). Where the Faire is and when, what each of its people
-- takes in trade for prize tickets, and how much of it you have; the window is DarkmoonUI.lua.
--
-- In WoW Forever the Faire works as it did in Classic: it sets up on the first Friday of the month,
-- opens the Monday after for a week, and takes turns between Elwynn Forest (odd months: November
-- 2026, January 2027) and Mulgore (even months: December 2026, February 2027). Seeing one of its
-- people somewhere settles where it is that month, whatever the rule says.
local _, ns = ...
local TR = ns.L
local DM = {}
ns.Darkmoon = DM

DM.FACTION = 909      -- Darkmoon Faire reputation
DM.TICKET = 19182     -- Darkmoon Faire Prize Ticket
DM.SILAS = 14823      -- Silas Darkmoon, in the middle of the grounds

-- The two sites, with the middle of the grounds (QuestieDB's Silas Darkmoon). name: when the game
-- can't name the map.
DM.SITES = {
	elwynn = { key = "elwynn", map = 1429, x = 0.419, y = 0.698, name = "Elwynn Forest" },
	mulgore = { key = "mulgore", map = 1412, x = 0.381, y = 0.449, name = "Mulgore" },
}
-- Which site a month's Faire is at: by whether the month is odd or even.
DM.SITE_BY_MONTH = { [1] = "elwynn", [0] = "mulgore" }

-- The Faire's people, in the order the window lists them. role: what they deal in.
DM.NPCS = {
	{ key = "yebb", id = 14829, name = "Yebb Neblegear", role = ns.Mark("Beast parts"),
		note = ns.Mark("Parts from beasts out in the world, for tickets. Each hand-in also gives 250 Darkmoon Faire reputation, and each kind stops once your reputation passes its limit; the level 40 ones then go on as \"More...\" quests.") },
	{ key = "kerri", id = 14832, name = "Kerri Hicks", role = ns.Mark("Blacksmithing"),
		note = ns.Mark("Blacksmithing goods for tickets. Anyone can hand them in: you can buy them or have them made.") },
	{ key = "chronos", id = 14833, name = "Chronos", role = ns.Mark("Leatherworking"),
		note = ns.Mark("Leatherworking goods for tickets. Anyone can hand them in: you can buy them or have them made.") },
	{ key = "rinling", id = 14841, name = "Rinling", role = ns.Mark("Engineering"),
		note = ns.Mark("Engineering goods for tickets. Anyone can hand them in: you can buy them or have them made.") },
	{ key = "gelvas", id = 14828, name = "Gelvas Grimegate", role = ns.Mark("Prizes"),
		note = ns.Mark("Trade your tickets here for prizes. The Darkmoon Storage Box is a 14 slot bag.") },
	{ key = "sayge", id = 14822, name = "Sayge", role = ns.Mark("Fortunes"),
		note = ns.Mark("Ask Sayge for a fortune: a 2-hour buff of your choice, once every 4 hours, lost if you die. Some fortunes start a quest to a lockbox somewhere in the world.") },
	{ key = "morja", id = 14871, name = "Morja", role = ns.Mark("Jubjub"),
		note = ns.Mark("Bring Morja a Dark Iron Ale Mug, from the Grim Guzzler in Blackrock Depths, for a Jubling pet.") },
	{ key = "paleo", id = 14847, name = "Professor Thaddeus Paleo", role = ns.Mark("Card decks"),
		note = ns.Mark("Takes a full Darkmoon card deck for its trinket. Blizzard has said the decks aren't in WoW Forever yet.") },
}

-- What can be handed in. kind: "trade" (items for tickets), "prize" (tickets for a prize), "deck",
-- "fortune" (a quest from one of Sayge's fortunes). n: how many the quest takes (the quest window
-- corrects it, ns.db.darkmoon.need); tickets: what it pays; level: the lowest level it's offered
-- at; repMax: offered while your Faire reputation is below it; repMin: from that reputation on.
-- t, i: the quest's and the item's English names, for when the game hasn't told us yet.
DM.ROWS = {
	{ q = 7899, npc = "yebb", kind = "trade", item = 5134, n = 5, tickets = 1, level = 1, repMax = 500, t = "Small Furry Paws", i = "Small Furry Paw" },
	{ q = 7900, npc = "yebb", kind = "trade", item = 11407, n = 5, tickets = 4, level = 10, repMax = 1100, t = "Torn Bear Pelts", i = "Torn Bear Pelt" },
	{ q = 7901, npc = "yebb", kind = "trade", item = 4582, n = 5, tickets = 8, level = 20, repMax = 1700, t = "Soft Bushy Tails", i = "Soft Bushy Tail" },
	{ q = 7902, npc = "yebb", kind = "trade", item = 5117, n = 5, tickets = 12, level = 30, repMax = 2500, t = "Vibrant Plumes", i = "Vibrant Plume" },
	{ q = 7903, npc = "yebb", kind = "trade", item = 11404, n = 10, tickets = 20, level = 40, repMax = 5500, t = "Evil Bat Eyes", i = "Evil Bat Eye" },
	{ q = 7943, npc = "yebb", kind = "trade", item = 11404, n = 10, tickets = 20, level = 40, repMin = 5500, t = "More Bat Eyes", i = "Evil Bat Eye" },
	{ q = 8222, npc = "yebb", kind = "trade", item = 19933, n = 10, tickets = 20, level = 40, repMax = 5500, t = "Glowing Scorpid Blood", i = "Glowing Scorpid Blood" },
	{ q = 8223, npc = "yebb", kind = "trade", item = 19933, n = 10, tickets = 20, level = 40, repMin = 5500, t = "More Glowing Scorpid Blood", i = "Glowing Scorpid Blood" },
	{ q = 7889, npc = "kerri", kind = "trade", item = 3240, n = 10, tickets = 1, level = 1, repMax = 500, t = "Coarse Weightstone", i = "Coarse Weightstone" },
	{ q = 7890, npc = "kerri", kind = "trade", item = 3486, n = 7, tickets = 4, level = 10, repMax = 1100, t = "Heavy Grinding Stone", i = "Heavy Grinding Stone" },
	{ q = 7891, npc = "kerri", kind = "trade", item = 3835, n = 3, tickets = 8, level = 20, repMax = 1700, t = "Green Iron Bracers", i = "Green Iron Bracers" },
	{ q = 7892, npc = "kerri", kind = "trade", item = 7945, n = 1, tickets = 12, level = 30, repMax = 2500, t = "Big Black Mace", i = "Big Black Mace" },
	{ q = 7893, npc = "kerri", kind = "trade", item = 12644, n = 8, tickets = 20, level = 40, repMax = 5500, t = "Rituals of Strength", i = "Dense Grinding Stone" },
	{ q = 7939, npc = "kerri", kind = "trade", item = 12644, n = 8, tickets = 20, level = 40, repMin = 5500, t = "More Dense Grinding Stones", i = "Dense Grinding Stone" },
	{ q = 7881, npc = "chronos", kind = "trade", item = 2309, n = 3, tickets = 1, level = 1, repMax = 500, t = "Carnival Boots", i = "Embossed Leather Boots" },
	{ q = 7882, npc = "chronos", kind = "trade", item = 2314, n = 3, tickets = 4, level = 10, repMax = 1100, t = "Carnival Jerkins", i = "Toughened Leather Armor" },
	{ q = 7883, npc = "chronos", kind = "trade", item = 5739, n = 3, tickets = 8, level = 20, repMax = 1700, t = "The World's Largest Gnome!", i = "Barbaric Harness" },
	{ q = 7884, npc = "chronos", kind = "trade", item = 8185, n = 1, tickets = 12, level = 30, repMax = 2500, t = "Crocolisk Boy and the Bearded Murloc", i = "Turtle Scale Leggings" },
	{ q = 7885, npc = "chronos", kind = "trade", item = 15564, n = 8, tickets = 20, level = 40, repMax = 5500, t = "Armor Kits", i = "Rugged Armor Kit" },
	{ q = 7941, npc = "chronos", kind = "trade", item = 15564, n = 8, tickets = 20, level = 40, repMin = 5500, t = "More Armor Kits", i = "Rugged Armor Kit" },
	{ q = 7894, npc = "rinling", kind = "trade", item = 4363, n = 5, tickets = 1, level = 1, repMax = 500, t = "Copper Modulator", i = "Copper Modulator" },
	{ q = 7895, npc = "rinling", kind = "trade", item = 4375, n = 7, tickets = 4, level = 10, repMax = 1100, t = "Whirring Bronze Gizmo", i = "Whirring Bronze Gizmo" },
	{ q = 7896, npc = "rinling", kind = "trade", item = 9313, n = 36, tickets = 8, level = 20, repMax = 1700, t = "Green Fireworks", i = "Green Firework" },
	{ q = 7897, npc = "rinling", kind = "trade", item = 11590, n = 6, tickets = 12, level = 30, repMax = 2500, t = "Mechanical Repair Kits", i = "Mechanical Repair Kit" },
	{ q = 7898, npc = "rinling", kind = "trade", item = 15994, n = 6, tickets = 20, level = 40, repMax = 5500, t = "Thorium Widget", i = "Thorium Widget" },
	{ q = 7942, npc = "rinling", kind = "trade", item = 15994, n = 6, tickets = 20, level = 40, repMin = 5500, t = "More Thorium Widgets", i = "Thorium Widget" },
	{ q = 7930, npc = "gelvas", kind = "prize", n = 5, level = 6, t = "5 Tickets - Darkmoon Flower" },
	{ q = 7931, npc = "gelvas", kind = "prize", n = 5, level = 15, t = "5 Tickets - Minor Darkmoon Prize" },
	{ q = 7935, npc = "gelvas", kind = "prize", n = 10, level = 25, t = "10 Tickets - Last Month's Mutton" },
	{ q = 7932, npc = "gelvas", kind = "prize", n = 12, level = 30, t = "12 Tickets - Lesser Darkmoon Prize" },
	{ q = 7933, npc = "gelvas", kind = "prize", n = 40, level = 45, t = "40 Tickets - Greater Darkmoon Prize" },
	{ q = 7934, npc = "gelvas", kind = "prize", n = 50, level = 6, t = "50 Tickets - Darkmoon Storage Box" },
	{ q = 7936, npc = "gelvas", kind = "prize", n = 50, level = 45, t = "50 Tickets - Last Year's Mutton" },
	{ q = 7940, npc = "gelvas", kind = "prize", n = 1200, level = 55, t = "1200 Tickets - Orb of the Darkmoon" },
	{ q = 7981, npc = "gelvas", kind = "prize", n = 1200, level = 55, t = "1200 Tickets - Amulet of the Darkmoon" },
	{ q = 7937, npc = "sayge", kind = "fortune", item = 19423, level = 10, t = "Your Fortune Awaits You...", i = "Sayge's Fortune #23" },
	{ q = 7938, npc = "sayge", kind = "fortune", item = 19424, level = 10, t = "Your Fortune Awaits You...", i = "Sayge's Fortune #24" },
	{ q = 7944, npc = "sayge", kind = "fortune", item = 19443, level = 10, t = "Your Fortune Awaits You...", i = "Sayge's Fortune #25" },
	{ q = 7945, npc = "sayge", kind = "fortune", item = 19452, level = 10, t = "Your Fortune Awaits You...", i = "Sayge's Fortune #27" },
	{ q = 7946, npc = "morja", kind = "trade", item = 11325, n = 1, tickets = 0, level = 1, t = "Spawn of Jubjub", i = "Dark Iron Ale Mug" },
	{ q = 7907, npc = "paleo", kind = "deck", item = 19228, n = 1, level = 1, t = "Darkmoon Beast Deck", i = "Beasts Deck" },
	{ q = 7927, npc = "paleo", kind = "deck", item = 19277, n = 1, level = 1, t = "Darkmoon Portals Deck", i = "Portals Deck" },
	{ q = 7928, npc = "paleo", kind = "deck", item = 19257, n = 1, level = 1, t = "Darkmoon Warlords Deck", i = "Warlords Deck" },
	{ q = 7929, npc = "paleo", kind = "deck", item = 19267, n = 1, level = 1, t = "Darkmoon Elementals Deck", i = "Elementals Deck" },
}

DM.byQuest, DM.byNpcID, DM.npcByKey = {}, {}, {}
for _, r in ipairs(DM.ROWS) do DM.byQuest[r.q] = r end
for _, n in ipairs(DM.NPCS) do DM.byNpcID[n.id] = n DM.npcByKey[n.key] = n end
DM.byNpcID[DM.SILAS] = { key = "silas", id = DM.SILAS, name = "Silas Darkmoon" }

local function Cfg()
	ns.db.darkmoon = ns.db.darkmoon or {}
	local c = ns.db.darkmoon
	c.need = c.need or {}
	return c
end
DM.Cfg = Cfg

---------------------------------------------------------------------------
-- Dates. A day is counted from 1 January 1970; the week starts on Sunday (0).
---------------------------------------------------------------------------
local floor = math.floor
function DM.Day(y, m, d)
	y = (m <= 2) and (y - 1) or y
	local era = floor(y / 400)
	local yoe = y - era * 400
	local doy = floor((153 * ((m + 9) % 12) + 2) / 5) + d - 1
	return era * 146097 + yoe * 365 + floor(yoe / 4) - floor(yoe / 100) + doy - 719468
end
function DM.Date(z)
	z = z + 719468
	local era = floor(z / 146097)
	local doe = z - era * 146097
	local yoe = floor((doe - floor(doe / 1460) + floor(doe / 36524) - floor(doe / 146096)) / 365)
	local doy = doe - (365 * yoe + floor(yoe / 4) - floor(yoe / 100))
	local mp = floor((5 * doy + 2) / 153)
	local d = doy - floor((153 * mp + 2) / 5) + 1
	local m = mp < 10 and mp + 3 or mp - 9
	return yoe + era * 400 + (m <= 2 and 1 or 0), m, d
end
function DM.Weekday(z) return (z + 4) % 7 end

-- Today, by the realm's calendar where the game gives it, else by this computer's clock.
-- DM.today (y, m, d) stands in for both when set (the tests).
function DM:Today()
	if self.today then return self.today[1], self.today[2], self.today[3] end
	if C_DateAndTime and type(C_DateAndTime.GetCurrentCalendarTime) == "function" then
		local ok, t = pcall(C_DateAndTime.GetCurrentCalendarTime)
		if ok and type(t) == "table" and ns.Num(t.year) and ns.Num(t.month) and ns.Num(t.monthDay) then return t.year, t.month, t.monthDay end
	end
	local clock = (type(date) == "function" and date) or (type(os) == "table" and os.date) or nil
	if clock then
		local ok, t = pcall(clock, "*t")
		if ok and type(t) == "table" and t.year then return t.year, t.month, t.day end
	end
	return nil
end

-- One month's Faire: { setup, open, close (days), site, year, month }.
function DM:Month(y, m)
	local first = DM.Day(y, m, 1)
	local friday = first + (5 - DM.Weekday(first)) % 7
	local site = DM.SITE_BY_MONTH[m % 2]
	local seen = Cfg().seen
	if type(seen) == "table" and seen.y == y and seen.m == m and DM.SITES[seen.site] then site = seen.site end
	return { setup = friday, open = friday + 3, close = friday + 9, site = site, year = y, month = m }
end

-- Where things stand: { state = "open" | "setup" | "away", fair = the Month() of the Faire that's
-- here or comes next, today, days = days until it opens }. nil when the date can't be told.
function DM:Now()
	local y, m, d = self:Today()
	if not y then return nil end
	local today = DM.Day(y, m, d)
	local fair = self:Month(y, m)
	if today > fair.close then
		local ny, nm = y, m + 1
		if nm > 12 then ny, nm = y + 1, 1 end
		fair = self:Month(ny, nm)
	end
	local state = (today >= fair.open and "open") or (today >= fair.setup and "setup") or "away"
	return { state = state, fair = fair, today = today, days = fair.open - today }
end

function DM:Site()
	local now = self:Now()
	return now and DM.SITES[now.fair.site] or nil
end

function DM:SiteName(site)
	site = site or self:Site()
	if not site then return "?" end
	local name = ns.Nav and ns.Nav.MapName and ns.Nav.MapName(site.map)
	return (type(name) == "string" and name ~= "" and name ~= "?") and name or site.name
end

-- A day as the game writes dates in your language ("Monday, December 7"), or in English.
local WEEKDAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
function DM.DayText(z)
	local y, m, d = DM.Date(z)
	local wd = DM.Weekday(z) + 1
	local wdName = type(CALENDAR_WEEKDAY_NAMES) == "table" and CALENDAR_WEEKDAY_NAMES[wd] or WEEKDAYS[wd]
	local mName = type(CALENDAR_FULLDATE_MONTH_NAMES) == "table" and CALENDAR_FULLDATE_MONTH_NAMES[m] or MONTHS[m]
	if type(FULLDATE) == "string" then
		local ok, s = pcall(string.format, FULLDATE, wdName, mName, d, y)
		if ok and type(s) == "string" then return (s:gsub(",?%s*" .. y .. "$", "")) end
	end
	return string.format("%s, %s %d", wdName, mName, d)
end

-- One line on where the Faire is and when.
function DM:WhenText()
	local now = self:Now()
	if not now then return TR["The Darkmoon Faire: the date can't be told here."] end
	local site, f = self:SiteName(DM.SITES[now.fair.site]), now.fair
	if now.state == "open" then
		return ns.Lf("|cff66ff66Open now|r in %s, until %s.", site, DM.DayText(f.close))
	elseif now.state == "setup" then
		return ns.Lf("Setting up in %s: it opens on %s and runs until %s.", site, DM.DayText(f.open), DM.DayText(f.close))
	end
	return ns.Lf("Next in %s, from %s to %s (in %d days).", site, DM.DayText(f.open), DM.DayText(f.close), now.days)
end

---------------------------------------------------------------------------
-- You: your bags, your reputation and your level
---------------------------------------------------------------------------
-- How many you carry, and how many more are in the bank (as far as the game has seen it).
function DM.Count(item)
	local f = (C_Item and C_Item.GetItemCount) or GetItemCount
	if not f or not item then return 0, 0 end
	local ok, bags = pcall(f, item)
	local ok2, all = pcall(f, item, true)
	bags = ok and ns.Num(bags) or 0
	all = ok2 and ns.Num(all) or bags
	return bags, math.max(0, all - bags)
end

-- Your Darkmoon Faire reputation in points (0 is the start of Neutral), or nil when the game
-- won't say. A faction you haven't met yet is 0.
function DM.Standing()
	local at = ns.QuestDB and ns.QuestDB.Standing and ns.QuestDB.Standing(DM.FACTION)
	if at == false then return 0 end
	return at
end

local STANDINGS = { { -42000, "Hated" }, { -6000, "Hostile" }, { -3000, "Unfriendly" }, { 0, "Neutral" }, { 3000, "Friendly" },
	{ 9000, "Honored" }, { 21000, "Revered" }, { 42000, "Exalted" } }
local TOPS = { -6000, -3000, 0, 3000, 9000, 21000, 42000, 43000 }
function DM.StandingText(at)
	if not at then return TR["unknown"] end
	local i = 1
	for k, s in ipairs(STANDINGS) do if at >= s[1] then i = k end end
	local label = _G["FACTION_STANDING_LABEL" .. i] or STANDINGS[i][2]
	return string.format("%s %d/%d", label, at - STANDINGS[i][1], TOPS[i] - STANDINGS[i][1])
end

-- The name of an item or quest in your language once the game has it, else in English.
function DM.ItemName(r)
	local id = r.item
	if id then
		local f = C_Item and C_Item.GetItemNameByID
		local name = f and ns.SafeCall(f, id) or (GetItemInfo and ns.SafeCall(GetItemInfo, id))
		if type(name) == "string" and name ~= "" then return name end
	end
	return r.i or "?"
end
function DM.QuestName(r)
	local f = C_QuestLog and C_QuestLog.GetTitleForQuestID
	local name = f and ns.SafeCall(f, r.q)
	if type(name) == "string" and name ~= "" and not name:find("^Offer ") then return name end
	return r.t
end
function DM.NpcName(npc)
	local L = ns.Library
	local l = L and L.Get and L:Get()
	if l and l.Npc and type(l.Npc.Get) == "function" then
		local ok, n = pcall(l.Npc.Get, npc.id, "name")
		if ok and type(n) == "string" and n ~= "" then return n end
	end
	return npc.name
end

-- How many a row takes: what the quest window said, else what NeverQuest ships.
function DM.Need(r)
	local learned = ns.Num(Cfg().need[r.q])
	return learned or r.n or 1
end

-- One row as you stand now: { r, have, bank, need, times (hand-ins you could make now), state, ok }.
-- state: "ready", "short" (not enough), "level" (too low), "repLow" (not yet: a "More..." quest),
-- "repHigh" (past its limit), "na" (not in WoW Forever yet), "fortune".
function DM:Line(r)
	local level = UnitLevel("player") or 1
	local at = DM.Standing()
	local need = DM.Need(r)
	local out = { r = r, need = need, have = 0, bank = 0, times = 0 }
	if r.kind == "prize" then
		out.have, out.bank = DM.Count(DM.TICKET)
	elseif r.item then
		out.have, out.bank = DM.Count(r.item)
	end
	if r.kind == "deck" then
		out.state = "na"
	elseif r.kind == "fortune" then
		out.state = (out.have > 0) and "ready" or "fortune"
	elseif level < (r.level or 1) then
		out.state = "level"
	elseif r.repMin and at and at < r.repMin then
		out.state = "repLow"
	elseif r.repMax and at and at >= r.repMax then
		out.state = "repHigh"
	else
		out.times = need > 0 and floor(out.have / need) or 0
		out.state = out.times > 0 and "ready" or "short"
	end
	return out
end

-- The rows for one of the Faire's people, in order, each a Line().
function DM:Lines(npcKey)
	local out = {}
	for _, r in ipairs(DM.ROWS) do if r.npc == npcKey then out[#out + 1] = self:Line(r) end end
	return out
end

-- Everything you could hand in for tickets now: list of Lines, and the tickets they'd bring
-- (each kind counted once per hand-in you can make, and only up to its reputation limit's worth
-- is not worked out: the game stops you there).
function DM:Ready()
	local list, tickets = {}, 0
	for _, r in ipairs(DM.ROWS) do
		if r.kind == "trade" then
			local l = self:Line(r)
			if l.state == "ready" then
				list[#list + 1] = l
				tickets = tickets + l.times * (r.tickets or 0)
			end
		end
	end
	return list, tickets
end

---------------------------------------------------------------------------
-- Places: the Faire's people at whichever site it's at (or goes to next)
---------------------------------------------------------------------------
-- Where one of them stands at a site: QuestieDB's spot there, or the middle of the grounds.
function DM:Place(npcKey, site)
	site = site or self:Site()
	if not site then return nil end
	local npc = DM.npcByKey[npcKey] or (npcKey == "silas" and DM.byNpcID[DM.SILAS])
	local L = ns.Library
	local l = L and L.Get and L:Get()
	if npc and l and l.Npc and type(l.Npc.Get) == "function" then
		local ok, spawns = pcall(l.Npc.Get, npc.id, "spawns")
		if ok and type(spawns) == "table" then
			for area, list in pairs(spawns) do
				local m = L:AreaMap(area)
				local s = type(list) == "table" and list[1]
				if m == site.map and type(s) == "table" and ns.Num(s[1]) and ns.Num(s[2]) and s[1] > 0 then
					return { m = m, x = s[1] / 100, y = s[2] / 100 }
				end
			end
		end
	end
	return { m = site.map, x = site.x, y = site.y }
end

-- For Library's Start and Finish: a Faire quest's givers and turn-ins stand at both sites, and
-- the nearer one was picked whatever month it was. Only the site the Faire is at (or goes to next)
-- is kept, when the list has one there.
function DM:Spots(questID, list)
	if not (questID and DM.byQuest[questID] and type(list) == "table" and #list > 1) then return list end
	local site = self:Site()
	if not site then return list end
	local kept = {}
	for _, s in ipairs(list) do if s.m == site.map then kept[#kept + 1] = s end end
	return #kept > 0 and kept or list
end

-- Point the arrow at one of the Faire's people (or the grounds) at the site it's at or goes to next.
function DM:GoTo(npcKey, questID)
	local site = self:Site()
	local p = site and self:Place(npcKey or "silas", site)
	if not (p and ns.Guide) then return false end
	local npc = DM.npcByKey[npcKey]
	ns.Guide:Pin({ key = "dmf:" .. (npcKey or "faire"), m = p.m, x = p.x, y = p.y, questID = questID,
		navTitle = npc and ns.Lf("%s, at the Darkmoon Faire", DM.NpcName(npc)) or TR["The Darkmoon Faire"] })
	return true
end

-- Where a row's item comes from, as lines for its tooltip: the mobs that drop it (those near the
-- Faire's sites first, then those with the most places), the vendors that sell it, and the
-- profession that makes it.
function DM:SourceLines(r)
	local out = {}
	local L = ns.Library
	local l = L and L.Get and L:Get()
	local item = (r.kind == "prize") and DM.TICKET or r.item
	if not item then return out end
	local function Get(kind, id, key)
		if not (l and l[kind] and type(l[kind].Get) == "function") then return nil end
		local ok, v = pcall(l[kind].Get, id, key)
		return ok and v or nil
	end
	local function Where(id)
		local sp = Get("Npc", id, "spawns")
		local best, n = nil, 0
		for area, list in pairs(type(sp) == "table" and sp or {}) do
			if type(list) == "table" and #list > n then best, n = area, #list end
		end
		local m = best and L:AreaMap(best)
		return m and ns.Nav and ns.Nav.MapName and ns.Nav.MapName(m) or nil
	end
	local drops = Get("Item", item, "npcDrops")
	if type(drops) == "table" and #drops > 0 and r.kind ~= "prize" then
		local ranked = L.BestSources and L.BestSources(drops, "Npc", r.q) or drops
		local names = {}
		for i = 1, math.min(#ranked, 3) do
			local n = Get("Npc", ranked[i], "name")
			if type(n) == "string" then
				local w = Where(ranked[i])
				names[#names + 1] = w and string.format("%s (%s)", n, w) or n
			end
		end
		if #names > 0 then out[#out + 1] = ns.Lf("Drops from: %s", table.concat(names, ", ") .. (#drops > 3 and ", ..." or "")) end
	end
	local vendors = Get("Item", item, "vendors")
	if type(vendors) == "table" and #vendors > 0 then
		local names = {}
		for i = 1, math.min(#vendors, 2) do
			local n = Get("Npc", vendors[i], "name")
			if type(n) == "string" then
				local w = Where(vendors[i])
				names[#names + 1] = w and string.format("%s (%s)", n, w) or n
			end
		end
		if #names > 0 then out[#out + 1] = ns.Lf("Sold by: %s", table.concat(names, ", ") .. (#vendors > 2 and ", ..." or "")) end
	end
	local npc = DM.npcByKey[r.npc]
	if r.kind == "trade" and (r.npc == "kerri" or r.npc == "chronos" or r.npc == "rinling") then
		out[#out + 1] = ns.Lf("Made with %s.", TR[npc.role])
	end
	return out
end

---------------------------------------------------------------------------
-- Learning: where the Faire is (from its people), and how many a quest really takes
---------------------------------------------------------------------------
local function NpcIDOf(unit)
	local guid = UnitGUID and ns.SafeCall(UnitGUID, unit)
	if type(guid) ~= "string" then return nil end
	local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
	if kind == "Creature" then return tonumber(id) end
	return nil
end
DM.NpcIDOf = NpcIDOf

function DM:Saw(unit)
	local id = NpcIDOf(unit)
	if not (id and DM.byNpcID[id]) then return end
	local m = C_Map and ns.SafeCall(C_Map.GetBestMapForUnit, "player")
	local zone = m and ns.Nav and ns.Nav.GetZoneMap and ns.Nav.GetZoneMap(m) or m
	local site
	for key, s in pairs(DM.SITES) do if s.map == zone or s.map == m then site = key end end
	local y, mo = self:Today()
	if site and y then
		local c = Cfg()
		if not (type(c.seen) == "table" and c.seen.site == site and c.seen.y == y and c.seen.m == mo) then
			c.seen = { site = site, y = y, m = mo }
			ns.Debounce("darkmoon:seen", 0.5, function() if ns.DarkmoonUI then ns.DarkmoonUI:Refresh() end end)
		end
	end
end

-- The quest window for a Faire quest says how many it takes.
function DM:ReadQuestWindow()
	local qid = GetQuestID and ns.Num(ns.SafeCall(GetQuestID))
	local r = qid and DM.byQuest[qid]
	if not (r and r.kind == "trade") then return end
	local n = GetNumQuestItems and ns.Num(ns.SafeCall(GetNumQuestItems))
	if not n or n < 1 or not GetQuestItemInfo then return end
	local ok, _, _, count = pcall(GetQuestItemInfo, "required", 1)
	count = ok and ns.Num(count)
	if count and count > 0 and count <= 200 then Cfg().need[qid] = count end
end

ns:RegisterEvent("PLAYER_TARGET_CHANGED", function() DM:Saw("target") end)
for _, event in ipairs({ "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "MERCHANT_SHOW" }) do
	ns:RegisterEvent(event, function()
		DM:Saw("npc")
		if event == "QUEST_PROGRESS" or event == "QUEST_DETAIL" then DM:ReadQuestWindow() end
	end)
end

---------------------------------------------------------------------------
-- A word in chat when the Faire is open and you have things to hand in
---------------------------------------------------------------------------
function DM:RemindOn() return Cfg().remind ~= false end
function DM:SetRemind(on) Cfg().remind = on and true or false end

function DM:ReminderText()
	local now = self:Now()
	if not (now and now.state == "open") then return nil end
	local list, tickets = self:Ready()
	if #list == 0 then return nil end
	return ns.Lf("The Darkmoon Faire is open in %s until %s, and you have %d hand-ins ready for %d tickets. /nq faire shows them.",
		self:SiteName(DM.SITES[now.fair.site]), DM.DayText(now.fair.close), #list, tickets)
end

local reminded
ns:RegisterEvent("PLAYER_ENTERING_WORLD", function()
	if reminded then return end
	reminded = true
	ns.After(8, function()
		if not DM:RemindOn() then return end
		local text = DM:ReminderText()
		if text then ns.Print(text) end
	end)
end)

---------------------------------------------------------------------------
-- /nq faire
---------------------------------------------------------------------------
function DM:ChatLines()
	local lines = { self:WhenText() }
	local list, tickets = self:Ready()
	if #list > 0 then
		lines[#lines + 1] = ns.Lf("Ready to hand in: %d, for %d tickets.", #list, tickets)
		for _, l in ipairs(list) do
			lines[#lines + 1] = "  " .. ns.Lf("%s: %d of %d %s (%d tickets each time, to %s)", DM.QuestName(l.r), l.have, l.need,
				DM.ItemName(l.r), l.r.tickets or 0, DM.NpcName(DM.npcByKey[l.r.npc]))
		end
	else
		lines[#lines + 1] = TR["Nothing in your bags to hand in for tickets yet."]
	end
	return lines
end

local function Slash(rest)
	rest = (rest or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
	if rest == "remind" or rest == "remind on" or rest == "remind off" then
		local on = (rest == "remind") and not DM:RemindOn() or rest == "remind on"
		DM:SetRemind(on)
		ns.Print(on and TR["Darkmoon Faire reminder: on. When the Faire is open and you have things to hand in, NeverQuest says so when you log in."]
			or TR["Darkmoon Faire reminder: off."])
		return
	elseif rest == "list" then
		for _, line in ipairs(DM:ChatLines()) do ns.Print(line) end
		return
	elseif rest == "go" then
		DM:GoTo("silas")
		return
	end
	if ns.DarkmoonUI then ns.DarkmoonUI:Toggle() else for _, line in ipairs(DM:ChatLines()) do ns.Print(line) end end
end
ns:AddSlash("faire", Slash, "/nq faire [list | go | remind] - the Darkmoon Faire window (where it is, and what each of its people takes for tickets); list prints it in chat, go points the arrow at it, remind switches the login reminder")
ns:AddSlash("darkmoon", Slash)
