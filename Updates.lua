-- NeverQuest Updates: tells you in chat when a newer NeverQuest is out.
--
-- The game gives addons no way to look anything up on the internet, so copies of NeverQuest tell
-- each other which version they are, on the "NeverQuest" addon channel (Party.lua's), as "V" and
-- the version ("V1.28.30"). Yours says it to your guild a little after you log in and to your
-- group when you join one, and answers anyone whose copy is older, so the news spreads from
-- whoever updated first. When someone's copy is newer than yours, chat says so, once a session,
-- and again at each login until you've updated.
--
-- An answer waits a random moment and isn't sent if someone else on that channel says the same
-- version or a newer one first, so a guild full of NeverQuest doesn't all answer one login. A
-- version that can't be real (two or more minor versions ahead, a major version past the next)
-- isn't believed. Older copies of NeverQuest ignore the message.
--
-- Switch: Options > NeverQuest > General > "Tell me when a newer NeverQuest is out", or
-- /nq updates on|off (off: yours neither says its version nor listens).

local ADDON, ns = ...
local TR = ns.L
local U = {}
ns.Updates = U

local PREFIX = "NeverQuest"           -- the same addon channel as Party.lua
local LOGIN_DELAY = 20                -- seconds after logging in before telling your guild and group
local GAP = 60                        -- seconds between saying it on the same channel again
local ANSWER_MIN, ANSWER_MAX = 3, 15  -- an answer waits this long, at random
local CHANNELS = { GUILD = true, PARTY = true, RAID = true, INSTANCE_CHAT = true }

local lastSent = {}   -- [channel] = GetTime() of the last time this copy said its version there
local pending = {}    -- [channel] = the answer waiting to go there
local told            -- the newest version chat has mentioned this session

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
	C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
end

function U:On() return ns.db and ns.db.updates and ns.db.updates.enabled ~= false end

-- "1.28.28" -> { 1, 28, 28 }; nil for anything that isn't a version.
function U.Parse(v)
	if type(v) ~= "string" or #v > 16 or not v:match("^%d+%.%d+[%.%d]*$") then return nil end
	local t = {}
	for n in v:gmatch("%d+") do t[#t + 1] = tonumber(n) end
	if #t > 4 then return nil end
	return t
end

-- Whether version a is newer than version b.
function U.Newer(a, b)
	local x, y = U.Parse(a), U.Parse(b)
	if not x or not y then return false end
	for i = 1, math.max(#x, #y) do
		local p, q = x[i] or 0, y[i] or 0
		if p ~= q then return p > q end
	end
	return false
end

-- A version someone could be running: the same major version at most one minor version ahead,
-- or the next major version's first. Anything else is a mistake or a joke.
local function Plausible(v)
	local x, y = U.Parse(v), U.Parse(ns.version)
	if not x or not y then return false end
	if x[1] == y[1] then return x[2] <= y[2] + 1 end
	return x[1] == y[1] + 1 and x[2] == 0
end

local function Send(channel)
	if not U:On() or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
	local now = GetTime()
	if lastSent[channel] and now - lastSent[channel] < GAP then return false end
	local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, "V" .. ns.version, channel)
	-- (current clients answer 0 for sent; older ones true or nothing)
	if ok and (result == nil or result == true or result == 0) then
		lastSent[channel] = now
		return true
	end
	return false
end

local function GroupChannel()
	if IsInRaid and IsInRaid() then return "RAID" end
	if IsInGroup and IsInGroup() then return "PARTY" end
end

-- Says this copy's version to your guild and your group.
function U:Announce()
	if not self:On() then return end
	if IsInGuild and IsInGuild() then Send("GUILD") end
	local g = GroupChannel()
	if g then Send(g) end
end

local function Note(v)
	ns.Print(ns.Lf("a newer version is out: %s (you have %s). Update it from CurseForge or the CurseForge app, then restart the game.", v, ns.version))
end

-- Someone's copy is newer: remember it, and say so once a session (again for a still newer one).
function U:Found(v)
	local db = ns.db.updates
	if not db.newest or U.Newer(v, db.newest) then db.newest = v end
	if told and not U.Newer(v, told) then return end
	told = v
	Note(v)
end

-- Someone's copy is older: answer on that channel after a random moment, unless someone else
-- does first.
function U:Answer(channel)
	if pending[channel] then return end
	if lastSent[channel] and GetTime() - lastSent[channel] < GAP then return end
	local mine = {}
	pending[channel] = mine
	ns.After(ANSWER_MIN + math.random() * (ANSWER_MAX - ANSWER_MIN), function()
		if pending[channel] == mine then
			pending[channel] = nil
			Send(channel)
		end
	end)
end

ns:RegisterEvent("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
	if prefix ~= PREFIX or not ns.ready or not U:On() then return end
	if type(text) ~= "string" or ns.IsSecret(text) or text:sub(1, 1) ~= "V" or not CHANNELS[channel] then return end
	if type(sender) ~= "string" or ns.IsSecret(sender) then return end
	if Ambiguate(sender, "short") == ns.SafeName("player") then return end
	local v = text:sub(2)
	if not U.Parse(v) then return end
	if U.Newer(v, ns.version) then
		if Plausible(v) then U:Found(v) end
		pending[channel] = nil        -- they've heard something at least as new as ours
	elseif U.Newer(ns.version, v) then
		U:Answer(channel)
	else
		pending[channel] = nil        -- someone else has said our version there
	end
end)

ns:RegisterEvent("PLAYER_ENTERING_WORLD", function(_, isLogin, isReload)
	if not (isLogin or isReload) or not ns.db then return end
	local db = ns.db.updates
	-- Updated since a newer version was seen: forget it. Not yet: say so again.
	if db.newest and not U.Newer(db.newest, ns.version) then db.newest = nil end
	if db.newest and U:On() and Plausible(db.newest) then
		ns.After(8, function()
			if not told or U.Newer(db.newest, told) then told = db.newest Note(db.newest) end
		end)
	end
	ns.After(LOGIN_DELAY, function() U:Announce() end)
end)

-- Joining a group: tell it (and anyone in it on an older copy hears back from the rest).
ns:RegisterEvent("GROUP_ROSTER_UPDATE", function()
	if not ns.ready or not U:On() then return end
	ns.Debounce("updatesgroup", 5, function()
		local g = GroupChannel()
		if g then Send(g) end
	end)
end)

-- (tests)
function U:Reset() wipe(lastSent) wipe(pending) told = nil end

ns:AddSlash("updates", function(arg)
	local v = (arg or ""):lower():match("^(%S*)")
	local db = ns.db.updates
	if v == "on" or v == "off" then
		db.enabled = v == "on"
		if db.enabled then U:Announce() end
	elseif v ~= "" then
		ns.Print(TR["/nq updates [on|off]"])
		return
	end
	ns.Print(ns.Lf("update notes: %s. Newest version seen: %s (you have %s).", U:On() and TR["on"] or TR["off"], db.newest or ns.version, ns.version))
end, "/nq updates [on|off] - tell me in chat when someone in my guild or group has a newer NeverQuest")
