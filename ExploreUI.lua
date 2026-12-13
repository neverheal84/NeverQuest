-- NeverQuest: the exploring window (1.32, /nq explore). Every zone the Explore achievements count
-- on the left, by continent, with how many of its areas you've found; on the right, the chosen
-- zone's areas: click one to point the arrow at it, or "Explore this zone" to have the guide take
-- you there and through every area left. The guide's help and the map pins switch at the bottom.
local _, ns = ...
local TR = ns.L
local W = {}
ns.ExploreUI = W

local WIDTH, HEIGHT = 740, 540
local LEFT_W = 250
local TOP = 78                 -- where the two lists start
local ZROW_H, AROW_H = 26, 40
local RIGHT_X = LEFT_W + 34
local RIGHT_W = WIDTH - RIGHT_X - 22
local LIST_H = HEIGHT - TOP - 62
local GREEN, GRAY, GOLD, TEAL = "|cff66ff66", "|cff8f97a8", "|cffffd100", "|cff38d9b8"
local DONE_ICON = "Interface\\RaidFrame\\ReadyCheck-Ready"

local function Text(parent, font, width)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	fs:SetJustifyH("LEFT")
	if width then fs:SetWidth(width) end
	if fs.SetWordWrap then fs:SetWordWrap(false) end
	return fs
end

-- A thin progress bar: a dark track and a teal fill, gold once full.
local function Bar(parent, width)
	local b = CreateFrame("Frame", nil, parent)
	b:SetSize(width, 4)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	b.bg:SetColorTexture(0.15, 0.19, 0.28, 0.9)
	b.fill = b:CreateTexture(nil, "ARTWORK")
	b.fill:SetPoint("TOPLEFT")
	b.fill:SetPoint("BOTTOMLEFT")
	b.width = width
	function b:Set(n, total)
		local f = (total and total > 0) and math.min(1, n / total) or 0
		self.fill:SetWidth(math.max(0.01, self.width * f))
		self.fill:SetShown(f > 0)
		if f >= 1 then self.fill:SetColorTexture(0.93, 0.76, 0.40, 1) else self.fill:SetColorTexture(0.22, 0.85, 0.72, 1) end
		self.frac = f
	end
	return b
end

-- The zones in list order: each continent's heading, then its zones by name.
function W:Lines()
	local E, out = ns.Explore, {}
	for _, c in ipairs(ns.ExploreData.continents) do
		local done, total = E:Continent(c)
		table.insert(out, { head = true, c = c, done = done, total = total })
		local zs = {}
		for _, m in ipairs(c.zones) do table.insert(zs, { m = m, name = E.ZoneName(m) }) end
		table.sort(zs, function(a, b) return a.name < b.name end)
		for _, z in ipairs(zs) do table.insert(out, z) end
	end
	return out
end

-- The zone to show first: where you are, else the one you're exploring, else the first not done.
function W:DefaultZone()
	local E = ns.Explore
	local here = E:Here()
	if E:Zone(here) then return here end
	local t = ns.char.exploreTarget
	if E:Zone(t) then return t end
	for _, l in ipairs(self:Lines()) do
		if l.m and not E:State(l.m).done then return l.m end
	end
	return ns.ExploreData.continents[1].zones[1]
end

function W:Build()
	if self.frame then return self.frame end
	local E, U = ns.Explore, ns.UI
	local f = CreateFrame("Frame", "NeverQuestExplore", UIParent, "BackdropTemplate")
	f:SetSize(WIDTH, HEIGHT)
	f:SetPoint("CENTER", 0, 30)
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	ns.Theme:Window(f)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f:SetClampedToScreen(true)
	table.insert(UISpecialFrames, "NeverQuestExplore")
	f:Hide()

	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetTexture(E.ICON)
	f.icon:SetSize(30, 30)
	f.icon:SetPoint("TOPLEFT", 14, -12)
	f.title = Text(f, "GameFontNormalLarge")
	f.title:SetPoint("TOPLEFT", 52, -14)
	f.title:SetText(TR["Exploring the world"])
	ns.Theme:Title(f.title)
	f.sum = Text(f, "GameFontHighlightSmall", WIDTH - 110)
	f.sum:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -5)
	f.how = Text(f, "GameFontDisableSmall", WIDTH - 70)
	f.how:SetPoint("TOPLEFT", 16, -56)
	f.how:SetText(TR["Find every area of a zone for its achievement, every zone of a continent for the continent's, and both for Explore Azeroth and the Legacy challenge Explorer."])
	ns.Theme:CloseButton(f, -6, -6)

	-- Left: the zones.
	local left = ns.Theme:Scroll(f)
	left:SetPoint("TOPLEFT", 12, -TOP)
	left:SetSize(LEFT_W, LIST_H)
	ns.Theme:Inset(left)
	left.content:SetSize(LEFT_W, 10)
	f.left = left
	self.zrows = {}
	local n = 2 + #ns.ExploreData.continents[1].zones + #ns.ExploreData.continents[2].zones
	for i = 1, n do
		local row = CreateFrame("Button", nil, left.content)
		row:SetSize(LEFT_W - 6, ZROW_H - 2)
		row:SetPoint("TOPLEFT", 3, -3 - (i - 1) * ZROW_H)
		row.sel = row:CreateTexture(nil, "BACKGROUND")
		row.sel:SetAllPoints()
		row.sel:Hide()
		ns.Theme:Row(row, row.sel)
		row.check = row:CreateTexture(nil, "ARTWORK")
		row.check:SetSize(14, 14)
		row.check:SetPoint("LEFT", 6, 0)
		row.label = Text(row, "GameFontNormal", LEFT_W - 110)
		row.label:SetPoint("LEFT", 24, 1)
		row.count = Text(row, "GameFontHighlightSmall", 60)
		row.count:SetJustifyH("RIGHT")
		row.count:SetPoint("RIGHT", -8, 3)
		row.bar = Bar(row, 52)
		row.bar:SetPoint("TOPRIGHT", row.count, "BOTTOMRIGHT", 0, -2)
		row:SetScript("OnClick", function(self)
			if self.m then W.sel = self.m W:Refresh() if W.frame.right.list.ScrollTo then W.frame.right.list:ScrollTo(0) end end
		end)
		row:SetScript("OnEnter", function(self)
			if not self.m then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			local s = E:State(self.m)
			GameTooltip:AddLine(E.ZoneName(self.m))
			GameTooltip:AddLine(ns.Lf("%s: %d of %d areas found.", E.ZoneName(self.m), s.n, s.total), 1, 1, 1, true)
			GameTooltip:AddLine(TR["Click: show its areas."], 0.6, 0.6, 0.6)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", GameTooltip_Hide)
		self.zrows[i] = row
	end
	left.content:SetHeight(n * ZROW_H + 6)

	-- Right: the chosen zone.
	local right = CreateFrame("Frame", nil, f)
	right:SetPoint("TOPLEFT", RIGHT_X, -TOP)
	right:SetSize(RIGHT_W, LIST_H)
	f.right = right
	right.name = Text(right, "GameFontNormalLarge", RIGHT_W - 250)
	ns.Theme:Title(right.name)
	right.name:SetPoint("TOPLEFT", 0, -2)
	right.found = Text(right, "GameFontHighlightSmall", RIGHT_W - 250)
	right.found:SetPoint("TOPLEFT", right.name, "BOTTOMLEFT", 0, -5)
	right.bar = Bar(right, 180)
	right.bar:SetPoint("TOPLEFT", right.found, "BOTTOMLEFT", 0, -5)
	right.go = U.Button(right, TR["Explore this zone"], 130, function()
		if W.sel then E:SetTarget(W.sel) W:Refresh() end
	end, "primary")
	right.go:SetPoint("TOPRIGHT", 0, 0)
	right.go:SetScript("OnEnter", function(b)
		GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
		GameTooltip:AddLine(TR["Explore this zone"])
		GameTooltip:AddLine(TR["The guide takes you there and through every area left, in a good walking order, ahead of your quests. Then on to the nearest zone with areas left. Guide help below switches it off."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	right.go:SetScript("OnLeave", GameTooltip_Hide)
	right.point = U.Button(right, TR["Point the arrow"], 110, function()
		if W.sel then W:PointNearest(W.sel) end
	end)
	right.point:SetPoint("RIGHT", right.go, "LEFT", -6, 0)
	right.point:SetScript("OnEnter", function(b)
		GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
		GameTooltip:AddLine(TR["Point the arrow"])
		GameTooltip:AddLine(TR["At this zone's nearest area you haven't found."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	right.point:SetScript("OnLeave", GameTooltip_Hide)

	local list = ns.Theme:Scroll(right)
	list:SetPoint("TOPLEFT", 0, -60)
	list:SetSize(RIGHT_W - 14, LIST_H - 60)
	list.content:SetSize(RIGHT_W - 14, 10)
	right.list = list
	self.arows = {}
	for i = 1, 30 do
		local row = CreateFrame("Button", nil, list.content)
		row:SetSize(RIGHT_W - 16, AROW_H - 2)
		row:SetPoint("TOPLEFT", 0, -(i - 1) * AROW_H)
		ns.Theme:Row(row)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(26, 26)
		row.icon:SetPoint("LEFT", 4, 0)
		row.title = Text(row, "GameFontNormal", RIGHT_W - 130)
		row.title:SetPoint("TOPLEFT", 38, -4)
		row.right = Text(row, "GameFontHighlightSmall", 80)
		row.right:SetJustifyH("RIGHT")
		row.right:SetPoint("TOPRIGHT", -6, -5)
		row.sub = Text(row, "GameFontHighlightSmall", RIGHT_W - 60)
		row.sub:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -3)
		row:SetScript("OnClick", function(self) if self.step then ns.Guide:Pin(self.step) end end)
		row:SetScript("OnEnter", function(self)
			if not self.step then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(self.step.navTitle)
			if self.tip then GameTooltip:AddLine(self.tip, 1, 1, 1, true) end
			GameTooltip:AddLine(TR["Click: point the arrow here."], 0.6, 0.6, 0.6)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", GameTooltip_Hide)
		self.arows[i] = row
	end

	-- Bottom: the guide's help and the map pins.
	f.mode = U.Cycle(f, 14, -(HEIGHT - 46), TR["Guide help:"], E.MODES, function() return E:Mode() end,
		function(v) E:SetMode(v) W:Refresh() end,
		TR["Off: the guide leaves exploring alone. On the way: an area close to your route goes into the guide and the arrow takes you through it. Every area in this zone first: the areas left where you are (or in the zone you chose here) come before your quests."])
	f.pins = U.Check(f, 330, -(HEIGHT - 46), TR["Undiscovered areas on the maps"],
		function() return ns.db.explore.pins ~= false end,
		function(v) ns.db.explore.pins = v E:Changed() end)
	f.done = U.Button(f, TR["Done"], 90, function() f:Hide() end, "primary")
	f.done:SetPoint("BOTTOMRIGHT", -14, 12)

	f:SetScript("OnShow", function() W:Refresh() end)
	local acc = 0
	f:SetScript("OnUpdate", function(_, el)   -- distances, while it's open
		acc = acc + (el or 0)
		if acc >= 1 then acc = 0 W:RefreshDistances() end
	end)
	self.frame = f
	return f
end

-- The step for an area, for the arrow.
local function AreaStep(m, i, a)
	local p = a[6]
	return { key = "explore:" .. m .. ":" .. i, m = m, x = p[1] / 1000, y = p[2] / 1000,
		title = ns.Lf("Discover %s", ns.Explore.Name(a)), navTitle = ns.Explore.Name(a) }
end

-- The arrow at a zone's nearest area left (the point of it nearest you).
function W:PointNearest(m)
	local E = ns.Explore
	local best, bd
	for _, it in ipairs(E:Left(m)) do
		local p = it.a[6]
		for k = 1, #p - 1, 2 do
			local d = ns.Nav.Distance(m, p[k] / 1000, p[k + 1] / 1000) or math.huge
			if not bd or d < bd then
				best, bd = AreaStep(m, it.i, it.a), d
				best.x, best.y = p[k] / 1000, p[k + 1] / 1000
			end
		end
	end
	if best then ns.Guide:Pin(best) end
	return best
end

function W:RefreshDistances()
	local f = self.frame
	if not (f and f:IsShown()) then return end
	for _, row in ipairs(self.arows) do
		if row:IsShown() and row.step and not row.found then
			local d = ns.Nav.Distance(row.step.m, row.step.x, row.step.y)
			row.right:SetText(d and d < math.huge and ns.Yards(d) or "")
		end
	end
end

function W:Refresh()
	local f = self.frame
	if not (f and f:IsShown()) then return end
	local E = ns.Explore
	E:Forget()
	if not E:Zone(self.sel) then self.sel = self:DefaultZone() end
	local here = E:Here()
	local target = ns.char.exploreTarget

	-- The summary.
	local bits, all = {}, true
	for _, c in ipairs(ns.ExploreData.continents) do
		local done, total = E:Continent(c)
		if done < total then all = false end
		table.insert(bits, ns.Lf("%s: %d of %d zones", E.ContName(c), done, total))
	end
	table.insert(bits, all and (GREEN .. TR["Explore Azeroth: done"] .. "|r") or TR["Explore Azeroth: both continents"])
	f.sum:SetText(table.concat(bits, "  ·  "))

	-- The zones.
	local lines = self:Lines()
	for i, row in ipairs(self.zrows) do
		local l = lines[i]
		row.m = l and l.m or nil
		if not l then
			row:Hide()
		elseif l.head then
			row.label:SetText(GOLD .. E.ContName(l.c) .. "|r")
			row.label:SetFontObject("GameFontNormal")
			row.count:SetText(string.format("%d / %d", l.done, l.total))
			row.bar:Set(l.done, l.total)
			row.check:SetShown(l.done >= l.total)
			row.check:SetTexture(DONE_ICON)
			row.sel:Hide()
			row:Show()
		else
			local s = E:State(l.m)
			local name = l.name
			if l.m == here then name = name .. " " .. TEAL .. TR["(here)"] .. "|r" end
			row.label:SetText(s.done and (GRAY .. name .. "|r") or name)
			row.label:SetFontObject("GameFontHighlight")
			row.count:SetText(string.format("%d / %d", s.n, s.total))
			row.bar:Set(s.n, s.total)
			if s.done then
				row.check:SetTexture(DONE_ICON) row.check:Show()
			elseif l.m == target and E:Mode() == "zone" then
				row.check:SetTexture(E.ICON) row.check:Show()
			else
				row.check:Hide()
			end
			row.sel:SetShown(l.m == self.sel)
			row:Show()
		end
	end

	-- The chosen zone.
	local m = self.sel
	local z, s = E:Zone(m), E:State(m)
	local right = f.right
	right.name:SetText(E.ZoneName(m))
	right.found:SetText(ns.Lf("%s: %d of %d areas found.", E.ZoneName(m), s.n, s.total)
		.. (s.done and ("  " .. GREEN .. TR["Fully explored."] .. "|r") or ""))
	right.bar:Set(s.n, s.total)
	local exploring = (target == m or (not target and m == here)) and E:Mode() == "zone"
	right.go:SetText(exploring and TR["Exploring it"] or TR["Explore this zone"])
	right.go:SetEnabled(not s.done and not exploring)
	right.point:SetEnabled(not s.done)

	-- Its areas: the ones left first, then the ones found.
	local order = {}
	for i, a in ipairs(z) do table.insert(order, { i = i, a = a, found = s.found[i] and true or false }) end
	table.sort(order, function(p, q)
		if p.found ~= q.found then return not p.found end
		return E.Name(p.a) < E.Name(q.a)
	end)
	local level = UnitLevel("player") or 1
	for k, row in ipairs(self.arows) do
		local it = order[k]
		if it then
			local a = it.a
			row.step = AreaStep(m, it.i, a)
			row.found = it.found
			row.icon:SetTexture(it.found and DONE_ICON or E.ICON)
			row.title:SetText(it.found and (GRAY .. E.Name(a) .. "|r") or E.Name(a))
			local sub
			if it.found then
				sub = GREEN .. TR["Found"] .. "|r"
				row.tip = nil
			else
				local warn = E.Warning(a)
				sub = ns.Lf("Level %d", a[3] or 1)
				if (a[3] or 0) > level + 5 then sub = "|cffff8040" .. sub .. "|r" end
				if warn then sub = sub .. "  ·  |cffff8040" .. warn .. "|r" end
				row.tip = warn
			end
			row.sub:SetText(sub)
			row.right:SetText("")
			row:Show()
		else
			row.step, row.found, row.tip = nil, nil, nil
			row:Hide()
		end
	end
	right.list.content:SetHeight(#order * AROW_H + 4)
	self:RefreshDistances()
	f.mode:SetText(E:Mode() == "off" and TR["Off"] or E:Mode() == "way" and TR["On the way"] or TR["Every area in this zone first"])
	f.pins:SetChecked(ns.db.explore.pins ~= false)
end

function W:Open(m)
	local f = self:Build()
	if m and ns.Explore:Zone(m) then self.sel = m end
	f:Show()
	self:Refresh()
	return f
end

function W:Toggle()
	local f = self:Build()
	if f:IsShown() then f:Hide() else self:Open() end
end
