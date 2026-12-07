-- NeverQuest: the Darkmoon Faire window (/nq faire). The Faire's people on the left; on the right,
-- what the chosen one takes (the items, how many, how many you have) and what it pays. Click a
-- row to point the arrow at them, at the site the Faire is at or goes to next.
local _, ns = ...
local TR = ns.L
local W = {}
ns.DarkmoonUI = W

local WIDTH, HEIGHT = 700, 492
local LEFT_W = 230
local DROW_H, QROW_H = 38, 40
local DROWS, QROWS = 8, 7
local RIGHT_W = WIDTH - LEFT_W - 40

W.qoff = 0
W.sel = "yebb"

local function Text(parent, font, width, wrap)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	fs:SetJustifyH("LEFT")
	if width then fs:SetWidth(width) end
	if fs.SetWordWrap then fs:SetWordWrap(wrap and true or false) end
	return fs
end

local function Clamp(v, lo, hi) if v < lo then return lo end if v > hi then return hi end return v end

local GREEN, GRAY, GOLD = "|cff66ff66", "|cff999999", "|cffffd100"

-- A row's second line and its right-hand text, from DM:Line().
function W.RowText(l)
	local DM, r = ns.Darkmoon, l.r
	local item = DM.ItemName(r)
	local bank = (l.bank or 0) > 0 and (" " .. ns.Lf("(+%d in the bank)", l.bank)) or ""
	local sub, right
	if r.kind == "prize" then
		right = ns.Lf("%d tickets", l.need)
		if l.state == "level" then sub = GRAY .. ns.Lf("from level %d", r.level or 1) .. "|r"
		elseif l.have >= l.need then sub = GREEN .. ns.Lf("You have %d tickets: enough.", l.have) .. "|r" .. bank
		else sub = ns.Lf("You have %d of %d tickets.", l.have, l.need) .. bank end
	elseif r.kind == "deck" then
		sub = GRAY .. ns.Lf("%s: not in WoW Forever yet.", item) .. "|r"
		right = ""
	elseif r.kind == "fortune" then
		sub = (l.have > 0) and (GREEN .. ns.Lf("You have %s: use it to start the quest.", item) .. "|r")
			or ns.Lf("Starts from %s, one of Sayge's fortunes.", item)
		right = ""
	else
		local what = ns.Lf("%d %s", l.need, item)
		if l.state == "ready" then
			sub = GREEN .. ns.Lf("Ready: you have %d of %d %s.", l.have, l.need, item) .. "|r" .. bank
		elseif l.state == "level" then
			sub = GRAY .. what .. "  ·  " .. ns.Lf("from level %d", r.level or 1) .. "|r"
		elseif l.state == "repLow" then
			sub = GRAY .. what .. "  ·  " .. ns.Lf("after %d Darkmoon Faire reputation", r.repMin) .. "|r"
		elseif l.state == "repHigh" then
			sub = GRAY .. what .. "  ·  " .. ns.Lf("no longer offered: your reputation is past %d", r.repMax) .. "|r"
		else
			sub = what .. "  ·  " .. ns.Lf("you have %d", l.have) .. bank
		end
		if (r.tickets or 0) > 0 then
			right = ns.Pl(r.tickets, "+%d ticket", "+%d tickets", r.tickets)
			if l.times > 1 then right = right .. " x" .. l.times end
		else
			right = TR["a pet"]
		end
	end
	return sub, right
end

function W:Build()
	if self.frame then return self.frame end
	local DM, U = ns.Darkmoon, ns.UI
	local f = CreateFrame("Frame", "NeverQuestDarkmoon", UIParent, "BackdropTemplate")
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
	table.insert(UISpecialFrames, "NeverQuestDarkmoon")
	f:Hide()

	f.title = Text(f, "GameFontNormalLarge")
	f.title:SetPoint("TOPLEFT", 16, -14)
	f.title:SetText(TR["The Darkmoon Faire"])
	f.when = Text(f, "GameFontHighlightSmall", WIDTH - 190)
	f.when:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -5)
	f.you = Text(f, "GameFontDisableSmall", WIDTH - 190)
	f.you:SetPoint("TOPLEFT", f.when, "BOTTOMLEFT", 0, -3)
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)
	f.go = U.Button(f, TR["Go to the Faire"], 130, function() DM:GoTo("silas") end)
	f.go:SetPoint("TOPRIGHT", -34, -14)
	f.go:SetScript("OnEnter", function(b)
		GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
		GameTooltip:AddLine(TR["Point the arrow at the Faire"])
		GameTooltip:AddLine(TR["Where it is now, or where it goes next."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.go:SetScript("OnLeave", GameTooltip_Hide)

	-- Left: the Faire's people.
	local left = CreateFrame("Frame", nil, f)
	left:SetPoint("TOPLEFT", 12, -66)
	left:SetSize(LEFT_W, DROWS * DROW_H + 6)
	f.left = left
	self.drows = {}
	for i = 1, DROWS do
		local row = CreateFrame("Button", nil, left)
		row:SetSize(LEFT_W - 6, DROW_H - 2)
		row:SetPoint("TOPLEFT", 3, -3 - (i - 1) * DROW_H)
		row.bg = row:CreateTexture(nil, "BACKGROUND")
		row.bg:SetAllPoints()
		row.bg:SetColorTexture(1, 0.82, 0, 0.14)
		row.bg:Hide()
		row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		row.label = Text(row, "GameFontNormal", LEFT_W - 20)
		row.label:SetPoint("TOPLEFT", 8, -4)
		row.sub = Text(row, "GameFontDisableSmall", LEFT_W - 20)
		row.sub:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -3)
		row:SetScript("OnClick", function()
			if row.key then W.sel, W.qoff = row.key, 0 W:Refresh() end
		end)
		self.drows[i] = row
	end

	-- Right: what the chosen one takes.
	local right = CreateFrame("Frame", nil, f)
	right:SetPoint("TOPLEFT", LEFT_W + 26, -66)
	right:SetSize(RIGHT_W, DROWS * DROW_H + 6)
	right:EnableMouseWheel(true)
	right:SetScript("OnMouseWheel", function(_, delta) W.qoff = W.qoff - delta W:Refresh() end)
	f.right = right
	right.name = Text(right, "GameFontNormalLarge", RIGHT_W - 100)
	right.name:SetPoint("TOPLEFT", 0, -2)
	right.note = Text(right, "GameFontHighlightSmall", RIGHT_W, true)
	right.note:SetPoint("TOPLEFT", right.name, "BOTTOMLEFT", 0, -4)
	right.note:SetHeight(40)
	right.note:SetJustifyV("TOP")
	right.goNpc = U.Button(right, TR["Point the arrow"], 100, function()
		if W.sel then DM:GoTo(W.sel) end
	end)
	right.goNpc:SetPoint("TOPRIGHT", 0, 0)
	self.qrows = {}
	for i = 1, QROWS do
		local row = CreateFrame("Button", nil, right)
		row:SetSize(RIGHT_W, QROW_H - 2)
		row:SetPoint("TOPLEFT", 0, -70 - (i - 1) * QROW_H)
		row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(30, 30)
		row.icon:SetPoint("LEFT", 2, 0)
		row.title = Text(row, "GameFontNormal", RIGHT_W - 130)
		row.title:SetPoint("TOPLEFT", 38, -3)
		row.right = Text(row, "GameFontHighlightSmall", 86)
		row.right:SetJustifyH("RIGHT")
		row.right:SetPoint("TOPRIGHT", -2, -4)
		row.sub = Text(row, "GameFontHighlightSmall", RIGHT_W - 42)
		row.sub:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -3)
		row:SetScript("OnClick", function()
			local l = row.line
			if not l then return end
			local r = l.r
			local inLog = ns.Quests and ns.Quests.byID and ns.Quests.byID[r.q] and r.q or nil
			if r.kind == "fortune" and ns.Library then
				-- the lockbox the fortune leads to, out in the world
				local p = ns.Library:Finish(r.q)
				if p and p.m then
					ns.Guide:Pin({ key = "dmf:" .. r.q, m = p.m, x = p.x, y = p.y, navTitle = p.name or DM.QuestName(r), questID = inLog })
					return
				end
			end
			DM:GoTo(r.npc, inLog)
		end)
		row:SetScript("OnEnter", function(self)
			local l = self.line
			if not l then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			local item = (l.r.kind == "prize") and nil or l.r.item
			if item and GameTooltip.SetItemByID then
				GameTooltip:SetItemByID(item)
			else
				GameTooltip:AddLine(DM.QuestName(l.r))
			end
			local lines = DM:SourceLines(l.r)
			if #lines > 0 then GameTooltip:AddLine(" ") end
			for _, s in ipairs(lines) do GameTooltip:AddLine(s, 1, 1, 1, true) end
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(l.r.kind == "fortune" and TR["Click: point the arrow at its lockbox"] or TR["Click: point the arrow at them"], 0.6, 0.6, 0.6)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", GameTooltip_Hide)
		self.qrows[i] = row
	end
	right.empty = Text(right, "GameFontDisable", RIGHT_W, true)
	right.empty:SetPoint("TOPLEFT", 0, -76)

	-- Bottom.
	f.remind = U.Check(f, 14, -(HEIGHT - 40), TR["Tell me when I log in while the Faire is open and I have things to hand in"],
		function() return DM:RemindOn() end,
		function(v) DM:SetRemind(v) end)
	f.done = U.Button(f, TR["Done"], 90, function() f:Hide() end)
	f.done:SetPoint("BOTTOMRIGHT", -14, 12)
	f:SetScript("OnShow", function() W:Refresh() end)
	self.frame = f
	return f
end

local function Icon(item)
	if not item then return "Interface\\Icons\\INV_Misc_Ticket_Darkmoon_01" end
	local f = C_Item and C_Item.GetItemIconByID
	local icon = f and ns.SafeCall(f, item) or (GetItemIcon and ns.SafeCall(GetItemIcon, item))
	return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function W:Refresh()
	local f = self.frame
	if not (f and f:IsShown()) then return end
	local DM = ns.Darkmoon
	f.when:SetText(DM:WhenText())
	local tickets, bankTickets = DM.Count(DM.TICKET)
	local list, worth = DM:Ready()
	local you = ns.Lf("Tickets: %d", tickets) .. (bankTickets > 0 and (" " .. ns.Lf("(+%d in the bank)", bankTickets)) or "")
		.. "  ·  " .. ns.Lf("Darkmoon Faire reputation: %s", DM.StandingText(DM.Standing()))
	if #list > 0 then you = you .. "  ·  " .. GREEN .. ns.Lf("%d ready to hand in, for %d tickets", #list, worth) .. "|r" end
	f.you:SetText(you)
	f.remind:SetChecked(DM:RemindOn())

	-- The people.
	for i, row in ipairs(self.drows) do
		local npc = DM.NPCS[i]
		row.key = npc and npc.key or nil
		if npc then
			local lines, ready = DM:Lines(npc.key), 0
			for _, l in ipairs(lines) do if l.state == "ready" then ready = ready + 1 end end
			row.label:SetText(DM.NpcName(npc))
			local bits = { TR[npc.role] }
			if ready > 0 then bits[#bits + 1] = GREEN .. ns.Lf("%d ready", ready) .. "|r" end
			row.sub:SetText(table.concat(bits, "  ·  "))
			row.bg:SetShown(npc.key == self.sel)
			row:Show()
		else
			row:Hide()
		end
	end

	-- The chosen one.
	local npc = DM.npcByKey[self.sel] or DM.NPCS[1]
	self.sel = npc.key
	local right = f.right
	right.name:SetText(DM.NpcName(npc) .. "  " .. GRAY .. TR[npc.role] .. "|r")
	right.note:SetText(TR[npc.note])
	local lines = DM:Lines(npc.key)
	self.qoff = Clamp(self.qoff, 0, math.max(0, #lines - QROWS))
	right.empty:SetText(#lines == 0 and TR["Nothing to hand in here."] or "")
	for i, row in ipairs(self.qrows) do
		local l = lines[i + self.qoff]
		row.line = l
		if l then
			local sub, rt = W.RowText(l)
			local title = DM.QuestName(l.r)
			if l.state == "level" or l.state == "repLow" or l.state == "repHigh" or l.state == "na" then title = GRAY .. title .. "|r" end
			row.title:SetText(title)
			row.sub:SetText(sub or "")
			row.right:SetText(rt and (GOLD .. rt .. "|r") or "")
			row.icon:SetTexture(Icon(l.r.kind ~= "prize" and l.r.item or nil))
			row.icon:SetDesaturated((l.state == "level" or l.state == "repHigh" or l.state == "na") and true or false)
			row:Show()
		else
			row:Hide()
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

local function Later() ns.Debounce("darkmoonui", 0.3, function() W:Refresh() end) end
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "UPDATE_FACTION", "PLAYER_LEVEL_UP", "QUEST_TURNED_IN", "QUEST_ACCEPTED" }) do
	ns:RegisterEvent(event, Later)
end
