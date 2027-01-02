-- NeverQuest Nav: waypoint arrow, /way command and position math.

local ADDON, ns = ...
local TR = ns.L
local Nav = {}
ns.Nav = Nav

local atan2, sqrt, abs, pi, floor = math.atan2, math.sqrt, math.abs, math.pi, math.floor
local TWO_PI = pi * 2

---------------------------------------------------------------------------
-- Map helpers
---------------------------------------------------------------------------
local continentCache, zoneCache = {}, {}

-- Walks up the map tree until it finds a map of the requested type.
local function FindAncestor(mapID, wantedType, cache)
	if not mapID then return nil end
	local cached = cache[mapID]
	if cached ~= nil then return cached or nil end
	local id, guard = mapID, 0
	while id and id > 0 and guard < 12 do
		local info = C_Map.GetMapInfo(id)
		if not info then break end
		if info.mapType == wantedType then
			cache[mapID] = id
			return id
		end
		if info.mapType == Enum.UIMapType.World or info.mapType == Enum.UIMapType.Cosmic then break end
		id, guard = info.parentMapID, guard + 1
	end
	cache[mapID] = false
	return nil
end

function Nav.GetContinentMap(mapID)
	return FindAncestor(mapID, Enum.UIMapType.Continent, continentCache)
end

-- Zone map for any map (caves and buildings resolve to their zone).
function Nav.GetZoneMap(mapID)
	return FindAncestor(mapID, Enum.UIMapType.Zone, zoneCache) or mapID
end

function Nav.MapName(mapID)
	local info = mapID and C_Map.GetMapInfo(mapID)
	return info and info.name or "?"
end

-- Player position on a specific map, or nil if not available there.
function Nav.PlayerXY(mapID)
	if not mapID then return end
	local pos = C_Map.GetPlayerMapPosition(mapID, "player")
	if not pos then return end
	local x, y = pos:GetXY()
	if not x or ns.IsSecret(x) or ns.IsSecret(y) or (x == 0 and y == 0) then return end
	return x, y
end

function Nav.GetPlayerPosition()
	local mapID = C_Map.GetBestMapForUnit("player")
	local x, y = Nav.PlayerXY(mapID)
	if x then return mapID, x, y end
end

-- Converts a point from one map's coordinates to another map's coordinates.
function Nav.TranslatePoint(fromMap, x, y, toMap)
	if fromMap == toMap then return x, y end
	local continentID, world = C_Map.GetWorldPosFromMapPos(fromMap, CreateVector2D(x, y))
	if not continentID or not world then return end
	local _, pos = C_Map.GetMapPosFromWorldPos(continentID, world, toMap)
	if not pos then return end
	return pos:GetXY()
end

-- Distance (yards) and direction from the player to a map point.
-- Direction is counter-clockwise from north, the same convention as GetPlayerFacing().
-- Third return is true when the point is on another continent.
function Nav.Vector(tMap, tx, ty)
	if not tMap or not tx or not ty then return end
	local ref = tMap
	local px, py = Nav.PlayerXY(tMap)
	local x, y = tx, ty
	if not px then
		local pMap = C_Map.GetBestMapForUnit("player")
		local c1, c2 = Nav.GetContinentMap(pMap), Nav.GetContinentMap(tMap)
		if not c1 or not c2 then return end
		if c1 ~= c2 then return nil, nil, true end
		ref = c1
		px, py = Nav.PlayerXY(ref)
		if not px then return end
		x, y = Nav.TranslatePoint(tMap, tx, ty, ref)
		if not x then return end
	end
	local w, h = C_Map.GetMapWorldSize(ref)
	if not w or w <= 0 or not h or h <= 0 then return end
	local dx, dy = (x - px) * w, (y - py) * h
	return sqrt(dx * dx + dy * dy), atan2(-dx, -dy)
end

function Nav.Distance(m, x, y)
	local d = Nav.Vector(m, x, y)
	return d
end

-- Distance in yards between two map points (huge if on different continents).
function Nav.DistanceBetween(m1, x1, y1, m2, x2, y2)
	local ref = Nav.GetContinentMap(m1)
	if not ref or ref ~= Nav.GetContinentMap(m2) then return math.huge end
	local ax, ay = Nav.TranslatePoint(m1, x1, y1, ref)
	local bx, by = Nav.TranslatePoint(m2, x2, y2, ref)
	if not ax or not bx then return math.huge end
	local w, h = C_Map.GetMapWorldSize(ref)
	if not w or w <= 0 then return math.huge end
	local dx, dy = (bx - ax) * w, (by - ay) * h
	return sqrt(dx * dx + dy * dy)
end

---------------------------------------------------------------------------
-- Zone index (zone name lookup for /way and zone suggestions)
---------------------------------------------------------------------------
local zoneIndex

-- "The Riverglades", "Riverglades" and "riverglades" all match; so do "Shen'dralas" and "Shendralas".
local function Normalize(name)
	return (name:lower():gsub("^the ", ""):gsub("[^%w]", ""))
end

local function BuildZoneIndex()
	zoneIndex = { byName = {}, byNorm = {}, zones = {} }
	local T = Enum.UIMapType
	for id = 1, 5000 do
		local info = C_Map.GetMapInfo(id)
		if info and info.name and info.name ~= "" then
			local t = info.mapType
			if t == T.Zone or t == T.Continent or t == T.Micro or t == T.Dungeon or t == T.Orphan then
				local key = info.name:lower()
				local existing = zoneIndex.byName[key]
				if not existing or (t == T.Zone and existing.type ~= T.Zone) then
					zoneIndex.byName[key] = { id = id, type = t }
				end
				local norm = Normalize(info.name)
				local en = zoneIndex.byNorm[norm]
				if not en or (t == T.Zone and en.type ~= T.Zone) then
					zoneIndex.byNorm[norm] = { id = id, type = t, len = #norm }
				end
				if t == T.Zone then table.insert(zoneIndex.zones, id) end
			end
		end
	end
end

-- Read the game's map names again, and which zone and continent each map is in (tests; none of
-- it changes while you play).
function Nav.ForgetZones() zoneIndex = nil wipe(continentCache) wipe(zoneCache) end

-- strict: only the same name (or the same but for "The", spaces and punctuation), not the
-- nearest-starting one.
function Nav.FindZone(name, strict)
	if type(name) ~= "string" then return nil end
	if not zoneIndex then BuildZoneIndex() end
	name = name:lower():gsub("^%s+", ""):gsub("%s+$", "")
	local exact = zoneIndex.byName[name]
	if exact then return exact.id end
	local norm = Normalize(name)
	if norm == "" then return nil end
	local same = zoneIndex.byNorm[norm]
	if same then return same.id end
	if strict then return nil end
	local best, bestLen
	for key, entry in pairs(zoneIndex.byNorm) do
		if key:sub(1, #norm) == norm and (not bestLen or #key < bestLen) then
			best, bestLen = entry.id, #key
		end
	end
	return best
end

function Nav.GetZoneList()
	if not zoneIndex then BuildZoneIndex() end
	return zoneIndex.zones
end

---------------------------------------------------------------------------
-- Waypoints
---------------------------------------------------------------------------
Nav.guideTarget = nil

local function Key(wp)
	return wp and (wp.key or string.format("%s:%d:%.4f:%.4f", wp.src or "?", wp.m or 0, wp.x or 0, wp.y or 0)) or nil
end

-- While you're a ghost, the arrow points at your corpse (ahead of every other target).
local RESURRECT_YARDS = 35

function Nav:CorpseTarget()
	if not ns.db or not ns.db.arrow.corpse then return nil end
	local now = GetTime()
	if self.corpseCheck and now - self.corpseCheck < 0.5 then return self.corpse end
	self.corpseCheck = now
	self.corpse = nil
	if ns.SafeCall(UnitIsGhost, "player") ~= true or not C_DeathInfo then return nil end
	local m = C_Map.GetBestMapForUnit("player")
	if not m then return nil end
	-- Try the map you're on, then its zone and continent (a corpse in a cave from outside it).
	for _, id in ipairs({ m, Nav.GetZoneMap(m), Nav.GetContinentMap(m) }) do
		local pos = ns.SafeCall(C_DeathInfo.GetCorpseMapPosition, id)
		if pos then
			local x, y = pos:GetXY()
			x, y = ns.Num(x), ns.Num(y)
			if x and y and not (x == 0 and y == 0) then
				local d = Nav.Distance(id, x, y)
				local close = d and d <= RESURRECT_YARDS
				self.corpse = { m = id, x = x, y = y, src = "corpse", key = "corpse", arrive = false,
					title = close and TR["Your corpse: close enough to resurrect"] or TR["Your corpse"] }
				return self.corpse
			end
		end
	end
	return nil
end

function Nav:GetActive()
	return self:CorpseTarget() or ns.char.waypoints[1] or self.guideTarget
end

function Nav:AddUser(m, x, y, title, silent)
	table.insert(ns.char.waypoints, { m = m, x = x, y = y, title = title, src = "user", arrive = true })
	if not silent then
		ns.Print(ns.Lf("waypoint added: %s %.1f, %.1f%s", Nav.MapName(m), x * 100, y * 100, title and (" (" .. title .. ")") or ""))
	end
	self:Update()
	return #ns.char.waypoints
end

-- Moves the nearest queued waypoint to the front of the queue.
function Nav:MakeClosestActive()
	local q = ns.char.waypoints
	local best, bestDist
	for i, wp in ipairs(q) do
		local d = Nav.Distance(wp.m, wp.x, wp.y)
		if d and (not bestDist or d < bestDist) then best, bestDist = i, d end
	end
	if not best then return ns.Print(TR["no reachable waypoints on this continent."]) end
	if best > 1 then table.insert(q, 1, table.remove(q, best)) end
	ns.Print(ns.Lf("heading to the closest waypoint (%s).", ns.Yards(bestDist)))
	self:Update()
end

-- The guide sets one transient target. Targets with the same key only update coordinates.
function Nav:SetGuideTarget(wp)
	if wp then
		wp.src = "guide"
		wp.key = wp.key or Key(wp)
		if wp.key == self.dismissedKey then return end
		local cur = self.guideTarget
		if cur and cur.key == wp.key then
			cur.m, cur.x, cur.y, cur.title = wp.m, wp.x, wp.y, wp.title
			return
		end
	end
	self.guideTarget = wp
	self:Update()
end

function Nav:Remove(i)
	if ns.char.waypoints[i] then
		table.remove(ns.char.waypoints, i)
		self:Update()
	end
end

function Nav:ClearUser()
	wipe(ns.char.waypoints)
	self:Update()
end

-- Right-click on the arrow: drop the current waypoint.
function Nav:SkipActive()
	if ns.char.waypoints[1] then
		table.remove(ns.char.waypoints, 1)
	elseif self.guideTarget then
		self.dismissedKey = self.guideTarget.key
		self.guideTarget = nil
	end
	self:Update()
end

function Nav:Arrived(wp)
	if ns.db.arrow.sound then ns.PlaySound(SOUNDKIT.MAP_PING) end
	if wp.src == "user" then
		table.remove(ns.char.waypoints, 1)
		ns.Print(wp.title and ns.Lf("arrived: %s", wp.title) or TR["arrived."])
	else
		self.guideTarget = nil
		ns:SendMessage("NAV_ARRIVED", wp)
	end
	self:Update()
end

function Nav:ApplyNative(wp)
	if not ns.db.nav.nativeWaypoint then return end
	if self.ownedQuest and C_SuperTrack.GetSuperTrackedQuestID() == self.ownedQuest and not (wp and wp.questID == self.ownedQuest) then
		C_SuperTrack.ClearAllSuperTracked()
	end
	self.ownedQuest = nil
	if not wp then
		if self.ownsUserWaypoint then
			self.applyingNative = true
			C_Map.ClearUserWaypoint()
			self.applyingNative = false
			self.ownsUserWaypoint = false
		end
		return
	end
	if wp.questID and C_QuestLog.IsOnQuest(wp.questID) then
		if self.ownsUserWaypoint then
			self.applyingNative = true
			C_Map.ClearUserWaypoint()
			self.applyingNative = false
			self.ownsUserWaypoint = false
		end
		C_SuperTrack.SetSuperTrackedQuestID(wp.questID)
		self.ownedQuest = wp.questID
	elseif wp.m and C_Map.CanSetUserWaypointOnMap(wp.m) then
		self.applyingNative = true
		-- Remembered before the call: the game may report the new pin during it or after it.
		self.nativeM, self.nativeX, self.nativeY = wp.m, wp.x, wp.y
		local ok = C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(wp.m, wp.x, wp.y)) ~= false
		self.applyingNative = false
		if ok then
			C_SuperTrack.SetSuperTrackedUserWaypoint(true)
			self.ownsUserWaypoint = true
		end
	end
end

function Nav:Update()
	local wp = self:GetActive()
	local key = Key(wp)
	if key ~= self.appliedKey then
		self.appliedKey = key
		self.speed, self.lastDist, self.lastTime = 0, nil, nil
		-- The game marks your corpse itself; our in-world marker steps aside until you're back.
		self:ApplyNative((wp and wp.src ~= "corpse") and wp or nil)
		ns.Debug("arrow target: " .. (wp and ((wp.title or "?") .. " [" .. (wp.src or "?") .. "]") or "none"))
	end
	if self.arrow then self.arrow:Refresh() end
	ns:SendMessage("WAYPOINTS_CHANGED")
end

-- Dying, releasing and coming back switch the arrow to your corpse and back.
local function DeathChanged()
	Nav.corpseCheck = nil
	if ns.ready then Nav:Update() end
end
ns:RegisterEvent("PLAYER_DEAD", DeathChanged)
ns:RegisterEvent("PLAYER_ALIVE", function()
	DeathChanged()
	if ns.ready and ns.db.arrow.corpse and Nav.corpse then ns.Print(TR["the arrow points to your corpse."]) end
end)
ns:RegisterEvent("PLAYER_UNGHOST", DeathChanged)
ns:RegisterEvent("PLAYER_ENTERING_WORLD", function() ns.After(1, DeathChanged) end)

-- Blizzard's own map pin (Ctrl+click on the world map) joins the NeverQuest queue, so the arrow follows it too.
ns:RegisterEvent("USER_WAYPOINT_UPDATED", function()
	if Nav.applyingNative or not ns.ready or not ns.db.nav.adoptMapPins then return end
	if not C_Map.HasUserWaypoint() then return end
	local point = C_Map.GetUserWaypoint()
	if not point or not point.uiMapID or not point.position then return end
	local x, y = point.position:GetXY()
	x, y = ns.Num(x), ns.Num(y)
	if not x or not y then return end
	-- The pin NeverQuest placed for the arrow's own target is not one of yours. The flag above
	-- covers a client that reports it during the call; this covers one that reports it after.
	if Nav.nativeM == point.uiMapID and Nav.nativeX and math.abs(Nav.nativeX - x) < 0.002 and math.abs(Nav.nativeY - y) < 0.002 then return end
	for _, wp in ipairs(ns.char.waypoints) do
		if wp.m == point.uiMapID and math.abs(wp.x - x) < 0.002 and math.abs(wp.y - y) < 0.002 then return end
	end
	table.insert(ns.char.waypoints, 1, { m = point.uiMapID, x = x, y = y, title = TR["Map pin"], src = "user", arrive = true })
	Nav.ownsUserWaypoint = true
	Nav.appliedKey = Key(ns.char.waypoints[1])
	Nav:Update()
end)

---------------------------------------------------------------------------
-- Arrow frame
---------------------------------------------------------------------------
-- Media/Arrow.tga is 256 square with the arrow drawn inside the circle that fits in it, so no
-- corner is ever clipped as it turns. These say how much of the square the art actually uses.
local ARROW_SIZE = 54       -- default width of the texture, not of the arrow drawn in it
local ART_FILL = 0.76       -- of the square's height
local ART_PAD = 0.19        -- empty margin below the arrow

-- The arrow redraws twenty times a second. Text is only handed to the game when it has
-- actually changed, and nothing below builds a string just to compare it with the last one.
local function Put(fs, text)
	if fs.nqText ~= text then
		fs.nqText = text
		fs:SetText(text)
	end
end

-- Travel times (arrow.showETA). Worked out from how fast you can go (running, mounted, in travel
-- form) over the walk when the ground is known, so they hold still while you stand or turn,
-- instead of from how fast you happen to be closing in. Whole seconds, -1 for none.
local function Secs(v) return v and floor(v + 0.5) or -1 end

-- Walk yards from you to a point on the map you're on, when the ground there is known.
local corner = {}   -- the walk the arrow is following (filled in by Nav.WalkCorner below)
local function WalkTo(m, x, y)
	local P = ns.Paths
	if not (P and P.Yards) then return nil end
	local pm, px, py = Nav.GetPlayerPosition()
	if not pm or pm ~= m then return nil end
	-- (1.35.0) the exact way's own length, corner to corner, when the arrow is following one
	if corner and corner.fine and corner.way and corner.m == m and corner.x == x and corner.y == y then
		local total, lx, ly = 0, px, py
		local way = corner.way
		for i = 1, #way - 1, 2 do
			total = total + (Nav.DistanceBetween(m, lx, ly, m, way[i], way[i + 1]) or 0)
			lx, ly = way[i], way[i + 1]
		end
		return total + (Nav.DistanceBetween(m, lx, ly, m, x, y) or 0)
	end
	return P:Yards(m, px, py, x, y)
end

-- 1.28.30: the arrow pointed straight at what it led to even where the route line on the map went
-- round a mountain or a lake. Where Paths.lua knows the ground of the zone you're in (and lines
-- follow it, the default), it now turns toward the next corner of that same way instead: the
-- first one more than CORNER_NEAR yards off. Worked out again every half second as you move.
local CORNER_NEAR = 15
local CORNER_FINE = 6
local CORNER_PASS = 25    -- yards: this close to a corner, the arrow turns for the one after as soon as it's a straight walk
local AHEAD_EVERY = 0.5   -- seconds between asking the mesh what can be walked to straight

-- (1.35.2) Which corner of a way to head for: the index of its x in way { x, y, x, y, ... }, or
-- nil when the corners are all behind you and it's the target itself.
--
-- Before, it was the first corner more than a few yards off. A corner you walked past a little
-- to one side was still "ahead", so the arrow swung round to point at it, sideways or behind
-- you, while the line on the minimap (worked out every 15 yards) still showed the old piece;
-- then it snapped to the next corner the moment you came within six yards. On the fine mesh the
-- corners are exact and close together, so that happened every few steps.
--
-- Now a corner is done with when the one after it is a straight walk from where you stand (the
-- mesh is asked, so it never points through a wall or off a ledge), once you're within
-- CORNER_PASS yards of it. Coming round a corner the next one comes into view almost in line
-- with it, so the arrow turns smoothly instead of jumping. The minimap's line starts from the
-- same corner (Pins.lua), so the two agree.
local ahead = setmetatable({}, { __mode = "k" })
function Nav.FirstAhead(m, px, py, way, fine, tx, ty)
	local n = #way
	if n < 2 then return nil end
	local w, h = C_Map.GetMapWorldSize(m)
	if not w or w <= 0 then return 1 end
	local c = ahead[way]
	if not c then c = { i = 1, t = -1 } ahead[way] = c end
	local now = GetTime()
	local M = ns.Mesh
	if fine and M and M.SightOnMap and now - c.t >= AHEAD_EVERY then
		c.t = now
		local i = 1
		for _ = 1, 4 do
			if i > n then break end
			local dx, dy = (way[i] - px) * w, (way[i + 1] - py) * h
			if dx * dx + dy * dy > CORNER_PASS * CORNER_PASS then break end
			local nx, ny = way[i + 2], way[i + 3]
			if not nx then nx, ny = tx, ty end
			if not nx or M:SightOnMap(m, px, py, nx, ny) ~= true then break end
			i = i + 2
		end
		c.i = i
	elseif not fine then
		c.i = 1
	end
	local i = c.i
	local near = fine and CORNER_FINE or CORNER_NEAR
	while i <= n do
		local dx, dy = (way[i] - px) * w, (way[i + 1] - py) * h
		if dx * dx + dy * dy > near * near then return i end
		i = i + 2
	end
	return nil
end

function Nav.WalkCorner(m, x, y)
	local P = ns.Paths
	if not (P and P.Route and P:Lines() and ns.db.nav.paths) or not m then return nil end
	local mesh = ns.Mesh and ns.Mesh:On()
	if Nav.GetZoneMap(m) ~= m or not (P:Has(m) or mesh) then return nil end
	local px, py = Nav.PlayerXY(m)
	if not px then return nil end
	local now = GetTime()
	if corner.m ~= m or corner.x ~= x or corner.y ~= y or now - corner.t >= 0.5 then
		P:Want(m, x, y)
		corner.m, corner.x, corner.y, corner.t = m, x, y, now
		corner.way, corner.fine, corner.falls = P:Route(m, px, py, x, y)
	end
	local way = corner.way
	if not way or #way == 0 then return nil end
	local w, h = C_Map.GetMapWorldSize(m)
	if not w or w <= 0 then return nil end
	local i = Nav.FirstAhead(m, px, py, way, corner.fine, x, y)
	if not i then return nil end
	local dx, dy = (way[i] - px) * w, (way[i + 1] - py) * h
	-- (1.35.0) is that corner where the way jumps down? Said on the arrow when it's close.
	local jump
	for _, f in ipairs(corner.falls or {}) do
		if abs(f[1] - way[i]) * w < 3 and abs(f[2] - way[i + 1]) * h < 3 and dx * dx + dy * dy < 40 * 40 and (f[3] or 0) >= 4 then jump = f[3] end   -- (a hop of a yard or two needs no telling)
	end
	return way[i], way[i + 1], jump
end

-- On foot with a mount you've ridden before: how long it'd take mounted, when that's a real saving.
local function MountedSecs(yards, walk, onFoot)
	local R = ns.Route
	local mount = R.MountSpeed()
	if not mount or not onFoot or R.Mounted() or (IsIndoors and ns.SafeCall(IsIndoors)) then return nil end
	if mount < R.GroundSpeed() * 1.15 then return nil end
	local t = R.GroundSecs(yards, walk, mount) + R.MOUNT_CAST
	if onFoot - t < 10 then return nil end
	return t
end

local function CreateArrow()
	local f = CreateFrame("Button", "NeverQuestArrow", UIParent)
	f:SetSize(150, 110)
	f:SetFrameStrata("MEDIUM")
	f:RegisterForClicks("RightButtonUp")
	ns.MakeMovable(f, "arrow", function() return ns.db.arrow.locked end, { "TOP", UIParent, "TOP", 0, -120 })

	-- Our own arrow, drawn at 256 pixels and shown at a fraction of that, so the edges stay
	-- smooth however far it is scaled up and whatever angle it is turned to. Trilinear
	-- filtering picks the right mip level instead of aliasing the full-size art down.
	f.tex = f:CreateTexture(nil, "ARTWORK")
	f.tex:SetTexture(ns.MEDIA .. "Arrow", nil, nil, "TRILINEAR")
	f.tex:SetSize(ARROW_SIZE, ARROW_SIZE)
	f.tex:SetPoint("TOP", 0, -2)
	-- A texture that snaps to whole pixels crawls and goes jagged as it rotates, because the
	-- snapping fights the rotation. Turning it off is what keeps the edges clean while it turns.
	if f.tex.SetSnapToPixelGrid then ns.SafeCall(f.tex.SetSnapToPixelGrid, f.tex, false) end
	if f.tex.SetTexelSnappingBias then ns.SafeCall(f.tex.SetTexelSnappingBias, f.tex, 0) end

	f.title = f:CreateFontString(nil, "OVERLAY", "NeverQuestFontNormal")
	f.title:SetPoint("TOP", f.tex, "BOTTOM", 0, -2)
	f.title:SetWidth(240)
	f.title:SetWordWrap(false)

	f.dist = f:CreateFontString(nil, "OVERLAY", "NeverQuestFontHighlight")
	f.dist:SetPoint("TOP", f.title, "BOTTOM", 0, -2)

	f.next = f:CreateFontString(nil, "OVERLAY", "NeverQuestFontSmall")
	f.next:SetPoint("TOP", f.dist, "BOTTOM", 0, -2)
	f.next:SetWidth(320)
	f.next:SetWordWrap(false)
	f.next:SetTextColor(0.75, 0.75, 0.75)

	f.coords = f:CreateFontString(nil, "OVERLAY", "NeverQuestFontSmallGray")
	f.coords:SetPoint("TOP", f.next, "BOTTOM", 0, -2)

	f:SetScript("OnClick", function(_, button)
		if button == "RightButton" then
			if IsShiftKeyDown() then
				Nav:ClearUser()
				ns.Print(TR["all waypoints cleared."])
			else
				Nav:SkipActive()
			end
		end
	end)
	f:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		-- (1.36.0) why the guide sends you here: the one thing hovering the arrow shows in one-line mode
		local wp = Nav:GetActive()
		local why = ns.Why and wp and wp == Nav.guideTarget and ns.Why:LineFor(wp.key, wp.questID) or nil
		GameTooltip:AddLine(TR["NeverQuest waypoint"])
		if why then GameTooltip:AddLine(why, 1, 1, 1, true) end
		GameTooltip:AddLine(TR["Right-click: clear this waypoint"], 1, 1, 1)
		GameTooltip:AddLine(TR["Shift+Right-click: clear all /way waypoints"], 1, 1, 1)
		GameTooltip:AddLine(TR["Drag: move (unless locked)"], 1, 1, 1)
		if ns.db.arrow.showETA then
			GameTooltip:AddLine(TR["Times are at your speed, mounted if you have a mount; ~ means an estimate. Flight times are timed on your own flights."], 0.75, 0.75, 0.75, true)
		end
		-- The arrow already shows where it points; in one-line mode hovering shows only why.
		ns.TipShow(why or false)
	end)
	f:SetScript("OnLeave", GameTooltip_Hide)

	local elapsedAcc = 0
	f:SetScript("OnUpdate", ns.Guard("Waypoint arrow", function(self, elapsed)
		elapsedAcc = elapsedAcc + elapsed
		if elapsedAcc < 0.05 then return end
		elapsedAcc = 0
		self:UpdateArrow()
	end))

	function f:Refresh()
		self:SetScale(ns.db.arrow.scale or 1)
		local size = ns.db.arrow.size or ARROW_SIZE
		if self.texSize ~= size then
			self.texSize = size
			self.tex:SetSize(size, size)
			-- The art leaves a margin inside its square so that spinning it never clips a
			-- corner, so the title is pulled up into that margin instead of floating below it.
			self.title:ClearAllPoints()
			self.title:SetPoint("TOP", self.tex, "BOTTOM", 0, floor(size * ART_PAD) - 2)
			self:SetHeight(floor(size * ART_FILL) + 70)
		end
		self.coords:SetShown(not ns.db.arrow.compact)
		self.next:SetShown(ns.db.arrow.showThen)
		local wp = Nav:GetActive()
		local show = ns.db.arrow.shown and (wp ~= nil or ns.db.arrow.alwaysShow)
		self:SetShown(show)
		if show then self:UpdateArrow() end
	end

	function f:UpdateArrow()
		if not ns.db.arrow.compact then
			local m, px, py = Nav.GetPlayerPosition()
			if m then
				-- To a tenth of a percent of the map, which is all the text shows.
				local cx, cy = floor(px * 1000 + 0.5), floor(py * 1000 + 0.5)
				if m ~= self.coordM or cx ~= self.coordX or cy ~= self.coordY then
					self.coordM, self.coordX, self.coordY = m, cx, cy
					Put(self.coords, string.format("%s  %.1f, %.1f", Nav.MapName(m), cx / 10, cy / 10))
				end
			else
				self.coordM = nil
				Put(self.coords, "")
			end
		end

		local wp = Nav:GetActive()
		if not wp then
			self.tex:Hide()
			Put(self.title, TR["No waypoint"])
			Put(self.dist, "")
			Put(self.next, "")
			self.distKey = nil
			return
		end
		local finalTitle = wp.title
		if not finalTitle then
			-- An untitled waypoint is named by where it is; worked out once per waypoint.
			if self.untitledFor ~= wp then
				self.untitledFor = wp
				self.untitled = string.format("%s %.1f, %.1f", Nav.MapName(wp.m), wp.x * 100, wp.y * 100)
			end
			finalTitle = self.untitled
		end
		local finalDist, finalAngle, finalElsewhere = Nav.Vector(wp.m, wp.x, wp.y)

		-- Follow the route's next leg (entrance, tunnel, flight master...) when there is one.
		local leg = ns.Route and ns.Route:Leg(wp)
		-- Whole yards are all the "then:" line shows, so that is all it is rebuilt for.
		local finalYards = finalDist and floor(finalDist + 0.5) or -1
		if leg and leg.inFlight then
			self.tex:Hide()
			Put(self.title, leg.text)
			if self.distKey ~= "fly" or self.distYards ~= finalYards then
				self.distKey, self.distYards = "fly", finalYards
				Put(self.dist, finalDist and (ns.Yards(finalDist) .. " to go") or "")
			end
			-- The whole trip: the rest of the flight, then from where you land to the target.
			local total
			local dest = leg.dest
			if ns.db.arrow.showETA and leg.left and dest and dest.m then
				local after = Nav.DistanceBetween(dest.m, dest.x, dest.y, wp.m, wp.x, wp.y)
				if after and after < math.huge then total = leg.left + ns.Route.GroundSecs(after) end
			end
			local secs = Secs(total)
			if self.thenFor ~= finalTitle or self.thenYards ~= -2 or self.thenSecs ~= secs then
				self.thenFor, self.thenYards, self.thenSecs = finalTitle, -2, secs
				Put(self.next, ns.Lf("then: %s", finalTitle) .. (total and ("  (" .. ns.Lf("~%s in all", ns.Duration(total)) .. ")") or ""))
			end
			return
		end
		local aimM, aimX, aimY = wp.m, wp.x, wp.y
		local viaLeg = leg and leg.m and true or false
		if viaLeg then aimM, aimX, aimY = leg.m, leg.x, leg.y end
		if leg then
			Put(self.title, leg.text or TR["Next waypoint"])
		else
			Put(self.title, finalTitle)
			Put(self.next, "")
			self.thenFor = nil
		end

		-- Aiming straight at the target is the distance just measured; only a leg needs its own.
		local dist, angle, elsewhere = finalDist, finalAngle, finalElsewhere
		if viaLeg then dist, angle, elsewhere = Nav.Vector(aimM, aimX, aimY) end
		if not dist then
			self.tex:Hide()
			self.distKey = nil
			if leg and (self.thenFor ~= finalTitle or self.thenYards ~= finalYards or self.thenSecs ~= -1) then
				self.thenFor, self.thenYards, self.thenSecs = finalTitle, finalYards, -1
				Put(self.next, ns.Lf("then: %s", finalTitle) .. (finalDist and ("  (" .. ns.Yards(finalDist) .. ")") or ""))
			end
			if elsewhere or finalElsewhere then
				local cont = Nav.GetContinentMap(wp.m)
				Put(self.dist, ns.Lf("On %s: take a boat, zeppelin or portal", cont and Nav.MapName(cont) or TR["another continent"]))
			else
				Put(self.dist, TR["No position here"])
			end
			return
		end

		-- Round what's in the way: toward the next corner of the walk, where the ground is known.
		do
			local cx, cy, jump = Nav.WalkCorner(aimM, aimX, aimY)
			self.jumpAhead = jump and true or false
			if cx then
				local _, a = Nav.Vector(aimM, cx, cy)
				if a then angle = a end
			end
			-- (1.35.2) Going from one corner to the next, the arrow turns over a few frames
			-- instead of snapping. Only the way it points on the ground is eased: turning
			-- yourself still moves it at once.
			if cx and angle and self.easeFor == wp and self.easeAngle then
				local d = (angle - self.easeAngle + pi) % TWO_PI - pi
				self.easeAngle = self.easeAngle + d * 0.3
				angle = self.easeAngle
			else
				self.easeFor, self.easeAngle = wp, cx and angle or nil
			end
		end
		local facing = GetPlayerFacing()
		if facing and not ns.IsSecret(facing) then
			local rel = angle - facing
			self.tex:SetRotation(rel)
			rel = (rel + pi) % TWO_PI - pi
			local a = abs(rel)
			if a < 0.35 then
				self.tex:SetVertexColor(0.2, 1, 0.2)
			elseif a < 1.4 then
				local t = (a - 0.35) / 1.05
				self.tex:SetVertexColor(0.2 + 0.8 * t, 1, 0.2 - 0.2 * t)
			else
				local t = math.min(1, (a - 1.4) / 1.4)
				self.tex:SetVertexColor(1, 1 - 0.8 * t, 0)
			end
			self.tex:Show()
		else
			self.tex:Hide()
		end

		-- How long: to what the arrow points at, mounted instead when that'd save time, the
		-- flight when it's a flight leg, and the whole trip for the "then:" line.
		local eta, mounted, air, timed, total
		if ns.db.arrow.showETA then
			local R = ns.Route
			local speed = R.GroundSpeed()
			local walk = WalkTo(aimM, aimX, aimY)
			eta = R.GroundSecs(dist, walk, speed)
			mounted = MountedSecs(dist, walk, eta)
			local here = mounted or eta
			if leg and leg.kind == "flight" and leg.node and leg.dest then
				local a, b = leg.node, leg.dest
				-- Looked up once per leg (the route hands out a new leg when anything changes).
				if leg.air == nil then
					local hop = (a.m and b.m) and Nav.DistanceBetween(a.m, a.x, a.y, b.m, b.x, b.y) or nil
					local secs, wasTimed = R.FlightSecs(a.name, b.name, hop)
					leg.air, leg.timed = secs or false, wasTimed
				end
				air, timed = leg.air or nil, leg.timed
				if air and b.m then
					local after = Nav.DistanceBetween(b.m, b.x, b.y, wp.m, wp.x, wp.y)
					if after and after < math.huge then total = here + R.TALK + air + R.GroundSecs(after, nil, R.MountSpeed() or speed) end
				end
			elseif viaLeg then
				-- On from the leg: the walk the route measured through the zones ahead, or the straight line.
				local spd = mounted and R.MountSpeed() or speed
				if leg.rest then
					total = here + R.GroundSecs(leg.rest, leg.rest, spd)
				else
					local after = Nav.DistanceBetween(aimM, aimX, aimY, wp.m, wp.x, wp.y)
					if after and after < math.huge then total = here + R.GroundSecs(after, nil, spd) end
				end
			end
		end
		-- Shown to the yard and to the second, so that is how often the text is rebuilt.
		local yards, secs, msecs, fsecs = floor(dist + 0.5), Secs(eta), Secs(mounted), Secs(air)
		if self.distKey ~= "go" or self.distYards ~= yards or self.distSecs ~= secs or self.distMount ~= msecs or self.distFly ~= fsecs or self.distJump ~= self.jumpAhead then
			self.distKey, self.distYards, self.distSecs, self.distMount, self.distFly, self.distJump = "go", yards, secs, msecs, fsecs, self.jumpAhead
			local text = ns.Yards(dist)
			if self.jumpAhead then text = text .. "  " .. TR["jump down ahead"] end
			if eta then text = text .. "  ~" .. ns.Duration(eta) end
			if mounted then text = text .. "  (" .. ns.Lf("%s mounted", ns.Duration(mounted)) .. ")" end
			if air then text = text .. "  +  " .. ns.Lf("%s flight", (timed and "" or "~") .. ns.Duration(air)) end
			Put(self.dist, text)
		end
		if leg then
			local tsecs = Secs(total)
			if self.thenFor ~= finalTitle or self.thenYards ~= finalYards or self.thenSecs ~= tsecs then
				self.thenFor, self.thenYards, self.thenSecs = finalTitle, finalYards, tsecs
				local how
				if total and leg.kind == "flight" then
					how = ns.Lf("~%s in all", ns.Duration(total))
				elseif finalDist then
					how = ns.Yards(finalDist) .. (total and (", " .. ns.Lf("~%s in all", ns.Duration(total))) or "")
				end
				Put(self.next, ns.Lf("then: %s", finalTitle) .. (how and ("  (" .. how .. ")") or ""))
			end
		end

		local remaining = leg and finalDist or dist
		if wp.arrive and remaining and remaining <= (ns.db.arrow.arrival or 10) then
			Nav:Arrived(wp)
		end
	end

	return f
end

---------------------------------------------------------------------------
-- /way
---------------------------------------------------------------------------
local function ListWaypoints()
	local q = ns.char.waypoints
	if #q == 0 and not Nav.guideTarget then
		ns.Print(TR["no waypoints."])
		return
	end
	ns.Print("waypoints:")
	for i, wp in ipairs(q) do
		DEFAULT_CHAT_FRAME:AddMessage(string.format("   %d. %s %.1f, %.1f %s", i, Nav.MapName(wp.m), wp.x * 100, wp.y * 100, wp.title or ""))
	end
	if Nav.guideTarget then
		DEFAULT_CHAT_FRAME:AddMessage("   guide: " .. (Nav.guideTarget.title or "?"))
	end
end

local function WayCommand(msg)
	msg = (msg or ""):gsub(",", " ")
	local tokens = {}
	for w in msg:gmatch("%S+") do tokens[#tokens + 1] = w end
	local first = tokens[1] and tokens[1]:lower()

	if not first or first == "list" then return ListWaypoints() end
	if first == "clear" or first == "reset" then
		Nav:ClearUser()
		return ns.Print(TR["waypoints cleared."])
	end
	if first == "next" or first == "skip" then return Nav:SkipActive() end
	if first == "closest" or first == "nearest" then return Nav:MakeClosestActive() end
	if first == "remove" and tonumber(tokens[2]) then return Nav:Remove(tonumber(tokens[2])) end
	if first == "here" then
		local m, x, y = Nav.GetPlayerPosition()
		if not m then return ns.Print(TR["no position available here."]) end
		return Nav:AddUser(m, x, y, table.concat(tokens, " ", 2) ~= "" and table.concat(tokens, " ", 2) or nil)
	end

	local mapID, i
	if tokens[1]:match("^#%d+$") then
		mapID, i = tonumber(tokens[1]:sub(2)), 2
	else
		i = 1
		while tokens[i] and not tonumber(tokens[i]) do i = i + 1 end
		if i > 1 then
			local zoneName = table.concat(tokens, " ", 1, i - 1)
			mapID = Nav.FindZone(zoneName)
			if not mapID then return ns.Print(ns.Lf("unknown zone: %s", zoneName)) end
		end
	end
	local x, y = tonumber(tokens[i]), tonumber(tokens[i + 1])
	if not x or not y or x < 0 or x > 100 or y < 0 or y > 100 then
		ns.Print(TR["usage: /way [zone] x y [note]   e.g. /way 45.2 63.8 Innkeeper"])
		DEFAULT_CHAT_FRAME:AddMessage("   /way list | clear | next | closest | remove N | here [note]")
		return
	end
	mapID = mapID or C_Map.GetBestMapForUnit("player")
	if not mapID then return ns.Print(TR["can't tell which map you're on; add a zone name."]) end
	local title = table.concat(tokens, " ", i + 2)
	Nav:AddUser(mapID, x / 100, y / 100, title ~= "" and title or nil)
end

-- Only claim /way if no other loaded addon already registered it (/nqway always works).
local function SlashTaken(cmd)
	for k, v in pairs(_G) do
		if type(k) == "string" and k:sub(1, 6) == "SLASH_" and not k:find("^SLASH_NEVERQUESTWAY")
			and type(v) == "string" and not ns.IsSecret(v) and v:lower() == cmd then
			return true
		end
	end
	return false
end

SLASH_NEVERQUESTWAY1 = "/nqway"
if not SlashTaken("/way") then
	SLASH_NEVERQUESTWAY2 = "/way"
end
SlashCmdList["NEVERQUESTWAY"] = WayCommand

ns:AddSlash("arrow", function()
	ns.db.arrow.shown = not ns.db.arrow.shown
	Nav:Update()
	ns.Print(ns.db.arrow.shown and TR["arrow shown."] or TR["arrow hidden."])
end, "/nq arrow - show or hide the waypoint arrow")
table.insert(ns.slashHelp, "/way [zone] x y [note] - add a waypoint (/way list, clear, next, closest, here)")

---------------------------------------------------------------------------
-- Public API for macros and other addons (coordinates are 0-1 map fractions)
---------------------------------------------------------------------------
function ns.AddWaypoint(mapID, x, y, title)
	if type(mapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then return nil end
	if x > 1 or y > 1 then x, y = x / 100, y / 100 end
	return Nav:AddUser(mapID, x, y, title, true)
end
function ns.RemoveWaypoint(index) Nav:Remove(index) end
function ns.ClearWaypoints() Nav:ClearUser() end
function ns.GetActiveWaypoint()
	local wp = Nav:GetActive()
	if wp then return wp.m, wp.x, wp.y, wp.title end
end

---------------------------------------------------------------------------
-- Native world map coordinates (Forever already draws them; we just switch them on)
---------------------------------------------------------------------------
function Nav.ApplyMapCoords(enable)
	local value = enable and "1" or "0"
	pcall(SetCVar, "worldMapShowPlayerCoords", value)
	pcall(SetCVar, "worldMapShowCursorCoords", value)
end

ns:OnInit(function()
	Nav.arrow = CreateArrow()
	Nav:Update()
end)

ns:RegisterEvent("PLAYER_LOGIN", function()
	if ns.db.nav.mapCoords then Nav.ApplyMapCoords(true) end
	Nav.appliedKey = nil
	Nav:Update()
end)

ns:RegisterMessage("POSITIONS_RESET", function()
	if Nav.arrow then Nav.arrow:RestorePosition() end
end)
