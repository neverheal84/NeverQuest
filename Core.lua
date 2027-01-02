-- NeverQuest: leveling guide, waypoint arrow, quest planner and XP tracker for WoW Forever.
-- Core: saved variables, event/message dispatch, shared helpers, slash commands.

local ADDON, ns = ...
local TR = ns.L
_G.NeverQuest = ns

ns.name = ADDON
ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "1.0.0"
-- The code's own version (tools/package.sh --bump keeps it the same as the TOCs'). WoW reads an
-- addon's TOC, its list of files, only when the game starts: updated while the game runs (the
-- CurseForge app does that) and /reloaded, the new code loads but not files it added, and the TOC
-- still says the old version. CheckBuild says so.
ns.BUILD = "1.36.0"
ns.AUTHOR = "NeverHeal84"
ns.DISCORD = "https://discord.gg/mmCB2teWvf"   -- never-expiring invite; bug reports, help and suggestions
ns.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
ns.LOGO = ns.MEDIA .. "Logo"   -- 256x256 TGA
ns.ICON = ns.MEDIA .. "Icon"   -- 64x64 TGA

local DEFAULTS = {
	language = "auto",   -- NeverQuest's own text: "auto" (the game's language) or enUS, deDE, frFR, esES, ruRU
	hud    = { shown = true, locked = false, scale = 1, showRested = true, showRate = true, showToLevel = true, showFooter = true },
	arrow  = { shown = true, locked = false, arrival = 10, alwaysShow = false, scale = 1, compact = false,
	           size = 54, showETA = true, showThen = true, sound = true, corpse = true },
	window = { tab = "guide", journalView = "history", classView = "class", questsView = "log", scale = 1,
	           tips = "line" },  -- hover tooltips: off | line (one line) | full; w, h: the size you dragged it to
	style  = { font = "default", textScale = 1, outline = "", shadow = true },
	tracker = { shown = true, blizzard = "hide", hideFrame = true, locked = false, scale = 1, width = 270, maxHeight = 520, bgAlpha = 0.45,
	            sort = "priority", groupByZone = true, currentZoneFirst = true, collapseOther = false, collapsed = false,
	            showObjectives = true, hideDoneObjectives = false, finishedFirst = true, showNumbers = true,
	            showLevel = true, showDistance = true, showChains = true, showParty = true, showGray = true, maxQuests = 35,
	            partyView = true, partyCollapsed = false },
	drops  = { shown = false, locked = false, scale = 1, width = 250, maxHeight = 420, bgAlpha = 0.45,
	           collapsed = false, showSource = true, sort = "progress" },  -- sort: progress | remaining | distance
	auto   = { accept = true, acceptOnly = "all", turnin = true, gossip = true, skipGray = true, skipRepeatable = true, reward = "suggest",  -- reward: suggest | upgrade | value | off
	           inviteFrom = "off", inviteSend = false, inviteWord = "inv" },  -- group invites: off | known | anyone
	loot   = { auto = true, junk = true, junkReport = true, repair = true, repairGuild = false },  -- auto loot; sell grays; repair at vendors
	upkeep = { logFull = true, supplies = true, foodMin = 10, ammoMin = 200, bags = true, bagsMin = 3,
	           rested = true, sessionAtLogout = false, upgrades = true, training = true },
	travel = { flightPaths = true, hearth = true, hearthButton = true, hearthMinYards = 1500, setHearth = true },
	explore = { mode = "off", pins = true },   -- (1.32) Explore.lua: areas to discover; mode: off | way | zone
	questdb = { scan = true, notify = false, worldmap = true, minimap = true, ahead = 3, grayBelow = 6, share = true, deep = true, guild = true,
	           bundled = true, fixes = true },  -- bundled: read QuestieDB (true) or build your own (false); fixes: note where QuestieDB is wrong
	darkmoon = { remind = true, need = {} },  -- (1.29.2) Darkmoon.lua: the login reminder; need: how many each Faire quest takes, from its quest window; seen: where the Faire was seen
	compat = { questie = true, questieNoted = false },   -- hide our quest giver and spawn pins while Questie runs
	updates = { enabled = true },   -- Updates.lua: say in chat when someone's NeverQuest is newer; newest: the newest seen
	alerts = { complete = true, sound = true, trackTurnin = false },
	announce = { enabled = true, objectives = true, quests = true, turnins = false, attunements = true,
	             raid = false, sharedOnly = false, links = true, tag = true },
	guide  = { autoTrack = true, showGray = false, nearbyYards = 200, maxOffers = 4,
	           profile = true, milestones = true, dungeonTips = true,
	           dungeonQuests = true, dungeonSkip = {}, dungeonKeys = true, dungeonWait = true,   -- Dungeons.lua: gather dungeon quests and pre-quests; dungeons left out
	           bankScan = true,   -- Bank.lua: remember your bank and use what's in it for your quests
	           bagFreePct = 15,   -- Upkeep.lua/Planner.lua: below this share of free bag space, quests holding items are handed in sooner (0 = off)
	           levelsAbove = 3,   -- (1.32.2) Planner.lua: quests up to this many levels above you go into the guide and the route (0-8)
	           style = "optimized", planner = true, chains = true, planPickups = true, showPredicted = true, routeSummary = true, learnPace = true, walk = true,
	           nearbyFirst = true, zoneAdvice = true, outleveledTip = true, restedTip = true,
	           partyInSteps = true, xpInSteps = true, viaInSteps = true, attunements = true, attuneAt = 50,
	           classTab = true, profQuests = true, profMine = true,
	           smartZones = true, dropAdvice = true, completionist = true, missedList = true },  -- Advisor.lua
	nav    = { mapCoords = true, nativeWaypoint = true, adoptMapPins = true, paths = true, flights = true, mesh = true, jumps = true },
	pins   = { minimap = true, mmGivers = true, mmQuests = true, mmWaypoints = true, mmLine = false, pathLine = true, sources = false,
	           worldmap = true, route = true, routeLine = true, routeTurnins = false, lineWidth = 3, routeSteps = 5, altClick = true, mmScale = 0.6, wmScale = 1 },
	buttons = { items = true, target = false, locked = false, scale = 1 },  -- target: the TARGET pill (off by default; its key binding works either way)
	party  = { enabled = true, catchUp = true, groupLevel = true, regroup = true, shareTips = true, autoShare = false,
	           probe = true, alerts = true, alertSound = true, mapHelp = true },
	tooltips = { units = true, items = true, party = true, npcs = true },   -- quest lines on mob and item tooltips
	plates = { enabled = true, count = true, skull = true, npcs = true, scale = 1, side = "left" },   -- quest icons on nameplates (drawn by us; not raid markers)
	flightTimes = {},   -- seconds each flight took, learned from your own flights
	flightCalib = { yd = 0, s = 0 },  -- straight-line yards and seconds of your timed flights, for estimating the rest
	minimapButton = { shown = true, locked = false, angle = 210 },
	givers = { worldmap = true, otherZones = true, gray = false, red = false, dailies = true, levels = true, turnins = false },
	spawns = { learn = true, nameplates = true, rares = true, share = true, worldmap = true, minimap = true, library = true, dotSize = 1,
	           showAll = false, aim = true, markClick = true, levelFilter = true, levelBand = 8 },
	spawnData = { npcs = {}, objs = {}, marks = {}, rares = {} },  -- learned spots and your marks, all characters
	dungeonLearned = {}, dungeonChecked = {},   -- Dungeons.lua: quests known to belong to a dungeon, and quests already asked about
	questDB = { q = {}, scan = {}, chars = {}, fix = {} },  -- quests the game has shown any of your characters (QuestDB.lua); fix: Fixes.lua
	guides = {},       -- recorded or imported guides, shared by all characters
	setupDone = false, setupHinted = false,  -- setup wizard finished or skipped; one-time hint about it shown
	positions = {},    -- saved frame positions
	npcs = { giver = {}, turnin = {}, giverAt = {}, turninAt = {} },  -- NPC names and spots learned from your own quest dialogs
	chains = { next = {}, prev = {} },   -- quest follow-ups seen right after a turn-in
	bestLevels = {},   -- [level] = { time = seconds, who = "Name" } fastest level across your characters
	errors = {},       -- recent errors for /nq report
	migrated = {},     -- one-time changes to older saved settings
	debug = false,
	quietLogin = false,
}

local CHAR_DEFAULTS = {
	waypoints = {},                          -- user waypoint queue
	script = { name = nil, step = 1, flags = {} },  -- loaded scripted guide
	recorder = { active = false, steps = {} },
	levels = {},                             -- [level] = { time = seconds, quest = xp, kill = xp }
	journal = {},                            -- turned-in quests, newest last
	milestones = {},                         -- plan milestones ticked off
	classQuests = {},                        -- class quest checklist rows ticked off
	profQuests = {},                         -- profession quest rows ticked off
	trainedLevel = 0,                        -- level at your last class trainer visit
	trackerHidden = {},                      -- quests hidden from the NeverQuest tracker
	trackerPinned = {},                      -- quests pinned to its top
	trackerZones = {},                       -- [zone] = true collapsed / false expanded
	logSeen = {},                            -- (1.29.2) [quest] = { t, l, z } quests last seen in your log, for when a header hides them
	trackerUntracked = {},                   -- quests NeverQuest untracked in Blizzard's list, to give back
	cvarBackup = {},                         -- the player's own auto-watch settings, to hand back when we stop hiding
	attune = {},                             -- [attunement] = { follow, turned, ticks, unticks }
	hearth = false,                          -- { name, m, x, y, zone } where you bound your hearthstone
	skipped = {},                            -- [quest] = { at, t, l, m } quests you skipped (Advisor.lua)
	dropped = {},                            -- [quest] = { at, t, l, m } quests you abandoned
	snoozed = {},                            -- (1.36.0) [quest] = { till, m } quests set aside with Not now (Advisor.lua)
	wanted = {},                             -- (1.36.0) [quest] = true quests you put on the route yourself (Why.lua)
	goBack = {},                             -- [quest] = true quests from the missed list you're going back for
	visited = {},                            -- [zone map] = highest level you quested there at
	missedHidden = {},                       -- [quest] = true taken off the missed list
	pace = {},                               -- what Pace.lua has learned: seconds per kill/item/object, XP per kill, kills per item
	mountSpeed = false,                      -- yards a second on your mount, once you've ridden it
	explored = {},                           -- (1.32) [area id] = true areas NeverQuest saw you stand in (Explore.lua)
}

local function Merge(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			Merge(dst[k], v)
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
	return dst
end

---------------------------------------------------------------------------
-- Events and internal messages
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local eventHandlers, messageHandlers = {}, {}

---------------------------------------------------------------------------
-- Error safety: every handler runs protected; errors are logged for /nq report and
-- still passed to the game's error handler (BugSack shows them).
---------------------------------------------------------------------------
ns.paused = {}
local pendingErrors = {}

local function RecordError(where, err, stack)
	local entry = { msg = tostring(err), where = where, stack = stack, version = ns.version }
	local list = ns.db and ns.db.errors
	if not list then
		table.insert(pendingErrors, entry)
		return
	end
	for _, e in ipairs(list) do
		if e.msg == entry.msg then
			e.count, e.last = (e.count or 1) + 1, time()
			return
		end
	end
	entry.count, entry.first, entry.last = 1, time(), time()
	table.insert(list, entry)
	while #list > 30 do table.remove(list, 1) end
end

local function Trace(err)
	return { err = err, stack = debugstack and debugstack(2, 8, 0) or nil }
end

-- The game's xpcall hands extra arguments on to the function; plain Lua 5.1's drops them.
-- Where it does, a protected call costs no memory at all, which matters because every event
-- and every frame of every OnUpdate handler comes through here.
local XPCALL_ARGS = select(2, xpcall(function(a) return a end, function() end, true)) == true

-- Runs fn(...) protected. Returns true when it worked.
function ns.Call(where, fn, ...)
	local ok, res
	if XPCALL_ARGS then
		ok, res = xpcall(fn, Trace, ...)
	else
		local n, args = select("#", ...), { ... }
		ok, res = xpcall(function() return fn(unpack(args, 1, n)) end, Trace)
	end
	if not ok then
		local err = type(res) == "table" and res.err or res
		RecordError(where, err, type(res) == "table" and res.stack or nil)
		local handler = geterrorhandler and geterrorhandler()
		if handler then handler(err) end
	end
	return ok
end

-- For code that runs over and over (OnUpdate, tickers): after 3 errors within a minute the
-- feature pauses instead of flooding errors, and says so once.
function ns.Guard(name, fn)
	local fails, since, paused = 0, 0, false
	return function(...)
		if paused then return end
		if not ns.Call(name, fn, ...) then
			local now = GetTime()
			if now - since > 60 then fails, since = 0, now end
			fails = fails + 1
			if fails >= 3 then
				paused = true
				ns.paused[name] = true
				ns.Print(ns.Lf("%s hit repeated errors and was paused. /nq report shows details; /reload resumes it.", name))
			end
		end
	end
end

-- C_Timer.After with protection.
function ns.After(delay, fn)
	C_Timer.After(delay, function() ns.Call("timer", fn) end)
end

-- C_Timer.NewTicker with protection and pausing.
function ns.Ticker(interval, name, fn)
	return C_Timer.NewTicker(interval, ns.Guard(name, fn))
end

function ns.Debug(msg)
	if ns.db and ns.db.debug then
		DEFAULT_CHAT_FRAME:AddMessage("|cff888888NeverQuest debug:|r " .. tostring(msg))
	end
end

local function Dispatch(where, list, ...)
	if not list then return end
	for i = 1, #list do ns.Call(where, list[i], ...) end
end

-- An event this client doesn't have makes the game's RegisterEvent throw, which would stop the
-- rest of the file that asked from loading. It's noted instead (/nq report lists them), and
-- that handler simply never runs.
ns.unknownEvents = {}
-- Updated while the game was running: the TOC (and so its list of files) is the old one until the
-- game restarts, so say to restart. (1.0.0: no TOC version to compare, as in the test harness.)
function ns.CheckBuild()
	if ns.version == ns.BUILD or ns.version == "1.0.0" then return false end
	ns.After(5, function()
		ns.Print(ns.Lf("NeverQuest was updated to %s while the game was running. Exit the game and start it again so all of it loads: a /reload doesn't load new files.", ns.BUILD))
	end)
	return true
end

function ns:RegisterEvent(event, fn)
	if not eventHandlers[event] then
		eventHandlers[event] = {}
		if not pcall(eventFrame.RegisterEvent, eventFrame, event) then
			ns.unknownEvents[#ns.unknownEvents + 1] = event
		end
	end
	table.insert(eventHandlers[event], fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	Dispatch(event, eventHandlers[event], event, ...)
end)

function ns:RegisterMessage(msg, fn)
	messageHandlers[msg] = messageHandlers[msg] or {}
	table.insert(messageHandlers[msg], fn)
end

function ns:SendMessage(msg, ...)
	Dispatch(msg, messageHandlers[msg], msg, ...)
end

-- Modules add functions here; they run once saved variables are ready.
ns.inits = {}
function ns:OnInit(fn) table.insert(self.inits, fn) end

-- Moving from this addon's old name: when the old addon is still installed, its saved settings
-- are copied over once (account settings once, each character's on its first login), and the
-- old addon is switched off for that character. It may load before or after this one.
local OLD_NAME = "QuestMax"
local function DeepCopy(v)
	if type(v) ~= "table" then return v end
	local t = {}
	for k, x in pairs(v) do t[k] = DeepCopy(x) end
	return t
end

function ns.MigrateFromOldName()
	local oldDB, oldChar = _G[OLD_NAME .. "DB"], _G[OLD_NAME .. "CharDB"]
	local moved = false
	if type(oldDB) == "table" and type(NeverQuestDB) ~= "table" then
		NeverQuestDB = DeepCopy(oldDB)
		moved = true
	end
	if type(oldChar) == "table" and type(NeverQuestCharDB) ~= "table" then
		NeverQuestCharDB = DeepCopy(oldChar)
		moved = true
	end
	local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(OLD_NAME)
	if loaded and C_AddOns.DisableAddOn then
		pcall(C_AddOns.DisableAddOn, OLD_NAME, UnitName("player"))
		ns.oldAddonRunning = true
	end
	ns.migrated = moved
	return moved, loaded
end

-- The old addon loading after this one: its settings arrive now. Copy them into the (still
-- empty) saved tables in place, so every module keeps the same tables; the reload offered at
-- login saves them.
local function CopyInto(dst, src, defaults)
	for k in pairs(dst) do dst[k] = nil end
	for k, v in pairs(DeepCopy(src)) do dst[k] = v end
	Merge(dst, defaults)
end

function ns.LateMigrate()
	local oldDB, oldChar = _G[OLD_NAME .. "DB"], _G[OLD_NAME .. "CharDB"]
	local moved = false
	if ns.freshInstall and type(oldDB) == "table" and type(NeverQuestDB) == "table" then
		CopyInto(NeverQuestDB, oldDB, DEFAULTS)
		ns.freshInstall = false
		moved = true
	end
	if ns.freshChar and type(oldChar) == "table" and type(NeverQuestCharDB) == "table" then
		CopyInto(NeverQuestCharDB, oldChar, CHAR_DEFAULTS)
		ns.freshChar = false
		moved = true
	end
	if C_AddOns and C_AddOns.DisableAddOn then pcall(C_AddOns.DisableAddOn, OLD_NAME, UnitName("player")) end
	ns.oldAddonRunning = true
	ns.migrated = ns.migrated or moved
	return moved
end

ns:RegisterEvent("ADDON_LOADED", function(_, name)
	if name == OLD_NAME and ns.ready then
		ns.LateMigrate()
		return
	end
	if name ~= ADDON then return end
	ns.MigrateFromOldName()
	-- Nothing saved yet: a new install, which gets the setup wizard.
	ns.freshInstall = type(NeverQuestDB) ~= "table" or next(NeverQuestDB) == nil
	ns.freshChar = type(NeverQuestCharDB) ~= "table" or next(NeverQuestCharDB) == nil
	NeverQuestDB = Merge(type(NeverQuestDB) == "table" and NeverQuestDB or {}, DEFAULTS)
	NeverQuestCharDB = Merge(type(NeverQuestCharDB) == "table" and NeverQuestCharDB or {}, CHAR_DEFAULTS)
	ns.db, ns.char = NeverQuestDB, NeverQuestCharDB
	-- Your language choice, before anything builds its windows.
	ns.SetLanguage(ns.db.language)
	if ns.Style and ns.Style.LanguageFonts then ns.Style:LanguageFonts() end
	for _, e in ipairs(pendingErrors) do RecordError(e.where, e.msg, e.stack) end
	wipe(pendingErrors)
	for i, fn in ipairs(ns.inits) do ns.Call("startup " .. i, fn) end
	ns.ready = true
end)

-- Pick NeverQuest's language now (Options, the setup wizard or /nq lang). The guide, tracker,
-- arrow and XP panel switch at once; the settings pages and the main window's tabs after /reload.
function ns.ChooseLanguage(code)
	ns.db.language = code or "auto"
	local now = ns.SetLanguage(ns.db.language)
	if ns.Style and ns.Style.LanguageFonts then ns.Style:LanguageFonts() end
	ns:SendMessage("LANGUAGE_CHANGED", now)
	if ns.Planner then ns.Planner.dirty = true end
	local function Try(fn) pcall(fn) end
	Try(function() ns.Guide:Refresh() end)
	Try(function() ns.Tracker:Refresh() end)
	Try(function() ns.XP:Refresh() end)
	Try(function() ns.Nav:Update() end)
	Try(function() ns.UI:Refresh() end)
	Try(function() ns:SendMessage("STYLE_CHANGED") end)
	ns.Print(ns.Lf("language: %s. /reload switches the settings pages and the main window's tabs too.", ns.LanguageName(now)))
	return now
end

local LANG_ALIASES = { auto = "auto", game = "auto", en = "enUS", english = "enUS", de = "deDE", deutsch = "deDE", german = "deDE",
	fr = "frFR", ["français"] = "frFR", francais = "frFR", french = "frFR", es = "esES", ["español"] = "esES", espanol = "esES",
	spanish = "esES", mx = "esES", pt = "ptBR", br = "ptBR", ptbr = "ptBR", portuguese = "ptBR", portugues = "ptBR", ["português"] = "ptBR",
	ru = "ruRU", russian = "ruRU", ["русский"] = "ruRU" }
local function LanguageSlash(rest)
	local want = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	if want == "" then
		ns.Print(ns.Lf("language: %s (game: %s). /nq lang auto | en | de | fr | es | pt | ru", ns.LanguageName(ns.language), ns.LanguageName(ns.locale)))
		return
	end
	local code = LANG_ALIASES[want] or (ns.localeTables[want] and want) or (want == "enus" and "enUS")
	for k in pairs(ns.localeTables) do if k:lower() == want then code = k end end
	if not code then ns.Print(TR["/nq lang auto | en | de | fr | es | pt | ru"]) return end
	ns.ChooseLanguage(code)
	if ns.Setup and ns.Setup.frame and ns.Setup.frame:IsShown() then ns.Setup:Rebuild() end
end
ns.LanguageSlash = LanguageSlash

-- QuestMax ran alongside this session: say what happened and offer the reload that turns it off.
local function OfferReload()
	local f = CreateFrame("Frame", "NeverQuestMoveDialog", UIParent, "BackdropTemplate")
	f:SetSize(380, 120)
	f:SetPoint("TOP", 0, -160)
	f:SetFrameStrata("DIALOG")
	local T = ns.Theme
	if T then T:Window(f) elseif ns.ApplyBackdrop then ns.ApplyBackdrop(f, 0.95) end
	local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	t:SetPoint("TOPLEFT", 14, -14)
	t:SetPoint("TOPRIGHT", -14, -14)
	t:SetJustifyH("LEFT")
	t:SetText(ns.migrated and TR["QuestMax is now NeverQuest. Your settings, guides and learned spots came over. QuestMax has been switched off for this character; reload once so only NeverQuest runs."]
		or TR["QuestMax is now NeverQuest. QuestMax has been switched off for this character; reload once so only NeverQuest runs."])
	local function Reload() if C_UI and C_UI.Reload then C_UI.Reload() elseif ReloadUI then ReloadUI() end end
	local ok, later
	if T then
		ok = T:Button(f, TR["Reload now"], 120, Reload, "primary")
		later = T:Button(f, TR["Later"], 90, function() f:Hide() end)
	else
		ok = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
		ok:SetSize(120, 22)
		ok:SetText(TR["Reload now"])
		ok:SetScript("OnClick", Reload)
		later = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
		later:SetSize(90, 22)
		later:SetText(TR["Later"])
		later:SetScript("OnClick", function() f:Hide() end)
	end
	ok:SetPoint("BOTTOMLEFT", 14, 12)
	later:SetPoint("BOTTOMRIGHT", -14, 12)
	f:Show()
	return f
end
ns.OfferReload = OfferReload

ns:RegisterEvent("PLAYER_LOGIN", function()
	if ns.oldAddonRunning then
		ns.Print(ns.migrated and TR["QuestMax is now NeverQuest; your settings came over. QuestMax is switched off for this character from your next reload."]
			or TR["QuestMax is now NeverQuest. QuestMax is switched off for this character from your next reload."])
		ns.Call("rename dialog", OfferReload)
	end
	if not ns.db.quietLogin then
		ns.Print(ns.Lf("%s by %s loaded. /nq opens it, /nq help explains everything.", ns.version, ns.AUTHOR)
			.. ((ns.db.questdb.bundled ~= false and ns.Library and ns.Library:Installed()) and (" " .. TR["Quest data by the Questie team (QuestieDB): /nq credits."]) or ""))
	end
	-- Planning by walking distance: off for everyone in 1.28.2 to 1.28.4 while the path data was
	-- put right, on from 1.28.5. Switched on once; a choice made after that is kept.
	if not ns.db.guide.walkOn then
		ns.db.guide.walkOn = true
		ns.db.guide.walk = true
	end
	-- The route line on the minimap: on in 1.28.3 to 1.28.9, off by default from 1.28.10. Switched
	-- off once for everyone who had it on from those versions; a choice made after that is kept.
	if not ns.db.pins.mmLineOff then
		ns.db.pins.mmLineOff = true
		ns.db.pins.mmLine = false
	end
	-- Known quest starts near you show on the minimap by default (1.26). 1.21 had switched them
	-- off for everyone; they are switched back on once, and a choice made after that is kept.
	-- /nq db minimap or Options > NeverQuest turns them off.
	if not ns.db.questdb.minimapOn then
		ns.db.questdb.minimapOn = true
		ns.db.questdb.minimap = true
	end
	ns.db.questdb.minimapReset = nil
	-- Before 1.22 there were two switches: the bundled library (/nq lib off) and the bundled
	-- data as a whole. Now there is one, QuestieDB or build your own. Someone who had switched
	-- the library off asked for NeverQuest's own data only, so they keep that.
	if ns.db.questdb.library == false then ns.db.questdb.bundled = false end
	ns.db.questdb.library, ns.db.questdb.lookups = nil, nil
	ns.CheckBuild()
	-- After an update: one line pointing at what changed.
	if ns.db.lastVersion ~= ns.version then
		if ns.db.lastVersion or not ns.freshInstall then
			ns.Print(ns.Lf("updated to %s. /nq news shows what's new.", ns.version))
		end
		ns.db.lastVersion = ns.version
	end
	if ns.QuestieOverlap() and not ns.db.compat.questieNoted then
		ns.db.compat.questieNoted = true
		ns.Print(TR["Questie is running, so NeverQuest leaves quest givers and spawn spots on the maps to it. Your guide, route and arrow stay. /nq questie switches this."])
	end
end)


---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local issecret = _G.issecretvalue

-- Questie draws its own quest givers and objective spots on the maps. While it runs, ours
-- step aside (setting: compat.questie); the route, arrow and guide stay.
function ns.QuestieOverlap()
	if not (ns.db and ns.db.compat and ns.db.compat.questie) then return false end
	local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
	return f and f("Questie") and true or false
end

function ns.IsSecret(v)
	return issecret ~= nil and issecret(v) or false
end

-- Returns v if it is a usable (non-secret) number, else nil.
function ns.Num(v)
	if v == nil or ns.IsSecret(v) or type(v) ~= "number" then return nil end
	return v
end

-- Calls a game function and returns its first result, or nil when it errors or the game
-- hides the answer (a secret value can't even be tested, so this checks first).
-- The other faction's capitals: a quest giver standing there is no quest for you, whatever
-- QuestieDB says about the giver (1.28.10 sent a Horde character to Darnassus for In Search of
-- Thaelrid, whose giver QuestieDB marks as friendly to both sides).
local ENEMY_CITIES = {
	Horde = { [1453] = true, [1455] = true, [1457] = true },      -- Stormwind, Ironforge, Darnassus
	Alliance = { [1454] = true, [1456] = true, [1458] = true },   -- Orgrimmar, Thunder Bluff, Undercity
}
function ns.EnemyCity(m)
	if not m then return false end
	local set = ENEMY_CITIES[UnitFactionGroup and UnitFactionGroup("player") or ""]
	return set and set[m] or false
end

function ns.SafeCall(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, ...)
	if not ok or v == nil or ns.IsSecret(v) then return nil end
	return v
end

-- Unit name, or nil when the game hides it (restricted content) or the unit doesn't exist.
---------------------------------------------------------------------------
-- Icons
--
-- In this game a yellow "?" means one thing: hand a quest in here. So it is used for that and
-- for nothing else. Work still to do gets a picture of the work: a sword where something has
-- to die, a bag where something has to be picked up, a cog for anything else. These are the
-- game's own cursor pictures, the ones you already see when you point at such things.
--
-- An icon is either the name of a texture atlas or the path of a texture file.
---------------------------------------------------------------------------
ns.ICON_KILL = "Interface\\CURSOR\\Attack"
ns.ICON_LOOT = "Interface\\CURSOR\\Pickup"
ns.ICON_DO = "Interface\\CURSOR\\Interact"

function ns.IsTexturePath(icon)
	return type(icon) == "string" and icon:find("\\", 1, true) ~= nil
end

-- Puts an icon of either sort on a texture. Answers whether there was one to show.
function ns.SetIcon(tex, icon)
	if not icon then return false end
	if ns.IsTexturePath(icon) then
		tex:SetTexture(icon)
		tex:SetTexCoord(0, 1, 0, 1)
		return true
	end
	if C_Texture and C_Texture.GetAtlasInfo and not C_Texture.GetAtlasInfo(icon) then return false end
	tex:SetAtlas(icon, false)
	return true
end

-- The picture for a quest you are still working on (a quest log entry).
function ns.ObjectiveIcon(e)
	if e and (e.mob or e.objType == "monster") then return ns.ICON_KILL end
	if e and (e.dropMob or e.objType == "item" or e.objType == "object") then return ns.ICON_LOOT end
	return ns.ICON_DO
end

function ns.SafeName(unit)
	if not UnitExists(unit) then return nil end
	local name = UnitName(unit)
	if name == nil or ns.IsSecret(name) or name == "" then return nil end
	return name
end

-- The mob in a kill objective, read with the client's own wording for it. The game formats
-- these lines from QUEST_MONSTERS_KILLED ("%s slain: %d/%d" in English, something else in
-- every other language), so that string is turned into a pattern rather than matching the
-- English word. The English forms stay as a fallback for clients that don't expose it.
local killPatterns = {}
local function KillPattern()
	local fmt = QUEST_MONSTERS_KILLED
	if type(fmt) ~= "string" or fmt == "" then return nil end
	local p = killPatterns[fmt]
	if p == nil then
		p = fmt:gsub("%%%d+%$", "%%")                          -- %1$s -> %s
		p = p:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")       -- the rest is literal text
		p = p:gsub("%%s", "(.-)"):gsub("%%d", "%%d+")
		p = "^" .. p .. "$"
		killPatterns[fmt] = p
	end
	return p
end

function ns.KillName(text)
	if type(text) ~= "string" or ns.IsSecret(text) then return nil end
	local p = KillPattern()
	local name = p and text:match(p)
	if not name or name == "" then
		name = text:match("^(.-) slain: %d+/%d+") or text:match("^%d+/%d+ (.-) slain")
	end
	return (name and name ~= "") and name or nil
end

function ns.Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99NeverQuest|r: " .. tostring(msg))
end

function ns.Comma(n)
	n = math.floor((n or 0) + 0.5)
	local s, k = tostring(n), nil
	repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
	return s
end

function ns.Duration(sec)
	if not sec or sec ~= sec or sec == math.huge or sec < 0 or sec > 360000 then return "--" end
	sec = math.floor(sec + 0.5)
	if sec >= 3600 then
		return ns.Lf("%dh %02dm", math.floor(sec / 3600), math.floor((sec % 3600) / 60))
	elseif sec >= 60 then
		return ns.Lf("%dm %02ds", math.floor(sec / 60), sec % 60)
	end
	return string.format("%ds", sec)
end

function ns.Yards(y)
	if not y then return "" end
	if y >= 1000 then return ns.Lf("%.1fk yd", y / 1000) end
	return string.format("%d yd", math.floor(y + 0.5))
end

function ns.Money(copper)
	copper = math.floor(copper or 0)
	local g, s, c = math.floor(copper / 10000), math.floor((copper % 10000) / 100), copper % 100
	if g > 0 then return ns.Lf("%dg %ds", g, s) end
	if s > 0 then return ns.Lf("%ds %dc", s, c) end
	return string.format("%dc", c)
end

function ns.Hex(r, g, b)
	return string.format("|cff%02x%02x%02x", math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end

-- Quest difficulty color (gray / green / yellow / orange / red) for a quest ID.
function ns.QuestColor(questID)
	if questID and C_PlayerInfo and C_PlayerInfo.GetContentDifficultyQuestForPlayer and GetDifficultyColor then
		local diff = C_PlayerInfo.GetContentDifficultyQuestForPlayer(questID)
		local c = diff and GetDifficultyColor(diff)
		if c and c.r then return c.r, c.g, c.b end
	end
	return 1, 0.82, 0
end

-- The same color worked out from a quest's level, for quests the game hasn't loaded (a known
-- quest that isn't on offer yet). Uses the game's own rule where it has one.
function ns.LevelColor(level, questID)
	if questID and C_PlayerInfo and C_PlayerInfo.GetContentDifficultyQuestForPlayer and GetDifficultyColor then
		local diff = ns.SafeCall(C_PlayerInfo.GetContentDifficultyQuestForPlayer, questID)
		local c = type(diff) == "number" and GetDifficultyColor(diff)
		if c and c.r then return c.r, c.g, c.b end
	end
	level = ns.Num(level)
	if not level then return 1, 0.82, 0 end
	if GetQuestDifficultyColor then
		local c = ns.SafeCall(GetQuestDifficultyColor, level)
		if type(c) == "table" and c.r then return c.r, c.g, c.b end
	end
	local me = UnitLevel("player") or 1
	local diff = level - me
	if diff >= 5 then return 1, 0.1, 0.1 end
	if diff >= 3 then return 1, 0.5, 0.25 end
	if diff >= -2 then return 1, 1, 0 end
	local range = me <= 5 and 5 or me < 40 and (5 + math.floor(me / 10)) or (1 + math.floor(me / 5))
	if -diff <= range then return 0.25, 0.75, 0.25 end
	return 0.5, 0.5, 0.5
end

-- Runs fn once after `delay` seconds, collapsing repeated calls with the same key.
local pendingDebounce = {}
function ns.Debounce(key, delay, fn)
	if pendingDebounce[key] then return end
	pendingDebounce[key] = true
	C_Timer.After(delay, function()
		pendingDebounce[key] = nil
		ns.Call(key, fn)
	end)
end

function ns.PlaySound(kit)
	if ns.db and ns.db.alerts.sound and kit then PlaySound(kit) end
end

ns.BACKDROP = {
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true, tileSize = 16, edgeSize = 14,
	insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

function ns.ApplyBackdrop(frame, alpha)
	frame:SetBackdrop(ns.BACKDROP)
	frame:SetBackdropColor(0.04, 0.04, 0.06, alpha or 0.88)
	frame:SetBackdropBorderColor(0.55, 0.45, 0.2, 1)
end

-- Makes a frame draggable and remembers where it was left.
-- opts.top: keep the frame's top edge where it is when its height changes (lists that fold),
-- so it grows and shrinks downwards instead of from the middle.
function ns.MakeMovable(frame, key, isLocked, defaultPoint, opts)
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(self)
		if not (isLocked and isLocked()) then self:StartMoving() end
	end)
	frame.SavePosition = function(self)
		if opts and opts.top then
			local ok, point, x, y = ns.AnchorTop(self)
			if ok then ns.db.positions[key] = { point, point, x, y } return end
		end
		local point, _, relPoint, x, y = self:GetPoint(1)
		if point then ns.db.positions[key] = { point, relPoint, x, y } end
	end
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self:SavePosition()
	end)
	frame.RestorePosition = function(self)
		self:ClearAllPoints()
		local p = ns.db.positions[key]
		if p then
			self:SetPoint(p[1], UIParent, p[2], p[3], p[4])
		else
			self:SetPoint(unpack(defaultPoint))
		end
	end
	-- A position saved before 1.24 may hang from the middle of an edge. Once the frame has its
	-- height, it is pinned by its top edge where it stands.
	frame.KeepTop = function(self)
		if self.topChecked or not (opts and opts.top) then return end
		local p = ns.db.positions[key]
		if p and p[1] ~= "TOPLEFT" and p[1] ~= "TOPRIGHT" then
			if not self:GetTop() then return end
			self:SavePosition()
		end
		self.topChecked = true
	end
	frame:RestorePosition()
end

-- Pins a frame by its top edge (top left or top right, whichever side of the screen it is on)
-- without moving it. Returns true, point, x, y; false when the frame has no position yet.
function ns.AnchorTop(frame)
	local l, r, t = frame:GetLeft(), frame:GetRight(), frame:GetTop()
	if not (l and r and t) then return false end
	local k = (UIParent:GetEffectiveScale() or 1) / (frame:GetEffectiveScale() or 1)
	local pw, ph = (UIParent:GetWidth() or 0) * k, (UIParent:GetHeight() or 0) * k
	local point, x
	if (l + r) / 2 > pw / 2 then
		point, x = "TOPRIGHT", r - pw
	else
		point, x = "TOPLEFT", l
	end
	frame:ClearAllPoints()
	frame:SetPoint(point, UIParent, point, x, t - ph)
	return true, point, x, t - ph
end

-- A drag corner for resizing. opts: minW, minH, maxW, maxH; locked() to refuse; corner()
-- returning "BOTTOMRIGHT" or "BOTTOMLEFT" (default: the corner facing the middle of the
-- screen); onSize(w, h) while dragging; onDone(w, h) after.
function ns.MakeResizable(frame, opts)
	frame:SetResizable(true)
	if frame.SetResizeBounds then
		frame:SetResizeBounds(opts.minW, opts.minH, opts.maxW, opts.maxH)
	else
		if frame.SetMinResize then frame:SetMinResize(opts.minW, opts.minH) end
		if frame.SetMaxResize then frame:SetMaxResize(opts.maxW, opts.maxH) end
	end
	local grip = CreateFrame("Button", nil, frame)
	grip:SetSize(14, 14)
	grip:SetFrameLevel((frame:GetFrameLevel() or 1) + 10)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	function grip:Place()
		if frame.sizing then return end
		local corner = opts.corner and opts.corner() or nil
		if not corner then
			local l, r = frame:GetLeft(), frame:GetRight()
			local mid = (UIParent:GetWidth() or 0) * (UIParent:GetEffectiveScale() or 1) / (frame:GetEffectiveScale() or 1) / 2
			corner = (l and r and (l + r) / 2 > mid) and "BOTTOMLEFT" or "BOTTOMRIGHT"
		end
		if self.corner == corner then return end
		self.corner = corner
		self:ClearAllPoints()
		self:SetPoint(corner, corner == "BOTTOMLEFT" and 2 or -2, 2)
		-- The game's grabber points at the bottom right; mirror it for the left corner.
		local a, b = 0, 1
		if corner == "BOTTOMLEFT" then a, b = 1, 0 end
		for _, tex in ipairs({ self:GetNormalTexture(), self:GetPushedTexture(), self:GetHighlightTexture() }) do
			if tex then tex:SetTexCoord(a, b, 0, 1) end
		end
	end
	grip:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" or (opts.locked and opts.locked()) then return end
		self:Place()
		frame.sizing = true
		frame:StartSizing(self.corner)
	end)
	grip:SetScript("OnMouseUp", function(self)
		if not frame.sizing then return end
		frame:StopMovingOrSizing()
		frame.sizing = false
		local w, h = math.floor((frame:GetWidth() or 0) + 0.5), math.floor((frame:GetHeight() or 0) + 0.5)
		if frame.SavePosition then frame:SavePosition() end
		if opts.onDone then opts.onDone(w, h) end
		self:Place()
	end)
	frame:HookScript("OnSizeChanged", function(_, w, h)
		if opts.onSize then opts.onSize(w, h) end
	end)
	frame.resizeGrip = grip
	grip:Place()
	return grip
end

---------------------------------------------------------------------------
-- Hover tooltips
---------------------------------------------------------------------------
-- How much NeverQuest's own tooltips show (Options > Display & Maps): "off", "line" (one line,
-- the default) or "full".
function ns.TipMode()
	local m = ns.db and ns.db.window and ns.db.window.tips
	return (m == "off" or m == "full") and m or "line"
end

-- Shows GameTooltip as built, cut to what the setting allows. One-line mode keeps the first
-- line, or `short` instead when it's text, or shows nothing when `short` is false. `keep`
-- leaves a game tooltip (an item's) whole in one-line mode.
function ns.TipShow(short, keep)
	local tt = GameTooltip
	local mode = ns.TipMode()
	if mode == "off" then tt:Hide() return false end
	if mode == "line" and not keep then
		if short == false then tt:Hide() return false end
		local text, r, g, b
		if type(short) == "string" then
			text, r, g, b = short, 1, 1, 1
		else
			local name = tt.GetName and tt:GetName()
			local fs = name and _G[name .. "TextLeft1"]
			text = fs and fs:GetText()
			if text then r, g, b = fs:GetTextColor() end
		end
		local lines = tt.NumLines and tt:NumLines() or 0
		if text and (type(short) == "string" or lines > 1) then
			tt:ClearLines()
			tt:AddLine(text, r or 1, g or 0.82, b or 0, true)
		end
	end
	tt:Show()
	return true
end

-- Alert text in the upper middle of the screen.
local alertFrame
function ns.Alert(text, r, g, b)
	if not alertFrame then
		alertFrame = CreateFrame("Frame", nil, UIParent)
		alertFrame:SetSize(600, 40)
		alertFrame:SetPoint("TOP", UIParent, "TOP", 0, -170)
		alertFrame:SetFrameStrata("HIGH")
		alertFrame.text = alertFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
		alertFrame.text:SetPoint("CENTER")
		alertFrame:SetScript("OnUpdate", ns.Guard("Alerts", function(self, elapsed)
			self.t = self.t + elapsed
			if self.t > 4 then self:Hide()
			elseif self.t > 3 then self:SetAlpha(4 - self.t) end
		end))
	end
	alertFrame.text:SetText(text)
	alertFrame.text:SetTextColor(r or 1, g or 0.82, b or 0)
	alertFrame.t = 0
	alertFrame:SetAlpha(1)
	alertFrame:Show()
end

---------------------------------------------------------------------------
-- Slash commands (modules add entries to ns.slash)
---------------------------------------------------------------------------
ns.slash = {}
ns.slashHelp = {}

function ns:AddSlash(cmd, fn, help)
	self.slash[cmd] = fn
	if help then table.insert(self.slashHelp, help) end
end

SLASH_NEVERQUEST1 = "/nq"
SLASH_NEVERQUEST2 = "/neverquest"
-- The old command keeps working, unless QuestMax itself is still running this session.
if not (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("QuestMax")) then
	SLASH_NEVERQUEST3 = "/qmax"
end
SlashCmdList["NEVERQUEST"] = function(msg)
	msg = msg or ""
	local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
	cmd = (cmd or ""):lower()
	if cmd == "" then
		if ns.UI then ns.UI:Toggle() end
		return
	end
	local fn = ns.slash[cmd]
	if fn then
		ns.Call("/nq " .. cmd, fn, rest or "")
	else
		ns.Print("commands:")
		for _, line in ipairs(ns.slashHelp) do
			DEFAULT_CHAT_FRAME:AddMessage("   " .. line)
		end
	end
end

ns:AddSlash("questie", function()
	ns.db.compat.questie = not ns.db.compat.questie
	ns.Print(ns.db.compat.questie and TR["with Questie running, NeverQuest's quest giver and spawn pins stay hidden."]
		or TR["NeverQuest shows its quest giver and spawn pins even with Questie running."])
	ns:SendMessage("MAP_OFFERS_UPDATED")
end, "/nq questie - with Questie running, hide or show NeverQuest's own quest giver and spawn pins")

ns:AddSlash("help", function()
	ns.Print("commands:")
	for _, line in ipairs(ns.slashHelp) do DEFAULT_CHAT_FRAME:AddMessage("   " .. line) end
end)

ns:AddSlash("reset", function()
	wipe(ns.db.positions)
	ns:SendMessage("POSITIONS_RESET")
	if ns.UI and ns.UI.ResetSize then ns.UI:ResetSize() end
	ns.Print(TR["frame positions and the main window's size reset."])
end, "/nq reset - move all NeverQuest frames back to their default spots, and the main window to its standard size")

ns:AddSlash("debug", function()
	ns.db.debug = not ns.db.debug
	ns.Print(ns.db.debug and TR["debug messages on."] or TR["debug messages off."])
end, "/nq debug - show what NeverQuest is doing in chat (for testing)")

ns:AddSlash("quiet", function()
	ns.db.quietLogin = not ns.db.quietLogin
	ns.Print(ns.db.quietLogin and TR["login message off."] or TR["login message on."])
end)

ns:AddSlash("lock", function()
	local lock = not ns.db.hud.locked
	ns.db.hud.locked, ns.db.arrow.locked = lock, lock
	ns.Print(lock and TR["frames locked."] or TR["frames unlocked (drag to move)."])
end, "/nq lock - lock or unlock the XP panel and arrow")

ns:AddSlash("lang", ns.LanguageSlash, "/nq lang [auto|en|de|fr|es|pt|ru] - NeverQuest's language (auto: the game's)")
ns:AddSlash("language", ns.LanguageSlash)
