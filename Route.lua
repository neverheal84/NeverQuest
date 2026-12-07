-- NeverQuest Route: follows the paths a target actually needs (cave and building entrances,
-- tunnels, zone exits, flights) instead of a straight line.
--
-- For the active target, the next "leg" comes from, in order:
--   1. a flight plan, when flying between discovered flight masters is clearly faster
--   2. the game's own route: quest waypoints for quests, or the route Blizzard computes for
--      the tracked map pin (NeverQuest places that pin for non-quest targets)
--   3. a map link (cave, building or zone entrance) leading to the target's map
--   4. the way out of your zone toward the target's (Data/Crossings.lua), when it's in another zone
-- With no leg, the arrow points straight at the target.

local ADDON, ns = ...
local TR = ns.L
local R = {}
ns.Route = R

local FLY_SPEED = 30          -- yards per second on a flight path, roughly
local FLY_OVERHEAD = 25       -- seconds to talk to the flight master, take off and land
local TALK = 8                -- of those, seconds at the flight master before you're in the air
local MIN_FLIGHT_TRIP = 1200  -- straight-line yards before flights are considered
local DETOUR = 1.15           -- a walk is about this much longer than the straight line, where the ground isn't known
local MOUNT_CAST = 3          -- seconds to get on your mount
local SAME_SPOT = 8           -- a "waypoint" this close to the target is the target itself

R.speed = 7                   -- best ground speed seen this session (yards per second)
R.FLY_SPEED, R.FLY_OVERHEAD, R.MIN_FLIGHT_TRIP = FLY_SPEED, FLY_OVERHEAD, MIN_FLIGHT_TRIP  -- (the planner counts flights the same way)
R.TALK, R.DETOUR, R.MOUNT_CAST = TALK, DETOUR, MOUNT_CAST

local function Num(v) return ns.Num(v) end
local function Text(v)
	if type(v) ~= "string" or ns.IsSecret(v) or v == "" then return nil end
	return v
end

---------------------------------------------------------------------------
-- Game routes
---------------------------------------------------------------------------
-- Next waypoint the game has for a quest (cave entrance, tunnel, zone exit, boat...).
function R.QuestLeg(questID)
	if not questID or not ns.db.nav.paths then return nil end
	local m, x, y = C_QuestLog.GetNextWaypoint(questID)
	x, y = Num(x), Num(y)
	if not m or not x or not y then return nil end
	return { m = m, x = x, y = y, text = Text(C_QuestLog.GetNextWaypointText(questID)), kind = "path" }
end

-- Next waypoint of the route Blizzard computes for the tracked map pin. Only meaningful while
-- the tracked pin is the one NeverQuest placed for this target.
function R.NativeLeg()
	if not ns.db.nav.paths or not ns.Nav.ownsUserWaypoint or not C_SuperTrack.IsSuperTrackingUserWaypoint() then return nil end
	local pm = C_Map.GetBestMapForUnit("player")
	if not pm then return nil end
	for _, m in ipairs({ pm, ns.Nav.GetZoneMap(pm) }) do
		local x, y, text = C_Navigation.GetNextWaypointForMap(m)
		x, y = Num(x), Num(y)
		if x and y then return { m = m, x = x, y = y, text = Text(text), kind = "path" } end
	end
end

-- Map links (entrances to caves, buildings and neighbouring maps) that lead toward the target's map.
function R.LinkLeg(tm)
	if not ns.db.nav.paths or not tm then return nil end
	local pm = C_Map.GetBestMapForUnit("player")
	if not pm or pm == tm then return nil end
	local wanted, id, guard = {}, tm, 0
	while id and id > 0 and guard < 6 do
		wanted[id] = true
		local info = C_Map.GetMapInfo(id)
		id, guard = info and info.parentMapID, guard + 1
	end
	local searched = {}
	for _, m in ipairs({ pm, ns.Nav.GetZoneMap(pm) }) do
		if not searched[m] then
			searched[m] = true
			for _, link in ipairs(C_Map.GetMapLinksForMap(m) or {}) do
				if link.linkedUiMapID and wanted[link.linkedUiMapID] and link.linkedUiMapID ~= m and link.position then
					local x, y = link.position:GetXY()
					if Num(x) and Num(y) then
						return { m = m, x = x, y = y, text = "Go to " .. (Text(link.name) or ns.Nav.MapName(link.linkedUiMapID)), kind = "link" }
					end
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- Flight paths
---------------------------------------------------------------------------
local nodeCache = {}

-- Which flight masters this character can actually fly to.
--
-- The world map's list of flight masters says whether each one is discovered, but that list
-- also holds places you cannot fly to at all: points the game keeps for scripted flights, other
-- factions' masters it does not mark as such, and on some clients nodes whose "undiscovered"
-- flag is simply never set. Planning from it sent people to fly to places with no flight master.
--
-- So the authority is the flight map itself. Every time you open it at a flight master, the
-- masters it shows as reachable from there are remembered for this character, and a new flight
-- path you discover is added on the spot. Flights are only planned between masters on that list.
-- Until you have opened a flight map once, no flights are suggested at all.
local function Known()
	ns.char.taxiKnown = ns.char.taxiKnown or { ids = {}, names = {} }
	return ns.char.taxiKnown
end
R.TaxiKnown = Known

function R.Usable(node)
	local k = Known()
	return node and ((node.id and k.ids[node.id]) or (node.name and k.names[node.name])) and true or false
end

-- Reads the open flight map. Answers how many masters were added.
function R.LearnTaxiMap()
	local k = Known()
	local added = 0
	local function Add(id, name)
		local new = false
		if id and not k.ids[id] then k.ids[id], new = true, true end
		if name and not k.names[name] then k.names[name], new = true, true end
		if new then added = added + 1 end
	end
	local mapID = GetTaxiMapID and ns.SafeCall(GetTaxiMapID)
	local S = Enum and Enum.FlightPathState
	if C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and mapID and S then
		for _, info in ipairs(ns.SafeCall(C_TaxiMap.GetAllTaxiNodes, mapID) or {}) do
			if info.state == S.Current or info.state == S.Reachable then Add(info.nodeID, Text(info.name)) end
		end
	end
	-- The older way the flight map tells it: by name, one node at a time.
	if NumTaxiNodes and TaxiNodeGetType and TaxiNodeName then
		for i = 1, (Num(ns.SafeCall(NumTaxiNodes)) or 0) do
			local kind = ns.SafeCall(TaxiNodeGetType, i)
			if kind == "CURRENT" or kind == "REACHABLE" then Add(nil, Text(ns.SafeCall(TaxiNodeName, i))) end
		end
	end
	wipe(nodeCache)
	return added
end

-- "New flight path discovered!": the master you are standing at is now yours.
function R.LearnHere()
	local pm, px, py = ns.Nav.GetPlayerPosition()
	local cont = pm and ns.Nav.GetContinentMap(pm)
	if not cont then return false end
	local best, bestD
	for _, info in ipairs(ns.SafeCall(C_TaxiMap.GetTaxiNodesForMap, cont) or {}) do
		if info.position then
			local x, y = info.position:GetXY()
			local d = Num(x) and Num(y) and ns.Nav.DistanceBetween(pm, px, py, cont, x, y)
			if d and d < 120 and (not bestD or d < bestD) then best, bestD = info, d end
		end
	end
	if not best then return false end
	local k = Known()
	if best.nodeID then k.ids[best.nodeID] = true end
	if Text(best.name) then k.names[Text(best.name)] = true end
	wipe(nodeCache)
	return true
end

-- Flight masters this character can fly to, in continent map coordinates.
function R.KnownNodes(continentMap)
	local cached = nodeCache[continentMap]
	if cached and GetTime() - cached.t < 30 then return cached.nodes end
	local nodes = {}
	local faction = UnitFactionGroup("player")
	local F = Enum.FlightPathFaction
	for _, info in ipairs(C_TaxiMap.GetTaxiNodesForMap(continentMap) or {}) do
		local ok = info.isUndiscovered ~= true and R.Usable({ id = info.nodeID, name = Text(info.name) })
		if ok and F and info.faction == F.Horde then ok = faction == "Horde" end
		if ok and F and info.faction == F.Alliance then ok = faction == "Alliance" end
		if ok and info.position then
			local x, y = info.position:GetXY()
			if Num(x) and Num(y) then
				table.insert(nodes, { id = info.nodeID, name = Text(info.name) or "flight master", m = continentMap, x = x, y = y })
			end
		end
	end
	nodeCache[continentMap] = { t = GetTime(), nodes = nodes }
	return nodes
end

local function Nearest(nodes, m, x, y)
	local best, bestD
	for _, n in ipairs(nodes) do
		local d = ns.Nav.DistanceBetween(m, x, y, n.m, n.x, n.y)
		if d < math.huge and (not bestD or d < bestD) then best, bestD = n, d end
	end
	return best, bestD
end

---------------------------------------------------------------------------
-- How long things take
---------------------------------------------------------------------------
-- Flight times: the game doesn't tell an addon how long a flight takes, so every flight you
-- take is timed (Route.lua's landing handler) and kept for all your characters. A flight you
-- haven't taken is estimated from the straight line between its two flight masters, at the
-- speed your timed flights have actually averaged over their straight lines (turns, take-off
-- and landing included). Until there's one timed flight, a rough 30 yards a second plus
-- take-off and landing.
function R.FlightKey(fromName, toName)
	return (fromName and toName) and (fromName .. ">" .. toName) or nil
end

-- Seconds in the air for yards of straight line, by what your flights have averaged.
function R.AirSecs(yards, landing)
	local c = ns.db.flightCalib
	if c and (c.s or 0) >= 20 and (c.yd or 0) > 0 then return yards * c.s / c.yd end
	return yards / FLY_SPEED + (landing or (FLY_OVERHEAD - TALK))
end

-- Seconds a flight from one master to another takes in the air, and whether it was timed (true)
-- or is an estimate. hop: straight yards between them, for the estimate.
function R.FlightSecs(fromName, toName, hop)
	local times = ns.db.flightTimes or {}
	local known = times[R.FlightKey(fromName, toName) or ""]
	if known then return known, true end
	-- The way back is the same flight in reverse, near enough.
	local back = times[R.FlightKey(toName, fromName) or ""]
	if back then return back, false end
	if not hop or hop == math.huge then return nil end
	return R.AirSecs(hop), false
end

-- Your mount's speed, once you've ridden it (kept per character), or nil.
function R.MountSpeed()
	local s = ns.char and ns.Num(ns.char.mountSpeed)
	return s and s > 7.5 and s or nil
end

-- How fast you can cover ground right now: running, mounted, in travel form...
function R.GroundSpeed()
	if UnitOnTaxi("player") then return R.MountSpeed() or 7 end
	local _, run = GetUnitSpeed("player")
	run = Num(run) or 7
	return math.max(7, math.min(run, 40))
end

function R.Mounted()
	return (IsMounted and ns.SafeCall(IsMounted)) and true or false
end

-- Seconds to cover ground: walk yards when the ground is known, else the straight line plus a bit.
function R.GroundSecs(straight, walk, speed)
	if not straight then return nil end
	return (walk or straight * DETOUR) / (speed or R.GroundSpeed())
end

-- Returns a flight plan for reaching the target, or nil when walking/riding is as good.
function R.PlanFlight(t)
	if not ns.db.nav.flights then return nil end
	local pm, px, py = ns.Nav.GetPlayerPosition()
	if not pm then return nil end
	local cont = ns.Nav.GetContinentMap(pm)
	if not cont or cont ~= ns.Nav.GetContinentMap(t.m) then return nil end
	local direct = ns.Nav.DistanceBetween(pm, px, py, t.m, t.x, t.y)
	if direct == math.huge or direct < MIN_FLIGHT_TRIP then return nil end
	local nodes = R.KnownNodes(cont)
	if #nodes < 2 then return nil end
	local from, toFrom = Nearest(nodes, pm, px, py)
	local to, toTarget = Nearest(nodes, t.m, t.x, t.y)
	if not from or not to or from.id == to.id then return nil end
	local hop = ns.Nav.DistanceBetween(from.m, from.x, from.y, to.m, to.x, to.y)
	local speed = math.max(7, R.speed)
	-- The walk as it really goes when the ways between zones are known (round a mountain range,
	-- say), else the straight line.
	local walk = R:GroundYards(t)
	local walkTime = math.max(direct, walk or 0) / speed
	local air = R.FlightSecs(from.name, to.name, hop) or (hop / FLY_SPEED + FLY_OVERHEAD - TALK)
	local flyTime = toFrom / speed + TALK + air + toTarget / speed
	if flyTime < walkTime * 0.75 and walkTime - flyTime > 30 then
		return { from = from, to = to, hop = hop, saves = walkTime - flyTime }
	end
end

---------------------------------------------------------------------------
-- Walking between zones
---------------------------------------------------------------------------
-- 1.28.30: with the target in another zone, and no flight, game route or map link to follow, the
-- arrow pointed straight at it: over the mountains from Kargath to the Riverglades, though the way
-- is east through the Badlands and down through the gap in its southern edge. Data/Crossings.lua
-- has every way from one zone into the next (open ground or a tunnel) and the walk between every
-- two ways of a zone. The arrow now leads to the way out of your zone that makes the shortest
-- walk, then on through the next zone's, to the target. The walk from you to each way out, and
-- from each way into the target's zone to the target, is measured over the ground (Paths.lua's
-- Reach) once it's ready, a moment after the target or your zone changes; until then a straight
-- line plus a bit. No way known (an island, a city's inside), no leg: straight at it as before.
local ARRIVE = 30            -- yards from a way across: on to what comes after it
local REACH_YOU = 100        -- yards you walk before the walk from you is measured again
local TUNNEL_SIDE = 1.3      -- inside a tunnel: within this much of its length from both ends, head for the far end
-- A city's inside has no ground data: its zone outside stands in for it.
local CITY = { [1453] = 1429, [1454] = 1411, [1455] = 1426, [1456] = 1412, [1457] = 1438, [1458] = 1420 }

local ground   -- ns.Crossings unpacked on first use: { nodes = { [id] = node }, byZone = { [zone] = { ids, d } } }

-- Each way across has two ends, one in each zone: nodes 2i - 1 and 2i, each knowing the other.
local function Ground()
	if ground ~= nil then return ground or nil end
	local C = ns.Crossings
	if not (C and C.gates and C.walks) then ground = false return nil end
	local nodes, byZone, g = {}, {}, C.gates
	for i = 0, #g / 7 - 1 do
		local b, len = i * 7, g[i * 7 + 7]
		local a = { id = 2 * i + 1, other = 2 * i + 2, zone = g[b + 1], x = g[b + 2] / 100, y = g[b + 3] / 100, len = len }
		local o = { id = 2 * i + 2, other = 2 * i + 1, zone = g[b + 4], x = g[b + 5] / 100, y = g[b + 6] / 100, len = len }
		nodes[a.id], nodes[o.id] = a, o
	end
	for zone, w in pairs(C.walks) do
		local ids, tri, d = {}, w[2], {}
		for k, gi in ipairs(w[1]) do
			local a = nodes[2 * gi - 1]
			ids[k] = (a and a.zone == zone) and a.id or 2 * gi
			d[k] = {}
		end
		local t = 0
		for i = 1, #ids do
			for j = i + 1, #ids do
				t = t + 1
				local v = tri[t]
				v = (v and v >= 0) and v * 10 or nil
				d[i][j], d[j][i] = v, v
			end
		end
		for k, id in ipairs(ids) do if nodes[id] then nodes[id].k = k end end
		byZone[zone] = { ids = ids, d = d }
	end
	ground = { nodes = nodes, byZone = byZone }
	return ground
end
R.Ground = Ground

-- A zone the crossings know for a map (a cave's or building's zone; a city's outside), and the point
-- in that zone's coordinates.
local function GroundZone(G, m, x, y)
	local z = ns.Nav.GetZoneMap(m)
	if not G.byZone[z] and CITY[z] then z = CITY[z] end
	if not G.byZone[z] then return nil end
	if z ~= m then
		x, y = ns.Nav.TranslatePoint(m, x, y, z)
		if not x then return nil end
	end
	return z, x, y
end

-- Yards from a point to each way of its zone: walked when Paths.lua has measured it (key: which
-- Reach walk), else straight plus a bit. The second return is true when walked.
local function Ends(G, zone, x, y, key, tol)
	local P = ns.Paths
	local f = P and P.Reach and P:Reach(key, zone, x, y, tol)
	local ids, out, walked = G.byZone[zone].ids, {}, false
	if f then
		for _, id in ipairs(ids) do
			local n = G.nodes[id]
			local v = P:ReachYards(f, n.x, n.y)
			out[id] = v
			if v then walked = true end
		end
	end
	if not walked then
		for _, id in ipairs(ids) do
			local n = G.nodes[id]
			local d = ns.Nav.DistanceBetween(zone, x, y, zone, n.x, n.y)
			out[id] = d < math.huge and d * DETOUR or nil
		end
	end
	return out, walked
end

-- Back from the target over the ways: how far each way's end is from the target, walking, and
-- what comes next from it on the way there (nil: the target).
local function Toward(G, ends)
	local dist, nxt, done = {}, {}, {}
	local heap, n = {}, 0
	local function Push(id, d)
		n = n + 1
		local i = n
		while i > 1 do
			local p = math.floor(i / 2)
			if heap[p][2] <= d then break end
			heap[i] = heap[p]
			i = p
		end
		heap[i] = { id, d }
	end
	local function Pop()
		local top, last = heap[1], heap[n]
		heap[n] = nil
		n = n - 1
		local i = 1
		while true do
			local c = i * 2
			if c > n then break end
			if c < n and heap[c + 1][2] < heap[c][2] then c = c + 1 end
			if heap[c][2] >= last[2] then break end
			heap[i] = heap[c]
			i = c
		end
		if n > 0 then heap[i] = last end
		return top[1], top[2]
	end
	local function Relax(id, d, from)
		if not done[id] and (not dist[id] or d < dist[id]) then dist[id], nxt[id] = d, from Push(id, d) end
	end
	for id, d in pairs(ends) do Relax(id, d, nil) end
	while n > 0 do
		local u, d = Pop()
		if not done[u] and d <= dist[u] then
			done[u] = true
			local node = G.nodes[u]
			Relax(node.other, d + node.len, u)                    -- across the way (a tunnel's length on)
			local z = G.byZone[node.zone]
			local row = node.k and z.d[node.k]
			if row then
				for k, id in ipairs(z.ids) do
					local v = row[k]
					if v then Relax(id, d + v, u) end           -- to another way of the same zone
				end
			end
		end
	end
	return dist, nxt
end

local function GroundKey(t)
	return t and (t.key or string.format("%d:%.4f:%.4f", t.m or 0, t.x or 0, t.y or 0)) or nil
end

-- The walk to the target through the ways between zones, from where you stand: nil when you're in
-- the target's zone, either zone has no ways, or no way leads there. Otherwise
-- { total = yards, seq = { the ways' ends in order, starting with the way out of your zone } }.
function R:GroundPlan(t)
	-- (ns.Paths.paused: the test harness, whose older sections were written against straight lines)
	if not t or not t.m or not ns.db.nav.paths or (ns.Paths and ns.Paths.paused) then return nil end
	local G = Ground()
	if not G then return nil end
	local m = C_Map.GetBestMapForUnit("player")
	local px, py = ns.Nav.PlayerXY(m)
	if not px then return nil end
	local pz, tz, tx, ty
	pz, px, py = GroundZone(G, m, px, py)
	tz, tx, ty = GroundZone(G, t.m, t.x, t.y)
	if not pz or not tz or pz == tz then return nil end
	-- From the target: worked out again only when the target or how its end was measured changes.
	local ends, walked = Ends(G, tz, tx, ty, "target", 5)
	local key = GroundKey(t) .. (walked and ":w" or ":s")
	local back = self.groundBack
	if not back or back.key ~= key then
		local dist, nxt = Toward(G, ends)
		back = { key = key, dist = dist, nxt = nxt }
		self.groundBack = back
	end
	local starts = Ends(G, pz, px, py, "you", REACH_YOU)
	local best, bestT, inside
	for _, id in ipairs(G.byZone[pz].ids) do
		local node = G.nodes[id]
		local rest = back.dist[node.other]
		local s = starts[id]
		if rest and s then
			local tot = s + node.len + rest
			if not bestT or tot < bestT then best, bestT, inside = node, tot, false end
			-- Inside a tunnel (between its two ends, near enough the line between them): on to the far end.
			if node.len > 0 then
				local o = G.nodes[node.other]
				local span = ns.Nav.DistanceBetween(node.zone, node.x, node.y, o.zone, o.x, o.y)
				local a = ns.Nav.DistanceBetween(pz, px, py, node.zone, node.x, node.y)
				local b = ns.Nav.DistanceBetween(pz, px, py, o.zone, o.x, o.y)
				if span < math.huge and a + b <= span * TUNNEL_SIDE then
					local via = b * DETOUR + rest
					if via < bestT then best, bestT, inside = node, via, true end
				end
			end
		end
	end
	if not best then return nil end
	local seq = { best }
	local u = best.other
	while u and #seq < 40 do
		seq[#seq + 1] = G.nodes[u]
		u = back.nxt[u]
	end
	return { total = bestT, seq = seq, inside = inside, pz = pz, tz = tz, dist = back.dist }
end

-- (1.29.2) The ways between zones from one spot to another, neither of them where you stand (two
-- stops of the route): the ends to walk through, in order, as { { m, x, y } ... }, or nil when
-- both are in one zone or no way is known. So the route line on the maps leaves a zone by its way
-- out, as the arrow does, instead of going straight over the mountains to a stop in the next zone.
-- Measured on foot where Paths.lua has the walk to a spot, else straight plus a bit; kept a few
-- seconds, since the maps ask on every redraw.
local betweenCache, BETWEEN_KEEP = {}, 5
function R:GroundBetween(am, ax, ay, bm, bx, by)
	if not (am and ax and bm and bx) or not ns.db.nav.paths or (ns.Paths and ns.Paths.paused) then return nil end
	local G = Ground()
	if not G then return nil end
	local key = string.format("%d:%.4f:%.4f>%d:%.4f:%.4f", am, ax, ay, bm, bx, by)
	local now = GetTime()
	local hit = betweenCache[key]
	if hit and now - hit.t < BETWEEN_KEEP then return hit.v or nil end
	local az, bz
	az, ax, ay = GroundZone(G, am, ax, ay)
	bz, bx, by = GroundZone(G, bm, bx, by)
	local out
	if az and bz and az ~= bz then
		local P = ns.Paths
		local function Ends2(zone, x, y)
			local e = {}
			for _, id in ipairs(G.byZone[zone].ids) do
				local n = G.nodes[id]
				local v = P and P.Yards and P:Yards(zone, n.x, n.y, x, y)
				if not v then
					local d = ns.Nav.DistanceBetween(zone, x, y, zone, n.x, n.y)
					v = d < math.huge and d * DETOUR or nil
				end
				e[id] = v
			end
			return e
		end
		local dist, nxt = Toward(G, Ends2(bz, bx, by))
		local starts = Ends2(az, ax, ay)
		local best, bestT
		for _, id in ipairs(G.byZone[az].ids) do
			local node = G.nodes[id]
			local rest, s = dist[node.other], starts[id]
			if rest and s and (not bestT or s + node.len + rest < bestT) then best, bestT = node, s + node.len + rest end
		end
		if best then
			out = {}
			local u, n = best.id, 0
			while u and n < 40 do
				local node = G.nodes[u]
				out[#out + 1] = { m = node.zone, x = node.x, y = node.y }
				u = (n == 0) and best.other or nxt[u]
				n = n + 1
			end
		end
	end
	-- (a few hundred pairs at most in a session; dropped wholesale past that)
	local size = 0
	for _ in pairs(betweenCache) do size = size + 1 if size > 300 then betweenCache = {} break end end
	betweenCache[key] = { t = now, v = out or false }
	return out
end

-- Walking yards to the target through the ways between zones, or nil (the flight planner's measure).
function R:GroundYards(t)
	local plan = self:GroundPlan(t)
	return plan and plan.total or nil
end

-- The arrow's next leg through the ways between zones, or nil.
function R:GroundLeg(t)
	local plan = self:GroundPlan(t)
	if not plan then return nil end
	local seq, i = plan.seq, plan.inside and 2 or 1
	-- At a way across already (its far end too, for open ground): on to what comes after it.
	while seq[i] do
		local d = ns.Nav.Distance(seq[i].zone, seq[i].x, seq[i].y)
		if not d or d > ARRIVE then break end
		i = i + 1
	end
	local aim = seq[i]
	if not aim then return nil end
	-- Named for the zone it leads into: the first end past it in another zone than yours.
	local into = aim.zone
	for j = i, #seq do
		if seq[j].zone ~= plan.pz then into = seq[j].zone break end
	end
	local tunnel = aim.len > 0
	local rest = (i == 1) and (aim.len + (plan.dist[aim.other] or 0)) or plan.dist[aim.id]
	return { m = aim.zone, x = aim.x, y = aim.y, kind = "walk", rest = rest,
		text = tunnel and ns.Lf("Take the tunnel to %s", ns.Nav.MapName(into)) or ns.Lf("Walk to %s", ns.Nav.MapName(into)) }
end

---------------------------------------------------------------------------
-- Next leg for the active target
---------------------------------------------------------------------------
local function TargetKey(t)
	return t and (t.key or string.format("%d:%.4f:%.4f", t.m or 0, t.x or 0, t.y or 0)) or nil
end

-- A plan that says "fly from Darkshire" is worth nothing once you are no longer anywhere near
-- Darkshire. Walking to the flight master brings you closer, so only a jump the wrong way
-- counts: a different flight, a hearthstone, a portal, a boat, a spirit healer. Measured
-- against how far away you were when the plan was made, since being far from the origin is
-- the normal state of a plan that starts with "walk there".
local ORIGIN_DRIFT = 1500

function R:DropFlight()
	if not self.flight then return end
	self.flight, self.plannedFor, self.plannedAt = nil, nil, nil
	self.airborne = nil
	self:Invalidate()
end

-- Flight plans stick to a target once chosen, until you land or get close enough to go direct.
function R:FlightFor(t)
	local key = TargetKey(t)
	local f = self.flight
	if f and f.key ~= key then f, self.flight = nil, nil end
	if f then
		if f.landed then return nil end
		-- A plan made before a flight map showed what you can really fly to.
		if f.from and f.to and not (R.Usable(f.from) and R.Usable(f.to)) then
			self:DropFlight()
			f = nil
		end
	end
	if f then
		if f.from then
			local away = ns.Nav.Distance(f.from.m, f.from.x, f.from.y)
			if away and f.originDist and away > f.originDist + ORIGIN_DRIFT then
				ns.Debug("route: left the flight's starting point, planning again from here")
				self:DropFlight()
				f = nil
			end
		end
	end
	if f then
		local d = ns.Nav.Distance(t.m, t.x, t.y)
		if d and d < MIN_FLIGHT_TRIP * 0.6 then
			self.flight = { key = key, landed = true }
			return nil
		end
		return f
	end
	if self.plannedFor == key and GetTime() - (self.plannedAt or 0) < 15 then return nil end
	self.plannedFor, self.plannedAt = key, GetTime()
	local plan = R.PlanFlight(t)
	if plan then
		plan.key = key
		-- How far the origin was when this was planned, so a later jump away can be told from
		-- simply not having walked there yet.
		if plan.from then plan.originDist = ns.Nav.Distance(plan.from.m, plan.from.x, plan.from.y) end
		self.flight = plan
	end
	return plan
end

local function SameSpot(a, b)
	return ns.Nav.DistanceBetween(a.m, a.x, a.y, b.m, b.x, b.y) <= SAME_SPOT
end

function R:Compute(t)
	if not t or not t.m then return nil end
	if UnitOnTaxi("player") then
		local f = self.flight
		local air = self.airborne
		local dest = (air and air.to) or (f and not f.landed and f.to) or nil
		local text = (dest and dest.name) and ns.Lf("Flying to %s", dest.name) or TR["In flight"]
		local left, timed = self:FlightLeft()
		if left then text = text .. "  " .. ns.Lf("~%s left", ns.Duration(left)) end
		return { inFlight = true, text = text, left = left, timed = timed, dest = dest }
	end
	-- Ghosts can't take flights or follow quest routes: only cave and building entrances help.
	if t.src == "corpse" then return R.LinkLeg(t.m) end
	local f = self:FlightFor(t)
	if f and f.from then
		return { m = f.from.m, x = f.from.x, y = f.from.y, kind = "flight", node = f.from, dest = f.to,
			text = ns.Lf("Fly from %s to %s", f.from.name, f.to.name) }
	end
	local leg
	if t.questID and C_QuestLog.IsOnQuest(t.questID) then
		leg = R.QuestLeg(t.questID)
	else
		leg = R.NativeLeg()
	end
	-- A waypoint at the target itself still carries useful directions ("Take the tunnel...").
	if leg and (not SameSpot(leg, t) or leg.text) then return leg end
	return R.LinkLeg(t.m) or self:GroundLeg(t)
end

-- Cached for half a second; events that change routes clear the cache.
function R:Leg(t)
	local key = TargetKey(t)
	local now = GetTime()
	if self.cache and self.cache.key == key and now - self.cache.t < 0.5 then return self.cache.leg end
	local leg = self:Compute(t)
	local legKey = leg and (leg.inFlight and "flight" or string.format("%s:%d:%.3f:%.3f", leg.kind or "", leg.m or 0, leg.x or 0, leg.y or 0)) or "none"
	self.cache = { key = key, t = now, leg = leg }
	if legKey ~= self.lastLegKey then
		self.lastLegKey = legKey
		ns.Debug("route: " .. (leg and (leg.text or leg.kind or "next waypoint") or "straight to target"))
		ns:SendMessage("ROUTE_CHANGED", leg)
	end
	return leg
end

function R:Invalidate()
	self.cache = nil
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
for _, event in ipairs({ "SUPER_TRACKING_PATH_UPDATED", "SUPER_TRACKING_CHANGED", "WAYPOINT_UPDATE", "QUEST_POI_UPDATE",
	"ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_CONTROL_GAINED", "PLAYER_CONTROL_LOST" }) do
	ns:RegisterEvent(event, function() R:Invalidate() end)
end

ns:RegisterEvent("TAXI_NODE_STATUS_CHANGED", function() wipe(nodeCache) R:Invalidate() end)
ns:RegisterEvent("UI_INFO_MESSAGE", function(_, _, msg)
	if msg ~= nil and msg == ERR_NEWTAXIPATH then
		if R.LearnHere() then R:Invalidate() end
	end
end)

-- How long each flight takes isn't something the game tells an addon, so it's timed: the first
-- time you fly a planned leg it's measured, and from then on the arrow counts it down.
local function FlightKey(f)
	return (f and f.from and f.to) and R.FlightKey(f.from.name, f.to.name) or nil
end

-- Seconds left in the air and whether that's from a timed flight (true) or an estimate from how
-- far there is still to go (false); nil when the destination isn't known.
function R:FlightLeft()
	local t = self.airborne
	if not t then return nil end
	local known = ns.db.flightTimes[t.key]
	if known then return math.max(0, known - (GetTime() - t.start)), true end
	local to = t.to
	if to and to.m then
		local d = ns.Nav.Distance(to.m, to.x, to.y)
		if d and d < math.huge then return R.AirSecs(d, 5), false end
	end
	return nil
end

-- Which flight you chose at the flight map, so any flight is timed and counted down, not only
-- the ones the route suggested. The master you're at is the known one nearest you.
-- The flight map and the world map can name a master a little differently ("Goldshire, Elwynn"
-- and "Goldshire, Elwynn Forest"): the same name, or failing that the only one with the same
-- place before the comma.
local function NodeNamed(nodes, name)
	for _, n in ipairs(nodes) do if n.name == name then return n end end
	local place = name:match("^([^,]+)")
	local found
	for _, n in ipairs(nodes) do
		if type(n.name) == "string" and n.name:match("^([^,]+)") == place then
			if found then return nil end
			found = n
		end
	end
	return found
end
local AT_MASTER = 200   -- yards: the master you're flying from is one you're standing at
function R.OnTakeTaxi(slot)
	local name = TaxiNodeName and Text(ns.SafeCall(TaxiNodeName, slot))
	if not name then return end
	local pm, px, py = ns.Nav.GetPlayerPosition()
	local cont = pm and ns.Nav.GetContinentMap(pm)
	local nodes = cont and R.KnownNodes(cont) or {}
	local from, fromD
	if pm then from, fromD = Nearest(nodes, pm, px, py) end
	-- (a flight from a master that isn't among the ones known isn't timed under another's name)
	if not fromD or fromD > AT_MASTER then from = nil end
	local to = NodeNamed(nodes, name) or { name = name }
	R.taking = { from = from, to = to, at = GetTime() }
end
if hooksecurefunc and TakeTaxiNode then
	hooksecurefunc("TakeTaxiNode", function(slot) ns.SafeCall(R.OnTakeTaxi, slot) end)
end

ns:RegisterEvent("PLAYER_CONTROL_LOST", function()
	ns.After(0.5, function()
		if not UnitOnTaxi("player") then return end
		local tk = R.taking
		R.taking = nil
		if tk and tk.from and tk.to and GetTime() - tk.at < 15 then
			R.airborne = { key = R.FlightKey(tk.from.name, tk.to.name), start = GetTime(), from = tk.from, to = tk.to }
			return
		end
		local f = R.flight
		local key = FlightKey(f)
		if key and not f.landed then
			R.airborne = { key = key, start = GetTime(), from = f.from, to = f.to }
		end
	end)
end)

-- A timed flight also says how fast flights go over their straight line, for the ones you
-- haven't taken. Older flights count for less as new ones come in.
local function Calibrate(air, took)
	local a, b = air.from, air.to
	if not (a and b and a.m and b.m) then return end
	local hop = ns.Nav.DistanceBetween(a.m, a.x, a.y, b.m, b.x, b.y)
	if not hop or hop == math.huge or hop < 300 then return end
	local c = ns.db.flightCalib
	c.yd, c.s = (c.yd or 0) + hop, (c.s or 0) + took
	if c.s > 3600 then c.yd, c.s = c.yd / 2, c.s / 2 end
end

-- Landing ends the flight leg; the next leg (or the target itself) takes over.
ns:RegisterEvent("PLAYER_CONTROL_GAINED", function()
	ns.After(1, function()
		local f = R.flight
		local air = R.airborne
		if UnitOnTaxi("player") then return end
		R.airborne = nil
		if air and air.key and air.to and air.to.m then
			local d = ns.Nav.Distance(air.to.m, air.to.x, air.to.y)
			if d and d < 250 then
				-- Landed where it was going: that's a clean timing (the 1s is this handler's own delay).
				local took = math.floor(GetTime() - air.start - 1 + 0.5)
				if took >= 10 and took <= 1500 then
					ns.db.flightTimes[air.key] = took
					Calibrate(air, took)
				end
			end
		end
		if f and not f.landed and f.to then
			local d = ns.Nav.Distance(f.to.m, f.to.x, f.to.y)
			if d and d < 250 then
				R.flight = { key = f.key, landed = true }
				R:Invalidate()
			elseif air then
				-- You flew, but not to where the plan was sending you. Wherever you have ended
				-- up, the old plan is spent: work the route out again from here.
				ns.Debug("route: landed somewhere else, planning again from here")
				R:DropFlight()
			end
		end
	end)
end)

-- At the flight master: learn what can be reached from here, then remind which flight to take.
ns:RegisterEvent("TAXIMAP_OPENED", function()
	R.LearnTaxiMap()
	local f = R.flight
	if f and f.to and not f.landed and not (R.Usable(f.from) and R.Usable(f.to)) then
		R:DropFlight()
		f = nil
	end
	if f and f.to and not f.landed then
		ns.Alert(ns.Lf("Fly to %s", f.to.name), 0.4, 0.8, 1)
	end
end)

-- /nq flights: what's been timed.
ns:AddSlash("flights", function(rest)
	if (rest or ""):lower() == "reset" then
		wipe(ns.db.flightTimes)
		ns.db.flightCalib.yd, ns.db.flightCalib.s = 0, 0
		ns.Print(TR["flight times forgotten. Your next flights are timed again."])
		return
	end
	local list = {}
	for k, v in pairs(ns.db.flightTimes) do list[#list + 1] = { k = k, v = v } end
	table.sort(list, function(a, b) return a.k < b.k end)
	if #list == 0 then
		ns.Print(TR["no flights timed yet. Every flight you take is timed, for all your characters, and from then on the arrow shows how long it takes and counts it down."])
		return
	end
	ns.Print(ns.Pl(#list, "%d flight timed (others are estimated from these):", "%d flights timed (others are estimated from these):", #list))
	for _, e in ipairs(list) do
		DEFAULT_CHAT_FRAME:AddMessage("   " .. (e.k:gsub(">", " to ")) .. ": " .. ns.Duration(e.v))
	end
end, "/nq flights - flight times NeverQuest has timed on your flights (/nq flights reset forgets them)")

-- Remember the fastest ground speed seen (mounted speed once you have a mount), and your
-- mount's speed for next time.
ns.Ticker(2, "Route speed", function()
	if not ns.ready or UnitOnTaxi("player") then return end
	local _, runSpeed = GetUnitSpeed("player")
	runSpeed = Num(runSpeed)
	if runSpeed and runSpeed > 7.5 and runSpeed < 40 and R.Mounted() and runSpeed > (ns.char.mountSpeed or 0) then
		ns.char.mountSpeed = runSpeed
	end
	local mount = R.MountSpeed()
	if mount and mount > R.speed then R.speed = mount end
	if runSpeed and runSpeed > R.speed and runSpeed < 40 then R.speed = runSpeed end
end)
