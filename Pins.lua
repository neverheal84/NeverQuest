-- NeverQuest Pins: minimap pins (quest givers, objectives, turn-ins, waypoints, known spawns) and
-- a world map layer that shows your waypoint queue, a numbered preview of the guide's next
-- steps, and the spawn and objective spots from Spawns.lua.

local ADDON, ns = ...
local TR = ns.L
local P = {}
ns.Pins = P

local sqrt, cos, sin, min = math.sqrt, math.cos, math.sin, math.min

local ATLAS = {
	giver = "QuestNormal", turnin = "QuestTurnin", objective = ns.ICON_DO,
	waypoint = "Waypoint-MapPin-Untracked", active = "Waypoint-MapPin-Tracked",
	note = "minimap-genericevent-hornicon", rare = "VignetteKill",
	party = "Interface\\WorldMap\\WorldMapPartyIcon",
}
P.ATLAS = ATLAS
local CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local SPAWN_KINDS = { spot = true, mark = true, rare = true }

-- Looks for spawn points (learned spots, marks, rares) on both maps. The frame needs Dot and
-- Ring (round, white, tinted here) and Icon (atlas) textures.
-- Learned spots are small dots (a little bigger the more often they've been seen); the dot
-- size setting scales them, and marks, notes and rares with them.
local function ApplySpawnLook(f, p, scale)
	local size, alpha, atlas, ring
	if p.kind == "rare" then
		atlas, size, alpha = (p.ent and p.ent.rec and p.ent.rec.a) or ATLAS.rare, 13, 0.9
	elseif p.kind == "mark" and p.mark and p.mark.k == "note" then
		atlas, size, alpha = ATLAS.note, 13, 1
	elseif p.kind == "mark" then
		size, alpha, ring = 8, 1, { 1, 0.95, 0.7, 1 }
	elseif p.lib and p.few then
		-- One of a handful of places for a quest's chest or named mob (QuestieDB): a clear marker.
		size, alpha, ring = 9, 1, { 1, 0.85, 0.2, 1 }
	else
		local w = p.w or 1
		size = 5 + min(3, (w - 1) * 0.5)
		alpha = 0.5 + 0.4 * min(w, 6) / 6
		ring = { 0, 0, 0, 0.75 }
	end
	size = size * (scale or 1) * (ns.db.spawns.dotSize or 1)
	f:SetSize(size, size)
	if f.Ring then
		f.Ring:ClearAllPoints()
		f.Ring:SetPoint("TOPLEFT", -1, 1)
		f.Ring:SetPoint("BOTTOMRIGHT", 1, -1)
	end
	if atlas then
		f.Icon:SetAtlas(atlas, false)
		f.Icon:Show()
		f.Dot:Hide()
		f.Ring:Hide()
	else
		local c = ns.Spawns:ColorFor(p)
		f.Icon:Hide()
		f.Dot:SetVertexColor(c[1], c[2], c[3], 1)
		f.Dot:Show()
		f.Ring:SetVertexColor(ring[1], ring[2], ring[3], ring[4])
		f.Ring:Show()
	end
	f:SetAlpha(alpha)
end

-- Icon for a quest giver: daily, campaign/story and legendary quests get their own "!".
local function GiverAtlas(o)
	if o.legendary then return "UI-QuestPoiLegendary-QuestBang" end
	if o.campaign or o.important then return "Quest-Campaign-Available" end
	if o.daily then return "UI-QuestPoiRecurring-QuestBang" end
	return ATLAS.giver
end
P.GiverAtlas = GiverAtlas

local function LevelTag(o)
	return o.level and ("[" .. o.level .. "] ") or ""
end

local function StepAtlas(step)
	return step.icon or ns.Guide.ICONS[step.kind] or ATLAS.waypoint
end

local function Inside(x, y)
	return x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1
end

-- The part of the line from (ax, ay) to (bx, by) that's on the map (0 to 1 both ways), or nil
-- when none of it is (Liang-Barsky).
local function ClipToMap(ax, ay, bx, by)
	local dx, dy = bx - ax, by - ay
	local t0, t1 = 0, 1
	for _, pq in ipairs({ { -dx, ax }, { dx, 1 - ax }, { -dy, ay }, { dy, 1 - ay } }) do
		local p, q = pq[1], pq[2]
		if p == 0 then
			if q < 0 then return nil end
		else
			local r = q / p
			if p < 0 then
				if r > t1 then return nil elseif r > t0 then t0 = r end
			else
				if r < t0 then return nil elseif r < t1 then t1 = r end
			end
		end
	end
	if t1 - t0 <= 1e-9 then return nil end
	return ax + dx * t0, ay + dy * t0, ax + dx * t1, ay + dy * t1
end

-- What your party still needs that you can help with (Party:HelpList), one blue marker per
-- quest where its work is: quests they're on that you've finished or don't have.
function P:PartyPoints()
	local out = {}
	if ns.db.party.mapHelp == false or not ns.Party or not IsInGroup() or IsInRaid() then return out end
	for _, h in ipairs(ns.Party:HelpList()) do
		if h.spot and h.spot.m then
			table.insert(out, { kind = "party", m = h.spot.m, x = h.spot.x, y = h.spot.y, questID = h.questID,
				atlas = ATLAS.party, key = "help:" .. h.questID, title = "Party: " .. h.title, qtitle = h.title, sub = table.concat(h.who, "; ") })
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Minimap
---------------------------------------------------------------------------
local mm = { pins = {}, points = {} }

function P:MinimapPoints()
	local cfg, pts = ns.db.pins, {}
	local questie = ns.QuestieOverlap()
	-- Known spawns and marks near you go in first so quest pins draw over them.
	-- Only spots for your quests' objectives (and your own marks) go on the minimap: it has no
	-- room for every spot ever learned, or for rares.
	if ns.db.spawns.minimap and ns.Spawns and not questie then
		local all = ns.db.spawns.showAll
		for _, sp in ipairs(ns.Spawns:NearbyPoints(450, 60)) do
			local forQuest = sp.ent and sp.ent.refs and #sp.ent.refs > 0
			if sp.mark or forQuest or (all and sp.kind ~= "rare") then
				table.insert(pts, { kind = sp.kind, m = sp.m, x = sp.x, y = sp.y, spawn = sp })
			end
		end
	end
	if cfg.mmGivers and not questie then
		for _, o in ipairs(ns.Quests.offers) do
			if ns.Quests:OfferShown(o) then
				table.insert(pts, { kind = "giver", m = o.m, x = o.x, y = o.y, questID = o.questID, offer = o, qtitle = o.title,
					key = "pickup:" .. o.questID, title = "Pick up: " .. LevelTag(o) .. o.title, atlas = GiverAtlas(o),
					faded = o.trivial, sub = o.xp and ("+" .. ns.Comma(o.xp) .. " XP") or nil, level = o.level })
			end
		end
	end
	-- Quest starts from the database: your alts, your party, your guild, and the data shipped
	-- with the addon. These draw faded and only within sight, since unlike the world map the
	-- minimap has no room to show a whole zone's worth.
	if ns.db.questdb.minimap and not questie and ns.QuestDB then
		for _, k in ipairs(ns.QuestDB:NearbyPoints(400, 10)) do
			table.insert(pts, { kind = "giver", m = k.m, x = k.x, y = k.y, questID = k.qid,
				key = "known:" .. k.qid, faded = true, known = true, src = k.src, qtitle = k.q.t,
				title = ns.Lf("Known quest: %s", (k.q.l and ("[" .. k.q.l .. "] ") or "") .. k.q.t),
				sub = k.sub, level = k.q.l })
		end
	end
	for _, pt in ipairs(self:PartyPoints()) do table.insert(pts, pt) end
	-- (1.32) Undiscovered areas near you, when exploring is on.
	if ns.Explore then for _, pt in ipairs(ns.Explore:MinimapPoints()) do table.insert(pts, pt) end end
	if cfg.mmQuests then
		for _, e in ipairs(ns.Quests.log) do
			if e.pos and not e.pos.waypoint then
				table.insert(pts, { kind = e.complete and "turnin" or "objective", m = e.pos.m, x = e.pos.x, y = e.pos.y,
					atlas = (not e.complete) and ns.ObjectiveIcon(e) or nil,
					questID = e.questID, key = (e.complete and "turnin:" or "objective:") .. e.questID, qtitle = e.title,
					title = e.complete and ns.Lf("Turn in: %s", LevelTag(e) .. e.title) or (LevelTag(e) .. e.title), sub = (not e.complete) and e.objective or nil,
					level = e.level })
			end
		end
	end
	-- The active target's next route leg (entrance, tunnel, flight master) is what the arrow
	-- follows, so it gets the "active" pin; the destination itself shows as a normal pin.
	local active = ns.Nav:GetActive()
	local leg = active and ns.Route:Leg(active)
	if leg and not leg.m then leg = nil end
	if leg then
		table.insert(pts, { kind = "active", m = leg.m, x = leg.x, y = leg.y, title = leg.text or TR["Next waypoint"],
			sub = ns.Lf("On the way to: %s", active.title or TR["your target"]), isLeg = true })
	end
	if cfg.mmWaypoints then
		for i, wp in ipairs(ns.char.waypoints) do
			table.insert(pts, { kind = (i == 1 and not leg) and "active" or "waypoint", m = wp.m, x = wp.x, y = wp.y,
				title = wp.title or ns.Lf("Waypoint %d", i), user = true, index = i })
		end
	end
	local gt = ns.Nav.guideTarget
	if gt and not ns.char.waypoints[1] and gt.m then
		table.insert(pts, { kind = leg and "waypoint" or "active", m = gt.m, x = gt.x, y = gt.y, title = gt.title, key = gt.key, guideTarget = true })
	end
	return pts
end

local function PointClick(pt)
	if pt.spawn then
		ns.Spawns:SetWaypoint(pt.spawn)
	elseif pt.user then
		local q = ns.char.waypoints
		if pt.index and q[pt.index] and pt.index > 1 then
			table.insert(q, 1, table.remove(q, pt.index))
			ns.Nav:Update()
		end
	elseif pt.key and pt.m then
		ns.Guide:Pin({ key = pt.key, m = pt.m, x = pt.x, y = pt.y, title = pt.title, questID = pt.questID })
	end
end

-- Every quest icon on both maps: the quest's name in its difficulty color, its level, and what
-- kind of quest it is when it isn't an ordinary one (Dungeon, Raid, Elite, Group, PvP). Nothing
-- else, whatever the tooltip setting (a party icon adds who needs it). Off hides it.
function P:QuestTip(tt, questID, title, level, extra)
	level = ns.Num(level)
	local e = questID and ns.Quests.byID[questID]
	local lib = questID and ns.Library and ns.Library.Entry and ns.Library:Entry(questID)
	title = title or (e and e.title) or (lib and lib.t)
		or (questID and C_QuestLog.GetTitleForQuestID and ns.SafeCall(C_QuestLog.GetTitleForQuestID, questID)) or ns.Lf("Quest %s", tostring(questID))
	level = level or (e and ns.Num(e.level)) or (lib and ns.Num(lib.l))
	local r, g, b = ns.LevelColor(level, questID)
	tt:AddLine(title, r, g, b, true)
	local kind = ns.Quests:Kind(questID)
	local line = level and ns.Lf("Level %s", level) or nil
	if kind then line = line and (line .. ", " .. kind) or kind end
	if line then tt:AddLine(line, 1, 1, 1) end
	if extra and extra ~= "" then tt:AddLine(extra, 0.8, 0.8, 0.8, true) end
	return ns.TipShow(nil, true)
end

local QUEST_KINDS = { giver = true, turnin = true, objective = true, party = true }

local function PointTooltip(owner, pt)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	if pt.questID and QUEST_KINDS[pt.kind] then
		P:QuestTip(GameTooltip, pt.questID, pt.qtitle, pt.level, pt.kind == "party" and pt.sub or nil)
		return
	end
	if pt.spawn then
		ns.Spawns:Tooltip(GameTooltip, pt.spawn)
		GameTooltip:AddLine(TR["Click: set a waypoint here"], 0.5, 0.8, 1)
		ns.TipShow()
		return
	end
	GameTooltip:AddLine(pt.title or "", 1, 0.82, 0, true)
	if pt.sub and pt.sub ~= "" then GameTooltip:AddLine(pt.sub, 1, 1, 1, true) end
	local d = ns.Nav.Distance(pt.m, pt.x, pt.y)
	if d then GameTooltip:AddLine(ns.Yards(d), 0.8, 0.8, 0.8) end
	GameTooltip:AddLine(pt.user and TR["Click: make this the active waypoint"] or TR["Click: point the arrow here"], 0.5, 0.8, 1)
	ns.TipShow()
end

local function MinimapPin(i)
	local pin = mm.pins[i]
	if pin then return pin end
	pin = CreateFrame("Button", nil, Minimap)
	pin:SetSize(14, 14)
	pin:SetFrameStrata(Minimap:GetFrameStrata())
	pin:SetFrameLevel(Minimap:GetFrameLevel() + 6)
	pin.icon = pin:CreateTexture(nil, "OVERLAY")
	pin.icon:SetAllPoints()
	pin.Icon = pin.icon
	-- Round dot with a ring, for known spawns and marks.
	pin.Ring = pin:CreateTexture(nil, "BACKGROUND")
	pin.Ring:SetColorTexture(1, 1, 1, 1)
	pin.Ring:SetPoint("TOPLEFT", -1, 1)
	pin.Ring:SetPoint("BOTTOMRIGHT", 1, -1)
	pin.Dot = pin:CreateTexture(nil, "ARTWORK")
	pin.Dot:SetColorTexture(1, 1, 1, 1)
	pin.Dot:SetAllPoints()
	for _, tex in ipairs({ pin.Ring, pin.Dot }) do
		local mask = pin:CreateMaskTexture()
		mask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(tex)
		tex:AddMaskTexture(mask)
	end
	pin.Ring:Hide()
	pin.Dot:Hide()
	-- The quest's level beside its icon, in its difficulty color.
	pin.Level = pin:CreateFontString(nil, "OVERLAY", _G.NeverQuestFontNumber and "NeverQuestFontNumber" or "NumberFontNormal")
	pin.Level:SetPoint("LEFT", pin, "RIGHT", -1, 0)
	pin.Level:Hide()
	pin:SetScript("OnEnter", function(self) if self.point then PointTooltip(self, self.point) end end)
	pin:SetScript("OnLeave", GameTooltip_Hide)
	pin:SetScript("OnClick", function(self) if self.point then PointClick(self.point) end end)
	mm.pins[i] = pin
	return pin
end

-- The level label on a minimap pin: shown for quests (to pick up, to work on, to hand in) when
-- quest levels are switched on, in the quest's difficulty color; known quests a little dimmer.
function P.MinimapLines() return mm.lines end
function P.ApplyMinimapLevel(pin, pt, on, scale)
	local lv = pt and not pt.spawn and ns.Num(pt.level)
	if not (on and lv and lv > 0) then
		pin.Level:SetText("")
		pin.Level:Hide()
		return
	end
	pin.Level:SetText(tostring(lv))
	local r, g, b = ns.LevelColor(lv, pt.questID)
	if pt.known then r, g, b = r * 0.8, g * 0.8, b * 0.8 end
	pin.Level:SetTextColor(r, g, b)
	pin.Level:SetScale(math.max(0.6, 0.75 * (scale or 1)))
	pin.Level:Show()
end

local function HideMinimapPins(from)
	for i = from, #mm.pins do mm.pins[i]:Hide() end
end

-- The route line on the minimap (1.28.3): from where you stand to where the arrow points, the
-- first piece of the world map's line (1.28.34; it used to run on through the guide's next
-- steps). Option: pins.mmLine.
mm.lines, mm.route = {}, {}
local function HideMinimapLines(from)
	for i = from, #mm.lines do mm.lines[i]:Hide() end
end
local function MinimapLine(i)
	local line = mm.lines[i]
	if line then return line end
	if not mm.lineFrame then
		mm.lineFrame = CreateFrame("Frame", nil, Minimap)
		mm.lineFrame:SetAllPoints(Minimap)
		mm.lineFrame:SetFrameStrata(Minimap:GetFrameStrata())
		mm.lineFrame:SetFrameLevel(Minimap:GetFrameLevel() + 4)  -- under the pins
	end
	line = mm.lineFrame:CreateLine(nil, "OVERLAY")
	line:SetColorTexture(1, 0.82, 0.1, 0.8)
	mm.lines[i] = line
	return line
end

-- The stops a route line runs through, told to Paths.lua so it works out the way to each (when
-- lines follow the walkable way). The planner does its own asking when it plans by the walk.
function P.WantWays(m, list)
	local Pa = ns.Paths
	if not (Pa and Pa:Lines()) then return end
	if not Pa:Planning() then Pa:Begin() end
	for _, s in ipairs(list) do Pa:Want(m, s.rx or s.x, s.ry or s.y) end
end

-- The stops the route line runs through, in order: one list for the minimap and the world map
-- (1.28.33: each picked its own, so their lines often differed: the minimap went to your
-- waypoint, the world map past it to the guide's steps; the world map left out stops off the map
-- you're looking at and joined the rest). The active target's next leg; then your own waypoint
-- or your corpse, where the line stops; else the guide's next steps (not the ones left for later),
-- as many as the map numbers, with turn-ins on the way between them. Each stop: { m, x, y, leg,
-- step, label }: label, its number on the world map (nil for an unnumbered one). Second list:
-- the guide's steps when the line stops at your waypoint first (the world map still shows them).
-- 1.28.34: the guide step the arrow points at comes first, even when it isn't the guide's first
-- (a step you clicked, one kept while a new step came in above it, or one past a step the arrow
-- passes over), so the line starts where the arrow goes; the others follow in the guide's order.
function P:RouteStops()
	local out, steps = {}, {}
	local active = ns.Nav:GetActive()
	local leg = active and ns.Route:Leg(active)
	if leg and leg.m and leg.x and leg.y then out[#out + 1] = { m = leg.m, x = leg.x, y = leg.y, leg = leg } end
	local stopHere = active and active.src ~= "guide" and active.m and active.x and active.y
	-- Your own waypoint (or your corpse) is where you're going: the line goes there and stops.
	if stopHere then out[#out + 1] = { m = active.m, x = active.x, y = active.y, target = active } end
	local aim = not stopHere and active and active.m and active.x and active.y and active or nil
	local head, aimed = #out + 1, nil
	local n, withTurnins, cap = 0, ns.db.pins.routeTurnins, ns.db.pins.routeSteps or 5
	local list = stopHere and steps or out
	for _, step in ipairs(ns.Guide.steps) do
		-- (past the last numbered step, only the arrow's own step is still looked for)
		local full = n >= cap
		if full and (aimed or not aim) then break end
		if step.m and step.x and step.y and not step.later then
			local quiet = (step.predicted or step.npcOnly) and not withTurnins
			if not quiet then n = n + 1 end
			local stop = { m = step.m, x = step.x, y = step.y, step = step, label = (not quiet) and n or nil }
			if aim and not aimed and ((aim.key and step.key == aim.key) or (step.m == aim.m and step.x == aim.x and step.y == aim.y)) then
				aimed = stop
			elseif not full then
				list[#list + 1] = stop
			end
		end
	end
	-- (a target that isn't one of the steps, like a quest giver you shift+clicked, has its own pin)
	if aim then table.insert(out, head, aimed or { m = aim.m, x = aim.x, y = aim.y, target = aim }) end
	-- (1.29.2) From a stop to the next one in another zone, the line goes through the ways between
	-- the zones (Route.lua), as the arrow does, not straight over the mountains: points with no pin.
	-- (straight lines asked for, /nq paths line: straight from stop to stop)
	if ns.Route.GroundBetween and ns.Paths and ns.Paths:Lines() then
		for i = #out - 1, 1, -1 do
			local a, b = out[i], out[i + 1]
			local via = ns.Route:GroundBetween(a.m, a.x, a.y, b.m, b.x, b.y)
			for k = #(via or {}), 1, -1 do
				local v = via[k]
				-- (a way's end at the stop itself, like the leg the arrow is on, isn't a point of its own)
				local d = ns.Nav.DistanceBetween(a.m, a.x, a.y, v.m, v.x, v.y)
				if not (d and d < 15) then table.insert(out, i + 1, { m = v.m, x = v.x, y = v.y, via = true }) end
			end
		end
	end
	return out, steps
end

-- The minimap's line (1.28.34): only the current piece, from where you stand to where the arrow
-- points (the route's next leg, your waypoint, or the guide step it's on), cut off at the
-- minimap's edge. That's the first piece of the world map's line, which carries on through the
-- rest. Before, the minimap drew the whole route too, which got busy in a small circle.
function P:MinimapRoute(ref)
	local out = {}
	if not ns.db.pins.mmLine then return out end
	local stop = (self:RouteStops())[1]
	local rx, ry
	if stop then rx, ry = ns.Nav.TranslatePoint(stop.m, stop.x, stop.y, ref) end
	if rx then out[1] = { rx = rx, ry = ry, m = stop.m, x = stop.x, y = stop.y } end
	P.WantWays(ref, out)
	return out
end

-- Draws the line: each piece cut off at the minimap's edge.
local function DrawMinimapRoute(px, py, pxPerYard, cf, sf, limit)
	local route = mm.route
	if #route == 0 then return HideMinimapLines(1) end
	local thick = math.max(1.5, (ns.db.pins.lineWidth or 3) - 1)
	local n = 0
	local ax, ay = 0, 0     -- you, in the middle
	-- The corners between the stops don't change as you walk, except (with walking paths on,
	-- Paths.lua) the way round to the first one: worked out again every 15 yards, not every frame.
	local pts = mm.pts
	local moved = mm.ptsX and sqrt(((px - mm.ptsX) * mm.w) ^ 2 + ((py - mm.ptsY) * mm.h) ^ 2) or 1e9
	if mm.ptsFor ~= route or (moved > 15 and ns.Paths and ns.Paths:Lines()) then
		pts = {}
		local lx, ly = px, py
		mm.firstWay, mm.firstFine = nil, nil
		for k, pt in ipairs(route) do
			local way, fine = nil, nil
			if ns.Paths then way, fine = ns.Paths:Route(mm.refMap, lx, ly, pt.rx, pt.ry) end
			if k == 1 then mm.firstWay, mm.firstFine = way, fine end
			for i = 1, way and #way or 0, 2 do pts[#pts + 1] = way[i] pts[#pts + 1] = way[i + 1] end
			pts[#pts + 1], pts[#pts + 2] = pt.rx, pt.ry
			lx, ly = pt.rx, pt.ry
		end
		mm.pts, mm.ptsFor, mm.ptsX, mm.ptsY = pts, route, px, py
	end
	-- (1.35.2) The line leaves you toward the same corner the arrow points at. The corners are
	-- worked out every 15 yards, so the first of them could be one you'd already walked past:
	-- the line then ran back to it while the arrow pointed on ahead.
	local from = 1
	local first = mm.firstWay
	if first and #first >= 2 and route[1] and ns.Nav.FirstAhead then
		local i = ns.Nav.FirstAhead(mm.refMap, px, py, first, mm.firstFine, route[1].rx, route[1].ry)
		from = i or (#first + 1)
	end
	local r2 = limit * limit
	for i = from, #pts, 2 do
		local ex = (pts[i] - px) * mm.w * pxPerYard
		local ny = -(pts[i + 1] - py) * mm.h * pxPerYard
		local bx, by = ex * cf + ny * sf, -ex * sf + ny * cf
		-- The part of a-b inside the circle: |a + t(b - a)| <= limit.
		local dx, dy = bx - ax, by - ay
		local qa = dx * dx + dy * dy
		if qa > 0.01 then
			local qb = 2 * (ax * dx + ay * dy)
			local qc = ax * ax + ay * ay - r2
			local disc = qb * qb - 4 * qa * qc
			if disc > 0 then
				local s = sqrt(disc)
				local t0, t1 = math.max(0, (-qb - s) / (2 * qa)), math.min(1, (-qb + s) / (2 * qa))
				if t1 - t0 > 0.001 then
					n = n + 1
					local line = MinimapLine(n)
					line:SetThickness(thick)
					line:SetStartPoint("CENTER", Minimap, ax + dx * t0, ay + dy * t0)
					line:SetEndPoint("CENTER", Minimap, ax + dx * t1, ay + dy * t1)
					line:Show()
				end
			end
		end
		ax, ay = bx, by
	end
	HideMinimapLines(n + 1)
end

-- Points are converted once into the coordinates of the map you're standing on; each frame
-- only the player's position changes.
function P:RebuildMinimap()
	wipe(mm.points)
	mm.route = {}
	mm.refMap = nil
	if not ns.ready or not ns.db.pins.minimap or not Minimap then HideMinimapLines(1) return HideMinimapPins(1) end
	local ref = C_Map.GetBestMapForUnit("player")
	if not ref then HideMinimapLines(1) return HideMinimapPins(1) end
	mm.refMap = ref
	mm.w, mm.h = C_Map.GetMapWorldSize(ref)
	mm.route = self:MinimapRoute(ref)
	for _, pt in ipairs(self:MinimapPoints()) do
		local x, y = ns.Nav.TranslatePoint(pt.m, pt.x, pt.y, ref)
		if x then
			pt.rx, pt.ry = x, y
			table.insert(mm.points, pt)
		end
	end
	self:UpdateMinimap()
end

function P:UpdateMinimap()
	if not mm.refMap or (#mm.points == 0 and #mm.route == 0) then HideMinimapLines(1) return HideMinimapPins(1) end
	if C_Map.GetBestMapForUnit("player") ~= mm.refMap then return self:RebuildMinimap() end
	local px, py = ns.Nav.PlayerXY(mm.refMap)
	local radius = C_Minimap.GetViewRadius()
	if not px or not radius or radius <= 0 or not mm.w or mm.w <= 0 then HideMinimapLines(1) return HideMinimapPins(1) end

	local half = Minimap:GetWidth() / 2
	local pxPerYard = half / radius
	local limit = half - 7
	local cf, sf = 1, 0
	if C_CVar.GetCVarBool("rotateMinimap") then
		local facing = GetPlayerFacing()
		if facing and not ns.IsSecret(facing) then cf, sf = cos(facing), sin(facing) end
	end
	DrawMinimapRoute(px, py, pxPerYard, cf, sf, half - 3)

	local n = 0
	for _, pt in ipairs(mm.points) do
		local ex = (pt.rx - px) * mm.w * pxPerYard      -- east, in minimap pixels
		local ny = -(pt.ry - py) * mm.h * pxPerYard     -- north
		local sx, sy = ex * cf + ny * sf, -ex * sf + ny * cf
		local d = sqrt(sx * sx + sy * sy)
		local show, edge = d <= limit, false
		if not show and pt.kind == "active" then
			sx, sy = sx * limit / d, sy * limit / d
			show, edge = true, true
		end
		if show then
			n = n + 1
			local pin = MinimapPin(n)
			pin:ClearAllPoints()
			pin:SetPoint("CENTER", Minimap, "CENTER", sx, sy)
			-- This runs many times a second and all that changes between runs is where the
			-- pin sits. What it looks like is only set when the pin is given something else
			-- to show (or the size setting changes).
			local scale = ns.db.pins.mmScale or 1
			local levels = ns.db.givers.levels and true or false
			if pin.point ~= pt or pin.lookScale ~= scale or pin.lookLevels ~= levels then
				pin.point, pin.lookScale, pin.lookEdge, pin.lookLevels = pt, scale, nil, levels
				P.ApplyMinimapLevel(pin, pt, levels, scale)
				if pt.spawn then
					pin:SetFrameLevel(Minimap:GetFrameLevel() + 5)
					ApplySpawnLook(pin, pt.spawn, 0.85 * scale)
				else
					pin:SetFrameLevel(Minimap:GetFrameLevel() + 6)
					pin.Dot:Hide()
					pin.Ring:Hide()
					pin.icon:Show()
					ns.SetIcon(pin.icon, pt.atlas or ATLAS[pt.kind] or ATLAS.waypoint)
					local size = ((pt.kind == "active") and 16 or 13) * scale
					pin:SetSize(size, size)
				end
			end
			if not pt.spawn and pin.lookEdge ~= edge then
				pin.lookEdge = edge
				pin:SetAlpha(edge and 0.75 or (pt.faded and 0.55 or 1))
			end
			pin:Show()
		end
	end
	HideMinimapPins(n + 1)
end

---------------------------------------------------------------------------
-- World map layer
---------------------------------------------------------------------------
-- Blizzard's map canvas code can load after NeverQuest, so the pin mixin and the data provider
-- start as plain method tables and get Blizzard's base methods when the world map attaches.
NeverQuestMapPinMixin = {}
NeverQuestSpawnPinMixin = {}
local PinMethods, SpawnPinMethods = {}, {}

-- The line under a known quest's marker that says where its place came from, or nil when
-- that is switched off.
function P.SourceLine(info)
	if not (info and info.known and ns.db.pins.sources) then return nil end
	return info.src == "library" and TR["From QuestieDB, the Questie team's quest database. Not yet seen in game by NeverQuest."]
		or info.src == "shipped" and TR["From the quest data NeverQuest ships."]
		or TR["Your own quest database, learned while playing."]
end

function PinMethods:OnLoad()
	self:SetScalingLimits(1, 1.0, 1.25)
end

-- The map sets which mouse buttons pass through a pin each time it's placed, and that call is
-- protected: from addon code during combat it would be blocked. Ours never change, so set
-- them once, outside combat.
function PinMethods:CheckMouseButtonPassthrough()
	if self.qmPassthrough or InCombatLockdown() then return end
	self.qmPassthrough = true
	self:SetPassThroughButtons("RightButton")
end

function PinMethods:OnAcquired(info)
	self.info = info
	self:UseFrameLevelType(info.frameLevel or "PIN_FRAME_LEVEL_WAYPOINT_LOCATION")
	ns.SetIcon(self.Icon, info.atlas)
	local size = (info.size or 22) * (ns.db.pins.wmScale or 1)
	self:SetSize(size, size)
	self.Icon:SetSize(size, size)
	self.Label:SetText(info.label or "")
	local c = info.labelColor
	if c then self.Label:SetTextColor(c[1], c[2], c[3]) else self.Label:SetTextColor(1, 1, 1) end
	self:SetAlpha(info.alpha or 1)
	self:SetPosition(info.x, info.y)
end

function PinMethods:OnMouseEnter()
	local info = self.info
	if not info then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if info.questID and (info.offer or info.turnin or info.known or info.partyHelp) then
		P:QuestTip(GameTooltip, info.questID, info.qtitle, info.qlevel, info.partyHelp and info.sub or nil)
		return
	end
	GameTooltip:AddLine(info.title or "", 1, 0.82, 0, true)
	if info.sub and info.sub ~= "" then GameTooltip:AddLine(info.sub, 1, 1, 1, true) end
	if info.known then
		-- Where the place came from is off by default (while the sources are being tested);
		-- /nq db sources turns it back on.
		local line = P.SourceLine(info)
		if line then GameTooltip:AddLine(line, 0.6, 0.6, 0.6) end
		GameTooltip:AddLine(TR["Click: set a waypoint.  Ctrl+click: not here, hide it."], 0.5, 0.8, 1, true)
	elseif info.user then
		GameTooltip:AddLine(TR["Click: make active.  Shift+click: remove."], 0.5, 0.8, 1)
	elseif info.legPin then
		GameTooltip:AddLine(TR["Next stop on the way. The arrow goes here first."], 0.5, 0.8, 1)
	elseif info.explore then
		GameTooltip:AddLine(TR["Walk into it to discover it. Click: point the arrow here."], 0.5, 0.8, 1, true)
	elseif info.partyHelp then
		GameTooltip:AddLine(TR["Your party still needs this. Click: point the arrow here."], 0.5, 0.8, 1, true)
	else
		GameTooltip:AddLine(ns.Lf("Guide step %s.  Click: point the arrow here.", info.label or ""), 0.5, 0.8, 1)
	end
	ns.TipShow()
end

function PinMethods:OnMouseLeave()
	GameTooltip:Hide()
end

function PinMethods:OnClick(button)
	local info = self.info
	if button ~= "LeftButton" or not info then return end
	if info.offer or info.turnin then
		local key = (info.offer and "pickup:" or "turnin:") .. info.questID
		if IsShiftKeyDown() then
			ns.Guide:Pin({ key = key, m = info.m, x = info.wx, y = info.wy, title = info.title, questID = info.questID })
		else
			ns.Nav:AddUser(info.m, info.wx, info.wy, info.title)
		end
	elseif info.known then
		if IsControlKeyDown() and ns.Fixes then
			ns.Fixes:NotHere(info.questID, info.m, info.wx, info.wy)
		else
			ns.Nav:AddUser(info.m, info.wx, info.wy, info.title)
		end
	elseif info.user then
		if IsShiftKeyDown() then
			ns.Nav:Remove(info.index)
		else
			PointClick({ user = true, index = info.index })
		end
	elseif info.step then
		ns.Guide:Pin(info.step)
	elseif info.partyHelp then
		ns.Guide:Pin({ key = "help:" .. info.questID, m = info.m, x = info.wx, y = info.wy, title = info.title, questID = info.questID })
	end
end

-- Spawn and objective spots, marks, rares. Right-click opens their menu, so it doesn't pass
-- through to the map (and no protected call is needed).
function SpawnPinMethods:OnLoad()
	self:SetScalingLimits(1, 0.9, 1.2)
end

function SpawnPinMethods:CheckMouseButtonPassthrough() end

function SpawnPinMethods:OnAcquired(p)
	self.point = p
	self:UseFrameLevelType(p.kind == "spot" and "PIN_FRAME_LEVEL_DIG_SITE" or "PIN_FRAME_LEVEL_GOSSIP")
	ApplySpawnLook(self, p, ns.db.pins.wmScale or 1)
	self:SetPosition(p.mx, p.my)
end

function SpawnPinMethods:OnMouseEnter()
	local p = self.point
	if not p then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	ns.Spawns:Tooltip(GameTooltip, p)
	GameTooltip:AddLine(p.mark and TR["Click: set a waypoint.  Shift+click: remove.  Right-click: options."]
		or TR["Click: set a waypoint.  Right-click: options."], 0.5, 0.8, 1, true)
	ns.TipShow()
end

function SpawnPinMethods:OnMouseLeave()
	GameTooltip:Hide()
end

function SpawnPinMethods:OnClick(button)
	local p = self.point
	if not p then return end
	if button == "RightButton" then
		ns.Spawns:PointMenu(self, p)
	elseif button == "LeftButton" then
		if p.mark and IsShiftKeyDown() then
			ns.Spawns:RemoveMark(p.mark)
		else
			ns.Spawns:SetWaypoint(p)
		end
	end
end

local provider = {}
P.provider = provider

function provider:RemoveAllData()
	self:GetMap():RemoveAllPinsByTemplate("NeverQuestMapPinTemplate")
	self:GetMap():RemoveAllPinsByTemplate("NeverQuestSpawnPinTemplate")
	if self.lines then
		for _, line in ipairs(self.lines) do line:Hide() end
	end
	self.liveLine = nil
end

-- The route line's first leg starts where you stand. The map only redraws when the route changes,
-- so while it's open and you walk, this moves that start with you.
function provider:FollowPlayer()
	local line = self.liveLine
	if not line or not WorldMapFrame or not WorldMapFrame:IsShown() then return end
	local map = self:GetMap()
	if not map or map:GetMapID() ~= self.liveMap then return end
	local lx, ly = ns.Nav.PlayerXY(self.liveMap)
	if not lx then return end
	-- Along the walkable way, the corners ahead change as you move: drawn again every 15 yards,
	-- as the minimap's line is (at 40 the two disagreed near you for a while).
	if self.drawnX and ns.Paths and ns.Paths:Lines() and ns.Paths:Has(self.liveMap) then
		local w, h = C_Map.GetMapWorldSize(self.liveMap)
		if w and sqrt(((lx - self.drawnX) * w) ^ 2 + ((ly - self.drawnY) * h) ^ 2) > 15 then return self:RefreshAllData() end
	end
	local canvas = map:GetCanvas()
	line:SetStartPoint("TOPLEFT", canvas, lx * canvas:GetWidth(), -ly * canvas:GetHeight())
end

function provider:Line(i)
	self.lines = self.lines or {}
	local line = self.lines[i]
	if not line then
		local canvas = self:GetMap():GetCanvas()
		if not self.lineFrame then
			self.lineFrame = CreateFrame("Frame", nil, canvas)
			self.lineFrame:SetAllPoints(canvas)
		end
		line = self.lineFrame:CreateLine(nil, "OVERLAY")
		line:SetColorTexture(1, 0.82, 0.1, 0.75)
		self.lines[i] = line
	end
	return line
end

function provider:RefreshAllData()
	self:RemoveAllData()
	if not ns.ready then return end
	local map = self:GetMap()
	local mapID = map:GetMapID()
	if not mapID then return end
	local firstPin

	-- Quest givers for the map you're looking at (any zone), level-appropriate unless the
	-- settings say otherwise, each with its level in the quest's difficulty color.
	local mapInfo = C_Map.GetMapInfo(mapID)
	local zoomedIn = mapInfo and mapInfo.mapType and mapInfo.mapType >= Enum.UIMapType.Zone
	local givers = ns.db.givers
	local questie = ns.QuestieOverlap()
	local offered = {}
	local here = ns.Quests.offerMap
	local thisZone = givers.otherZones or mapID == here or ns.Nav.GetZoneMap(mapID) == here
	if givers.worldmap and zoomedIn and not questie then
		local list = thisZone and ns.Quests:OffersForMap(mapID) or {}
		for _, o in ipairs(list) do offered[o.questID] = true end
		for _, o in ipairs(list) do
			if ns.Quests:OfferShown(o) then
				local x, y = ns.Nav.TranslatePoint(o.m, o.x, o.y, mapID)
				if Inside(x, y) then
					map:AcquirePin("NeverQuestMapPinTemplate", {
						x = x, y = y, m = o.m, wx = o.x, wy = o.y, offer = o, questID = o.questID,
						atlas = GiverAtlas(o), size = 18, alpha = o.trivial and 0.6 or 1,
						label = (givers.levels and o.level) and tostring(o.level) or "",
						labelColor = { ns.QuestColor(o.questID) }, frameLevel = "PIN_FRAME_LEVEL_TRACKED_CONTENT",
						title = ns.Lf("Pick up: %s", LevelTag(o) .. o.title), qtitle = o.title, qlevel = o.level,
					})
				end
			end
		end
	end
	-- Known quests from the quest database that the game isn't offering you right now.
	if givers.worldmap and zoomedIn and thisZone and not questie and ns.QuestDB then
		for _, k in ipairs(ns.QuestDB:MapPoints(mapID, offered)) do
			map:AcquirePin("NeverQuestMapPinTemplate", {
				x = k.x, y = k.y, m = k.q.m, wx = k.q.x, wy = k.q.y, known = true, questID = k.qid,
				atlas = ATLAS.giver, size = 15, alpha = 0.45,
				label = (givers.levels and k.q.l) and tostring(k.q.l) or "", labelColor = (function()
					local r, g, b = ns.LevelColor(k.q.l, k.qid) return { r * 0.8, g * 0.8, b * 0.8 } end)(),
				title = ns.Lf("Known quest: %s", (k.q.l and ("[" .. k.q.l .. "] ") or "") .. k.q.t), sub = k.sub, src = k.src,
				qtitle = k.q.t, qlevel = k.q.l,
			})
		end
	end
	-- (1.32) Areas still to discover on the zone you're looking at, when exploring is on.
	if zoomedIn and ns.Explore then
		for _, pt in ipairs(ns.Explore:MapPoints(mapID)) do
			map:AcquirePin("NeverQuestMapPinTemplate", {
				x = pt.x, y = pt.y, m = mapID, wx = pt.x, wy = pt.y, atlas = ns.Explore.ICON, size = 17, alpha = 0.95,
				label = "", explore = true, step = pt.step, title = pt.title, sub = pt.sub,
			})
		end
	end
	-- Where to hand in finished quests.
	if givers.turnins and zoomedIn then
		for _, q in ipairs(C_QuestLog.GetQuestsOnMap(mapID) or {}) do
			local qx, qy = ns.Num(q.x), ns.Num(q.y)
			if q.questID and qx and qy and C_QuestLog.IsComplete(q.questID) then
				local title = C_QuestLog.GetTitleForQuestID(q.questID) or ns.Lf("Quest %s", q.questID)
				map:AcquirePin("NeverQuestMapPinTemplate", {
					x = qx, y = qy, m = mapID, wx = qx, wy = qy, turnin = true, questID = q.questID,
					atlas = ATLAS.turnin, size = 18, label = "", frameLevel = "PIN_FRAME_LEVEL_TRACKED_CONTENT",
					title = ns.Lf("Turn in: %s", title), qtitle = title,
				})
			end
		end
	end

	-- What your party still needs.
	if zoomedIn then
		for _, pt in ipairs(P:PartyPoints()) do
			local x, y = ns.Nav.TranslatePoint(pt.m, pt.x, pt.y, mapID)
			if Inside(x, y) then
				map:AcquirePin("NeverQuestMapPinTemplate", {
					x = x, y = y, m = pt.m, wx = pt.x, wy = pt.y, partyHelp = true, questID = pt.questID,
					atlas = pt.atlas, size = 16, label = "", title = pt.title, sub = pt.sub, qtitle = pt.qtitle,
				})
			end
		end
	end

	-- Known spawns, objective spots, your marks and rares (under the quest and route pins).
	if ns.db.spawns.worldmap and ns.Spawns and not questie then
		for _, p in ipairs(ns.Spawns:MapPoints(mapID)) do
			map:AcquirePin("NeverQuestSpawnPinTemplate", p)
		end
	end
	if not ns.db.pins.worldmap then return end

	-- Your waypoint queue, numbered in order.
	for i, wp in ipairs(ns.char.waypoints) do
		local x, y = ns.Nav.TranslatePoint(wp.m, wp.x, wp.y, mapID)
		if Inside(x, y) then
			local pin = map:AcquirePin("NeverQuestMapPinTemplate", {
				x = x, y = y, user = true, index = i, label = tostring(i),
				atlas = i == 1 and ATLAS.active or ATLAS.waypoint,
				title = wp.title or ns.Lf("Waypoint %d", i),
				sub = string.format("%s  %.1f, %.1f", ns.Nav.MapName(wp.m), wp.x * 100, wp.y * 100),
			})
			firstPin = firstPin or pin
		end
	end

	-- Route preview: the guide's next steps, numbered and joined by a line from where you stand.
	-- The same stops as the minimap's line (RouteStops); one off the map you're looking at still
	-- bends the line, which heads off the map's edge toward it, as the minimap's heads off its rim.
	if ns.db.pins.route then
		local canvas = map:GetCanvas()
		local cw, ch = canvas:GetWidth(), canvas:GetHeight()
		local lx, ly = ns.Nav.PlayerXY(mapID)
		self.drawnX, self.drawnY = lx, ly
		local stops, after = {}, {}
		local onLine, rest = P:RouteStops()
		for _, list in ipairs({ { onLine, stops }, { rest, after } }) do
			for _, stop in ipairs(list[1]) do
				local x, y = ns.Nav.TranslatePoint(stop.m, stop.x, stop.y, mapID)
				if x then stop.wx, stop.wy = x, y list[2][#list[2] + 1] = stop end
			end
		end
		-- (the way to each stop on this map, for Paths.lua to work out: the leg's too)
		do
			local want = {}
			for _, stop in ipairs(stops) do
				if Inside(stop.wx, stop.wy) then want[#want + 1] = { x = stop.wx, y = stop.wy } end
			end
			P.WantWays(mapID, want)
		end
		local thickness = (ns.db.pins.lineWidth or 3) / math.max(0.1, map:GetCanvasScale())
		local lines = 0
		local fromYou = lx ~= nil
		self.liveMap = mapID
		-- A piece of the line, the part of it on the map: from (lx, ly) to (x, y), cut at the edges.
		local function Straight(x, y)
			local ax, ay, bx, by = ClipToMap(lx, ly, x, y)
			if ax then
				lines = lines + 1
				local line = self:Line(lines)
				line:SetThickness(thickness)
				line:SetStartPoint("TOPLEFT", canvas, ax * cw, -ay * ch)
				line:SetEndPoint("TOPLEFT", canvas, bx * cw, -by * ch)
				line:Show()
				-- (the piece that starts where you stand moves with you: FollowPlayer)
				if lines == 1 and fromYou and ax == lx and ay == ly then self.liveLine = line end
			end
			lx, ly = x, y
		end
		-- The line follows the walk over real ground where Paths.lua knows it (this zone's own map).
		local function Segment(x, y)
			if lx and ns.db.pins.routeLine then
				local way = ns.Paths:Route(mapID, lx, ly, x, y)
				for i = 1, way and #way or 0, 2 do Straight(way[i], way[i + 1]) end
				Straight(x, y)
			end
			lx, ly = x, y
		end
		-- Where you need to go next: the active target's next leg, then objectives, finished
		-- turn-ins and pickups, numbered by their place on the route. Turn-ins for quests that
		-- aren't done yet (and the NPC standing in for an unknown objective area) are still stops,
		-- so the line goes through them, as small unnumbered markers unless "turn-ins on the route"
		-- is on. Your own waypoint has its own pin (above).
		local active = ns.Nav:GetActive()
		-- (after: the guide's steps past your waypoint, pins with no line to them)
		for _, stop in ipairs(after) do stop.noLine = true stops[#stops + 1] = stop end
		for _, stop in ipairs(stops) do
			local x, y = stop.wx, stop.wy
			if Inside(x, y) then
				local pin
				if stop.leg then
					pin = map:AcquirePin("NeverQuestMapPinTemplate", {
						x = x, y = y, legPin = true, label = "", atlas = ATLAS.active,
						title = stop.leg.text or TR["Next waypoint"], sub = ns.Lf("On the way to: %s", active and active.title or TR["your target"]),
					})
				elseif stop.step then
					local step = stop.step
					local info = { x = x, y = y, step = step, atlas = StepAtlas(step), title = step.title, sub = step.sub }
					if stop.label then
						info.label = tostring(stop.label)
					else
						info.label, info.size, info.alpha = "", 14, 0.7
					end
					pin = map:AcquirePin("NeverQuestMapPinTemplate", info)
				end
				firstPin = firstPin or pin
			end
			if not stop.noLine then Segment(x, y) end
		end
	end
	-- Keep the route line just under the pins.
	if self.lineFrame and firstPin then
		self.lineFrame:SetFrameLevel(math.max(1, firstPin:GetFrameLevel() - 1))
	end
end

function provider:OnCanvasScaleChanged()
	local thickness = (ns.db.pins.lineWidth or 3) / math.max(0.1, self:GetMap():GetCanvasScale())
	for _, line in ipairs(self.lines or {}) do line:SetThickness(thickness) end
end

function provider:OnCanvasSizeChanged()
	self:RefreshAllData()
end

local function WorldMapClick(map, button, cursorX, cursorY)
	if not IsAltKeyDown() then return false end
	local mapID = map:GetMapID()
	if not mapID or not cursorX or not cursorY then return false end
	if button == "LeftButton" and ns.db.pins.altClick then
		ns.Nav:AddUser(mapID, cursorX, cursorY, nil)
		return true
	elseif button == "RightButton" and ns.db.spawns.markClick and ns.Spawns then
		ns.Spawns:OpenMarkMenu(mapID, cursorX, cursorY, map)
		return true
	end
	return false
end

function P:AttachWorldMap()
	if self.attached or not WorldMapFrame or not WorldMapFrame.AddDataProvider then return end
	if not MapCanvasPinMixin or not MapCanvasDataProviderMixin then return end
	self.attached = true
	Mixin(NeverQuestMapPinMixin, MapCanvasPinMixin)
	for k, v in pairs(PinMethods) do NeverQuestMapPinMixin[k] = v end
	Mixin(NeverQuestSpawnPinMixin, MapCanvasPinMixin)
	for k, v in pairs(SpawnPinMethods) do NeverQuestSpawnPinMixin[k] = v end
	local methods = {}
	for k, v in pairs(provider) do methods[k] = v end
	Mixin(provider, MapCanvasDataProviderMixin)
	for k, v in pairs(methods) do provider[k] = v end
	WorldMapFrame:AddDataProvider(provider)
	WorldMapFrame:AddCanvasClickHandler(WorldMapClick, 95)
	ns.Debug("world map layer attached")
end

---------------------------------------------------------------------------
-- Refresh wiring
---------------------------------------------------------------------------
local function Signature()
	local parts = {}
	for _, wp in ipairs(ns.char.waypoints) do table.insert(parts, string.format("%d%.3f%.3f", wp.m, wp.x, wp.y)) end
	table.insert(parts, "|")
	local n = 0
	for _, s in ipairs(ns.Guide.steps) do
		if s.m and n < 8 then
			n = n + 1
			table.insert(parts, string.format("%s%d%.3f%.3f", s.key or "", s.m, s.x, s.y))
		end
	end
	local gt = ns.Nav.guideTarget
	table.insert(parts, gt and gt.key or "-")
	table.insert(parts, ns.Route.lastLegKey or "-")
	table.insert(parts, ns.Spawns and ns.Spawns:Signature() or "-")
	return table.concat(parts, ",")
end

function P:Refresh(force)
	if not ns.ready then return end
	local sig = Signature()
	local changed = force or sig ~= self.lastSig
	self.lastSig = sig
	self:RebuildMinimap()
	if changed and self.attached and WorldMapFrame:IsShown() then provider:RefreshAllData() end
end

for _, msg in ipairs({ "OFFERS_UPDATED", "MAP_OFFERS_UPDATED" }) do
	ns:RegisterMessage(msg, function() ns.Debounce("giverpins", 0.3, function() P:Refresh(true) end) end)
end
for _, msg in ipairs({ "QUESTS_UPDATED", "WAYPOINTS_CHANGED", "GUIDE_UPDATED", "ROUTE_CHANGED", "PATHS_READY" }) do
	ns:RegisterMessage(msg, function() ns.Debounce("pins", 0.2, function() P:Refresh() end) end)
end
ns:RegisterMessage("SPAWNS_UPDATED", function() ns.Debounce("spawnpins", 0.3, function() P:Refresh(true) end) end)
ns:RegisterMessage("PARTY_UPDATED", function() ns.Debounce("partypins", 0.5, function() P:Refresh(true) end) end)
ns:RegisterEvent("ZONE_CHANGED_NEW_AREA", function() ns.Debounce("pins", 0.5, function() P:Refresh(true) end) end)
ns:RegisterEvent("ZONE_CHANGED", function() ns.Debounce("pins", 0.5, function() P:Refresh() end) end)
ns:RegisterEvent("PLAYER_LOGIN", function() P:AttachWorldMap() end)
ns:RegisterEvent("ADDON_LOADED", function(_, name)
	if name == "Blizzard_WorldMap" then P:AttachWorldMap() end
end)

ns:OnInit(function()
	local driver = CreateFrame("Frame")
	local acc = 0
	local sinceRebuild = 0
	driver:SetScript("OnUpdate", ns.Guard("Minimap pins", function(_, elapsed)
		acc = acc + elapsed
		sinceRebuild = sinceRebuild + elapsed
		if acc < 0.05 then return end
		acc = 0
		if P.attached then provider:FollowPlayer() end
		if not ns.db.pins.minimap then return end
		-- Which known spawns are near changes as you move.
		if sinceRebuild >= 4 and ns.db.spawns.minimap then
			sinceRebuild = 0
			P:RebuildMinimap()
		else
			P:UpdateMinimap()
		end
	end))
end)

ns:AddSlash("mmline", function()
	ns.db.pins.mmLine = not ns.db.pins.mmLine
	P:Refresh(true)
	ns.Print(ns.db.pins.mmLine and TR["route line on the minimap: on."] or TR["route line on the minimap: off."])
end, "/nq mmline - show or hide the route line on the minimap")
