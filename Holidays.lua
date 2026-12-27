-- NeverQuest: holiday guides (Guides tab > Holiday quests, or /nq holiday).
--
-- Every holiday's quests, as QuestieDB has them, made into a guide you follow step by step like
-- any other in the Guides tab: where to pick each quest up, where its work is, where it is handed
-- in, nearest first, each part of a chain after the one before it.
--
-- Choosing a holiday also turns it "on" for this character whatever the date: NeverQuest only
-- guesses when the holidays run (a few days wide either side), so if the game has one running
-- outside those days, or you just want to see what there is, you pick it yourself. Its quests
-- then show on the maps too. Going back to the live guide turns that off again.
local _, ns = ...
local TR = ns.L
local H = {}
ns.Holidays = H

-- dates: { from month, from day, to month, to day }, a few days wide either side.
-- sort: QuestieDB's own category for the holiday, when it has one (every quest in it belongs).
-- ids: the holiday's quests where QuestieDB files them under "Seasonal" or "Special" with others.
H.LIST = {
	{ key = "winterveil", name = ns.Mark("Feast of Winter Veil"), dates = { { 12, 13, 1, 4 } },
		ids = { 6961, 6962, 6963, 6964, 6983, 6984, 7021, 7022, 7023, 7024, 7025, 7042, 7043, 7045, 7061, 7062, 7063, 8744, 8746, 8762, 8763,
			8767, 8768, 8769, 8788, 8799, 8803, 8827, 8828, 79482, 79483, 79492, 79495, 79637, 99145 } },
	{ key = "newyear", name = ns.Mark("New Year's Eve"), dates = { { 12, 29, 1, 2 } }, ids = { 8860, 8861 } },
	{ key = "lunar", name = ns.Mark("Lunar Festival"), dates = { { 1, 15, 2, 28 } }, sort = -366 },
	{ key = "love", name = ns.Mark("Love is in the Air"), dates = { { 2, 1, 2, 21 } },
		ids = { 8897, 8898, 8899, 8900, 8901, 8902, 8903, 8904, 8979, 8980, 8981, 8982, 8983, 8984, 8993, 9024, 9025, 9026, 9027, 9028, 9029 } },
	{ key = "childrens", name = ns.Mark("Children's Week"), dates = { { 4, 25, 5, 10 } },
		ids = { 171, 172, 558, 910, 911, 915, 925, 1468, 1479, 1558, 1687, 1800, 4822, 5502 } },
	{ key = "midsummer", name = ns.Mark("Midsummer Fire Festival"), dates = { { 6, 18, 7, 8 } }, sort = -369 },
	{ key = "harvest", name = ns.Mark("Harvest Festival"), dates = { { 9, 8, 10, 5 } }, ids = { 8149, 8150 } },
	{ key = "hallows", name = ns.Mark("Hallow's End"), dates = { { 10, 15, 11, 3 } },
		ids = { 1657, 1658, 8311, 8312, 8322, 8353, 8354, 8355, 8356, 8357, 8358, 8359, 8360, 8373, 8409 } },
}

local byKey, byId, bySort = {}, {}, {}
for _, h in ipairs(H.LIST) do
	byKey[h.key] = h
	if h.sort then bySort[h.sort] = h.key end
	for _, id in ipairs(h.ids or {}) do byId[id] = h.key end
end

function H.Known(key) return byKey[key] ~= nil end
function H.Name(key) local h = byKey[key] return h and TR[h.name] or tostring(key) end
function H.GuideName(key) return ns.Lf("Holiday: %s", H.Name(key)) end

-- Which holiday a quest belongs to, from its number or QuestieDB's category (zoneOrSort), or nil.
function H.Of(qid, sort)
	return byId[ns.Num(qid) or 0] or bySort[ns.Num(sort) or 0] or nil
end

local function Today()
	-- WoW has date() (no os table); the tests' Lua has os.date
	local clock = (type(date) == "function" and date) or (type(os) == "table" and os.date) or nil
	if not clock then return nil end
	local ok, d = pcall(clock, "*t")
	if not ok or type(d) ~= "table" or not d.month then return nil end
	return { d.month, d.day }
end

-- Whether the calendar says a holiday is running, today or on { month, day }. True when the date can't be told.
function H.InDates(key, when)
	local h = byKey[key]
	if not h then return true end
	when = when or Today()
	if not when then return true end
	local here = when[1] * 100 + when[2]
	for _, s in ipairs(h.dates) do
		local from, to = s[1] * 100 + s[2], s[3] * 100 + s[4]
		if from <= to then
			if here >= from and here <= to then return true end
		elseif here >= from or here <= to then
			return true
		end
	end
	return false
end

-- The holiday this character chose to follow, or nil.
function H:Following()
	local key = ns.char and ns.char.holiday
	return byKey[key] and key or nil
end

-- Whether a holiday's quests are on offer: you chose it, or the calendar says so.
function H:On(key, when)
	if not when and self:Following() == key then return true end
	return H.InDates(key, when)
end

---------------------------------------------------------------------------
-- A holiday's quests for this character
---------------------------------------------------------------------------
local function Flagged(id) return ns.SafeCall(C_QuestLog.IsQuestFlaggedCompleted, id) == true end
local function OnQuest(id) return ns.SafeCall(C_QuestLog.IsOnQuest, id) == true end

-- { quests = { [qid] = entry }, done, later, again, n } for one holiday: what this character can
-- do of it now (its side, its class, its level), with what is already done or waits counted.
function H:Quests(key)
	local L, D = ns.Library, ns.QuestDB
	local out = { quests = {}, repeats = {}, n = 0, done = 0, later = 0, again = 0 }
	if not (L and D and L:Get() and byKey[key]) then return out end
	local was = ns.char.holiday
	ns.char.holiday = key   -- as if it were on, so "not on now" isn't the answer
	local pool = {}
	for qid, e in pairs(L:Layer()) do
		if e.ev == key then
			local status = D:Status(qid, e)
			if status == "done" then
				out.done = out.done + 1
			elseif status == "repeat" then
				-- One you can hand in over and over: listed at its giver, never a step to tick off.
				local side = UnitFactionGroup("player") == "Horde" and "H" or "A"
				local open = not e.bar and e.m and e.x and not ns.EnemyCity(e.m) and not (e.f and not e.f:find(side, 1, true))
					and not (e.rl and e.rl > (UnitLevel("player") or 1)) and not e.skill
				for _, need in ipairs(e.pre or {}) do if not Flagged(need) then open = false end end
				if open then
					out.again = out.again + 1
					out.repeats[#out.repeats + 1] = qid
				end
			elseif status == "later" then
				out.later = out.later + 1
			elseif status == "available" or status == "locked" or status == "log" then
				pool[qid] = e
			end
		end
	end
	ns.char.holiday = was
	-- A part of a chain only counts when the parts before it can be done too.
	local function Met(need) return Flagged(need) or pool[need] ~= nil end
	local changed = true
	while changed do
		changed = false
		for qid, e in pairs(pool) do
			local ok = true
			if not OnQuest(qid) then
				for _, need in ipairs(e.pre or {}) do if not Met(need) then ok = false end end
				if ok and e.any then
					ok = false
					for _, need in ipairs(e.any) do if Met(need) then ok = true end end
				end
				if ok and (e.parent or e.rep or e.startsWith) and D:Status(qid, e) == "locked" then
					-- locked by something a guide can't arrange (reputation, another quest in your log)
					local chain = false
					for _, need in ipairs(e.pre or {}) do if not Flagged(need) then chain = true end end
					if e.any then
						local one = false
						for _, need in ipairs(e.any) do if Flagged(need) then one = true end end
						if not one then chain = true end
					end
					if not chain then ok = false end
				end
			end
			if not ok then pool[qid] = nil changed = true end
		end
	end
	for qid, e in pairs(pool) do out.quests[qid] = e out.n = out.n + 1 end
	return out
end

-- Whether one quest is earlier in the other's chain (through the quests it needs first).
local function Before(pool, a, b, depth)
	if (depth or 0) > 12 then return false end
	local e = pool[b]
	if not e then return false end
	for _, list in ipairs({ e.pre or {}, e.any or {} }) do
		for _, need in ipairs(list) do
			if need == a or Before(pool, a, need, (depth or 0) + 1) then return true end
		end
	end
	return false
end

-- Where a quest is handed in, nearest to where the guide has got to, and not in the other side's capital.
local function FinishNear(qid, at)
	local L = ns.Library
	local e = L:Ends(qid)
	local best, bestD
	for _, s in ipairs(e and e.finish or {}) do
		if s.m and s.x and not ns.EnemyCity(s.m) then
			local d = at and ns.Nav.DistanceBetween(at.m, at.x, at.y, s.m, s.x, s.y) or 0
			if not d or d == math.huge then d = 1e6 end
			if not best or d < bestD then best, bestD = s, d end
		end
	end
	return best or L:Finish(qid)
end

local FAR = 1e6
local function Yards(a, b)
	if not (a and b and a.m and b.m and a.x and b.x) then return FAR end
	local d = ns.Nav.DistanceBetween(a.m, a.x, a.y, b.m, b.x, b.y)
	if not d or d == math.huge then return FAR end
	return d
end

-- The guide for a holiday: a table like a recorded guide's ({ name, steps }), or nil with the
-- reason ("nodata", "warming", "none") and the counts from H:Quests.
function H:Build(key)
	local L = ns.Library
	if not byKey[key] then return nil, "none" end
	if not (L and L:Get()) then return nil, "nodata" end
	if L:Warming() or not next(L:Layer()) then return nil, "warming" end
	local found = self:Quests(key)
	local pool = found.quests
	if found.n == 0 and #found.repeats == 0 then return nil, "none", found end
	-- state: "accept" (to pick up), "work" (its objectives), "turnin", nil (out)
	local state, ids = {}, {}
	for qid in pairs(pool) do
		ids[#ids + 1] = qid
		if OnQuest(qid) then
			state[qid] = (ns.SafeCall(C_QuestLog.IsComplete, qid) == true) and "turnin" or "work"
		else
			state[qid] = "accept"
		end
	end
	table.sort(ids)
	local spots = {}
	local function Work(qid)
		if spots[qid] == nil then
			local o = L:Objectives(qid)
			local s = o and o.spots and o.spots[1]
			spots[qid] = (s and s.m and s.x) and s or false
		end
		return spots[qid] or nil
	end
	local finished = {}
	local function Ready(qid)
		local e = pool[qid]
		for _, need in ipairs(e.pre or {}) do
			if not Flagged(need) and not finished[need] then return false end
		end
		if e.any then
			local one = false
			for _, need in ipairs(e.any) do if Flagged(need) or finished[need] then one = true end end
			if not one then return false end
		end
		return true
	end
	local pm, px, py = ns.Nav.GetPlayerPosition()
	local at = pm and { m = pm, x = px, y = py } or nil
	local steps, nowhere, count = {}, {}, 0
	for _ = 1, #ids * 3 + 3 do
		local best, bestD, bestSpot
		for _, qid in ipairs(ids) do
			local st, e = state[qid], pool[qid]
			local spot
			if st == "accept" and Ready(qid) then
				spot = (e.m and e.x) and e or false
			elseif st == "work" then
				spot = Work(qid) or FinishNear(qid, at) or false
			elseif st == "turnin" then
				spot = FinishNear(qid, at) or false
			end
			if spot ~= nil then
				local d = spot and (at and Yards(at, spot) or 0) or FAR * 2
				if not best or d < bestD then best, bestD, bestSpot = qid, d, spot end
			end
		end
		if not best then break end
		-- One quest under two numbers from the same giver (an older and a newer version of it): the
		-- lower number, which is the one the rest of its chain asks for.
		if state[best] == "accept" then
			local giver = L:StartName(best)
			for _, other in ipairs(ids) do
				if other < best and state[other] == "accept" and pool[other].t == pool[best].t and giver and L:StartName(other) == giver
					and Ready(other) and pool[other].m and not Before(pool, other, best) and not Before(pool, best, other) then
					best, bestSpot = other, pool[other]
					break
				end
			end
		end
		local e, st = pool[best], state[best]
		if st == "accept" then
			if bestSpot then
				steps[#steps + 1] = { t = "accept", q = best, title = e.t, m = e.m, x = e.x, y = e.y, npc = L:StartName(best) }
				at = bestSpot
				count = count + 1
				state[best] = Work(best) and "work" or "turnin"
				-- The same quest under another number (one per city, say): this one is the one to take.
				for _, other in ipairs(ids) do
					if other ~= best and state[other] == "accept" then
						local o = pool[other]
						local same = o.t == e.t and not Before(pool, other, best) and not Before(pool, best, other)
						for _, id in ipairs(e.shut or {}) do if id == other then same = true end end
						for _, id in ipairs(e.twins or {}) do if id == other then same = true end end
						if same then state[other] = nil finished[other] = true end
					end
				end
			else
				-- No giver on a map: it starts from an item, or QuestieDB has no place for it.
				nowhere[#nowhere + 1] = best
				state[best] = nil
			end
		elseif st == "work" then
			local w = Work(best)
			if w then
				steps[#steps + 1] = { t = "complete", q = best, title = e.t, m = w.m, x = w.x, y = w.y }
				at = w
			end
			state[best] = "turnin"
		else
			local f = FinishNear(best, at)
			steps[#steps + 1] = { t = "turnin", q = best, title = e.t, m = f and f.m, x = f and f.x, y = f and f.y, npc = (f and f.name) or L:FinishName(best) }
			if f and f.m then at = f end
			state[best], finished[best] = nil, true
		end
	end
	-- Quests to hand in again and again, nearest first from where the guide ends, each once per title and giver.
	table.sort(found.repeats)
	local left, listed = {}, {}
	for _, qid in ipairs(found.repeats) do left[#left + 1] = qid end
	local layer = L:Layer()
	while #left > 0 do
		local bi, bd
		for i, qid in ipairs(left) do
			local d = at and Yards(at, layer[qid]) or 0
			if not bi or d < bd then bi, bd = i, d end
		end
		local qid = table.remove(left, bi)
		local e = layer[qid]
		local giver = L:StartName(qid)
		local mark = e.t .. "@" .. tostring(giver)
		if not listed[mark] then
			listed[mark] = true
			steps[#steps + 1] = { t = "note", m = e.m, x = e.x, y = e.y, npc = giver, note = ns.Lf("%s (can be done again and again)", e.t) }
			at = e
		end
	end
	for _, qid in ipairs(nowhere) do
		local item = L:StartItem(qid)
		local name = type(item) == "table" and item.name or nil
		local s = type(item) == "table" and item.spots and item.spots[1] or nil
		local inside = L:StartInside(qid)
		if inside and not s then
			local door = L:DungeonEntrance(inside)
			if door then s = door end
		end
		steps[#steps + 1] = { t = "note", m = s and s.m, x = s and s.x, y = s and s.y,
			note = (name and ns.Lf("%s: starts from the item %s", pool[qid].t, name))
				or (inside and ns.Lf("%s: picked up inside %s", pool[qid].t, inside))
				or ns.Lf("%s: no giver on the map", pool[qid].t) }
	end
	if #steps == 0 then return nil, "none", found end
	found.count = count
	return { name = H.GuideName(key), holiday = key, steps = steps, minLevel = 1, maxLevel = 0 }, nil, found
end

-- Builds a holiday's guide and loads it in the Guide tab. Returns true when it did.
function H:Load(key, quiet)
	local G = ns.Guide
	local guide, why, found = self:Build(key)
	if not guide then
		if not quiet then
			if why == "nodata" then
				ns.Print(TR["holiday guides are made from QuestieDB's quests, and it isn't in use. See /nq lib."])
			elseif why == "warming" then
				ns.Print(TR["still reading QuestieDB's quests. Try again in a moment."])
			else
				local msg = ns.Lf("%s: nothing for this character to do right now.", H.Name(key))
				if found and found.done > 0 then msg = msg .. " " .. ns.Lf("%d of its quests are done.", found.done) end
				if found and found.later > 0 then msg = msg .. " " .. ns.Lf("%d need a higher level.", found.later) end
				ns.Print(msg)
			end
		end
		return false
	end
	-- (drop the guide of the holiday followed before, so the list keeps one)
	for name, g in pairs(G.registered) do if g.holiday then G.registered[name] = nil end end
	G.registered[guide.name] = guide
	ns.char.holiday = key
	if quiet then
		ns.char.script.name, ns.char.script.step = guide.name, 1
		ns.char.script.flags = ns.char.script.flags or {}
		G:FastForward()
		G:Refresh()
	else
		G:LoadScript(guide.name)
		local msg = ns.Lf("%s: %d quests in the guide.", H.Name(key), found.count or found.n)
		if found.later > 0 then msg = msg .. " " .. ns.Lf("%d need a higher level.", found.later) end
		if not H.InDates(key) then msg = msg .. " " .. TR["By NeverQuest's calendar it isn't on now: its people may not be there."] end
		ns.Print(msg)
	end
	-- Its quests are on offer now, whatever the date: the maps and lists catch up.
	if ns.QuestDB then ns.QuestDB:ForgetOpen() ns.QuestDB:ClearNearby() end
	ns:SendMessage("RECORDER_UPDATED")
	ns:SendMessage("MAP_OFFERS_UPDATED")
	return true
end

-- Back to the live guide, and the holiday back to the calendar.
function H:Stop()
	if not self:Following() then return end
	ns.Guide:UseLive()
end

-- Guide.lua calls this when a guide is loaded or left: a holiday is only followed while its guide is the one loaded.
function H:GuideChanged(name)
	local key = ns.char and ns.char.holiday
	if not key or (name and name == H.GuideName(key)) then return end
	ns.char.holiday = nil
	if ns.QuestDB then ns.QuestDB:ForgetOpen() ns.QuestDB:ClearNearby() end
	ns:SendMessage("MAP_OFFERS_UPDATED")
end

-- { { key, label } } for a menu, each marked when the calendar says it is on.
function H:Choices()
	local out = { { "none", TR["No holiday guide"] } }
	for _, h in ipairs(H.LIST) do
		out[#out + 1] = { h.key, H.InDates(h.key) and ns.Lf("%s (on now)", TR[h.name]) or TR[h.name] }
	end
	return out
end

-- After a reload the guide is made again once QuestieDB's quests are read (it is never saved).
ns:RegisterMessage("QUESTDB_UPDATED", function()
	local key = H:Following()
	if not key or not ns.Guide then return end
	local name = H.GuideName(key)
	if ns.Guide.registered[name] then return end
	if not H:Load(key, true) then ns.char.holiday = nil end
end)

ns:AddSlash("holiday", function(rest)
	rest = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	if rest == "off" or rest == "stop" then
		if H:Following() then H:Stop() ns.Print(TR["back to the live guide."]) else ns.Print(TR["no holiday guide is loaded."]) end
		return
	end
	for _, h in ipairs(H.LIST) do
		if rest ~= "" and (h.key == rest or TR[h.name]:lower():find(rest, 1, true) or h.name:lower():find(rest, 1, true)) then
			H:Load(h.key)
			return
		end
	end
	ns.Print(TR["holiday guides (also in the Guides tab):"])
	for _, h in ipairs(H.LIST) do
		DEFAULT_CHAT_FRAME:AddMessage(string.format("   |cffffd100/nq holiday %s|r  %s%s", h.key, TR[h.name],
			(H:Following() == h.key and (" " .. TR["(loaded)"])) or (H.InDates(h.key) and (" " .. TR["(on now)"])) or ""))
	end
end, "/nq holiday [name | off] - a guide through a holiday's quests")
