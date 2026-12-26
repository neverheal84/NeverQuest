-- NeverQuest Quests: quest log scanning, positions, XP values, nearby quest givers and completion alerts,
-- built on the quest data the Forever client already provides.

local ADDON, ns = ...
local Q = {}
ns.Quests = Q

Q.log, Q.byID, Q.offers = {}, {}, {}
local completeState = {}
local scannedOnce = false
local requestedLoad = {}

local function Bool(v) return v and true or false end

-- Distance along the route: to the game's next waypoint (cave entrance, tunnel, zone exit...)
-- and from there to the objective, instead of a straight line through walls.
local function UpdatePath(e)
	-- (1.35.2) done wherever you are: nowhere to measure to until it's ready to hand in
	if e.anywhere then e.leg, e.dist = nil, nil return end
	local leg = ns.Route.QuestLeg(e.questID)
	e.leg = leg
	-- Quests known only by their routing waypoint move on as the game advances the route.
	if leg and e.pos and e.pos.waypoint then
		e.pos = { m = leg.m, x = leg.x, y = leg.y, waypoint = true }
	end
	if leg then
		local d1 = ns.Nav.Distance(leg.m, leg.x, leg.y)
		local d2 = 0
		if e.pos and not e.pos.waypoint then
			d2 = ns.Nav.DistanceBetween(leg.m, leg.x, leg.y, e.pos.m, e.pos.x, e.pos.y)
			if d2 == math.huge then d2 = 0 end
		end
		e.dist = d1 and (d1 + d2) or (e.pos and ns.Nav.Distance(e.pos.m, e.pos.x, e.pos.y))
	elseif e.pos then
		e.dist = ns.Nav.Distance(e.pos.m, e.pos.x, e.pos.y)
	else
		e.dist = nil
	end
	-- Finished, no marker, but the hand-in is known (not just a guess or a whole zone).
	local t = e.turnin
	if not e.dist and e.complete and t and t.m and (t.source == "learned" or t.source == "npc") then
		e.dist = ns.Nav.Distance(t.m, t.x, t.y)
	end
end

-- Known spawn spots (Spawns.lua) for quests still in progress: the arrow goes to whichever
-- is closer, the game's quest area or the nearest spot where the mob or objective has
-- actually been seen. The game's own position is kept in e.nativePos.
-- The game's spot for an unfinished quest that sits right on its quest giver or turn-in NPC
-- isn't where the objective is (some quests only have a marker for the NPC). Flag it so the
-- route doesn't send you to the NPC before the work is done.
local NPC_YARDS = 35
local function MarkNPCSpot(e)
	local n = e.nativePos
	if not n or e.complete or e.failed then return end
	local npcs = ns.db.npcs
	for _, spot in ipairs({ npcs.turninAt[e.questID] or false, npcs.giverAt[e.questID] or false }) do
		if spot and spot.m and ns.Nav.DistanceBetween(n.m, n.x, n.y, spot.m, spot.x, spot.y) <= NPC_YARDS then
			n.npc = true
			return
		end
	end
end
Q.MarkNPCSpot = MarkNPCSpot

-- (1.33.1) The game's marker can be plain wrong: WoW Forever marks Cleansing Felwood out in
-- Hyjal, 2,000 yards from the Irontree Cavern where the Warpwood elementals are. When the
-- marker is this far from every one of at least three places QuestieDB has the objective, it
-- is QuestieDB's places that are believed.
local MARK_OFF, MARK_SPOTS = 1000, 3
local function MarkerOff(e, native)
	if not native or native.waypoint or native.npc or not (ns.Spawns and ns.Spawns.LibGap) then return false end
	local gap, n = ns.Spawns:LibGap(e.questID, native.m, native.x, native.y)
	return gap ~= nil and n >= MARK_SPOTS and gap > MARK_OFF
end

-- (1.35.2) Quests whose work is done wherever you happen to be, with nothing out in the world
-- to walk to: the Camping 101 profession quests (use your profession, any place will do). The
-- game still puts a marker on them, on the NPC they're handed to, and the route used to walk
-- you there before there was anything to hand in. They're no stop at all until they're done;
-- then they're a turn-in like any other. Known by their titles in the shipped start data (so
-- new ones are picked up when that data is rebuilt) and by the title your own client gives.
local ANYWHERE_TITLE = "^Camping 101"
local anywhere
function Q.Anywhere(questID, title)
	if not anywhere then
		anywhere = {}
		for id, q in pairs(ns.Starts and ns.Starts.q or {}) do
			if type(q) == "table" and type(q.t) == "string" and q.t:find(ANYWHERE_TITLE) then anywhere[id] = true end
		end
	end
	if questID and anywhere[questID] then return true end
	if type(title) == "string" and title:find(ANYWHERE_TITLE) then
		if questID then anywhere[questID] = true end
		return true
	end
	return false
end

local function ApplySpawn(e)
	if e.nativePos == nil then e.nativePos = e.pos or false end
	local native = e.nativePos or nil
	e.markOff = nil
	e.anywhere = nil
	if not e.complete and not e.failed and Q.Anywhere(e.questID, e.title) then
		e.pos, e.spawn, e.dropMob, e.anywhere = nil, nil, nil, true
		return
	end
	if native and not e.complete and not e.failed and MarkerOff(e, native) then
		native, e.markOff = nil, true
	end
	e.pos, e.spawn, e.dropMob = native, nil, nil
	if e.complete or e.failed or not ns.Spawns then return end
	-- (1.28.35) Something the quest needs before the objective can be reached (the key through
	-- a wall of fire): that's where to go first, whatever the game marks.
	local need = ns.Library and ns.Library:FirstNeed(e.questID)
	if need then
		local best, bestD
		for _, p in ipairs(need.pts) do
			local d = ns.Nav.Distance(p.m, p.x, p.y)
			if d and (not bestD or d < bestD) then best, bestD = p, d end
		end
		best = best or need.pts[1]
		e.pos = { m = best.m, x = best.x, y = best.y, first = need, label = need.name }
		return
	end
	local sp = ns.Spawns:NearestFor(e.questID)
	if not sp then
		-- Nothing learned, and the game marks nothing (or only the quest NPC): QuestieDB's place
		-- for the mob, object or drop is a rough area to head for.
		if (not native or native.npc) and ns.Spawns.RoughFor then
			local r = ns.Spawns:RoughFor(e.questID)
			if r then e.pos = { m = r.m, x = r.x, y = r.y, rough = true, label = r.label, drop = r.drop, place = r.place } end
		end
		return
	end
	e.spawn = sp
	if not e.mob and sp.mob then e.dropMob = sp.mob end
	local nd = native and not native.waypoint and ns.Nav.Distance(native.m, native.x, native.y)
	if not native or native.waypoint or native.npc or not nd or (sp.dist and sp.dist < nd) then
		e.pos = { m = sp.m, x = sp.x, y = sp.y, spawn = true, label = sp.label }
	end
end

Q.ApplySpawnFor = ApplySpawn  -- (for the tests)

-- Positions of quest objectives/turn-ins drawn on a map.
local function CollectPositions(mapID, out)
	if not mapID then return end
	local list = C_QuestLog.GetQuestsOnMap(mapID)
	if not list then return end
	for _, info in ipairs(list) do
		local x, y = ns.Num(info.x), ns.Num(info.y)
		if info.questID and x and y and not out[info.questID] then
			out[info.questID] = { m = mapID, x = x, y = y }
		end
	end
end

-- Mob name from a kill objective like "Diseased Timber Wolf slain: 3/8".
local function MobName(o)
	local text = o.text
	if not text or o.type ~= "monster" then return nil end
	return ns.KillName(text) or text:match("^(.-): %d+/%d+")
end

local function ObjectiveSummary(questID, complete)
	local objectives = C_QuestLog.GetQuestObjectives(questID)
	local done, total, firstOpen, mob, openType = 0, 0, nil, nil, nil
	if objectives then
		for _, o in ipairs(objectives) do
			local need, have = ns.Num(o.numRequired), ns.Num(o.numFulfilled)
			if need and need > 0 then
				done, total = done + math.min(have or 0, need), total + need
			else
				total = total + 1
				if o.finished then done = done + 1 end
			end
			if not o.finished and not firstOpen and o.text and o.text ~= "" then firstOpen = o.text end
			if not o.finished and not mob then mob = MobName(o) end
			if not o.finished and not openType and type(o.type) == "string" then openType = o.type end
		end
	end
	local progress = total > 0 and done / total or (complete and 1 or 0)
	return progress, firstOpen, mob, objectives and #objectives or 0, openType
end

function Q:Scan()
	wipe(self.log)
	wipe(self.byID)

	local playerMap = C_Map.GetBestMapForUnit("player")
	local zoneMap = playerMap and ns.Nav.GetZoneMap(playerMap)
	local positions = {}
	local scannedMaps = {}
	if playerMap then scannedMaps[playerMap] = true end
	if zoneMap then scannedMaps[zoneMap] = true end
	CollectPositions(playerMap, positions)
	if zoneMap ~= playerMap then CollectPositions(zoneMap, positions) end

	-- What the game says of a quest by its number, whether or not its line in the log is showing.
	local function Fill(e)
		local qid = e.questID
		e.complete = Bool(C_QuestLog.IsComplete(qid) or C_QuestLog.ReadyForTurnIn(qid))
		e.failed = Bool(C_QuestLog.IsFailed(qid))
		e.trivial = Bool(C_QuestLog.IsQuestTrivial(qid))
		e.elite = Bool(C_QuestLog.IsEliteQuest and C_QuestLog.IsEliteQuest(qid))
		e.xp = ns.Num(GetQuestLogRewardXP(qid))
		local count
		e.progress, e.objective, e.mob, count, e.objType = ObjectiveSummary(qid, e.complete)
		e.noObjectives = count == 0   -- "find the place" quests: the text is the only guide
		local p = positions[qid]
		-- Not on the maps around you: ask the game which map the quest points to (for a
		-- finished quest, where it's handed in) and read its marker there.
		if not p and GetQuestUiMapID then
			local qm = ns.Num(ns.SafeCall(GetQuestUiMapID, qid, true))
			if qm and qm ~= 0 and not scannedMaps[qm] then
				scannedMaps[qm] = true
				CollectPositions(qm, positions)
			end
			p = positions[qid]
		end
		if not p then
			local m, x, y = C_QuestLog.GetNextWaypoint(qid)
			if m and ns.Num(x) and ns.Num(y) then p = { m = m, x = x, y = y, waypoint = true } end
		end
		e.pos, e.nativePos = p, p or false
	end

	local prev = self.lastByID or {}
	local seen = ns.char and ns.char.logSeen
	local header
	for i = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(i)
		if info then
			if info.isHeader then
				header = info.title
			elseif not info.isHidden and info.questID and info.questID > 0 then
				local qid = info.questID
				local e = {
					questID = qid,
					title = info.title or C_QuestLog.GetTitleForQuestID(qid) or ns.Lf("Quest %s", qid),
					level = info.difficultyLevel or info.level,
					zone = header,
					group = (info.suggestedGroup or 0) > 1 and info.suggestedGroup or nil,
				}
				Fill(e)
				e.logIndex = i
				local link, icon, charges, showWhenComplete = GetQuestLogSpecialItemInfo(i)
				if link and not ns.IsSecret(link) and (not e.complete or showWhenComplete) then
					e.item = { link = link, icon = icon, charges = ns.Num(charges), id = tonumber(link:match("item:(%d+)")), showWhenComplete = showWhenComplete and true or nil }
				end
				table.insert(self.log, e)
				self.byID[qid] = e
				if seen then
					local s = seen[qid]
					if not s or s.t ~= e.title or s.l ~= e.level or s.z ~= header then seen[qid] = { t = e.title, l = e.level, z = header } end
				end
			end
		end
	end

	-- (1.29.2) The classic quest log leaves out the quests under a header you've collapsed, so they'd
	-- drop off the guide, the arrow and the maps. A quest that was in the log before (this session,
	-- or last time you played: logSeen) and that the game says you're still on is kept, from what the
	-- game tells by its number. Anything you're no longer on is forgotten.
	local maybe = {}
	for qid in pairs(prev) do maybe[qid] = true end
	if seen then for qid in pairs(seen) do maybe[qid] = true end end
	for qid in pairs(maybe) do
		if not self.byID[qid] then
			if ns.SafeCall(C_QuestLog.IsOnQuest, qid) == true then
				local was, s = prev[qid], seen and seen[qid] or {}
				local e = {
					questID = qid,
					title = (was and was.title) or s.t or C_QuestLog.GetTitleForQuestID(qid) or ns.Lf("Quest %s", qid),
					level = (was and was.level) or s.l,
					zone = (was and was.zone) or s.z,
					group = was and was.group,
					item = was and was.item,
					underHeader = true,
				}
				Fill(e)
				if e.complete and e.item and not e.item.showWhenComplete then e.item = nil end
				table.insert(self.log, e)
				self.byID[qid] = e
			elseif seen then
				seen[qid] = nil
			end
		end
	end
	self.lastByID = {}
	for qid, e in pairs(self.byID) do self.lastByID[qid] = e end

	-- Known spawn spots need the whole log, so paths are worked out once it's built.
	if ns.Spawns then ns.Spawns:Invalidate() end
	for _, e in ipairs(self.log) do
		MarkNPCSpot(e)
		ApplySpawn(e)
		if ns.QuestSpots then ns.QuestSpots:Apply(e) end   -- hand-checked spots have the last word
		e.turnin = Q:ResolveTurnin(e)
		UpdatePath(e)
	end

	-- Alerts when a quest's objectives become complete.
	for qid in pairs(completeState) do
		if not self.byID[qid] then completeState[qid] = nil end
	end
	for qid, e in pairs(self.byID) do
		if scannedOnce and e.complete and not completeState[qid] then
			-- A quest with nothing to do ("go and talk to...") is finished the moment you take
			-- it. That is not news, and telling you, your party and the recorder that it is
			-- "ready to turn in" as you accept it is noise. A quest you could already finish
			-- when you took it (you were carrying the items) still says so: that one is.
			local justTaken = completeState[qid] == nil
			if not (justTaken and e.noObjectives) then
				ns:SendMessage("QUEST_READY", e)
			end
		end
		completeState[qid] = e.complete
	end
	scannedOnce = true
	ns:SendMessage("QUESTS_UPDATED")
end

function Q:RequestScan()
	ns.Debounce("questscan", 0.25, function() Q:Scan() end)
end

---------------------------------------------------------------------------
-- Available quests near you (the same data that puts "!" on the world map)
---------------------------------------------------------------------------
-- How hard a quest is for you, as the game rates it: 0 gray (trivial), 1 green, 2 yellow,
-- 3 orange, 4 red (too high). Falls back to comparing levels.
Q.DIFFICULTY_NAMES = { [0] = "gray, low XP", [1] = "green", [2] = "yellow", [3] = "orange, tough", [4] = "red, too high" }

function Q:Difficulty(questID, level, trivial)
	if trivial then return 0 end
	local d = ns.SafeCall(C_PlayerInfo and C_PlayerInfo.GetContentDifficultyQuestForPlayer, questID)
	if type(d) == "number" and d >= 0 and d <= 4 then return d end
	local mine = UnitLevel("player") or 1
	if not level or level <= 0 then return 2 end
	local diff = level - mine
	if diff >= 5 then return 4 end
	if diff >= 3 then return 3 end
	if diff >= -2 then return 2 end
	return 1
end

-- Quest givers on one map: the same data that puts "!" on the world map.
local function CollectOffers(m)
	local out, seen = {}, {}
	local function Add(info)
		if not info or not info.questID or seen[info.questID] then return end
		local qid = info.questID
		local x, y = ns.Num(info.x), ns.Num(info.y)
		if not x or not y or (x == 0 and y == 0) then return end
		if C_QuestLog.IsOnQuest(qid) or C_QuestLog.IsQuestFlaggedCompleted(qid) then return end
		seen[qid] = true
		local o = {
			questID = qid,
			title = info.questName or C_QuestLog.GetTitleForQuestID(qid) or ns.Lf("Quest %s", qid),
			m = m, x = x, y = y,
			trivial = Bool(info.isHidden or C_QuestLog.IsQuestTrivial(qid)),
			daily = Bool(info.isDaily),
			important = Bool(info.isImportant or info.isCampaign),
			campaign = Bool(info.isCampaign),
			legendary = Bool(info.isLegendary),
			chainStart = Bool(info.isQuestStart),
			questLine = info.questLineName,
		}
		local level = ns.Num(C_QuestLog.GetQuestDifficultyLevel(qid))
		if level and level > 0 then o.level = level end
		o.difficulty = Q:Difficulty(qid, o.level, o.trivial)
		if o.difficulty == 0 then o.trivial = true end
		local xp = ns.Num(GetQuestLogRewardXP(qid))
		if xp and xp > 0 then
			o.xp = xp
		elseif not requestedLoad[qid] then
			requestedLoad[qid] = true
			C_QuestLog.RequestLoadQuestByID(qid)
		end
		o.dist = ns.Nav.Distance(o.m, o.x, o.y)
		table.insert(out, o)
	end
	for _, info in ipairs(C_QuestLine.GetAvailableQuestLines(m) or {}) do Add(info) end
	for _, qid in ipairs(C_QuestLine.GetForceVisibleQuests(m) or {}) do
		Add(C_QuestLine.GetQuestLineInfo(qid, m))
	end
	if ns.QuestDB then ns.Call("questdb record", function() ns.QuestDB:Record(m, out) end) end
	return out
end

-- Which quest givers to show. Level-appropriate (green to orange) by default; gray and red
-- are settings. forGuide uses the guide's own "include gray quests" setting.
function Q:OfferShown(o, forGuide)
	local g = ns.db.givers
	if o.trivial or o.difficulty == 0 then
		if forGuide then
			if not ns.db.guide.showGray then return false end
		elseif not g.gray then
			return false
		end
	end
	-- Red quests (five or more levels above you): on the map only when you ask for them there; in
	-- the guide (1.32.2) when they're within the levels above you that you let it go.
	if o.difficulty == 4 then
		if forGuide then
			-- (Red means five or more above you: that much when the game doesn't say the level.)
			local lvl = ns.Num(o.level) or ((UnitLevel("player") or 1) + 5)
			if ns.Planner and ns.Planner.TooHigh and ns.Planner.TooHigh(lvl) then return false end
			if not (ns.Planner and ns.Planner.TooHigh) and not g.red then return false end
		elseif not g.red then
			return false
		end
	end
	if o.daily and not g.dailies then return false end
	return true
end

function Q:RequestOffers()
	local m = C_Map.GetBestMapForUnit("player")
	m = m and ns.Nav.GetZoneMap(m)
	if not m then return end
	self.offerMap = m
	C_QuestLine.RequestQuestLinesForMap(m)
	self:BuildOffers()
end

local foreignRequest = 0   -- when another map's quest givers were last asked for
function Q:NoteForeignRequest() foreignRequest = GetTime() end

function Q:BuildOffers()
	local m = self.offerMap
	if not m then
		wipe(self.offers)
		return
	end
	local list = CollectOffers(m)
	-- While the world map asks about another zone, the game may briefly have nothing for
	-- yours; keep what we had instead of emptying the guide.
	if #list == 0 and #self.offers > 0 and self.offers[1].m == m and GetTime() - foreignRequest < 60 then
		return
	end
	-- When the list for your own zone was last read (Fixes.lua: an empty spot only counts once
	-- the game has answered again while you stood there).
	self.offersRead = GetTime()
	-- Nothing new (the game repeats itself a lot, above all during the quest database scan):
	-- keep what we have and spare the guide, tracker and maps a rebuild.
	local parts = { m }
	for _, o in ipairs(list) do
		parts[#parts + 1] = o.questID
		parts[#parts + 1] = type(o.title) == "string" and not ns.IsSecret(o.title) and o.title or "?"
		parts[#parts + 1] = string.format("%.3f,%.3f", ns.Num(o.x) or 0, ns.Num(o.y) or 0)
	end
	local sig = table.concat(parts, "|")
	if sig == self.offerSig and #self.offers == #list then return end
	self.offerSig = sig
	wipe(self.offers)
	for _, o in ipairs(list) do table.insert(self.offers, o) end
	ns:SendMessage("OFFERS_UPDATED")
end

-- Quest givers on any map you look at on the world map. The game is asked once per map;
-- QUESTLINE_UPDATE says when its answer is in.
local mapOffers = {}

function Q:OffersForMap(m)
	if not m then return {} end
	if m == self.offerMap then return self.offers end
	local c = mapOffers[m]
	if not c then
		foreignRequest = GetTime()
		C_QuestLine.RequestQuestLinesForMap(m)
		c = { list = CollectOffers(m), t = GetTime() }
		mapOffers[m] = c
	elseif GetTime() - c.t > 30 then
		c.list, c.t = CollectOffers(m), GetTime()
	end
	return c.list
end

function Q:ForgetMapOffers()
	wipe(mapOffers)
end

-- Distances only change when you move, so this does nothing while you stand still: no pass
-- over the log, and no message for the guide, tracker, maps and nameplates to rebuild on.
-- It still looks again every so often, because a few things here go by the clock (a spawn
-- spot you visited comes back onto the tour after a few minutes).
local MOVE_YARDS = 4
local IDLE_REFRESH = 30
local lastPass = { t = -math.huge }

function Q:DistancesStale() lastPass.t = -math.huge end

function Q:UpdateDistances(force)
	local m, x, y = ns.Nav.GetPlayerPosition()
	local now = GetTime()
	if not force and now - lastPass.t < IDLE_REFRESH and m == lastPass.m then
		if not m then return false end
		if ns.Nav.DistanceBetween(lastPass.m, lastPass.x, lastPass.y, m, x, y) < MOVE_YARDS then return false end
	end
	lastPass.m, lastPass.x, lastPass.y, lastPass.t = m, x, y, now
	for _, e in ipairs(self.log) do
		ApplySpawn(e)
		UpdatePath(e)
	end
	for _, o in ipairs(self.offers) do
		o.dist = ns.Nav.Distance(o.m, o.x, o.y)
	end
	ns:SendMessage("DISTANCES_UPDATED")
	return true
end

-- A spot learned while you stand still changes where the nearest one is.
ns:RegisterMessage("SPAWNS_UPDATED", function() Q:DistancesStale() end)

---------------------------------------------------------------------------
-- NPC memory: names of quest givers and turn-in NPCs, learned from your own quest dialogs
-- and shared by all your characters.
---------------------------------------------------------------------------
local lastNPC

-- The NPC (or object) in the quest window. A party member sharing a quest isn't a quest giver.
local function NoteNPC()
	if UnitExists("npc") and UnitIsPlayer("npc") then return nil end
	local name = ns.SafeName("npc")
	if name then lastNPC = { name = name, t = GetTime() } end
	return name
end
local lastDetail, lastComplete   -- { questID, t }: the quest you last read from, or handed to, an NPC

function Q:LastNPC(window)
	if lastNPC and GetTime() - lastNPC.t <= (window or 30) then return lastNPC.name end
end

function Q:GiverName(questID)
	if not questID then return nil end
	local name = ns.db.npcs.giver[questID]
	if name then return name end
	return ns.Library and ns.Library:StartName(questID) or nil
end
function Q:TurnInName(questID) return questID and ns.db.npcs.turnin[questID] or nil end

-- What kind of quest it is when it isn't an ordinary one: "Dungeon", "Raid", "Elite", "Group" or
-- "PvP". nil for an ordinary quest. From the game's quest tag, your quest log, the dungeon list
-- (QuestieDB files dungeon quests under the dungeon) and QuestieDB's raid flag.
Q.KIND_TAGS = { [81] = "Dungeon", [62] = "Raid", [88] = "Raid", [89] = "Raid", [1] = "Elite", [41] = "PvP", [85] = "Dungeon" }
function Q:Kind(questID)
	questID = ns.Num(questID)
	if not questID then return nil end
	if C_QuestLog and C_QuestLog.GetQuestTagInfo then
		local info = ns.SafeCall(C_QuestLog.GetQuestTagInfo, questID)
		local id = type(info) == "table" and ns.Num(info.tagID)
		if id and Q.KIND_TAGS[id] then return Q.KIND_TAGS[id] end
	end
	if ns.Dungeons and ns.Dungeons:QuestDungeon(questID) then return "Dungeon" end
	if ns.Library and ns.Library.IsRaid and ns.Library:IsRaid(questID) then return "Raid" end
	local e = self.byID[questID]
	if e and e.elite then return "Elite" end
	if e and e.group then return "Group" end
	return nil
end

-- An unfinished dungeon or raid quest with nothing to do out in the world: no marker, or one
-- that only marks the NPC you hand it to. The work is inside the instance, so it's no stop on
-- the route and nothing for the arrow until it's done.
local INSIDE_YARDS = 80
local DOOR_YARDS = 250   -- a spot this close to a dungeon quest's own dungeon entrance is the way in, not work outside
-- A spot that is really the dungeon: on the dungeon's own map, or at its door. The game's
-- waypoint for a dungeon quest points at the entrance, and once the dungeon's levels were past
-- (or it was unticked) that made it a stop out in the world (1.28.10: from Camp Taurajo back to
-- Blackfathom Deeps at 27, and round again).
local function AtDungeon(questID, pos)
	if not (pos and pos.m) then return false end
	local info = C_Map and C_Map.GetMapInfo and ns.SafeCall(C_Map.GetMapInfo, pos.m)
	local dungeonType = Enum and Enum.UIMapType and Enum.UIMapType.Dungeon or 4
	if info and info.mapType == dungeonType then return true end
	local D = ns.Dungeons
	local name = D and D.QuestDungeon and D:QuestDungeon(questID)
	local door = name and D:Entrance(name)
	if door and door.m then
		local d = ns.Nav.DistanceBetween(pos.m, pos.x, pos.y, door.m, door.x, door.y)
		if d and d <= DOOR_YARDS then return true end
	end
	return false
end
Q.AtDungeon = AtDungeon

function Q:Inside(e)
	if not e or e.complete or e.failed or not e.questID then return false end
	local kind = self:Kind(e.questID)
	if kind ~= "Dungeon" and kind ~= "Raid" then return false end
	local pos = e.pos
	if not pos or pos.npc then return true end
	-- (in the dungeon itself it's routed like any other quest)
	local D = ns.Dungeons
	local name = D and D.QuestDungeon and D:QuestDungeon(e.questID)
	if not (name and D:Inside(name)) and AtDungeon(e.questID, pos) then return true end
	if pos.spawn or pos.rough then return false end  -- a spot out in the world: one you've learned, or QuestieDB's rough area
	for _, at in ipairs({ self:TurnInSpot(e.questID) or false, ns.db.npcs.giverAt[e.questID] or false }) do
		if at and at.m and at.x and at.source ~= "zone"
			and (ns.Nav.DistanceBetween(pos.m, pos.x, pos.y, at.m, at.x, at.y) or 1e9) <= INSIDE_YARDS then return true end
	end
	return false
end

ns:RegisterEvent("QUEST_DETAIL", function()
	local name, questID = NoteNPC(), GetQuestID()
	if name and questID and questID > 0 then
		ns.db.npcs.giver[questID] = name
		lastDetail = { questID = questID, t = GetTime() }
	end
end)
local function NoteTurnIn()
	local name, questID = NoteNPC(), GetQuestID()
	if name and questID and questID > 0 then
		ns.db.npcs.turnin[questID] = name
		lastComplete = { questID = questID, t = GetTime() }
	end
end
ns:RegisterEvent("QUEST_PROGRESS", NoteTurnIn)
ns:RegisterEvent("QUEST_COMPLETE", NoteTurnIn)

-- Where quests are picked up and handed in (where you stood, next to the NPC). The route
-- planner uses these to guess where a quest you're still working on will be turned in:
-- the turn-in spot if any of your characters has handed it in, else where you got it.
local function Spot()
	if IsInInstance and IsInInstance() then return nil end
	local m, x, y = ns.Nav.GetPlayerPosition()
	if not m then return nil end
	return { m = m, x = math.floor(x * 10000 + 0.5) / 10000, y = math.floor(y * 10000 + 0.5) / 10000 }
end

-- Spots are only kept when you were actually at that quest's NPC: not for quests shared by a
-- party member, started from an item, or handed in remotely (a pop-up turn-in, a shared
-- completion), where where you stood says nothing about where the NPC is.
local SPOT_WINDOW = 90

-- Did you just take this quest from an NPC yourself, rather than have it shared to you or
-- start it from an item?
function Q:TakenFromNPC(questID)
	return questID ~= nil and lastDetail ~= nil and lastDetail.questID == questID
		and GetTime() - lastDetail.t <= SPOT_WINDOW
end
ns:RegisterEvent("QUEST_ACCEPTED", function(_, questID)
	if questID and lastDetail and lastDetail.questID == questID and GetTime() - lastDetail.t <= SPOT_WINDOW then
		ns.db.npcs.giverAt[questID] = Spot()
	end
	Q:NPCsChanged()
end)
ns:RegisterEvent("QUEST_TURNED_IN", function(_, questID)
	if questID and lastComplete and lastComplete.questID == questID and GetTime() - lastComplete.t <= SPOT_WINDOW then
		ns.db.npcs.turninAt[questID] = Spot()
	end
	Q:NPCsChanged()
	if questID then Q:ForgetText(questID) end
end)

-- Which zone a quest belongs to: its quest log header when that's a zone, else where its
-- objective is. Quest givers use the map they're on.
local headerZone = {}
function Q:ZoneOf(e)
	if not e then return nil end
	-- A finished quest belongs to the zone you hand it in, when that's known.
	if e.complete and e.knownSpot and e.pos and e.pos.zone then return e.pos.zone end
	local t = e.complete and e.turnin
	if t and t.source ~= "giver" then
		if t.zone then return t.zone end
		if t.m then return ns.Nav.MapName(ns.Nav.GetZoneMap(t.m)) end
	end
	if e.zone then
		local known = headerZone[e.zone]
		if known == nil then
			known = (ns.Profiles and ns.Profiles.ZONES[e.zone] ~= nil) or ns.Nav.FindZone(e.zone) ~= nil
			headerZone[e.zone] = known
		end
		if known then return e.zone end
	end
	local p = e.nativePos or e.pos
	if p and p ~= false and not p.waypoint and p.m then return ns.Nav.MapName(ns.Nav.GetZoneMap(p.m)) end
	if e.m then return ns.Nav.MapName(ns.Nav.GetZoneMap(e.m)) end
end

-- Useful quests in a zone: ones to do (not gray), to hand in, or to pick up. With all, gray
-- ones count too (Zone by zone's completionist way). Quests you skipped (Advisor.lua) don't.
function Q:ZoneWork(name, all)
	if not name then return 0 end
	local same = ns.Profiles and ns.Profiles.SameZone or function(a, b) return a == b end
	local AD = ns.Advisor
	local n = 0
	for _, e in ipairs(self.log) do
		if not e.failed and (e.complete or all or not e.trivial) and same(self:ZoneOf(e), name)
			and not (AD and AD:IsSkipped(e.questID)) then n = n + 1 end
	end
	for _, o in ipairs(self.offers) do
		if (all or not o.trivial) and o.difficulty ~= 4 and same(self:ZoneOf(o), name)
			and not (AD and AD:IsSkipped(o.questID)) then n = n + 1 end
	end
	-- The game reports quests on offer only for the map you are on. For any other zone, count
	-- what NeverQuest knows is open to you there.
	local id = ns.Profiles and ns.Profiles.ZoneID(name)
	if id and id ~= self.offerMap and ns.QuestDB then
		for _, k in ipairs(ns.QuestDB:OpenIn(id, all)) do
			if not (AD and AD:IsSkipped(k.qid)) then n = n + 1 end
		end
	end
	return n
end

-- Best guess at where a quest is handed in, or nil.
---------------------------------------------------------------------------
-- Where a quest is handed in
--
-- In order: where any of your characters handed it in; the game's own marker; the NPC the
-- quest text names, if you've met them; the zone the text names; and only when nothing says
-- otherwise, where you picked it up. "Bring this to Zargh" when Zargh isn't the quest giver
-- never falls back to the quest giver.
---------------------------------------------------------------------------
local CITIES = { "Stormwind City", "Stormwind", "Ironforge", "Darnassus", "Orgrimmar", "Thunder Bluff", "Undercity" }
local zoneNames
local function ZoneNames()
	if zoneNames then return zoneNames end
	zoneNames = {}
	for name in pairs((ns.Profiles and ns.Profiles.ZONES) or {}) do table.insert(zoneNames, name) end
	for _, c in ipairs(CITIES) do table.insert(zoneNames, c) end
	table.sort(zoneNames, function(a, b) return #a > #b end)
	return zoneNames
end

-- The last zone a text names ("...to Gryan Stoutmantle in Westfall.").
function Q.ZoneInText(text)
	if type(text) ~= "string" or ns.IsSecret(text) then return nil end
	local lower = text:lower()
	local best, bestAt
	for _, name in ipairs(ZoneNames()) do
		local l, from = name:lower(), 1
		while true do
			local i = lower:find(l, from, true)
			if not i then break end
			local before, after = lower:sub(i - 1, i - 1), lower:sub(i + #l, i + #l)
			if not before:match("%a") and not after:match("%a") and (not bestAt or i > bestAt) then best, bestAt = name, i end
			from = i + 1
		end
	end
	if best == "Stormwind" then best = "Stormwind City" end
	return best
end

local NPC_PATTERNS = {
	"[Rr]eturn to (.-) at ", "[Rr]eturn to (.-) in ", "[Rr]eturn to (.-)[%.!,]",
	"[Rr]eport to (.-) at ", "[Rr]eport to (.-) in ", "[Rr]eport to (.-)[%.!,]",
	"[Ss]peak with (.-) at ", "[Ss]peak with (.-) in ", "[Ss]peak with (.-)[%.!,]",
	"[Ss]peak to (.-) at ", "[Ss]peak to (.-) in ", "[Tt]alk to (.-) at ", "[Tt]alk to (.-) in ", "[Tt]alk to (.-)[%.!,]",
	" to (%u[^%.,!]-) at ", " to (%u[^%.,!]-) in ", " to (%u[^%.,!]-)[%.!]",
}

-- The NPC a text sends you to, if it names one.
function Q.NPCInText(text)
	if type(text) ~= "string" or ns.IsSecret(text) then return nil end
	for _, pat in ipairs(NPC_PATTERNS) do
		local name = text:match(pat)
		if name then
			name = name:gsub("^%s+", ""):gsub("%s+$", "")
			local words = select(2, name:gsub("%S+", ""))
			if name:match("^%u") and not name:find("%d") and words <= 5 and #name <= 40
				and Q.ZoneInText(name) ~= name and not name:match("^The %u%l+$") then
				return name
			end
		end
	end
end

-- Quest texts don't change: read them once.
local textInfo = {}
local function TextInfo(e)
	local qid = e.questID
	local info = textInfo[qid]
	-- (1.29.2) A quest under a collapsed header has no line to read: with none, the game would read
	-- whichever quest is selected in the log, and that's another quest's text.
	if not e.logIndex then return info or {} end
	if not info then
		info = {}
		local ok, _, objectives = pcall(GetQuestLogQuestText, e.logIndex)
		if ok and type(objectives) == "string" and not ns.IsSecret(objectives) and objectives ~= "" then
			info.objNpc, info.objZone = Q.NPCInText(objectives), Q.ZoneInText(objectives)
			textInfo[qid] = info   -- kept only once the text has loaded; right after accepting it may not have
		end
	end
	if e.complete and info.doneRead == nil and GetQuestLogCompletionText then
		local ok, done = pcall(GetQuestLogCompletionText, e.logIndex)
		info.doneRead = true
		if ok and type(done) == "string" and not ns.IsSecret(done) then
			info.doneNpc, info.doneZone = Q.NPCInText(done), Q.ZoneInText(done)
		end
	end
	return info
end
Q.TextInfo = TextInfo
function Q:ForgetText(questID) textInfo[questID] = nil end

---------------------------------------------------------------------------
-- The people your quests send you to
--
-- name (lower case) -> list of { kind, questID, title }, most pressing first:
--   "turnin"  a quest you have finished is handed to them
--   "giver"   they have a quest the game is offering you now
--   "later"   a quest you are still working on goes back to them when it is done
-- Names come from the quest's own text ("...return to Novice Elreth") and from whoever any of
-- your characters has taken a quest from or handed one to. Nameplates and tooltips draw on it.
---------------------------------------------------------------------------
local roles
local RANK = { turnin = 1, giver = 2, later = 3 }

function Q:NpcRoles()
	if roles then return roles end
	roles = {}
	local npcs = ns.db.npcs
	local function Add(name, kind, questID, title)
		if type(name) ~= "string" or name == "" or ns.IsSecret(name) then return end
		local key = name:lower()
		local list = roles[key]
		if not list then list = {} roles[key] = list end
		for _, r in ipairs(list) do
			if r.questID == questID then
				if RANK[kind] < RANK[r.kind] then r.kind = kind end
				return
			end
		end
		table.insert(list, { kind = kind, questID = questID, title = title })
	end
	for _, e in ipairs(self.log) do
		local qid = e.questID
		local info = TextInfo(e)
		local kind = (e.complete or e.noObjectives) and "turnin" or "later"
		-- Once a quest is done its closing text is the better witness to who wants it.
		Add(npcs.turnin[qid], kind, qid, e.title)
		Add(info.doneNpc, kind, qid, e.title)
		if not info.doneNpc then Add(info.objNpc, kind, qid, e.title) end
		-- And whoever QuestieDB says ends it, when nothing above names anyone.
		if not (npcs.turnin[qid] or info.doneNpc or info.objNpc) then
			Add(ns.Library and ns.Library:FinishName(qid), kind, qid, e.title)
		end
	end
	for _, o in ipairs(self.offers) do
		if o.questID and not self.byID[o.questID] then
			Add(npcs.giver[o.questID] or (ns.Library and ns.Library:StartName(o.questID)), "giver", o.questID, o.title)
		end
	end
	for _, list in pairs(roles) do
		table.sort(list, function(a, b) return RANK[a.kind] < RANK[b.kind] end)
	end
	return roles
end

function Q:NpcRole(name)
	if type(name) ~= "string" or ns.IsSecret(name) then return nil end
	return self:NpcRoles()[name:lower()]
end

function Q:ForgetNpcRoles() roles = nil end
ns:RegisterMessage("QUESTS_UPDATED", function() roles = nil end)
ns:RegisterMessage("OFFERS_UPDATED", function() roles = nil end)

-- NPCs you've met, from quests you picked up or handed in: name -> where they stand.
local npcIndex, npcDirty = nil, true
local function NPCSpot(name)
	if npcDirty or not npcIndex then
		npcIndex = {}
		local npcs = ns.db.npcs
		for qid, n in pairs(npcs.giver) do
			local at = npcs.giverAt[qid]
			if at and type(n) == "string" then npcIndex[n:lower()] = at end
		end
		for qid, n in pairs(npcs.turnin) do
			local at = npcs.turninAt[qid]
			if at and type(n) == "string" then npcIndex[n:lower()] = at end
		end
		npcDirty = false
	end
	local at = npcIndex[name:lower()]
	if at then return at end
	if ns.Spawns and ns.Spawns.NpcSpot then
		local m, x, y = ns.Spawns:NpcSpot(name)
		if m then return { m = m, x = x, y = y } end
	end
end
function Q:NPCsChanged() npcDirty = true end

function Q:ResolveTurnin(e)
	local qid = e.questID
	local npcs = ns.db.npcs
	if e.complete and e.pos and not e.pos.waypoint then
		return { m = e.pos.m, x = e.pos.x, y = e.pos.y, source = e.knownSpot and "known" or "game", npc = npcs.turnin[qid] }
	end
	local info = TextInfo(e)
	local npc = (e.complete and info.doneNpc) or info.objNpc
	local zone = (e.complete and info.doneZone) or info.objZone
	local function InZone(spot)
		if not zone then return true end
		local z = ns.Nav.MapName(ns.Nav.GetZoneMap(spot.m))
		return not z or (ns.Profiles and ns.Profiles.SameZone(zone, z)) or z == zone
	end
	-- Where you handed it in before, unless the quest text says it's somewhere else (a spot
	-- saved by an older version from a remote turn-in).
	local at = npcs.turninAt[qid]
	if at and InZone(at) then return { m = at.m, x = at.x, y = at.y, source = "learned", npc = npcs.turnin[qid] } end
	if npc then
		local spot = NPCSpot(npc)
		if spot and InZone(spot) then return { m = spot.m, x = spot.x, y = spot.y, source = "npc", npc = npc } end
	end
	local giver, giverName = npcs.giverAt[qid], npcs.giver[qid]
	local sameNPC = npc and giverName and npc:lower() == giverName:lower()
	if giver then
		local giverZone = ns.Nav.MapName(ns.Nav.GetZoneMap(giver.m))
		local sameZone = not zone or (ns.Profiles and ns.Profiles.SameZone(zone, giverZone))
		if sameNPC then return { m = giver.m, x = giver.x, y = giver.y, source = "npc", npc = npc } end
		if not npc and sameZone and not e.noObjectives then
			return { m = giver.m, x = giver.x, y = giver.y, source = "giver", npc = giverName }
		end
	end
	-- Nothing learned and nothing in the text to go on: QuestieDB may know who ends it. Better
	-- than the middle of a zone, and never used over anything above.
	local fin = ns.Library and ns.Library:Finish(qid)
	if fin and InZone(fin) then
		return { m = fin.m, x = fin.x, y = fin.y, source = "library", npc = npc or fin.name }
	end
	-- (1.33.4) Handed in inside a dungeon: its entrance, not the middle of the zone the quest text
	-- names. Into the Depths ("...in the Sunken Temple in Swamp of Sorrows") pointed at the middle
	-- of the swamp, which is Stonard.
	if ns.Library and ns.Library.FinishInside then
		local dn, who = ns.Library:FinishInside(qid)
		if not dn and not fin and ns.Dungeons and ns.Dungeons.QuestDungeon then dn = ns.Dungeons:QuestDungeon(qid) end
		local door = dn and ns.Library:DungeonEntrance(dn)
		if door then return { m = door.m, x = door.x, y = door.y, source = "dungeon", inside = dn, npc = npc or who } end
	end
	if zone then
		local m = ns.Profiles and ns.Profiles.ZoneID(zone)
		if m then return { m = m, x = 0.5, y = 0.5, source = "zone", zone = zone, npc = npc } end
	end
	if npc then return { source = "unknown", npc = npc } end
end

-- Where a quest will be handed in: a spot (or nil) and whether it's only a guess.
function Q:TurnInSpot(questID)
	local e = self.byID[questID]
	if e then
		-- In your log: ResolveTurnin already weighed everything, including "nowhere known".
		local t = e.turnin
		if t and t.m then return t, t.source == "giver" or t.source == "zone" end
		return nil
	end
	local at = ns.db.npcs.turninAt[questID]
	if at then return at, false end
	at = ns.db.npcs.giverAt[questID]
	if at then return at, true end
end
ns:RegisterEvent("GOSSIP_SHOW", NoteNPC)
ns:RegisterEvent("QUEST_GREETING", NoteNPC)

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "QUEST_WATCH_UPDATE", "PLAYER_LEVEL_UP",
	"WAYPOINT_UPDATE", "QUEST_POI_UPDATE", "SUPER_TRACKING_PATH_UPDATED", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }) do
	ns:RegisterEvent(event, function() Q:RequestScan() end)
end

ns:RegisterEvent("UNIT_QUEST_LOG_CHANGED", function(_, unit)
	if unit == "player" then Q:RequestScan() end
end)

-- (1.28.35) Looting what a quest needs first (Library.FIRST, the key through the fire) moves its
-- stop on to the objective; it isn't a quest item, so the quest log doesn't change.
-- (1.29.2) The same for the items QuestieDB says a quest needs (Library:Needs): their places come
-- off the maps once you have enough, and back when you've used them.
local firstHave, needSig = {}, nil
ns:RegisterEvent("BAG_UPDATE_DELAYED", function()
	local L = ns.Library
	if not (L and L.FIRST and L.ItemCount) then return end
	local rescan, respawn = false, false
	for qid, f in pairs(L.FIRST) do
		if Q.byID[qid] then
			local have = L.FirstHave(f)
			if firstHave[qid] ~= have then
				firstHave[qid] = have
				rescan = true
			end
		end
	end
	if L.Needs and L:Present() then
		local sig = {}
		for _, e in ipairs(Q.log) do
			for _, need in ipairs(L:Needs(e.questID) or {}) do
				sig[#sig + 1] = e.questID .. ":" .. need.item .. (L.StillShort(need.item, need.count) and "-" or "+")
			end
		end
		sig = table.concat(sig, ",")
		if sig ~= needSig and (needSig ~= nil or sig ~= "") then rescan, respawn = true, true end
		needSig = sig
	end
	if respawn and ns.Spawns then ns.Spawns:Refresh() end
	if rescan then Q:RequestScan() end
end)

ns:RegisterEvent("PLAYER_ENTERING_WORLD", function()
	ns.After(1, function()
		Q:Scan()
		Q:RequestOffers()
	end)
end)

ns:RegisterEvent("ZONE_CHANGED_NEW_AREA", function()
	Q:RequestScan()
	ns.Debounce("offers", 0.5, function() Q:RequestOffers() end)
end)

ns:RegisterEvent("QUESTLINE_UPDATE", function(_, requestRequired)
	Q.answeredAt = GetTime()
	-- Fresh answers for the maps you've looked at, too.
	for m, c in pairs(mapOffers) do c.t = 0 end
	-- The world map only needs redrawing while it's open.
	if WorldMapFrame and WorldMapFrame:IsShown() then
		ns.Debounce("mapoffers", 0.5, function() ns:SendMessage("MAP_OFFERS_UPDATED") end)
	end
	if requestRequired then
		ns.Debounce("offers", 0.5, function() Q:RequestOffers() end)
	else
		ns.Debounce("offerbuild", 0.3, function() Q:BuildOffers() end)
	end
end)

ns:RegisterEvent("QUEST_DATA_LOAD_RESULT", function(_, questID)
	if requestedLoad[questID] then
		ns.Debounce("offerbuild", 0.5, function() Q:BuildOffers() end)
	end
end)

-- After a turn-in or pickup, the list of available quests changes.
ns:RegisterEvent("QUEST_TURNED_IN", function()
	Q:ForgetMapOffers()
	ns.Debounce("offers", 1, function() Q:RequestOffers() end)
end)
ns:RegisterEvent("QUEST_ACCEPTED", function()
	Q:ForgetMapOffers()
	ns.Debounce("offerbuild", 0.5, function() Q:BuildOffers() end)
end)
-- Level changes move quests between gray, green, yellow, orange and red.
ns:RegisterEvent("PLAYER_LEVEL_UP", function()
	Q:ForgetMapOffers()
	ns.Debounce("offerbuild", 1, function() Q:BuildOffers() end)
end)

ns:RegisterMessage("QUEST_READY", function(_, e)
	if ns.db.alerts.complete then
		ns.Alert(ns.Lf("Ready to turn in: %s", e.title), 0.4, 1, 0.4)
		ns.PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE)
	end
	if ns.db.alerts.trackTurnin and e.pos and not ns.db.guide.autoTrack then
		ns.Nav:SetGuideTarget({ key = "turnin:" .. e.questID, m = e.pos.m, x = e.pos.x, y = e.pos.y, title = "Turn in: " .. e.title, questID = e.questID })
	end
end)

-- Looked at every 2 seconds, and redone only if you have moved (see UpdateDistances);
-- available quests are re-requested every 30.
local tick = 0
ns.Ticker(2, "Quest distances", function()
	if not ns.ready then return end
	tick = tick + 1
	Q:UpdateDistances()
	if tick % 15 == 0 then Q:RequestOffers() end
end)
