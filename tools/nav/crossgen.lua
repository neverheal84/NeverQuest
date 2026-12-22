-- Data/Crossings.lua's walks, measured again on the current grid. Prints the new lines.
local B = dofile("/home/claude/audit/world.lua")
local ns = B.ns
local P, C = ns.Paths, ns.Crossings
P.paused = false
ns.db.guide.walk = true
if ns.Mesh then ns.Mesh.paused = true end
local G = C.gates
local function Spot(id, zone)
	local o = (id - 1) * 7
	local function C(v) return math.min(math.max(v / 100, 0), 0.9999) end
	if G[o + 1] == zone then return C(G[o + 2]), C(G[o + 3]) end
	if G[o + 4] == zone then return C(G[o + 5]), C(G[o + 6]) end
end
local zones = {}
for z in pairs(C.walks) do zones[#zones + 1] = z end
table.sort(zones)
local out = assert(io.open(arg[1], "w"))
local changed, total, lost, gained = 0, 0, 0, 0
for _, z in ipairs(zones) do
	local ids, old = C.walks[z][1], C.walks[z][2]
	local vals, n = {}, 0
	if P:Has(z) then
		P:Reset()
		for _, id in ipairs(ids) do local x, y = Spot(id, z) if x then P:Want(z, x, y) end end
		P:Finish()
	end
	for i = 1, #ids do
		for j = i + 1, #ids do
			n = n + 1
			local ax, ay = Spot(ids[i], z)
			local bx, by = Spot(ids[j], z)
			local y = ax and bx and P:Has(z) and P:Yards(z, ax, ay, bx, by)
			-- (closer than a couple of cells the grid says nothing: the straight line)
			if not y and ax and bx and P:Has(z) then
				local d = ns.PathData[z]
				local s = math.sqrt(((ax - bx) * d.yw) ^ 2 + ((ay - by) * d.yh) ^ 2)
				if s < 90 then y = s end
			end
			local v = y and math.floor(y / 10 + 0.5) or (P:Has(z) and -1 or old[n])
			vals[n] = v
			total = total + 1
			if v ~= old[n] then changed = changed + 1 end
			if v == -1 and old[n] ~= -1 then lost = lost + 1 end
			if v ~= -1 and old[n] == -1 then gained = gained + 1 end
		end
	end
	out:write(string.format("\t\t[%d] = { { %s }, { %s } },\n", z, table.concat(ids, ", "), table.concat(vals, ", ")))
end
out:close()
print("walks", total, "changed", changed, "now no way", lost, "now a way", gained)
