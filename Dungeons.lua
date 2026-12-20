-- NeverQuest Dungeons: get a dungeon's quests, and whatever has to be done first, before you run it.
--
-- With the option on (Options > Guide & Routes, or the setup wizard), for each dungeon you've
-- ticked whose level window is coming up, the route picks up its quests. When a quest isn't open
-- to you yet, the route goes for the first quest of the chain that leads to it. Those pickups, and
-- the pre-quests already in your log, count for a lot more on the route than ordinary quests.
-- Dungeon quests in your log wait for the dungeon instead of sending you to its entrance alone.
--
-- Which quests belong to which dungeon comes from three places:
--   * QuestieDB, which files each quest under a zone or a dungeon (not used with Build my own);
--   * the game, which tags a dungeon quest "Dungeon" and says which map it belongs to (this is
--     how dungeons missing from the list below are found, the ones new in WoW Forever among them);
--   * your quest log, which lists dungeon quests under the dungeon's name. Anything one of your
--     characters picks up is remembered for all of them.

local ADDON, ns = ...
local TR = ns.L
local DQ = {}
ns.Dungeons = DQ

-- The game's area numbers for the classic dungeons, which is how QuestieDB files their quests.
-- For dungeons not listed here, the game and your quest log find their quests.
DQ.AREA = {
	["Ragefire Chasm"] = 2437, ["The Deadmines"] = 1581, ["Wailing Caverns"] = 718,
	["Shadowfang Keep"] = 209, ["Blackfathom Deeps"] = 719, ["The Stockade"] = 717,
	["Razorfen Kraul"] = 491, ["Gnomeregan"] = 721, ["Scarlet Monastery"] = 796,
	["Razorfen Downs"] = 722, ["Uldaman"] = 1337, ["Zul'Farrak"] = 1176, ["Maraudon"] = 2100,
	["Temple of Atal'Hakkar"] = 1417, ["Blackrock Depths"] = 1584,
}
-- The dungeons new in WoW Forever, under the area numbers QuestieDB files their quests by
-- (from QuestieDB's own list of zones; each dungeon's parts have numbers of their own).
DQ.MORE_AREAS = {
	[16544] = "City of Dalaran", [16558] = "City of Dalaran", [16559] = "City of Dalaran",
	[16560] = "City of Dalaran", [16562] = "City of Dalaran",
	[16550] = "The Drowned City", [16554] = "Blackmaw Hold",
	[16611] = "Ruins of Lordaeron", [16612] = "Ruins of Lordaeron", [16614] = "Ruins of Lordaeron",
	[16615] = "Ruins of Lordaeron", [16617] = "Ruins of Lordaeron",
	[16620] = "Alcaz Prison", [16667] = "Shaper's Terrace",
	[16732] = "Excavation Site: Wetlands", [16877] = "Excavation Site: Wetlands",
	[16878] = "Excavation Site: Wetlands", [16879] = "Excavation Site: Wetlands",
	[16880] = "Excavation Site: Wetlands",
	[16842] = "Krol'dok Stronghold", [16919] = "The Hall of Thanes", [17803] = "Blackrock Depths",
}
-- Other names the game uses for the same dungeon.
local ALIAS = { ["the sunken temple"] = "Temple of Atal'Hakkar", ["sunken temple"] = "Temple of Atal'Hakkar",
	["stormwind stockade"] = "The Stockade", ["the stormwind stockade"] = "The Stockade" }

local LEAD = 2             -- levels before a dungeon's window when its quests start being gathered
local PRE_DEPTH = 8        -- how far back a chain is followed to find what opens a quest
local TAG_DUNGEON = 81     -- the game's quest tag for a dungeon quest
local ASK_PER_TICK = 6
local TICK = 2
local PLAN_TTL = 3

function DQ:On() return ns.db.guide.dungeonQuests ~= false end

-- Names as the player's client shows them. The tables above keep the English names, which is how
-- QuestieDB and the saved settings know them; these only change what's on screen.
local shownDungeon = {}
function DQ:Display(name)
	if not name or ns.locale == "enUS" then return name end
	if shownDungeon[name] ~= nil then return shownDungeon[name] or name end
	local found = false
	if GetRealZoneText and ns.Places and ns.Places.INSTANCE then
		for id, en in pairs(ns.Places.INSTANCE) do
			if en == name then
				local ok, s = pcall(GetRealZoneText, id)
				if ok and type(s) == "string" and s ~= "" then found = s break end
			end
		end
	end
	shownDungeon[name] = found
	return found or name
end

function DQ:KeyName(k)
	if not k then return "" end
	if ns.locale ~= "enUS" and k.item then
		local s = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(k.item)
		if not s and GetItemInfo then s = GetItemInfo(k.item) end
		if type(s) == "string" and s ~= "" then return s end
	end
	return k.name
end

function DQ:Wanted(name)
	local skip = ns.db.guide.dungeonSkip
	return not (type(skip) == "table" and skip[name])
end

local function Changed()
	DQ:Forget()
	if ns.Planner then ns.Planner.dirty = true end
	if ns.Guide then ns.Guide:Refresh() end
	ns:SendMessage("DUNGEONS_UPDATED")
end

function DQ:SetWanted(name, on)
	if type(ns.db.guide.dungeonSkip) ~= "table" then ns.db.guide.dungeonSkip = {} end
	ns.db.guide.dungeonSkip[name] = (not on) or nil
	Changed()
end

function DQ:SetOn(on)
	ns.db.guide.dungeonQuests = on and true or false
	Changed()
end

---------------------------------------------------------------------------
-- Names
---------------------------------------------------------------------------
local function Norm(s)
	if type(s) ~= "string" or ns.IsSecret(s) then return nil end
	s = s:lower()
	return ALIAS[s] and ALIAS[s]:lower() or s
end

local byName
-- The dungeon entry (from the 1-60 plan's list) a name refers to, or nil. Ignores "The".
function DQ:ByName(name)
	local n = Norm(name)
	if not n then return nil end
	if not byName then
		byName = {}
		for _, d in ipairs(ns.Profiles.DUNGEONS) do
			local key = d[1]:lower()
			byName[key] = d[1]
			byName[(key:gsub("^the ", ""))] = d[1]
		end
	end
	return byName[n] or byName[(n:gsub("^the ", ""))]
end

-- The dungeons for this character's side, in level order: { name, from, to }.
function DQ:List()
	local plan = ns.Profiles and ns.Profiles:Mine()
	return plan and plan.dungeons or {}
end

function DQ:Info(name)
	for _, d in ipairs(self:List()) do if d.name == name then return d end end
end

---------------------------------------------------------------------------
-- Which quests belong to which dungeon
---------------------------------------------------------------------------
local index            -- [dungeon] = { [questID] = true }
local ofQuest          -- [questID] = dungeon
local areaName = {}    -- [area] = dungeon or false

local function AreaDungeon(area)
	local known = areaName[area]
	if known ~= nil then return known or nil end
	known = false
	for name, id in pairs(DQ.AREA) do
		if id == area then known = name break end
	end
	if not known and DQ.MORE_AREAS[area] then known = DQ:ByName(DQ.MORE_AREAS[area]) or false end
	-- QuestieDB's own dungeon list: the other numbers a dungeon's quests are filed under (most
	-- of Gnomeregan's and Uldaman's), and the dungeons that are new in WoW Forever.
	if not known and ns.Library then
		known = DQ:ByName(ns.Library:DungeonName(area)) or false
	end
	-- And an area neither has a number for: the game names it.
	if not known and C_Map and C_Map.GetAreaInfo then
		known = DQ:ByName(ns.SafeCall(C_Map.GetAreaInfo, area)) or false
	end
	areaName[area] = known
	return known or nil
end

DQ._AreaDungeon = AreaDungeon

local function Add(name, qid)
	if not (name and qid) then return end
	index[name] = index[name] or {}
	index[name][qid] = true
	ofQuest[qid] = name
end

local keyChain   -- [qid] = { key, gives }: the instance key a quest leads to (DQ:KeyFor)
function DQ:Forget() index, ofQuest, areaName = nil, nil, {} self.plan = nil keyChain = nil end

function DQ:Index()
	if index then return index end
	index, ofQuest = {}, {}
	for qid, e in pairs(ns.Library and ns.Library:Layer() or {}) do
		if e.zs then Add(AreaDungeon(e.zs), qid) end
	end
	for qid, name in pairs(ns.db.dungeonLearned or {}) do
		local d = self:ByName(name)
		if d then Add(d, qid) end
	end
	return index
end

-- The dungeon a quest is done in, or nil.
function DQ:QuestDungeon(qid)
	self:Index()
	return qid and ofQuest[qid] or nil
end

function DQ:QuestsFor(name)
	return self:Index()[name] or {}
end

function DQ:Learn(qid, name, why)
	local d = self:ByName(name)
	if not (qid and d) then return false end
	if ns.db.dungeonLearned[qid] == d then return false end
	ns.db.dungeonLearned[qid] = d
	if index then Add(d, qid) end
	self.plan = nil
	ns.Debug(ns.Lf("dungeons: quest %d belongs to %s (%s)", qid, d, why or "?"))
	return true
end

-- Your quest log lists dungeon quests under the dungeon's name.
function DQ:LearnFromLog()
	local any = false
	for _, e in ipairs(ns.Quests.log or {}) do
		if e.zone and self:ByName(e.zone) and self:Learn(e.questID, e.zone, "quest log") then any = true end
	end
	if any then Changed() end
end

-- The game, for quests QuestieDB doesn't place: is it tagged Dungeon, and which map is it on?
-- Asked a few at a time for the quests near the dungeons you're heading for.
local asked = {}
function DQ:Ask(qid)
	local checked = ns.db.dungeonChecked
	if checked[qid] or ns.db.dungeonLearned[qid] then return nil end
	if not (C_QuestLog and C_QuestLog.GetQuestTagInfo) then checked[qid] = true return false end
	local info = ns.SafeCall(C_QuestLog.GetQuestTagInfo, qid)
	if type(info) ~= "table" then
		if not asked[qid] then
			asked[qid] = 1
			if C_QuestLog.RequestLoadQuestByID then pcall(C_QuestLog.RequestLoadQuestByID, qid) end
			return nil
		end
		asked[qid] = asked[qid] + 1
		-- The game has had a few goes and has nothing to say: an ordinary quest.
		if asked[qid] >= 4 then checked[qid] = true end
		return nil
	end
	checked[qid] = true
	if ns.Num(info.tagID) ~= TAG_DUNGEON then return false end
	local map = GetQuestUiMapID and ns.Num(ns.SafeCall(GetQuestUiMapID, qid))
	local name = map and map > 0 and ((ns.Places and ns.Places.DUNGEON_MAP[map]) or ns.Nav.MapName(map))
	if name and self:Learn(qid, name, "quest tag") then return true end
	return false
end

local pendingAsk = {}
function DQ:QueueAsks()
	wipe(pendingAsk)
	if not self:On() then return end
	local level = UnitLevel("player") or 1
	local lo, hi
	for _, d in ipairs(self:List()) do
		if self:Wanted(d.name) and level >= d.from - LEAD - 2 and level <= d.to then
			lo, hi = math.min(lo or d.from, d.from - 3), math.max(hi or d.to, d.to + 2)
		end
	end
	if not lo then return end
	local checked, learned = ns.db.dungeonChecked, ns.db.dungeonLearned
	self:Index()
	for qid, q in ns.QuestDB:Each() do
		local l = q.l or q.rl
		if l and l >= lo and l <= hi and not checked[qid] and not learned[qid] and not ofQuest[qid] then
			pendingAsk[#pendingAsk + 1] = qid
		end
	end
end

function DQ:Tick()
	if not self:On() or #pendingAsk == 0 or InCombatLockdown() then return end
	local any = false
	for _ = 1, ASK_PER_TICK do
		local qid = table.remove(pendingAsk, 1)
		if not qid then break end
		local got = self:Ask(qid)
		if got == nil and not ns.db.dungeonChecked[qid] then pendingAsk[#pendingAsk + 1] = qid end
		if got then any = true end
	end
	if any then Changed() end
end

---------------------------------------------------------------------------
-- What to do about the dungeons ahead
---------------------------------------------------------------------------
local function Done(id) return ns.SafeCall(C_QuestLog.IsQuestFlaggedCompleted, id) == true end
local function OnQuest(id) return ns.SafeCall(C_QuestLog.IsOnQuest, id) == true end

-- What has to be done before a quest: its own list, and the quest before it in its chain.
local function Pres(qid, q)
	local out, seen = {}, {}
	for _, p in ipairs(q and q.pre or {}) do
		if not seen[p] then seen[p] = true out[#out + 1] = p end
	end
	-- Any one of these will do. With one done already, none of the others matters.
	local one = false
	for _, p in ipairs(q and q.any or {}) do if Done(p) then one = true end end
	if not one then
		for _, p in ipairs(q and q.any or {}) do
			if not seen[p] then seen[p] = true out[#out + 1] = p end
		end
	end
	local prev = ns.QuestDB:PrevQuest(qid)
	if prev and not seen[prev] then out[#out + 1] = prev end
	return out
end

-- The item a quest starts from, when it starts from one (Library.lua), or nil.
local function StartItem(qid)
	local L = ns.Library
	return qid and L and L.StartItem and L:StartItem(qid) or nil
end

-- A quest picked up inside a dungeon you aren't in now (its giver is in there): the dungeon, as
-- the Dungeons window names it, and the giver's name. Nil when it's picked up out in the world,
-- or you're in that dungeon (then it's a pickup like any other).
local function Away(qid)
	if not qid then return nil end
	local L = ns.Library
	local d, giver
	if L and L.StartInside then d, giver = L:StartInside(qid) end
	if not d then
		-- (or what's known of where it's picked up is on the dungeon's own map)
		local q = ns.QuestDB and ns.QuestDB:Get(qid)
		local info = q and q.m and C_Map and C_Map.GetMapInfo and ns.SafeCall(C_Map.GetMapInfo, q.m)
		local dungeonType = Enum and Enum.UIMapType and Enum.UIMapType.Dungeon or 4
		if info and info.mapType == dungeonType then d = info.name end
	end
	if not d then return nil end
	d = DQ:ByName(d) or d
	if DQ:Inside(d) then return nil end
	return d, giver or (ns.Quests.GiverName and ns.Quests:GiverName(qid))
end

-- The first quest you can pick up that leads to this one: the quest itself when it is open,
-- else the earliest open quest back along its chain. Second answer: a quest on the way that is
-- already in your log (nothing to pick up, just finish it).
-- An open quest on the way that starts from a dropped item, or from a giver inside a dungeon
-- you aren't in, can't be picked up out in the world, so it isn't an answer; it's left in
-- seen.drop or seen.inside for the caller (somewhere to go instead).
local function FirstOpen(qid, depth, seen)
	local D = ns.QuestDB
	local q = D:Get(qid)
	for _, pre in ipairs(Pres(qid, q)) do
		if not seen[pre] then
			seen[pre] = true
			if not Done(pre) then
				if OnQuest(pre) then return nil, pre end
				local st = D:Status(pre)
				if st == "available" then
					local pq = D:Get(pre)
					local away = Away(pre)
					if pq and pq.m and pq.x and not away then return pre end
					if StartItem(pre) then seen.drop = seen.drop or pre
					elseif away then seen.inside = seen.inside or pre end
				elseif st == "locked" and depth < PRE_DEPTH then
					local found, inLog = FirstOpen(pre, depth + 1, seen)
					if found or inLog then return found, inLog end
				end
			end
		end
	end
	return nil
end

-- A row with nothing to pick up out in the world: what there is instead. drop: a quest that
-- starts from a dropped item. inside: one picked up from a giver inside a dungeon. unplaced: an
-- open quest whose giver isn't known.
local function Elsewhere(r, qid, st, seen)
	if st == "available" and StartItem(qid) then r.drop = qid
	elseif st == "available" and Away(qid) then r.inside = qid
	else r.drop, r.inside = seen.drop, (not seen.drop) and seen.inside or nil end
	r.unplaced = (st == "available" and not r.drop and not r.inside) or nil
end

---------------------------------------------------------------------------
-- Instance keys: the ones a quest gives you. Each is gathered from its level like a dungeon's
-- quests, ahead of them: the quest that gives it, or the first open quest before it, and the
-- quests of its chain in your log count for more. Quests that lead to a key say so.
---------------------------------------------------------------------------
-- quests: the ones that give it (QuestieDB's own list of quests that reward the item is added).
-- from: the level the route starts on it.
DQ.KEYS = {
	{ item = 267089, name = "Krol'dok Compound Key", dungeon = "Krol'dok Stronghold", from = 38, quests = { 94974, 94981 } },
	{ item = 17191, name = "Scepter of Celebras", dungeon = "Maraudon", from = 46, quests = { 7046 } },
	{ item = 11000, name = "Shadowforge Key", dungeon = "Blackrock Depths", from = 50, quests = { 3802 } },
	{ item = 13704, name = "Skeleton Key", dungeon = "Scholomance", from = 56, quests = { 5505, 5511 } },
	{ item = 12344, name = "Seal of Ascension", dungeon = "Upper Blackrock Spire", from = 56, quests = { 4743 } },
}
local KEY_DEPTH = 12   -- how far back a key's chain is followed

-- Its own switch, apart from dungeon quests: keys can be gathered with dungeon quests off, and the
-- other way round.
function DQ:KeysOn() return ns.db.guide.dungeonKeys ~= false end
-- Either of them on: the route has a plan to follow.
function DQ:Active() return self:On() or self:KeysOn() end
-- (1.33.5) Dungeon hand-ins wait for a group: see Planner.lua. Joining or leaving one changes the route.
local grouped
ns:RegisterEvent("GROUP_ROSTER_UPDATE", function()
	local now = IsInGroup and IsInGroup() and true or false
	if now == grouped then return end
	grouped = now
	if ns.db and ns.db.guide.dungeonWait ~= false then
		if ns.Planner then ns.Planner.dirty = true end
		if ns.Guide then ns.Guide:Refresh() end
	end
end)
function DQ:WaitOn() return ns.db.guide.dungeonWait ~= false end
function DQ:SetWaitOn(v)
	ns.db.guide.dungeonWait = v and true or false
	if ns.Planner then ns.Planner.dirty = true end
	if ns.Guide then ns.Guide:Refresh() end
end
function DQ:SetKeysOn(v)
	ns.db.guide.dungeonKeys = v and true or false
	self.plan = nil
	if ns.Guide then ns.Guide:Refresh() end
end

-- Every quest that gives this key.
function DQ:KeyQuests(k)
	local out, seen = {}, {}
	for _, q in ipairs(k.quests or {}) do if not seen[q] then seen[q] = true out[#out + 1] = q end end
	local L = ns.Library
	local more = L and L.ItemRewardQuests and L:ItemRewardQuests(k.item)
	for _, q in ipairs(more or {}) do if not seen[q] then seen[q] = true out[#out + 1] = q end end
	return out
end

-- The quest that gives this character the key (the right one for your side), or nil.
function DQ:KeyQuest(k)
	local D = ns.QuestDB
	if not D then return nil end
	for _, qid in ipairs(self:KeyQuests(k)) do
		local st = D:Status(qid)
		if st ~= "faction" and st ~= "other" then return qid, st end
	end
	return nil
end

function DQ:HasKey(k)
	for _, qid in ipairs(self:KeyQuests(k)) do if Done(qid) then return true end end
	local count = (C_Item and C_Item.GetItemCount) or GetItemCount
	local n = count and ns.SafeCall(count, k.item, true)
	return (ns.Num(n) or 0) > 0
end

-- The keys this character can get, by level.
function DQ:KeyList()
	local out = {}
	for _, k in ipairs(self.KEYS) do if self:KeyQuest(k) then out[#out + 1] = k end end
	table.sort(out, function(a, b) return a.from < b.from end)
	return out
end

-- The key a quest leads to: it gives the key, or it comes before the quest that does.
-- Returns the key and whether this quest gives it.
function DQ:KeyFor(qid)
	if not qid then return nil end
	if not keyChain then
		keyChain = {}
		local D = ns.QuestDB
		local function Walk(q, k, depth, seen)
			for _, pre in ipairs(Pres(q, D and D:Get(q))) do
				if not seen[pre] then
					seen[pre] = true
					keyChain[pre] = keyChain[pre] or { key = k }
					if depth < KEY_DEPTH then Walk(pre, k, depth + 1, seen) end
				end
			end
		end
		for _, k in ipairs(self.KEYS) do
			for _, kq in ipairs(self:KeyQuests(k)) do
				keyChain[kq] = { key = k, gives = true }
				if D then Walk(kq, k, 1, { [kq] = true }) end
			end
		end
	end
	local c = keyChain[qid]
	if c then return c.key, c.gives end
	return nil
end

-- "gives the Shadowforge Key (Blackrock Depths)" or "leads to ...".
function DQ:KeyNote(qid)
	local k, gives = self:KeyFor(qid)
	if not k then return nil end
	return gives and ns.Lf("gives the %s (%s)", self:KeyName(k), self:Display(k.dungeon)) or ns.Lf("leads to the %s (%s)", self:KeyName(k), self:Display(k.dungeon))
end

-- Where a key stands for you: { key, have, quest, status, target, preInLog }.
function DQ:KeyRows()
	local D, out = ns.QuestDB, {}
	for _, k in ipairs(self:KeyList()) do
		local kq, st = self:KeyQuest(k)
		local r = { key = k, quest = kq, status = st, have = self:HasKey(k) }
		if not r.have and kq and D then
			local q = D:Get(kq)
			if st == "available" and q and q.m and q.x and not Away(kq) then
				r.target = kq
			elseif st == "available" or st == "locked" then
				local seen = { [kq] = true }
				r.target, r.preInLog = FirstOpen(kq, 1, seen)
				if not r.target and not r.preInLog then
					-- Nothing to pick up out in the world: a quest that starts from a dropped item
					-- or from a giver inside a dungeon, or an open quest whose giver isn't known.
					Elsewhere(r, kq, st, seen)
				end
			end
		end
		out[#out + 1] = r
	end
	return out
end

-- The plan for the dungeons ahead, worked out every few seconds:
--   picks    { qid, forQid, dungeon, pre } quests to pick up, dungeon quests and pre-quests
--   wait     [qid] = dungeon   dungeon quests in your log, done in the dungeon
--   prep     [qid] = { dungeon, forQid }   quests in your log that open a dungeon quest
--   rows     { name, from, to, inLog, open, pre, later, done, total } per dungeon
function DQ:Plan()
	local now = GetTime()
	if self.plan and now - self.planAt < PLAN_TTL then return self.plan end
	local plan = { picks = {}, wait = {}, prep = {}, rows = {}, byQuest = {} }
	self.plan, self.planAt = plan, now
	if not self:Active() or not ns.QuestDB then return plan end
	local dungeonsOn = self:On()
	local D = ns.QuestDB
	local level = UnitLevel("player") or 1
	local taken = {}
	for _, d in ipairs(dungeonsOn and self:List() or {}) do
		local quests = self:QuestsFor(d.name)
		local row = { name = d.name, from = d.from, to = d.to, inLog = 0, open = 0, pre = 0, later = 0, done = 0, total = 0 }
		local active = self:Wanted(d.name) and level >= d.from - LEAD and level <= d.to
		for qid in pairs(quests) do
			local q = D:Get(qid)
			local st = D:Status(qid, q)
			if st ~= "faction" and st ~= "other" and st ~= "repeat" then
				row.total = row.total + 1
				if st == "done" then
					row.done = row.done + 1
				elseif st == "log" then
					row.inLog = row.inLog + 1
					if active then plan.wait[qid] = d.name end
				elseif st == "later" then
					row.later = row.later + 1
				elseif active then
					local target, inLog
					if st == "available" and q and q.m and q.x and not Away(qid) then
						target = qid
					elseif st == "available" and Away(qid) then
						target = nil   -- picked up inside: when you run it, not a stop out in the world
					else
						target, inLog = FirstOpen(qid, 1, { [qid] = true })
					end
					if target and not taken[target] then
						taken[target] = true
						local pick = { qid = target, forQid = qid, dungeon = d.name, pre = target ~= qid }
						plan.picks[#plan.picks + 1] = pick
						plan.byQuest[target] = pick
						if target == qid then row.open = row.open + 1 else row.pre = row.pre + 1 end
					elseif inLog and not plan.prep[inLog] then
						plan.prep[inLog] = { dungeon = d.name, forQid = qid }
					end
				end
			end
		end
		row.active = active
		plan.rows[#plan.rows + 1] = row
	end
	-- Keys you don't have yet, from their level: ahead of the dungeon quests.
	if self:KeysOn() then
		for _, r in ipairs(self:KeyRows()) do
			local k = r.key
			if not r.have and r.quest and level >= k.from then
				if r.target then
					local pick = plan.byQuest[r.target]
					if pick then
						pick.key = pick.key or k
					else
						pick = { qid = r.target, forQid = r.quest, dungeon = k.dungeon, pre = r.target ~= r.quest, key = k }
						taken[r.target] = true
						plan.picks[#plan.picks + 1] = pick
						plan.byQuest[r.target] = pick
					end
				end
				-- The key quest or a quest before it, in your log: done first (unless it's done inside).
				local inLog = (r.status == "log") and r.quest or r.preInLog
				if inLog and not plan.wait[inLog] and not self:QuestDungeon(inLog) then
					local prep = plan.prep[inLog]
					if prep then prep.key = prep.key or k
					else plan.prep[inLog] = { dungeon = k.dungeon, forQid = r.quest, key = k } end
				end
			end
		end
	end
	return plan
end

-- What the guide says about a quest: a pickup for a dungeon, a quest that opens one, or a
-- dungeon quest waiting for its dungeon. Nil when it is none of those.
function DQ:Note(qid)
	if not (qid and self:Active()) then return nil end
	local plan = self:Plan()
	-- A quest that gives an instance key, or leads to one, says so first.
	local keyNote = self:KeysOn() and self:KeyNote(qid)
	if keyNote then return keyNote end
	if not self:On() then return nil end
	local pick = plan.byQuest[qid]
	if pick then
		return pick.pre and ns.Lf("pre-quest for %s (%s)", self:Title(pick.forQid), self:Display(pick.dungeon))
			or ns.Lf("dungeon quest: %s", self:Display(pick.dungeon))
	end
	local prep = plan.prep[qid]
	if prep then return ns.Lf("opens %s (%s)", self:Title(prep.forQid), self:Display(prep.dungeon)) end
	local d = plan.wait[qid] or self:QuestDungeon(qid)
	if d then return ns.Lf("done in %s", self:Display(d)) end
	return nil
end

---------------------------------------------------------------------------
-- The Dungeons window (DungeonsUI.lua): every dungeon, and each of its quests
-- with what's in the way, so you can go and get any of them yourself.
---------------------------------------------------------------------------
-- Entrances of the dungeons new in WoW Forever, for a QuestieDB that doesn't list them yet:
-- { area, x, y } in percent, as QuestieDB gives them.
DQ.MORE_ENTRANCES = {
	["City of Dalaran"] = { 36, 8.46, 59.21 }, ["The Drowned City"] = { 33, 21.24, 27.81 },
	["Blackmaw Hold"] = { 16, 38.58, 33.22 }, ["Ruins of Lordaeron"] = { 1497, 72.41, 11.37 },
	["Alcaz Prison"] = { 15, 75.27, 14.09 }, ["Shaper's Terrace"] = { 490, 48, 6.03 },
	["Excavation Site: Wetlands"] = { 11, 47.79, 56.16 }, ["Krol'dok Stronghold"] = { 16591, 37.45, 37.3 },
	["The Hall of Thanes"] = { 1537, 27.63, 47.83 },
}

-- Where a dungeon's entrance is: { m, x, y } or nil.
function DQ:Entrance(name)
	local L = ns.Library
	if not L then return nil end
	local e = L.DungeonEntrance and L:DungeonEntrance(name)
	if e then return e end
	local more = self.MORE_ENTRANCES[name]
	local m = more and L.AreaMap and L:AreaMap(more[1])
	if m then return { m = m, x = more[2] / 100, y = more[3] / 100 } end
	return nil
end

-- When a ticked dungeon's quests are gathered by the route: from this level to its top.
function DQ:GatherFrom(d) return math.max(1, d.from - LEAD) end

-- Each of a dungeon's quests and where it stands for you:
--   { qid, q, status, target (the quest to pick up: this one or the first open step before it),
--     preInLog (a quest in your log that opens it) }
-- Quests this character can never take are left out.
function DQ:Details(name)
	local D, out = ns.QuestDB, {}
	if not D then return out end
	for qid in pairs(self:QuestsFor(name)) do
		local q = D:Get(qid)
		local st = D:Status(qid, q)
		if st ~= "faction" and st ~= "other" and st ~= "repeat" then
			local r = { qid = qid, q = q, status = st, dungeon = name }
			if st == "available" and q and q.m and q.x and not Away(qid) then
				r.target = qid
			elseif st == "available" or st == "locked" then
				local seen = { [qid] = true }
				r.target, r.preInLog = FirstOpen(qid, 1, seen)
				if not r.target and not r.preInLog then Elsewhere(r, qid, st, seen) end
			end
			out[#out + 1] = r
		end
	end
	local ORDER = { log = 1, available = 2, locked = 3, later = 4, done = 5 }
	table.sort(out, function(a, b)
		local oa, ob = ORDER[a.status] or 3, ORDER[b.status] or 3
		if oa ~= ob then return oa < ob end
		local la, lb = (a.q and (a.q.l or a.q.rl)) or 0, (b.q and (b.q.l or b.q.rl)) or 0
		if la ~= lb then return la < lb end
		return a.qid < b.qid
	end)
	return out
end

-- Go and get every instance key you can work on now: each one's next quest goes on the route.
function DQ:GetAllKeys()
	local n = 0
	if not ns.Advisor then return 0 end
	for _, r in ipairs(self:KeyRows()) do
		if r.target and not ns.Advisor:IsGoingBack(r.target) then
			ns.Advisor:GoBack(r.target, true, true)
			n = n + 1
		end
	end
	ns.Print(n > 0 and ns.Pl(n, "instance keys: %d quest on your route now.", "instance keys: %d quests on your route now.", n)
		or TR["instance keys: nothing you can pick up right now."])
	return n
end

local function Place(qid)
	local q = ns.QuestDB and ns.QuestDB:Get(qid)
	if not (q and q.m and q.x) then return nil end
	return q.m, q.x, q.y, ns.Nav.MapName(q.m)
end

-- What the route does with a dungeon, in a few words.
function DQ:StateText(d, level)
	level = level or UnitLevel("player") or 1
	if not self:On() then return TR["|cff999999dungeon quests are off: nothing is gathered|r"] end
	if not self:Wanted(d.name) then return TR["|cff999999not ticked: the route leaves it alone|r"] end
	if level > d.to then return TR["|cff999999past its levels|r"] end
	local from = self:GatherFrom(d)
	if level >= from then return TR["|cff66ff66the route is gathering its quests|r"] end
	return ns.Lf("the route gathers its quests from level %d", from)
end

-- "3 to pick up, 1 in your log" and so on.
function DQ:CountsText(c, total)
	local parts = {}
	if c.open > 0 then parts[#parts + 1] = ns.Lf("%d to pick up", c.open) end
	if c.pre > 0 then parts[#parts + 1] = ns.Lf("%d behind an earlier quest", c.pre) end
	if c.log > 0 then parts[#parts + 1] = ns.Lf("%d in your log", c.log) end
	if c.later > 0 then parts[#parts + 1] = ns.Lf("%d for later", c.later) end
	if c.done > 0 then parts[#parts + 1] = ns.Lf("%d done", c.done) end
	if total == 0 then parts[#parts + 1] = TR["no quests known for it yet"] end
	return table.concat(parts, ", ")
end

-- Each dungeon for your side, with its quests (Details), the counts and what the route does with
-- it. all: every dungeon; otherwise those near your level, and any with quests in your log.
function DQ:Summary(all)
	local out, level = {}, UnitLevel("player") or 1
	for _, d in ipairs(self:List()) do
		local rows = self:Details(d.name)
		local c = { open = 0, pre = 0, log = 0, later = 0, done = 0 }
		for _, r in ipairs(rows) do
			if r.status == "log" then c.log = c.log + 1
			elseif r.status == "done" then c.done = c.done + 1
			elseif r.status == "later" then c.later = c.later + 1
			elseif r.target == r.qid or r.inside == r.qid or r.drop == r.qid then c.open = c.open + 1
			elseif r.target or r.inside or r.drop then c.pre = c.pre + 1 end
		end
		if all or (d.to >= level - 1 and d.from <= level + 6) or c.log > 0 then
			local gathering = self:On() and self:Wanted(d.name) and level >= self:GatherFrom(d) and level <= d.to
			out[#out + 1] = { d = d, name = d.name, rows = rows, counts = c, gathering = gathering,
				state = self:StateText(d, level), countsText = self:CountsText(c, #rows), ent = self:Entrance(d.name) }
		end
	end
	return out
end

-- What one of a dungeon's quests says, and where clicking it points the arrow:
-- { title, sub, m, x, y, navTitle, xp, canGet, going, skipped, routed }
function DQ:QuestLine(r, ent, plan)
	local AD, q = ns.Advisor, r.q or {}
	local line = { title = (q.l and ("[" .. q.l .. "] ") or "") .. (q.t or self:Title(r.qid)) }
	local e = ns.Quests.byID[r.qid]
	if r.status == "log" then
		if e and e.complete then
			line.sub = "|cff66ff66" .. TR["done: hand it in"] .. "|r"
			if e.pos then line.m, line.x, line.y = e.pos.m, e.pos.x, e.pos.y end
		else
			line.sub = "|cff66ccff" .. TR["in your log"] .. "|r: " .. (ent and TR["done inside, click for the entrance"] or TR["done inside"])
			if ent then line.m, line.x, line.y, line.navTitle = ent.m, ent.x, ent.y, ns.Lf("Entrance: %s", self:Display(r.dungeon) or "") end
		end
	elseif r.status == "done" then
		line.sub, line.done = TR["done"], true
	elseif r.status == "later" then
		line.sub = "|cffff9933" .. ns.Lf("opens at level %s", q.rl or q.l or "?") .. "|r"
	elseif r.target then
		self:PickupLine(line, r.target, r.target == r.qid, plan)
	elseif r.preInLog then
		line.sub = ns.Lf("first finish %s (in your log)", self:Title(r.preInLog))
		local pe = ns.Quests.byID[r.preInLog]
		if pe and pe.pos then line.m, line.x, line.y = pe.pos.m, pe.pos.x, pe.pos.y end
	elseif r.drop then
		self:DropLine(line, r.drop, r.dungeon, r.drop ~= r.qid and r.qid or nil, "dq:" .. r.qid)
	elseif r.inside then
		self:InsideLine(line, r.inside, r.dungeon, r.inside ~= r.qid and r.qid or nil, "dq:" .. r.qid)
	elseif r.unplaced then
		-- (Celebras the Redeemed, Vaelan: only there once you're inside, so no spot for them)
		local giver = ns.Quests.GiverName and ns.Quests:GiverName(r.qid)
		line.sub = "|cff999999" .. (giver and ns.Lf("from %s, no map spot known yet", giver)
			or TR["open, but who hands it out isn't known yet"]) .. "|r"
		self:GoLine(line, ent, ns.Lf("Entrance: %s", self:Display(r.dungeon) or ""), "dq:" .. r.qid)
	else
		line.sub = "|cff999999" .. TR["needs an earlier quest NeverQuest can't place yet"] .. "|r"
	end
	local xp = AD and AD:XP(r.qid)
	line.xp = (not line.done and xp and xp > 0) and xp or nil
	line.navTitle = line.navTitle or line.title
	-- An instance key it gives, or leads to.
	local k, gives
	if self:KeysOn() then k, gives = self:KeyFor(r.qid) end
	if not k and r.target and self:KeysOn() then k = self:KeyFor(r.target) end
	if k and not line.done then
		line.sub = line.sub .. "  ·  |cffd8a8ff" .. (gives and ns.Lf("gives the %s", self:KeyName(k)) or ns.Lf("leads to the %s", self:KeyName(k))) .. "|r"
		line.key = k
	end
	return line
end

-- The pickup part of a line: where to get the quest, and whether it's on the route.
function DQ:PickupLine(line, target, isSelf, plan)
	local AD = ns.Advisor
	local m, x, y, zone = Place(target)
	line.m, line.x, line.y = m, x, y
	local giver = ns.Quests:GiverName(target)
	local where = (giver and zone and ns.Lf("from %s, %s", giver, zone)) or (giver and ns.Lf("from %s", giver))
		or (zone and ns.Lf("in %s", zone)) or ""
	if isSelf then
		local what = ((line.what and (line.what .. " ") or "") .. where):gsub("%s+$", "")
		line.sub = what ~= "" and ns.Lf("pick up %s", what) or TR["pick it up"]
	else
		line.sub = ns.Lf("first: %s", self:Title(target)) .. (where ~= "" and (" " .. where) or "")
		line.navTitle = ns.Lf("Pick up: %s", self:Title(target))
	end
	line.canGet = true
	line.going = AD and AD:IsGoingBack(target) or false
	line.skipped = AD and AD:IsSkipped(target) or false
	line.routed = (plan and plan.byQuest and plan.byQuest[target]) and true or false
	if line.skipped then line.sub = line.sub .. "  ·  |cff999999" .. TR["skipped"] .. "|r"
	elseif line.going then line.sub = line.sub .. "  ·  |cff99ccff" .. TR["on your route"] .. "|r"
	elseif line.routed then line.sub = line.sub .. "  ·  |cff66ff66" .. TR["the route is getting it"] .. "|r" end
	return line
end

-- What a key's line says, for the Dungeons window's Instance keys: { title, sub, right, m, x, y, ... }
function DQ:KeyLine(r, plan)
	local k = r.key
	local line = { title = self:KeyName(k) .. "  |cff999999(" .. self:Display(k.dungeon) .. ")|r", right = ns.Lf("from level %d", k.from) }
	if r.have then
		line.sub, line.done = "|cff66ff66" .. TR["you have it"] .. "|r", true
		return line
	end
	local kq = r.quest
	local q = ns.QuestDB and ns.QuestDB:Get(kq)
	if r.status == "log" then
		local e = ns.Quests.byID[kq]
		line.sub = "|cff66ccff" .. TR["in your log"] .. "|r: " .. ((e and e.complete) and ns.Lf("%s, ready to hand in", self:Title(kq)) or self:Title(kq))
		if e and e.pos then line.m, line.x, line.y = e.pos.m, e.pos.x, e.pos.y end
	elseif r.status == "later" then
		line.sub = "|cffff9933" .. ns.Lf("%s opens at level %s", self:Title(kq), (q and (q.rl or q.l)) or "?") .. "|r"
	elseif r.target then
		line.what = self:Title(kq)
		self:PickupLine(line, r.target, r.target == kq, plan)
	elseif r.preInLog then
		line.sub = ns.Lf("first finish %s (in your log), then %s", self:Title(r.preInLog), self:Title(kq))
		local pe = ns.Quests.byID[r.preInLog]
		if pe and pe.pos then line.m, line.x, line.y = pe.pos.m, pe.pos.x, pe.pos.y end
	elseif r.drop then
		self:DropLine(line, r.drop, k.dungeon, r.drop ~= kq and kq or nil, "key:" .. k.item)
	elseif r.inside then
		self:InsideLine(line, r.inside, k.dungeon, r.inside ~= kq and kq or nil, "key:" .. k.item)
	else
		local giver = r.unplaced and ns.Quests.GiverName and ns.Quests:GiverName(kq)
		line.sub = "|cff999999" .. ((giver and ns.Lf("%s: from %s, no map spot known yet", self:Title(kq), giver))
			or (r.unplaced and ns.Lf("%s: open, but who hands it out isn't known yet", self:Title(kq)))
			or ns.Lf("%s: needs an earlier quest NeverQuest can't place yet", self:Title(kq))) .. "|r"
		-- Still somewhere to go: the key's dungeon, where its chain ends.
		self:GoLine(line, self:Entrance(k.dungeon), ns.Lf("Entrance: %s", self:Display(k.dungeon) or ""), "key:" .. k.item)
	end
	line.navTitle = line.navTitle or ns.Lf("Key: %s", self:KeyName(k))
	return line
end

-- A quest that starts from an item you loot: who drops it and where, and somewhere to go (the
-- dropper out in the world, or the dungeon's entrance when it drops inside). then: the quest it
-- leads to, when that's a different one. tag: which line this is, for its tick (GoTo).
function DQ:DropLine(line, drop, dungeon, thenQid, tag)
	local it = StartItem(drop) or {}
	if it.inside then dungeon = self:ByName(it.inside) or it.inside end
	local spot = (not it.inside) and it.spots and it.spots[1]
	local where = self:Display(dungeon) or ""
	local sub
	if spot then
		sub = ns.Lf("%s: from an item %s drops in %s", self:Title(drop), it.npc or "?", ns.Nav.MapName(spot.m) or "?")
	elseif it.npc then
		sub = ns.Lf("%s: from an item %s drops inside %s", self:Title(drop), it.npc, where)
	else
		sub = ns.Lf("%s: from an item found inside %s", self:Title(drop), where)
	end
	if thenQid then sub = sub .. "  ·  " .. ns.Lf("then %s", self:Title(thenQid)) end
	line.sub = sub
	if spot then
		self:GoLine(line, spot, it.npc or self:Title(drop), tag)
	else
		self:GoLine(line, self:Entrance(dungeon), ns.Lf("Entrance: %s", where), tag)
	end
	return line
end

-- A quest picked up from a giver inside a dungeon: who and where, and its entrance to go to.
-- dungeon: the one to fall back on when Away can't say (you're inside it now).
function DQ:InsideLine(line, qid, dungeon, thenQid, tag)
	local d, giver = Away(qid)
	d = d or dungeon
	local where = self:Display(d) or ""
	local sub = giver and ns.Lf("%s: from %s inside %s", self:Title(qid), giver, where)
		or ns.Lf("%s: picked up inside %s", self:Title(qid), where)
	if thenQid then sub = sub .. "  ·  " .. ns.Lf("then %s", self:Title(thenQid)) end
	line.sub = sub
	return self:GoLine(line, self:Entrance(d), ns.Lf("Entrance: %s", where), tag)
end

-- Somewhere to go for a line with nothing to pick up from a giver: clicking points the arrow
-- there, and its tick puts a waypoint there (GoTo). to: { m, x, y }, or nil for nowhere known.
function DQ:GoLine(line, to, title, tag)
	if not (to and to.m and to.x and to.y) then return line end
	line.m, line.x, line.y, line.navTitle = to.m, to.x, to.y, title
	line.go = { m = to.m, x = to.x, y = to.y, title = title, tag = tag }
	line.canGet = true
	line.going = self:Going(tag)
	return line
end

-- Is there a waypoint of yours for this line (GoTo)?
function DQ:Going(tag)
	for _, wp in ipairs(ns.char and ns.char.waypoints or {}) do
		if wp.dq == tag then return true end
	end
	return false
end

-- A line's tick, when there's nothing to pick up: a waypoint of your own, first in line, that the
-- arrow and the route head for. It goes when you get there, like any waypoint, or when unticked.
function DQ:GoTo(go, on)
	local list = ns.char and ns.char.waypoints
	if not (go and list) then return end
	for i = #list, 1, -1 do
		if list[i].dq == go.tag then table.remove(list, i) end
	end
	if on then
		table.insert(list, 1, { m = go.m, x = go.x, y = go.y, title = go.title, src = "user", arrive = true, dq = go.tag })
		ns.Print(ns.Lf("waypoint added: %s %.1f, %.1f%s", ns.Nav.MapName(go.m) or "?", go.x * 100, go.y * 100,
			go.title and (" (" .. go.title .. ")") or ""))
	end
	ns.Nav:Update()
end

-- A dungeon's key, in a few words, or nil.
function DQ:KeyText(name)
	for _, k in ipairs(self:KeyList()) do
		if k.dungeon == name and self:KeysOn() then
			if self:HasKey(k) then return ns.Lf("Key: %s", self:KeyName(k)) .. ", |cff66ff66" .. TR["you have it"] .. "|r" end
			local kq = self:KeyQuest(k)
			return ns.Lf("Key: %s", "|cffd8a8ff" .. self:KeyName(k) .. "|r") .. ", " .. ns.Lf("from %s", kq and self:Title(kq) or TR["a quest"])
		end
	end
	return nil
end

-- Go and get every quest of a dungeon you can pick up now (or the step that opens it): each one
-- goes on the route like a quest you chose to go back for. Returns how many.
function DQ:GetAll(name)
	local n = 0
	if not ns.Advisor then return 0 end
	for _, r in ipairs(self:Details(name)) do
		if r.target and not ns.Advisor:IsGoingBack(r.target) then
			ns.Advisor:GoBack(r.target, true, true)
			n = n + 1
		end
	end
	ns.Print(n > 0 and ns.Pl(n, "%s: %d quest on your route now.", "%s: %d quests on your route now.", self:Display(name), n)
		or ns.Lf("%s: nothing you can pick up right now.", self:Display(name)))
	return n
end

-- Are you inside this dungeon right now?
-- The dungeon you're in, by its English name: from the instance number, which is the same in
-- every language (Data/Places.lua), else the name the game gives it.
function DQ:Here()
	if not (IsInInstance and IsInInstance()) or not GetInstanceInfo then return nil end
	local ok, here, _, _, _, _, _, _, instanceID = pcall(GetInstanceInfo)
	if not ok then return nil end
	local english = ns.Places and ns.Num(instanceID) and ns.Places.INSTANCE[ns.Num(instanceID)]
	return (english and self:ByName(english)) or self:ByName(here)
end

function DQ:Inside(name)
	local here = self:Here()
	return here ~= nil and here == name
end

function DQ:Title(qid)
	local q = ns.QuestDB and ns.QuestDB:Get(qid)
	return (q and q.t) or ns.SafeCall(C_QuestLog.GetTitleForQuestID, qid) or ns.Lf("Quest %s", qid)
end

---------------------------------------------------------------------------
-- Choosing dungeons
---------------------------------------------------------------------------
function DQ:OpenPicker()
	local U = ns.UI
	local f = self.picker
	if not f then
		f = CreateFrame("Frame", "NeverQuestDungeonPicker", UIParent, "BackdropTemplate")
		f:SetSize(560, 120)
		f:SetPoint("CENTER", 0, 40)
		f:SetFrameStrata("DIALOG")
		f:SetToplevel(true)
		ns.Theme:Window(f)
		f:SetMovable(true)
		f:EnableMouse(true)
		f:RegisterForDrag("LeftButton")
		f:SetScript("OnDragStart", f.StartMoving)
		f:SetScript("OnDragStop", f.StopMovingOrSizing)
		table.insert(UISpecialFrames, "NeverQuestDungeonPicker")
		f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		f.title:SetPoint("TOPLEFT", 18, -14)
		f.title:SetText(TR["Dungeons to get quests for"])
		ns.Theme:Title(f.title)
		f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		f.text:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
		f.text:SetWidth(520)
		f.text:SetJustifyH("LEFT")
		f.text:SetText(TR["Ticked dungeons get their quests and pre-quests picked up a couple of levels before you're ready for them."])
		ns.Theme:CloseButton(f, -6, -6)
		local p = CreateFrame("Frame", nil, f)
		p:SetPoint("TOPLEFT", 18, -64)
		p:SetPoint("BOTTOMRIGHT", -18, 44)
		local rows = DQ:BuildChecks(p, U, 0)
		f:SetHeight(64 + rows * 24 + 54)
		local all = U.Button(f, TR["Tick all"], 90, function() for _, d in ipairs(DQ:List()) do DQ:SetWanted(d.name, true) end DQ:RefreshChecks() end)
		all:SetPoint("BOTTOMLEFT", 16, 12)
		local none = U.Button(f, TR["Untick all"], 90, function() for _, d in ipairs(DQ:List()) do DQ:SetWanted(d.name, false) end DQ:RefreshChecks() end)
		none:SetPoint("LEFT", all, "RIGHT", 8, 0)
		local done = U.Button(f, TR["Done"], 90, function() f:Hide() end, "primary")
		done:SetPoint("BOTTOMRIGHT", -16, 12)
		self.picker = f
	end
	self:RefreshChecks()
	f:Show()
	return f
end

-- Two columns of ticks, one per dungeon for your side. Returns how many rows it took.
DQ.checks = {}
function DQ:BuildChecks(parent, U, top, rowHeight)
	rowHeight = rowHeight or 24
	local list = self:List()
	local rows = math.ceil(#list / 2)
	for i, d in ipairs(list) do
		local col, r = (i - 1) % 2, math.floor((i - 1) / 2)
		local cb = U.Check(parent, col * 262, top - r * rowHeight, ns.Lf("%s  |cff999999%d-%d|r", d.name, d.from, d.to),
			function() return DQ:Wanted(d.name) end,
			function(v) DQ:SetWanted(d.name, v) end)
		cb.dungeon = d.name
		self.checks[#self.checks + 1] = cb
	end
	return rows
end

function DQ:RefreshChecks()
	for _, cb in ipairs(self.checks) do
		if cb.SetChecked and cb.dungeon then cb:SetChecked(self:Wanted(cb.dungeon)) end
	end
end

---------------------------------------------------------------------------
-- /nq dungeons
---------------------------------------------------------------------------
function DQ:StatusLines()
	local lines = {}
	lines[#lines + 1] = self:On()
		and TR["dungeon quests: on. Ticked dungeons get their quests and pre-quests picked up a couple of levels early. /nq dungeons off turns it off, /nq dungeons pick chooses dungeons."]
		or TR["dungeon quests: off. /nq dungeons on gathers the quests (and pre-quests) for the dungeons you tick."]
	for _, row in ipairs(self:Plan().rows) do
		local parts = {}
		if row.open > 0 then parts[#parts + 1] = ns.Lf("%d to pick up", row.open) end
		if row.pre > 0 then parts[#parts + 1] = ns.Lf("%d behind a pre-quest", row.pre) end
		if row.inLog > 0 then parts[#parts + 1] = ns.Lf("%d in your log", row.inLog) end
		if row.done > 0 then parts[#parts + 1] = ns.Lf("%d done", row.done) end
		local mark = self:Wanted(row.name) and "|cff33ff33[x]|r" or "|cff888888[ ]|r"
		lines[#lines + 1] = "  " .. ns.Pl(row.total, "%s %s %d-%d: %d quest known%s", "%s %s %d-%d: %d quests known%s", mark, self:Display(row.name), row.from, row.to,
			row.total, #parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or "")
	end
	return lines
end

ns:AddSlash("dungeons", function(rest)
	rest = (rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local low = rest:lower()
	if low == "on" or low == "off" then
		DQ:SetOn(low == "on")
	elseif low == "pick" or low == "choose" then
		DQ:OpenPicker()
		return
	elseif low == "" or low == "page" or low == "show" then
		if ns.UI and ns.UI.ShowDungeons then ns.UI:ShowDungeons() end
		return
	elseif low == "list" then
		for _, line in ipairs(DQ:StatusLines()) do ns.Print(line) end
		return
	elseif low == "keys" or low == "keys on" or low == "keys off" then
		local on = (low == "keys") and not DQ:KeysOn() or low == "keys on"
		DQ:SetKeysOn(on)
		ns.Print(on and TR["instance keys: the route gets each one from its level, ahead of other quests."]
			or TR["instance keys: left to you. /nq dungeons keys brings them back."])
		return
	elseif rest ~= "" then
		local name = DQ:ByName(rest)
		if not name then ns.Print(ns.Lf("no dungeon called %s. /nq dungeons list lists them.", rest)) return end
		DQ:SetWanted(name, not DQ:Wanted(name))
		ns.Print(name .. (DQ:Wanted(name) and ": quests will be gathered." or ": left out."))
		return
	end
	for _, line in ipairs(DQ:StatusLines()) do ns.Print(line) end
end, "/nq dungeons [list | on | off | keys | pick | <dungeon>] - the Dungeons window (every dungeon and its quests, and the instance keys); list prints it in chat, keys switches key gathering, pick chooses dungeons")

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns:RegisterMessage("QUESTS_UPDATED", function()
	ns.Debounce("dungeons:log", 2, function() DQ:LearnFromLog() DQ.plan = nil end)
end)
ns:RegisterMessage("QUESTDB_UPDATED", function() DQ:Forget() ns.Debounce("dungeons:asks", 5, function() DQ:QueueAsks() end) end)
for _, event in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED" }) do
	ns:RegisterEvent(event, function() DQ.plan = nil end)
end
ns:RegisterEvent("PLAYER_LEVEL_UP", function()
	DQ.plan = nil
	ns.After(5, function() DQ:QueueAsks() end)
end)
ns:RegisterEvent("PLAYER_ENTERING_WORLD", function()
	if DQ.ticker then return end
	DQ.ticker = ns.Ticker(TICK, "dungeons", function() DQ:Tick() end)
	ns.After(12, function() DQ:QueueAsks() end)
end)
