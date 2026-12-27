-- For every quest hub of every zone: take the hub's quests into the log at a fitting level, stand
-- at the hub, and see what the planner makes of it. Output: one line per case.
-- env: RACE, QDB_DIR, ADDON_DIR; arg[1] dump tsv for the race, arg[2] out tsv
local B = dofile("/home/claude/audit/world.lua")
local ns, m = B.ns, B.mocks
local QUESTS, slot
for i = 1, 10 do local n, v = debug.getupvalue(m.C_QuestLog.GetInfo, i) if n == "QUESTS" then QUESTS = v end end
for i = 1, 10 do local n = debug.getupvalue(m.C_QuestLog.IsOnQuest, i) if n == "onQuest" then slot = i end end
local w ns.Library:Warm(function() w = true end) for _ = 1, 400 do if w then break end B.RunTimers(0.1) end
local P = ns.Planner
-- the race's quests
local quests = {}
local head
for line in io.lines(arg[1]) do
	local c = {}
	for f in (line .. "\t"):gmatch("([^\t]*)\t") do c[#c + 1] = f end
	if not head then head = c
	elseif #c > 10 then
		local q = {}
		for i, k in ipairs(head) do q[k] = c[i] end
		q.id, q.lvl, q.rl, q.m, q.x, q.y = tonumber(q.id), tonumber(q.lvl), tonumber(q.rl), tonumber(q.m), tonumber(q.x), tonumber(q.y)
		q.zs = tonumber(q.zs)
		local mask = tonumber(q.races) or 0
		local bit = 2 ^ (B.char.raceID - 1)
		if mask ~= 0 and math.floor(mask / bit) % 2 == 0 then q.id = nil end
		if q.id and q.lvl and q.rl and q.m and q.x and ns.PathData[q.m] and q.flags == "/0" and q.classes == "0" and (q.zs or 0) >= 0 and (q.shut or "") == "" and q.lvl >= 1 and q.lvl <= 60 then
			quests[#quests + 1] = q
		end
	end
end
-- hubs: givers within 150 yards of each other, zone by zone
local hubs = {}
table.sort(quests, function(a, b) if a.m ~= b.m then return a.m < b.m end return a.id < b.id end)
for _, q in ipairs(quests) do
	local d = ns.PathData[q.m]
	local found
	for _, h in ipairs(hubs) do
		if h.m == q.m and math.sqrt(((h.x - q.x) * d.yw) ^ 2 + ((h.y - q.y) * d.yh) ^ 2) <= 150 then found = h break end
	end
	if not found then found = { m = q.m, x = q.x, y = q.y, list = {} } hubs[#hubs + 1] = found end
	found.list[#found.list + 1] = q
end
local function Plan(noRoom)
	P.noSameTrip = noRoom
	ns.QuestDB:ForgetOpen() ns.Advisor.scores = nil
	P.plan = nil P.walking = nil
	local plan
	for _ = 1, 4 do P.dirty = true plan = P:Make() if ns.Paths.Finish then ns.Paths:Finish() end B.RunTimers(0.3) end
	return plan
end
local out = assert(io.open(arg[2], "w"))
local cases = 0
for _, h in ipairs(hubs) do
	if #h.list >= 3 then
		local rls = {}
		for _, q in ipairs(h.list) do rls[#rls + 1] = q.rl end
		table.sort(rls)
		local levels, seen = {}, {}
		for _, L in ipairs({ rls[1] + 1, rls[math.ceil(#rls / 2)] + 1, rls[#rls] + 1 }) do if not seen[L] and L <= 60 then seen[L] = true levels[#levels + 1] = L end end
		for _, L in ipairs(levels) do
			local set, ids = {}, {}
			for _, q in ipairs(h.list) do if q.rl <= L and q.lvl >= L - 4 and q.lvl <= L + 3 then ids[q.id] = true end end
			for _, q in ipairs(h.list) do
				if ids[q.id] then
					local chained = false
					for p in (q.pre or ""):gmatch("%d+") do if ids[tonumber(p)] then chained = true end end
					if not chained and #set < 12 then set[#set + 1] = q end
				end
			end
			if #set >= 3 then
				for i = #QUESTS, 1, -1 do QUESTS[i] = nil end
				QUESTS[1] = { header = true, title = "Zone" }
				local on = {}
				for _, q in ipairs(set) do
					local e = { id = q.id, title = q.title, level = q.lvl }
					if q.objs == "none" or q.objs == "?" or q.objs == "" then e.complete = true e.done, e.need = 0, 1 e.objText = "Speak"
					else e.done, e.need, e.objText, e.objType = 0, 1, "Objective: 0/1", "item" end
					QUESTS[#QUESTS + 1] = e
					on[q.id] = true
				end
				debug.setupvalue(m.C_QuestLog.IsOnQuest, slot, on)
				B.char.level = L
				B.Place(h.m, h.x, h.y)
				B.Fire("QUEST_LOG_UPDATE") B.RunTimers(1)
				local res = {}
				for pass, noRoom in ipairs({ true, false }) do
					local ok, plan = pcall(Plan, noRoom)
					if ok and plan then
						local sk = {}
						local d = ns.PathData[h.m]
						for _, b in ipairs(plan.skipped or {}) do
							if b.questID and on[b.questID] then
								-- how far its first stop is from the nearest stop of the route, or from you
								local s1 = b.stops[1]
								local near = 1e9
								if s1 and s1.m == h.m then
									near = math.sqrt(((s1.x - h.x) * d.yw) ^ 2 + ((s1.y - h.y) * d.yh) ^ 2)
									for _, s in ipairs(plan.stops) do
										if s.m == h.m then near = math.min(near, math.sqrt(((s1.x - s.x) * d.yw) ^ 2 + ((s1.y - s.y) * d.yh) ^ 2)) end
									end
								end
								sk[#sk + 1] = string.format("%d:%.0f:%.0f:%.0f:%s:%.0f:%.2f", b.questID, near, b.work or 0, b.value or 0, s1 and s1.kind or "-", math.min(b.detour or 1e9, 1e9), b.rate or 0)
							end
						end
						local mine = 0
						for _, s in ipairs(plan.stops) do local id = tonumber((s.key or ""):match(":(%d+)")) if id and on[id] and (s.kind == "objective" or (s.kind == "turnin" and (s.key or ""):find("^turnin"))) then mine = mine + 1 end end
						res[pass] = string.format("%d\t%.0f\t%.0f\t%.2f\t%d\t%s", #plan.stops, plan.seconds or 0, plan.yards or 0, plan.bar or 0, mine, table.concat(sk, " "))
					else
						res[pass] = "ERR\t\t\t\t\t" .. tostring(plan):sub(1, 120)
					end
				end
				local idl = {}
				for _, q in ipairs(set) do idl[#idl + 1] = q.id end
				out:write(string.format("%s\t%d\t%.3f\t%.3f\t%d\t%d\t%s\t%s\t%s\n", os.getenv("RACE"), h.m, h.x, h.y, L, #set, table.concat(idl, ","), res[1], res[2]))
				out:flush()
				cases = cases + 1
			end
		end
	end
end
out:close()
print("hubs", #hubs, "cases", cases)
