-- NeverQuest Why (1.36.0): says why things are where they are.
--
-- Three parts, all reading the plan the route was made from (Planner.lua):
--   * why a stop is on the route: what it still needs, and what earned it its place;
--   * which quests in your log were left out, the reason, and a way to put one on anyway;
--   * a report about one step, with everything that decided it, to copy in one go.

local ADDON, ns = ...
local TR = ns.L
local W = {}
ns.Why = W

local SafeCall = ns.SafeCall

local function Plan() return ns.db.guide.planner and ns.Planner and ns.Planner.plan or nil end

local function StopFor(key, qid)
	local plan = Plan()
	if not plan then return nil end
	local byQuest
	for i, s in ipairs(plan.stops) do
		if s.key == key then return s, i, plan end
		if qid and not key and s.questID == qid and not byQuest then byQuest = i end
	end
	if byQuest then return plan.stops[byQuest], byQuest, plan end
end

-- The first thing a quest needs that you're short of: name, have, want.
local function Missing(e)
	local L = ns.Library
	if not L or not e or e.complete then return nil end
	local first = e.pos and e.pos.first
	if first then
		local f = L.FIRST and L.FIRST[e.questID]
		local want = (f and f.count or 1) - ((f and f.goal and L.ItemCount(f.goal)) or 0)
		return first.itemName or first.name or "?", L.ItemCount(first.item) or 0, math.max(1, want)
	end
	for _, n in ipairs(L.Needs and L:Needs(e.questID) or {}) do
		if L.StillShort(n.item, n.count) then return n.name or "?", L.ItemCount(n.item) or 0, n.count or 1 end
	end
end

-- What earned a stop its place on the route.
local PLACE = {
	here = ns.Mark("it's right where you are"),
	bags = ns.Mark("handing it in frees bag space"),
	wanted = ns.Mark("you put it on the route"),
	best = ns.Mark("good XP for the time it takes"),
	way = ns.Mark("it's on your way"),
	room = ns.Mark("it's close enough to go on the same trip"),
}

-- One line for a stop, or nil when it isn't one of the route's.
function W:StopLine(s)
	local e, b = s.e or {}, s.bundle or {}
	local what
	if s.help then
		what = ns.Lf("your party still needs it: %s", s.help)
	elseif s.bank then
		what = TR["what it still needs is in your bank"]
	elseif s.predicted then
		what = TR["hand it in once it's done"]
	elseif s.kind == "turnin" then
		what = (e.xp and e.xp > 0) and ns.Lf("it's finished: hand it in for %s XP", ns.Comma(e.xp)) or TR["it's finished: hand it in"]
	elseif s.kind == "pickup" then
		what = TR["a new quest to pick up"]
	else
		local name, have, want = Missing(e)
		if name then what = ns.Lf("it needs %s: you have %d of %d", name, have, want)
		else what = e.objective or TR["it isn't done yet"] end
	end
	local AD = ns.Advisor
	local place
	if AD and AD:IsGoingBack(s.questID) then place = TR["you chose to go back for it"]
	elseif s.predicted then place = nil
	elseif b.passing then place = TR["you walk right past it"]
	else place = b.how and PLACE[b.how] and TR[PLACE[b.how]] end
	return ns.Lf("Why: %s", what .. (place and ("  ·  " .. place) or ""))
end

-- Why a guide step (by its key) is where the guide sends you.
function W:LineFor(key, qid)
	local s = StopFor(key, nil)
	if s then return self:StopLine(s) end
	local G = ns.Guide
	local guide = G and G:GetScript()
	if guide then return ns.Lf("Why: %s", ns.Lf("it's the next step of your guide, %s", guide.name or "?")) end
	if G and key and G.pinnedKey == key then return ns.Lf("Why: %s", TR["you pointed the arrow at it"]) end
	return nil
end

---------------------------------------------------------------------------
-- Left out of the route
---------------------------------------------------------------------------
local WHY = {
	skipped = ns.Mark("you skipped it"),
	group = ns.Mark("handed in inside a dungeon: waits until you're in a group"),
	dungeon = ns.Mark("done inside a dungeon: waits for the run"),
	gray = ns.Mark("gray: hardly any XP left in it"),
	failed = ns.Mark("it failed: drop it and take it again"),
	anywhere = ns.Mark("done wherever you are"),
	continent = ns.Mark("it's on another continent"),
	unknown = ns.Mark("where to go for it isn't known yet"),
	time = ns.Mark("doesn't fit in the next half hour"),
}
-- Ones "put it on the route anyway" can do something about.
local CAN_ADD = { skipped = true, snoozed = true, group = true, gray = true, high = true, far = true, low = true, time = true }

-- code, text for a quest in your log that isn't on the route; nil when it is.
function W:Code(e)
	local P, plan = ns.Planner, Plan()
	if not (plan and e) or (plan.rank and plan.rank[e.questID]) then return nil end
	for _, b in ipairs(plan.skipped) do
		if b.questID == e.questID then return b.left or "time", b end
	end
	return P.why and P.why[e.questID] or nil
end

function W:Reason(e)
	local code, b = self:Code(e)
	if not code then return nil end
	if code == "far" then return ns.Lf("too far for now: %s of extra walking", ns.Yards(b.detour or 0)), code end
	if code == "low" then return TR["too little XP for the time it takes"], code end
	if code == "high" then
		local ql = ns.Num(e.level) or 0
		return ns.Lf("level %d, too high for now: on the route from level %d", ql, ql - ns.Planner.Above()), code
	end
	if code == "snoozed" then
		local left = ns.Advisor:Snoozed(e.questID) or 0
		return ns.Lf("not now: back in %d min, or when you leave the zone", math.max(1, math.ceil(left / 60))), code
	end
	return WHY[code] and TR[WHY[code]] or nil, code
end

local ORDER = { snoozed = 1, time = 2, far = 3, low = 4, group = 5, high = 6, gray = 7, continent = 8, unknown = 9, dungeon = 10, anywhere = 11, failed = 12, skipped = 13 }

-- { { e, code, text }, ... }, the ones nearest to being done first.
function W:Left()
	local out = {}
	for _, e in ipairs(ns.Quests.log) do
		local text, code = self:Reason(e)
		if code then out[#out + 1] = { e = e, code = code, text = text or "" } end
	end
	table.sort(out, function(a, b)
		local p, q = ORDER[a.code] or 20, ORDER[b.code] or 20
		if p ~= q then return p < q end
		return (a.e.title or "") < (b.e.title or "")
	end)
	return out
end

-- How many the route line counts: the ones you skipped yourself aren't news to you.
function W:LeftCount()
	local n = 0
	for _, l in ipairs(self:Left()) do if l.code ~= "skipped" then n = n + 1 end end
	return n
end

-- Rows for the window's list.
function W:Items()
	local items = {}
	for _, l in ipairs(self:Left()) do
		local e = l.e
		local s = ns.Guide:MakeStep(e.complete and "turnin" or "objective", e)
		items[#items + 1] = { kind = s.kind, key = "left:" .. e.questID, questID = e.questID, title = s.title, color = s.color,
			m = s.m, x = s.x, y = s.y, icon = s.icon, leftOut = e.questID, sub = l.text,
			right = CAN_ADD[l.code] and ("|cff66ccff" .. TR["add it anyway"] .. "|r") or "" }
	end
	if #items == 0 then
		items[1] = { kind = "tip", key = "left:none", title = TR["Nothing left out"], sub = TR["Every quest in your log is on the route."], color = { 0.6, 0.85, 1 } }
	end
	return items
end

function W:AddAnyway(qid)
	local e = ns.Quests.byID[qid]
	local text, code = self:Reason(e)
	if not code then return false end
	if not CAN_ADD[code] then
		ns.Print(ns.Lf("can't put |cffffd100%s|r on the route: %s.", e.title or "?", text or "?"))
		return false
	end
	return ns.Advisor:Want(qid, true)
end

---------------------------------------------------------------------------
-- "This step is wrong": a report to copy (in English: it's for whoever fixes it)
---------------------------------------------------------------------------
local function Spot(m, x, y)
	if not m then return "no spot" end
	return string.format("%s (%s) %.1f, %.1f", tostring(ns.Nav.MapName(m) or "?"), tostring(m), (x or 0) * 100, (y or 0) * 100)
end

local function Source(pos)
	if not pos then return "none" end
	if pos.first then return "item needed first" end
	if pos.spawn then return "learned or QuestieDB spot (" .. tostring(pos.label) .. ")" end
	if pos.rough then return "QuestieDB area (" .. tostring(pos.label) .. ")" end
	if pos.npc then return "only the quest NPC is marked" end
	if pos.waypoint then return "the game's waypoint" end
	return "the game's marker"
end

local function QuestLines(out, qid)
	local e = ns.Quests.byID[qid]
	out[#out + 1] = string.format("Quest %d: %s%s", qid, tostring((e and e.title) or (ns.Advisor and ns.Advisor.Title(qid)) or "?"),
		e and (", level " .. tostring(e.level) .. (e.complete and ", finished" or "")) or ", not in the log")
	if e then
		for i, o in ipairs(SafeCall(C_QuestLog.GetQuestObjectives, qid) or {}) do
			out[#out + 1] = string.format("  objective %d: %s [%s]%s", i, ns.IsSecret(o.text) and "?" or tostring(o.text), tostring(o.type), o.finished and " done" or "")
		end
		out[#out + 1] = "  spot: " .. (e.pos and Spot(e.pos.m, e.pos.x, e.pos.y) or "none") .. ", from: " .. Source(e.pos)
		local t = ns.Quests:TurnInSpot(qid)
		if t then out[#out + 1] = "  hand-in: " .. Spot(t.m, t.x, t.y) .. ", from: " .. tostring(t.source) end
	end
	local L = ns.Library
	local api = (C_Item and C_Item.GetItemCount) or GetItemCount
	local function Item(id, name, want)
		out[#out + 1] = string.format("  item %s %s: want %s, have %s (the game counts %s)", tostring(id), tostring(name or "?"), tostring(want),
			tostring(L.ItemCount(id)), tostring(ns.Num(api and SafeCall(api, id))))
	end
	if L and L.ItemCount then
		local f = L.FIRST and L.FIRST[qid]
		if f and f.item then Item(f.item, "(needed first)", f.count or 1) end
		for _, n in ipairs(L.Needs and L:Needs(qid) or {}) do Item(n.item, n.name, n.count or 1) end
	end
	local learned = ns.db.spawnData and ns.db.spawnData.objs and ns.db.spawnData.objs[qid]
	for i, rec in pairs(learned or {}) do
		for m, spots in pairs(rec.m or {}) do
			for k, s in ipairs(spots) do
				if k <= 3 then out[#out + 1] = string.format("  learned for objective %s: %s", tostring(i), Spot(m, s[1], s[2])) end
			end
		end
	end
end

function W:ReportText(qid)
	local G, plan = ns.Guide, Plan()
	local target = ns.Nav.guideTarget
	local step = not qid and G:CurrentStep() or nil
	qid = ns.Num(qid) or (step and step.questID) or nil
	local _, build, _, iface = GetBuildInfo()
	local L = ns.Library
	local out = { string.format("NeverQuest %s, wrong step, %s", ns.version, date("%Y-%m-%d %H:%M")) }
	out[#out + 1] = string.format("Build %s, interface %s, %s, QuestieDB %s", tostring(build), tostring(iface), GetLocale(), tostring(L and L.Version and SafeCall(L.Version, L) or "?"))
	out[#out + 1] = string.format("Level %d %s %s, style %s", UnitLevel("player") or 0, UnitRace("player") or "?", UnitClass("player") or "?", tostring(ns.Profiles and ns.Profiles.StyleName and ns.Profiles:StyleName() or "?"))
	local m, x, y = ns.Nav.GetPlayerPosition()
	out[#out + 1] = "You: " .. Spot(m, x, y)
	out[#out + 1] = "Arrow: " .. (target and (tostring(target.key) .. ", " .. Spot(target.m, target.x, target.y)) or "no guide step")
	if step then out[#out + 1] = "Step: " .. tostring(step.key) end
	local s = StopFor(step and step.key, qid)
	if s then out[#out + 1] = self:StopLine(s) end
	out[#out + 1] = ""
	if qid then
		QuestLines(out, qid)
		out[#out + 1] = ""
	end
	if plan then
		out[#out + 1] = string.format("Route: %d stops, %s, measured %s", #plan.stops, ns.Duration(plan.seconds or 0), ns.Planner.walking and "on foot" or "in straight lines")
		for i, st in ipairs(plan.stops) do
			if i > 12 then out[#out + 1] = "  ..." break end
			out[#out + 1] = string.format("  %d. %s %s, %s%s", i, tostring(st.key), tostring(st.e and st.e.title or "?"), Spot(st.m, st.x, st.y),
				st.bundle and st.bundle.how and (" [" .. st.bundle.how .. "]") or "")
		end
		local left = self:Left()
		if #left > 0 then out[#out + 1] = "Left out:" end
		for _, l in ipairs(left) do
			local _, b = self:Code(l.e)
			out[#out + 1] = string.format("  %d %s: %s%s", l.e.questID, tostring(l.e.title), l.code,
				b and string.format(" (detour %.0f yd, %.2f XP/s, bar %.2f)", b.detour or 0, b.rate or 0, plan.bar or 0) or "")
		end
	else
		out[#out + 1] = "No planned route."
	end
	out[#out + 1] = ""
	out[#out + 1] = "What I expected: "
	return table.concat(out, "\n")
end

function W:Flag(qid)
	local text = self:ReportText(qid)
	ns.UI:ShowIO("export", text, TR["Report a wrong step"], TR["Press Ctrl+C to copy, then paste it in #bug-reports on Discord."])
	return text
end

ns:AddSlash("why", function()
	local s = ns.Guide:CurrentStep()
	local line = s and W:LineFor(s.key, s.questID)
	if line then ns.Print((s.title or "") .. "  ·  " .. line) else ns.Print(TR["there's no route step to explain right now."]) end
end, "/nq why - why the arrow sends you where it does")

ns:AddSlash("left", function()
	local left = W:Left()
	if #left == 0 then ns.Print(TR["Every quest in your log is on the route."]) return end
	ns.Print(TR["Quests in your log the route leaves out for now, and why."])
	for _, l in ipairs(left) do DEFAULT_CHAT_FRAME:AddMessage("   " .. (l.e.title or "?") .. ": " .. l.text) end
end, "/nq left - quests the route leaves out, and why")

ns:AddSlash("later", function(rest)
	if (rest or ""):lower():match("^%s*back") then
		local n = 0
		for qid in pairs(ns.char.snoozed) do ns.char.snoozed[qid] = nil n = n + 1 end
		if ns.Planner then ns.Planner.dirty = true end
		ns.Guide:Refresh(true)
		ns.Print(ns.Lf("%d quest(s) back on the route.", n))
		return
	end
	ns.Guide:StepLater()
end, "/nq later [back] - set the step the arrow is on aside for 30 minutes; back brings them all back")

ns:AddSlash("wrong", function(rest) W:Flag(ns.Num(tonumber(rest or ""))) end, "/nq wrong - copy a report about the step the arrow is on")
