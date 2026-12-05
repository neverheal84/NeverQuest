-- NeverQuest: the Dungeons window (/nq dungeons). Every dungeon on the left, each with a tick for
-- the route to gather its quests; the chosen dungeon's quests on the right, each with a tick to go
-- and get it now. Click a quest to point the arrow at its giver, or at the entrance.
local _, ns = ...
local TR = ns.L
local W = {}
ns.DungeonsUI = W

local WIDTH, HEIGHT = 680, 486
local LEFT_W = 240
local DROW_H, QROW_H = 36, 42
local DROWS, QROWS = 10, 7
local RIGHT_W = WIDTH - LEFT_W - 40

W.doff, W.qoff = 0, 0

local function Text(parent, font, width)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	fs:SetJustifyH("LEFT")
	if width then fs:SetWidth(width) end
	if fs.SetWordWrap then fs:SetWordWrap(false) end
	return fs
end

local function Tip(frame, title, text)
	frame:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(title)
		if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", GameTooltip_Hide)
end

local KEYS = "__keys"   -- the Instance keys entry at the top of the list

local function Clamp(v, lo, hi) if v < lo then return lo end if v > hi then return hi end return v end

function W:Build()
	if self.frame then return self.frame end
	local DQ, U = ns.Dungeons, ns.UI
	local f = CreateFrame("Frame", "NeverQuestDungeons", UIParent, "BackdropTemplate")
	f:SetSize(WIDTH, HEIGHT)
	f:SetPoint("CENTER", 0, 30)
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	ns.ApplyBackdrop(f, 0.97)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f:SetClampedToScreen(true)
	table.insert(UISpecialFrames, "NeverQuestDungeons")
	f:Hide()

	f.title = Text(f, "GameFontNormalLarge")
	f.title:SetPoint("TOPLEFT", 16, -14)
	f.title:SetText(TR["Dungeon quests"])
	f.text = Text(f, "GameFontHighlightSmall", WIDTH - 210)
	f.text:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -5)
	f.text:SetText(TR["Tick a dungeon and the route gathers its quests a couple of levels early. Tick a quest to go and get it now. Instance keys come first."])
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)
	f.range = U.Dropdown(f, 130, TR["Show"], { { "near", TR["Near my level"] }, { "all", TR["All dungeons"] } },
		function() return ns.db.window.dungeonsAll and "all" or "near" end,
		function(v) ns.db.window.dungeonsAll = (v == "all") or nil W.doff = 0 W:Refresh() end,
		function(v) return v == "all" and TR["All dungeons"] or TR["Near my level"] end)
	f.range:SetPoint("TOPRIGHT", -34, -14)

	-- Left: the dungeons.
	local left = CreateFrame("Frame", nil, f, "BackdropTemplate")
	left:SetPoint("TOPLEFT", 12, -60)
	left:SetSize(LEFT_W, DROWS * DROW_H + 6)
	left:EnableMouseWheel(true)
	left:SetScript("OnMouseWheel", function(_, delta) W.doff = W.doff - delta W:Refresh() end)
	f.left = left
	self.drows = {}
	for i = 1, DROWS do
		local row = CreateFrame("Button", nil, left)
		row:SetSize(LEFT_W - 6, DROW_H - 2)
		row:SetPoint("TOPLEFT", 3, -3 - (i - 1) * DROW_H)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row.bg = row:CreateTexture(nil, "BACKGROUND")
		row.bg:SetAllPoints()
		row.bg:SetColorTexture(1, 0.82, 0, 0.14)
		row.bg:Hide()
		row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
		row.check:SetSize(22, 22)
		row.check:SetPoint("LEFT", 2, 0)
		row.check:SetScript("OnClick", function(cb)
			if row.dungeon == KEYS then DQ:SetKeysOn(cb:GetChecked() and true or false) W:Refresh()
			elseif row.dungeon then DQ:SetWanted(row.dungeon, cb:GetChecked() and true or false) W:Refresh() end
		end)
		Tip(row.check, "Gather on the route", "Ticked: the route picks up this dungeon's quests, and the quests before them, a couple of levels before you're ready.")
		row.label = Text(row, "GameFontNormal", LEFT_W - 84)
		row.label:SetPoint("TOPLEFT", 28, -4)
		row.levels = Text(row, "GameFontHighlightSmall", 48)
		row.levels:SetJustifyH("RIGHT")
		row.levels:SetPoint("TOPRIGHT", -4, -5)
		row.sub = Text(row, "GameFontDisableSmall", LEFT_W - 40)
		row.sub:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -3)
		row:SetScript("OnClick", function(_, button)
			if not row.dungeon then return end
			W.sel, W.qoff = row.dungeon, 0
			if button == "RightButton" and row.item and row.dungeon ~= KEYS then ns.UI:DungeonMenu(row.item) end
			W:Refresh()
		end)
		self.drows[i] = row
	end

	-- Right: the chosen dungeon's quests.
	local right = CreateFrame("Frame", nil, f)
	right:SetPoint("TOPLEFT", LEFT_W + 26, -60)
	right:SetSize(RIGHT_W, DROWS * DROW_H + 6)
	right:EnableMouseWheel(true)
	right:SetScript("OnMouseWheel", function(_, delta) W.qoff = W.qoff - delta W:Refresh() end)
	f.right = right
	right.name = Text(right, "GameFontNormalLarge", RIGHT_W - 170)
	right.name:SetPoint("TOPLEFT", 0, -2)
	right.state = Text(right, "GameFontHighlightSmall", RIGHT_W)
	right.state:SetPoint("TOPLEFT", right.name, "BOTTOMLEFT", 0, -4)
	right.counts = Text(right, "GameFontDisableSmall", RIGHT_W)
	right.counts:SetPoint("TOPLEFT", right.state, "BOTTOMLEFT", 0, -3)
	right.entrance = U.Button(right, TR["Entrance"], 80, function()
		local s = W:Selected()
		if s and s.ent then
			ns.Guide:Pin({ key = "dq:" .. s.name, m = s.ent.m, x = s.ent.x, y = s.ent.y, navTitle = ns.Lf("Entrance: %s", DQ:Display(s.name)) })
		end
	end)
	right.entrance:SetPoint("TOPRIGHT", 0, 0)
	Tip(right.entrance, "Point the arrow at the entrance")
	right.all = U.Button(right, TR["Get all"], 76, function()
		local s = W:Selected()
		if s and s.keys then DQ:GetAllKeys() W:Refresh()
		elseif s then DQ:GetAll(s.name) W:Refresh() end
	end)
	right.all:SetPoint("RIGHT", right.entrance, "LEFT", -4, 0)
	Tip(right.all, "Go and get all its quests", "Every quest of this dungeon you can pick up now, or the quest that opens it, goes on your route.")
	right.empty = Text(right, "GameFontDisable", RIGHT_W)
	right.empty:SetPoint("TOPLEFT", 0, -66)
	self.qrows = {}
	for i = 1, QROWS do
		local row = CreateFrame("Button", nil, right)
		row:SetSize(RIGHT_W, QROW_H - 2)
		row:SetPoint("TOPLEFT", 0, -58 - (i - 1) * QROW_H)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
		row.check:SetSize(22, 22)
		row.check:SetPoint("TOPLEFT", 0, -2)
		row.check:SetScript("OnClick", function(cb)
			local r, line = row.r, row.line
			if r and r.target and ns.Advisor then
				ns.Advisor:GoBack(r.target, cb:GetChecked() and true or false)
				W:Refresh()
			elseif line and line.go then
				-- Nothing to pick up from a giver (it starts from a dropped item, or its giver
				-- isn't known): a waypoint to where it drops, or the dungeon's entrance.
				ns.Dungeons:GoTo(line.go, cb:GetChecked() and true or false)
				W:Refresh()
			end
		end)
		Tip(row.check, "Go and get it now", "Ticked: it goes on your route like a quest you went back for, whatever level the dungeon is. If an earlier quest opens it, that one goes on first.")
		row.title = Text(row, "GameFontNormal", RIGHT_W - 110)
		row.title:SetPoint("TOPLEFT", 26, -4)
		row.xp = Text(row, "GameFontHighlightSmall", 80)
		row.xp:SetJustifyH("RIGHT")
		row.xp:SetPoint("TOPRIGHT", -2, -5)
		row.sub = Text(row, "GameFontHighlightSmall", RIGHT_W - 30)
		row.sub:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -3)
		row:SetScript("OnClick", function(_, button)
			local line, r = row.line, row.r
			if not (line and r) then return end
			if button == "RightButton" then
				ns.UI:DungeonQuestMenu({ dungeonQuest = r.qid, dungeonTarget = r.target, title = line.title,
					m = line.m, x = line.x, y = line.y, navTitle = line.navTitle, key = "dq:" .. r.qid })
			elseif line.m then
				ns.Guide:Pin({ key = "dq:" .. r.qid, m = line.m, x = line.x, y = line.y, navTitle = line.navTitle,
					questID = (r.status == "log") and r.qid or nil })
			end
		end)
		Tip(row, "Click: point the arrow there", "Right-click: go and get it, skip it, or open it in your quest log.")
		self.qrows[i] = row
	end

	-- Bottom.
	f.on = U.Check(f, 14, -(HEIGHT - 40), TR["Gather ticked dungeons' quests on the route"],
		function() return ns.Dungeons:On() end,
		function(v) ns.Dungeons:SetOn(v) W:Refresh() end,
		TR["Off: the route doesn't gather any dungeon's quests by itself. You can still tick quests here to go and get them."])
	f.done = U.Button(f, TR["Done"], 90, function() f:Hide() end)
	f.done:SetPoint("BOTTOMRIGHT", -14, 12)
	f:SetScript("OnShow", function() W:Refresh() end)
	self.frame = f
	return f
end

function W:Selected()
	for _, s in ipairs(self.list or {}) do if s.name == self.sel then return s end end
	return nil
end

function W:Refresh()
	local f = self.frame
	if not (f and f:IsShown()) then return end
	local DQ = ns.Dungeons
	local list = DQ:Summary(ns.db.window.dungeonsAll)
	local keyRows = DQ:KeyRows()
	if #keyRows > 0 then table.insert(list, 1, { name = KEYS, keys = true, rows = keyRows }) end
	self.list = list
	local sel = self:Selected()
	if not sel then
		for _, s in ipairs(list) do if s.gathering then sel = s break end end
		sel = sel or list[1]
		self.sel = sel and sel.name
		self.qoff = 0
	end
	f.range:Update()
	f.on:SetChecked(DQ:On())

	-- The dungeons; keep the chosen one in view.
	self.doff = Clamp(self.doff, 0, math.max(0, #list - DROWS))
	for i, row in ipairs(self.drows) do
		local s = list[i + self.doff]
		row.dungeon, row.item = s and s.name or nil, nil
		if s and s.keys then
			local have, n, now = 0, #s.rows, false
			for _, r in ipairs(s.rows) do
				if r.have then have = have + 1 elseif (UnitLevel("player") or 1) >= r.key.from then now = true end
			end
			row.label:SetText(TR["|cffffd100Instance keys|r"])
			row.levels:SetText("")
			row.sub:SetText(((now and DQ:KeysOn()) and ("|cff66ff66" .. TR["gathering"] .. "|r  ") or "") .. ns.Lf("%d of %d collected", have, n))
			row.check:SetChecked(DQ:KeysOn())
			row.bg:SetShown(s.name == self.sel)
			row:Show()
		elseif s then
			row.item = { dungeonRow = s.name, title = s.name, m = s.ent and s.ent.m, x = s.ent and s.ent.x, y = s.ent and s.ent.y,
				navTitle = ns.Lf("Entrance: %s", DQ:Display(s.name)), key = "dq:" .. s.name }
			local live = DQ:On() and DQ:Wanted(s.name)
			row.label:SetText((live and "" or "|cff999999") .. s.name .. (live and "" or "|r"))
			row.levels:SetText(s.d.from .. "-" .. s.d.to)
			local c = s.counts
			local bits = {}
			if c.open + c.pre > 0 then bits[#bits + 1] = ns.Lf("%d to get", c.open + c.pre) end
			if c.log > 0 then bits[#bits + 1] = ns.Lf("%d in log", c.log) end
			if c.later > 0 then bits[#bits + 1] = ns.Lf("%d later", c.later) end
			if c.done > 0 then bits[#bits + 1] = ns.Lf("%d done", c.done) end
			row.sub:SetText((s.gathering and "|cff66ff66gathering|r  " or "") .. (#bits > 0 and table.concat(bits, ", ") or TR["no quests known"]))
			row.check:SetChecked(DQ:Wanted(s.name))
			row.bg:SetShown(s.name == self.sel)
			row:Show()
		else
			row:Hide()
		end
	end

	-- The chosen dungeon.
	local right = f.right
	for _, row in ipairs(self.qrows) do row:Hide() row.r, row.line = nil, nil end
	if not sel then
		right.name:SetText(ns.db.window.dungeonsAll and TR["No dungeons for your side"] or TR["No dungeons near your level"])
		right.state:SetText(ns.db.window.dungeonsAll and "" or TR["Show: All dungeons lists the rest."])
		right.counts:SetText("")
		right.entrance:Hide()
		right.all:Hide()
		right.empty:SetText("")
		return
	end
	local plan = DQ:Active() and DQ:Plan() or { byQuest = {} }
	if sel.keys then
		local have, open = 0, 0
		for _, r in ipairs(sel.rows) do
			if r.have then have = have + 1 end
			if r.target then open = open + 1 end
		end
		right.name:SetText(TR["Instance keys"])
		right.state:SetText(DQ:KeysOn() and TR["|cff66ff66the route gets each key from its level, ahead of other quests|r"]
			or TR["|cff999999not ticked: the route leaves the keys alone|r"])
		right.counts:SetText(ns.Lf("%d of %d collected. Tick one to go and get it now.", have, #sel.rows))
		right.entrance:Hide()
		right.all:SetShown(open > 0)
		right.empty:SetText("")
		self.qoff = Clamp(self.qoff, 0, math.max(0, #sel.rows - QROWS))
		for i, row in ipairs(self.qrows) do
			local r = sel.rows[i + self.qoff]
			if r then
				local line = DQ:KeyLine(r, plan)
				row.r = { qid = r.quest, target = r.target, status = r.have and "done" or r.status, key = r.key }
				row.line = line
				row.title:SetText(line.done and ("|cff808080" .. line.title .. "|r") or line.title)
				row.sub:SetText(line.sub or "")
				row.xp:SetText(line.right or "")
				row.check:SetShown(line.canGet and true or false)
				row.check:SetChecked(line.going and true or false)
				row:Show()
			end
		end
		return
	end
	right.name:SetText(DQ:Display(sel.name) .. "  |cff999999" .. sel.d.from .. "-" .. sel.d.to .. "|r")
	local keyText = DQ:KeyText(sel.name)
	right.state:SetText(sel.state .. (keyText and ("  ·  " .. keyText) or ""))
	right.counts:SetText(sel.countsText)
	right.entrance:SetShown(sel.ent ~= nil)
	right.all:SetShown(sel.counts.open + sel.counts.pre > 0)
	local rows = sel.rows
	self.qoff = Clamp(self.qoff, 0, math.max(0, #rows - QROWS))
	right.empty:SetText(#rows == 0 and TR["NeverQuest doesn't know any of its quests yet. They're learned from QuestieDB and as the game shows them."] or "")
	for i, row in ipairs(self.qrows) do
		local r = rows[i + self.qoff]
		if r then
			local line = DQ:QuestLine(r, sel.ent, plan)
			row.r, row.line = r, line
			row.title:SetText(line.done and ("|cff808080" .. line.title .. "|r") or line.title)
			row.sub:SetText(line.sub or "")
			row.xp:SetText(line.xp and ("+" .. ns.Comma(line.xp) .. " XP") or "")
			row.check:SetShown(line.canGet and true or false)
			row.check:SetChecked(line.going and true or false)
			row:Show()
		end
	end
end

function W:Open()
	local f = self:Build()
	f:Show()
	self:Refresh()
	return f
end

function W:Toggle()
	local f = self:Build()
	if f:IsShown() then f:Hide() else self:Open() end
end

local function Later() ns.Debounce("dungeonsui", 0.5, function() W:Refresh() end) end
ns:RegisterMessage("QUESTS_UPDATED", Later)
ns:RegisterMessage("QUESTDB_UPDATED", Later)
for _, event in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "PLAYER_LEVEL_UP" }) do
	ns:RegisterEvent(event, Later)
end
