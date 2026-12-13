-- NeverQuest Explore (1.32): help discovering every area of the world.
--
-- WoW Forever counts exploration with achievements: "Explore Elwynn Forest" and so on for 43 zones,
-- "Explore Eastern Kingdoms" and "Explore Kalimdor" for all of a continent's zones, "Explore
-- Azeroth" for both, and the Legacy challenge "Explorer" for having a character with that.
-- ExploreData.lua lists every area those count, with points inside each area's ground.
--
-- Off by default. Two ways to use it (ns.db.explore.mode):
--   "way"   areas near your route go into the guide: one that's on the way to your next step
--           comes first and takes the arrow, a close one comes right after your next step, and the
--           rest of the zone waits in a line at the bottom you can click
--   "zone"  every area left in the zone you're in, in a good walking order, ahead of your quests;
--           once the zone is done, the nearest zone with areas left
-- Undiscovered areas also show on the world map and, near you, the minimap (ns.db.explore.pins).
--
-- What's found comes from three places, any one is enough: the achievement's own criteria (when
-- the game gives them to addons), the world map's fog (C_MapExplorationInfo: the overlays it has
-- revealed), and the areas NeverQuest has seen you stand in.

local ADDON, ns = ...
local TR = ns.L
local E = {}
ns.Explore = E

E.ICON = "Interface\\AddOns\\NeverQuest\\Media\\UI\\Explore"
local WAY_DETOUR = 120   -- yards an area may add to the walk to your next step and still be on the way
local NEAR = 150         -- an area this close is on the way whatever
local SOON = 450         -- one this close goes right after your next step
local TOO_HIGH = 5       -- "On the way" leaves areas more than this many levels above you alone
local MAX_ROWS = 12      -- "Every area in this zone" lists at most this many at a time
local MINIMAP_YARDS = 300

E.MODES = { { "off", TR["Off"] }, { "way", TR["On the way"] }, { "zone", TR["Every area in this zone first"] } }

local function Cfg() return ns.db.explore end
function E:Mode()
	local m = Cfg().mode
	return (m == "way" or m == "zone") and m or "off"
end
function E:On() return self:Mode() ~= "off" and ns.ExploreData ~= nil end

function E:Zone(m) return m and ns.ExploreData and ns.ExploreData.zones[m] or nil end

---------------------------------------------------------------------------
-- Names and places
---------------------------------------------------------------------------
local names = {}
-- The area's name in the game's language (the data has English).
function E.Name(a)
	local n = names[a]
	if n then return n end
	if C_Map and C_Map.GetAreaInfo then
		for _, id in ipairs(a[4]) do
			local s = ns.SafeCall(C_Map.GetAreaInfo, id)
			if type(s) == "string" and s ~= "" then n = s break end
		end
	end
	n = n or a[2]
	names[a] = n
	return n
end

function E.ZoneName(m)
	local z = E:Zone(m)
	local info = m and C_Map.GetMapInfo(m)
	return info and info.name or (z and z.name) or "?"
end

-- Yards between two points of one zone map.
local function Yards(m, x1, y1, x2, y2)
	local w, h = C_Map.GetMapWorldSize(m)
	if not w or w <= 0 or not h or h <= 0 then return math.huge end
	local dx, dy = (x2 - x1) * w, (y2 - y1) * h
	return math.sqrt(dx * dx + dy * dy)
end

-- The point of an area closest to (x, y) on its zone map, and how far.
local function Closest(m, a, x, y)
	local p = a[6]
	local bx, by, bd = p[1] / 1000, p[2] / 1000, math.huge
	for i = 1, #p - 1, 2 do
		local px, py = p[i] / 1000, p[i + 1] / 1000
		local d = Yards(m, x, y, px, py)
		if d < bd then bx, by, bd = px, py, d end
	end
	return bx, by, bd
end

-- The zone map you're on and where on it.
function E:Here()
	local best = C_Map.GetBestMapForUnit("player")
	local m = best and ns.Nav.GetZoneMap(best)
	if not m then return end
	local x, y = ns.Nav.PlayerXY(m)
	return m, x, y
end

---------------------------------------------------------------------------
-- What's been found
---------------------------------------------------------------------------
local state = {}      -- [zone map] = { found = { [i] = true }, n, total, done }

function E:Forget()
	wipe(state)
end

-- The achievement's criteria as the game gives them: [criterion] = done. Empty when the game
-- doesn't give them to addons.
local function Criteria(ach)
	local out, whole = {}, false
	if GetAchievementInfo then
		local ok, _, _, _, completed = pcall(GetAchievementInfo, ach)
		if ok and not ns.IsSecret(completed) and completed == true then whole = true end
	end
	if not whole and GetAchievementNumCriteria and GetAchievementCriteriaInfo then
		local n = ns.Num(ns.SafeCall(GetAchievementNumCriteria, ach)) or 0
		for i = 1, math.min(n, 60) do
			local ok, _, _, completed, _, _, _, _, _, _, critID = pcall(GetAchievementCriteriaInfo, ach, i)
			critID = ok and ns.Num(critID)
			if critID and not ns.IsSecret(completed) then out[critID] = completed == true end
		end
	end
	return out, whole
end

-- The overlays the world map has revealed on this zone map, by size and offset.
local function Revealed(m)
	local set = {}
	local info = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures
	local list = info and ns.SafeCall(info, m)
	if type(list) == "table" then
		for _, t in ipairs(list) do
			if type(t) == "table" then
				local w, h, x, y = ns.Num(t.textureWidth), ns.Num(t.textureHeight), ns.Num(t.offsetX), ns.Num(t.offsetY)
				if w and h and x and y then set[string.format("%d:%d:%d:%d", w, h, x, y)] = true end
			end
		end
	end
	return set
end

function E:State(m)
	local z = self:Zone(m)
	if not z then return nil end
	local s = state[m]
	if s then return s end
	s = { found = {}, n = 0, total = #z }
	local crit, whole = Criteria(z.ach)
	local keys = Revealed(m)
	local seen = ns.char.explored or {}
	for i, a in ipairs(z) do
		local f = whole or crit[a[1]] == true
		if not f then for _, k in ipairs(a[5]) do if keys[k] then f = true break end end end
		if not f then for _, id in ipairs(a[4]) do if seen[id] then f = true break end end end
		if f then s.found[i] = true s.n = s.n + 1 end
	end
	s.done = whole or s.n >= s.total
	state[m] = s
	return s
end

-- Areas left in a zone: { { i, a }, ... }.
function E:Left(m)
	local z, s = self:Zone(m), self:State(m)
	local out = {}
	if not z then return out end
	for i, a in ipairs(z) do
		if not s.found[i] then table.insert(out, { i = i, a = a }) end
	end
	return out
end

-- Zones of a continent fully explored, and how many it has.
function E:Continent(c)
	local done = 0
	for _, m in ipairs(c.zones) do
		local s = self:State(m)
		if s and s.done then done = done + 1 end
	end
	return done, #c.zones
end

function E:ContinentOf(m)
	for _, c in ipairs(ns.ExploreData and ns.ExploreData.continents or {}) do
		for _, zm in ipairs(c.zones) do if zm == m then return c end end
	end
end

-- A continent's name as the game says it.
local function ContName(c)
	local info = c.map and C_Map.GetMapInfo(c.map)
	if info and type(info.name) == "string" and info.name ~= "" and not ns.IsSecret(info.name) then return info.name end
	return c.name == "Kalimdor" and TR["Kalimdor"] or TR["Eastern Kingdoms"]
end
E.ContName = ContName

---------------------------------------------------------------------------
-- Guide rows
---------------------------------------------------------------------------
local function Progress(m)
	local s = E:State(m)
	local line = ns.Lf("%s: %d of %d areas found.", E.ZoneName(m), s.n, s.total)
	local c = E:ContinentOf(m)
	if c then
		local done, total = E:Continent(c)
		line = line .. " " .. ns.Lf("%s: %d of %d zones explored.", ContName(c), done, total)
	end
	return line
end

local function Warning(a)
	local level = UnitLevel("player") or 1
	if a[7] then
		local side = UnitFactionGroup and UnitFactionGroup("player")
		if (a[7] == "A" and side == "Horde") or (a[7] == "H" and side == "Alliance") then
			return TR["The other faction's capital: its guards attack you."]
		end
	end
	if a[3] and a[3] > level + TOO_HIGH then return ns.Lf("A level %d area.", a[3]) end
end
E.Warning = Warning

local function Row(m, it, x, y, d, how)
	local a = it.a
	local sub = how and (how .. " ") or ""
	local warn = Warning(a)
	if warn then sub = sub .. warn .. " " end
	return { kind = "explore", icon = E.ICON, key = "explore:" .. m .. ":" .. it.i, m = m, x = x, y = y, explore = true,
		title = ns.Lf("Discover %s", E.Name(a)), navTitle = E.Name(a),
		sub = sub .. Progress(m), right = d and d < math.huge and ns.Yards(d) or "", color = { 0.45, 0.92, 0.80 } }
end

-- The next step that's somewhere: what "on the way" is measured against.
local function NextPlace(steps)
	for i, s in ipairs(steps) do
		if s.m and s.x and s.y and not s.hearth and not s.later and not s.noAuto then return i, s end
	end
end

-- Walking order through a zone's areas: nearest first from where you stand, then 2-opt.
local function Order(m, list, x, y)
	local todo, out = {}, {}
	for _, it in ipairs(list) do table.insert(todo, it) end
	local cx, cy = x, y
	while #todo > 0 do
		local bi, bd, bx, by = 1, math.huge, nil, nil
		for k, it in ipairs(todo) do
			local px, py, d = Closest(m, it.a, cx, cy)
			if d < bd then bi, bd, bx, by = k, d, px, py end
		end
		local it = table.remove(todo, bi)
		it.x, it.y = bx, by
		table.insert(out, it)
		cx, cy = bx, by
	end
	-- 2-opt on the open path from (x, y).
	local function D(i, j)
		local a = i == 0 and { x = x, y = y } or out[i]
		return Yards(m, a.x, a.y, out[j].x, out[j].y)
	end
	local improved, guard = true, 0
	while improved and guard < 20 do
		improved, guard = false, guard + 1
		for i = 1, #out - 2 do
			for j = i + 1, #out - 1 do
				if D(i - 1, i) + D(j, j + 1) > D(i - 1, j) + D(i, j + 1) + 1 then
					local lo, hi = i, j
					while lo < hi do out[lo], out[hi] = out[hi], out[lo] lo, hi = lo + 1, hi - 1 end
					improved = true
				end
			end
		end
	end
	return out
end

-- The nearest zone (on your continent) with areas left, its area to head for, and how far.
-- Zones well above your level come after those that fit.
local nextCache = { t = 0 }
function E:NextZone(fromMap)
	if nextCache.from == fromMap and GetTime() - nextCache.t < 10 then return nextCache.m, nextCache.it, nextCache.d end
	local level = UnitLevel("player") or 1
	local best, bit, bd, bscore = nil, nil, math.huge, math.huge
	local c = self:ContinentOf(fromMap)
	if not c then
		local best2 = C_Map.GetBestMapForUnit("player")
		local cont = best2 and ns.Nav.GetContinentMap(best2)
		for _, cc in ipairs(ns.ExploreData.continents) do if cc.map == cont then c = cc end end
	end
	for _, m in ipairs(c and c.zones or {}) do
		if m ~= fromMap then
			local left = self:Left(m)
			if #left > 0 then
				local low = math.huge
				for _, it in ipairs(left) do low = math.min(low, it.a[3] or 0) end
				for _, it in ipairs(left) do
					local p = it.a[6]
					local d = ns.Nav.Distance(m, p[1] / 1000, p[2] / 1000) or math.huge
					local score = d + (low > level + TOO_HIGH and 1e6 or 0)
					if score < bscore then best, bit, bd, bscore = m, it, d, score end
				end
			end
		end
	end
	nextCache = { from = fromMap, t = GetTime(), m = best, it = bit, d = bd }
	return best, bit, bd
end

function E:GuideRows(steps)
	if not self:On() then return end
	local mode = self:Mode()
	local m, x, y = self:Here()
	local z = self:Zone(m)
	local level = UnitLevel("player") or 1

	if mode == "zone" then
		-- A zone chosen in the exploring window: there first, then through it.
		local tgt = ns.char.exploreTarget
		if tgt and (not self:Zone(tgt) or self:State(tgt).done) then ns.char.exploreTarget, tgt = nil, nil end
		if tgt and tgt ~= m then
			local best, bd
			for _, it in ipairs(self:Left(tgt)) do
				local p = it.a[6]
				local d = ns.Nav.Distance(tgt, p[1] / 1000, p[2] / 1000) or math.huge
				if not bd or d < bd then best, bd = it, d end
			end
			if best then
				local p = best.a[6]
				table.insert(steps, 1, { kind = "explore", icon = self.ICON, key = "explore:target:" .. tgt, m = tgt, x = p[1] / 1000, y = p[2] / 1000,
					explore = true, takeArrow = true, title = ns.Lf("Head for %s", self.ZoneName(tgt)), navTitle = self.Name(best.a),
					right = bd < math.huge and ns.Yards(bd) or "",
					sub = ns.Lf("To explore it: %d areas left there, starting with %s.", #self:Left(tgt), self.Name(best.a)) .. " " .. Progress(tgt),
					color = { 0.45, 0.92, 0.80 } })
				return
			end
		end
		local left = z and x and self:Left(m) or {}
		if #left > 0 then
			local order = Order(m, left, x, y)
			local rows = {}
			for k = 1, math.min(#order, MAX_ROWS) do
				local it = order[k]
				local row = Row(m, it, it.x, it.y, Yards(m, x, y, it.x, it.y),
					ns.Lf("Area %d of %d left here.", k, #order))
				if k == 1 then row.takeArrow = true end
				table.insert(rows, row)
			end
			for k = #rows, 1, -1 do table.insert(steps, 1, rows[k]) end
			return
		end
		-- This zone is done (or isn't one that counts): the nearest zone with areas left.
		local nm, it, d = self:NextZone(z and m or nil)
		if nm then
			local p = it.a[6]
			local why = z and ns.Lf("%s is fully explored.", self.ZoneName(m)) or TR["This zone doesn't count for exploring."]
			table.insert(steps, 1, { kind = "explore", icon = self.ICON, key = "explore:next:" .. nm, m = nm, x = p[1] / 1000, y = p[2] / 1000,
				explore = true, takeArrow = true, title = ns.Lf("Explore next: %s", self.ZoneName(nm)),
				navTitle = self.Name(it.a), right = d and d < math.huge and ns.Yards(d) or "",
				sub = why .. " " .. ns.Lf("%s has %d areas left, starting with %s.", self.ZoneName(nm), #self:Left(nm), self.Name(it.a)),
				color = { 0.45, 0.92, 0.80 } })
		end
		return
	end

	-- "On the way"
	if not (z and x) then return end
	local left = self:Left(m)
	if #left == 0 then return end
	local ni, nxt = NextPlace(steps)
	local toNext = nxt and ns.Nav.DistanceBetween(m, x, y, nxt.m, nxt.x, nxt.y) or nil
	local way, wayD, wayDetour, close, closeD, far, farD = nil, nil, nil, nil, math.huge, nil, math.huge
	for _, it in ipairs(left) do
		local px, py, d = Closest(m, it.a, x, y)
		it.x, it.y, it.d = px, py, d
		if d < farD then far, farD = it, d end
		if not Warning(it.a) then
			local detour = math.huge
			if nxt and toNext and toNext < math.huge then
				detour = d + ns.Nav.DistanceBetween(m, px, py, nxt.m, nxt.x, nxt.y) - toNext
			elseif not nxt then
				detour = d
			end
			-- The one picked last time stays picked a little longer, so the arrow doesn't flip.
			local sticky = self.wayKey == it.i .. ":" .. m
			local limit, near = sticky and WAY_DETOUR * 2 or WAY_DETOUR, sticky and NEAR * 2 or NEAR
			if (detour <= limit or d <= near) and (not way or detour < wayDetour) then way, wayD, wayDetour = it, d, detour end
			if d <= SOON and d < closeD then close, closeD = it, d end
		end
	end
	self.wayKey = way and (way.i .. ":" .. m) or nil
	if way then
		local row = Row(m, way, way.x, way.y, wayD, TR["On the way."])
		row.takeArrow = true
		table.insert(steps, ni or 1, row)
		return
	end
	if close then
		table.insert(steps, math.min(#steps + 1, (ni or 0) + 1), Row(m, close, close.x, close.y, closeD, nil))
		return
	end
	if far then
		local row = Row(m, far, far.x, far.y, farD, nil)
		row.title = ns.Lf("%d areas left to discover here", #left)
		row.sub = ns.Lf("Nearest: %s.", self.Name(far.a)) .. " " .. (Warning(far.a) and (Warning(far.a) .. " ") or "") .. Progress(m)
		row.later, row.noAuto = true, true
		table.insert(steps, row)
	end
end

---------------------------------------------------------------------------
-- Map pins
---------------------------------------------------------------------------
-- Undiscovered areas on a zone map, for the world map: { x, y, title, sub, step }.
function E:MapPoints(mapID)
	local out = {}
	if not (self:On() and Cfg().pins ~= false) then return out end
	local z = self:Zone(mapID)
	if not z then return out end
	for _, it in ipairs(self:Left(mapID)) do
		local p = it.a[6]
		local x, y = p[1] / 1000, p[2] / 1000
		local warn = Warning(it.a)
		table.insert(out, { x = x, y = y, title = ns.Lf("Undiscovered: %s", self.Name(it.a)),
			sub = (warn and (warn .. " ") or "") .. Progress(mapID),
			step = { key = "explore:" .. mapID .. ":" .. it.i, m = mapID, x = x, y = y, title = ns.Lf("Discover %s", self.Name(it.a)), navTitle = self.Name(it.a) } })
	end
	return out
end

-- Undiscovered areas near you, for the minimap.
function E:MinimapPoints()
	local out = {}
	if not (self:On() and Cfg().pins ~= false) then return out end
	local m, x, y = self:Here()
	if not (self:Zone(m) and x) then return out end
	for _, it in ipairs(self:Left(m)) do
		local px, py, d = Closest(m, it.a, x, y)
		if d <= MINIMAP_YARDS then
			table.insert(out, { kind = "explore", atlas = self.ICON, m = m, x = px, y = py, key = "explore:" .. m .. ":" .. it.i,
				title = ns.Lf("Discover %s", self.Name(it.a)), sub = Progress(m) })
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Keeping up
---------------------------------------------------------------------------
-- Note the area you stand in (standing in it discovers it), so it counts even where the game
-- doesn't say what's found.
local function NoteWhereYouAre()
	local m = E:Here()
	local z = E:Zone(m)
	if not z then return end
	local here = {}
	for _, f in ipairs({ GetSubZoneText, GetMinimapZoneText }) do
		local s = type(f) == "function" and ns.SafeCall(f)
		if type(s) == "string" and s ~= "" then here[s] = true end
	end
	if not next(here) then return end
	ns.char.explored = ns.char.explored or {}
	for _, a in ipairs(z) do
		for k, id in ipairs(a[4]) do
			local n = C_Map and C_Map.GetAreaInfo and ns.SafeCall(C_Map.GetAreaInfo, id)
			if type(n) ~= "string" or n == "" then n = k == 1 and a[2] or nil end   -- the data's English name is the first area's
			if n and here[n] and not ns.char.explored[id] then ns.char.explored[id] = true end
		end
	end
end

function E:Changed()
	self:Forget()
	nextCache = { t = 0 }
	ns.Debounce("explore", 0.3, function()
		if ns.Guide then ns.Guide:Refresh() end
		if ns.Pins then ns.Pins:Refresh(true) end
		if ns.ExploreUI then ns.ExploreUI:Refresh() end
	end)
end

function E:SetMode(v)
	Cfg().mode = (v == "way" or v == "zone") and v or "off"
	if Cfg().mode ~= "zone" then ns.char.exploreTarget = nil end
	self.wayKey = nil
	self:Changed()
end

-- "Explore this zone" in the exploring window: the guide takes you there and through it.
function E:SetTarget(m)
	ns.char.exploreTarget = self:Zone(m) and m or nil
	Cfg().mode = "zone"
	self.wayKey = nil
	self:Changed()
end

-- (ns:RegisterEvent notes an event a client doesn't have instead of failing.)
for _, ev in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
	ns:RegisterEvent(ev, function()
		NoteWhereYouAre()
		if E:On() then E:Changed() else E:Forget() end
	end)
end
for _, ev in ipairs({ "MAP_EXPLORATION_UPDATED", "ACHIEVEMENT_EARNED", "PLAYER_ENTERING_WORLD" }) do
	ns:RegisterEvent(ev, function() if E:On() then E:Changed() else E:Forget() end end)
end
-- Any achievement's progress (a kill can be one): looked at again a moment later, and the guide
-- only redone when an area of your zone was found.
ns:RegisterEvent("CRITERIA_UPDATE", function()
	if not E:On() then E:Forget() return end
	ns.Debounce("explore:criteria", 2, function()
		local m = E:Here()
		local before = m and state[m] and state[m].n
		E:Forget()
		local now = m and E:State(m)
		if now and before ~= now.n then E:Changed() end
	end)
end)

---------------------------------------------------------------------------
-- /nq explore
---------------------------------------------------------------------------
local MODE_WORDS = { on = "way", way = "way", zone = "zone", all = "zone", off = "off" }

ns:AddSlash("explore", function(rest)
	rest = (rest or ""):lower()
	if rest == "" then if ns.ExploreUI then ns.ExploreUI:Toggle() end return end   -- the window
	local want = MODE_WORDS[rest]
	if want then
		E:SetMode(want)
		ns.Print(want == "off" and TR["exploring: off."] or want == "way" and TR["exploring: areas on the way go into the guide."]
			or TR["exploring: every area left in your zone comes first, then the nearest zone with areas left."])
		return
	end
	E:Forget()
	local m = E:Here()
	if E:Zone(m) then
		local s = E:State(m)
		ns.Print(ns.Lf("%s: %d of %d areas found.", E.ZoneName(m), s.n, s.total))
		local left = {}
		for _, it in ipairs(E:Left(m)) do table.insert(left, E.Name(it.a)) end
		if #left > 0 then DEFAULT_CHAT_FRAME:AddMessage("   " .. ns.Lf("Left: %s", table.concat(left, ", "))) end
	else
		ns.Print(TR["This zone doesn't count for exploring."])
	end
	for _, c in ipairs(ns.ExploreData.continents) do
		local done, total = E:Continent(c)
		local rows = {}
		if rest == "list" then
			for _, zm in ipairs(c.zones) do
				local s = E:State(zm)
				if not s.done then table.insert(rows, string.format("%s %d/%d", E.ZoneName(zm), s.n, s.total)) end
			end
		end
		DEFAULT_CHAT_FRAME:AddMessage("   " .. ns.Lf("%s: %d of %d zones explored.", ContName(c), done, total)
			.. (#rows > 0 and ("  " .. table.concat(rows, ", ")) or ""))
	end
	DEFAULT_CHAT_FRAME:AddMessage("   " .. ns.Lf("Guide: %s. /nq explore opens the window; /nq explore way, zone or off; /nq explore list for the zones left.",
		E:Mode() == "off" and TR["Off"] or E:Mode() == "way" and TR["On the way"] or TR["Every area in this zone first"]))
end, "/nq explore [status|way|zone|off|list] - the exploring window (areas to discover for the Explore achievements); status says where you stand in chat; way, zone or off switch the guide's help")
