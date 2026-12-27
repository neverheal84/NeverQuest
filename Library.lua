-- NeverQuest Library: reading QuestieDB.
--
-- NeverQuest's own database holds only what NeverQuest clients have seen in the game, which
-- is a small list to begin with. QuestieDB is the quest database built and curated by the
-- Questie team (GPLv3, https://github.com/Questie/QuestieDB). It is its own addon, installed
-- next to NeverQuest (the CurseForge app does this automatically, because NeverQuest lists it
-- as a required dependency) and kept up to date by them. NeverQuest reads it through its
-- public API, LibQuestieDB, and ships no copy of its data.
--
-- The rules this file keeps:
--   * The two are kept apart. Nothing from QuestieDB is written into NeverQuest's own
--     database, saved variables, exports, or messages to the party or guild. NeverQuest's
--     data stays NeverQuest's, and QuestieDB's stays QuestieDB's.
--   * Anything a NeverQuest client has seen for itself always wins over QuestieDB.
--   * With "Build my own" chosen (/nq db bundled off), or QuestieDB not installed, NeverQuest
--     never reads QuestieDB at all and works from its own data alone.
--
-- QuestieDB's answers are treated like any other outside data: checked, and never trusted to
-- have a particular shape.

local ADDON, ns = ...
local TR = ns.L
local L = {}
ns.Library = L

local CONTRACT = 6       -- the QuestieDB API contract this file was written against
local OLD_CONTRACT = 4   -- (1.29.3) asked of a QuestieDB from before GetLibQuestieDB (1.1.11 and older)
local MAX_SPOTS = 6      -- places kept per NPC; a patrol or a rare has many

-- What NeverQuest asks QuestieDB about each quest, in one read.
local QKEYS = { "name", "startedBy", "finishedBy", "requiredLevel", "questLevel", "requiredRaces",
	"requiredClasses", "preQuestGroup", "preQuestSingle", "exclusiveTo", "zoneOrSort",
	"nextQuestInChain", "specialFlags", "breadcrumbForQuestId", "requiredSkill", "requiredMaxLevel",
	"parentQuest", "requiredSpell", "requiredMinRep", "requiredMaxRep", "availableUntilCompleted",
	"availableStartingWith", "disabledByQuest", "requiredSpecialization" }

local lib, looked, refused
local areaMap, ends = {}, {}
local layer, layerCount, nameOnly, warming = {}, 0, 0, nil
local nextCache = {}
local ancestors, laterCache = {}, {}
local zoneTable, dungeonOf, entranceOf
local xpTable, objCache, spawnCache, needCache, pointCache = nil, {}, {}, {}, {}

function L:Reset()
	ancestors, laterCache = {}, {}
	lib, looked, refused = nil, nil, nil
	areaMap, ends = {}, {}
	layer, layerCount, nameOnly, warming = {}, 0, 0, nil
	nextCache = {}
	zoneTable, dungeonOf, entranceOf = nil, nil, nil
	xpTable, objCache, spawnCache, needCache, pointCache = nil, {}, {}, {}, {}
end

-- QuestieDB's API when it is installed and this version of NeverQuest can read it, whatever
-- the "Quest data" setting says. Looked for once.
local function Find()
	if not looked then
		looked = true
		local get = rawget(_G, "GetLibQuestieDB")
		if type(get) == "function" then
			-- (1.29.3) QuestieDB 1.1.12 and later: ask for the library by contract and by name. Its
			-- LibQuestieDB global is going away, and QuestieDB tells players to update any addon
			-- that still reads it, so it isn't read at all here. When the contract is refused,
			-- QuestieDB tells the player what to update.
			local ok, q = pcall(get, CONTRACT, ADDON)
			if ok and type(q) == "table" and type(q.Quest) == "table" and type(q.Npc) == "table" then lib = q else refused = true end
		else
			local q = rawget(_G, "LibQuestieDB")
			if type(q) == "table" and type(q.Quest) == "table" and type(q.Npc) == "table" then
				local ok, fine = true, true
				if type(q.RequireContract) == "function" then
					ok, fine = pcall(q.RequireContract, OLD_CONTRACT, ADDON)
					-- An older QuestieDB still has every field NeverQuest reads (they are all in the
					-- first contract), so it is used rather than turned away.
					if not (ok and fine) and (ns.Num(q.contractVersion) or 0) < OLD_CONTRACT then
						ok, fine = pcall(q.RequireContract, 1, ADDON)
					end
				end
				if ok and fine then lib = q else refused = true end
			end
		end
	end
	return lib
end

-- The QuestieDB API, or nil when it is not installed, too old or too new for this version of
-- NeverQuest, or not wanted ("Build my own").
function L:Get()
	local cfg = ns.db and ns.db.questdb
	if cfg and cfg.bundled == false then return nil end
	return Find()
end

function L:Present() return self:Get() ~= nil end

-- Is QuestieDB installed at all, whatever the setting says?
function L:Installed() return type(rawget(_G, "GetLibQuestieDB")) == "function" or type(rawget(_G, "LibQuestieDB")) == "table" end

-- One field of one quest, NPC or object. QuestieDB's getters are plain functions: Get(id, key).
local function Field(kind, id, key)
	local l = L:Get()
	local entity = l and l[kind]
	local fn = type(entity) == "table" and entity.Get
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, id, key)
	if ok and not ns.IsSecret(v) then return v end
end

-- Everything NeverQuest uses about a quest, by field name, or nil for a quest QuestieDB
-- doesn't have.
local function Quest(qid)
	local l = L:Get()
	local QD = l and l.Quest
	if type(QD) ~= "table" or type(QD.GetAll) ~= "function" then return nil end
	local ok, row = pcall(QD.GetAll, qid, QKEYS)
	if not ok or type(row) ~= "table" then return nil end
	local q = {}
	for i, key in ipairs(QKEYS) do q[key] = row[i] end
	return q
end
L.Quest = Quest

-- QuestieDB's own table from the game's area numbers to its map numbers, with its overrides
-- laid on top. It ships as Lua source text, which is how QuestieDB hands it to consumers.
local function ZoneTable()
	if zoneTable ~= nil then return zoneTable or nil end
	zoneTable = false
	local l = L:Get()
	local support = l and l.Support
	if type(support) ~= "table" or type(support.Get) ~= "function" then return nil end
	local ok, zdb = pcall(support.Get, "ZoneDB")
	local private = ok and type(zdb) == "table" and zdb.private
	if type(private) ~= "table" then return nil end
	local function Read(v)
		if type(v) == "string" and loadstring then
			local f = loadstring(v)
			local fine, t = false, nil
			if f then fine, t = pcall(f) end
			v = fine and t or nil
		end
		return type(v) == "table" and v or nil
	end
	local t = { map = {}, parent = {} }
	for _, key in ipairs({ "areaIdToUiMapId", "areaIdToUiMapIdOverride" }) do
		for a, m in pairs(Read(private[key]) or {}) do t.map[a] = m end
	end
	for _, key in ipairs({ "subZoneToParentZone", "subZoneToParentZoneOverride" }) do
		for a, p in pairs(Read(private[key]) or {}) do t.parent[a] = p end
	end
	zoneTable = t
	return t
end

-- The dungeon an area number belongs to, by QuestieDB's own list: each dungeon's number, the
-- other numbers its quests are filed under (most Gnomeregan and Uldaman quests sit under one of
-- those), and the dungeons that are new in WoW Forever. Nil for anything else.
function L:DungeonName(areaID)
	areaID = ns.Num(areaID)
	if not areaID or not self:Get() then return nil end
	if not dungeonOf then
		dungeonOf = {}
		local support = lib.Support
		local ok, zdb = pcall(function() return support.Get("ZoneDB") end)
		local list = ok and type(zdb) == "table" and type(zdb.private) == "table" and zdb.private.dungeons
		for id, d in pairs(type(list) == "table" and list or {}) do
			local name = type(d) == "table" and d[1]
			if ns.Num(id) and type(name) == "string" and name ~= "" then
				dungeonOf[id] = name
				for _, other in ipairs(type(d[2]) == "table" and d[2] or {}) do
					if ns.Num(other) and dungeonOf[other] == nil then dungeonOf[other] = name end
				end
			end
		end
	end
	return dungeonOf[areaID]
end

-- The quests that reward an item (an instance key, say), from QuestieDB.
function L:ItemRewardQuests(itemID)
	if not itemID or not self:Get() then return nil end
	local list = Field("Item", itemID, "questRewards")
	if type(list) ~= "table" then return nil end
	local out = {}
	for _, q in ipairs(list) do
		q = ns.Num(q)
		if q and q > 0 then out[#out + 1] = q end
	end
	return out
end

-- Where a dungeon's entrance is, from QuestieDB's dungeon list: { m, x, y } or nil. Keyed by the
-- name NeverQuest uses for the dungeon (Dungeons.lua's ByName).
function L:DungeonEntrance(name)
	if not name or not self:Get() then return nil end
	if not entranceOf then
		entranceOf = {}
		local support = lib.Support
		local ok, zdb = pcall(function() return support.Get("ZoneDB") end)
		local list = ok and type(zdb) == "table" and type(zdb.private) == "table" and zdb.private.dungeons
		for _, d in pairs(type(list) == "table" and list or {}) do
			local dname, spots = type(d) == "table" and d[1], type(d) == "table" and d[4]
			local key = type(dname) == "string" and ns.Dungeons and ns.Dungeons:ByName(dname)
			local s = type(spots) == "table" and spots[1]
			-- (1.33.4) Under QuestieDB's own name too: it is the name its quests carry ("The Temple of
			-- Atal'Hakkar"), and NeverQuest's list doesn't have every dungeon.
			for _, k in ipairs({ key or false, type(dname) == "string" and dname or false }) do
				if k and type(s) == "table" and not entranceOf[k] then
					local m, x, y = self:AreaMap(s[1]), ns.Num(s[2]), ns.Num(s[3])
					if m and x and y and x > 0 and y > 0 then entranceOf[k] = { m = m, x = x / 100, y = y / 100 } end
				end
			end
		end
	end
	return entranceOf[name] or entranceOf[ns.Dungeons and ns.Dungeons:ByName(name) or false]
end

local function RealMap(m)
	m = ns.Num(m)
	return m and m > 0 and C_Map and ns.SafeCall(C_Map.GetMapInfo, m) ~= nil and m or nil
end

-- QuestieDB names zones by the game's area numbers; NeverQuest uses map numbers. QuestieDB's
-- own table answers first, then the area's parent zone, then the game: it gives an area's name,
-- and the name finds the map. An area with no map of its own is left out rather than guessed at.
function L:AreaMap(areaID)
	areaID = ns.Num(areaID)
	if not areaID then return nil end
	local m = areaMap[areaID]
	if m == nil then
		m = false
		local zt = ZoneTable()
		if zt then
			local own = zt.map[areaID]
			if own == 0 then
				areaMap[areaID] = false   -- QuestieDB says this area is not shown on a map
				return nil
			end
			m = RealMap(own) or false
			local parent = not m and ns.Num(zt.parent[areaID])
			if parent then m = RealMap(zt.map[parent]) or false end
		end
		local name = not m and C_Map and C_Map.GetAreaInfo and ns.SafeCall(C_Map.GetAreaInfo, areaID)
		if type(name) == "string" and name ~= "" and not ns.IsSecret(name) then
			local id = ns.Nav.FindZone(name)
			local found = id and ns.Nav.MapName(id)
			if found and found:lower() == name:lower() then m = id end
		end
		areaMap[areaID] = m
	end
	return m or nil
end

-- The ids in one part of "startedBy" or "finishedBy": QuestieDB lists NPCs first, then
-- objects, then items, each a list of numbers.
local function Ids(v, out)
	out = out or {}
	if type(v) == "table" then
		for i = 1, math.min(#v, 8) do
			local id = ns.Num(v[i])
			if id and id > 0 then out[#out + 1] = id end
		end
	end
	return out
end
L.Ids = Ids

local function Places(id, name, out, object)
	local spawns = Field(object and "Object" or "Npc", id, "spawns")
	if type(spawns) ~= "table" then return end
	for areaID, list in pairs(spawns) do
		local m = L:AreaMap(areaID)
		if m and type(list) == "table" then
			for i = 1, math.min(#list, MAX_SPOTS) do
				local s = list[i]
				local x, y = type(s) == "table" and ns.Num(s[1]), type(s) == "table" and ns.Num(s[2])
				if x and y and x > 0 and y > 0 and x <= 100 and y <= 100 then
					out[#out + 1] = { m = m, x = x / 100, y = y / 100, name = name, npcID = (not object) and id or nil,
						objectID = object and id or nil, side = out.side }
				end
			end
		end
	end
end

local function Name(kind, id)
	local name = Field(kind, id, "name")
	return type(name) == "string" and name ~= "" and name or nil
end

-- The dungeon an NPC or object is only ever inside (QuestieDB's name for it), or nil when it's
-- out in the world anywhere.
local function OnlyInside(id, object)
	local spawns = Field(object and "Object" or "Npc", id, "spawns")
	if type(spawns) ~= "table" then return nil end
	local inside, outside
	for areaID in pairs(spawns) do
		local d = L:DungeonName(areaID)
		if d then inside = inside or d else outside = true end
	end
	return (not outside) and inside or nil
end

-- { start = { spots }, finish = { spots } } for a quest, each spot { m, x, y, name, npcID }.
-- start.inside: the dungeon its givers are all inside (they're picked up in there).
-- False when QuestieDB has nothing; remembered for the session either way.
function L:Ends(questID)
	questID = ns.Num(questID)
	if not questID or not self:Get() then return nil end
	local known = ends[questID]
	if known ~= nil then return known or nil end
	local res = false
	local q = Quest(questID)
	if q then
		res = { start = {}, finish = {} }
		for field, key in pairs({ startedBy = "start", finishedBy = "finish" }) do
			local by = type(q[field]) == "table" and q[field] or {}
			for _, npcID in ipairs(Ids(by[1])) do
				local name = Name("Npc", npcID)
				if name and not res[key].name then res[key].name = name end
				-- Which side this NPC will talk to: "A", "H", "AH" or unknown.
				local side = Field("Npc", npcID, "friendlyToFaction")
				if type(side) == "string" and side ~= "" and not res[key].side then res[key].side = side end
				Places(npcID, name, res[key])
			end
			-- A quest can start or end at a thing in the world: a wanted poster, a crate.
			for _, objectID in ipairs(Ids(by[2])) do
				local name = Name("Object", objectID)
				if name and not res[key].name then res[key].name = name end
				Places(objectID, name, res[key], true)
			end
		end
		local by = type(q.startedBy) == "table" and q.startedBy or {}
		-- Givers that are all inside one dungeon (Marshal Windsor in Blackrock Depths, Knot
		-- Thimblejack in Dire Maul): the quest is picked up in there, and the way to it is the
		-- dungeon's entrance, not the giver's spot on the dungeon's own map.
		local inside, outside = nil, false
		for i, list in ipairs({ Ids(by[1]), Ids(by[2]) }) do
			for _, id in ipairs(list) do
				local d = OnlyInside(id, i == 2)
				if d then inside = inside or d else outside = true end
			end
		end
		if inside and not outside then res.start.inside = inside end
		-- (1.33.4) The same for where it is handed in: Into the Depths ends at the Altar of Hakkar,
		-- inside the Sunken Temple, and has no place out in the world.
		local fby = type(q.finishedBy) == "table" and q.finishedBy or {}
		inside, outside = nil, false
		for i, list in ipairs({ Ids(fby[1]), Ids(fby[2]) }) do
			for _, id in ipairs(list) do
				local d = OnlyInside(id, i == 2)
				if d then inside = inside or d else outside = true end
			end
		end
		if inside and not outside then res.finish.inside = inside end
		-- Or a quest starts from an item you loot (Krol'dok Moulding, from Tunk inside Krol'dok
		-- Stronghold): no giver to stand at, but somewhere to go. Kept apart from the spots above,
		-- so it's never taken for a giver: start.item = { id, name, npc, npcID, spots, inside },
		-- where spots are the dropper's places out in the world, and inside the dungeon it drops
		-- in when that's the only place it is (no spots then).
		for _, itemID in ipairs(Ids(by[3])) do
			if not res.start.item then
				local it = { id = itemID, name = Name("Item", itemID), spots = {} }
				for _, npcID in ipairs(Ids(Field("Item", itemID, "npcDrops"))) do
					local name = Name("Npc", npcID)
					if name then
						it.npc, it.npcID = name, npcID
						it.inside = OnlyInside(npcID)
						if not it.inside then Places(npcID, name, it.spots) end
						break
					end
				end
				-- (dropped by a thing in the world instead: a chest, a pile of books)
				if not it.npc then
					for _, objectID in ipairs(Ids(Field("Item", itemID, "objectDrops"))) do
						local name = Name("Object", objectID)
						if name then
							it.npc = name
							it.inside = OnlyInside(objectID, true)
							if not it.inside then Places(objectID, name, it.spots, true) end
							break
						end
					end
				end
				res.start.item = it
			end
		end
		if #res.start == 0 and #res.finish == 0 and not res.start.name and not res.finish.name and not res.start.item then res = false end
	end
	ends[questID] = res
	return res or nil
end

-- One place for a quest's start or finish: the nearest to you when that can be measured,
-- otherwise the first listed.
local function Pick(list)
	if not list or #list == 0 then return nil end
	-- (1.33) Never the one in the other side's capital while there is another: the Lunar Festival's
	-- heralds stand in all six, and Stormwind's came first for the Horde when none was near.
	local own
	for _, s in ipairs(list) do
		if not ns.EnemyCity(s.m) then own = own or {} own[#own + 1] = s end
	end
	if own and #own < #list then list = own end
	local best, bestD = list[1], nil
	for _, s in ipairs(list) do
		local d = ns.Nav.Distance(s.m, s.x, s.y)
		if d and (not bestD or d < bestD) then best, bestD = s, d end
	end
	return best
end

-- (1.29.2) A Darkmoon Faire quest: only the site the Faire is at (or goes to next) (Darkmoon.lua).
local function Sited(questID, list)
	return (ns.Darkmoon and ns.Darkmoon.Spots) and ns.Darkmoon:Spots(questID, list) or list
end

function L:Start(questID)
	local e = self:Ends(questID)
	return e and Pick(Sited(ns.Num(questID), e.start)) or nil
end

function L:Finish(questID)
	local e = self:Ends(questID)
	return e and Pick(Sited(ns.Num(questID), e.finish)) or nil
end

function L:StartName(questID)
	local e = self:Ends(questID)
	return e and e.start.name or nil
end

-- The dungeon a quest's givers are all inside (QuestieDB's name for it) and the giver's name, or
-- nil when it's picked up out in the world.
function L:StartInside(questID)
	local e = self:Ends(questID)
	if e and e.start.inside then return e.start.inside, e.start.name end
	return nil
end

-- (1.33.4) The dungeon a quest is handed in inside (QuestieDB's name for it) and who or what ends it, or nil.
function L:FinishInside(questID)
	local e = self:Ends(questID)
	if e and e.finish.inside then return e.finish.inside, e.finish.name end
	return nil
end

-- The item a quest starts from, when that's how it starts: { id, name, npc, npcID, spots, inside },
-- or nil. npc: who (or what) drops it. spots: where that is out in the world, nearest first when
-- that can be measured. inside: the dungeon it drops in, when it's only in there.
function L:StartItem(questID)
	local e = self:Ends(questID)
	local it = e and e.start.item
	if it and #it.spots > 1 then
		local best = Pick(it.spots)
		if best ~= it.spots[1] then
			for i, s in ipairs(it.spots) do if s == best then table.remove(it.spots, i) break end end
			table.insert(it.spots, 1, best)
		end
	end
	return it or nil
end

function L:FinishName(questID)
	local e = self:Ends(questID)
	return e and e.finish.name or nil
end

---------------------------------------------------------------------------
-- What a quest is worth, and where its work is done (Advisor.lua plans with these)
---------------------------------------------------------------------------
local function XPTable()
	if xpTable ~= nil then return xpTable or nil end
	xpTable = false
	local l = L:Get()
	local support = l and l.Support
	if type(support) == "table" and type(support.Get) == "function" then
		local ok, mod = pcall(support.Get, "QuestXP")
		local db = ok and type(mod) == "table" and mod.db
		if type(db) == "table" then xpTable = db end
	end
	return xpTable or nil
end

-- The share of a quest's XP you get at your level: full until you are five levels past it,
-- then 80, 60, 40 and 20%, and a tenth from ten levels on. The classic rule.
function L.XPShare(questLevel, level)
	local over = (ns.Num(level) or 1) - (ns.Num(questLevel) or ns.Num(level) or 1)
	if over <= 5 then return 1 end
	if over == 6 then return 0.8 end
	if over == 7 then return 0.6 end
	if over == 8 then return 0.4 end
	if over == 9 then return 0.2 end
	return 0.1
end

-- The XP a quest gives at a level (yours unless given), by QuestieDB's table, and the quest's
-- own level. Nil when QuestieDB doesn't know it. The game's figure, for a quest in your log,
-- is better and is used before this wherever there is one.
function L:QuestXP(questID, level)
	local t = self:Get() and XPTable()
	local row = t and t[ns.Num(questID) or 0]
	if type(row) ~= "table" then return nil end
	local qlevel, xp = ns.Num(row[1]), ns.Num(row[2])
	if not xp or xp <= 0 then return nil end
	return math.floor(xp * L.XPShare(qlevel, level or UnitLevel("player") or 1) + 0.5), qlevel
end

local BestSources
local SPAWN_CAP = 40    -- places read per mob or object
local SPREAD_LOOK = 240 -- (1.29.2) places weighed when choosing which SPAWN_CAP to keep
local DROP_SOURCES = 6  -- mobs or objects read per item

-- (1.29.2) SPAWN_CAP places spread over all of a zone's list, not its first SPAWN_CAP: QuestieDB
-- lists a mob's places in no order of where they are, so the first 40 of 136 bears could all be in
-- one corner of Elwynn. Each next place kept is the one farthest from those kept so far.
local function Spread(list, cap)
	local pts = {}
	for i = 1, #list do
		local s = list[i]
		local x, y = type(s) == "table" and ns.Num(s[1]), type(s) == "table" and ns.Num(s[2])
		if x and y and x > 0 and y > 0 and x <= 100 and y <= 100 then pts[#pts + 1] = { x, y } end
	end
	if #pts <= cap then return pts end
	-- A very long list (a herb's thousand nodes) is first thinned evenly to SPREAD_LOOK, so this
	-- stays quick; the spread is then worked out over those.
	if #pts > SPREAD_LOOK then
		local thin = {}
		for i = 1, SPREAD_LOOK do thin[i] = pts[math.floor((i - 1) * #pts / SPREAD_LOOK) + 1] end
		pts = thin
	end
	local kept, near = { pts[1] }, {}
	for i = 1, #pts do
		local dx, dy = pts[i][1] - pts[1][1], pts[i][2] - pts[1][2]
		near[i] = dx * dx + dy * dy
	end
	while #kept < cap do
		local far, at = -1, nil
		for i = 1, #pts do if near[i] > far then far, at = near[i], i end end
		if not at or far <= 0 then break end
		local p = pts[at]
		kept[#kept + 1] = p
		for i = 1, #pts do
			local dx, dy = pts[i][1] - p[1], pts[i][2] - p[2]
			local d = dx * dx + dy * dy
			if d < near[i] then near[i] = d end
		end
	end
	return kept
end
L.Spread = Spread

-- (1.29.2) Each mob's or object's places are worked out once a session (pointCache, at the top).
local function SpawnPoints(kind, id, out)
	local key = kind .. ":" .. tostring(id)
	local known = pointCache[key]
	if not known then
		known = {}
		local spawns = Field(kind, id, "spawns")
		if type(spawns) == "table" then
			for areaID, list in pairs(spawns) do
				if type(list) == "table" then
					for _, p in ipairs(Spread(list, SPAWN_CAP)) do
						known[#known + 1] = { a = areaID, x = p[1] / 100, y = p[2] / 100 }
					end
				end
			end
		end
		pointCache[key] = known
	end
	for _, p in ipairs(known) do out[#out + 1] = { a = p.a, x = p.x, y = p.y } end
end

-- (1.29.2) Which of an item's many droppers to read (DROP_SOURCES of them): those in the quest's own
-- zone first, then those with the most places. QuestieDB lists them by number, so the first six
-- spiders for Thelsamar Blood Sausages were all outside Loch Modan. Only the first SOURCE_LOOK are
-- weighed, so an item every mob drops (a potion) costs little.
local SOURCE_LOOK = 60
BestSources = function(ids, kind, questID)
	if type(ids) ~= "table" or #ids <= DROP_SOURCES then return ids end
	local zones = {}
	local z = ns.Num(Field("Quest", questID, "zoneOrSort"))
	if z and z > 0 then zones[z] = true end
	local starts = Field("Quest", questID, "startedBy")
	local giver = type(starts) == "table" and type(starts[1]) == "table" and ns.Num(starts[1][1])
	local gs = giver and Field("Npc", giver, "spawns")
	if type(gs) == "table" then for a in pairs(gs) do zones[a] = true end end
	local scored = {}
	for i = 1, math.min(#ids, SOURCE_LOOK) do
		local id = ns.Num(ids[i])
		if id then
			local sp, here, all = Field(kind, id, "spawns"), 0, 0
			if type(sp) == "table" then
				for a, list in pairs(sp) do
					local n = type(list) == "table" and #list or 0
					all = all + n
					if zones[a] then here = here + n end
				end
			end
			scored[#scored + 1] = { id = id, here = here, all = all, i = i }
		end
	end
	table.sort(scored, function(a, b)
		if (a.here > 0) ~= (b.here > 0) then return a.here > 0 end
		if a.here ~= b.here then return a.here > b.here end
		if a.all ~= b.all then return a.all > b.all end
		return a.i < b.i
	end)
	local out = {}
	for _, s in ipairs(scored) do out[#out + 1] = s.id end
	return out
end
L.BestSources = function(...) return BestSources(...) end

-- Places QuestieDB gives directly, as { [area] = { { x, y }, ... } }: where an exploration
-- objective or an escort ends (triggerEnd), and where a hidden step is done (extraObjectives).
local function ListPoints(list, out)
	if type(list) ~= "table" then return end
	for areaID, spots in pairs(list) do
		if type(spots) == "table" then
			for _, p in ipairs(Spread(spots, SPAWN_CAP)) do
				out[#out + 1] = { a = areaID, x = p[1] / 100, y = p[2] / 100 }
			end
		end
	end
end

-- The middle of the area with the most of these places in it, on a map NeverQuest knows:
-- { m, x, y, n }. Where a mob lives in two zones, the one with more of them wins.
local function Centre(points)
	local count = {}
	for _, p in ipairs(points) do count[p.a] = (count[p.a] or 0) + 1 end
	local order = {}
	for a, n in pairs(count) do order[#order + 1] = { a = a, n = n } end
	table.sort(order, function(a, b) return a.n > b.n end)
	for _, o in ipairs(order) do
		local m = L:AreaMap(o.a)
		if m then
			local sx, sy = 0, 0
			for _, p in ipairs(points) do
				if p.a == o.a then sx, sy = sx + p.x, sy + p.y end
			end
			return { m = m, x = sx / o.n, y = sy / o.n, n = o.n }
		end
	end
end

local function IdOf(entry)
	if type(entry) == "number" then return entry end
	return type(entry) == "table" and ns.Num(entry[1]) or nil
end

-- What a quest asks you to do, and where: { spots = { { m, x, y, n, kind } }, count = number
-- of objectives, units = things to kill or collect }, false for a quest with no objectives
-- (talk to someone, take something somewhere), or nil when QuestieDB isn't in use. Kept for
-- the session. A mob, an object, or for an item the mobs and objects it comes from.
function L:Objectives(questID)
	questID = ns.Num(questID)
	if not questID or not self:Get() then return nil end
	local known = objCache[questID]
	if known ~= nil then return known end
	local res = false
	local ob = Field("Quest", questID, "objectives")
	local trigger = Field("Quest", questID, "triggerEnd")
	if type(trigger) ~= "table" then trigger = nil end
	if type(ob) == "table" or trigger then
		ob = type(ob) == "table" and ob or {}
		local spots, count = {}, 0
		local killish = 0   -- objectives done by killing things: mobs, and items that mobs drop
		local items = 0     -- objectives that fill your bags: items to collect
		local function Add(kind, points, kills)
			count = count + 1
			if kills then killish = killish + 1 end
			if kind == "item" then items = items + 1 end
			local c = Centre(points)
			if c then c.kind = kind spots[#spots + 1] = c end
		end
		for _, c in ipairs(type(ob[1]) == "table" and ob[1] or {}) do
			local id, pts = IdOf(c), {}
			if id then SpawnPoints("Npc", id, pts) end
			Add("monster", pts, true)
		end
		for _, c in ipairs(type(ob[2]) == "table" and ob[2] or {}) do
			local id, pts = IdOf(c), {}
			if id then SpawnPoints("Object", id, pts) end
			Add("object", pts)
		end
		for _, c in ipairs(type(ob[3]) == "table" and ob[3] or {}) do
			local id, pts = IdOf(c), {}
			local dropped = false
			if id then
				local npcs, objs = Field("Item", id, "npcDrops"), Field("Item", id, "objectDrops")
				dropped = type(npcs) == "table" and #npcs > 0
				for i = 1, math.min(type(npcs) == "table" and #npcs or 0, DROP_SOURCES) do
					local n = ns.Num(npcs[i]) if n then SpawnPoints("Npc", n, pts) end
				end
				for i = 1, math.min(type(objs) == "table" and #objs or 0, DROP_SOURCES) do
					local o = ns.Num(objs[i]) if o then SpawnPoints("Object", o, pts) end
				end
			end
			Add("item", pts, dropped)
		end
		-- Kill credit: any of several mobs counts ({ { ids }, base mob, text }).
		for _, c in ipairs(type(ob[5]) == "table" and ob[5] or {}) do
			local pts = {}
			local ids = type(c) == "table" and c[1]
			for i = 1, math.min(type(ids) == "table" and #ids or 0, DROP_SOURCES) do
				local n = ns.Num(ids[i]) if n then SpawnPoints("Npc", n, pts) end
			end
			Add("monster", pts, true)
		end
		-- A place to get to: explore it, or take someone there.
		if trigger then
			local pts = {}
			ListPoints(trigger[2], pts)
			Add("place", pts)
		end
		if count > 0 then
			-- How many: the numbers in the objective text ("Kill 10 Kobold Vermin").
			local units = 0
			local text = Field("Quest", questID, "objectivesText")
			for _, line in ipairs(type(text) == "table" and text or { text }) do
				if type(line) == "string" and not ns.IsSecret(line) then
					for n in line:gmatch("(%d+)%s+%a") do
						n = tonumber(n)
						if n and n >= 2 and n <= 40 then units = units + n end
					end
				end
			end
			res = { spots = spots, count = count, units = math.min(60, math.max(units, count)), killShare = killish / count, items = items }
		end
	end
	objCache[questID] = res
	return res
end

-- Every place for each of a quest's objectives, for the maps: a list of
--   { kind = "npc" | "obj", name = the mob or object, match = the objective's own name (the mob,
--     the item or the object), drop = the item it drops, if any, pts = { { m, x, y } } }
-- At most SPAWN_CAP places per mob or object and DROP_SOURCES mobs or objects per item. nil when
-- QuestieDB isn't in use. Kept for the session.
function L:ObjectiveSpawns(questID)
	questID = ns.Num(questID)
	if not questID or not self:Get() then return nil end
	local known = spawnCache[questID]
	if known ~= nil then return known end
	local res = {}
	local ob = Field("Quest", questID, "objectives")
	local function Name(kind, id)
		local n = Field(kind, id, "name")
		return (type(n) == "string" and n ~= "" and not ns.IsSecret(n)) and n or nil
	end
	-- (1.29.2) nth: which of the quest's objectives with this same name it is (four "Fragment of the
	-- Nightmare's Corruption" lines, one for each place), so each goes with its own line in the log.
	local nthOf, nth = {}, nil
	local function Nth(name)
		if type(name) ~= "string" then nth = nil return end
		local k = name:lower()
		nthOf[k] = (nthOf[k] or 0) + 1
		nth = nthOf[k]
	end
	-- alt: the mob's or object's own name, tried when the objective's text (match) isn't in the log.
	local function Add(kind, id, match, drop, extra, alt)
		local raw, pts = {}, {}
		SpawnPoints(kind == "npc" and "Npc" or "Object", id, raw)
		for _, s in ipairs(raw) do
			local m = L:AreaMap(s.a)
			if m then pts[#pts + 1] = { m = m, x = s.x, y = s.y } end
		end
		local name = Name(kind == "npc" and "Npc" or "Object", id)
		if #pts > 0 and name then
			res[#res + 1] = { kind = kind, id = id, name = name, match = match or name, drop = drop, pts = pts, extra = extra,
				nth = nth, alt = (alt and alt ~= (match or name)) and alt or nil }
		end
	end
	-- (1.29.2) The text QuestieDB gives an objective is what the quest log shows ("Check First Cage",
	-- "Western Tower Ablaze"), where the object's own name ("First Witherbark Cage") is not.
	local function Said(c)
		local s = type(c) == "table" and c[2]
		return (type(s) == "string" and s ~= "" and not ns.IsSecret(s)) and s or nil
	end
	if type(ob) == "table" then
		for _, c in ipairs(type(ob[1]) == "table" and ob[1] or {}) do
			local id = IdOf(c)
			if id then
				local said = Said(c)
				Nth(said or Name("Npc", id))
				Add("npc", id, said, nil, nil, said and Name("Npc", id))
			end
		end
		for _, c in ipairs(type(ob[2]) == "table" and ob[2] or {}) do
			local id = IdOf(c)
			if id then
				local said = Said(c)
				Nth(said or Name("Object", id))
				Add("obj", id, said, nil, nil, said and Name("Object", id))
			end
		end
		for _, c in ipairs(type(ob[3]) == "table" and ob[3] or {}) do
			local id = IdOf(c)
			local item = id and Name("Item", id)
			if item then
				Nth(item)
				local npcs, objs = Field("Item", id, "npcDrops"), Field("Item", id, "objectDrops")
				npcs = BestSources(npcs, "Npc", questID)
				for i = 1, math.min(type(npcs) == "table" and #npcs or 0, DROP_SOURCES) do
					local n = ns.Num(npcs[i]) if n then Add("npc", n, item, item) end
				end
				local twinned = {}
				objs = BestSources(objs, "Object", questID)
				for i = 1, math.min(type(objs) == "table" and #objs or 0, DROP_SOURCES) do
					local o = ns.Num(objs[i])
					if o then
						Add("obj", o, item, item)
						-- (1.29.2) the herb's WoW Forever nodes too, which QuestieDB doesn't link
						local twin = L.TWINS[o]
						if twin and not twinned[twin] and Name("Object", o) == item then twinned[twin] = true Add("obj", twin, item, item) end
					end
				end
			end
		end
		-- Kill credit: any of several mobs counts ({ { ids }, base mob, text }).
		for _, c in ipairs(type(ob[5]) == "table" and ob[5] or {}) do
			local ids = type(c) == "table" and c[1]
			local text = type(c) == "table" and type(c[3]) == "string" and c[3] or nil
			Nth(text)
			ids = BestSources(ids, "Npc", questID)
			for i = 1, math.min(type(ids) == "table" and #ids or 0, DROP_SOURCES) do
				local n = ns.Num(ids[i]) if n then Add("npc", n, text) end
			end
		end
	end
	nth = nil
	-- A place QuestieDB gives directly, with what to do there.
	local function AddPlace(list, text)
		local raw, pts = {}, {}
		ListPoints(list, raw)
		for _, s in ipairs(raw) do
			local m = L:AreaMap(s.a)
			if m then pts[#pts + 1] = { m = m, x = s.x, y = s.y } end
		end
		if #pts > 0 and type(text) == "string" and text ~= "" and not ns.IsSecret(text) then
			res[#res + 1] = { kind = "place", id = questID * 100 + #res, name = text, match = text, pts = pts }
		end
	end
	-- Where to explore, or where an escort ends.
	local trigger = Field("Quest", questID, "triggerEnd")
	if type(trigger) == "table" then AddPlace(trigger[2], trigger[1]) end
	-- Steps the quest log doesn't list: the brazier to summon the boss at, the cannon to use.
	local extra = Field("Quest", questID, "extraObjectives")
	for _, x in ipairs(type(extra) == "table" and extra or {}) do
		if type(x) == "table" then
			local text = type(x[3]) == "string" and x[3] or nil
			if type(x[1]) == "table" then AddPlace(x[1], text) end
			for _, ref in ipairs(type(x[5]) == "table" and x[5] or {}) do
				local id = type(ref) == "table" and ns.Num(ref[2])
				if id and ref[1] == "object" then Add("obj", id, text, nil, true)
				elseif id and ref[1] == "monster" then Add("npc", id, text, nil, true) end
			end
		end
	end
	-- (1.29.2) Objectives QuestieDB leaves out, from our own list (L.MORE). One with a line is a step
	-- the quest log doesn't list: it's drawn on the maps and the guide says it, but it's no stop of its
	-- own (there's nothing to tick it off).
	-- (1.29.3) QuestieDB 1.1.12 has most of these quests' objectives now. Where it already has the
	-- mob or object, ours only fills in what it leaves out: the quest log's own wording for the
	-- objective, the item the place gives, and our line for a step the log doesn't list.
	local have = {}
	for _, r in ipairs(res) do local k = r.kind .. ":" .. r.id have[k] = have[k] or r end
	for _, m in ipairs(self.MORE[questID] or {}) do
		local same = have[m[1] .. ":" .. m[2]]
		if same then
			-- (the log's wording is the objective's own: the two Shen'dralar Pylons are Western and Eastern)
			if m[3] and same.match == same.name and m[3] ~= same.name then same.match, same.alt, same.nth = m[3], same.name, nil end
			if m.drop and not same.drop then same.drop = Name("Item", m.drop) end
			if m.line then same.line, same.noStop = TR[m.line], true end
		else
			local before = #res
			Add(m[1], m[2], m[3], m.drop and Name("Item", m.drop) or nil, m.line and true or nil)
			if m.line and #res > before then res[#res].line, res[#res].noStop = TR[m.line], true end
		end
	end
	-- (1.29.2) Items the quest needs that aren't its objectives (QuestieDB's requiredSourceItems: the
	-- key to a cage, the cones to grind into salve): where they drop, while you have fewer than the
	-- quest text asks for. Not the item the quest hands you, nor one another quest rewards.
	-- (1.32.3) The same mob or object for the same item already on the list, from L.MORE: QuestieDB has
	-- caught up with it (What We Lost in 1.1.14 lists the mementos the Twilight Raiders carry). That
	-- entry gets the count rather than a second stop for the same mob, and keeps the log's wording.
	local byKind = {}
	for _, r in ipairs(res) do local k = r.kind .. ":" .. r.id byKind[k] = byKind[k] or r end
	for _, need in ipairs(self:Needs(questID) or {}) do
		for _, s in ipairs(need.sources) do
			local same = byKind[s[1] .. ":" .. s[2]]
			if same and same.drop and same.drop == need.name and not same.need then
				same.need, same.needCount, same.needName = need.item, need.count, need.name
			else
				local before = #res
				Add(s[1], s[2], need.name, need.name)
				if #res > before then res[#res].need, res[#res].needCount = need.item, need.count end
			end
		end
	end
	spawnCache[questID] = res
	return res
end

-- (1.29.2) WoW Forever's own nodes for a herb whose old node QuestieDB links: { [old] = new }.
-- Only where the node is named for the herb it gives, and no item in QuestieDB comes from the new one.
L.TWINS = { [1617] = 657457, [3725] = 657457, [657380] = 657457, [1618] = 657456, [3724] = 657456, [657382] = 657456 }

-- How many of an item a quest's text asks for ("Gather 8 Windfury Cones"): 1 when it doesn't say.
local function CountInText(text, name)
	if type(text) ~= "string" or type(name) ~= "string" or name == "" then return 1 end
	local low, nm = text:lower(), name:lower()
	local at = low:find(nm, 1, true) or low:find(nm:gsub("y$", "ie"), 1, true)
	while at do
		local n = tonumber(low:sub(1, at - 1):match("(%d+)%s+$") or "")
		if n and n >= 1 and n <= 100 then return n end
		at = low:find(nm, at + 1, true)
	end
	return 1
end
L.CountInText = CountInText

-- The items a quest needs that aren't its objectives: { { item, name, count, sources = { { "npc"|"obj", id } } } }.
-- Kept for the session (the bags are asked each time by whoever uses it).
function L:Needs(questID)
	questID = ns.Num(questID)
	if not questID or not self:Get() then return nil end
	local known = needCache[questID]
	if known ~= nil then return known or nil end
	local res = {}
	local req = Field("Quest", questID, "requiredSourceItems")
	if type(req) == "table" and #req > 0 then
		local skip = {}
		local src = ns.Num(Field("Quest", questID, "sourceItemId"))
		if src then skip[src] = true end
		local ob = Field("Quest", questID, "objectives")
		for _, c in ipairs(type(ob) == "table" and type(ob[3]) == "table" and ob[3] or {}) do
			local id = IdOf(c) if id then skip[id] = true end
		end
		local f = self.FIRST[questID]
		if f then skip[f.item] = true end
		local text = Field("Quest", questID, "objectivesText")
		text = type(text) == "table" and table.concat(text, " ") or text
		if ns.IsSecret(text) then text = nil end
		for i = 1, math.min(#req, 4) do
			local id = ns.Num(req[i])
			local name = id and not skip[id] and Field("Item", id, "name")
			local rewarded = id and Field("Item", id, "questRewards")
			local starts = id and ns.Num(Field("Item", id, "startQuest"))
			if type(name) == "string" and name ~= "" and not ns.IsSecret(name)
				and not (type(rewarded) == "table" and #rewarded > 0) and not (starts and starts > 0) then
				local sources = {}
				local npcs, objs = Field("Item", id, "npcDrops"), Field("Item", id, "objectDrops")
				npcs, objs = BestSources(npcs, "Npc", questID), BestSources(objs, "Object", questID)
				for k = 1, math.min(type(npcs) == "table" and #npcs or 0, DROP_SOURCES) do
					local n = ns.Num(npcs[k]) if n then sources[#sources + 1] = { "npc", n } end
				end
				for k = 1, math.min(type(objs) == "table" and #objs or 0, DROP_SOURCES) do
					local o = ns.Num(objs[k]) if o then sources[#sources + 1] = { "obj", o } end
				end
				if #sources > 0 then
					res[#res + 1] = { item = id, name = name, count = CountInText(text, name), sources = sources }
				end
			end
		end
	end
	needCache[questID] = (#res > 0) and res or false
	return needCache[questID] or nil
end

-- Whether you're still short of a needed item (nil where the game gives no way to ask: then yes).
function L.StillShort(item, count)
	local have = L.ItemCount and L.ItemCount(item)
	return have == nil or have < (count or 1)
end

-- (1.29.2) Objectives QuestieDB doesn't list for a quest, in WoW Forever: { kind, id, the objective's
-- name as the quest log writes it }. Powering the Pylons (Shen'dralas) has none in QuestieDB, so only
-- the pylon the game marks was ever a stop.
-- (1.29.2) A drop is the item that place gives, for the map's label: "Bundle of Wood (Wood Bundle)".
-- The quests below have no objectives in QuestieDB; the places are its own mobs and objects, by the
-- quest's text, in the quest's zone.
L.MORE = {
	[96018] = { { "obj", 577959, "Western pylon repaired" }, { "obj", 577960, "Eastern pylon repaired" },
		{ "npc", 264149, "Unstable Mana Rift", line = ns.Mark("Use the Mana Sieve on the Unstable Mana Rifts to gather the mana") } },
	-- The Broken Hammer (Desolace): the torn letter the Burning Blade carry
	[79939] = { { "npc", 4668, "Torn Letter", drop = 216956 }, { "npc", 4705, "Torn Letter", drop = 216956 }, { "npc", 217392, "Torn Letter", drop = 216956 } },
	-- Transmuted Tincture (Azshara): the beasts to use it on
	[86812] = { { "npc", 8761, "Mosshoof Courser" }, { "npc", 6378, "Thunderhead Skystormer" } },
	-- Reclaiming Ravencrest (Azshara)
	[88812] = { { "npc", 7885, "Spitelash Battlemaster" }, { "npc", 7886, "Spitelash Enchantress" } },
	-- Area Denial Skunks (Hyjal): the skunks by Johun's camp
	[92015] = { { "npc", 249746, "Skunk" } },
	-- Paying Back the Pact (Hyjal): the Blackthorne Pact on the Summit of Eternity
	[92169] = { { "npc", 264508, "Blackthorne Pact" }, { "npc", 275174, "Blackthorne Pact" } },
	-- The Dying Ancients (Hyjal)
	[92959] = { { "npc", 248709, "Sunderbark" } },
	-- Blood of My Blood (Swamp of Sorrows): the Lost Ones of Fallow Sanctuary
	[93429] = { { "npc", 763, "Lost One" }, { "npc", 761, "Lost One" }, { "npc", 762, "Lost One" }, { "npc", 1106, "Lost One" },
		{ "npc", 759, "Lost One" }, { "npc", 760, "Lost One" } },
	-- Bait the Beast (Hyjal): the guardian, then Ghansurok on the northern ridge
	[93444] = { { "npc", 249493, "Nightsaber Guardian" }, { "npc", 264867, "Ghansurok" } },
	-- What We Lost (Riverglades): the mementos the Twilight Raiders carry
	[94829] = { { "npc", 256952, "Farmers' Memento", drop = 266148 } },
	-- No Soldier Left Behind (Riverglades): the scouts held in the Twilight's Shroud
	[94888] = { { "npc", 256904, "Farholde Scout" } },
	-- Mystic Mix (Hyjal)
	[95108] = { { "npc", 259876, "Deadwood Death Mystic" } },
	-- Abominable Magics (Riverglades): the ritual circles and cultists under Sunnyglade
	[95642] = { { "npc", 262006, "Twilight Ritual Circle" }, { "npc", 256798, "Twilight Neophyte" } },
	-- Fetch 'n' Fletch (Riverglades): the woodpiles, until the spears are made
	[95951] = { { "obj", 645516, "Makeshift Stickin' Spear", drop = 271629 } },
	-- A Pain in the Neck (Durotar): the trolls whose pendants disenchant into the residue
	[96873] = { { "npc", 3207, "Luminous Residue", drop = 275724 }, { "npc", 3206, "Luminous Residue", drop = 275724 } },
	-- An Enchanting Lesson (Elwynn): the same, with the kobolds' effigies
	[91753] = { { "npc", 476, "Luminous Residue", drop = 247883 } },
	-- Brewer's Trade (Hillsbrad): the hops at Dun Garok
	[98071] = { { "obj", 670348, "Sack of Homebrew Hops" } },
}

-- How many of an item are in your bags (nil where the game gives no way to ask).
-- (1.35.6) When the game says none by the item's number, the bags are looked through as well, by
-- number and by the item's name: Kyle's Gone Missing! kept sending a player for Tender Strider Meat
-- that was already in the bags, which is what happens when the game's item isn't the number the
-- quest data has, or the count can't be read. Looked through once per change of the bags.
local bagSeen = {}
local function InBags(id)
	if bagSeen[id] ~= nil then return bagSeen[id] end
	local name = Field and Field("Item", id, "name")
	if type(name) ~= "string" or name == "" then name = nil end
	local slots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
	local info = C_Container and C_Container.GetContainerItemInfo
	local total = 0
	if slots then
		for bag = 0, 4 do
			for slot = 1, ns.Num(ns.SafeCall(slots, bag)) or 0 do
				local iid, count, link, iname
				local t = info and ns.SafeCall(info, bag, slot)
				if type(t) == "table" then
					iid, count, link, iname = t.itemID, t.stackCount, t.hyperlink, t.itemName
				elseif not info and GetContainerItemInfo then
					local _, c, _, _, _, _, l, _, _, i = GetContainerItemInfo(bag, slot)
					iid, count, link = i, c, l
				end
				local same = ns.Num(iid) == id
				if not same and name then
					if type(iname) == "string" and not ns.IsSecret(iname) and iname == name then same = true
					elseif type(link) == "string" and not ns.IsSecret(link) and link:find("[" .. name .. "]", 1, true) then same = true end
				end
				if same then total = total + (ns.Num(count) or 1) end
			end
		end
	end
	bagSeen[id] = total
	return total
end
ns:RegisterEvent("BAG_UPDATE", function() wipe(bagSeen) end)

local function ItemCount(id)
	local f = (C_Item and C_Item.GetItemCount) or GetItemCount
	if not f then return nil end
	local n = ns.Num(ns.SafeCall(f, id)) or 0
	if n > 0 then return n end
	return InBags(id)
end
L.ItemCount = ItemCount

-- (1.28.35) What a quest needs before its objective can be reached, where QuestieDB doesn't
-- say: the item, the object it's looted from, and why. Notes on Draenethyst: Gimashi's tower is
-- ringed by fire, and the Burning Keystone looted in the ravine below gets you through.
L.FIRST = {
	[93465] = { item = 259357, obj = 613836, why = ns.Mark("it opens the fire around Gimashi's tower") },
	-- (1.29.2) Powering the Pylons: the Mana Sieve, inside the temple, gathers the mana the pylons need.
	[96018] = { item = 255662, obj = 584729, why = ns.Mark("it gathers the mana the pylons need") },
	-- (1.29.2) Where it comes from can be mobs too (npc), and either can be a list.
	-- No Honor Among Thieves: Illari's key, in the pouch she dropped by her cache.
	[79242] = { item = 212347, obj = 423569, why = ns.Mark("it opens Illari's loot cache") },
	-- Phantasmal Problems: Vindael's unfinished sword lies beside him.
	[93450] = { item = 258734, obj = 613223, why = ns.Mark("it's the sword to carry into the spirit realm") },
	-- Break Their Chains / No Soldier Left Behind: a Twilight Champion's key for each scout.
	[94748] = { item = 265821, npc = 256799, why = ns.Mark("it unlocks a scout's chains") },
	[94888] = { item = 265821, npc = 256799, why = ns.Mark("it unlocks a scout's chains") },
	-- Supplies and Studies: the ogres of the Dustbowl carry Mus'hale's supplies.
	[97663] = { item = 278515, npc = { 2701, 2715 }, why = ns.Mark("you need them to take the rubbings") },
	-- Kyle's Gone Missing!: the plainstriders' tender meat.
	[99411] = { item = 287505, npc = { 2956, 2957 }, why = ns.Mark("it's what Kyle eats") },
	-- (1.35.1) A Sample of Slime... / ... and a Batch of Ooze: the objective is what the Testing
	-- Equipment in Undercity makes of the slimes' samples, so QuestieDB places it in Undercity and
	-- the route went there with nothing to test. The samples come first: one for each you still
	-- lack (count less what you have of goal, the objective's item).
	[4293] = { item = 12230, npc = { 7086, 7092, 14345 }, count = 5, goal = 12234, why = ns.Mark("the Testing Equipment in Undercity tests them; take spares, not every sample passes") },
	[4294] = { item = 12235, npc = { 6556, 6557, 6559 }, count = 5, goal = 12236, why = ns.Mark("the Testing Equipment in Undercity tests them; take spares, not every sample passes") },
}

-- Whether you hold what a quest needs first (count of it, less what you already made of it: goal).
function L.FirstHave(f)
	local want = (f.count or 1) - (f.goal and L.ItemCount(f.goal) or 0)
	return (L.ItemCount(f.item) or 0) >= want
end

-- The thing to get first for a quest, while you don't have it: { item, itemName, name, why, pts }.
function L:FirstNeed(questID)
	questID = ns.Num(questID)
	local f = questID and self.FIRST[questID]
	if not f or not self:Get() then return nil end
	if L.FirstHave(f) then return nil end
	local function Name(kind, id)
		local n = Field(kind, id, "name")
		return (type(n) == "string" and n ~= "" and not ns.IsSecret(n)) and n or nil
	end
	local raw, pts, from = {}, {}, nil
	for _, part in ipairs({ { "Object", f.obj }, { "Npc", f.npc } }) do
		local ids = type(part[2]) == "table" and part[2] or { part[2] }
		for _, id in ipairs(ids) do
			if ns.Num(id) then
				local before = #raw
				SpawnPoints(part[1], id, raw)
				if #raw > before then from = from or Name(part[1], id) end
			end
		end
	end
	for _, s in ipairs(raw) do
		local m = L:AreaMap(s.a)
		if m then pts[#pts + 1] = { m = m, x = s.x, y = s.y } end
	end
	if #pts == 0 then return nil end
	local itemName = Name("Item", f.item) or from
	return { item = f.item, itemName = itemName, name = from or itemName, why = TR[f.why], pts = pts }
end

-- (1.28.35) The steps the quest log doesn't list (QuestieDB's extra objectives: put the gem on
-- the statue to summon the boss), as lines for the guide: "Summon Lord Kragaru at the Serpent
-- Statue, using the Gem of the Serpent". The item is the one the quest gave you, while you have it.
function L:ExtraSteps(questID)
	questID = ns.Num(questID)
	if not questID or not self:Get() then return nil end
	local spawns, out, seen = self:ObjectiveSpawns(questID), {}, {}
	local src = ns.Num(Field("Quest", questID, "sourceItemId"))
	local srcName = src and Field("Item", src, "name")
	if type(srcName) ~= "string" or srcName == "" or ns.IsSecret(srcName) or ItemCount(src) == 0 then srcName = nil end
	-- (1.29.2) for an item the quest needs, the mob or object with the most places is the one named
	local mainSource = {}
	for _, s in ipairs(spawns or {}) do
		if s.need and (not mainSource[s.need] or #s.pts > #mainSource[s.need].pts) then mainSource[s.need] = s end
	end
	for _, s in ipairs(spawns or {}) do
		if s.need then
			-- (1.29.2) an item the quest needs that isn't an objective, while you're short of it
			if not seen["need" .. s.need] and L.StillShort(s.need, s.needCount) then
				seen["need" .. s.need] = true
				local from = mainSource[s.need] or s
				local what = s.needName or s.match   -- (1.32.3) the item's own name where the entry keeps the log's wording
				out[#out + 1] = (from.name == what) and ns.Lf("Get the %s", what) or ns.Lf("Get the %s from the %s", what, from.name)
			end
		elseif s.line and not seen[s.line] then
			seen[s.line] = true
			out[#out + 1] = s.line   -- (our own, written out in full)
		elseif s.extra and not s.line and s.match and s.match ~= s.name and not seen[s.match] then
			seen[s.match] = true
			-- (1.29.3) QuestieDB's "it" is the mob or object the step is at: "Gather Coalesced Mana
			-- Crystals by standing near it" says "near the Unstable Mana Rift" instead.
			local named = s.match:find("%f[%a]it%f[%A]") and (s.match:gsub("%f[%a]it%f[%A]", (("the " .. s.name):gsub("%%", "%%%%")), 1))
			if named then out[#out + 1] = named
			else out[#out + 1] = srcName and ns.Lf("%s at the %s, using the %s", s.match, s.name, srcName) or ns.Lf("%s at the %s", s.match, s.name) end
		end
	end
	return #out > 0 and out or nil
end

-- A class or profession quest (QuestieDB lists the classes, or the skill it needs).
function L:ClassOrProfession(questID)
	questID = ns.Num(questID)
	if not questID or not self:Get() then return false end
	if (ns.Num(Field("Quest", questID, "requiredClasses")) or 0) > 0 then return true end
	local skill = Field("Quest", questID, "requiredSkill")
	if type(skill) == "table" and ns.Num(skill[1]) ~= nil then return true end
	return (ns.Num(Field("Quest", questID, "requiredSpecialization")) or 0) > 0
end

-- QuestieDB's party-accept flag (questFlags bit 2) for a quest: escort and event quests, whose
-- start the game offers the whole group ("X has started ... Do you want to join?") because
-- accepting one starts it: the escort sets off, the ritual begins. Read when asked.
function L:IsEscort(questID)
	questID = ns.Num(questID)
	if not questID or not self:Get() then return false end
	local flags = ns.Num(Field("Quest", questID, "questFlags"))
	return flags ~= nil and math.floor(flags / 2) % 2 == 1
end

-- QuestieDB's raid flag (questFlags bit 64) for a quest. Read when asked, not kept in the layer.
function L:IsRaid(questID)
	questID = ns.Num(questID)
	if not questID or not self:Get() then return false end
	local flags = ns.Num(Field("Quest", questID, "questFlags"))
	return flags ~= nil and math.floor(flags / 64) % 2 == 1
end

-- Only what has been worked out already, so a caller in a hurry never pays for it: the
-- answer, false (no objectives), or nil (not yet; Advisor.lua works these out in the background).
-- Whether a quest has you collect items (and so takes bag space), by QuestieDB; nil when unknown.
function L:CollectsItems(questID)
	local o = self:Objectives(questID)
	if o == nil then return nil end
	return (o and o.items or 0) > 0
end

function L:ObjectivesKnown(questID)
	return objCache[ns.Num(questID) or 0]
end

---------------------------------------------------------------------------
-- The layer: every quest QuestieDB can put on a map, ready to be listed
--
-- Asking about six thousand quests takes a moment, so it is done a few hundred at a time after
-- you log in, and the map fills in over the first second or two. An entry has the same fields
-- as one of NeverQuest's own (QuestDB.lua), marked lib, plus:
--   rl   the level you must be to take it      pre  quests that must be done first
--   bar  "faction" or "other" when this character can never take it
--   spell  a spell it must know (or, below zero, must not know) to be offered it
---------------------------------------------------------------------------
local WARM_BATCH = 150   -- quests per step at most
local WARM_BUDGET = 6    -- milliseconds per step at most, so a slow machine never hitches
local WARM_GAP = 0.05
local WARM_GAP_CUT = 0.03  -- after a step that ran out of time, so a slow machine still finishes soon

local function HasBit(mask, n)
	return n and n >= 1 and math.floor(mask / 2 ^ (n - 1)) % 2 == 1
end

-- This character's bit in QuestieDB's race masks. QuestieDB's own table says which: the races
-- that are new in WoW Forever have numbers far above the bit they use. Without the table, the
-- classic rule (race n is bit n) is right for the classic races and nothing is assumed for others.
local function RaceBit()
	local raceID = ns.Num(select(3, UnitRace("player")))
	if not raceID then return nil end
	local l = L:Get()
	local byId = l and type(l.Enum) == "table" and l.Enum.raceMaskById
	if type(byId) == "table" then return ns.Num(byId[raceID]) end
	return raceID <= 30 and 2 ^ (raceID - 1) or nil
end

local function Barred(q)
	local races, classes = ns.Num(q.requiredRaces) or 0, ns.Num(q.requiredClasses) or 0
	if races > 0 then
		local bit = RaceBit()
		if bit and bit > 0 and math.floor(races / bit) % 2 == 0 then return "faction" end
	end
	if classes > 0 then
		local classID = select(3, UnitClass("player"))
		if ns.Num(classID) and not HasBit(classes, classID) then return "other" end
	end
	return nil
end

-- (1.29.2) Up to 40: a quest can list more than 6 earlier steps of which any one will do (one per
-- class or race), and the one you did may be the 7th; read fewer and the quest stays locked.
local function IdList(list, limit)
	local out
	if type(list) == "table" then
		for i = 1, math.min(#list, limit or 40) do
			local id = ns.Num(list[i])
			if id and id > 0 then out = out or {} out[#out + 1] = id end
		end
	end
	return out
end

-- What has to be done first. QuestieDB keeps two lists and they mean different things:
-- preQuestGroup is quests that must ALL be done, preQuestSingle is quests of which ANY ONE will
-- do (the same step under another number for another race or class, mostly). Returns the
-- all-of list and the any-of list; a single with one quest in it is simply required.
local function Pre(q, limit)
	local all, any = IdList(q.preQuestGroup, limit), IdList(q.preQuestSingle, limit)
	if any and #any == 1 then
		all = all or {}
		all[#all + 1] = any[1]
		any = nil
	end
	return all, any
end

-- Every quest that has to be done before this one, all the way back its chain. Cached in
-- `ancestors` (declared at the top, so Reset can clear it).
local function Ancestors(qid)
	local known = ancestors[qid]
	if known then return known end
	known = {}
	ancestors[qid] = known
	local queue, depth = { qid }, 0
	while #queue > 0 and depth < 12 do
		depth = depth + 1
		local nextQueue = {}
		for _, id in ipairs(queue) do
			local single, group = Field("Quest", id, "preQuestSingle"), Field("Quest", id, "preQuestGroup")
			for _, list in ipairs({ IdList(single, 12) or {}, IdList(group, 12) or {} }) do
				for _, p in ipairs(list) do
					if not known[p] and p ~= qid then
						known[p] = true
						nextQueue[#nextQueue + 1] = p
					end
				end
			end
		end
		queue = nextQueue
	end
	return known
end

-- (1.29.2) The quests after this one in its chain, by QuestieDB's nextQuestInChain (laterCache: at the top).
local function Later(qid)
	local known = laterCache[qid]
	if known then return known end
	known = {}
	laterCache[qid] = known
	local id = qid
	for _ = 1, 12 do
		id = ns.Num(Field("Quest", id, "nextQuestInChain"))
		if not id or id <= 0 or known[id] or id == qid then break end
		known[id] = true
	end
	return known
end

-- (1.29.2) Whether two quests are one quest under two numbers: same level, same turn-in, same objectives.
local function Sig(v, depth)
	if type(v) ~= "table" then return tostring(v) end
	if (depth or 0) > 4 then return "{}" end
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local parts = {}
	for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. Sig(v[k], (depth or 0) + 1) end
	return "{" .. table.concat(parts, ",") .. "}"
end
local function SameQuest(a, b)
	for _, key in ipairs({ "questLevel", "finishedBy", "objectives" }) do
		if Sig(Field("Quest", a, key)) ~= Sig(Field("Quest", b, key)) then return false end
	end
	return true
end

local function Entry(qid)
	local q = Quest(qid)
	if not q then return nil end
	local title = q.name
	if type(title) ~= "string" or title == "" or ns.IsSecret(title) then return nil end
	-- Placeholders left in the game's data, never offered to anyone: "<NYI> ...", "REUSE ME".
	-- (1.32.3) and the marks at the end too: "Praise from the Emerald Circle <NYI> <TXT>" (QuestieDB 1.1.14).
	if title:find("^%s*<") or title:find("<NYI>", 1, true) or title:upper():find("^REUSE ?ME") then return nil end
	local e = L:Ends(qid)
	-- No place to stand is still worth having: a quest with a name and a level is enough to
	-- search and to plan by. A giver in the other faction's capital is used only when there's
	-- no other.
	local s = e and e.start[1] or {}
	if e and ns.EnemyCity(s.m) then
		for _, other in ipairs(e.start) do
			if not ns.EnemyCity(other.m) then s = other break end
		end
	end
	local level = ns.Num(q.questLevel)
	local rl = ns.Num(q.requiredLevel)
	local pre, any = Pre(q)
	-- Quests that close this one: taking either shuts the other, and an optional lead-in is
	-- pointless once the quest it leads to is taken or done.
	local shut
	local function Shut(id)
		id = ns.Num(id)
		if id and id > 0 and id ~= qid then shut = shut or {} shut[#shut + 1] = id end
	end
	if type(q.exclusiveTo) == "table" then
		-- (1.29.2) all of them: the first riding quests each shut 12 others
		for i = 1, math.min(#q.exclusiveTo, 40) do Shut(q.exclusiveTo[i]) end
	end
	Shut(q.breadcrumbForQuestId)
	-- The same quest under another number: the game keeps separate copies of one quest for
	-- different races, classes or versions, all with one title and one giver. Finishing any of
	-- them finishes it as far as a player is concerned. A quest earlier or later in this one's
	-- own chain is a real part of it, not a twin, and is left out: every part of a chain like
	-- The Defias Brotherhood has the same title and giver.
	-- (1.29.2) And a twin is the same quest: the same level, the same turn-in and the same objectives.
	-- Same-titled quests that differ are different quests: The Binding at 10 and at 20, a
	-- battleground's quest for each bracket, the steps of a class chain QuestieDB links only forwards.
	local twins
	-- (1.29.3) The giver from the quest's own list when none of them has a place on a map.
	local giver = s.npcID or (type(q.startedBy) == "table" and type(q.startedBy[1]) == "table" and ns.Num(q.startedBy[1][1])) or nil
	if giver then
		local also = Field("Npc", giver, "questStarts")
		if type(also) == "table" then
			for i = 1, math.min(#also, 60) do
				local other = ns.Num(also[i])
				if other and other ~= qid and Name("Quest", other) == title
					and not Ancestors(qid)[other] and not Ancestors(other)[qid]
					and not Later(qid)[other] and not Later(other)[qid] and SameQuest(qid, other) then
					twins = twins or {} twins[#twins + 1] = other
				end
			end
		end
	end
	local special = ns.Num(q.specialFlags) or 0
	-- zs: the zone (an area number) or category the quest is filed under. Dungeons.lua uses it
	-- to tell which quests are done inside a dungeon.
	local zs = ns.Num(q.zoneOrSort)
	-- skill: a profession and the skill in it the quest asks for.  xl: the last level it is
	-- offered at.  parent: the quest this one is a part of, only offered while that one is in
	-- your log. QuestDB.lua's Status holds these up against the character as it is now.
	local skill = type(q.requiredSkill) == "table" and ns.Num(q.requiredSkill[1]) and q.requiredSkill[1] > 0
		and { q.requiredSkill[1], ns.Num(q.requiredSkill[2]) or 1 } or nil
	-- A profession QuestieDB names only as a specialization (the Gnome and Goblin Engineering
	-- quests): at least the profession itself.
	local spec = ns.Num(q.requiredSpecialization)
	if not skill and spec and spec > 0 then skill = { spec, 1 } end
	local xl, parent = ns.Num(q.requiredMaxLevel), ns.Num(q.parentQuest)
	-- spell: one the character must know to be offered it (riding, for the mount quests), or,
	-- when negative, one it must not know yet.
	local spell = ns.Num(q.requiredSpell)
	-- rep, repMax: { faction, standing } the character must be at least (or at most) at.
	-- untilDone: offered only until that quest is done.  startsWith: offered once that quest is
	-- taken or done.  pausedBy: not offered while that quest is in your log.
	local function Rep(v)
		local f, at = type(v) == "table" and ns.Num(v[1]), type(v) == "table" and ns.Num(v[2])
		return (f and f > 0 and at) and { f, at } or nil
	end
	local function Id(v) v = ns.Num(v) return (v and v > 0 and v ~= qid) and v or nil end
	return { t = title, l = (level and level > 0) and level or nil, rl = (rl and rl > 0) and rl or nil,
		m = s.m, x = s.x, y = s.y, f = e and e.start.side, pre = pre, any = any, bar = Barred(q), lib = true,
		shut = shut, twins = twins, again = (special % 2 == 1) or nil, zs = (zs and zs > 0) and zs or nil,
		skill = skill, xl = (xl and xl > 0) and xl or nil, parent = (parent and parent > 0 and parent ~= qid) and parent or nil,
		spell = (spell and spell ~= 0) and spell or nil, rep = Rep(q.requiredMinRep), repMax = Rep(q.requiredMaxRep),
		untilDone = Id(q.availableUntilCompleted), startsWith = Id(q.availableStartingWith), pausedBy = Id(q.disabledByQuest),
		-- (1.33) ev: the holiday it belongs to (Holidays.lua knows each one's quests and dates)
		ev = (ns.Holidays and ns.Holidays.Of(qid, ns.Num(q.zoneOrSort))) or L.HOLIDAY_SORT[ns.Num(q.zoneOrSort) or 0] }
end

-- (1.29.2) QuestieDB's categories for holiday quests, whose givers are only there for the holiday.
-- -22 holds Hallow's End, Winter Veil, the New Year and Love is in the Air.
L.HOLIDAY_SORT = { [-22] = "seasonal", [-366] = "lunar", [-369] = "midsummer" }
-- When each is on, as { from month, from day, to month, to day }, a few days wide either side:
-- a quest is offered then and not otherwise. Blizzard moves them a little from year to year.
L.HOLIDAY_DATES = {
	seasonal = { { 10, 15, 11, 3 }, { 12, 13, 1, 4 }, { 2, 1, 2, 21 } },
	lunar = { { 1, 15, 2, 28 } },
	midsummer = { { 6, 18, 7, 8 } },
}
-- Whether a holiday is on, today or on the date given ({ month, day }). True when the date can't be told.
function L.InSeason(kind, when)
	-- (1.33) Each holiday by its own dates, or because you chose its guide (Holidays.lua).
	if ns.Holidays and ns.Holidays.Known(kind) then return ns.Holidays:On(kind, when) end
	local spans = L.HOLIDAY_DATES[kind]
	if not spans then return true end
	if not when then
		-- WoW has date() (no os table); the tests' Lua has os.date
		local clock = (type(date) == "function" and date) or (type(os) == "table" and os.date) or nil
		if not clock then return true end
		local ok, d = pcall(clock, "*t")
		if not ok or type(d) ~= "table" or not d.month then return true end
		when = { d.month, d.day }
	end
	local here = when[1] * 100 + when[2]
	for _, s in ipairs(spans) do
		local from, to = s[1] * 100 + s[2], s[3] * 100 + s[4]
		if from <= to then
			if here >= from and here <= to then return true end
		elseif here >= from or here <= to then
			return true
		end
	end
	return false
end

-- The quest QuestieDB says comes next in this one's chain, or nil.
function L:NextInChain(questID)
	questID = ns.Num(questID)
	if not questID or not self:Get() then return nil end
	local known = nextCache[questID]
	if known == nil then
		known = ns.Num(Field("Quest", questID, "nextQuestInChain")) or false
		if known and known <= 0 then known = false end
		nextCache[questID] = known
	end
	return known or nil
end

-- Bankers QuestieDB knows (subName "Banker", or the banker NPC flag), friendly to side ("A" or
-- "H"; any when nil), as spots { m, x, y, name, npcID }. Every NPC is read in the background, a
-- few hundred a frame; done(spots) when finished. False when QuestieDB can't list its NPCs.
function L:FindBankers(side, done)
	local l = self:Get()
	local ND = l and l.Npc
	if type(ND) ~= "table" or type(ND.GetAllIds) ~= "function" then return false end
	local ok, ids = pcall(ND.GetAllIds)
	if not ok or type(ids) ~= "table" then return false end
	local out, i = {}, 1
	-- The banker flag's value differs between game flavors (256 or 131072): QuestieDB's own
	-- constant for this client, or none, and then only the "Banker" title counts.
	local bit = ns.Num(type(l.Enum) == "table" and type(l.Enum.npcFlags) == "table" and l.Enum.npcFlags.BANKER)
	if bit and bit <= 0 then bit = nil end
	local function step()
		if InCombatLockdown() then ns.After(2, step) return end
		local began = debugprofilestop and debugprofilestop()
		for n = 1, 400 do
			if began and n > 20 and debugprofilestop() - began > 4 then break end
			local id = ns.Num(ids[i])
			if not id then
				L:ReleaseCache()
				if done then done(out) end
				return
			end
			i = i + 1
			local sub = Field("Npc", id, "subName")
			local flags = ns.Num(Field("Npc", id, "npcFlags")) or 0
			if sub == "Banker" or (bit and flags % (bit * 2) >= bit) then
				local f = Field("Npc", id, "friendlyToFaction")
				if not side or type(f) ~= "string" or f == "" or f:find(side, 1, true) then
					Places(id, Name("Npc", id), out)
				end
			end
		end
		ns.After(0.05, step)
	end
	step()
	return true
end

-- Every quest number QuestieDB has a row for, ascending.
function L:QuestIds()
	local l = self:Get()
	local QD = l and l.Quest
	if type(QD) ~= "table" or type(QD.GetAllIds) ~= "function" then return nil end
	local ok, ids = pcall(QD.GetAllIds)
	return ok and type(ids) == "table" and ids or nil
end

function L:Layer() return layer end
function L:Count() return layerCount, nameOnly end
function L:Warming() return warming ~= nil end

-- Builds the layer in the background. Safe to call again; it only ever runs once at a time.
function L:Warm(done)
	if warming or not self:Get() then return false end
	local ids = self:QuestIds()
	if not ids then return false end
	layer, layerCount, nameOnly = {}, 0, 0
	local run = { i = 1 }
	warming = run
	local function step()
		if warming ~= run then return end
		if InCombatLockdown() then ns.After(2, step) return end
		local began = debugprofilestop and debugprofilestop()
		local cut
		for n = 1, WARM_BATCH do
			-- Out of time for this frame: carry on a moment later.
			if began and n > 10 and debugprofilestop() - began > WARM_BUDGET then cut = true break end
			local qid = ns.Num(ids[run.i])
			if not qid then
				warming = nil
				L:ReleaseCache()
				if ns.QuestDB then ns.QuestDB:ClearNearby() end
				ns:SendMessage("QUESTDB_UPDATED")
				ns:SendMessage("MAP_OFFERS_UPDATED")
				if done then done(layerCount) end
				return
			end
			run.i = run.i + 1
			local e = Entry(qid)
			if e then
				layer[qid] = e
				if e.m then layerCount = layerCount + 1 else nameOnly = nameOnly + 1 end
			end
		end
		ns.After(cut and WARM_GAP_CUT or WARM_GAP, step)
	end
	step()
	return true
end

local told
-- Reading every quest leaves QuestieDB holding a decoded copy of each row. NeverQuest keeps what
-- it needs in its own layer, so once that is built the copies are handed back (QuestieDB's own
-- InvalidateCache; it only means the next read decodes again). Left alone when Questie itself
-- is running, since those copies are then Questie's to use.
function L:ReleaseCache()
	local l = self:Get()
	local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
	if not l or type(l.InvalidateCache) ~= "function" or (loaded and ns.SafeCall(loaded, "Questie")) then return false end
	return pcall(l.InvalidateCache) and true or false
end

ns:RegisterEvent("PLAYER_ENTERING_WORLD", function()
	if layerCount == 0 and not warming then ns.After(3, function() L:Warm() end) end
	-- Set to use QuestieDB but it isn't there (a manual install without it): say so once a
	-- session, so an emptier map has an explanation.
	if not told and ns.db and ns.db.questdb.bundled ~= false and not L:Get() then
		told = true
		ns.After(6, function()
			if L:Get() then return end
			ns.Print(refused and TR["QuestieDB is installed but this version of NeverQuest can't read it. Update both through the CurseForge app; until then the map shows what NeverQuest has learned itself."]
				or TR["QuestieDB isn't installed, so the map only shows what NeverQuest has learned itself. The CurseForge app installs it with NeverQuest. To build your own database instead, choose Build my own under Options > Quest database."])
		end)
	end
end)

---------------------------------------------------------------------------
-- /nq lib
---------------------------------------------------------------------------
local function Show(v, depth)
	depth = depth or 0
	local t = type(v)
	if t == "string" then return '"' .. (#v > 60 and (v:sub(1, 60) .. "...") or v) .. '"' end
	if t ~= "table" then return tostring(v) end
	if depth >= 3 then return "{...}" end
	local parts, n = {}, 0
	for k, val in pairs(v) do
		n = n + 1
		if n > 10 then parts[#parts + 1] = "..." break end
		parts[#parts + 1] = tostring(k) .. "=" .. Show(val, depth + 1)
	end
	return "{" .. table.concat(parts, ", ") .. "}"
end

function L:Version()
	local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	local v = get and ns.SafeCall(get, "QuestieDB", "Version")
	return type(v) == "string" and v ~= "" and v or nil
end

-- QuestieDB's own author line, from its TOC, or nil when it isn't installed.
function L:Authors()
	if not self:Installed() then return nil end
	local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	local who = get and ns.SafeCall(get, "QuestieDB", "Author")
	return type(who) == "string" and who ~= "" and not ns.IsSecret(who) and who or nil
end

-- One coloured line on whether QuestieDB is there to be used, whatever the setting says: for
-- the setup wizard, where the choice is made.
function L:Short()
	if not self:Installed() then
		return TR["|cffff9933QuestieDB isn't installed right now, so NeverQuest works from its own data either way. The CurseForge app installs it with NeverQuest.|r"]
	end
	if not Find() then
		return TR["|cffff9933QuestieDB is installed, but this version of NeverQuest can't read it. Update both through the CurseForge app.|r"]
	end
	local v = self:Version()
	return "|cff33ff33QuestieDB" .. (v and (" " .. v) or "") .. " is installed.|r"
end

-- What NeverQuest makes of one quest from QuestieDB, worked out afresh: for /nq lib <id>.
function L:Entry(questID)
	questID = ns.Num(questID)
	return questID and self:Get() and Entry(questID) or nil
end

function L:StatusLines(questID)
	local lines = {}
	local l = self:Get()
	if ns.db.questdb.bundled == false then
		lines[#lines + 1] = TR["QuestieDB: not in use. You chose to build your own quest database, so NeverQuest goes by what it has seen itself. /nq db bundled on uses QuestieDB again."]
	elseif refused then
		lines[#lines + 1] = TR["QuestieDB: installed, but this version of NeverQuest can't read it. Update both through the CurseForge app. Until then NeverQuest goes by what it has learned itself."]
	elseif not l then
		lines[#lines + 1] = TR["QuestieDB: not installed. NeverQuest lists it as a required dependency, so the CurseForge app installs it for you; with a manual install, add the QuestieDB addon. Until then NeverQuest goes by what it has learned itself."]
	else
		lines[#lines + 1] = ns.Lf("QuestieDB%s in use: %d quests placed on the map and %d more known by name and level only%s. QuestieDB is built and curated by the Questie team and updated separately; /nq db bundled off builds your own database instead.",
			self:Version() and (" " .. self:Version()) or "", layerCount, nameOnly, warming and ", still loading" or "")
	end
	if l and questID then
		lines[#lines + 1] = "QuestieDB's answer for quest " .. questID .. ": " .. Show(Quest(questID))
		local e = self:Ends(questID)
		if not e then
			lines[#lines + 1] = TR["nothing NeverQuest can use from that."]
		else
			for _, key in ipairs({ "start", "finish" }) do
				local s = Pick(e[key])
				lines[#lines + 1] = string.format("%s: %s%s", key, e[key].name or "(no name)",
					s and ns.Lf(" at %s %.1f, %.1f (%d places)", ns.Nav.MapName(s.m) or s.m, s.x * 100, s.y * 100, #e[key]) or ", no place on a map NeverQuest knows")
			end
		end
		-- And what that comes to for this character, which is the usual question.
		local entry = Entry(questID)
		if not entry then
			lines[#lines + 1] = TR["NeverQuest leaves this one out: no name, or a placeholder the game never offers."]
		elseif ns.QuestDB then
			local why = { done = "done, or closed by a quest you took or finished", log = "in your log", available = "open to you now",
				later = "opens at level " .. tostring(entry.rl or entry.l or "?"), locked = "waiting on an earlier quest, a profession skill or the quest it is a part of",
				faction = "not for your race or faction", other = "not for this character (class, profession or level)", ["repeat"] = "a repeatable hand-in, not shown as a new quest" }
			local st = ns.QuestDB:Status(questID, ns.QuestDB:Get(questID) or entry)
			lines[#lines + 1] = "for this character: " .. (why[st] or st) .. "."
		end
	end
	return lines
end

local function LibCommand(rest)
	rest = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	if (rest == "on" or rest == "off") and ns.QuestDB then ns.QuestDB:SetBundled(rest == "on") end
	for _, line in ipairs(L:StatusLines(tonumber(rest))) do ns.Print(line) end
end
ns:AddSlash("lib", LibCommand, "/nq lib [on | off | <quest number>] - QuestieDB: whether it is in use, and what it says about a quest for this character")
ns:AddSlash("questiedb", LibCommand)
