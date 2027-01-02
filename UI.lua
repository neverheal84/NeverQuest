-- NeverQuest UI: main window (Guide / Quests / Nearby / Guides tabs), import-export box and options panel.

local ADDON, ns = ...
local TR = ns.L
local UI = {}
ns.UI = UI

local WIDTH, ROWS, ROW_H = 430, 11, 34

---------------------------------------------------------------------------
-- Scrolling list widget
---------------------------------------------------------------------------
local function SetIcon(tex, atlas)
	if ns.SetIcon(tex, atlas) then
		tex:Show()
	else
		tex:Hide()
	end
end

function UI.CreateList(parent, numRows, rowHeight, width)
	local list = CreateFrame("Frame", nil, parent)
	list:SetSize(width, numRows * rowHeight)
	list.rows, list.items, list.offset, list.numRows = {}, {}, 0, numRows
	list.baseHeight, list.visibleRows, list.rowH, list.width = numRows * rowHeight, numRows, rowHeight, width

	-- Rows are made as they're needed, so the list can grow with its window.
	local function MakeRow(i)
		local row = CreateFrame("Button", nil, list)
		row:SetSize(list.width, list.rowH)
		row:SetPoint("TOPLEFT", 0, -(i - 1) * list.rowH)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

		-- (1.31) the theme's rows: gold bar and wash when chosen, teal on hover, a hairline between
		row.sel = row:CreateTexture(nil, "BACKGROUND")
		row.sel:SetAllPoints()
		row.sel:Hide()
		ns.Theme:Row(row, row.sel)
		row.sep = row:CreateTexture(nil, "BACKGROUND", nil, -1)
		row.sep:SetColorTexture(1, 1, 1, 0.045)
		row.sep:SetHeight(1)
		row.sep:SetPoint("BOTTOMLEFT", 6, 0)
		row.sep:SetPoint("BOTTOMRIGHT", -6, 0)

		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(20, 20)
		row.icon:SetPoint("LEFT", 4, 0)

		row.right = row:CreateFontString(nil, "ARTWORK", "NeverQuestFontSmall")
		row.right:SetPoint("TOPRIGHT", -6, -4)
		row.right:SetJustifyH("RIGHT")

		row.title = row:CreateFontString(nil, "ARTWORK", "NeverQuestFontNormal")
		row.title:SetPoint("TOPLEFT", 30, -3)
		row.title:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
		row.title:SetJustifyH("LEFT")
		row.title:SetWordWrap(false)

		row.sub = row:CreateFontString(nil, "ARTWORK", "NeverQuestFontSmall")
		row.sub:SetPoint("BOTTOMLEFT", 30, 4)
		row.sub:SetPoint("RIGHT", -6, 0)
		row.sub:SetJustifyH("LEFT")
		row.sub:SetWordWrap(false)
		row.sub:SetTextColor(0.66, 0.71, 0.80)

		row:SetScript("OnClick", function(self, button)
			if self.item and list.onClick then list.onClick(self.item, button) end
		end)
		row:SetScript("OnEnter", function(self)
			if not self.item then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(self.item.title or "", 1, 0.82, 0, true)
			if self.item.sub and self.item.sub ~= "" then GameTooltip:AddLine(self.item.sub, 1, 1, 1, true) end
			if self.item.right and self.item.right ~= "" then GameTooltip:AddLine(self.item.right, 0.8, 0.8, 0.8) end
			-- (1.36.0) a step of the route: why it's there. In one-line mode that is the line shown,
			-- since the row itself already has the title.
			local why = ns.Why and self.item.plan and ns.Why:LineFor(self.item.key, self.item.questID) or nil
			if why then GameTooltip:AddLine(why, 0.6, 0.85, 1, true) end
			if list.hint then GameTooltip:AddLine(list.hint, 0.5, 0.8, 1, true) end
			ns.TipShow(why)
		end)
		row:SetScript("OnLeave", GameTooltip_Hide)
		list.rows[i] = row
		return row
	end
	for i = 1, numRows do MakeRow(i) end

	list.more = list:CreateFontString(nil, "OVERLAY", "NeverQuestFontSmallGray")
	list.more:SetPoint("TOPRIGHT", list, "BOTTOMRIGHT", -4, -2)

	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(self, delta)
		local maxOffset = math.max(0, #self.items - self.visibleRows)
		self.offset = math.min(maxOffset, math.max(0, self.offset - delta * 2))
		self:Render()
	end)

	function list:SetItems(items)
		self.items = items or {}
		local maxOffset = math.max(0, #self.items - self.visibleRows)
		if self.offset > maxOffset then self.offset = maxOffset end
		self:Render()
	end

	function list:Render()
		for i, row in ipairs(self.rows) do
			local item = (i <= self.visibleRows) and self.items[i + self.offset] or nil
			row.item = item
			if item then
				SetIcon(row.icon, item.icon or ns.Guide.ICONS[item.kind])
				row.title:SetText(item.title or "")
				local c = item.color
				if c then row.title:SetTextColor(c[1], c[2], c[3]) else row.title:SetTextColor(1, 0.85, 0.5) end
				row.sub:SetText(item.sub or "")
				row.right:SetText(item.right or "")
				row.sel:SetShown(item.current or (self.selectedKey and item.key == self.selectedKey) or false)
				row:Show()
			else
				row:Hide()
			end
		end
		if #self.items > self.visibleRows then
			self.more:SetText(ns.Lf("%d-%d of %d  (scroll)", self.offset + 1, math.min(#self.items, self.offset + self.visibleRows), #self.items))
		else
			self.more:SetText("")
		end
	end

	-- Taller rows for bigger text; fewer of them fit in the same space.
	function list:Relayout(h)
		h = math.max(rowHeight, math.floor((h or self.rowH) + 0.5))
		self.rowH = h
		self.visibleRows = math.max(1, math.floor(self.baseHeight / h))
		for i = #self.rows + 1, self.visibleRows do MakeRow(i) end
		for i, row in ipairs(self.rows) do
			row:SetSize(self.width, h)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, -(i - 1) * h)
		end
		self:SetItems(self.items)
	end

	-- A new size from its window: as many rows as fit.
	function list:Resize(w, h)
		self.width, self.baseHeight = math.floor(w), math.max(rowHeight, math.floor(h))
		self:SetSize(self.width, self.baseHeight)
		self:Relayout(self.rowH)
	end

	return list
end

-- (1.31) NeverQuest's own buttons (Theme.lua): navy with a gold edge; kind "primary" is gold.
local function Button(parent, text, width, onClick, kind)
	return ns.Theme:Button(parent, text, width, onClick, kind)
end

-- Dropdowns. A button with choices opens a menu of them; it never steps through them on click.
local function AddArrow(b)
	if b.nqArrow then return end
	b.nqArrow = ns.Theme:Chevron(b)
end
UI.AddArrow = AddArrow

-- A menu of { value, label } choices under the button; picking one calls set(value). (1.31) The
-- theme's own menu; the game's, or stepping to the next choice, only without it.
function UI.Choose(owner, title, values, get, set)
	if ns.Theme and ns.Theme.Menu then return ns.Theme:Menu(owner, title, values, get, set) end
	if MenuUtil and MenuUtil.CreateContextMenu then
		MenuUtil.CreateContextMenu(owner, function(_, root)
			if title and title ~= "" then root:CreateTitle(title) end
			for _, v in ipairs(values) do
				root:CreateRadio(TR[v[2]], function() return get() == v[1] end, function() set(v[1]) end)
			end
		end)
		return true
	end
	local cur, nextIndex = get(), 1
	for i, v in ipairs(values) do
		if v[1] == cur then nextIndex = (i % #values) + 1 end
	end
	set(values[nextIndex][1])
	return false
end

-- A dropdown button. values: a list, or a function returning one (choices that change).
-- text(value) gives the button's label; by default the chosen value's label.
local function Dropdown(parent, width, title, values, get, set, text)
	local b = Button(parent, "", width, nil)
	AddArrow(b)
	local function Values() return type(values) == "function" and values() or values end
	function b:Update()
		local cur = get()
		if text then self:SetText(text(cur)) return end
		for _, v in ipairs(Values()) do
			if v[1] == cur then self:SetText(TR[v[2]]) return end
		end
		self:SetText("")
	end
	b:SetScript("OnClick", function(self)
		UI.Choose(self, title, Values(), get, function(v) set(v) self:Update() end)
	end)
	b:Update()
	return b
end
UI.Dropdown = Dropdown

local function EditBox(parent, width)
	return ns.Theme:EditBox(parent, width, 22)
end
UI.EditBox = EditBox

---------------------------------------------------------------------------
-- Item builders for each tab
---------------------------------------------------------------------------
local function QuestItems()
	local log = {}
	for _, e in ipairs(ns.Quests.log) do table.insert(log, e) end
	local function Score(e)
		return ((e.xp and e.xp > 0) and e.xp or 150) / ((e.dist or 2500) + 250) * (e.trivial and 0.15 or 1)
	end
	table.sort(log, function(a, b)
		if a.complete ~= b.complete then return a.complete end
		if a.complete then return (a.dist or 1e9) < (b.dist or 1e9) end
		return Score(a) > Score(b)
	end)
	local items = {}
	for _, e in ipairs(log) do
		local parts = {}
		if e.complete then
			table.insert(parts, "|cff66ff66Ready to turn in|r")
		elseif e.failed then
			table.insert(parts, "|cffff4444Failed|r")
		else
			table.insert(parts, string.format("%d%%", math.floor((e.progress or 0) * 100 + 0.5)))
			if e.objective then table.insert(parts, e.objective) end
		end
		if e.xp and e.xp > 0 then table.insert(parts, "+" .. ns.Comma(e.xp) .. " XP") end
		if e.trivial then table.insert(parts, "|cff999999gray|r") end
		if e.elite then table.insert(parts, "|cffff8040elite|r") end
		if e.leg and e.leg.text then table.insert(parts, "|cff99ccff" .. ns.Lf("via: %s", e.leg.text) .. "|r") end
		local party = ns.Party and ns.Party:Summary(e.questID)
		if party then table.insert(parts, "|cff66ccff" .. ns.Lf("party: %s", party) .. "|r") end
		local item = {
			key = "quest:" .. e.questID, questID = e.questID,
			icon = e.complete and "QuestTurnin" or ns.ObjectiveIcon(e),
			title = (e.level and ("[" .. e.level .. (e.elite and "+" or "") .. "] ") or "") .. e.title,
			color = { ns.QuestColor(e.questID) },
			sub = table.concat(parts, "  ·  "),
			right = e.dist and ns.Yards(e.dist) or (e.zone or ""),
		}
		if e.pos then
			item.m, item.x, item.y = e.pos.m, e.pos.x, e.pos.y
			item.navTitle = e.complete and ns.Lf("Turn in: %s", e.title) or e.title
		end
		table.insert(items, item)
	end
	return items
end

local function OfferItems()
	local offers = {}
	for _, o in ipairs(ns.Quests.offers) do
		if ns.Quests:OfferShown(o, true) then table.insert(offers, o) end
	end
	table.sort(offers, function(a, b) return (a.dist or 1e9) < (b.dist or 1e9) end)
	local items = {}
	for _, o in ipairs(offers) do
		local parts = {}
		if o.xp then table.insert(parts, "+" .. ns.Comma(o.xp) .. " XP") end
		if o.trivial then table.insert(parts, "|cff999999gray: low XP|r") end
		if o.difficulty == 4 then table.insert(parts, "|cffff4040too high for now|r") end
		local chain = ns.Chains and ns.db.guide.chains and ns.Chains:Label(o.questID)
		if chain then table.insert(parts, "|cffc8a2ff" .. chain .. "|r") end
		if o.daily then table.insert(parts, "daily") end
		if o.important then table.insert(parts, "story") end
		table.insert(parts, string.format("%.1f, %.1f", o.x * 100, o.y * 100))
		table.insert(items, {
			key = "pickup:" .. o.questID, questID = o.questID, icon = "QuestNormal",
			title = (o.level and ("[" .. o.level .. "] ") or "") .. o.title,
			color = { ns.QuestColor(o.questID) },
			sub = table.concat(parts, "  ·  "),
			right = ns.Yards(o.dist),
			m = o.m, x = o.x, y = o.y, navTitle = ns.Lf("Pick up: %s", o.title),
		})
	end
	return items
end

local function GuideItems()
	local items = {}
	for _, s in ipairs(ns.Guide.steps) do table.insert(items, s) end
	return items
end

---------------------------------------------------------------------------
-- Main window
---------------------------------------------------------------------------
local TABS = { { "guide", ns.Mark("Guide") }, { "quests", ns.Mark("Quests") }, { "nearby", ns.Mark("Nearby") }, { "raids", ns.Mark("Raids") }, { "class", ns.Mark("Class") }, { "journal", ns.Mark("Journal") }, { "guides", ns.Mark("Guides") } }

function UI:Create()
	local f = CreateFrame("Frame", "NeverQuestFrame", UIParent, "BackdropTemplate")
	local win = ns.db.window
	f:SetSize(win.w or WIDTH, win.h or (92 + ROWS * ROW_H + 46))
	f:SetFrameStrata("MEDIUM")
	f:SetToplevel(true)
	-- (1.31) the theme: navy glass, a title band over the title and tabs, gold trim
	ns.Theme:Window(f, { alpha = 0.97, header = 62 })
	ns.MakeMovable(f, "window", nil, { "CENTER", UIParent, "CENTER", 320, 40 })
	f:Hide()
	table.insert(UISpecialFrames, "NeverQuestFrame")
	self.frame = f

	local logo = f:CreateTexture(nil, "ARTWORK")
	logo:SetTexture(ns.LOGO)
	logo:SetSize(26, 26)
	logo:SetPoint("TOPLEFT", 10, -6)
	self.logo = logo
	local title = f:CreateFontString(nil, "OVERLAY", "NeverQuestFontTitle")
	title:SetPoint("LEFT", logo, "RIGHT", 7, 0)
	title:SetText("NeverQuest")
	title:SetTextColor(1, 0.87, 0.55)
	local ver = f:CreateFontString(nil, "OVERLAY", "NeverQuestFontSmallGray")
	ver:SetPoint("LEFT", title, "RIGHT", 6, -1)
	ver:SetText("v" .. ns.version)   -- (1.31) the author is on the settings window and in Help; here it ran under the Discord button

	ns.Theme:CloseButton(f, -6, -7)
	local opts = Button(f, TR["Options"], 70, function() UI:OpenOptions() end)
	opts:SetPoint("TOPRIGHT", -36, -8)
	local help = Button(f, TR["Help"], 50, function() if ns.Help then ns.Help:Open() end end)
	help:SetPoint("RIGHT", opts, "LEFT", -4, 0)
	self.btnHelp = help
	local disc = Button(f, TR["Discord"], 62, function() UI:ShowDiscord() end)
	disc:SetPoint("RIGHT", help, "LEFT", -4, 0)
	self.btnDiscord = disc

	self.tabs = {}
	for i, t in ipairs(TABS) do
		local b = ns.Theme:Tab(f, TR[t[2]], 57, function() UI:SetTab(t[1]) end)
		b:SetPoint("TOPLEFT", 10 + (i - 1) * 59, -36)
		self.tabs[t[1]] = b
	end
	self:LayoutTabs()

	self.header = f:CreateFontString(nil, "OVERLAY", "NeverQuestFontSmall")
	self.header:SetPoint("TOPLEFT", 14, -66)
	self.header:SetPoint("RIGHT", -14, 0)
	self.header:SetJustifyH("LEFT")
	self.header:SetWordWrap(false)

	self.list = UI.CreateList(f, ROWS, ROW_H, WIDTH - 20)
	self.list:SetPoint("TOPLEFT", 10, -84)
	self.list.onClick = function(item, button) UI:OnItemClick(item, button) end

	self.footer = f:CreateFontString(nil, "OVERLAY", "NeverQuestFontSmall")
	self.footer:SetPoint("BOTTOMLEFT", 14, 16)
	self.footer:SetJustifyH("LEFT")
	-- a faint gold rule over the footer
	local rule = f:CreateTexture(nil, "BORDER", nil, 1)
	rule:SetTexture(ns.Theme.MEDIA .. "Line")
	rule:SetHeight(2)
	rule:SetPoint("BOTTOMLEFT", 10, 37)
	rule:SetPoint("BOTTOMRIGHT", -10, 37)
	ns.Theme.Tint(rule, ns.Theme.C.gold, 0.3)

	-- Footer buttons (shown per tab).
	self.btnBack = Button(f, TR["< Back"], 70, function() ns.Guide:StepBack() end)
	self.btnSkip = Button(f, TR["Skip >"], 70, function() ns.Guide:StepSkip() end)
	self.btnLive = Button(f, TR["Live guide"], 90, function() ns.Guide:UseLive() end)
	-- (1.36.0) the live guide's own: set the step aside for now, copy a report about it, and the
	-- way back from the list of quests the route left out
	self.btnLater = Button(f, TR["Not now"], 90, function() ns.Guide:StepLater() end)
	self.btnWrong = Button(f, TR["Wrong step?"], 90, function() ns.Why:Flag() end)
	self.btnNext = Button(f, TR["Next steps"], 90, function() UI.leftView = false UI.list.offset = 0 UI:Refresh() end)
	self.btnFaction = Dropdown(f, 130, TR["Attunement chain for"], { { "Alliance", "Alliance" }, { "Horde", "Horde" } },
		function() return UI.attuneFaction or UnitFactionGroup("player") end,
		function(v) UI.attuneFaction = v UI.list.offset = 0 UI:Refresh() end,
		function(v) return ns.Lf("Faction: %s", v == "Alliance" and FACTION_ALLIANCE or v == "Horde" and FACTION_HORDE or v or "?") end)
	self.btnFaction:SetPoint("BOTTOMRIGHT", -10, 10)
	self.btnFaction:Hide()

	local GRAY = { { false, TR["Hide gray quests"] }, { true, TR["Show gray quests"] } }
	local function GrayText(v) return v and TR["Gray: shown"] or TR["Gray: hidden"] end
	self.btnGray = Dropdown(f, 110, TR["Gray (low level) quests"], GRAY, function() return ns.db.guide.showGray and true or false end,
		function(v) ns.db.guide.showGray = v ns.Guide:Refresh() UI:Refresh() end, GrayText)
	self.btnSplits = Button(f, TR["Splits"], 70, function() ns.db.window.journalView = "splits" UI:Refresh() end)
	self.btnHistory = Button(f, TR["History"], 70, function() ns.db.window.journalView = "history" UI:Refresh() end)
	self.btnSplits:SetPoint("BOTTOMRIGHT", -10, 10)
	self.btnHistory:SetPoint("RIGHT", self.btnSplits, "LEFT", -4, 0)
	self.btnProfs = Button(f, TR["Professions"], 90, function() ns.db.window.classView = "professions" UI.list.offset = 0 UI:Refresh() end)
	self.btnClassQ = Button(f, TR["Class quests"], 90, function() ns.db.window.classView = "class" UI.list.offset = 0 UI:Refresh() end)
	self.btnProfs:SetPoint("BOTTOMRIGHT", -10, 10)
	self.btnClassQ:SetPoint("RIGHT", self.btnProfs, "LEFT", -4, 0)
	self.btnProfs:Hide()
	self.btnClassQ:Hide()
	-- Quests tab: your log, or the quests you skipped, dropped or left behind (Advisor.lua).
	local function MissedN() return ns.Advisor and ns.Advisor:MissedCount() or 0 end
	self.btnMissed = Dropdown(f, 130, TR["Show"],
		function()
			local n = MissedN()
			return { { "log", TR["Your quest log"] }, { "missed", n > 0 and ns.Lf("Missed list (%d)", n) or TR["Missed list"] },
				{ "dungeons", TR["Dungeon quests..."] }, { "darkmoon", TR["Darkmoon Faire..."] }, { "explore", TR["Exploring the world..."] } }
		end,
		function() return ns.db.window.questsView == "missed" and "missed" or "log" end,
		function(v)
			if v == "dungeons" then UI:ShowDungeons() return end   -- its own window
			if v == "darkmoon" then UI:ShowDarkmoon() return end   -- (1.29.2) its own window too
			if v == "explore" then if ns.ExploreUI then ns.ExploreUI:Open() end return end   -- (1.32) and this
			ns.db.window.questsView = v UI.list.offset = 0 UI:Refresh()
		end,
		function(v)
			if v == "missed" then return TR["Missed list"] end
			local n = MissedN()
			return n > 0 and ns.Lf("Quest log (%d missed)", n) or TR["Quest log"]
		end)
	self.btnMissed:SetPoint("BOTTOMRIGHT", -10, 10)
	self.btnMissed:Hide()
	self.btnMissedGray = Dropdown(f, 110, TR["Gray (low level) quests"], GRAY, function() return UI.missedGray and true or false end,
		function(v) UI.missedGray = v UI:Refresh() end, GrayText)
	self.btnMissedGray:SetPoint("RIGHT", self.btnMissed, "LEFT", -4, 0)
	self.btnMissedGray:Hide()
	self.btnLive:SetPoint("BOTTOMRIGHT", -10, 10)
	self.btnSkip:SetPoint("RIGHT", self.btnLive, "LEFT", -4, 0)
	self.btnBack:SetPoint("RIGHT", self.btnSkip, "LEFT", -4, 0)
	self.btnWrong:SetPoint("BOTTOMRIGHT", -10, 10)
	self.btnLater:SetPoint("RIGHT", self.btnSkip, "LEFT", -4, 0)
	self.btnNext:SetPoint("BOTTOMRIGHT", -10, 10)
	self.btnGray:SetPoint("BOTTOMRIGHT", -10, 10)

	-- 1-60 plan view (Guide tab) and its race/class browser.
	self.btnPlan = Button(f, TR["1-60 plan"], 90, function() UI:TogglePlan() end)
	self.btnPlan:SetPoint("BOTTOMLEFT", 10, 10)
	local P = ns.Profiles
	self.btnRace = Dropdown(f, 140, TR["Race"],
		function()
			local out = {}
			for i, r in ipairs(P.RACE_LIST) do out[#out + 1] = { i, P.RaceName(r.token, r.faction) .. "  |cff999999" .. r.faction .. "|r" } end
			return out
		end,
		function() return (UI:PlanSelection()) end,
		function(i) UI:SelectPlanRace(i) end,
		function(i) local r = P.RACE_LIST[i] return r and P.RaceName(r.token, r.faction) or "?" end)
	self.btnClass = Dropdown(f, 100, TR["Class"],
		function()
			local idx = UI:PlanSelection()
			local r, out = P.RACE_LIST[idx], {}
			for _, c in ipairs(P.CLASS_ORDER) do
				if r and P.IsPlayable(r.token, r.faction, c) then out[#out + 1] = { c, P.CLASS_NAMES[c] or c } end
			end
			return out
		end,
		function() return select(2, UI:PlanSelection()) end,
		function(c) UI:SelectPlanClass(c) end,
		function(c) return P.CLASS_NAMES[c] or "?" end)
	self.btnMine = Button(f, TR["Mine"], 52, function() UI.planSel = nil UI.planScrollPending = true UI:Refresh() end)
	-- Leveling style switch, top right of the plan view.
	self.btnStyle = Dropdown(f, 150, TR["Leveling style"], P.STYLES, function() return P:Style() end, function(v) UI:SetStyle(v) end)
	self.btnStyle:SetPoint("TOPRIGHT", -10, -58)
	self.btnStyle:SetScript("OnEnter", function(btn)
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:AddLine(TR["Leveling style"])
		GameTooltip:AddLine(TR["Optimized 1-60: the zone with the most XP per hour, with your plan as the fallback."], 1, 1, 1, true)
		GameTooltip:AddLine(TR["Zone by zone: every quest in a zone, then the next one in your plan."], 1, 1, 1, true)
		ns.TipShow(false)
	end)
	self.btnStyle:SetScript("OnLeave", GameTooltip_Hide)
	self.btnRace:SetPoint("LEFT", self.btnPlan, "RIGHT", 4, 0)
	self.btnClass:SetPoint("LEFT", self.btnRace, "RIGHT", 4, 0)
	self.btnMine:SetPoint("LEFT", self.btnClass, "RIGHT", 4, 0)

	self:CreateGuidesPanel()
	-- Drag the bottom right corner to resize; the list shows as many rows as fit.
	ns.MakeResizable(f, { minW = WIDTH, minH = 92 + 6 * ROW_H + 46, maxW = 900, maxH = 1200,
		corner = function() return "BOTTOMRIGHT" end,
		onSize = function(w, h) UI:Layout(w, h) end,
		onDone = function(w, h) ns.db.window.w, ns.db.window.h = w, h UI:Refresh() end })
	self:Layout()
	f:SetScript("OnShow", function() UI:Refresh() end)
	self:SetTab(ns.db.window.tab or "guide")
end

-- The Class tab holds class quests and profession quests, each of which can be switched off.
-- With both off the tab goes, and the ones after it close the gap.
function UI:ClassTabShown()
	return ns.db.guide.classTab or ns.db.guide.profQuests
end

function UI:LayoutTabs()
	if not self.tabs then return end
	local n = 0
	for _, t in ipairs(TABS) do
		local b = self.tabs[t[1]]
		if b then
			if t[1] == "class" and not self:ClassTabShown() then
				b:Hide()
			else
				if t[1] == "class" then b:SetText(ns.db.guide.classTab and TR["Class"] or TR["Trades"]) end
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", 10 + n * 59, -36)
				b:Show()
				n = n + 1
			end
		end
	end
	if self.tab == "class" and not self:ClassTabShown() then self:SetTab("guide") end
end

function UI:SetTab(tab)
	if tab == "class" and not self:ClassTabShown() then tab = "guide" end
	self.tab = tab
	ns.db.window.tab = tab
	for key, b in pairs(self.tabs) do
		if key == tab then b:LockHighlight() else b:UnlockHighlight() end
	end
	self.list.offset = 0
	self:Refresh()
end

function UI:TogglePlan(on)
	if on == nil then on = not self.planView end
	self.planView = on
	self.planScrollPending = on
	self.list.offset = 0
	self:Refresh()
end

-- Which race entry and class the plan view is showing (nil = your own character).
function UI:PlanSelection()
	local P = ns.Profiles
	if self.planSel then return self.planSel.race, self.planSel.class end
	local _, token = UnitRace("player")
	local _, class = UnitClass("player")
	local faction = UnitFactionGroup("player")
	for i, r in ipairs(P.RACE_LIST) do
		if r.token == token and r.faction == faction then return i, class end
	end
	return 1, class
end

function UI:CyclePlanRace(dir)
	local P = ns.Profiles
	local idx, class = self:PlanSelection()
	idx = (idx - 1 + dir) % #P.RACE_LIST + 1
	local r = P.RACE_LIST[idx]
	if not P.IsPlayable(r.token, r.faction, class) then
		for _, c in ipairs(P.CLASS_ORDER) do
			if P.IsPlayable(r.token, r.faction, c) then class = c break end
		end
	end
	self.planSel = { race = idx, class = class }
	self.planScrollPending = true
	self:Refresh()
end

-- The plan view's Race and Class dropdowns.
function UI:SelectPlanRace(idx)
	local P = ns.Profiles
	local r = P.RACE_LIST[idx]
	if not r then return end
	local _, class = self:PlanSelection()
	if not P.IsPlayable(r.token, r.faction, class) then
		for _, c in ipairs(P.CLASS_ORDER) do
			if P.IsPlayable(r.token, r.faction, c) then class = c break end
		end
	end
	self.planSel = { race = idx, class = class }
	self.planScrollPending = true
	self:Refresh()
end

function UI:SelectPlanClass(class)
	local idx = self:PlanSelection()
	self.planSel = { race = idx, class = class }
	self.planScrollPending = true
	self:Refresh()
end

function UI:CyclePlanClass(dir)
	local P = ns.Profiles
	local idx, class = self:PlanSelection()
	local r = P.RACE_LIST[idx]
	local options = {}
	for _, c in ipairs(P.CLASS_ORDER) do
		if P.IsPlayable(r.token, r.faction, c) then table.insert(options, c) end
	end
	if #options == 0 then return end
	local pos = 1
	for i, c in ipairs(options) do if c == class then pos = i end end
	pos = (pos - 1 + dir) % #options + 1
	self.planSel = { race = idx, class = options[pos] }
	self.planScrollPending = true
	self:Refresh()
end

-- Right-click on a quest anywhere in the window: open it, skip it, drop it, go back for it.
function UI:QuestMenu(item)
	local qid = item.questID or item.missedQuest
	if not (qid and MenuUtil and MenuUtil.CreateContextMenu) then return false end
	MenuUtil.CreateContextMenu(self.frame, function(_, root)
		root:CreateTitle(ns.Advisor and ns.Advisor.Title(qid) or (item.title or "Quest"))
		local inLog = ns.SafeCall(C_QuestLog.IsOnQuest, qid) == true
		if inLog and QuestMapFrame_OpenToQuestDetails then
			root:CreateButton(TR["Open in quest log"], function() QuestMapFrame_OpenToQuestDetails(qid) end)
		end
		if inLog then
			local share = root:CreateButton(TR["Share with party"], function() if ns.Catchup then ns.Catchup:Share(qid) end end)
			if not (IsInGroup() and ns.SafeCall(C_QuestLog.IsPushableQuest, qid) == true) and share and share.SetEnabled then
				share:SetEnabled(false)
			end
		end
		if item.m and item.x then
			root:CreateButton(TR["Point the arrow here"], function() ns.Guide:Pin(item) end)
		end
		if item.missedQuest and ns.Advisor then
			root:CreateButton(TR["Take it off the missed list"], function() ns.Advisor:Hide(qid) end)
		end
		if ns.Advisor then ns.Advisor:MenuItems(root, qid) end
	end)
	return true
end

-- The Dungeons window (DungeonsUI.lua).
function UI:ShowDungeons()
	if ns.DungeonsUI then ns.DungeonsUI:Open() end
end

-- (1.29.2) The Darkmoon Faire window (DarkmoonUI.lua).
function UI:ShowDarkmoon()
	if ns.DarkmoonUI then ns.DarkmoonUI:Open() end
end

function UI:DungeonMenu(item)
	local DQ, name = ns.Dungeons, item.dungeonRow
	if not (DQ and name and MenuUtil and MenuUtil.CreateContextMenu) then return false end
	MenuUtil.CreateContextMenu(self.frame, function(_, root)
		root:CreateTitle(name)
		root:CreateCheckbox(TR["Gather its quests on the route"], function() return DQ:Wanted(name) end, function()
			DQ:SetWanted(name, not DQ:Wanted(name))
			UI:Refresh()
			if ns.DungeonsUI then ns.DungeonsUI:Refresh() end
		end)
		root:CreateButton(TR["Go get all its quests now"], function()
			DQ:GetAll(name)
			UI:Refresh()
			if ns.DungeonsUI then ns.DungeonsUI:Refresh() end
		end)
		if item.m and item.x then
			root:CreateButton(TR["Point the arrow at the entrance"], function() ns.Guide:Pin(item) end)
		end
		root:CreateButton(TR["Choose dungeons..."], function() DQ:OpenPicker() end)
	end)
	return true
end

function UI:DungeonQuestMenu(item)
	local qid, target = item.dungeonQuest, item.dungeonTarget
	if not (qid and MenuUtil and MenuUtil.CreateContextMenu) then return false end
	local AD = ns.Advisor
	MenuUtil.CreateContextMenu(self.frame, function(_, root)
		root:CreateTitle(ns.Dungeons:Title(qid))
		if target and AD then
			local what = (target == qid) and TR["this quest"] or ns.Dungeons:Title(target)
			if AD:IsGoingBack(target) then
				root:CreateButton(TR["Stop going for it"], function() AD:GoBack(target, false) UI:Refresh() if ns.DungeonsUI then ns.DungeonsUI:Refresh() end end)
			else
				root:CreateButton(ns.Lf("Go get it now (%s)", what), function() AD:GoBack(target, true) UI:Refresh() if ns.DungeonsUI then ns.DungeonsUI:Refresh() end end)
			end
			if AD:IsSkipped(target) then
				root:CreateButton(TR["Take it back (stop skipping)"], function() AD:Unskip(target) UI:Refresh() if ns.DungeonsUI then ns.DungeonsUI:Refresh() end end)
			else
				root:CreateButton(TR["Skip it (the route leaves it out)"], function() AD:Skip(target) UI:Refresh() if ns.DungeonsUI then ns.DungeonsUI:Refresh() end end)
			end
		end
		if ns.SafeCall(C_QuestLog.IsOnQuest, qid) == true and QuestMapFrame_OpenToQuestDetails then
			root:CreateButton(TR["Open in quest log"], function() QuestMapFrame_OpenToQuestDetails(qid) end)
		end
		if item.m and item.x then
			root:CreateButton(TR["Point the arrow here"], function() ns.Guide:Pin(item) end)
		end
	end)
	return true
end

function UI:OnItemClick(item, button)
	if item.openLeft and button ~= "RightButton" then
		self.leftView = true
		self.list.offset = 0
		self:Refresh()
		return
	end
	if item.leftOut and button ~= "RightButton" then
		ns.Why:AddAnyway(item.leftOut)
		return
	end
	if item.openMissed and button ~= "RightButton" then
		ns.db.window.questsView = "missed"
		self:SetTab("quests")
		return
	end
	if item.missedQuest and button == "RightButton" then
		self:QuestMenu(item)
		return
	end
	if item.shareQuest and button ~= "RightButton" then
		ns.Catchup:Share(item.shareQuest)
		return
	end
	if item.openPlan and button ~= "RightButton" then
		self:TogglePlan(true)
		return
	end
	if item.openDungeons and button ~= "RightButton" then
		self:ShowDungeons()
		return
	end
	if item.dungeonRow and button == "RightButton" then
		self:DungeonMenu(item)
		return
	end
	if item.dungeonQuest and button == "RightButton" then
		self:DungeonQuestMenu(item)
		return
	end
	if item.followAttune and button ~= "RightButton" then
		local att = ns.Attune:ByKey(item.followAttune)
		if att then ns.Attune:Follow(att, true) end
		return
	end
	if item.attune then
		local A = ns.Attune
		if not item.attuneStep then
			if button == "RightButton" then
				MenuUtil.CreateContextMenu(self.frame, function(_, root)
					root:CreateTitle(item.attune.raid .. " (" .. item.attune.faction .. ")")
					root:CreateButton(TR["Clear my ticks and turn-ins"], function() A:Reset(item.attune) end)
				end)
			elseif item.attune.faction == UnitFactionGroup("player") then
				A:Follow(item.attune)
			end
			return
		end
		if button == "RightButton" then
			if item.attune.faction == UnitFactionGroup("player") then A:Toggle(item.attune, item.attuneStep) end
			return
		end
	end
	if item.classLog then
		if ns.Tracker then ns.Tracker:Point(item.classLog) end
		return
	end
	if item.classKey then
		ns.ClassQuests:Toggle(item.classKey)
		self:Refresh()
		return
	end
	if item.profKey then
		ns.ClassQuests:ToggleProf(item.profKey)
		self:Refresh()
		return
	end
	if item.milestoneKey and button ~= "RightButton" then
		local done = ns.char.milestones
		done[item.milestoneKey] = (not done[item.milestoneKey]) or nil
		ns.Guide:Refresh()
		self:Refresh()
		return
	end
	if item.reminder then
		if button == "RightButton" then
			ns.Upkeep:Hide(item.key)
			return
		end
		if item.openQuest and QuestMapFrame_OpenToQuestDetails then
			QuestMapFrame_OpenToQuestDetails(item.openQuest)
			return
		end
	end
	if button == "RightButton" then
		-- A quest: a menu with Skip and Drop, falling back to the quest log where menus aren't there.
		if item.questID and ns.Advisor and self:QuestMenu(item) then return end
		if item.questID and C_QuestLog.IsOnQuest(item.questID) and QuestMapFrame_OpenToQuestDetails then
			QuestMapFrame_OpenToQuestDetails(item.questID)
		end
		return
	end
	if IsControlKeyDown() and item.questID and ns.Upkeep and ns.Quests.byID[item.questID] then
		ns.Upkeep:AskForGroup(ns.Quests.byID[item.questID])
		return
	end
	if IsShiftKeyDown() and item.questID and GetQuestLink then
		local link = GetQuestLink(item.questID)
		if link then
			if ChatFrameUtil and ChatFrameUtil.InsertLink then
				ChatFrameUtil.InsertLink(link)
			elseif ChatEdit_InsertLink then
				ChatEdit_InsertLink(link)
			end
		end
		return
	end
	if item.m and item.x then
		ns.Guide:Pin(item)
		self.list.selectedKey = item.key
		self.list:Render()
	end
end

function UI:Refresh()
	local f = self.frame
	if not f or not f:IsShown() then return end
	local tab = self.tab
	local G = ns.Guide
	local guidesTab = tab == "guides"
	self.list:SetShown(not guidesTab)
	self.guidesPanel:SetShown(guidesTab)
	self.btnBack:Hide()
	self.btnSkip:Hide()
	self.btnLive:Hide()
	self.btnLater:Hide()
	self.btnWrong:Hide()
	self.btnNext:Hide()
	self.btnGray:Hide()
	self.btnFaction:Hide()
	self.btnSplits:Hide()
	self.btnHistory:Hide()
	self.btnProfs:Hide()
	self.btnClassQ:Hide()
	self.btnMissed:Hide()
	self.btnMissedGray:Hide()
	self.btnPlan:Hide()
	self.btnRace:Hide()
	self.btnClass:Hide()
	self.btnMine:Hide()
	self.btnStyle:Hide()
	self.header:SetPoint("RIGHT", -14, 0)
	self.list.hint = "Click: point the arrow here.  Right-click a quest: skip it, drop it, or open it in your quest log.  Shift-click: link in chat."

	if tab == "guide" and self.planView then
		local P = ns.Profiles
		self.btnPlan:Show()
		self.btnPlan:SetText(TR["Next steps"])
		self.btnRace:Show()
		self.btnClass:Show()
		self.btnStyle:Show()
		self.btnStyle:Update()
		self.header:SetPoint("RIGHT", -166, 0)
		local plan, mine
		if self.planSel then
			local r = P.RACE_LIST[self.planSel.race]
			plan = P:Build(r.token, self.planSel.class, r.faction)
			self.btnMine:Show()
		else
			plan, mine = P:Mine(), true
		end
		self.btnRace:SetText(P.RaceName(plan.token, plan.faction))
		self.btnClass:SetText(P.CLASS_NAMES[plan.class] or "?")
		self.header:SetText(ns.Lf("%s: |cffffffff%s|r%s", P:StyleName(), plan.title,
			"  ·  " .. (mine and ns.Lf("level %d", UnitLevel("player")) or TR["browsing"])))
		self.footer:SetText("")
		self.list.hint = "Zone rows: click to point the arrow there. Milestones: click when done."
		local items = P:PlanItems(plan, mine and UnitLevel("player") or 0)
		if self.planScrollPending then
			self.planScrollPending = false
			for i, it in ipairs(items) do
				if it.current then self.list.offset = math.max(0, i - 2) break end
			end
		end
		self.list:SetItems(items)
	elseif tab == "guide" and self.leftView and ns.Why and not G:GetScript() then
		-- (1.36.0) what the route leaves out, and why
		self.btnNext:Show()
		self.header:SetText(TR["Quests in your log the route leaves out for now, and why."])
		self.list.hint = "Click: put it on the route anyway.  Right-click: skip it, drop it, or open it in your quest log."
		self.footer:SetText("")
		self.list:SetItems(ns.Why:Items())
	elseif tab == "guide" then
		self.btnPlan:Show()
		self.btnPlan:SetText(TR["1-60 plan"])
		local guide = G:GetScript()
		if guide then
			self.header:SetText(ns.Lf("Guide: |cffffffff%s|r   step %d of %d", guide.name, math.min(ns.char.script.step, #guide.steps), #guide.steps))
			self.btnBack:Show()
			self.btnSkip:Show()
			self.btnLive:Show()
			self.footer:SetText("")
		else
			local zone = G:CurrentZoneLevels()
			-- Skip the step the arrow is on: a quest goes on the missed list.
			self.btnSkip:Show()
			self.btnLater:Show()
			self.btnWrong:Show()
			self.header:SetText((G:IsRecording() and ("|cffff5555" .. ns.Lf("Recording (%d)", #ns.char.recorder.steps) .. "|r  ") or "") ..
				TR["Live guide: best next steps"] ..
				(zone and ns.Lf("  (|cffffffff%s %d-%d|r)", ns.Profiles.Display(zone.name), zone.min, zone.max) or ""))
			self.footer:SetText("")
		end
		self.list:SetItems(GuideItems())
	elseif tab == "quests" and ns.db.window.questsView == "missed" and ns.Advisor then
		local AD = ns.Advisor
		self.btnMissed:Show()
		self.btnMissed:Update()
		self.btnMissedGray:Show()
		self.btnMissedGray:Update()
		self.header:SetText(TR["Quests you skipped, dropped or left behind in zones you've moved on from."])
		self.list.hint = "Click: point the arrow at the quest giver.  Right-click: go back for it, take it back, or take it off the list."
		local items = AD:Items(self.missedGray or AD:Completionist())
		local n = (items[1] and items[1].missedQuest) and #items or 0
		self.footer:SetText(ns.Pl(n, "%d quest  ·  /nq missed lists them in chat", "%d quests  ·  /nq missed lists them in chat", n))
		self.list:SetItems(items)
	elseif tab == "quests" then
		self.btnMissed:Show()
		self.btnMissed:Update()
		self.list.hint = "Click: point the arrow here.  Right-click: skip, drop or open in quest log.  Shift-click: link in chat."
		local n, ready, readyXP, totalXP = 0, 0, 0, 0
		for _, e in ipairs(ns.Quests.log) do
			n = n + 1
			totalXP = totalXP + (e.xp or 0)
			if e.complete then ready, readyXP = ready + 1, readyXP + (e.xp or 0) end
		end
		self.header:SetText(TR["Quest log ranked by XP per distance. Ready-to-turn-in quests first."])
		self.footer:SetText(ns.Lf("%d quests  ·  %d ready (+%s XP)  ·  %s XP in log", n, ready, ns.Comma(readyXP), ns.Comma(totalXP)))
		self.list:SetItems(QuestItems())
	elseif tab == "nearby" then
		local m = ns.Quests.offerMap
		self.header:SetText(ns.Lf("Quests you can pick up in %s, nearest first.", m and ns.Nav.MapName(m) or TR["this zone"]))
		self.btnGray:Show()
		self.btnGray:Update()
		local items = OfferItems()
		self.footer:SetText(ns.Lf("%d available", #items))
		self.list:SetItems(items)
	elseif tab == "raids" then
		local A = ns.Attune
		local mine = UnitFactionGroup("player")
		local faction = self.attuneFaction or mine
		self.btnFaction:Show()
		self.btnFaction:Update()
		local fname = faction == "Alliance" and FACTION_ALLIANCE or faction == "Horde" and FACTION_HORDE or faction
		self.header:SetText(faction ~= mine and ns.Lf("Raid attunements for %s (browsing). Steps tick off as you go.", fname)
			or ns.Lf("Raid attunements for %s. Steps tick off as you go.", fname))
		self.list.hint = "Raid row: click to follow it in the guide.  Step: click to point the arrow there; right-click to mark done or not done."
		local items = A:Items(faction)
		local following = A:Following()
		self.footer:SetText(following and ns.Lf("Following: %s", following.raid) or TR["Not following an attunement"])
		if self.attunePending ~= faction then
			self.attunePending = faction
			for i, it in ipairs(items) do
				if it.current then self.list.offset = math.max(0, i - 3) break end
			end
		end
		self.list:SetItems(items)
	elseif tab == "class" then
		local CQ = ns.ClassQuests
		local g = ns.db.guide
		local view = ns.db.window.classView
		if view == "professions" and not g.profQuests then view = "class" end
		if view ~= "professions" and not g.classTab then view = "professions" end
		if g.classTab and g.profQuests then
			self.btnProfs:Show()
			self.btnClassQ:Show()
			if view == "professions" then self.btnProfs:LockHighlight() self.btnClassQ:UnlockHighlight()
			else self.btnClassQ:LockHighlight() self.btnProfs:UnlockHighlight() end
		end
		self.list.hint = "Click a quest in your log to point the arrow at it.  Click a checklist row to tick it off or on."
		if view == "professions" then
			self.header:SetText(TR["The quests your professions wait on, and the skill each one needs."])
			self.footer:SetText("")
			self.list:SetItems(CQ:ProfItems())
		else
			local due = #CQ:Due()
			self.header:SetText(TR["The quests only your class gets: what's in your log, and what's coming at which level."])
			self.footer:SetText(due > 0 and ns.Pl(due, "%d class quest open at your level", "%d class quests open at your level", due) or TR["Nothing waiting at your level"])
			self.list:SetItems(CQ:Items())
		end
	elseif tab == "journal" then
		local splits = ns.db.window.journalView == "splits"
		self.btnSplits:Show()
		self.btnHistory:Show()
		if splits then self.btnSplits:LockHighlight() self.btnHistory:UnlockHighlight()
		else self.btnHistory:LockHighlight() self.btnSplits:UnlockHighlight() end
		self.list.hint = nil
		if splits then
			self.header:SetText(TR["Time on each level, compared with your fastest character."])
			self.footer:SetText("")
			self.list:SetItems(ns.Journal:SplitItems())
		else
			self.header:SetText(TR["Quests turned in on this character, newest first."])
			self.footer:SetText(ns.Lf("%d turned in", #ns.char.journal))
			self.list:SetItems(ns.Journal:HistoryItems())
		end
	else
		self.header:SetText(TR["Record your route, then replay it on alts. Share guides with Export / Import."])
		self.footer:SetText("")
		self:RefreshGuidesPanel()
	end
end

function UI:Toggle()
	if not self.frame then return end
	self.frame:SetShown(not self.frame:IsShown())
end

-- Switches the leveling style everywhere: guide, route, plan view and tracker.
function UI:SetStyle(style)
	ns.db.guide.style = (style == "zone") and "zone" or "optimized"
	ns.Guide.focusKey = nil
	ns.Planner.dirty = true
	self.planScrollPending = true
	ns.Guide:Refresh()
	self:Refresh()
	ns.Print(ns.Lf("leveling style: %s.", ns.Profiles:StyleName()))
end

-- Fits the list (and the Guides tab) to the window's size.
function UI:Layout(w, h)
	local f = self.frame
	if not (f and self.list) then return end
	w, h = w or f:GetWidth(), h or f:GetHeight()
	if not (w and h) then return end
	local listH = h - 92 - 46
	self.list:Resize(w - 20, listH)
	local p = self.guidesPanel
	if p then
		p:SetSize(w - 20, listH + 30)
		if p.list then p.list:Resize(w - 20, p.list.baseHeight) end
	end
end

-- Back to the standard size.
function UI:ResetSize()
	ns.db.window.w, ns.db.window.h = nil, nil
	if self.frame then
		self.frame:SetSize(WIDTH, 92 + ROWS * ROW_H + 46)
		self:Layout()
		self:Refresh()
	end
end

function UI:ApplyScale()
	if self.frame then self.frame:SetScale(ns.db.window.scale or 1) end
end

-- Text size changed: rows grow to fit both lines.
function UI:ApplyStyle()
	if not self.list then return end
	local St = ns.Style
	self.list:Relayout(St:LineHeight("NeverQuestFontNormal") + St:LineHeight("NeverQuestFontSmall") + 6)
end

---------------------------------------------------------------------------
-- Guides tab: recorder and saved guides
---------------------------------------------------------------------------
function UI:CreateGuidesPanel()
	local p = CreateFrame("Frame", nil, self.frame)
	p:SetPoint("TOPLEFT", 10, -84)
	p:SetSize(WIDTH - 20, ROWS * ROW_H + 30)
	p:Hide()
	self.guidesPanel = p

	local recTitle = p:CreateFontString(nil, "OVERLAY", "NeverQuestFontNormal")
	recTitle:SetPoint("TOPLEFT", 4, -2)
	recTitle:SetText(TR["Route recorder"])

	p.status = p:CreateFontString(nil, "OVERLAY", "NeverQuestFontSmall")
	p.status:SetPoint("TOPLEFT", 4, -20)
	p.status:SetPoint("RIGHT", -4, 0)
	p.status:SetJustifyH("LEFT")

	p.name = EditBox(p, 230)
	p.name:SetPoint("TOPLEFT", 10, -40)
	p.recBtn = Button(p, TR["Start recording"], 150, function()
		if ns.Guide:IsRecording() then ns.Guide:StopRecording() else ns.Guide:StartRecording(p.name:GetText()) end
		p.name:ClearFocus()
	end)
	p.recBtn:SetPoint("LEFT", p.name, "RIGHT", 10, 0)

	p.note = EditBox(p, 230)
	p.note:SetPoint("TOPLEFT", 10, -66)
	p.noteBtn = Button(p, TR["Add note here"], 150, function()
		local text = p.note:GetText()
		if text ~= "" and ns.Guide:IsRecording() then
			ns.Guide:Record("note", { note = text })
			p.note:SetText("")
			ns.Print(TR["note added."])
		end
		p.note:ClearFocus()
	end)
	p.noteBtn:SetPoint("LEFT", p.note, "RIGHT", 10, 0)

	local listTitle = p:CreateFontString(nil, "OVERLAY", "NeverQuestFontNormal")
	listTitle:SetPoint("TOPLEFT", 4, -96)
	listTitle:SetText(TR["Saved guides"])

	-- (1.33) Holiday guides (Holidays.lua): pick one and its quests load as a guide, whatever the date.
	p.holiday = Dropdown(p, 200, TR["Holiday quests"],
		function() return ns.Holidays and ns.Holidays:Choices() or { { "none", TR["No holiday guide"] } } end,
		function() return ns.Holidays and ns.Holidays:Following() or "none" end,
		function(v)
			if not ns.Holidays then return end
			if v == "none" then
				ns.Holidays:Stop()
			elseif ns.Holidays:Load(v) then
				UI:SetTab("guide")
			end
		end,
		function(cur) return cur ~= "none" and ns.Holidays and ns.Holidays.Name(cur) or TR["Holiday quests..."] end)
	p.holiday:SetPoint("TOPRIGHT", -4, -90)
	p.holiday:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(TR["Holiday quests"])
		GameTooltip:AddLine(TR["A guide through a holiday's quests: where to pick each one up, do it and hand it in, nearest first. Choosing one shows its quests whatever the date, for when the game has it running and NeverQuest's calendar doesn't."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	p.holiday:SetScript("OnLeave", GameTooltip_Hide)

	p.list = UI.CreateList(p, 7, ROW_H, WIDTH - 20)
	p.list:SetPoint("TOPLEFT", 0, -114)
	p.list.hint = "Click to select, then Load, Export or Delete."
	p.list.onClick = function(item)
		p.list.selectedKey = item.key
		p.list:Render()
	end

	local function Selected()
		return p.list.selectedKey and ns.Guide:FindGuide(p.list.selectedKey), p.list.selectedKey
	end
	local load = Button(p, TR["Load"], 70, function()
		local g, name = Selected()
		if g then ns.Guide:LoadScript(name) UI:SetTab("guide") end
	end)
	local export = Button(p, TR["Export"], 70, function()
		local g = Selected()
		if g then UI:ShowIO("export", ns.Guide:Serialize(g)) end
	end)
	local delete = Button(p, TR["Delete"], 70, function()
		local g, name = Selected()
		if g and ns.db.guides[name] then
			ns.Guide:Delete(name)
			p.list.selectedKey = nil
		elseif g then
			ns.Print(TR["bundled guides can't be deleted."])
		end
	end)
	local import = Button(p, TR["Import..."], 80, function() UI:ShowIO("import", "") end)
	local live = Button(p, TR["Live guide"], 90, function() ns.Guide:UseLive() UI:SetTab("guide") end)
	load:SetPoint("TOPLEFT", p.list, "BOTTOMLEFT", 2, -16)
	export:SetPoint("LEFT", load, "RIGHT", 4, 0)
	delete:SetPoint("LEFT", export, "RIGHT", 4, 0)
	import:SetPoint("LEFT", delete, "RIGHT", 4, 0)
	live:SetPoint("LEFT", import, "RIGHT", 4, 0)
end

function UI:RefreshGuidesPanel()
	local p = self.guidesPanel
	local rec = ns.char.recorder
	if rec.active then
		p.status:SetText(ns.Lf("|cffff5555Recording|r |cffffffff%s|r: %d steps so far.", rec.name or "?", #rec.steps))
		p.recBtn:SetText(TR["Stop and save"])
		p.name:SetText(rec.name or "")
		p.name:Disable()
		p.noteBtn:Enable()
	else
		p.status:SetText(TR["Records pickups, turn-ins, completions, flights, hearths and level-ups with coordinates."])
		p.recBtn:SetText(TR["Start recording"])
		p.name:Enable()
		if p.name:GetText() == "" then
			p.name:SetText(ns.Lf("%s %s from %d", UnitRace("player") or "", UnitClass("player") or "", UnitLevel("player")))
		end
		p.noteBtn:Disable()
	end

	if p.holiday then p.holiday:Update() end
	local items = {}
	for _, entry in ipairs(ns.Guide:AllGuides()) do
		local g = entry.guide
		local meta = {}
		if g.race or g.class then
			local who = ((g.race or "") .. " " .. (g.class or "")):gsub("^%s+", "")
			table.insert(meta, who)
		end
		if g.minLevel and g.maxLevel and g.maxLevel > 0 then table.insert(meta, ns.Lf("levels %d-%d", g.minLevel, g.maxLevel)) end
		table.insert(meta, ns.Lf("%d steps", #g.steps))
		if entry.builtin then table.insert(meta, "bundled") end
		table.insert(items, {
			key = entry.name, kind = "note", icon = "Waypoint-MapPin-Tracked",
			title = entry.name, sub = table.concat(meta, "  ·  "),
			right = (ns.char.script.name == entry.name) and "|cff66ff66loaded|r" or "",
		})
	end
	if #items == 0 then
		table.insert(items, { key = "none", kind = "tip", title = TR["No guides yet"],
			sub = TR["Record one above, or Import a guide someone shared."] })
	end
	p.list:SetItems(items)
end

---------------------------------------------------------------------------
-- Import / export box
-- The game can't open a browser, so the invite goes in a box you can copy out of.
function UI:ShowDiscord()
	self:ShowIO("export", ns.DISCORD, TR["NeverQuest on Discord"],
		TR["Press Ctrl+C to copy, then paste it into your browser. Bug reports, help and suggestions all have a channel."])
end

---------------------------------------------------------------------------
-- onImport(text) handles the Import button (default: guides) and returns true to close.
function UI:ShowIO(mode, text, title, hint, onImport)
	local io = self.io
	if not io then
		io = CreateFrame("Frame", "NeverQuestIOFrame", UIParent, "BackdropTemplate")
		io:SetSize(520, 360)
		io:SetPoint("CENTER")
		io:SetFrameStrata("DIALOG")
		ns.Theme:Window(io, { header = 36 })
		ns.MakeMovable(io, "io", nil, { "CENTER", UIParent, "CENTER", 0, 0 })
		table.insert(UISpecialFrames, "NeverQuestIOFrame")

		io.title = io:CreateFontString(nil, "OVERLAY")
		ns.Theme:Title(io.title)
		io.title:SetPoint("TOPLEFT", 14, -10)
		ns.Theme:CloseButton(io, -6, -6)

		local sf = CreateFrame("ScrollFrame", nil, io, "UIPanelScrollFrameTemplate")
		sf:SetPoint("TOPLEFT", 14, -46)
		sf:SetPoint("BOTTOMRIGHT", -32, 44)
		ns.Theme:Inset(sf)
		ns.Theme:SkinScroll(sf)
		local eb = CreateFrame("EditBox", nil, sf)
		eb:SetMultiLine(true)
		eb:SetFontObject(NeverQuestFontSmall)
		eb:SetWidth(470)
		eb:SetAutoFocus(false)
		eb:SetMaxLetters(0)
		eb:SetScript("OnEscapePressed", eb.ClearFocus)
		sf:SetScrollChild(eb)
		sf:SetScript("OnMouseDown", function() eb:SetFocus() end)
		io.edit = eb

		io.action = Button(io, TR["Import"], 100, function()
			local handler = io.onImport or function(t) return ns.Guide:Import(t) end
			if handler(io.edit:GetText()) then
				io:Hide()
				UI:Refresh()
			end
		end)
		io.action:SetPoint("BOTTOMRIGHT", -12, 12)
		io.hint = io:CreateFontString(nil, "OVERLAY", "NeverQuestFontSmallGray")
		io.hint:SetPoint("BOTTOMLEFT", 14, 18)
		self.io = io
	end
	io.edit:SetText(text or "")
	io.onImport = onImport
	if mode == "export" then
		io.title:SetText(title or TR["Export guide"])
		io.hint:SetText(hint or TR["Press Ctrl+C to copy, then share the text."])
		io.action:Hide()
		io:Show()
		io.edit:SetFocus()
		io.edit:HighlightText()
	else
		io.title:SetText(title or TR["Import guide"])
		io.hint:SetText(hint or TR["Paste a NeverQuest guide (starts with QMG1~) and click Import."])
		io.action:Show()
		io:Show()
		io.edit:SetFocus()
	end
end

---------------------------------------------------------------------------
-- Options panel (Esc > Options > AddOns > NeverQuest, or the Options button)
---------------------------------------------------------------------------
-- (1.31) Settings controls in the theme: switches, dropdowns, sliders for sizes, gold headings.
-- Each one made while building the settings window is listed for the search box.
local function Tip(frame, label, tooltip)
	if not tooltip then return end
	frame:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(label)
		GameTooltip:AddLine(tooltip, 1, 1, 1, true)
		ns.TipShow(tooltip)
	end)
	frame:SetScript("OnLeave", GameTooltip_Hide)
end

-- An on/off switch with its label to the right; the label is part of what you can click.
local function Check(parent, x, y, label, get, set, tooltip)
	local cb = ns.Theme:Toggle(parent)
	cb:SetPoint("TOPLEFT", x + 2, y - 4)
	local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	fs:SetPoint("LEFT", cb, "RIGHT", 8, 0)
	fs:SetText(label)
	cb.label = fs
	local function Reach(self)
		local w = fs:GetStringWidth()
		if w and w > 0 then self:SetHitRectInsets(0, -(w + 10), -3, -3) end
	end
	cb:SetScript("OnShow", function(self) self:SetChecked(get()) Reach(self) end)
	cb:SetScript("OnClick", function(self)
		set(self:GetChecked() and true or false)
		PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
	end)
	Tip(cb, label, tooltip)
	cb:SetChecked(get())
	Reach(cb)
	UI:IndexSetting(cb, label, tooltip)
	return cb
end

-- Sizes given as percentages are a slider; anything else is a dropdown.
local function PercentList(values)
	if type(values) ~= "table" or #values < 4 then return false end
	for _, v in ipairs(values) do
		if type(v[1]) ~= "number" or not tostring(v[2]):match("^%d+%%$") then return false end
	end
	return true
end

local function PercentSlider(parent, x, y, values, get, set, Label)
	local s = ns.Theme:Slider(parent, 104)
	s:SetPoint("TOPLEFT", x + 2, y - 4)
	s:SetMinMaxValues(1, #values)
	local val = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	val:SetPoint("LEFT", s, "RIGHT", 10, 0)
	s.valueText = val
	local function Index()
		local cur, best, gap = get(), 1, math.huge
		if type(cur) ~= "number" then return 1 end
		for i, v in ipairs(values) do
			local d = math.abs(v[1] - cur)
			if d < gap then best, gap = i, d end
		end
		return best
	end
	local syncing
	function s:Sync()
		syncing = true
		self:SetValue(Index())
		syncing = false
		val:SetText(Label())
	end
	s:SetScript("OnShow", function(self) self:Sync() end)
	s:SetScript("OnValueChanged", function(_, v)
		if syncing then return end
		local pick = values[math.floor((v or 1) + 0.5)]
		if pick and pick[1] ~= get() then set(pick[1]) end
		val:SetText(Label())
	end)
	s.values = values
	s:Sync()
	return s
end

-- A label and a dropdown of values (or, for sizes, a slider).
local function Cycle(parent, x, y, label, values, get, set, tooltip)
	local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	fs:SetPoint("TOPLEFT", x + 4, y - 5)
	fs:SetText(label)
	local function Label()
		local cur = get()
		for _, v in ipairs(values) do
			if v[1] == cur then return TR[v[2]] end
		end
		-- A size dragged with a window's corner, or a value from an older version.
		if type(cur) == "number" then
			return cur < 5 and string.format("%d%%", math.floor(cur * 100 + 0.5)) or ns.Lf("Custom (%d)", math.floor(cur + 0.5))
		end
		return TR[values[1][2]]
	end
	local ctrl
	if PercentList(values) or values.slider then   -- (1.32.2) or any list that asks to be one
		ctrl = PercentSlider(parent, x + 140, y, values, get, set, Label)
	else
		local b = Button(parent, "", 150, nil)
		b:SetPoint("TOPLEFT", x + 140, y)
		AddArrow(b)
		b:SetText(Label())
		b:SetScript("OnShow", function(self) self:SetText(Label()) end)
		b:SetScript("OnClick", function(self)
			UI.Choose(self, (label:gsub(":$", "")), values, get, function(v) set(v) self:SetText(Label()) end)
		end)
		ctrl = b
	end
	ctrl.label = fs
	Tip(ctrl, label, tooltip)
	UI:IndexSetting(ctrl, label, tooltip)
	return ctrl
end

local function Heading(parent, x, y, text)
	local fs = ns.Theme:Heading(parent, x, y, text, 110)
	UI:IndexSetting(fs, text, nil, true)
	return fs
end

-- The same widgets for other windows (setup wizard, help).
UI.Check, UI.Cycle, UI.Heading, UI.Button = Check, Cycle, Heading, Button

---------------------------------------------------------------------------
-- (1.31) The settings window: a sidebar of sections with a search box, each section a page.
-- The game's own Options > AddOns page only opens it.
---------------------------------------------------------------------------
local OPT_W, OPT_H, OPT_SIDE, OPT_FOOT = 880, 620, 200, 48
local PAGE_ICONS = { general = "IconGear", guide = "IconCompass", tracker = "IconList", display = "IconMap",
	spawns = "IconTarget", style = "IconText" }

-- Remembers a control for the search box, under the page being built.
function UI:IndexSetting(ctrl, label, tooltip, isHeading)
	if not self.indexPage then return end
	local function Clean(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
	self.settingIndex = self.settingIndex or {}
	table.insert(self.settingIndex, { page = self.indexPage, ctrl = ctrl, label = (Clean(label):gsub(":%s*$", "")),
		tip = Clean(tooltip), heading = isHeading or nil })
end

function UI:OptionsWindow()
	if self.optWin then return self.optWin end
	local T = ns.Theme
	local C = T.C
	local f = CreateFrame("Frame", "NeverQuestOptions", UIParent)
	f:SetSize(OPT_W, OPT_H)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:Hide()
	T:Window(f, { alpha = 0.98 })
	ns.MakeMovable(f, "options", nil, { "CENTER", UIParent, "CENTER", 0, 20 })
	table.insert(UISpecialFrames, "NeverQuestOptions")
	self.optWin = f

	-- Sidebar
	local side = CreateFrame("Frame", nil, f)
	side:SetPoint("TOPLEFT", 1, -1)
	side:SetPoint("BOTTOMLEFT", 1, 1)
	side:SetWidth(OPT_SIDE - 1)
	f.side = side
	local sideFill = T.Slice9(f, "SideFill", "BACKGROUND", -4, 16, 64, 11, 0, side)
	sideFill:SetColor(C.side, 0.96)
	local sheen = f:CreateTexture(nil, "BACKGROUND", nil, -3)
	sheen:SetTexture(T.MEDIA .. "Sheen")
	sheen:SetPoint("TOPLEFT", side, "TOPLEFT")
	sheen:SetPoint("TOPRIGHT", side, "TOPRIGHT")
	sheen:SetHeight(140)
	T.Tint(sheen, { 1, 1, 1 }, 0.05)
	local divider = f:CreateTexture(nil, "BORDER", nil, 1)
	divider:SetTexture(T.MEDIA .. "LineV")
	divider:SetWidth(2)
	divider:SetPoint("TOPLEFT", side, "TOPRIGHT", -1, -8)
	divider:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", -1, 8)
	T.Tint(divider, C.gold, 0.55)

	local logo = f:CreateTexture(nil, "ARTWORK")
	logo:SetTexture(ns.LOGO)
	logo:SetSize(40, 40)
	logo:SetPoint("TOPLEFT", 16, -16)
	local name = f:CreateFontString(nil, "OVERLAY")
	T:Title(name)
	name:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -2)
	name:SetText("NeverQuest")
	local sub = f:CreateFontString(nil, "OVERLAY")
	sub:SetFontObject(T.fonts.small)
	sub:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
	sub:SetText(ns.Lf("Settings  ·  v%s", ns.version))

	-- Search
	local search = T:EditBox(f, OPT_SIDE - 28, 24)
	search:SetPoint("TOPLEFT", 14, -70)
	search:SetTextInsets(26, 8, 0, 0)
	local glass = search:CreateTexture(nil, "ARTWORK")
	glass:SetTexture(T.MEDIA .. "Search")
	glass:SetSize(14, 14)
	glass:SetPoint("LEFT", 8, 0)
	T.Tint(glass, C.muted)
	local hint = search:CreateFontString(nil, "ARTWORK")
	hint:SetFontObject(T.fonts.small)
	hint:SetPoint("LEFT", 26, 0)
	hint:SetPoint("RIGHT", -8, 0)
	hint:SetJustifyH("LEFT")
	hint:SetWordWrap(false)
	hint:SetText(TR["Search settings"])
	hint:SetTextColor(C.faint[1], C.faint[2], C.faint[3])
	local function Hint() hint:SetShown((search:GetText() or "") == "" and not search:HasFocus()) end
	search:HookScript("OnEditFocusGained", Hint)
	search:HookScript("OnEditFocusLost", Hint)
	search:SetScript("OnTextChanged", function(self)
		Hint()
		UI:SearchOptions(self:GetText())
	end)
	search:SetScript("OnEscapePressed", function(self)
		if (self:GetText() or "") ~= "" then self:SetText("") else self:ClearFocus() end
	end)
	f.search = search

	-- Section list, and links at the bottom of the sidebar
	f.navs = {}
	local links = {
		{ TR["Setup wizard"], "IconStar", function() f:Hide() if ns.Setup then ns.Setup:Open() end end },
		{ TR["Help"], "IconHelp", function() f:Hide() if ns.Help then ns.Help:Open() end end },
		{ TR["Discord"], "IconChat", function() UI:ShowDiscord() end },
	}
	for i, l in ipairs(links) do
		local b = T:NavItem(f, l[1], l[2], OPT_SIDE - 16, 28, l[3])
		b:SetPoint("BOTTOMLEFT", 8, 12 + (#links - i) * 30)
	end

	-- Pages, the search results, the footer
	f.pages = CreateFrame("Frame", nil, f)
	f.pages:SetPoint("TOPLEFT", OPT_SIDE, 0)
	f.pages:SetPoint("BOTTOMRIGHT", 0, OPT_FOOT)
	T:CloseButton(f, -8, -8)

	local foot = f:CreateTexture(nil, "BORDER", nil, 1)
	foot:SetTexture(T.MEDIA .. "Line")
	foot:SetHeight(2)
	foot:SetPoint("BOTTOMLEFT", OPT_SIDE + 12, OPT_FOOT)
	foot:SetPoint("BOTTOMRIGHT", -12, OPT_FOOT)
	T.Tint(foot, C.gold, 0.3)
	local note = f:CreateFontString(nil, "OVERLAY")
	note:SetFontObject(T.fonts.small)
	note:SetPoint("BOTTOMLEFT", OPT_SIDE + 24, 19)
	note:SetText(TR["Changes are saved as you make them."])
	local done = Button(f, TR["Done"], 110, function() f:Hide() end, "primary")
	done:SetPoint("BOTTOMRIGHT", -18, 13)
	f.done = done

	local res = CreateFrame("Frame", nil, f.pages)
	res:SetAllPoints(f.pages)
	res:Hide()
	res.title = res:CreateFontString(nil, "ARTWORK")
	T:Title(res.title, true)
	res.title:SetPoint("TOPLEFT", 24, -22)
	res.title:SetText(TR["Search"])
	res.sub = res:CreateFontString(nil, "ARTWORK")
	res.sub:SetFontObject(T.fonts.small)
	res.sub:SetPoint("TOPLEFT", res.title, "BOTTOMLEFT", 0, -6)
	local rule = res:CreateTexture(nil, "ARTWORK")
	rule:SetTexture(T.MEDIA .. "LineRight")
	rule:SetSize(600, 2)
	rule:SetPoint("TOPLEFT", 20, -78)
	T.Tint(rule, C.gold, 0.55)
	res.rows = {}
	for i = 1, 11 do
		local row = CreateFrame("Button", nil, res)
		row:SetSize(OPT_W - OPT_SIDE - 48, 40)
		row:SetPoint("TOPLEFT", 20, -88 - (i - 1) * 42)
		T:Row(row)
		row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		row.title:SetPoint("TOPLEFT", 12, -5)
		row.title:SetPoint("RIGHT", -10, 0)
		row.title:SetJustifyH("LEFT")
		row.title:SetWordWrap(false)
		row.title:SetTextColor(C.goldBright[1], C.goldBright[2], C.goldBright[3])
		row.sub = row:CreateFontString(nil, "OVERLAY")
		row.sub:SetFontObject(T.fonts.small)
		row.sub:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -4)
		row.sub:SetPoint("RIGHT", -10, 0)
		row.sub:SetJustifyH("LEFT")
		row.sub:SetWordWrap(false)
		row:SetScript("OnClick", function(self) if self.entry then UI:GoToSetting(self.entry) end end)
		res.rows[i] = row
	end
	f.results = res

	f:SetScript("OnShow", function() PlaySound(SOUNDKIT.IG_MAINMENU_OPEN) end)
	f:SetScript("OnHide", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
		search:ClearFocus()
	end)
	return f
end

-- A settings page: title and description, then a scrolling area for the controls.
-- Returns the page frame and the frame controls go in.
local function NewPanel(name, titleText, subText)
	local T = ns.Theme
	local win = UI:OptionsWindow()
	local p = CreateFrame("Frame", nil, win.pages)
	p:SetAllPoints(win.pages)
	p:Hide()
	p.name = name
	local title = p:CreateFontString(nil, "ARTWORK")
	T:Title(title, true)
	title:SetPoint("TOPLEFT", 24, -22)
	title:SetPoint("RIGHT", p, "RIGHT", -60, 0)
	title:SetJustifyH("LEFT")
	title:SetWordWrap(false)
	title:SetText(titleText)
	local sub = p:CreateFontString(nil, "ARTWORK")
	sub:SetFontObject(T.fonts.small)
	sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
	sub:SetPoint("RIGHT", p, "RIGHT", -40, 0)
	sub:SetJustifyH("LEFT")
	sub:SetText(subText)
	local rule = p:CreateTexture(nil, "ARTWORK")
	rule:SetTexture(T.MEDIA .. "LineRight")
	rule:SetSize(620, 2)
	rule:SetPoint("TOPLEFT", 20, -80)
	T.Tint(rule, T.C.gold, 0.55)
	local scroll, content = T:Scroll(p)
	scroll:SetPoint("TOPLEFT", 12, -90)
	scroll:SetPoint("BOTTOMRIGHT", -26, 8)
	content:SetSize(640, 600)
	p.scroll, p.content = scroll, content
	return p, content
end

-- Column layout helper: each call returns the next row's y offset.
local function Column(x)
	local col = { x = x, y = -6 }
	function col:Next(gap)
		local y = self.y
		self.y = self.y - (gap or 24)
		return y
	end
	return col
end

local function FitContent(content, ...)
	local lowest = 0
	for i = 1, select("#", ...) do lowest = math.min(lowest, (select(i, ...)).y) end
	content:SetHeight(-lowest + 20)
end

-- Shows one page of the settings window (and its section in the sidebar as chosen).
function UI:ShowOptionsPage(key)
	local f = self:OptionsWindow()
	local found
	for _, pg in ipairs(self.panels or {}) do
		if pg.key == key then found = pg end
	end
	found = found or (self.panels and self.panels[1])
	if not found then return end
	self.optKey = found.key
	for _, pg in ipairs(self.panels) do
		local on = pg == found
		pg.panel:SetShown(on)
		if pg.nav then pg.nav:SetSelected(on) end
	end
	f.results:Hide()
end

-- The search box: every setting whose name or explanation has the words typed.
function UI:SearchOptions(text)
	local f = self:OptionsWindow()
	local q = ((text or ""):gsub("^%s+", ""):gsub("%s+$", "")):lower()
	if q == "" then
		if f.results:IsShown() then self:ShowOptionsPage(self.optKey or "general") end
		return
	end
	local first, more = {}, {}
	for _, e in ipairs(self.settingIndex or {}) do
		if e.label:lower():find(q, 1, true) then
			first[#first + 1] = e
		elseif e.tip ~= "" and e.tip:lower():find(q, 1, true) then
			more[#more + 1] = e
		end
	end
	for _, e in ipairs(more) do first[#first + 1] = e end
	for _, pg in ipairs(self.panels or {}) do
		pg.panel:Hide()
		if pg.nav then pg.nav:SetSelected(false) end
	end
	local res = f.results
	res:Show()
	self.searchResults = first
	if #first == 0 then
		res.sub:SetText(ns.Lf("Nothing matches \"%s\".", text))
	else
		res.sub:SetText(ns.Pl(#first, "%d setting matches. Click one to go to it.", "%d settings match. Click one to go to it.", #first))
	end
	for i, row in ipairs(res.rows) do
		local e = first[i]
		row.entry = e
		if e then
			local pageName = ""
			for _, pg in ipairs(self.panels) do if pg.key == e.page then pageName = pg.name end end
			row.title:SetText(e.label)
			local tip = e.tip
			if #tip > 110 then tip = tip:sub(1, 107):gsub("[%z\128-\191]*$", ""):gsub("%s+%S*$", "") .. "..." end
			row.sub:SetText(tip ~= "" and (pageName .. "  ·  " .. tip) or pageName)
			row:Show()
		else
			row:Hide()
		end
	end
end

-- Opens a setting's page, scrolls it into view and makes it glow for a moment.
function UI:GoToSetting(e)
	local f = self:OptionsWindow()
	f.search:SetText("")
	f.search:ClearFocus()
	self:ShowOptionsPage(e.page)
	local pg
	for _, x in ipairs(self.panels) do if x.key == e.page then pg = x end end
	if not pg then return end
	local function Reveal()
		local top, ct = e.ctrl.GetTop and e.ctrl:GetTop(), pg.content.GetTop and pg.content:GetTop()
		if top and ct then pg.panel.scroll:ScrollTo(ct - top - 60) end
		ns.Theme:Flash(e.ctrl, pg.content, 300, (e.ctrl.GetHeight and e.ctrl:GetHeight() or 20) + 10)
	end
	if C_Timer and C_Timer.After then C_Timer.After(0, Reveal) else Reveal() end
end

function UI:CreateOptions()
	self:OptionsWindow()
	local db = ns.db
	local St = ns.Style
	self.panels = {}
	self.settingIndex = {}
	local function Page(key, name, title, sub)
		local p, c = NewPanel(name, title, sub)
		local page = { key = key, panel = p, content = c, name = name }
		table.insert(self.panels, page)
		local win = self.optWin
		local i = #self.panels
		page.nav = ns.Theme:NavItem(win, name, PAGE_ICONS[key], OPT_SIDE - 16, 32, function() UI:ShowOptionsPage(key) end)
		page.nav:SetPoint("TOPLEFT", 8, -108 - (i - 1) * 34)
		page.nav.pageKey = key
		self.indexPage = key
		return p, c
	end
	local function Guide() ns.Guide:Refresh() end
	local function Track() ns.Tracker:Refresh() end

	---------------------------------------------------------------- NeverQuest (general)
	local _, p = Page("general", "NeverQuest", ns.Lf("NeverQuest %s  by %s", ns.version, ns.AUTHOR),
		TR["Hold Shift while talking to an NPC to skip auto accept and turn-in for that conversation."])
	local L, R = Column(16), Column(330)

	Cycle(p, L.x, L:Next(30), TR["Language:"], ns.LanguageChoices(), function() return db.language or "auto" end,
		function(v) if v ~= (db.language or "auto") then ns.ChooseLanguage(v) end end,
		TR["NeverQuest's own text: the guide, tracker, arrow, windows and settings. Quest, NPC, item and place names stay as your game shows them. The settings pages switch after /reload. Russian needs a game font with Cyrillic letters; if you see boxes, pick another language."])
	Check(p, L.x, L:Next(), TR["Tell me when a newer NeverQuest is out"], function() return db.updates.enabled ~= false end,
		function(v) db.updates.enabled = v if v then ns.Updates:Announce() end end,
		TR["Copies of NeverQuest in your guild and group tell each other which version they are. When one is newer than yours, chat says so once a session, and at each login until you update."])
	Heading(p, L.x, L:Next(), TR["Automation"])
	Check(p, L.x, L:Next(), TR["Auto-accept quests"], function() return db.auto.accept end, function(v) db.auto.accept = v end)
	Cycle(p, L.x, L:Next(30), TR["Which quests:"], { { "all", TR["Every quest"] }, { "route", TR["Only ones the route will do"] } },
		function() return db.auto.acceptOnly end, function(v) db.auto.acceptOnly = v end,
		TR["Only ones the route will do: quests the guide plans to do, class and profession quests, quests for your chosen dungeons and attunement, and others worth their time against your route. The rest you can still accept by hand."])
	Check(p, L.x, L:Next(), TR["Auto turn in finished quests"], function() return db.auto.turnin end, function(v) db.auto.turnin = v end)
	Check(p, L.x, L:Next(), TR["Handle NPC dialog windows"], function() return db.auto.gossip end, function(v) db.auto.gossip = v end,
		TR["Picks finished quests to turn in, then new quests, when an NPC offers several."])
	Check(p, L.x, L:Next(), TR["Don't auto-accept gray quests"], function() return db.auto.skipGray end, function(v) db.auto.skipGray = v end,
		TR["Gray (low level) quests give little XP."])
	Check(p, L.x, L:Next(), TR["Don't automate repeatable quests"], function() return db.auto.skipRepeatable end, function(v) db.auto.skipRepeatable = v end,
		TR["Avoids handing in stacks of items to repeatable quests without asking."])
	Cycle(p, L.x, L:Next(30), TR["Reward choice:"], { { "suggest", TR["Mark the best one"] }, { "upgrade", TR["Take upgrades, else value"] },
		{ "value", TR["Take highest vendor value"] }, { "off", TR["Do nothing"] } },
		function() return db.auto.reward end, function(v) db.auto.reward = v end)
	local rewardNote = p:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	rewardNote:SetPoint("TOPLEFT", L.x + 4, L:Next(30))
	rewardNote:SetWidth(290)
	rewardNote:SetJustifyH("LEFT")
	rewardNote:SetText(TR["Upgrades are judged by the stats your class uses against what you wear. Without one, the highest vendor value is picked."])
	Cycle(p, L.x, L:Next(30), TR["Accept group invites from:"], { { "off", TR["Nobody"] }, { "known", TR["Guildmates and friends"] }, { "anyone", TR["Anyone"] } },
		function() return db.auto.inviteFrom end, function(v) db.auto.inviteFrom = v end,
		TR["An invite is how someone pulls you into an instance, into a raid, or to wherever they are standing, so this is off until you choose otherwise. Hold Shift to let one through manually."])
	Check(p, L.x, L:Next(), TR["Invite anyone who whispers the keyword"], function() return db.auto.inviteSend end,
		function(v) db.auto.inviteSend = v end,
		TR["A whisper of just the keyword gets that person an invite. At most one per person per minute."])
	local wordRow = L:Next(26)
	local wordLabel = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	wordLabel:SetPoint("TOPLEFT", L.x + 18, wordRow - 4)
	wordLabel:SetText(TR["Keyword:"])
	local wordBox = EditBox(p, 80)
	wordBox:SetPoint("TOPLEFT", L.x + 78, wordRow)
	wordBox:SetText(db.auto.inviteWord or "inv")
	wordBox:SetScript("OnEditFocusLost", function(e)
		local v = (e:GetText() or ""):lower():match("^%s*(%S*)")
		if not v or v == "" then v = "inv" end
		db.auto.inviteWord = v
		e:SetText(v)
	end)
	Check(p, L.x, L:Next(), TR["Auto loot everything"], function() return db.loot.auto end, function(v) db.loot.auto = v end,
		TR["Takes everything from a loot window at once. Hold Shift (the game's auto-loot key) to look first. Items waiting on a group roll are left alone."])
	Check(p, L.x, L:Next(), TR["Sell junk at vendors"], function() return db.loot.junk end, function(v) db.loot.junk = v end,
		TR["Gray items are sold when you open a vendor. Hold Shift while opening the vendor to skip it. You can buy them back from the vendor's Buyback tab."])
	Check(p, L.x + 16, L:Next(), TR["Say what the junk sold for"], function() return db.loot.junkReport end, function(v) db.loot.junkReport = v end)
	Check(p, L.x, L:Next(), TR["Repair at vendors"], function() return db.loot.repair end, function(v) db.loot.repair = v end,
		TR["Repairs everything when you open a vendor that can repair. Hold Shift while opening the vendor to skip it."])
	Check(p, L.x + 16, L:Next(), TR["Use guild funds when allowed"], function() return db.loot.repairGuild end, function(v) db.loot.repairGuild = v end,
		TR["Uses your guild's repair money first if your rank allows it and the daily limit covers the cost."])

	L:Next(10)
	Heading(p, L.x, L:Next(), TR["Reminders"])
	local up = db.upkeep
	Check(p, L.x, L:Next(), TR["Profession nearly capped"], function() return up.training end,
		function(v) up.training = v ns.Guide:Refresh() end,
		TR["A reminder when a profession is within ten points of its current rank, so you train the next rank on your next trip to a town instead of grinding into the ceiling."])
	Check(p, L.x, L:Next(), TR["Upgrades sitting in my bags"], function() return up.upgrades end,
		function(v) up.upgrades = v ns.Upkeep.bagCache = nil ns.Guide:Refresh() end,
		TR["A guide row when something in your bags beats what you're wearing, judged the same way as quest rewards."])
	local function Re() ns.Guide:Refresh() end
	Check(p, L.x, L:Next(), TR["Quest log full: say what to drop"], function() return up.logFull end, function(v) up.logFull = v Re() end,
		TR["Suggests quests to drop (failed, gray, far away, little XP for the walk). Never ones ready to hand in or your attunement."])
	Check(p, L.x, L:Next(), TR["Low on food, water or ammo"], function() return up.supplies end, function(v) up.supplies = v Re() end)
	Check(p, L.x, L:Next(), TR["Bags almost full (and leftover quest items)"], function() return up.bags end, function(v) up.bags = v Re() end,
		TR["Lists quest items you can safely delete because their quest is done."])
	Check(p, L.x, L:Next(), TR["Logging out with no rested XP"], function() return up.rested end, function(v) up.rested = v end,
		TR["Reminds you to use an inn, a city or your Cozy Sleeping Bag before you log out."])
	Check(p, L.x, L:Next(), TR["Session summary when logging out"], function() return up.sessionAtLogout end, function(v) up.sessionAtLogout = v end,
		TR["XP, levels, quests, gold and time for this session. /nq session shows it any time."])

	L:Next(10)
	Heading(p, L.x, L:Next(), TR["Travel"])
	local tr = db.travel
	Check(p, L.x, L:Next(), TR["Flight paths you don't have yet"], function() return tr.flightPaths end, function(v) tr.flightPaths = v Re() end,
		TR["A guide step for the nearest flight master in your zone you haven't talked to."])
	Check(p, L.x, L:Next(), TR["Hearthstone: say when to hearth back"], function() return tr.hearth end, function(v) tr.hearth = v Re() end,
		TR["When your hearthstone is ready, nothing's left nearby, and finished quests are handed in near your inn."])
	Check(p, L.x + 16, L:Next(), TR["Put it on the quest item bar"], function() return tr.hearthButton end, function(v) tr.hearthButton = v ns.Buttons:Update() end)
	Check(p, L.x, L:Next(), TR["Suggest a new home inn"], function() return tr.setHearth end, function(v) tr.setHearth = v end,
		TR["At an inn far from your hearth spot with quests around, says once that you could bind here."])

	L:Next(10)
	Heading(p, L.x, L:Next(), TR["Alerts"])
	Check(p, L.x, L:Next(), TR["Alert when a quest is ready to turn in"], function() return db.alerts.complete end, function(v) db.alerts.complete = v end)
	Check(p, L.x, L:Next(), TR["Play sounds"], function() return db.alerts.sound end, function(v) db.alerts.sound = v end)
	Check(p, L.x, L:Next(), TR["Point arrow at turn-in when ready"], function() return db.alerts.trackTurnin end, function(v) db.alerts.trackTurnin = v end,
		TR["Only used when the guide isn't steering the arrow."])

	Heading(p, R.x, R:Next(), TR["Party"])
	Check(p, R.x, R:Next(), TR["Share quest progress with my party"], function() return db.party.enabled end,
		function(v) db.party.enabled = v if v then ns.Party:SendSnapshot() end end,
		TR["Party members running NeverQuest see your progress on shared quests, and you see theirs. Party only, not raids."])
	local function Party() ns.Catchup:Invalidate() ns.Planner.dirty = true ns.Guide.focusKey = nil ns.Guide:Refresh() end
	Check(p, R.x, R:Next(), TR["Party catch-up"], function() return db.party.catchUp end, function(v) db.party.catchUp = v Party() end,
		TR["In a party, the guide and route adapt so everyone keeps up: shared quests first, turn-ins wait (and the route takes you back to help) while someone still needs that quest, and quests a party member is on count for more."])
	Check(p, R.x + 16, R:Next(), TR["Plan zones for the lowest level in the party"], function() return db.party.groupLevel end,
		function(v) db.party.groupLevel = v Party() end)
	Check(p, R.x + 16, R:Next(), TR["Regroup when someone is far away"], function() return db.party.regroup end,
		function(v) db.party.regroup = v Party() end, TR["Adds a step that points the arrow at a party member more than 300 yards away."])
	Check(p, R.x + 16, R:Next(), TR["Suggest quests to share or ask for"], function() return db.party.shareTips end,
		function(v) db.party.shareTips = v Party() end, TR["Quests lists come from party members running NeverQuest."])
	Check(p, R.x, R:Next(), TR["Share quests with my party as I pick them up"], function() return db.party.autoShare end,
		function(v) db.party.autoShare = v end,
		TR["Offers each quest you take from an NPC to your party. A quest that was shared to you isn't shared back, and nothing is sent in a raid."])
	local function PartyRefresh() ns.Party:ForgetProbes() ns.Tracker:Refresh() ns.Pins:Refresh(true) end
	Check(p, R.x, R:Next(), TR["Party view in the tracker"], function() return db.tracker.partyView ~= false end,
		function(v) db.tracker.partyView = v PartyRefresh() end,
		TR["A Party section at the top of the tracker: each member and how they're doing on your quests, quests to hand in together, and what someone still needs that you can help with."])
	Check(p, R.x, R:Next(), TR["See quests of members without NeverQuest"], function() return db.party.probe ~= false end,
		function(v) db.party.probe = v PartyRefresh() end,
		TR["The game says which quests a party member is on even without NeverQuest (not how far along). Checked for your quests and the ones on offer near you."])
	Check(p, R.x, R:Next(), TR["Party alerts in chat"], function() return db.party.alerts ~= false end,
		function(v) db.party.alerts = v end,
		TR["A line in chat when someone on a quest you share finishes an objective or the quest, and when everyone is ready to hand it in. Needs them to run NeverQuest."])
	Check(p, R.x + 16, R:Next(), TR["With a sound"], function() return db.party.alertSound ~= false end,
		function(v) db.party.alertSound = v end)
	Check(p, R.x, R:Next(), TR["Map: what your party still needs"], function() return db.party.mapHelp ~= false end,
		function(v) db.party.mapHelp = v PartyRefresh() end,
		TR["Blue markers on the world map and minimap where the work is for quests a party member is on that you've finished or don't have. Click one to point the arrow there."])

	R:Next(10)
	Heading(p, R.x, R:Next(), TR["Tooltips"])
	local tt = db.tooltips
	Check(p, R.x, R:Next(), TR["Quest lines on mobs"], function() return tt.units end, function(v) tt.units = v end,
		TR["Adds the quest and objective to mobs NeverQuest has learned drop a quest item. The game already lists objectives on mobs it knows about."])
	Check(p, R.x, R:Next(), TR["Party progress on mobs"], function() return tt.party end, function(v) tt.party = v end,
		TR["How far along each party member is on the quest a mob counts for. Needs them to run NeverQuest."])
	Check(p, R.x, R:Next(), TR["Which quest wants an item"], function() return tt.items end, function(v) tt.items = v end)

	R:Next(10)
	Heading(p, R.x, R:Next(), TR["Party announcements"])
	local an = db.announce
	Check(p, R.x, R:Next(), TR["Announce completions in party chat"], function() return an.enabled end, function(v) an.enabled = v end,
		TR["Tells your group when you finish something. Party chat, or instance chat in a dungeon finder group. /nq announce test sends a test line."])
	Check(p, R.x + 16, R:Next(), TR["Objectives finished"], function() return an.objectives end, function(v) an.objectives = v end,
		TR["Only for quests with more than one objective; the last one is covered by \"quest complete\"."])
	Check(p, R.x + 16, R:Next(), TR["Quests ready to turn in"], function() return an.quests end, function(v) an.quests = v end)
	Check(p, R.x + 16, R:Next(), TR["Quests turned in"], function() return an.turnins end, function(v) an.turnins = v end)
	Check(p, R.x + 16, R:Next(), TR["Raid attunement steps"], function() return an.attunements end, function(v) an.attunements = v end)
	Check(p, R.x + 16, R:Next(), TR["Only quests someone in the group is also on"], function() return an.sharedOnly end, function(v) an.sharedOnly = v end)
	Check(p, R.x + 16, R:Next(), TR["Also in raid groups"], function() return an.raid end, function(v) an.raid = v end)
	Check(p, R.x + 16, R:Next(), TR["Clickable quest links"], function() return an.links end, function(v) an.links = v end)
	Check(p, R.x + 16, R:Next(), TR["Start messages with \"NeverQuest:\""], function() return an.tag end, function(v) an.tag = v end)

	R:Next(10)
	Heading(p, R.x, R:Next(), TR["Quest database"])
	local qd = db.questdb
	Check(p, R.x, R:Next(), TR["Use QuestieDB for quest data"], function() return qd.bundled ~= false end,
		function(v) ns.QuestDB:SetBundled(v) end,
		TR["QuestieDB, the quest database the Questie team builds and keeps up to date, fills in quest givers and turn-ins NeverQuest hasn't seen yet. It's installed with NeverQuest as its own addon, and /nq credits names the people who make it. Off: build your own. NeverQuest doesn't read QuestieDB and goes by what your characters see, what it shipped of its own and what your party and guild pass on."])
	Check(p, R.x + 16, R:Next(), TR["Note where QuestieDB's data is wrong"], function() return qd.fixes ~= false end,
		function(v) qd.fixes = v ns.QuestDB:ClearNearby() ns:SendMessage("MAP_OFFERS_UPDATED") end,
		TR["Standing where QuestieDB puts a quest giver, with the quest not on offer to you, or finding the giver or turn-in somewhere else: NeverQuest writes it down and stops showing the wrong place. QuestieDB itself is never changed. Ctrl+click a known quest on the world map to say so yourself. /nq db fixes lists them, and Export starts includes them."])
	Check(p, R.x, R:Next(), TR["Scan zones for quests in the background"], function() return qd.scan end,
		function(v) qd.scan = v if not v then ns.QuestDB:StopScan() end end,
		TR["Asks the game which quests each zone offers, one zone every couple of seconds, paused in combat. Every character adds to one shared database. /nq db searches it."])
	Check(p, R.x + 16, R:Next(), TR["Say in chat when a scan finishes"], function() return qd.notify == true end,
		function(v) qd.notify = v and true or false end,
		TR["Off by default: the background scan and what it learns from your quest chains stay out of your chat. A scan you start yourself with /nq db scan always says when it's done, and /nq db status tells you where things stand."])
	Check(p, R.x, R:Next(), TR["Known quest starts on the world map"], function() return qd.worldmap end,
		function(v) qd.worldmap = v ns.QuestDB:ClearNearby() ns:SendMessage("MAP_OFFERS_UPDATED") end,
		TR["Faded markers for quests you know about that aren't on offer to you yet, with the level they open at. This is where everything your alts, your party, your guild and the shipped data know shows up."])
	Check(p, R.x, R:Next(), TR["Known quest starts on the minimap"], function() return qd.minimap end,
		function(v) qd.minimap = v ns.QuestDB:ClearNearby() ns:SendMessage("MAP_OFFERS_UPDATED") end,
		TR["The same, on the minimap, for starts within sight of you. Keeps you from walking past a quest giver your guild already told you about."])
	Check(p, R.x, R:Next(), TR["Also learn quests I can't take yet"], function() return qd.deep end,
		function(v) qd.deep = v if not v then ns.QuestDB:StopScan() end end,
		TR["A quest you can see tells the game which chain it belongs to, so NeverQuest can ask for the names and levels of the rest of that chain, including quests above your level. This is what fills the database in before you have played the zone."])
	Check(p, R.x, R:Next(), TR["Share quest starts with my party"], function() return qd.share end,
		function(v) qd.share = v end,
		TR["Party members running NeverQuest pass on the quest givers they have stood in front of, and you pass on yours. Places only, nothing about you."])
	Check(p, R.x, R:Next(), TR["Share quest starts with my guild"], function() return qd.guild end,
		function(v) qd.guild = v end,
		TR["The same, across your guild, where there are far more people at more levels. This is what fills the map in for a new character. Somewhere you have been yourself is never overwritten by someone else's report."])
	Check(p, R.x, R:Next(), TR["Hide NeverQuest's quest pins while Questie runs"], function() return db.compat.questie end,
		function(v) db.compat.questie = v ns:SendMessage("MAP_OFFERS_UPDATED") end,
		TR["Questie draws quest givers and objectives itself. Your guide, route and arrow stay either way."])
	local qdRow = R:Next(26)
	local qdExport = Button(p, TR["Export starts"], 110, function()
		local text, n = ns.QuestDB:Export()
		if n == 0 then ns.Print(TR["no quest starts with a place to export yet."]) return end
		UI:ShowIO("export", text, TR["Export quest starts"],
			ns.Lf("%d quest starts. Press Ctrl+C to copy. Quests and places only: no character or realm names.", n))
	end)
	qdExport:SetPoint("TOPLEFT", p, "TOPLEFT", R.x, qdRow)
	local qdAsk = Button(p, TR["Ask my guild"], 110, function()
		local ok, why = ns.QuestDB:Ask()
		ns.Print(ok and TR["asked your guild for quest starts."] or ns.Lf("can't ask: %s", why or "?"))
	end)
	qdAsk:SetPoint("TOPLEFT", p, "TOPLEFT", R.x + 236, qdRow)
	local qdImport = Button(p, TR["Import starts"], 110, function()
		UI:ShowIO("import", "", TR["Import quest starts"],
			TR["Paste quest start data (it begins with NQQ1~) and press Import."], function(t) return ns.QuestDB:Import(t) end)
	end)
	qdImport:SetPoint("TOPLEFT", p, "TOPLEFT", R.x + 118, qdRow)

	R:Next(10)
	Heading(p, R.x, R:Next(), TR["Chat"])
	Check(p, R.x, R:Next(), TR["Login message"], function() return not db.quietLogin end, function(v) db.quietLogin = not v end)
	Check(p, R.x, R:Next(), TR["Debug messages"], function() return db.debug end, function(v) db.debug = v end,
		TR["Prints what NeverQuest is doing (arrow targets, routes, learning). Handy when testing."])

	R:Next(10)
	Heading(p, R.x, R:Next(), TR["More settings"])
	local more = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	more:SetPoint("TOPLEFT", R.x + 4, R:Next(60))
	more:SetWidth(290)
	more:SetJustifyH("LEFT")
	more:SetText(TR["The pages under NeverQuest in this list: Guide & Routes, Tracker, Display & Maps, Spawns & Objectives, and Scale & Text."])
	local runSetup = Button(p, TR["Setup wizard"], 120, function()
		ns.Setup:Open()
	end)
	runSetup:SetPoint("TOPLEFT", R.x + 4, R:Next(30))
	local openHelp = Button(p, TR["Help"], 90, function()
		ns.Help:Open()
	end)
	openHelp:SetPoint("LEFT", runSetup, "RIGHT", 8, 0)
	FitContent(p, L, R)
	self.options = p

	---------------------------------------------------------------- Guide & Routes
	local _, g = Page("guide", TR["Guide & Routes"], TR["Guide & Routes"],
		TR["How the guide picks and orders your next steps, and what each step shows."])
	local L1, R1 = Column(16), Column(330)

	Heading(g, L1.x, L1:Next(), TR["Guide"])
	Cycle(g, L1.x, L1:Next(30), TR["Leveling style:"], ns.Profiles.STYLES, function() return ns.Profiles:Style() end,
		function(v) db.guide.style = v ns.Guide.focusKey = nil ns.Planner.dirty = true Guide() end,
		TR["Optimized 1-60: go where the XP per hour is best, from the quest data, with your plan's zones as the fallback; slow quests are left out and you're told which to drop. Zone by zone: the completionist way, every quest in a zone (gray ones too) before the next one in your plan."])
	Check(g, L1.x, L1:Next(), TR["Guide steers the arrow"], function() return db.guide.autoTrack end, function(v) db.guide.autoTrack = v Guide() end,
		TR["The arrow follows the top guide step. Your own /way waypoints always come first."])
	Check(g, L1.x, L1:Next(), TR["Include gray quests"], function() return db.guide.showGray end, function(v) db.guide.showGray = v Guide() end)
	-- (1.32.2) How far above your level the guide and the route go.
	local ABOVE = { slider = true }
	for n = 0, ns.Planner.ABOVE_MAX do ABOVE[#ABOVE + 1] = { n, "+" .. n } end
	Cycle(g, L1.x, L1:Next(30), TR["Levels above you:"], ABOVE, function() return ns.Planner.Above() end,
		function(v) db.guide.levelsAbove = v ns.Planner.dirty = true if ns.Advisor and ns.Advisor.Forget then ns.Advisor:Forget() end Guide() end,
		TR["How far above your level a quest can be and still go into the guide and the route. +3 (the default): quests up to 3 levels above you. Higher sends you to harder quests sooner, good with a group or strong gear; lower keeps you to easier ones. Quests above it wait at the bottom of the guide until you're close enough, and zones are chosen by the quests within it. The game only offers a quest once you reach the level it asks for, so this counts the quest's own level."])
	Check(g, L1.x, L1:Next(), TR["Follow my 1-60 plan"], function() return db.guide.profile end, function(v) db.guide.profile = v ns.Planner.dirty = true Guide() end,
		TR["Uses your leveling style's route for your race: quests in the zones it wants you in count for more, and the guide says when to move on. Off: no zone preference."])
	Check(g, L1.x, L1:Next(), TR["Class milestones and trainer reminders"], function() return db.guide.milestones end, function(v) db.guide.milestones = v Guide() end)
	local function Tabs() UI:LayoutTabs() UI:Refresh() end
	Check(g, L1.x, L1:Next(), TR["Class quests section"], function() return db.guide.classTab end, function(v) db.guide.classTab = v Tabs() end,
		TR["The Class tab: class quests in your log and a checklist of what your class has coming."])
	Check(g, L1.x, L1:Next(), TR["Profession quests section"], function() return db.guide.profQuests end, function(v) db.guide.profQuests = v Tabs() end,
		TR["The quests your professions wait on, in the same tab. With both sections off the tab is removed."])
	Check(g, L1.x + 16, L1:Next(), TR["Only my professions"], function() return db.guide.profMine end, function(v) db.guide.profMine = v Tabs() end,
		TR["Off lists every profession, to plan what to pick up."])
	Check(g, L1.x, L1:Next(), TR["Dungeons for my level"], function() return db.guide.dungeonTips end, function(v) db.guide.dungeonTips = v Guide() end)
	Check(g, L1.x, L1:Next(), TR["Get dungeon quests and their pre-quests first"], function() return db.guide.dungeonQuests ~= false end,
		function(v) ns.Dungeons:SetOn(v) end,
		TR["For the dungeons you tick, the route picks up their quests a couple of levels before you're ready, and the quests that have to be done first to open them. These count for a lot more than ordinary quests. Dungeon quests in your log wait for the dungeon instead of sending you to its entrance alone."])
	local dqRow = L1:Next(26)
	local dqPick = Button(g, TR["Choose dungeons..."], 150, function() ns.Dungeons:OpenPicker() end)
	dqPick:SetPoint("TOPLEFT", g, "TOPLEFT", L1.x + 16, dqRow)
	Check(g, L1.x, L1:Next(), TR["Get instance keys first"], function() return db.guide.dungeonKeys ~= false end,
		function(v) ns.Dungeons:SetKeysOn(v) if ns.DungeonsUI then ns.DungeonsUI:Refresh() end end,
		TR["The keys a quest gives (Shadowforge Key, Scepter of Celebras, Krol'dok Compound Key, Skeleton Key, Seal of Ascension): from each key's level the route picks up the quest that gives it, or the first open quest of its chain, ahead of other quests, and the guide says which quests lead to a key. Off: no key gathering and no key notes. Works with dungeon quests on or off. /nq dungeons keys switches it too."])
	Check(g, L1.x, L1:Next(), TR["Dungeon hand-ins wait for a group"], function() return ns.Dungeons:WaitOn() end,
		function(v) ns.Dungeons:SetWaitOn(v) end,
		TR["Recommended. A finished quest that is handed in inside a dungeon stays off your route and the arrow while you're alone and outside one. It comes back when you join a group or step inside. Off: the route sends you to the dungeon's entrance to hand it in."])
	Check(g, L1.x, L1:Next(), TR["Check my bank for quest items"], function() return db.guide.bankScan ~= false end,
		function(v) db.guide.bankScan = v ns.Planner.dirty = true Guide() end,
		TR["NeverQuest remembers what's in your bank each time you open it. At the bank it lists what to take for the quests in your log, and items there that start a quest. The guide notes \"in your bank: 8 Linen Cloth\" on quests that collect something you've banked, and a quest whose remaining items are all in your bank goes on the route as a trip to the nearest bank. /nq bank shows what it knows."])
	local bagValues = {}
	for _, pct in ipairs(ns.Upkeep.BAG_CHOICES) do
		bagValues[#bagValues + 1] = { pct, pct == 0 and "Off" or ns.Lf("Below %d%%", pct) }
	end
	Cycle(g, L1.x, L1:Next(30), TR["Free bag space:"], bagValues, function() return ns.Upkeep:BagSetting() end,
		function(v) ns.Upkeep:SetBagSetting(v) end,
		TR["When your free bag space drops below this share of your bags, quests holding items in them (what you've collected, and items a quest gave you) count for more on the route, and new quests that collect items count for less; with your bags all but full and items still to collect, hand-ins that free slots come first. Quest items piling up (more than 4 slots of them) counts too, even with room to spare. The guide says \"frees 3 bag slots\" on those steps. Off: bag space doesn't change the route. /nq bags shows where you stand."])
	Check(g, L1.x + 16, L1:Next(), TR["Choose zones from the quest data (follows you)"], function() return db.guide.smartZones ~= false end,
		function(v) db.guide.smartZones = v ns.Guide.focusKey = nil ns.Planner.dirty = true Guide() end,
		TR["At every level and in both styles: works from wherever you are, stays while your zone has quests for you, and picks the next zone by XP per hour from every quest you can take there (its XP, where its work is, and the trip). Your 1-60 plan breaks ties and takes over when too little is known. /nq zones lists the zones."])
	Check(g, L1.x + 16, L1:Next(), TR["Optimized: suggest quests to drop"], function() return db.guide.dropAdvice ~= false end,
		function(v) db.guide.dropAdvice = v Guide() end,
		TR["A note in the guide names quests in your log that aren't worth finishing: gray, too slow for their XP, or in a zone you've outleveled. Never finished quests, class or profession quests, your attunement or dungeon quests you're gathering. Nothing is dropped unless you confirm it."])
	Check(g, L1.x + 16, L1:Next(), TR["Zone by zone: finish every quest in a zone"], function() return db.guide.completionist ~= false end,
		function(v) db.guide.completionist = v ns.Guide.focusKey = nil ns.Planner.dirty = true Guide() end,
		TR["The completionist way: every quest in the zone goes on the route, gray ones included, nothing is left out for being slow, and the zone is done before you move on (unless you're four levels past it)."])
	Check(g, L1.x, L1:Next(), TR["Keep a list of quests I skip, drop or leave behind"], function() return db.guide.missedList ~= false end,
		function(v) db.guide.missedList = v Guide() end,
		TR["Quests tab > Missed. Right-click any quest in the guide or tracker to skip it; right-click one on the list to go back for it."])
	Check(g, L1.x, L1:Next(), TR["Tell me when to move to the next zone"], function() return db.guide.zoneAdvice end, function(v) db.guide.zoneAdvice = v Guide() end)
	Check(g, L1.x, L1:Next(), TR["Tell me when I've outleveled a zone"], function() return db.guide.outleveledTip end, function(v) db.guide.outleveledTip = v Guide() end)
	Check(g, L1.x, L1:Next(), TR["Rested XP reminder"], function() return db.guide.restedTip end, function(v) db.guide.restedTip = v Guide() end)
	Check(g, L1.x, L1:Next(), TR["Raid attunements in the guide"], function() return db.guide.attunements end, function(v) db.guide.attunements = v Guide() end,
		TR["The attunement you follow (Raids tab) adds its next step to the guide: right after your next leveling step, or first once you hit the level cap. Near the cap, a reminder offers to follow one."])
	Cycle(g, L1.x + 16, L1:Next(30), TR["Remind me from level:"], { { 45, "45" }, { 50, "50" }, { 55, "55" }, { 60, "60" } },
		function() return db.guide.attuneAt end, function(v) db.guide.attuneAt = v Guide() end)

	L1:Next(10)
	Heading(g, L1.x, L1:Next(), TR["What each step shows"])
	Check(g, L1.x, L1:Next(), TR["Quest XP"], function() return db.guide.xpInSteps end, function(v) db.guide.xpInSteps = v Guide() end)
	Check(g, L1.x, L1:Next(), TR["Route directions (\"via\")"], function() return db.guide.viaInSteps end, function(v) db.guide.viaInSteps = v Guide() end)
	Check(g, L1.x, L1:Next(), TR["Party progress"], function() return db.guide.partyInSteps end, function(v) db.guide.partyInSteps = v Guide() end)

	Heading(g, R1.x, R1:Next(), TR["Route planning"])
	Check(g, R1.x, R1:Next(), TR["Plan one short route through my quests"], function() return db.guide.planner end,
		function(v) db.guide.planner = v ns.Planner.dirty = true Guide() end,
		TR["Orders objectives, turn-ins and quest pickups to save backtracking, and leaves out quests worth too little XP for the trip. Off: nearest best-XP quest first."])
	Check(g, R1.x, R1:Next(), TR["Favor quest chains"], function() return db.guide.chains end,
		function(v) db.guide.chains = v ns.Planner.dirty = true Guide() end,
		TR["Quests that open up follow-ups are worth more, and steps show where a quest sits in its chain. Chains come from the game's quest lines and from what you've seen after turn-ins."])
	Check(g, R1.x, R1:Next(), TR["Pick up quests along the way"], function() return db.guide.planPickups end,
		function(v) db.guide.planPickups = v ns.Planner.dirty = true Guide() end)
	Check(g, R1.x, R1:Next(), TR["Plan the route by walking distance"], function() return db.guide.walk ~= false end,
		function(v) db.guide.walk = v and true or false if not ns.Paths:On() then ns.Paths:Reset() end ns.Planner.dirty = true ns:SendMessage("PATHS_READY") Guide() end,
		TR["The order of your stops, and what a quest is worth for its time, are worked out from how far the walk really is (round cliffs, water and mountains), not straight lines. Off: straight lines. The route lines have their own switch: Display & Maps > World map."])
	Check(g, R1.x, R1:Next(), TR["Learn from my XP gain and pace"], function() return db.guide.learnPace ~= false end,
		function(v) db.guide.learnPace = v ns.Planner.dirty = true if ns.Advisor then ns.Advisor:Forget() end Guide() end,
		TR["Watches how long a kill, an item and an object really take you (stops to gather or drink included) and how much XP your kills give, and plans the route with those instead of standard figures. /nq pace shows what it has learned."])
	Check(g, R1.x, R1:Next(), TR["Show where each quest will be turned in"], function() return db.guide.showPredicted end,
		function(v) db.guide.showPredicted = v Guide() end,
		TR["\"Then turn in\" steps, from where you (or another of your characters) handed the quest in or picked it up."])
	Check(g, R1.x, R1:Next(), TR["Route summary (time, XP, XP per hour)"], function() return db.guide.routeSummary end, function(v) db.guide.routeSummary = v Guide() end)
	Check(g, R1.x, R1:Next(), TR["Without route planning: nearby turn-ins first"], function() return db.guide.nearbyFirst end, function(v) db.guide.nearbyFirst = v Guide() end)
	Cycle(g, R1.x, R1:Next(30), TR["Nearby radius:"], { { 100, TR["100 yards"] }, { 200, TR["200 yards"] }, { 350, TR["350 yards"] } },
		function() return db.guide.nearbyYards end, function(v) db.guide.nearbyYards = v Guide() end)
	Cycle(g, R1.x, R1:Next(30), TR["Quest givers listed:"], { { 2, "2" }, { 4, "4" }, { 6, "6" }, { 10, "10" } },
		function() return db.guide.maxOffers end, function(v) db.guide.maxOffers = v Guide() end)

	R1:Next(10)
	Heading(g, R1.x, R1:Next(), TR["Paths"])
	Check(g, R1.x, R1:Next(), TR["Follow the game's paths"], function() return db.nav.paths end,
		function(v) db.nav.paths = v ns.Route:Invalidate() ns.Quests:RequestScan() end,
		TR["Caves, buildings, tunnels and zone exits: the arrow goes to the entrance first, with the game's directions. With the target in another zone, it leads through the ways from one zone into the next (a pass, a tunnel), and round mountains and lakes on the way."])
	Check(g, R1.x, R1:Next(), TR["Suggest flight paths for long trips"], function() return db.nav.flights end,
		function(v) db.nav.flights = v ns.Route.flight = nil ns.Route.plannedFor = nil ns.Route:Invalidate() end,
		TR["Only flight masters you've discovered, and only when flying is clearly faster."])

	R1:Next(10)
	Heading(g, R1.x, R1:Next(), TR["Exploration"])
	Cycle(g, R1.x, R1:Next(30), TR["Discover areas:"], ns.Explore.MODES, function() return ns.Explore:Mode() end,
		function(v) ns.Explore:SetMode(v) end,
		TR["Help with the Explore achievements: every area of a zone for its achievement, every zone of a continent for Explore Eastern Kingdoms and Explore Kalimdor, and both for Explore Azeroth and the Legacy challenge Explorer, on one character. On the way: an area close to your route goes into the guide and the arrow takes you through it. Every area in this zone first: the areas left where you are come before your quests, in a good walking order, and then the nearest zone with areas left. Discovering an area gives XP too. /nq explore shows what's left."])
	Check(g, R1.x + 16, R1:Next(), TR["Undiscovered areas on the maps"], function() return db.explore.pins ~= false end,
		function(v) db.explore.pins = v ns.Explore:Changed() end,
		TR["A compass on the world map for each area of the zone you haven't found, and on the minimap for those near you. Click one to point the arrow there."])
	local xb = Button(g, TR["Open the exploring window"], 190, function() if ns.ExploreUI then ns.ExploreUI:Open() end end)
	xb:SetPoint("TOPLEFT", R1.x + 4, R1:Next(30))
	Tip(xb, TR["Open the exploring window"], TR["Every zone the Explore achievements count, how many of its areas you've found, and the ones left: point the arrow at one, or have the guide explore a whole zone."])
	UI:IndexSetting(xb, TR["Open the exploring window"], TR["Every zone the Explore achievements count, how many of its areas you've found, and the ones left: point the arrow at one, or have the guide explore a whole zone."])
	FitContent(g, L1, R1)
	self.guideOptions = g

	---------------------------------------------------------------- Tracker
	local _, t = Page("tracker", TR["Tracker"], TR["Quest tracker"],
		TR["The quest list on the right side of the screen. Right-click its header for quick sorting options."])
	local Lt, Rt = Column(16), Column(330)
	local tc = db.tracker

	Heading(t, Lt.x, Lt:Next(), TR["Tracker"])
	Check(t, Lt.x, Lt:Next(), TR["Show the NeverQuest tracker"], function() return tc.shown end,
		function(v) tc.shown = v Track() ns.Tracker:ControlBlizzard() end)
	Cycle(t, Lt.x, Lt:Next(30), TR["Blizzard's quest list:"], { { "hide", TR["Hide it"] }, { "sort", TR["Sort by priority"] }, { "leave", TR["Leave it alone"] } },
		function() return tc.blizzard end, function(v) tc.blizzard = v ns.Tracker:ControlBlizzard() end,
		TR["Hide: while the NeverQuest tracker shows, your quests are untracked so Blizzard's quest list is empty. Sort: Blizzard's list stays, in NeverQuest's priority order."])
	Check(t, Lt.x + 14, Lt:Next(), TR["Also keep Blizzard's tracker frame out of sight"], function() return tc.hideFrame end,
		function(v) tc.hideFrame = v if not v then ns.Tracker:UnparkBlizzardFrame() end ns.Tracker:ControlBlizzard() end,
		TR["Without this, emptying the list isn't enough: the game shows its tracker again whenever you accept or finish a quest, so it flashes up. With it, the frame is parked out of sight while \"Hide it\" is on, and handed straight back when it isn't. Never changed during combat. Turn this off if you want Blizzard's bonus objectives or scenario text visible."])
	Cycle(t, Lt.x, Lt:Next(30), TR["Sort by:"], { { "priority", TR["Priority"] }, { "distance", TR["Distance"] }, { "level", TR["Level"] } },
		function() return tc.sort end, function(v) tc.sort = v Track() end,
		TR["Priority is the order the guide (and route planner) will do things in."])
	Check(t, Lt.x, Lt:Next(), TR["Group by zone"], function() return tc.groupByZone end, function(v) tc.groupByZone = v Track() end)
	Check(t, Lt.x, Lt:Next(), TR["Current zone first"], function() return tc.currentZoneFirst end, function(v) tc.currentZoneFirst = v Track() end)
	Check(t, Lt.x, Lt:Next(), TR["Collapse other zones"], function() return tc.collapseOther end, function(v) tc.collapseOther = v Track() end,
		TR["Only your current zone starts open. Click a zone header to open or close it."])
	Check(t, Lt.x, Lt:Next(), TR["Finished quests first"], function() return tc.finishedFirst end, function(v) tc.finishedFirst = v Track() end)
	Check(t, Lt.x, Lt:Next(), TR["Include gray quests"], function() return tc.showGray end, function(v) tc.showGray = v Track() end)
	Check(t, Lt.x, Lt:Next(), TR["Lock position"], function() return tc.locked end, function(v) tc.locked = v end)

	Heading(t, Rt.x, Rt:Next(), TR["Each quest shows"])
	Check(t, Rt.x, Rt:Next(), TR["Objectives"], function() return tc.showObjectives end, function(v) tc.showObjectives = v Track() end)
	Check(t, Rt.x, Rt:Next(), TR["Hide finished objectives"], function() return tc.hideDoneObjectives end, function(v) tc.hideDoneObjectives = v Track() end)
	Check(t, Rt.x, Rt:Next(), TR["Priority numbers"], function() return tc.showNumbers end, function(v) tc.showNumbers = v Track() end)
	Check(t, Rt.x, Rt:Next(), TR["Quest level"], function() return tc.showLevel end, function(v) tc.showLevel = v Track() end)
	Check(t, Rt.x, Rt:Next(), TR["Distance"], function() return tc.showDistance end, function(v) tc.showDistance = v Track() end)
	Check(t, Rt.x, Rt:Next(), TR["Quest chain"], function() return tc.showChains end, function(v) tc.showChains = v Track() end)
	Check(t, Rt.x, Rt:Next(), TR["Party progress"], function() return tc.showParty end, function(v) tc.showParty = v Track() end)

	Rt:Next(10)
	Heading(t, Rt.x, Rt:Next(), TR["Size"])
	Cycle(t, Rt.x, Rt:Next(30), TR["Quests shown:"], { { 10, "10" }, { 15, "15" }, { 25, "25" }, { 35, TR["All"] } },
		function() return tc.maxQuests end, function(v) tc.maxQuests = v Track() end)
	Cycle(t, Rt.x, Rt:Next(30), TR["Width:"], { { 220, TR["Narrow"] }, { 270, TR["Normal"] }, { 320, TR["Wide"] }, { 380, TR["Wider"] } },
		function() return tc.width end, function(v) tc.width = v Track() end)
	Cycle(t, Rt.x, Rt:Next(30), TR["Height limit:"], { { 320, TR["Short"] }, { 520, TR["Normal"] }, { 720, TR["Tall"] }, { 950, TR["Taller"] } },
		function() return tc.maxHeight end, function(v) tc.maxHeight = v Track() end)
	Cycle(t, Rt.x, Rt:Next(30), TR["Background:"], { { 0, TR["None"] }, { 0.25, TR["Light"] }, { 0.45, TR["Medium"] }, { 0.75, TR["Dark"] } },
		function() return tc.bgAlpha end, function(v) tc.bgAlpha = v Track() end)
	Cycle(t, Rt.x, Rt:Next(30), TR["Tracker size:"], St.SCALES, function() return tc.scale end, function(v) tc.scale = v Track() end)

	local dc = db.drops
	local function Drop() ns.Drops:Refresh() end
	Lt:Next(10)
	Heading(t, Lt.x, Lt:Next(), TR["Drops window"])
	Check(t, Lt.x, Lt:Next(), TR["Show the drops window"], function() return dc.shown end, function(v) dc.shown = v Drop() end,
		TR["A separate list of the quest items you still have to collect, how many you have, and which mobs you have seen them drop from."])
	Check(t, Lt.x, Lt:Next(), TR["Show where it drops"], function() return dc.showSource end, function(v) dc.showSource = v Drop() end,
		TR["The gray line under each item: the mobs NeverQuest has watched you get it from, and the distance to the nearest spot it knows."])
	Cycle(t, Lt.x, Lt:Next(30), TR["Sort by:"], { { "progress", TR["Closest to done"] }, { "remaining", TR["Fewest left"] }, { "distance", TR["Nearest"] } },
		function() return dc.sort end, function(v) dc.sort = v Drop() end)
	Check(t, Lt.x, Lt:Next(), TR["Lock position"], function() return dc.locked end, function(v) dc.locked = v end)
	Cycle(t, Lt.x, Lt:Next(30), TR["Width:"], { { 210, TR["Narrow"] }, { 250, TR["Normal"] }, { 300, TR["Wide"] }, { 360, TR["Wider"] } },
		function() return dc.width end, function(v) dc.width = v Drop() end)
	Cycle(t, Lt.x, Lt:Next(30), TR["Height limit:"], { { 240, TR["Short"] }, { 420, TR["Normal"] }, { 600, TR["Tall"] } },
		function() return dc.maxHeight end, function(v) dc.maxHeight = v Drop() end)
	Cycle(t, Lt.x, Lt:Next(30), TR["Background:"], { { 0, TR["None"] }, { 0.25, TR["Light"] }, { 0.45, TR["Medium"] }, { 0.75, TR["Dark"] } },
		function() return dc.bgAlpha end, function(v) dc.bgAlpha = v Drop() end)
	Cycle(t, Lt.x, Lt:Next(30), TR["Drops size:"], St.SCALES, function() return dc.scale end, function(v) dc.scale = v Drop() end)
	FitContent(t, Lt, Rt)
	self.trackerOptions = t

	---------------------------------------------------------------- Display & Maps
	local _, d = Page("display", TR["Display & Maps"], TR["Display & Maps"], TR["The XP panel, the waypoint arrow, quest buttons and map pins."])
	local L2, R2 = Column(16), Column(330)

	Heading(d, L2.x, L2:Next(), TR["Tooltips"])
	Cycle(d, L2.x, L2:Next(30), TR["Hover tooltips:"], { { "line", TR["One line"] }, { "off", TR["Off"] }, { "full", TR["Full"] } },
		function() return ns.TipMode() end, function(v) db.window.tips = v end,
		TR["What NeverQuest's own tooltips show when you hover the arrow, the guide, the tracker, pins and buttons: one line, nothing, or every detail."])

	Heading(d, L2.x, L2:Next(), TR["XP panel"])
	Check(d, L2.x, L2:Next(), TR["Show XP panel"], function() return db.hud.shown end, function(v) db.hud.shown = v ns.XP:Refresh() end)
	Check(d, L2.x, L2:Next(), TR["Rested XP line"], function() return db.hud.showRested end, function(v) db.hud.showRested = v ns.XP:Refresh() end)
	Check(d, L2.x, L2:Next(), TR["XP per hour line"], function() return db.hud.showRate end, function(v) db.hud.showRate = v ns.XP:Refresh() end)
	Check(d, L2.x, L2:Next(), TR["Quests or kills to level line"], function() return db.hud.showToLevel end, function(v) db.hud.showToLevel = v ns.XP:Refresh() end)
	Check(d, L2.x, L2:Next(), TR["Ready to turn in / session line"], function() return db.hud.showFooter end, function(v) db.hud.showFooter = v ns.XP:Refresh() end)
	Check(d, L2.x, L2:Next(), TR["Lock XP panel and arrow"], function() return db.hud.locked end, function(v) db.hud.locked, db.arrow.locked = v, v end)

	L2:Next(6)
	Heading(d, L2.x, L2:Next(), TR["Waypoint arrow"])
	Check(d, L2.x, L2:Next(), TR["Show waypoint arrow"], function() return db.arrow.shown end, function(v) db.arrow.shown = v ns.Nav:Update() end)
	Check(d, L2.x, L2:Next(), TR["Keep it visible with no waypoint"], function() return db.arrow.alwaysShow end, function(v) db.arrow.alwaysShow = v ns.Nav:Update() end)
	Check(d, L2.x, L2:Next(), TR["Coordinates line"], function() return not db.arrow.compact end, function(v) db.arrow.compact = not v ns.Nav:Update() end)
	Check(d, L2.x, L2:Next(), TR["Travel times (on foot, mounted, flights)"], function() return db.arrow.showETA end, function(v) db.arrow.showETA = v ns.Nav:Update() end,
		TR["How long it takes at your speed: on foot (and mounted, when you have a mount and it saves time), the flight on a flight leg, and the whole trip on the \"then:\" line. Flights are timed on your own flights and counted down while you fly; ~ means an estimate."])
	Check(d, L2.x, L2:Next(), TR["\"then:\" line for the final target"], function() return db.arrow.showThen end, function(v) db.arrow.showThen = v ns.Nav:Update() end)
	local pl = db.plates
	local function Plates() ns.Plates:RefreshAll() end
	Check(d, L2.x, L2:Next(), TR["Hide spots well below my level"], function() return db.spawns.levelFilter end,
		function(v) db.spawns.levelFilter = v ns.Spawns:Invalidate() ns.Pins:Refresh(true) end,
		TR["Learned spots for mobs far below you are left off the map. Anything a quest in your log points at is always shown, whatever its level."])
	Cycle(d, L2.x + 16, L2:Next(30), TR["Hide below:"], { { 5, TR["5 levels"] }, { 8, TR["8 levels"] }, { 12, TR["12 levels"] }, { 20, TR["20 levels"] } },
		function() return db.spawns.levelBand end, function(v) db.spawns.levelBand = v ns.Spawns:Invalidate() ns.Pins:Refresh(true) end)
	Check(d, L2.x, L2:Next(), TR["Quest icons on nameplates"], function() return pl.enabled end, function(v) pl.enabled = v Plates() end,
		TR["A small icon on the nameplate of every mob your quests want: a sword to kill, a bag when it drops something you need. Drawn on your screen only; these are not raid markers."])
	Check(d, L2.x + 16, L2:Next(), TR["Skull on the mob the guide sends me at"], function() return pl.skull end, function(v) pl.skull = v Plates() end)
	Check(d, L2.x + 16, L2:Next(), TR["Progress under the icon"], function() return pl.count end, function(v) pl.count = v Plates() end)
	Cycle(d, L2.x + 16, L2:Next(30), TR["Icon position:"], { { "left", TR["Left"] }, { "right", TR["Right"] }, { "top", TR["Above"] } },
		function() return pl.side end, function(v) pl.side = v Plates() end)
	Cycle(d, L2.x + 16, L2:Next(30), TR["Icon size:"], { { 0.8, TR["Small"] }, { 1, TR["Normal"] }, { 1.3, TR["Large"] }, { 1.6, TR["Larger"] } },
		function() return pl.scale end, function(v) pl.scale = v Plates() end)
	Cycle(d, L2.x, L2:Next(30), TR["Arrow size:"], { { 42, TR["Small"] }, { 54, TR["Normal"] }, { 68, TR["Large"] }, { 88, TR["Larger"] } },
		function() return db.arrow.size end, function(v) db.arrow.size = v ns.Nav:Update() end,
		TR["The arrow art is drawn at 256 pixels, so it stays sharp at every size here."])
	Check(d, L2.x, L2:Next(), TR["Sound on arrival"], function() return db.arrow.sound end, function(v) db.arrow.sound = v end)
	Check(d, L2.x, L2:Next(), TR["Point to my corpse when I die"], function() return db.arrow.corpse end,
		function(v) db.arrow.corpse = v ns.Nav.corpseCheck = nil ns.Nav:Update() end,
		TR["After you release your spirit, the arrow leads you back to your body, then returns to your route once you're alive."])
	Cycle(d, L2.x, L2:Next(30), TR["Arrival distance:"], { { 5, TR["5 yards"] }, { 10, TR["10 yards"] }, { 20, TR["20 yards"] }, { 30, TR["30 yards"] } },
		function() return db.arrow.arrival end, function(v) db.arrow.arrival = v end)

	L2:Next(6)
	Heading(d, L2.x, L2:Next(), TR["Buttons"])
	Check(d, L2.x, L2:Next(), TR["Quest item buttons"], function() return db.buttons.items end, function(v) db.buttons.items = v ns.Buttons:Update() end,
		TR["Usable quest items for your next steps. Keys: Options > Keybindings > AddOns."])
	Check(d, L2.x, L2:Next(), TR["Target button"], function() return db.buttons.target end, function(v) db.buttons.target = v ns.Buttons:Update() end,
		TR["A TARGET button on the quest item bar that targets the NPC or mob for your next step, using names learned from your quests. Off by default; its key binding (Target next NPC or mob) works even while it's hidden."])
	Check(d, L2.x, L2:Next(), TR["Lock the button bar"], function() return db.buttons.locked end, function(v) db.buttons.locked = v end)

	Heading(d, R2.x, R2:Next(), TR["Minimap"])
	Check(d, R2.x, R2:Next(), TR["NeverQuest button on the minimap"], function() return db.minimapButton.shown end,
		function(v) db.minimapButton.shown = v ns.MinimapButton:Refresh() end,
		TR["Click: open NeverQuest. Shift+click: tracker. Right-click: quick settings. Drag it around the minimap's edge."])
	Check(d, R2.x, R2:Next(), TR["Lock the minimap button"], function() return db.minimapButton.locked end, function(v) db.minimapButton.locked = v end)
	Check(d, R2.x, R2:Next(), TR["Show NeverQuest pins on the minimap"], function() return db.pins.minimap end, function(v) db.pins.minimap = v ns.Pins:Refresh(true) end)
	Check(d, R2.x, R2:Next(), TR["Objectives and turn-ins"], function() return db.pins.mmQuests end, function(v) db.pins.mmQuests = v ns.Pins:Refresh(true) end,
		TR["Turn this off if your minimap already shows quest areas."])
	Check(d, R2.x, R2:Next(), TR["Waypoints"], function() return db.pins.mmWaypoints end, function(v) db.pins.mmWaypoints = v ns.Pins:Refresh(true) end)
	Check(d, R2.x, R2:Next(), TR["Route line on the minimap"], function() return db.pins.mmLine end, function(v) db.pins.mmLine = v ns.Pins:Refresh(true) end,
		TR["Off by default. A line on the minimap from where you stand to where the arrow points: the first piece of the world map's line. Also: /nq mmline."])

	R2:Next(6)
	Heading(d, R2.x, R2:Next(), TR["World map"])
	Check(d, R2.x, R2:Next(), TR["Show waypoints on the world map"], function() return db.pins.worldmap end, function(v) db.pins.worldmap = v ns.Pins:Refresh(true) end)
	Check(d, R2.x, R2:Next(), TR["Route preview of the next guide steps"], function() return db.pins.route end, function(v) db.pins.route = v ns.Pins:Refresh(true) end,
		TR["Numbered pins for the guide's next steps."])
	Check(d, R2.x, R2:Next(), TR["Lines joining the route steps"], function() return db.pins.routeLine end, function(v) db.pins.routeLine = v ns.Pins:Refresh(true) end,
		TR["The line from where you stand through each numbered step. Off: just the numbered pins."])
	Check(d, R2.x, R2:Next(), TR["Route lines follow the walkable way"], function() return db.pins.pathLine ~= false end,
		function(v) db.pins.pathLine = v and true or false if not ns.Paths:On() then ns.Paths:Reset() end ns:SendMessage("PATHS_READY") ns.Pins:Refresh(true) end,
		TR["On the world map and the minimap, the line bends round cliffs, deep water and mountains instead of running straight over them. Off: straight lines. Cities, caves and buildings are always straight."])
	Check(d, R2.x, R2:Next(), TR["Exact lines round buildings, rocks and cliffs"], function() return db.nav.mesh ~= false end,
		function(v) db.nav.mesh = v and true or false ns:SendMessage("PATHS_READY") ns.Pins:Refresh(true) end,
		TR["Recommended. The route line and the arrow follow the exact way on foot, worked out on a fine map of the walkable ground: round buildings, fences, boulders and short cliffs, through towns and cities too. It turns the arrow at each real corner. Off: the coarser way, round hills and deep water only."])
	Check(d, R2.x, R2:Next(), TR["Include turn-ins for unfinished quests"], function() return db.pins.routeTurnins end, function(v) db.pins.routeTurnins = v ns.Pins:Refresh(true) end,
		TR["Off (default): the map route goes to objectives, finished turn-ins and pickups only. On: it also shows where each unfinished quest will be handed in."])
	Cycle(d, R2.x, R2:Next(30), TR["Line thickness:"], { { 1.5, TR["Thin"] }, { 3, TR["Normal"] }, { 5, TR["Thick"] } },
		function() return db.pins.lineWidth end, function(v) db.pins.lineWidth = v ns.Pins:Refresh(true) end)
	Cycle(d, R2.x, R2:Next(30), TR["Route length:"], { { 3, TR["3 steps"] }, { 5, TR["5 steps"] }, { 8, TR["8 steps"] }, { 12, TR["12 steps"] } },
		function() return db.pins.routeSteps end, function(v) db.pins.routeSteps = v ns.Pins:Refresh(true) end)
	Check(d, R2.x, R2:Next(), TR["Alt+click the map to add a waypoint"], function() return db.pins.altClick end, function(v) db.pins.altClick = v end)
	Check(d, R2.x, R2:Next(), TR["Follow Blizzard map pins (Ctrl+click)"], function() return db.nav.adoptMapPins end, function(v) db.nav.adoptMapPins = v end,
		TR["When you place Blizzard's own map pin, the NeverQuest arrow follows it too."])
	Check(d, R2.x, R2:Next(), TR["Coordinates on the world map"], function() return db.nav.mapCoords end, function(v) db.nav.mapCoords = v ns.Nav.ApplyMapCoords(v) end)
	Check(d, R2.x, R2:Next(), TR["In-world waypoint marker"], function() return db.nav.nativeWaypoint end,
		function(v) db.nav.nativeWaypoint = v ns.Nav.appliedKey = nil ns.Nav:Update() end,
		TR["Also shows Blizzard's navigation marker and distance in the 3D world. Needed for routes to /way waypoints."])

	R2:Next(6)
	Heading(d, R2.x, R2:Next(), TR["Quest givers"])
	local gv = db.givers
	local function Givers() ns.Pins:Refresh(true) ns.Guide:Refresh() ns.Planner.dirty = true end
	Check(d, R2.x, R2:Next(), TR["Quest givers on the world map"], function() return gv.worldmap end, function(v) gv.worldmap = v Givers() end,
		TR["\"!\" for quests you can pick up, with the quest's level in its difficulty color. Click one for a waypoint."])
	Check(d, R2.x, R2:Next(), TR["In any zone I look at, not just mine"], function() return gv.otherZones end, function(v) gv.otherZones = v Givers() end)
	Check(d, R2.x, R2:Next(), TR["Quest givers on the minimap"], function() return db.pins.mmGivers end, function(v) db.pins.mmGivers = v Givers() end)
	Check(d, R2.x, R2:Next(), TR["Show quest levels"], function() return gv.levels end, function(v) gv.levels = v Givers() end,
		TR["The quest's level beside its marker on the world map and the minimap, in its difficulty color."])
	Check(d, R2.x, R2:Next(), TR["Include gray (low level) quests"], function() return gv.gray end, function(v) gv.gray = v Givers() end,
		TR["Off: only level-appropriate quests (green, yellow and orange) show on the maps. The guide has its own gray setting."])
	Check(d, R2.x, R2:Next(), TR["Include red (too high) quests"], function() return gv.red end, function(v) gv.red = v Givers() end,
		TR["Quests five or more levels above you, on the maps. The guide and route go by Levels above you (Guide & Routes)."])
	Check(d, R2.x, R2:Next(), TR["Include daily quests"], function() return gv.dailies end, function(v) gv.dailies = v Givers() end)
	Check(d, R2.x, R2:Next(), TR["Turn-in spots on the world map"], function() return gv.turnins end, function(v) gv.turnins = v Givers() end,
		TR["\"?\" where finished quests are handed in. Blizzard's map may show these already."])
	FitContent(d, L2, R2)
	self.displayOptions = d

	---------------------------------------------------------------- Spawns & Objectives
	local _, sp = Page("spawns", TR["Spawns & Objectives"], TR["Spawns & Objectives"],
		TR["NeverQuest learns where quest mobs and objectives are while you play. You can mark spots yourself too."])
	local L3, R3 = Column(16), Column(330)
	local sc = db.spawns
	local function Redraw() ns.Spawns:Refresh() ns.Quests:RequestScan() end

	Heading(sp, L3.x, L3:Next(), TR["Learning"])
	Check(sp, L3.x, L3:Next(), TR["Learn spawns and objective spots"], function() return sc.learn end, function(v) sc.learn = v end,
		TR["Kill credit, quest loot and other objective progress are remembered where they happen."])
	Check(sp, L3.x, L3:Next(), TR["Also learn from quest mobs nearby"], function() return sc.nameplates end, function(v) sc.nameplates = v end,
		TR["Mobs tied to your quests are remembered when they come close (nameplate, target or mouseover). Works best with enemy nameplates on."])
	Check(sp, L3.x, L3:Next(), TR["Remember rares and treasures I spot"], function() return sc.rares end, function(v) sc.rares = v Redraw() end)
	Check(sp, L3.x, L3:Next(), TR["Share new spots and marks with my party"], function() return sc.share end, function(v) sc.share = v end,
		TR["Party members running NeverQuest learn your new spots and marks, and you learn theirs. Party sharing must be on too (NeverQuest page)."])

	L3:Next(10)
	Heading(sp, L3.x, L3:Next(), TR["Guide"])
	Check(sp, L3.x, L3:Next(), TR["Arrow goes to the nearest known spawn"], function() return sc.aim end, function(v) sc.aim = v Redraw() end,
		TR["Used when a known spot is closer than the game's quest area. Spots you've just been to are skipped for a few minutes, so the arrow moves on to the next one."])

	L3:Next(10)
	Heading(sp, L3.x, L3:Next(), TR["Marking spots"])
	local how = sp:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	how:SetPoint("TOPLEFT", L3.x + 4, L3:Next(70))
	how:SetWidth(290)
	how:SetJustifyH("LEFT")
	how:SetText(TR["Alt+right-click the world map, type /nq mark (your target, or a name) or /nq mapnote, or set a key under Keybindings > AddOns. Right-click a spot on the world map to forget or remove it."])

	Heading(sp, R3.x, R3:Next(), TR["Maps"])
	Check(sp, R3.x, R3:Next(), TR["Show on the world map"], function() return sc.worldmap end, function(v) sc.worldmap = v ns.Pins:Refresh(true) end)
	Check(sp, R3.x, R3:Next(), TR["Show on the minimap"], function() return sc.minimap end, function(v) sc.minimap = v ns.Pins:Refresh(true) end,
		TR["Tiny dots for where your quests' mobs, objects and item drops are, and your own marks. Other learned spots and rares stay on the world map."])
	Check(sp, R3.x, R3:Next(), TR["Include QuestieDB's spots for my quests"], function() return sc.library ~= false end, function(v) ns.Spawns:SetLibrary(v) end,
		TR["Where QuestieDB says the mobs to kill, the mobs and objects that drop your quest items, and the objects to use are, before you've learned them yourself. Not with \"Build my own\"."])
	Cycle(sp, R3.x, R3:Next(30), TR["Dot size:"], { { 0.75, TR["Tiny"] }, { 1, TR["Small"] }, { 1.4, TR["Medium"] }, { 1.8, TR["Large"] } },
		function() return sc.dotSize end, function(v) sc.dotSize = v ns.Pins:Refresh(true) end)
	Check(sp, R3.x, R3:Next(), TR["Show every known spawn, not just my quests"], function() return sc.showAll end, function(v) sc.showAll = v Redraw() end,
		TR["Spots for mobs your current quests don't need are drawn in gray."])
	Check(sp, R3.x, R3:Next(), TR["Alt+right-click the world map to mark"], function() return sc.markClick end, function(v) sc.markClick = v end)

	R3:Next(10)
	Heading(sp, R3.x, R3:Next(), TR["Your spawn data"])
	local stats = sp:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	stats:SetPoint("TOPLEFT", R3.x + 4, R3:Next(40))
	stats:SetWidth(290)
	stats:SetJustifyH("LEFT")
	local function ShowStats() stats:SetText(ns.Spawns:StatsText() .. ".") end
	sp:SetScript("OnShow", ShowStats)
	ns:RegisterMessage("SPAWNS_UPDATED", function() if sp:IsShown() then ShowStats() end end)

	-- Destructive buttons ask for a second click.
	local function ConfirmButton(parent, text, width, action, after)
		local b = Button(parent, text, width, nil)
		b:SetScript("OnClick", function(self)
			if self.armed then
				self.armed = false
				self:SetText(text)
				action()
				if after then after() end
			else
				self.armed = true
				self:SetText(TR["Click again"])
				ns.After(4, function() if self.armed then self.armed = false self:SetText(text) end end)
			end
		end)
		return b
	end
	local row = R3:Next(30)
	local exportBtn = Button(sp, TR["Export..."], 100, function() ns.slash.spawns("export") end)
	exportBtn:SetPoint("TOPLEFT", R3.x, row)
	local importBtn = Button(sp, TR["Import..."], 100, function() ns.slash.spawns("import") end)
	importBtn:SetPoint("LEFT", exportBtn, "RIGHT", 8, 0)
	row = R3:Next(30)
	local forgetBtn = ConfirmButton(sp, "Forget learned spots", 150, function() ns.Spawns:Clear("learned") end, ShowStats)
	forgetBtn:SetPoint("TOPLEFT", R3.x, row)
	local marksBtn = ConfirmButton(sp, "Remove all marks", 130, function() ns.Spawns:Clear("marks") end, ShowStats)
	marksBtn:SetPoint("LEFT", forgetBtn, "RIGHT", 8, 0)
	FitContent(sp, L3, R3)
	self.spawnOptions = sp

	---------------------------------------------------------------- Scale & Text
	local _, st = Page("style", TR["Scale & Text"], TR["Scale & Text"],
		TR["Text and size for every NeverQuest panel. Settings pages like this one keep the game's own text."])
	local L4, R4 = Column(16), Column(330)
	local sty = db.style
	local function Restyle() St:Apply() end

	Heading(st, L4.x, L4:Next(), TR["Text"])
	Cycle(st, L4.x, L4:Next(30), TR["Font:"], St.FONTS, function() return sty.font end, function(v) sty.font = v Restyle() end)
	Cycle(st, L4.x, L4:Next(30), TR["Text size:"], St.TEXT_SIZES, function() return sty.textScale end, function(v) sty.textScale = v Restyle() end,
		TR["Changes text only; panels grow to fit. Use the sizes on the right to scale whole panels."])
	Cycle(st, L4.x, L4:Next(30), TR["Outline:"], St.OUTLINES, function() return sty.outline end, function(v) sty.outline = v Restyle() end)
	Check(st, L4.x, L4:Next(), TR["Text shadow"], function() return sty.shadow end, function(v) sty.shadow = v Restyle() end)

	L4:Next(10)
	Heading(st, L4.x, L4:Next(), TR["Positions"])
	local resetBtn = ConfirmButton(st, "Reset panel positions", 170, function()
		wipe(ns.db.positions)
		ns:SendMessage("POSITIONS_RESET")
	end)
	resetBtn:SetPoint("TOPLEFT", L4.x, L4:Next(30))

	Heading(st, R4.x, R4:Next(), TR["Panel sizes"])
	Cycle(st, R4.x, R4:Next(30), TR["Main window:"], St.SCALES, function() return db.window.scale end, function(v) db.window.scale = v UI:ApplyScale() end)
	Cycle(st, R4.x, R4:Next(30), TR["Quest tracker:"], St.SCALES, function() return tc.scale end, function(v) tc.scale = v Track() end)
	Cycle(st, R4.x, R4:Next(30), TR["XP panel:"], St.SCALES, function() return db.hud.scale end, function(v) db.hud.scale = v ns.XP:Refresh() end)
	Cycle(st, R4.x, R4:Next(30), TR["Waypoint arrow:"], St.SCALES, function() return db.arrow.scale end, function(v) db.arrow.scale = v ns.Nav:Update() end)
	Cycle(st, R4.x, R4:Next(30), TR["Quest buttons:"], St.SCALES, function() return db.buttons.scale end, function(v) db.buttons.scale = v ns.Buttons:Update() end)
	Cycle(st, R4.x, R4:Next(30), TR["Minimap pins:"], { { 0.5, TR["Tiny"] }, { 0.6, TR["Small (default)"] }, { 0.8, "80%" }, { 1, "100%" }, { 1.25, "125%" }, { 1.5, "150%" } },
		function() return db.pins.mmScale end, function(v) db.pins.mmScale = v ns.Pins:Refresh(true) end)
	Cycle(st, R4.x, R4:Next(30), TR["World map pins:"], St.SCALES, function() return db.pins.wmScale end, function(v) db.pins.wmScale = v ns.Pins:Refresh(true) end)
	FitContent(st, L4, R4)
	self.styleOptions = st

	self.indexPage = nil
	self:ShowOptionsPage("general")

	---------------------------------------------------------------- The game's AddOns settings
	-- (1.31) One page there, which opens NeverQuest's own settings window.
	if Settings and Settings.RegisterCanvasLayoutCategory then
		local T = ns.Theme
		local launch = CreateFrame("Frame")
		launch.name = "NeverQuest"
		local logo = launch:CreateTexture(nil, "ARTWORK")
		logo:SetTexture(ns.LOGO)
		logo:SetSize(64, 64)
		logo:SetPoint("TOPLEFT", 20, -20)
		local title = launch:CreateFontString(nil, "ARTWORK")
		T:Title(title, true)
		title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 14, -6)
		title:SetText("NeverQuest")
		local by = launch:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
		by:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
		by:SetText(ns.Lf("NeverQuest %s  by %s", ns.version, ns.AUTHOR))
		local text = launch:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		text:SetPoint("TOPLEFT", logo, "BOTTOMLEFT", 0, -16)
		text:SetWidth(520)
		text:SetJustifyH("LEFT")
		text:SetText(TR["NeverQuest has its own settings window, with every setting in one place and a search box to find them."])
		local open = Button(launch, TR["Open NeverQuest settings"], 230, function()
			if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
			UI:OpenOptions()
		end, "primary")
		open:SetHeight(26)
		open:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -16)
		local category = Settings.RegisterCanvasLayoutCategory(launch, "NeverQuest")
		Settings.RegisterAddOnCategory(category)
		self.category, self.launcher = category, launch
	end
end

-- Opens the settings window, at a page ("general", "guide", "tracker", "display", "spawns",
-- "style") or where it was last.
function UI:OpenOptions(pageKey)
	local f = self:OptionsWindow()
	if f.search and (f.search:GetText() or "") ~= "" then f.search:SetText("") end
	self:ShowOptionsPage(pageKey or self.optKey or "general")
	f:Show()
	if f.Raise then f:Raise() end
end

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------
ns:OnInit(function()
	UI:Create()
	UI:CreateOptions()
	UI:ApplyScale()
	UI:ApplyStyle()
end)
ns:RegisterMessage("STYLE_CHANGED", function() UI:ApplyStyle() UI:Refresh() end)

for _, msg in ipairs({ "GUIDE_UPDATED", "QUESTS_UPDATED", "OFFERS_UPDATED", "RECORDER_UPDATED", "JOURNAL_UPDATED", "PARTY_UPDATED" }) do
	ns:RegisterMessage(msg, function() ns.Debounce("uirefresh", 0.1, function() UI:Refresh() end) end)
end
ns:RegisterMessage("POSITIONS_RESET", function() if UI.frame then UI.frame:RestorePosition() end end)

local function OpenTab(tab)
	return function()
		if not UI.frame then return end
		UI.frame:Show()
		UI:SetTab(tab)
	end
end
ns:AddSlash("guide", OpenTab("guide"), "/nq guide | quests | nearby | journal | guides - open a tab")
ns:AddSlash("quests", OpenTab("quests"))
ns:AddSlash("nearby", OpenTab("nearby"))
ns:AddSlash("guides", OpenTab("guides"))
ns:AddSlash("journal", OpenTab("journal"), "/nq journal - quest history and level splits")
ns:AddSlash("plan", function()
	if not UI.frame then return end
	UI.frame:Show()
	UI:SetTab("guide")
	UI:TogglePlan(true)
end, "/nq plan - your 1-60 leveling plan (browse other races and classes too)")
ns:AddSlash("style", function(rest)
	rest = (rest or ""):lower()
	if rest:match("^zone") then UI:SetStyle("zone")
	elseif rest:match("^opt") or rest:match("^fast") then UI:SetStyle("optimized")
	else UI:SetStyle(ns.Profiles:Style() == "optimized" and "zone" or "optimized") end
end, "/nq style [optimized | zone] - leveling style: optimized 1-60 zone hopping, or zone by zone")
ns:AddSlash("options", function() UI:OpenOptions() end, "/nq options - open settings")
ns:AddSlash("config", function() UI:OpenOptions() end)

-- Minimap AddOns menu (if this client has it).
function NeverQuest_OnAddonCompartmentClick()
	UI:Toggle()
end
