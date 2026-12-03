-- Bank.lua: quest items in your bank (1.28.22).
--
-- The game only shows an addon your bank while it's open, so each visit is remembered (per
-- character): what's there, and which items start a quest. From that:
--   * at the bank, a list of what to take for the quests in your log, and of items there that
--     start a quest;
--   * in the guide, "in your bank: 8 Linen Cloth" on a quest that collects something you've
--     banked;
--   * on the route, a quest whose remaining items are all in your bank is done at the nearest
--     bank instead of out in the world.
-- Where the banks are: every bank you've opened, and the bankers QuestieDB knows (read once in
-- the background, kept for that QuestieDB version).
-- Switch: Options > Guide & Routes > "Check my bank for quest items" (guide.bankScan), /nq bank.

local ADDON, ns = ...
local TR = ns.L
local B = {}
ns.Bank = B

-- The bank's containers: the main bank, its bag slots, and bank tabs on clients that have them.
-- By the game's own names where it gives them; by number (after every bag you carry, a reagent
-- bag included) where it doesn't. A bag you carry must never be read as the bank.
local function BankBags()
	local list, seen = {}, {}
	local function Add(id) if type(id) == "number" and not seen[id] then seen[id] = true list[#list + 1] = id end end
	local E = Enum and Enum.BagIndex
	Add(E and E.Bank or -1)
	local named = false
	for i = 1, 7 do
		if E and E["BankBag_" .. i] then Add(E["BankBag_" .. i]) named = true end
		if E and E["CharacterBankTab_" .. i] then Add(E["CharacterBankTab_" .. i]) end
	end
	if not named then
		local carried = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
		for i = 1, (NUM_BANKBAGSLOTS or 6) do Add(carried + i) end
	end
	return list
end
B.BankBags = BankBags
local SAME_BANK = 60   -- yards: a bank opened this close to one already known is the same bank
B.WORK = 20            -- seconds at the bank to take out what you need

function B:On()
	return not (ns.db and ns.db.guide and ns.db.guide.bankScan == false)
end

-- The item an objective line names: "Linen Cloth: 2/10", or "2/10 Linen Cloth" on clients that
-- put the count first.
function B.ItemName(text)
	local name = text:match("^(.-):%s*%d+%s*/%s*%d+") or text:match("^%d+%s*/%s*%d+%s+(.+)$")
	return name and name ~= "" and name or nil
end

local function Lower(s)
	return type(s) == "string" and not ns.IsSecret(s) and s:lower() or nil
end

---------------------------------------------------------------------------
-- What's in it
---------------------------------------------------------------------------
-- Reads the bank while it's open: { items = { [itemID] = { n, name, starts } }, at }. A read that
-- can't see the bank at all (it isn't open) changes nothing: the route only sends you to the
-- bank for what it saw there.
function B:Scan()
	if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return nil end
	if not self.open then return self:Contents() end
	local items, slots = {}, 0
	local function Bag(bag)
		local n = ns.SafeCall(C_Container.GetContainerNumSlots, bag) or 0
		slots = slots + n
		for slot = 1, n do
			local info = ns.SafeCall(C_Container.GetContainerItemInfo, bag, slot)
			local id = type(info) == "table" and ns.Num(info.itemID)
			if id then
				local it = items[id] or { n = 0 }
				it.n = it.n + (ns.Num(info.stackCount) or 1)
				if type(info.itemName) == "string" and not ns.IsSecret(info.itemName) then it.name = info.itemName end
				local qi = C_Container.GetContainerItemQuestInfo and ns.SafeCall(C_Container.GetContainerItemQuestInfo, bag, slot)
				local starts = type(qi) == "table" and ns.Num(qi.questID)
				if starts and not qi.isActive then it.starts = starts end
				items[id] = it
			end
		end
	end
	for _, bag in ipairs(BankBags()) do Bag(bag) end
	if slots == 0 then return self:Contents() end   -- (the bank isn't readable now)
	ns.char.bank = { items = items, at = time() }
	self.byName = nil
	return ns.char.bank
end

-- Your bank as of your last visit, or nil if you haven't opened it with NeverQuest running.
function B:Contents()
	local b = ns.char and ns.char.bank
	return type(b) == "table" and type(b.items) == "table" and b or nil
end

-- How many of an item (by name) your bank held at your last visit, and its item number.
function B:Count(name)
	local b = self:Contents()
	local key = Lower(name)
	if not b or not key then return 0 end
	if not self.byName then
		self.byName = {}
		for id, it in pairs(b.items) do
			local k = Lower(it.name)
			if k then
				local e = self.byName[k] or { n = 0, id = id }
				e.n = e.n + (it.n or 0)
				self.byName[k] = e
			end
		end
	end
	local e = self.byName[key]
	return e and e.n or 0, e and e.id
end

-- What your bank holds for one quest in your log: the items its unfinished objectives collect,
-- as { name, id, bank, need }, and whether the bank covers everything the quest still needs
-- (it has nothing left to do but items, and enough of each is in the bank).
function B:ForQuest(questID)
	if not self:On() or not self:Contents() then return nil, false end
	local objectives = ns.SafeCall(C_QuestLog.GetQuestObjectives, questID)
	if type(objectives) ~= "table" then return nil, false end
	local found, covers, left = nil, true, 0
	for _, o in ipairs(objectives) do
		if not o.finished then
			left = left + 1
			local name = o.type == "item" and type(o.text) == "string" and not ns.IsSecret(o.text) and B.ItemName(o.text) or nil
			local need = math.max(0, (ns.Num(o.numRequired) or 1) - (ns.Num(o.numFulfilled) or 0))
			local n, id = 0, nil
			if name then n, id = self:Count(name) end
			if n > 0 then
				found = found or {}
				found[#found + 1] = { name = name, id = id, bank = n, need = need }
				if n < need then covers = false end
			else
				covers = false
			end
		end
	end
	return found, (found ~= nil and covers and left > 0)
end

-- "8 Linen Cloth, Fathom Core": what to take for a quest.
function B:Text(found)
	local parts = {}
	for _, f in ipairs(found or {}) do
		local n = math.min(f.bank, math.max(f.need, 1))
		parts[#parts + 1] = (n > 1 and (n .. " ") or "") .. f.name
	end
	return table.concat(parts, ", ")
end

-- Items in your bank that start a quest you can still take: { { name, questID, title } }.
function B:Starters()
	local b = self:Contents()
	local out = {}
	if not b or not self:On() then return out end
	for _, it in pairs(b.items) do
		local q = it.starts
		if q and ns.SafeCall(C_QuestLog.IsQuestFlaggedCompleted, q) ~= true and not (ns.Quests and ns.Quests.byID and ns.Quests.byID[q]) then
			local title = (ns.QuestDB and ns.QuestDB:Get(q) and ns.QuestDB:Get(q).title) or nil
			out[#out + 1] = { name = it.name or ns.Lf("item %s", q), questID = q, title = title }
		end
	end
	table.sort(out, function(a, c) return (a.name or "") < (c.name or "") end)
	return out
end

-- Every quest in your log your bank can help with: { { questID, title, found, covers } }.
function B:Needs()
	local out = {}
	if not self:On() or not self:Contents() then return out end
	for _, e in ipairs(ns.Quests and ns.Quests.log or {}) do
		if not e.complete then
			local found, covers = self:ForQuest(e.questID)
			if found then out[#out + 1] = { questID = e.questID, title = e.title, found = found, covers = covers } end
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Where the banks are
---------------------------------------------------------------------------
-- Banks you've opened (account-wide), and QuestieDB's bankers friendly to you.
local function Side()
	local f = UnitFactionGroup and UnitFactionGroup("player")
	return f == "Horde" and "H" or f == "Alliance" and "A" or nil
end

function B:Remember()
	local pm, px, py = ns.Nav.GetPlayerPosition()
	if not pm then return end
	ns.db.bankSpots = ns.db.bankSpots or {}
	local side = Side()
	for _, s in ipairs(ns.db.bankSpots) do
		local d = ns.Nav.DistanceBetween(pm, px, py, s.m, s.x, s.y)
		if d and d <= SAME_BANK then s.side = s.side or side return end
	end
	table.insert(ns.db.bankSpots, { m = pm, x = px, y = py, side = side })
end

function B:Bankers()
	if self.bankers then return self.bankers end
	local L = ns.Library
	if not (L and L.Present and L:Present()) then return {} end
	local side = Side() or "?"
	local ver = ((L.Version and L:Version()) or "?") .. "/2"   -- (/2: the banker flag is read by flavor from 1.28.24)
	local saved = ns.db.bankers
	if type(saved) == "table" and saved.ver == ver and type(saved[side]) == "table" then
		self.bankers = saved[side]
		return self.bankers
	end
	if not self.finding and L.FindBankers then
		self.finding = L:FindBankers(Side(), function(spots)
			self.finding = nil
			self.bankers = spots
			ns.db.bankers = (type(ns.db.bankers) == "table" and ns.db.bankers.ver == ver) and ns.db.bankers or { ver = ver }
			ns.db.bankers[side] = spots
			if ns.Planner then ns.Planner.dirty = true end
		end) or nil
	end
	return {}
end

-- The nearest bank to you on the continent you're on, as { m, x, y, name }, or nil.
function B:Nearest()
	local pm, px, py = ns.Nav.GetPlayerPosition()
	if not pm then return nil end
	local cont = ns.Nav.GetContinentMap(pm)
	local side = Side()
	local best, bestD
	local function Try(s, name)
		if not (s and s.m) then return end
		if s.side and side and not s.side:find(side, 1, true) then return end
		if ns.EnemyCity and ns.EnemyCity(s.m) then return end
		if ns.Nav.GetContinentMap(s.m) ~= cont then return end
		local d = ns.Nav.DistanceBetween(pm, px, py, s.m, s.x, s.y)
		if d and (not bestD or d < bestD) then best, bestD = { m = s.m, x = s.x, y = s.y, name = name or s.name or "Bank" }, d end
	end
	for _, s in ipairs(ns.db.bankSpots or {}) do Try(s, "Bank") end
	for _, s in ipairs(self:Bankers()) do Try(s, s.name and ns.Lf("%s (Banker)", s.name) or TR["Banker"]) end
	return best, bestD
end

-- For the route (Planner.lua): when your bank holds everything a quest still needs, the place to
-- do it is the nearest bank. Returns the bank spot and what to take, or nil.
function B:Covers(questID)
	if not self:On() then return nil end
	local found, covers = self:ForQuest(questID)
	if not covers then return nil end
	local spot = self:Nearest()
	if not spot then return nil end
	return spot, found
end

---------------------------------------------------------------------------
-- At the bank
---------------------------------------------------------------------------
-- What to take out, said once each time you open the bank.
function B:Tell()
	local needs, starters = self:Needs(), self:Starters()
	if #needs == 0 and #starters == 0 then return end
	local Y, E = "|cffffd200", "|r"
	-- The same list isn't repeated every time you open the bank: again after 10 minutes, or
	-- when it changes. (/nq bank shows it any time.)
	local sig = {}
	for _, n in ipairs(needs) do sig[#sig + 1] = n.questID .. ":" .. self:Text(n.found) end
	for _, s in ipairs(starters) do sig[#sig + 1] = "s" .. s.questID end
	sig = table.concat(sig, "|")
	if sig == self.toldSig and GetTime() - (self.toldAt or 0) < 600 then return end
	self.toldSig, self.toldAt = sig, GetTime()
	if #needs > 0 then
		ns.Print(TR["take from your bank for your quests:"])
		for _, n in ipairs(needs) do
			DEFAULT_CHAT_FRAME:AddMessage(ns.Lf("   %s%s%s for %s%s", Y, self:Text(n.found), E, n.title or ns.Lf("quest %s", n.questID),
				n.covers and (" " .. TR["(enough to finish it)"]) or ""))
		end
	end
	for _, s in ipairs(starters) do
		ns.Print(ns.Lf("your bank has %s%s%s, which starts a quest%s.", Y, s.name, E, s.title and (": " .. s.title) or ""))
	end
end

B.open = false
local function Rescan()
	if not B.open then return end
	B:Scan()
	if ns.Planner then ns.Planner.dirty = true end
	if ns.Guide then ns.Guide:Refresh() end
end

ns:RegisterEvent("BANKFRAME_OPENED", function()
	B.open = true
	B:Remember()
	ns.After(0.3, function()
		if not B.open then return end
		B:Scan()
		if B:On() then B:Tell() end
		if ns.Planner then ns.Planner.dirty = true end
		if ns.Guide then ns.Guide:Refresh() end
	end)
end)
-- (No reading on the way out: the game may already have hidden the bank. Every change made
-- while it was open was read as it happened.)
ns:RegisterEvent("BANKFRAME_CLOSED", function()
	B.open = false
	if ns.Planner then ns.Planner.dirty = true end
end)
ns:RegisterEvent("PLAYERBANKSLOTS_CHANGED", function() ns.After(0.2, Rescan) end)
ns:RegisterEvent("BAG_UPDATE_DELAYED", function() if B.open then Rescan() end end)

-- /nq bank [on | off]
ns:AddSlash("bank", function(rest)
	rest = (rest or ""):lower()
	if rest == "off" or rest == "on" then
		ns.db.guide.bankScan = (rest == "on")
		ns.Print(rest == "on" and TR["checking your bank for quest items."] or TR["your bank no longer counts for quests."])
		if ns.Planner then ns.Planner.dirty = true end
		if ns.Guide then ns.Guide:Refresh() end
		return
	end
	if not B:On() then
		ns.Print(TR["checking your bank for quest items is off (/nq bank on)."])
		return
	end
	local b = B:Contents()
	if not b then
		ns.Print(TR["open your bank once and NeverQuest will remember what's in it for your quests."])
		return
	end
	local needs, starters = B:Needs(), B:Starters()
	local ago = time() - (b.at or time())
	ns.Print(ns.Lf("your bank as of %s ago:", ns.Duration(math.max(0, ago))))
	if #needs == 0 and #starters == 0 then
		DEFAULT_CHAT_FRAME:AddMessage("   nothing in it for the quests in your log.")
	end
	for _, n in ipairs(needs) do
		DEFAULT_CHAT_FRAME:AddMessage(ns.Lf("   %s for %s%s", B:Text(n.found), n.title or ns.Lf("quest %s", n.questID), n.covers and (" " .. TR["(enough to finish it)"]) or ""))
	end
	for _, s in ipairs(starters) do
		DEFAULT_CHAT_FRAME:AddMessage(ns.Lf("   %s starts a quest%s", s.name, s.title and (": " .. s.title) or ""))
	end
	local spot, d = B:Nearest()
	if spot and d then DEFAULT_CHAT_FRAME:AddMessage(ns.Lf("   nearest bank: %s, %s away", spot.name, ns.Yards(d))) end
end, "/nq bank [on | off] - quest items in your bank (as of your last visit), and whether the route uses them")
