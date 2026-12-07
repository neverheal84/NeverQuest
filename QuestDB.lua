-- NeverQuest quest database: every quest the game has shown you, account-wide, over the quest
-- start data NeverQuest ships.
--
-- Built only from the game client itself, nothing copied from other addons or sites:
--   * a slow background scan asks the game which quests each zone offers (one zone every
--     couple of seconds, paused in combat), once at login and again after you level;
--   * quest givers you see on the world map or nearby are added as you play;
--   * quests you accept add their level, giver spot and NPC name;
--   * party members running NeverQuest pass on the starts they know;
--   * Data/Starts.lua, gathered the same way by other players and built into the addon.
-- Every character adds to it, so an alt sees where quests are that it hasn't been offered yet.
-- What your own client learns always beats what NeverQuest ships, field by field.
-- /nq db <name> searches it, /nq db lists the quests in your zone, /nq db export hands your
-- own data to a friend or back to us, and the world map shows known quests that aren't on
-- offer to you right now (faded, with the level they open at).

local ADDON, ns = ...
local TR = ns.L
local D = { queue = {}, scanning = false, loads = {}, queued = {} }
ns.QuestDB = D

local SCAN_GAP = 2            -- seconds between zones
local SCAN_WAIT = 1.5         -- seconds to let the game answer before reading a zone
local RESCAN_AFTER = 6 * 3600 -- full rescan per character after this long (or a new level)

local function Store() return ns.db.questDB end
local EMPTY = {}
local function Base() return (ns.Starts and type(ns.Starts.q) == "table") and ns.Starts.q or EMPTY end
local function Faction()
	local f = UnitFactionGroup("player")
	return f == "Horde" and "H" or (f == "Alliance" and "A") or "N"
end
local function Class() return select(2, UnitClass("player")) or "?" end
local function R3(v) return math.floor(v * 1000 + 0.5) / 1000 end
local function Text(v) return type(v) == "string" and not ns.IsSecret(v) and v ~= "" and v or nil end
local function CharKey() return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end

---------------------------------------------------------------------------
-- Adding
---------------------------------------------------------------------------
-- origin: "them" when another player passed this on, otherwise your own client saw it.
--
-- First-hand beats hearsay, always. Your client either stood at the giver or was offered the
-- quest; a guildmate's report is good evidence but it is still a report, so it fills gaps and
-- corrects other reports, and never overwrites a place you have been. q.o records which this
-- is (2 yours, 1 theirs) and q.n counts how many others have agreed on a shared place.
local AGREE = 0.02      -- map fractions: reports this close are about the same spot

-- Who has told us about a quest in this session. Not saved: it exists to stop one client
-- resending the same record from reading as a second opinion, which is a within-session
-- problem. Names are dropped when you log out.
local voices = {}

function D:NewVoice(qid, from)
	if not from or from == "" then return true end
	local seen = voices[qid]
	if not seen then seen = {} voices[qid] = seen end
	if seen[from] then return false end
	seen[from] = true
	return true
end

function D:ResetVoices(qid, from)
	voices[qid] = from and { [from] = true } or nil
end

---------------------------------------------------------------------------
-- What other players send is checked before any of it is kept.
--
-- Your own client can be taken at its word. A message from a guildmate, a party member or a
-- pasted import cannot: it may come from a broken addon, an old version, or somebody being
-- clever. So a report has to look like a quest (a sane number, a real map, a plausible level),
-- its title is cleaned of anything the game would draw as a colour, a texture or a link, and
-- no one sender can pour an unlimited number of them into your saved data.
---------------------------------------------------------------------------
local MAX_QUEST_ID = 999999     -- far above any quest the game has
local MAX_LEVEL = 100
local MAX_TITLE = 80
local INTAKE_BURST = 300        -- reports one sender may deliver at once
local INTAKE_PER_SEC = 0.5      -- and how fast that allowance comes back
local MAX_HEARSAY = 20000       -- quests known only from other people, in all

local intake, realMap, hearsay = {}, {}, nil

function D:ResetIntake()
	intake, hearsay = {}, nil
end

-- No escape codes (the game reads "|T...|t" as a picture and "|H...|h" as a link), no control
-- characters, and no essays.
local function CleanTitle(title)
	title = Text(title)
	if not title then return nil end
	title = title:gsub("|", ""):gsub("%c", " "):gsub("^%s+", ""):gsub("%s+$", "")
	if #title > MAX_TITLE then title = title:sub(1, MAX_TITLE):gsub("%s+$", "") end
	return title ~= "" and title or nil
end
D.CleanTitle = CleanTitle

local function RealMap(m)
	if type(m) ~= "number" or m <= 0 or m ~= math.floor(m) then return false end
	local known = realMap[m]
	if known == nil then
		known = ns.SafeCall(C_Map.GetMapInfo, m) ~= nil
		realMap[m] = known
	end
	return known
end

local function HearsayCount()
	if not hearsay then
		hearsay = 0
		for _, q in pairs(Store().q) do
			if q.o ~= 2 then hearsay = hearsay + 1 end
		end
	end
	return hearsay
end

-- May this sender add one more report? Imports have no sender: you pasted those yourself.
local function Allowed(from)
	if not from or from == "" then return true end
	local now = GetTime()
	local b = intake[from]
	if not b then
		b = { n = INTAKE_BURST, t = now }
		intake[from] = b
	end
	b.n = math.min(INTAKE_BURST, b.n + (now - b.t) * INTAKE_PER_SEC)
	b.t = now
	if b.n < 1 then return false end
	b.n = b.n - 1
	return true
end

function D:Add(qid, title, level, m, x, y, origin, from)
	qid = ns.Num(qid)
	if not qid or qid <= 0 then return nil end
	local theirs = origin == "them"
	level = ns.Num(level)
	x, y = ns.Num(x), ns.Num(y)
	local s = Store()
	local q = s.q[qid]
	if theirs then
		if qid > MAX_QUEST_ID or qid ~= math.floor(qid) then return nil end
		title = CleanTitle(title)
		if level and (level < 1 or level > MAX_LEVEL or level ~= math.floor(level)) then level = nil end
		if m and not RealMap(m) then return nil end
		if not Allowed(from) then return nil end
		if not q and HearsayCount() >= MAX_HEARSAY then return nil end
	end
	local changed = false
	if not q then
		q = {}
		s.q[qid] = q
		changed = true
		if theirs and hearsay then hearsay = hearsay + 1 end
	end
	local was = q.o
	if Text(title) and not (theirs and q.t) and q.t ~= Text(title) then q.t, changed = Text(title), true end
	if level and level > 0 and not (theirs and q.l) and q.l ~= level then q.l, changed = level, true end
	if m and x and y and not (x == 0 and y == 0) and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
		x, y = R3(x), R3(y)
		if not theirs then
			-- Yours: takes the slot whatever was there before.
			if q.m ~= m or q.x ~= x or q.y ~= y or q.o ~= 2 then changed = true end
			q.m, q.x, q.y, q.o, q.n = m, x, y, 2, nil
		elseif not q.m then
			q.m, q.x, q.y, q.o, q.n = m, x, y, 1, 1
			changed = true
			self:ResetVoices(qid, from)
		elseif q.o ~= 2 then
			-- Theirs against theirs: agreement counts, disagreement defers to the better backed.
			-- Only a sender we haven't already heard from about this quest counts, or one person
			-- repeating themselves would look exactly like a second person agreeing.
			if q.m == m and math.abs(q.x - x) <= AGREE and math.abs(q.y - y) <= AGREE then
				if self:NewVoice(qid, from) then q.n = (q.n or 1) + 1 end
			elseif (q.n or 1) <= 1 then
				q.m, q.x, q.y, q.n = m, x, y, 1
				changed = true
				self:ResetVoices(qid, from)
			end
		end
	end
	-- Something you had only heard about and have now seen for yourself is no longer hearsay.
	if hearsay and was and was ~= 2 and q.o == 2 and hearsay > 0 then hearsay = hearsay - 1 end
	-- Faction and class record which of YOUR characters has seen this quest, so they are only
	-- ever stamped first-hand. Stamping them from a report would claim your class was offered a
	-- quest it has never seen, and would mark another faction's quest as yours.
	-- Being offered a quest says your faction and class can take it. Being told its name when
	-- you asked by number ("asked") says nothing of the kind.
	if not theirs and origin ~= "asked" then
		local f = Faction()
		if not q.f then q.f = f elseif not q.f:find(f, 1, true) then q.f = q.f .. f end
		local c = Class()
		if not q.c then q.c = "," .. c .. "," elseif not q.c:find("," .. c .. ",", 1, true) then q.c = q.c .. c .. "," end
	end
	q.s = time()
	-- The game repeats the same offers many times a minute. Only something actually new is a
	-- reason to work out the minimap's points again.
	if changed then D:ClearNearby(true) end
	return q
end

---------------------------------------------------------------------------
-- Your learned data laid over the data NeverQuest ships.
--
-- Yours wins field by field, because your client is the live one: a title, level or position
-- you have seen replaces the shipped one, and a shipped field fills a gap you don't have yet.
-- Read through Get and Each rather than a cached copy, so a write anywhere (a profile reset,
-- saved variables loading, a test) can never leave a stale view behind.
---------------------------------------------------------------------------
-- A place borrowed from QuestieDB (Library.lua) for a quest NeverQuest knows by name only, or
-- doesn't know at all. Always a fresh table marked lib: the borrowed place is never written
-- into your saved data and never exported or shared.

function D:SetBundled(on)
	ns.db.questdb.bundled = on and true or false
	self:ForgetLinks()
	if ns.Library then
		ns.Library:Reset()
		if on then ns.Library:Warm() end
	end
	self:ClearNearby()
	ns:SendMessage("QUESTDB_UPDATED")
	ns:SendMessage("MAP_OFFERS_UPDATED")
end

-- QuestieDB in use? This is the "Quest data" choice: QuestieDB (the setting is still called
-- bundled, from when the data shipped inside NeverQuest) or Build my own. With it off,
-- NeverQuest goes by what it has seen itself, what it shipped of its own, and what other
-- NeverQuest players passed on, and never reads QuestieDB.
function D:Bundled() return ns.db.questdb.bundled ~= false end

-- This character's standing with a faction, in reputation points (0 is Neutral, 3000 Friendly,
-- 9000 Honored), or nil when the game won't say. false: the game reads reputations but doesn't
-- list this faction for you, so you haven't met it yet.
function D.Standing(id)
	if C_Reputation and type(C_Reputation.GetFactionDataByID) == "function" then
		local d = ns.SafeCall(C_Reputation.GetFactionDataByID, id)
		if type(d) == "table" and ns.Num(d.currentStanding) then return d.currentStanding end
		if type(GetFactionInfoByID) ~= "function" then return false end
	end
	if type(GetFactionInfoByID) == "function" then
		local ok, name, _, _, _, _, value = pcall(GetFactionInfoByID, id)
		if ok and name and not ns.IsSecret(name) and ns.Num(value) then return value end
		return false
	end
	return nil
end

-- Whether this character knows a spell: true, false, or nil when the game won't say.
function D.KnowsSpell(id)
	local any = false
	local ways = { IsSpellKnownOrOverridesKnown, IsSpellKnown, IsPlayerSpell }
	for i = 1, 3 do   -- not ipairs: any of them can be missing
		local f = ways[i]
		if type(f) == "function" then
			any = true
			if ns.SafeCall(f, id) == true then return true end
		end
	end
	if any then return false end
	return nil
end

-- Where QuestieDB puts a quest's giver and its turn-in, whatever NeverQuest itself knows:
-- Fixes.lua holds these up against what the game shows you. Nil when it has none.
function D:BundledStart(qid)
	if not self:Bundled() then return nil end
	local s = ns.Library and ns.Library:Start(qid)
	if s then return { m = s.m, x = s.x, y = s.y, src = "library" } end
end
function D:BundledEnd(qid)
	if not self:Bundled() then return nil end
	local f = ns.Library and ns.Library:Finish(qid)
	if f then return { m = f.m, x = f.x, y = f.y, src = "library" } end
end

-- The same quest with no place: what is left when its place has been shown to be wrong.
local function Placeless(e)
	if not e then return nil end
	return { t = e.t, l = e.l, f = e.f, c = e.c, z = e.z, zm = e.zm, s = e.s, o = e.o, n = e.n,
		rl = e.rl, pre = e.pre, any = e.any, bar = e.bar, shut = e.shut, twins = e.twins, again = e.again,
		skill = e.skill, xl = e.xl, parent = e.parent, spell = e.spell, rep = e.rep, repMax = e.repMax,
		untilDone = e.untilDone, startsWith = e.startsWith, pausedBy = e.pausedBy, ev = e.ev, lib = e.lib, fixed = true }
end

local function Borrow(qid, q)
	local layer = ns.Library and ns.Library:Layer()
	local known = layer and layer[qid]
	-- A place you have found to be wrong (Fixes.lua). "all": you said so yourself, so no place
	-- is used at all. "borrowed": standing there, the game didn't offer it to this character,
	-- so QuestieDB's place goes and only one NeverQuest saw for itself is left.
	local wrong = ns.Fixes and ns.Fixes:HideStart(qid)
	if wrong == "all" then return Placeless(q or known) end
	if q and q.m and q.x then return q end
	if wrong then return q or Placeless(known) end
	if not q then return known end
	if not known then return q end
	local s = (known.m and known) or (ns.Library and ns.Library:Start(qid))
	if not s then return q end
	return { t = q.t, l = q.l, f = q.f or known.f, c = q.c, z = q.z, zm = q.zm, s = q.s, o = q.o, n = q.n,
		rl = known.rl, pre = known.pre, any = known.any, bar = known.bar, shut = known.shut, twins = known.twins,
		again = known.again, skill = known.skill, xl = known.xl, parent = known.parent, spell = known.spell,
		rep = known.rep, repMax = known.repMax, untilDone = known.untilDone, startsWith = known.startsWith,
		pausedBy = known.pausedBy, ev = known.ev, m = s.m, x = s.x, y = s.y, lib = true }
end

function D:Get(qid)
	return Borrow(qid, self:Own(qid))
end

-- What NeverQuest itself knows: yours merged over what shipped, and nothing borrowed.
function D:Own(qid)
	local mine, base = Store().q[qid], Base()[qid]
	if not base then return mine end
	if not mine then return base end
	local m = { t = mine.t or base.t, l = mine.l or base.l, f = mine.f or base.f,
		c = mine.c or base.c, z = mine.z or base.z, zm = mine.zm or base.zm, s = mine.s }
	if mine.m and mine.x then
		m.m, m.x, m.y = mine.m, mine.x, mine.y
	else
		m.m, m.x, m.y = base.m, base.x, base.y
	end
	return m
end

-- Every known quest, yours first and then the shipped ones you have no entry for. Nothing is
-- copied unless a shipped entry actually has something to add, so map draws allocate little.
function D:Each()
	local store, base = Store().q, Base()
	local layer = ns.Library and ns.Library:Layer() or {}
	local qid, q, phase = nil, nil, 1
	return function()
		if phase == 1 then
			qid, q = next(store, qid)
			if qid then
				local b = base[qid]
				if b and (not q.t or not q.l or not q.m or not q.x or not q.f) then return qid, D:Get(qid) end
				return qid, Borrow(qid, q)
			end
			phase, qid = 2, nil
		end
		if phase == 2 then
			repeat
				qid, q = next(base, qid)
			until qid == nil or store[qid] == nil
			if qid then return qid, Borrow(qid, q) end
			phase, qid = 3, nil
		end
		-- Last, what only QuestieDB knows.
		repeat
			qid, q = next(layer, qid)
		until qid == nil or (store[qid] == nil and base[qid] == nil)
		if qid and ns.Fixes and ns.Fixes:HideStart(qid) then return qid, Placeless(q) end
		return qid, q
	end
end

-- A plain table of everything, for callers that want one. Built fresh, never cached.
function D:All()
	local out = {}
	for qid, q in self:Each() do out[qid] = q end
	return out
end

-- Where this quest's position came from, for the pin tooltip: "learned" when your own
-- client saw it, "shipped" when it came with the addon, nil when there is no position.
function D:Source(qid)
	local mine = Store().q[qid]
	if mine and mine.m and mine.x then return "learned" end
	local base = Base()[qid]
	if base and base.m and base.x then return "shipped" end
	if ns.Library and ns.Library:Start(qid) then return "library" end
	return nil
end

function D:ShippedCount()
	local n = 0
	for _ in pairs(Base()) do n = n + 1 end
	return n
end

-- A zone's quest givers as the game lists them (Quests.lua CollectOffers calls this).
-- full: the game has answered for this zone, so what's missing isn't on offer to you.
function D:Record(m, list, full)
	if not ns.ready or not m or not list then return end
	for _, o in ipairs(list) do self:Add(o.questID, o.title, o.level, o.m or m, o.x, o.y) end
	-- One quest you can see opens up its whole chain, including the parts you can't take yet.
	for _, o in ipairs(list) do self:QueueChain(o.questID, o.m or m) end
	if full or #list > 0 then
		local s = Store()
		s.scan[m] = s.scan[m] or {}
		local c, lvl = Class(), UnitLevel("player")
		if (s.scan[m][c] or 0) < lvl then s.scan[m][c] = lvl end
	end
end

-- From your quest log: level, and the giver spot once you've met the NPC.
function D:RecordLog()
	local npcs = ns.db.npcs
	for _, e in ipairs(ns.Quests.log) do
		local at = npcs.giverAt[e.questID]
		local before = Store().q[e.questID]
		local hadSpot = before and before.m and before.x
		local q = self:Add(e.questID, e.title, e.level, at and at.m, at and at.x, at and at.y)
		if q and e.zone and Text(e.zone) then q.z = e.zone end
		-- A giver you stood in front of yourself: worth passing to the party.
		if q and not hadSpot and q.m and q.x then self:Share(e.questID, q) end
		-- And the rest of the chain you're now in, so you can see what's coming.
		self:QueueChain(e.questID, at and at.m)
	end
end

---------------------------------------------------------------------------
-- Background scan
---------------------------------------------------------------------------
local function Collect(m)
	local out, seen = {}, {}
	local function Add(info)
		if not info or not info.questID or seen[info.questID] then return end
		seen[info.questID] = true
		local level = ns.Num(ns.SafeCall(C_QuestLog.GetQuestDifficultyLevel, info.questID))
		table.insert(out, { questID = info.questID, title = info.questName, level = level, m = m, x = info.x, y = info.y })
	end
	for _, info in ipairs(ns.SafeCall(C_QuestLine.GetAvailableQuestLines, m) or {}) do Add(info) end
	for _, qid in ipairs(ns.SafeCall(C_QuestLine.GetForceVisibleQuests, m) or {}) do
		Add(ns.SafeCall(C_QuestLine.GetQuestLineInfo, qid, m))
	end
	return out
end
D.Collect = Collect

function D:ScanDue()
	local me = Store().chars[CharKey()]
	if not me then return true end
	return me.level ~= UnitLevel("player") or time() - (me.t or 0) > RESCAN_AFTER
end

function D:StartScan(force)
	if self.scanning or not ns.db.questdb.scan then return false end
	if not force and not self:ScanDue() then return false end
	if not (C_QuestLine and C_QuestLine.RequestQuestLinesForMap) then return false end
	wipe(self.queue)
	local here = ns.Quests.offerMap
	for _, id in ipairs(ns.Nav.GetZoneList()) do
		if id ~= here then table.insert(self.queue, id) end
	end
	self.total = #self.queue
	self.found = 0
	self.scanning = true
	self:Step()
	return true
end

function D:Step()
	if not self.scanning then return end
	-- Wait out combat, death, dungeons and battlegrounds.
	if InCombatLockdown() or UnitIsDeadOrGhost("player") or (IsInInstance and IsInInstance()) then
		ns.After(5, function() D:Step() end)
		return
	end
	local m = table.remove(self.queue, 1)
	if not m then
		self.scanning = false
		Store().chars[CharKey()] = { t = time(), level = UnitLevel("player") }
		-- Ask about your own zone again so its quest list is fresh after all that.
		ns.Debounce("offers", 1, function() ns.Quests:RequestOffers() end)
		ns:SendMessage("QUESTDB_UPDATED")
		-- A scan you asked for (/nq db scan) says when it's done. The ones NeverQuest runs by itself
		-- are quiet from 1.28.9 unless you ask to be told (questdb.notify): /nq db status says
		-- where things stand whenever you want to know.
		local manual = self.manual
		self.manual = nil
		self.sayDeep = manual or ns.db.questdb.notify or nil
		if manual or ns.db.questdb.notify then
			ns.Print(ns.Lf("quest database scan done: %d zones, %d quests known.%s",
				self.total or 0, self:Count(),
				#self.loads > 0 and ns.Lf(" Asking the game about %d more from your chains.", #self.loads) or ""))
		end
		return
	end
	if ns.Quests.NoteForeignRequest then ns.Quests:NoteForeignRequest() end
	pcall(C_QuestLine.RequestQuestLinesForMap, m)
	ns.After(SCAN_WAIT, function()
		local list = Collect(m)
		D:Record(m, list, true)
		D.found = (D.found or 0) + #list
		ns.After(SCAN_GAP - SCAN_WAIT, function() D:Step() end)
	end)
end

function D:StopScan()
	self.scanning = false
	wipe(self.queue)
	wipe(self.loads)
	wipe(self.queued)
end

---------------------------------------------------------------------------
-- Deep scan: the quests the game won't offer this character
--
-- The zone scan can only see what you could accept right now, which is why a level 5
-- character's database stays nearly empty however many zones it has looked at. A quest line
-- knows its whole chain, though, so one quest you can see opens up the rest: the game will
-- load a quest's title and level on request even for a quest you can't take yet.
--
-- This is how the big quest databases came to hold every quest rather than your own, except
-- that nothing here is copied from them: it's the game answering questions an addon is meant
-- to ask. Asks are spread out so the server isn't hammered, and paused in combat and while
-- dead, like the zone scan.
---------------------------------------------------------------------------
local LOAD_BATCH = 5       -- quests asked about together, so one wait covers several
local LOAD_GAP = 0.25      -- seconds between batches
local LOAD_READ = 0.6      -- time to let the game answer before reading a batch
local LOAD_CAP = 600       -- most quests waiting to be asked about at once

-- Everything in this quest's chain that we know nothing useful about yet.
function D:QueueChain(questID, m)
	if not ns.db.questdb.deep or not ns.Chains or not C_QuestLog.RequestLoadQuestByID then return 0 end
	local line = ns.Chains:Line(questID)
	if not line or type(line.quests) ~= "table" then return 0 end
	local added = 0
	for _, qid in ipairs(line.quests) do
		qid = ns.Num(qid)
		if qid and qid > 0 and not self.queued[qid] and #self.loads < LOAD_CAP then
			local known = self:Get(qid)
			-- A title and a level is all we want from this; places come from the zone scan.
			if not (known and known.t and known.l) then
				self.queued[qid] = true
				self.loads[#self.loads + 1] = { qid = qid, m = m }
				added = added + 1
			end
		end
	end
	if added > 0 then self:PumpLoads() end
	return added
end

-- Reads one quest the game has just loaded. Returns true when something was learned.
function D:ReadLoaded(job)
	local title = ns.SafeCall(C_QuestLog.GetTitleForQuestID, job.qid)
	if type(title) ~= "string" or title == "" or ns.IsSecret(title) then return false end
	local level = ns.Num(ns.SafeCall(C_QuestLog.GetQuestDifficultyLevel, job.qid))
	-- A place too, if the line happens to know one for it on that map.
	local x, y
	if job.m then
		local info = ns.SafeCall(C_QuestLine.GetQuestLineInfo, job.qid, job.m)
		if type(info) == "table" then x, y = ns.Num(info.x), ns.Num(info.y) end
	end
	if x and y and (x <= 0 or x > 1 or y <= 0 or y > 1) then x, y = nil, nil end
	self:Add(job.qid, title, (level and level > 0) and level or nil, (x and job.m) or nil, x, y)
	return true
end

function D:PumpLoads()
	if self.loading or #self.loads == 0 then return end
	self.loading = true
	self.deepFound, self.deepTotal = 0, #self.loads
	local function step()
		if #self.loads == 0 then
			self.loading = false
			ns:SendMessage("QUESTDB_UPDATED")
			ns:SendMessage("MAP_OFFERS_UPDATED")
			-- Say so: this is the part that tells you the database is ready to export.
			if (self.deepFound or 0) > 0 and (self.sayDeep or ns.db.questdb.notify) then
				ns.Print(ns.Pl(self.deepFound, "learned %d more quest from your chains. %d quests known in all.",
					"learned %d more quests from your chains. %d quests known in all.", self.deepFound, self:Count()))
			end
			return
		end
		if InCombatLockdown() or UnitIsDeadOrGhost("player") then
			ns.After(5, step)
			return
		end
		-- Ask about a handful at once, then read them all after one wait.
		local batch = {}
		for _ = 1, LOAD_BATCH do
			local job = table.remove(self.loads, 1)
			if not job then break end
			batch[#batch + 1] = job
			pcall(C_QuestLog.RequestLoadQuestByID, job.qid)
		end
		ns.After(LOAD_READ, function()
			for _, job in ipairs(batch) do
				if D:ReadLoaded(job) then D.deepFound = (D.deepFound or 0) + 1 end
			end
			ns.After(LOAD_GAP, step)
		end)
	end
	step()
end

---------------------------------------------------------------------------
-- Harvest: every quest the game has, asked for one number at a time
--
-- The scans above start from what the game offers you or from a chain you are in. This one
-- starts from nothing: it counts through quest numbers and asks the game about each. For a
-- number that is a quest, the game answers with its title, its level and the zone it belongs
-- to, whether or not this character could ever take it. One sitting on one character fills in
-- the name and level of every quest in the game, with no other player involved.
--
-- What it cannot learn is where a quest giver stands. That still comes from the zone scan
-- (quests on offer to you) and from playing.
--
-- It is slow on purpose, a few questions a second, so the server is never pressed. It stops
-- for combat, death and loading screens, remembers how far it got, and carries on from there
-- next time, so it can run in the background across as many sessions as it takes.
---------------------------------------------------------------------------
local HARVEST_BATCH = 4        -- numbers asked about together
local HARVEST_READ = 0.8       -- seconds the game is given to answer
local HARVEST_GAP = 0.2        -- pause before the next batch
local HARVEST_TO = 12000       -- where a sweep ends unless it is still finding quests
local HARVEST_RUNOUT = 1500    -- numbers with nothing found before an open-ended sweep stops
local HARVEST_LIMIT = 200000   -- and it never goes past this
local HARVEST_SAY = 1000       -- progress is reported every this many numbers

function D:HarvestState()
	local s = Store()
	s.harvest = s.harvest or { next = 1, found = 0 }
	return s.harvest
end

-- Reads one answer. True when the number turned out to be a quest.
function D:ReadHarvested(qid)
	local title = ns.SafeCall(C_QuestLog.GetTitleForQuestID, qid)
	if type(title) ~= "string" or title == "" or ns.IsSecret(title) then return false end
	local level = ns.Num(ns.SafeCall(C_QuestLog.GetQuestDifficultyLevel, qid))
	-- The zone the game files it under. Not a place to stand, but enough to say where to look.
	local zone = GetQuestUiMapID and ns.Num(ns.SafeCall(GetQuestUiMapID, qid))
	if not (zone and zone > 0 and RealMap(zone)) then zone = nil end
	-- And, where the game will say, the place it starts. This is the same question the zone
	-- scan asks about quests on offer; some clients answer it for any quest in a quest line.
	-- An answer is the game's own word, so it is kept like anything else seen first-hand.
	local x, y
	if zone and C_QuestLine and C_QuestLine.GetQuestLineInfo then
		local info = ns.SafeCall(C_QuestLine.GetQuestLineInfo, qid, zone)
		if type(info) == "table" then
			x, y = ns.Num(info.x), ns.Num(info.y)
			if not (x and y and x > 0 and y > 0 and x <= 1 and y <= 1) then x, y = nil, nil end
		end
	end
	local q = self:Add(qid, title, (level and level > 0) and level or nil, x and zone or nil, x, y, "asked")
	if not q then return false end
	if zone then q.zm = zone end
	if x then self.harvestPlaced = (self.harvestPlaced or 0) + 1 end
	return true
end

function D:StartHarvest(from, to)
	if not (C_QuestLog and C_QuestLog.RequestLoadQuestByID) then
		ns.Print(TR["this client has no way to ask about a quest by number, so there is nothing to harvest."])
		return false
	end
	if self.harvesting then return false end
	local st = self:HarvestState()
	-- With QuestieDB there is no need to count through every number: it lists the ones that
	-- are quests, including the ones that are new in WoW Forever and sit far above the old range. Only those are asked about. A range given by hand still counts.
	local ids = (not from and not to) and ns.Library and ns.Library:Get() and ns.Library:QuestIds() or nil
	if ids and #ids > 0 then return self:StartListHarvest(ids, st) end
	if from then st.next = math.max(1, math.floor(from)) end
	local open = not to
	to = math.min(HARVEST_LIMIT, math.floor(to or math.max(HARVEST_TO, st.next + HARVEST_RUNOUT)))
	if st.next > to then st.next = 1 end
	self.harvesting = { to = to, open = open, found = 0, asked = 0, lastFound = st.next, said = st.next }
	local run = self.harvesting
	local function step()
		if self.harvesting ~= run then return end
		if InCombatLockdown() or UnitIsDeadOrGhost("player") or not ns.ready then
			ns.After(5, step)
			return
		end
		-- An open-ended sweep keeps going for as long as it keeps finding quests.
		if run.open and st.next > run.to and st.next - run.lastFound < HARVEST_RUNOUT and run.to < HARVEST_LIMIT then
			run.to = math.min(HARVEST_LIMIT, run.to + HARVEST_RUNOUT)
		end
		if st.next > run.to then
			self.harvesting = nil
			ns:SendMessage("QUESTDB_UPDATED")
			ns.Print(ns.Lf("harvest done: asked about %d quest numbers up to %d and found %d new quests. %d quests known in all. |cffffff00/nq db export|r copies them out.",
				run.asked, run.to, run.found, self:Count()))
			return
		end
		local batch = {}
		while #batch < HARVEST_BATCH and st.next <= run.to do
			local qid = st.next
			st.next = qid + 1
			local known = Store().q[qid]
			if known and known.t and known.l then
				run.lastFound = qid
			else
				batch[#batch + 1] = qid
				run.asked = run.asked + 1
				pcall(C_QuestLog.RequestLoadQuestByID, qid)
			end
		end
		if #batch == 0 then
			ns.After(0, step)
			return
		end
		ns.After(HARVEST_READ, function()
			if self.harvesting ~= run then return end
			for _, qid in ipairs(batch) do
				if self:ReadHarvested(qid) then
					run.found, st.found, run.lastFound = run.found + 1, (st.found or 0) + 1, qid
				end
			end
			if st.next - run.said >= HARVEST_SAY then
				run.said = st.next
				ns.Print(ns.Lf("harvest: up to quest number %d of %d, %d new quests so far.", st.next - 1, run.to, run.found))
			end
			ns.After(HARVEST_GAP, step)
		end)
	end
	step()
	return true
end

---------------------------------------------------------------------------
-- Probe: everything the game will say about one quest
--
-- Which questions the game answers for a quest you are not on differs from client to client,
-- and it decides how much the harvest can learn by itself. This asks them all for one quest
-- and shows the answers, so the harvest can be extended to collect whatever turns out to be
-- there. It only reads; nothing is saved.
---------------------------------------------------------------------------
local function Show(v, depth)
	depth = depth or 0
	if v == nil then return "nil" end
	if ns.IsSecret(v) then return TR["(hidden from addons)"] end
	local t = type(v)
	if t == "string" then return '"' .. (#v > 90 and (v:sub(1, 90) .. "...") or v) .. '"' end
	if t ~= "table" then return tostring(v) end
	if v.GetXY then
		local ok, x, y = pcall(v.GetXY, v)
		if ok and x then return string.format("(%.4f, %.4f)", x, y) end
	end
	if depth >= 2 then return "{...}" end
	local parts, n = {}, 0
	for k, val in pairs(v) do
		n = n + 1
		if n > 8 then parts[#parts + 1] = "..." break end
		parts[#parts + 1] = tostring(k) .. "=" .. Show(val, depth + 1)
	end
	return "{" .. table.concat(parts, ", ") .. "}"
end

function D:ProbeLines(qid)
	local lines = { "NeverQuest probe, quest " .. qid .. ", client " .. tostring(GetBuildInfo and select(1, GetBuildInfo()) or "?") .. ", addon " .. tostring(ns.version or "?") }
	local function Ask(label, owner, name, ...)
		local fn = owner and owner[name]
		if type(fn) ~= "function" then
			lines[#lines + 1] = label .. ": not on this client"
			return nil
		end
		local res = { pcall(fn, ...) }
		if not res[1] then
			lines[#lines + 1] = label .. ": error"
			return nil
		end
		local out = {}
		for i = 2, math.max(2, #res) do out[#out + 1] = Show(res[i]) end
		lines[#lines + 1] = label .. ": " .. table.concat(out, ", ")
		return res[2]
	end
	local QL, G = C_QuestLog or {}, _G
	lines[#lines + 1] = "in your log: " .. tostring(ns.SafeCall(QL.IsOnQuest, qid) == true)
		.. ", done before: " .. tostring(ns.SafeCall(QL.IsQuestFlaggedCompleted, qid) == true)
	Ask("title", QL, "GetTitleForQuestID", qid)
	Ask("level", QL, "GetQuestDifficultyLevel", qid)
	local zone = ns.Num(Ask("zone map", G, "GetQuestUiMapID", qid))
	Ask("type", QL, "GetQuestType", qid)
	Ask("tag", QL, "GetQuestTagInfo", qid)
	local objs = Ask("objectives", QL, "GetQuestObjectives", qid)
	if type(objs) == "table" then lines[#lines + 1] = "objective count: " .. #objs end
	Ask("next waypoint", QL, "GetNextWaypoint", qid)
	Ask("next waypoint text", QL, "GetNextWaypointText", qid)
	Ask("highlights", QL, "GetQuestAdditionalHighlights", qid)
	Ask("zone story / campaign", QL, "GetZoneStoryInfo", zone or 0)
	Ask("reward xp", G, "GetQuestLogRewardXP", qid)
	Ask("reward money", G, "GetQuestLogRewardMoney", qid)
	Ask("POI icon", G, "QuestPOIGetIconInfo", qid)
	Ask("task location", C_TaskQuest or {}, "GetQuestLocation", qid, zone or 0)
	if zone and zone > 0 then
		Ask("waypoint on its zone", QL, "GetNextWaypointForMap", qid, zone)
		Ask("quest line on its zone", C_QuestLine or {}, "GetQuestLineInfo", qid, zone)
		local line = ns.SafeCall((C_QuestLine or {}).GetQuestLineInfo, qid, zone)
		if type(line) == "table" and line.questLineID then
			Ask("quests in that line", C_QuestLine, "GetQuestLineQuests", line.questLineID)
		end
	end
	return lines
end

function D:Probe(qid)
	if C_QuestLog and C_QuestLog.RequestLoadQuestByID then pcall(C_QuestLog.RequestLoadQuestByID, qid) end
	ns.After(1.2, function()
		local lines = D:ProbeLines(qid)
		for _, l in ipairs(lines) do ns.Print(l) end
		if ns.UI and ns.UI.ShowIO then
			ns.UI:ShowIO("export", table.concat(lines, "\n"), "Quest probe " .. qid, TR["Press Ctrl+C to copy, and send it in."])
		end
	end)
end

-- The same sweep over a given list of quest numbers. Where it got to is kept as a place in
-- the list, so it too carries on next session.
function D:StartListHarvest(ids, st)
	st.li = (st.li and st.li <= #ids) and st.li or 1
	self.harvestPlaced = 0
	self.harvesting = { to = #ids, list = true, found = 0, asked = 0, said = st.li }
	local run = self.harvesting
	local function step()
		if self.harvesting ~= run then return end
		if InCombatLockdown() or UnitIsDeadOrGhost("player") or not ns.ready then
			ns.After(5, step)
			return
		end
		if st.li > #ids then
			self.harvesting = nil
			st.li = nil
			ns:SendMessage("QUESTDB_UPDATED")
			ns.Print(ns.Lf("harvest done: asked the game about %d quests. It knew %d by name, and gave a starting place for %d. |cffffff00/nq db export|r copies out what NeverQuest has learned.",
				run.asked, run.found, self.harvestPlaced or 0))
			return
		end
		local batch = {}
		while #batch < HARVEST_BATCH and st.li <= #ids do
			local qid = ns.Num(ids[st.li])
			st.li = st.li + 1
			local known = qid and Store().q[qid]
			if qid and not (known and known.t and known.m) then
				batch[#batch + 1] = qid
				run.asked = run.asked + 1
				pcall(C_QuestLog.RequestLoadQuestByID, qid)
			end
		end
		if #batch == 0 then
			ns.After(0, step)
			return
		end
		ns.After(HARVEST_READ, function()
			if self.harvesting ~= run then return end
			for _, qid in ipairs(batch) do
				if self:ReadHarvested(qid) then run.found = run.found + 1 end
			end
			if st.li - run.said >= HARVEST_SAY then
				run.said = st.li
				ns.Print(ns.Lf("harvest: %d of %d quests asked about, %d with a starting place so far.", st.li - 1, #ids, self.harvestPlaced or 0))
			end
			ns.After(HARVEST_GAP, step)
		end)
	end
	step()
	return true
end

function D:StopHarvest()
	local run = self.harvesting
	self.harvesting = nil
	return run
end

---------------------------------------------------------------------------
-- Looking things up
---------------------------------------------------------------------------
function D:Count()
	local n = 0
	for _ in self:Each() do n = n + 1 end
	return n
end

-- "done", "log", "available" (the game offers it now), "later" (level), "other" (seen by your
-- other characters only), "event" (a holiday's quest, out of season), or "unknown".
function D:Status(qid, q)
	q = q or self:Get(qid)
	if ns.SafeCall(C_QuestLog.IsQuestFlaggedCompleted, qid) == true then return "done" end
	if ns.SafeCall(C_QuestLog.IsOnQuest, qid) == true then return "log" end
	if not q then return "unknown" end
	-- What QuestieDB says the quest asks of you. That holds just as well for a quest NeverQuest
	-- has a place of its own for: seeing where a giver stands says nothing about what has to be
	-- done first. `r` is that entry, or the quest itself when QuestieDB has nothing on it.
	local r = q
	if not q.lib and ns.Library then r = ns.Library:Layer()[qid] or q end
	local level = UnitLevel("player")
	-- First, the ways a quest is over for you without its own number being ticked off: a quest
	-- that shuts it is taken or done, or a twin of it is (the same quest under another number),
	-- or a quest of the same name is in your log right now.
	if r.lib then
		local function Had(id)
			return ns.SafeCall(C_QuestLog.IsQuestFlaggedCompleted, id) == true or ns.SafeCall(C_QuestLog.IsOnQuest, id) == true
		end
		for _, id in ipairs(r.shut or {}) do if Had(id) then return "done" end end
		for _, id in ipairs(r.twins or {}) do if Had(id) then return "done" end end
		local title = q.t or r.t
		if title and ns.Quests and ns.Quests.log then
			for _, e in ipairs(ns.Quests.log) do
				if e.title == title and e.questID ~= qid then
					local follows = false
					for _, need in ipairs(r.pre or {}) do if need == e.questID then follows = true end end
					for _, need in ipairs(r.any or {}) do if need == e.questID then follows = true end end
					if not follows then return "log" end
				end
			end
		end
		-- A quest you can hand in over and over is never "done", so it is never a new quest
		-- to go and find either.
		if r.again then return "repeat" end
	end
	-- (1.29.2) A holiday's quest outside the holiday: its giver isn't there.
	if r.ev and ns.Library and ns.Library.InSeason and not ns.Library.InSeason(r.ev) then return "event" end
	-- Then: this character's race or class can never take it, a level it asks for, and
	-- quests that have to be done first.
	if r.bar then return r.bar end
	-- Too high a level for it now (a battleground bracket quest, say): never again for you.
	if r.xl and level > r.xl then return "other" end
	-- A profession quest: not for a character without the profession, and waiting on skill
	-- for one who has it. Left alone when the game won't say what your professions are.
	if r.skill and ns.ClassQuests then
		local has = ns.ClassQuests:HasSkill(r.skill[1], r.skill[2])
		if has == false then return "other" end
		if has == "low" then return "locked" end
	end
	-- A spell it asks for: riding for the mount quests, which the game only offers once you've
	-- learned it. Below zero: one you must not know yet. Left alone when the game won't say.
	if r.spell then
		local knows = D.KnowsSpell(math.abs(r.spell))
		if r.spell > 0 and knows == false then return "locked" end
		if r.spell < 0 and knows == true then return "other" end
	end
	-- Offered only until another quest is done, and that one is.
	if r.untilDone and ns.SafeCall(C_QuestLog.IsQuestFlaggedCompleted, r.untilDone) == true then return "other" end
	-- Past the most reputation it's offered at (a faction's early quests, say).
	if r.repMax then
		local at = D.Standing(r.repMax[1])
		if at and at > r.repMax[2] then return "other" end
	end
	if r.rl then
		if r.rl > level then return "later" end
	elseif q.l and q.l > level then return "later" end
	if r.pre then
		for _, need in ipairs(r.pre) do
			if ns.SafeCall(C_QuestLog.IsQuestFlaggedCompleted, need) ~= true then return "locked" end
		end
	end
	-- Any one of these opens it: the same earlier step under another race's or class's number.
	if r.any then
		local one = false
		for _, need in ipairs(r.any) do
			if ns.SafeCall(C_QuestLog.IsQuestFlaggedCompleted, need) == true then one = true break end
		end
		if not one then return "locked" end
	end
	-- A part of a bigger quest, only handed out while that one is in your log.
	if r.parent and ns.SafeCall(C_QuestLog.IsOnQuest, r.parent) ~= true then return "locked" end
	-- Reputation it asks for: Friendly with a Desolace centaur clan, say. A faction you haven't
	-- met yet counts as having none, so one that asks for more than Neutral waits.
	if r.rep then
		local at = D.Standing(r.rep[1])
		if at == false and r.rep[2] > 0 then return "locked" end
		if at and at < r.rep[2] then return "locked" end
	end
	-- Offered once another quest is taken or done.
	if r.startsWith and ns.SafeCall(C_QuestLog.IsOnQuest, r.startsWith) ~= true
		and ns.SafeCall(C_QuestLog.IsQuestFlaggedCompleted, r.startsWith) ~= true then return "locked" end
	-- Not offered while another quest is in your log.
	if r.pausedBy and ns.SafeCall(C_QuestLog.IsOnQuest, r.pausedBy) == true then return "locked" end
	local f = q.f or r.f
	if f and not f:find(Faction(), 1, true) then return "faction" end
	if ns.EnemyCity(q.m or r.m) then return "faction" end
	if q.c and not q.c:find("," .. Class() .. ",", 1, true) then return "other" end
	return "available"
end

-- The level a quest opens at: the level it asks for when QuestieDB knows it, else its own level.
function D:OpensAt(qid, q)
	q = q or self:Get(qid)
	if not q then return nil end
	local r = (not q.lib and ns.Library and ns.Library:Layer()[qid]) or q
	return r.rl or q.rl or q.l
end

local STATUS_TEXT = {
	done = "|cff808080done|r", log = "|cff66ccffin your log|r", available = "|cff33ff33available|r",
	later = "|cffff9933later|r", other = "|cffccccccseen by your other characters|r", faction = "|cffff6666other faction|r",
	event = "|cffccccccholiday, not on now|r",
	unknown = "",
}

function D:ZoneName(q)
	if q.m then return ns.Nav.MapName(ns.Nav.GetZoneMap(q.m) or q.m) end
	return q.z or "?"
end

function D:Line(qid, q)
	local st = self:Status(qid, q)
	local giver = ns.db.npcs.giver[qid]
	local where = self:ZoneName(q) .. (q.x and string.format(" %.1f, %.1f", q.x * 100, q.y * 100) or "")
	local opens = st == "later" and self:OpensAt(qid, q)
	local tail = opens and ns.Lf(" (opens at level %d)", opens) or ""
	return ns.Lf("|cffffd100%d|r %s%s - %s%s - %s%s", qid, q.l and ("[" .. q.l .. "] ") or "", q.t or ("Quest " .. qid),
		where, giver and (" (" .. giver .. ")") or "", STATUS_TEXT[st] or st, tail)
end

function D:Search(text, limit)
	text = (text or ""):lower()
	local id = tonumber(text)
	local out = {}
	for qid, q in self:Each() do
		if (id and qid == id) or (not id and q.t and q.t:lower():find(text, 1, true)) then
			table.insert(out, { qid = qid, q = q })
		end
	end
	table.sort(out, function(a, b)
		if (a.q.l or 0) ~= (b.q.l or 0) then return (a.q.l or 0) < (b.q.l or 0) end
		return (a.q.t or "") < (b.q.t or "")
	end)
	local total = #out
	while #out > (limit or 8) do table.remove(out) end
	return out, total
end

-- Every known quest whose giver is in that zone (or child maps of it).
function D:InZone(zoneMap)
	local out = {}
	for qid, q in self:Each() do
		if q.m and (q.m == zoneMap or ns.Nav.GetZoneMap(q.m) == zoneMap) then table.insert(out, { qid = qid, q = q }) end
	end
	table.sort(out, function(a, b) return (a.q.l or 0) < (b.q.l or 0) end)
	return out
end

function D:ZoneSummary(zoneMap)
	local counts = { done = 0, log = 0, available = 0, later = 0, other = 0, faction = 0, unknown = 0 }
	local list = self:InZone(zoneMap)
	for _, r in ipairs(list) do
		local st = self:Status(r.qid, r.q)
		counts[st] = (counts[st] or 0) + 1
	end
	return #list, counts, list
end

-- Known quests to show on the world map: ones the game doesn't list for you right now.
function D:MapPoints(mapID, offered)
	local cfg = ns.db.questdb
	if not cfg.worldmap then return {} end
	local out, level, myClass, mine = {}, UnitLevel("player"), Class(), Faction()
	local s = Store()
	-- Only quests whose giver is in the zone on screen (cheap to check for thousands).
	local zoneOf = {}
	local function Zone(m)
		local z = zoneOf[m]
		if z == nil then z = ns.Nav.GetZoneMap(m) or m zoneOf[m] = z end
		return z
	end
	local shown = Zone(mapID)
	for qid, q in self:Each() do
		if q.m and q.t and not offered[qid] and (q.m == mapID or Zone(q.m) == shown) and (not q.f or q.f:find(mine, 1, true)) and not ns.EnemyCity(q.m) then
			local lv = q.l
			-- Both ceilings answer to the same two checkboxes the live offers use, so ticking
			-- "include red (too high)" actually reveals what your guild has sent you from ahead.
			local okLevel = not lv
				or ((ns.db.givers.red or lv <= level + (cfg.ahead or 3))
					and (ns.db.givers.gray or lv >= level - (cfg.grayBelow or 6)))
			if okLevel then
				local x, y = ns.Nav.TranslatePoint(q.m, q.x, q.y, mapID)
				if x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
					local st = self:Status(qid, q)
					local hidden = st == "done" or st == "log" or st == "faction"
					-- QuestieDB lists every quest in the game. Only the ones you can take now,
					-- or will be able to on level alone, are worth a mark; the rest (another
					-- class's, a later part of a chain, a repeatable hand-in) would bury them.
					if q.lib and st ~= "available" and st ~= "later" then hidden = true end
					-- This class has asked the game about this zone at the quest's level and wasn't
					-- offered it: class or race quest, or an earlier quest comes first.
					local scanned = (s.scan[q.m] or {})[myClass]
					if not hidden and st == "other" and scanned and scanned >= (lv or 1) then hidden = true end
					if not hidden then
						local sub
						if st == "later" then
							local opens = self:OpensAt(qid, q)
							sub = opens and ns.Lf("Opens at level %d.", opens) or TR["Opens at a higher level."]
						elseif st == "repeat" then
							sub = "A hand-in you can repeat."
						elseif st == "other" then
							sub = "Seen by your other characters. It may be for another class, race or profession."
						else
							sub = "Not offered to you right now: it may need an earlier quest first."
						end
						local giver = ns.db.npcs.giver[qid]
						if giver then sub = ns.Lf("From %s.", giver) .. " " .. sub end
						table.insert(out, { qid = qid, q = q, x = x, y = y, status = st, sub = sub,
							src = self:Source(qid) })
					end
				end
			end
		end
	end
	return out
end

-- Quest starts near you, for the minimap.
--
-- The minimap redraws several times a second, and walking the whole database that often would
-- be wasteful, so the zone's points are worked out once and reused for a few seconds. Anything
-- that changes what belongs on the map (learning something, levelling, a setting) clears it.
local near = { key = nil, at = 0, points = nil }
local NEAR_TTL = 8

-- Taking a quest or handing one in changes what is still on offer, at once.
for _, event in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED" }) do
	ns:RegisterEvent(event, function()
		ns.Debounce("questdb:offerschanged", 0.6, function()
			D:ClearNearby()
			ns:SendMessage("MAP_OFFERS_UPDATED")
		end)
	end)
end

-- soft: something was learned in passing (the zone scan does this a lot). The per-zone counts
-- below are then refreshed at most every few seconds instead of on every guide rebuild.
function D:ClearNearby(soft)
	near.key, near.points = nil, nil
	self:ForgetOpen(soft)
end

---------------------------------------------------------------------------
-- What is open to you, zone by zone
--
-- Every quest NeverQuest knows of (its own, the shipped file and QuestieDB) whose giver stands
-- in a zone, that this character can take now and is not already in your log. Gray ones are
-- kept too, marked gray, for Zone by zone's completionist route; everyone else leaves them out. The route uses it for zones you are not standing in: the
-- game only reports quests on offer for the map you are on, so for every other zone this is
-- all there is to go on. Built once and kept until something changes.
---------------------------------------------------------------------------
local open = { tick = 0, at = -math.huge }
local OPEN_REUSE = 3          -- seconds a soft change may wait before the counts are rebuilt

function D:ForgetOpen(soft)
	open.tick = open.tick + 1
	if not soft then open.zones = nil end
end
function D:OpenTick() return open.tick end

-- The level below which a quest is gray for you: the game's own rule for classic levels.
local function GrayBelow(level)
	local range = level <= 5 and 5 or level < 40 and (5 + math.floor(level / 10)) or (1 + math.floor(level / 5))
	return level - range
end
D.GrayBelow = GrayBelow

function D:OpenByZone()
	local level = UnitLevel("player") or 1
	local who = table.concat({ level, Faction(), Class() }, ":")
	local key = who .. ":" .. open.tick
	if open.zones and (open.key == key or (open.who == who and GetTime() - open.at < OPEN_REUSE)) then return open.zones end
	local zones, zoneOf, gray = {}, {}, GrayBelow(level)
	local inLog = ns.Quests and ns.Quests.byID or {}
	for qid, q in self:Each() do
		if q.m and q.x and q.t and not inLog[qid] then
			if self:Status(qid, q) == "available" then
				local z = zoneOf[q.m]
				if z == nil then
					z = ns.Nav.GetZoneMap(q.m) or q.m
					zoneOf[q.m] = z
				end
				local list = zones[z]
				if not list then
					list = {}
					zones[z] = list
				end
				list[#list + 1] = { qid = qid, q = q, gray = (q.l and q.l < gray) or nil }
			end
		end
	end
	open.key, open.who, open.at, open.zones = key, who, GetTime(), zones
	return zones
end

-- Quests open to you in a zone; gray ones only when asked for.
function D:OpenIn(zoneMap, withGray)
	local all = zoneMap and self:OpenByZone()[zoneMap] or {}
	if withGray then return all end
	local out = {}
	for _, k in ipairs(all) do if not k.gray then out[#out + 1] = k end end
	return out
end

function D:OpenCount(zoneMap, withGray)
	return #self:OpenIn(zoneMap, withGray)
end

---------------------------------------------------------------------------
-- Which quest leads to which, from the data
--
-- QuestieDB lists what must be done before each quest.
-- Read backwards, that says what each quest opens up. Chains.lua asks here when neither the
-- game's quest lines nor your own play have said, so a quest that starts a long chain is worth
-- more on your very first character.
---------------------------------------------------------------------------
local nextIndex, prevOf

local function BuildLinks()
	nextIndex, prevOf = {}, {}
	local function Link(from, to)
		if not from or not to or from == to then return end
		local list = nextIndex[from]
		if not list then
			list = {}
			nextIndex[from] = list
		end
		for _, id in ipairs(list) do if id == to then return end end
		list[#list + 1] = to
		prevOf[to] = prevOf[to] or from
	end
	for qid, e in pairs(ns.Library and ns.Library:Layer() or {}) do
		for _, p in ipairs(e.pre or {}) do Link(p, qid) end
		for _, p in ipairs(e.any or {}) do Link(p, qid) end
	end
	for _, list in pairs(nextIndex) do table.sort(list) end
end

function D:ForgetLinks() nextIndex, prevOf = nil, nil end
ns:RegisterMessage("QUESTDB_UPDATED", function() D:ForgetLinks() D:ForgetOpen() end)

local function Takeable(qid)
	local q = D:Get(qid)
	if not q then return true end
	local st = D:Status(qid, q)
	return st ~= "faction" and st ~= "other" and st ~= "repeat"
end

-- The quest that follows this one, skipping any in `seen`, or nil. Only quests this character
-- can take count: a chain that carries on for another class does not carry on for you.
function D:NextQuest(qid, seen)
	if not (ns.Library and ns.Library:Get()) then return nil end
	if not nextIndex then BuildLinks() end
	local direct = ns.Library and ns.Library:NextInChain(qid)
	if direct and not (seen and seen[direct]) and Takeable(direct) then return direct end
	for _, id in ipairs(nextIndex[qid] or {}) do
		if not (seen and seen[id]) and Takeable(id) then return id end
	end
	return nil
end

function D:PrevQuest(qid)
	if not D:Bundled() then return nil end
	if not nextIndex then BuildLinks() end
	return prevOf[qid]
end

function D:NearbyPoints(yards, cap)
	if not ns.db.questdb.minimap then return {} end
	local m = ns.SafeCall(C_Map.GetBestMapForUnit, "player")
	local zone = m and ns.Nav.GetZoneMap(m)
	if not zone then return {} end
	local key = table.concat({ zone, UnitLevel("player") or 0,
		ns.db.givers.gray and 1 or 0, ns.db.givers.red and 1 or 0 }, ":")
	local now = GetTime()
	if near.key ~= key or not near.points or now - near.at > NEAR_TTL then
		local offered = {}
		for _, o in ipairs(ns.Quests.offers or {}) do
			if o.questID then offered[o.questID] = true end
		end
		near.points, near.key, near.at = self:MapPoints(zone, offered), key, now
	end
	local out = {}
	for _, k in ipairs(near.points) do
		local d = ns.Nav.Distance(k.q.m, k.q.x, k.q.y)
		if d and d <= yards then
			out[#out + 1] = { dist = d, qid = k.qid, q = k.q, m = k.q.m, x = k.q.x, y = k.q.y,
				status = k.status, sub = k.sub, src = k.src }
		end
	end
	table.sort(out, function(a, b) return a.dist < b.dist end)
	for i = #out, (cap or 12) + 1, -1 do out[i] = nil end
	return out
end

---------------------------------------------------------------------------
-- Export / import / party sharing
--
-- One text string with the quest starts this account knows, so you can hand them to a friend
-- or send them back to us to be built into the addon for everybody. It carries quests and
-- places only: no character names, no realm, nothing about you.
--
-- NQQ1~<client build>~<addon version>~record~record...   with records:
--   <questID>^<title>^<level>^<map>^<x>^<y>^<factions>^<firsthand>
--
-- <firsthand> is 1 when your own client saw the place and empty when another player passed it
-- on. Without it a build would count a relayed copy of one report as a second, independent
-- one, and read agreement into data that only ever had a single source.
--
-- The class list is deliberately left out. In your own database it records which of your
-- characters have seen a quest, which says nothing about who can take it, so merging it
-- across people would invent restrictions that aren't real.
---------------------------------------------------------------------------
local SEP, REC = "^", "~"

local function Field(v)
	if v == nil then return "" end
	v = tostring(v)
	if ns.IsSecret(v) then return "" end
	return (v:gsub("[%^~\r\n|]", " "):gsub("%s+$", ""))
end

local function Split(text)
	local f = {}
	for part in (text .. SEP):gmatch("(.-)%" .. SEP) do f[#f + 1] = part end
	return f
end

local function Build()
	return (ns.Starts and ns.Starts.build) or (GetBuildInfo and select(1, GetBuildInfo())) or "?"
end

-- Only quests with a place, since a title on its own helps nobody find anything.
function D:Export()
	local out = { "NQQ1", Field(Build()), Field(ns.version or "?") }
	local n, bare = 0, 0
	for qid, q in self:Each() do
		-- Nothing from QuestieDB is ours to pass on. A quest only it knows is left
		-- out, and one you know by name goes out exactly as NeverQuest itself has it.
		if q.lib then q = self:Own(qid) or {} end
		if q.m and q.x and q.y and q.t and not q.lib then
			out[#out + 1] = string.format("%d%s%s%s%s%s%d%s%.4f%s%.4f%s%s%s%s%s%s", qid, SEP, Field(q.t), SEP,
				q.l and tostring(q.l) or "", SEP, q.m, SEP, q.x, SEP, q.y, SEP, Field(q.f),
				SEP, q.o == 2 and "1" or "", SEP, q.zm and tostring(q.zm) or "")
			n = n + 1
		elseif q.t then
			-- Known by name only (the harvest): title, level and zone, with the place left
			-- empty. Older versions reading this skip the record, which is right for them.
			out[#out + 1] = table.concat({ tostring(qid), Field(q.t), q.l and tostring(q.l) or "", "", "", "",
				Field(q.f), "1", q.zm and tostring(q.zm) or "" }, SEP)
			bare = bare + 1
		end
	end
	-- Where QuestieDB's data turned out to be wrong for WoW Forever, so it can be passed on to
	-- the Questie team. Older versions skip these records (they don't start with a number).
	local fixes = ns.Fixes and ns.Fixes:ExportRecords() or {}
	for _, r in ipairs(fixes) do out[#out + 1] = r end
	return table.concat(out, REC), n, bare, #fixes
end

function D:Import(text)
	if type(text) ~= "string" then return nil end
	text = text:gsub("[\r\n\t]", "")
	if text:sub(1, 4) ~= "NQQ1" then
		ns.Print(TR["that isn't NeverQuest quest start data (it starts with NQQ1~)."])
		return nil
	end
	local added, updated, skipped, at = 0, 0, 0, 0
	for record in text:gmatch("[^" .. REC .. "]+") do
		at = at + 1
		-- Corrections (X...) are for building the addon; somebody else's are not applied here.
		if at > 3 and record:sub(1, 1) ~= "X" then  -- 1 the tag, 2 the client build, 3 the addon version
			local f = Split(record)
			local qid = tonumber(f[1])
			local m, x, y = tonumber(f[4]), tonumber(f[5]), tonumber(f[6])
			local had = qid and Store().q[qid]
			if qid and f[2] ~= "" and m and x and y then
				local q = self:Add(qid, f[2], tonumber(f[3]), m, x, y, "them")
				if q then
					-- Which factions can take it fills a gap and nothing more: what your own
					-- characters have seen is never rewritten by somebody's file.
					if not q.f and f[7] and #f[7] <= 3 and f[7]:match("^[AHN]+$") then q.f = f[7] end
					if had then updated = updated + 1 else added = added + 1 end
				else
					skipped = skipped + 1
				end
			else
				skipped = skipped + 1
			end
		end
	end
	ns.Print(ns.Lf("quest starts imported: %d new, %d updated%s.", added, updated,
		skipped > 0 and (", " .. ns.Lf("%d skipped", skipped)) or ""))
	ns:SendMessage("MAP_OFFERS_UPDATED")
	ns:SendMessage("QUESTDB_UPDATED")
	return true
end

-- Party sharing: one start at a time, rate limited, only places you learned yourself.
local tokens, lastRefill = 5, 0

local function Record(qid, q)
	return "Q" .. table.concat({ qid, Field(q.t), q.l or "",
		q.m, string.format("%.4f", q.x), string.format("%.4f", q.y) }, SEP)
end

function D:Share(qid, q)
	local cfg = ns.db.questdb
	if not (cfg.share or cfg.guild) or not ns.Party then return end
	if not (q and q.m and q.x and q.t) or q.lib then return end   -- a borrowed place is not ours to pass on
	local now = GetTime()
	tokens = math.min(5, tokens + (now - lastRefill) * 0.5)
	lastRefill = now
	if tokens < 1 then return end
	local where = (cfg.share and cfg.guild and "both") or (cfg.guild and "guild") or "party"
	if ns.Party:SendRaw(Record(qid, q), where) then tokens = tokens - 1 end
end

function D:FromParty(sender, body, via)
	local cfg = ns.db.questdb
	if via == "guild" then
		if not cfg.guild then return end
	elseif not cfg.share then
		return
	end
	if type(body) ~= "string" then return end
	local f = Split(body)
	local qid, m, x, y = tonumber(f[1]), tonumber(f[4]), tonumber(f[5]), tonumber(f[6])
	if not qid or f[2] == "" or not m or not x or not y then return end
	if x <= 0 or x > 1 or y <= 0 or y > 1 then return end
	if self:Add(qid, f[2], tonumber(f[3]), m, x, y, "them", sender) then
		self.fromOthers = (self.fromOthers or 0) + 1
		ns.Debounce("questdb:partydraw", 2, function()
			ns:SendMessage("MAP_OFFERS_UPDATED")
		end)
	end
end

---------------------------------------------------------------------------
-- Asking the guild
--
-- A new character knows nothing, and its guildmates between them know most of the world. One
-- request gets a bounded answer from each of a few of them: their best backed starts, spread
-- over a few seconds so nobody's chat is flooded, and nothing is sent twice within the hour.
---------------------------------------------------------------------------
local ASK_COOLDOWN = 600      -- seconds before you may ask again
local ANSWER_COOLDOWN = 300   -- seconds before you answer another request
local ANSWER_CAP = 120        -- most starts one answer carries
local MSG_ROOM = 200          -- characters to fill before starting a new line
-- The game lets an addon send a short burst and then about one message a second, and silently
-- drops the rest. So an answer starts briskly and then settles to a pace the game accepts, and
-- a line the game refuses is sent again rather than lost.
local ANSWER_QUICK = 5        -- lines sent at the quick pace
local ANSWER_GAP = 0.4        -- seconds between those
local ANSWER_STEADY = 1.1     -- seconds between the rest
local ANSWER_RETRY = 2.5      -- wait after a refused line
local ANSWER_TRIES = 6        -- refusals in a row before giving up
local ENOUGH_ANSWERS = 3      -- others already answering: yours would only add traffic
local ASK_WINDOW = 120        -- seconds an ask of yours is still "being answered"

function D:Ask()
	if not ns.db.questdb.guild then return false, "guild sharing is off. /nq db guild turns it on." end
	if not ns.Party or not ns.Party:GuildActive() then return false, "you aren't in a guild." end
	local now = GetTime()
	if self.askedAt and now - self.askedAt < ASK_COOLDOWN then
		return false, ns.Lf("already asked. Try again in %d seconds.", math.ceil(ASK_COOLDOWN - (now - self.askedAt)))
	end
	self.askedAt = now
	self.fromAsk = 0
	ns.Party:SendRaw("R", "guild")
	return true
end

-- Someone asked. Answer with the starts we are most sure of, in a few lines.
function D:OnAsked(sender)
	if not ns.db.questdb.guild or not ns.Party then return end
	local now = GetTime()
	-- Who else answers this request is counted from here (see FromBatch).
	local ask = { at = now, n = 0, who = {} }
	self.heardAsk = ask
	if self.answeredAt and now - self.answeredAt < ANSWER_COOLDOWN then return end
	self.answeredAt = now
	local picks, base = {}, Base()
	for qid, q in self:Each() do
		-- No point sending back the shipped file: they have the same one.
		local b = base[qid]
		local same = b and b.m == q.m and b.x == q.x and b.y == q.y
		if q.m and q.x and q.y and q.t and not same and not q.lib then
			picks[#picks + 1] = { qid = qid, q = q, rank = (q.o == 2 and 100 or (q.n or 1)) }
		end
	end
	if #picks == 0 then return end
	table.sort(picks, function(a, b)
		if a.rank ~= b.rank then return a.rank > b.rank end
		return a.qid < b.qid
	end)
	while #picks > ANSWER_CAP do table.remove(picks) end
	-- Pack into lines, then send them spread out so one answer isn't a wall of traffic.
	local lines, cur = {}, {}
	local len = 0
	for _, p in ipairs(picks) do
		local rec = table.concat({ p.qid, Field(p.q.t), p.q.l or "", p.q.m,
			string.format("%.4f", p.q.x), string.format("%.4f", p.q.y) }, SEP)
		if len + #rec + 1 > MSG_ROOM and #cur > 0 then
			lines[#lines + 1] = table.concat(cur, REC)
			cur, len = {}, 0
		end
		cur[#cur + 1] = rec
		len = len + #rec + 1
	end
	if #cur > 0 then lines[#lines + 1] = table.concat(cur, REC) end
	local i, tries = 1, 0
	local function nextLine()
		if not lines[i] or not ns.db.questdb.guild then return end
		if ns.Party:SendRaw("B" .. lines[i], "guild") then
			i, tries = i + 1, 0
			ns.After(i <= ANSWER_QUICK and ANSWER_GAP or ANSWER_STEADY, nextLine)
		else
			tries = tries + 1
			if tries < ANSWER_TRIES then ns.After(ANSWER_RETRY, nextLine) end
		end
	end
	-- Everybody with the addon hears the same request. Waiting a random moment spreads the
	-- answers out, and whoever finds that a few guildmates got there first says nothing: the
	-- asker already has plenty coming, and you stay free to answer the next one.
	ns.After(1 + math.random() * 4, function()
		if ask.n >= ENOUGH_ANSWERS then
			if D.answeredAt == now then D.answeredAt = nil end
			return
		end
		nextLine()
	end)
end

-- A batch answering a request: the same records, several to a line.
function D:FromBatch(sender, body)
	if not ns.db.questdb.guild or type(body) ~= "string" then return end
	local ask = self.heardAsk
	if ask and sender and not ask.who[sender] and GetTime() - ask.at < 30 then
		ask.who[sender] = true
		ask.n = ask.n + 1
	end
	local got = 0
	for record in body:gmatch("[^" .. REC .. "]+") do
		local f = Split(record)
		local qid, m, x, y = tonumber(f[1]), tonumber(f[4]), tonumber(f[5]), tonumber(f[6])
		if qid and f[2] ~= "" and m and x and y and x > 0 and x <= 1 and y > 0 and y <= 1 then
			if self:Add(qid, f[2], tonumber(f[3]), m, x, y, "them", sender) then got = got + 1 end
		end
	end
	if got > 0 then
		-- Counted apart from the ones that drift in passively, so an answer to /nq db ask
		-- reports what the ask actually brought and not everything since you logged in. An
		-- answer to somebody else's ask is learned from just the same, without a word in chat.
		if self.askedAt and GetTime() - self.askedAt < ASK_WINDOW then
			self.fromAsk = (self.fromAsk or 0) + got
		else
			self.fromOthers = (self.fromOthers or 0) + got
		end
		ns.Debounce("questdb:guilddraw", 3, function()
			ns:SendMessage("MAP_OFFERS_UPDATED")
			ns:SendMessage("QUESTDB_UPDATED")
			if (D.fromAsk or 0) > 0 then
				ns.Print(ns.Lf("%d quest starts from your guild. %d quests known in all.",
					D.fromAsk, D:Count()))
				D.fromAsk = 0
			end
		end)
	end
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------
local function PrintZone(zoneMap, full)
	local name = ns.Nav.MapName(zoneMap)
	local n, c, list = D:ZoneSummary(zoneMap)
	if n == 0 then
		ns.Print(ns.Lf("%s: no quests known here yet.", name) .. (D.scanning and (" " .. TR["The scan is still running."]) or ""))
		return
	end
	ns.Print(ns.Lf("%s: %d known quests. %d done, %d in your log, %d available, %d for later levels%s.", name, n,
		c.done, c.log, c.available, c.later, c.other > 0 and ns.Lf(", %d seen by other characters", c.other) or ""))
	if full then
		local shown = 0
		for _, r in ipairs(list) do
			local st = D:Status(r.qid, r.q)
			if st ~= "done" and st ~= "faction" then
				DEFAULT_CHAT_FRAME:AddMessage("   " .. D:Line(r.qid, r.q))
				shown = shown + 1
				if shown >= 15 then break end
			end
		end
	end
end

ns:AddSlash("db", function(arg)
	arg = (arg or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local cmd, rest = arg:match("^(%S+)%s*(.*)$")
	cmd = (cmd or ""):lower()
	if cmd == "" then
		local m = ns.Quests.offerMap
		if m then PrintZone(m, true) end
		local shipped = D:ShippedCount()
		ns.Print(ns.Lf("database: %d quests from %d zones%s%s. /nq db <name> searches it, /nq db way <id> points the arrow.",
			D:Count(), (function() local n = 0 for _ in pairs(Store().scan) do n = n + 1 end return n end)(),
			shipped > 0 and ns.Lf(", %d of them shipped with the addon", shipped) or "",
			D.scanning and ns.Lf(" (scanning, %d zones to go)", #D.queue) or ""))
		if #D.loads > 0 then
			ns.Print(ns.Lf("asking the game about %d more quests from your chains.", #D.loads))
		end
	elseif cmd == "zone" then
		local m = rest ~= "" and ns.Nav.FindZone(rest) or ns.Quests.offerMap
		if not m then ns.Print(ns.Lf("no zone called %s.", rest)) return end
		PrintZone(ns.Nav.GetZoneMap(m) or m, true)
	elseif cmd == "probe" then
		local qid = tonumber(rest)
		if not qid or qid <= 0 then ns.Print(TR["/nq db probe <quest number>: shows everything the game will say about that quest."]) return end
		ns.Print(ns.Lf("asking the game about quest %s...", qid))
		D:Probe(qid)
	elseif cmd == "harvest" then
		local a, b = rest:match("^(%d+)%s*(%d*)$")
		if rest == "stop" then
			local run = D:StopHarvest()
			ns.Print(run and TR["harvest stopped. /nq db harvest carries on from where it got to."] or TR["no harvest running."])
		elseif D.harvesting and D.harvesting.list then
			ns.Print(ns.Lf("harvest running: %d of %d quests asked about, %d with a starting place so far. /nq db harvest stop ends it.",
				(D:HarvestState().li or 1) - 1, D.harvesting.to, D.harvestPlaced or 0))
		elseif D.harvesting then
			ns.Print(ns.Lf("harvest running: at quest number %d of %d, %d new quests so far. /nq db harvest stop ends it.",
				D:HarvestState().next - 1, D.harvesting.to, D.harvesting.found))
		elseif rest ~= "" and not a then
			ns.Print(TR["/nq db harvest [from] [to] | stop. With no numbers it carries on from where it last got to."])
		elseif D:StartHarvest(tonumber(a), tonumber(b)) and D.harvesting and D.harvesting.list then
			local left = math.max(0, D.harvesting.to - (D:HarvestState().li or 1) + 1)
			ns.Print(ns.Lf("asking the game about %d quests in the background, about %d minutes. For each it records the name, level and zone, and the starting place if the game will give one. It pauses in combat and remembers where it got to. /nq db harvest shows progress.",
				left, math.ceil(left / HARVEST_BATCH * (HARVEST_READ + HARVEST_GAP) / 60)))
		elseif D.harvesting then
			local st, run = D:HarvestState(), D.harvesting
			local left = math.max(0, run.to - st.next + 1)
			ns.Print(ns.Lf("harvesting quest numbers %d to %d in the background, about %d minutes. It asks the game for each quest's name, level and zone, pauses in combat, and remembers where it got to if you log out. /nq db harvest shows progress.",
				st.next, run.to, math.ceil(left / HARVEST_BATCH * (HARVEST_READ + HARVEST_GAP) / 60)))
		end
	elseif cmd == "scan" then
		if D.scanning then ns.Print(ns.Lf("already scanning, %d zones to go.", #D.queue)) return end
		D.manual = true
		D:StartScan(true)
		ns.Print(ns.Lf("scanning %d zones in the background (about %d seconds).", D.total or 0, (D.total or 0) * SCAN_GAP))
	elseif cmd == "way" or cmd == "go" then
		local qid = tonumber(rest)
		local q = qid and D:Get(qid)
		if not q or not q.m then ns.Print(ns.Lf("no known spot for quest %s. /nq db <name> shows quest IDs.", rest ~= "" and rest or "?")) return end
		ns.Nav:AddUser(q.m, q.x, q.y, ns.Lf("Pick up: %s", q.t or ns.Lf("Quest %s", qid)))
	elseif cmd == "map" then
		ns.db.questdb.worldmap = not ns.db.questdb.worldmap
		ns.Print(ns.db.questdb.worldmap and TR["known quests on the world map on."] or TR["known quests on the world map off."])
		D:ClearNearby()
		ns:SendMessage("MAP_OFFERS_UPDATED")
	elseif cmd == "sources" then
		ns.db.pins.sources = not ns.db.pins.sources
		ns.Print(ns.db.pins.sources and TR["where each known quest's place came from, in its map tooltip: shown."] or TR["where each known quest's place came from, in its map tooltip: hidden."])
	elseif cmd == "minimap" then
		ns.db.questdb.minimap = not ns.db.questdb.minimap
		ns.Print(ns.db.questdb.minimap and TR["known quests on the minimap on."] or TR["known quests on the minimap off."])
		D:ClearNearby()
		ns:SendMessage("MAP_OFFERS_UPDATED")
	elseif cmd == "bundled" then
		local want = rest:lower()
		if want == "on" or want == "off" then D:SetBundled(want == "on") end
		ns.Print(not D:Bundled()
			and TR["building your own quest database: NeverQuest goes by what your characters have seen, what it shipped of its own, and what other NeverQuest players passed on, and doesn't read QuestieDB. /nq db bundled on uses QuestieDB again."]
			or (ns.Library and ns.Library:Get())
			and TR["using QuestieDB, the Questie team's quest database, to fill in what NeverQuest hasn't seen yet. /nq db bundled off builds your own database instead."]
			or TR["set to use QuestieDB, but it isn't installed or can't be read. The CurseForge app installs it with NeverQuest; /nq lib says more."])
	elseif cmd == "fixes" or cmd == "fix" then
		if ns.Fixes then ns.Fixes:Command(rest) end
	elseif cmd == "export" then
		local text, n, bare, fixes = D:Export()
		-- Whether or not there's anything to export yet, outstanding work is the thing you
		-- need told: it's the reason an export would be short, and the reason to wait.
		local busy
		if D.scanning or #D.loads > 0 then
			busy = ns.Lf("|cffff9933still working|r: %s%s%s.",
				D.scanning and ns.Lf("%d zones to scan", #D.queue) or "",
				(D.scanning and #D.loads > 0) and ", " or "",
				#D.loads > 0 and ns.Lf("%d quests to ask about", #D.loads) or "")
		end
		if n + (bare or 0) + (fixes or 0) == 0 then
			ns.Print((busy and (busy .. " ") or "")
				.. TR["no quest starts with a place to export yet."] .. (busy and "" or (" " .. TR["/nq db scan fills the database in."])))
			return
		end
		if busy then
			ns.Print(busy .. " " .. TR["Your export will be short of what it could be, so it's worth waiting."])
		end
		ns.UI:ShowIO("export", text, TR["Export quest starts"],
			ns.Lf("%d quest starts", n) .. ((bare or 0) > 0 and (", " .. ns.Lf("and %d more quests known by name and level only", bare)) or "")
				.. ((fixes or 0) > 0 and (", " .. ns.Lf("plus %d places where QuestieDB's data was wrong", fixes)) or "")
				.. ". " .. TR["Press Ctrl+C to copy. Quests and places only: no character or realm names."])
	elseif cmd == "import" then
		ns.UI:ShowIO("import", rest ~= "" and rest or "", TR["Import quest starts"],
			TR["Paste quest start data (it begins with NQQ1~) and press Import."], function(t) return D:Import(t) end)
	elseif cmd == "ready" or cmd == "status" then
		if D.scanning then
			ns.Print(ns.Lf("zone scan running: %d of %d zones to go (about %d seconds).",
				#D.queue, D.total or 0, #D.queue * SCAN_GAP))
		elseif #D.loads > 0 then
			ns.Print(ns.Lf("asking the game about %d more quests from your chains (about %d seconds).",
				#D.loads, math.ceil(#D.loads / LOAD_BATCH * (LOAD_READ + LOAD_GAP))))
		else
			local _, n = D:Export()
			ns.Print(ns.Lf("nothing running. %d quests known, %d of them with a place to put on the map.",
				D:Count(), n))
		end
	elseif cmd == "ask" then
		local ok, why = D:Ask()
		ns.Print(ok and TR["asked your guild for quest starts. Answers arrive over the next few seconds."]
			or ns.Lf("can't ask: %s", why or "?"))
	elseif cmd == "guild" then
		ns.db.questdb.guild = not ns.db.questdb.guild
		ns.Print(ns.db.questdb.guild and TR["sharing quest starts with your guild on."] or TR["sharing quest starts with your guild off."])
	elseif cmd == "share" then
		ns.db.questdb.share = not ns.db.questdb.share
		ns.Print(ns.db.questdb.share and TR["sharing quest starts with your party on."] or TR["sharing quest starts with your party off."])
	else
		local found, total = D:Search(arg, 8)
		if #found == 0 then ns.Print(ns.Lf("no known quest matches \"%s\".", arg)) return end
		ns.Print(ns.Pl(total, "%d match", "%d matches", total) .. (total > #found and (", " .. ns.Lf("first %d", #found)) or "") .. ":")
		for _, r in ipairs(found) do DEFAULT_CHAT_FRAME:AddMessage("   " .. D:Line(r.qid, r.q)) end
		if #found == 1 and found[1].q.m and found[1].q.x then
			DEFAULT_CHAT_FRAME:AddMessage("   " .. ns.Lf("/nq db way %s points the arrow there.", found[1].qid))
		end
	end
end, "/nq db [name|zone <zone>|way <id>|scan|ready|ask|guild|share|map|minimap|bundled|fixes|export|import] - the quest database: search it, list a zone, point the arrow, check whether it's finished, ask your guild for theirs")

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns:RegisterMessage("QUESTS_UPDATED", function()
	ns.Debounce("questdb:log", 5, function() D:RecordLog() end)
end)

ns:RegisterEvent("QUEST_ACCEPTED", function()
	ns.Debounce("questdb:log", 2, function() D:RecordLog() end)
end)

ns:RegisterEvent("PLAYER_LEVEL_UP", function()
	-- New quests open up: look again once the level-up settles.
	ns.After(20, function() D:StartScan() end)
end)

ns:RegisterEvent("PLAYER_ENTERING_WORLD", function()
	if D.started then return end
	D.started = true
	ns.After(30, function() D:StartScan() end)
end)
