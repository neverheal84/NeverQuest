-- NeverQuest Mesh: the exact way on foot, round buildings, rocks, cliffs and water.
--
-- Paths.lua knows the ground in squares about 33 yards across, which is right for what the route
-- planner asks (how far is every stop from every other, dozens at a time) but too coarse to draw
-- a line you can actually walk: a building, a boulder or a short cliff between two squares isn't
-- there for it. This is the fine map: the walkable ground of the whole world as polygons (a
-- navigation mesh), made from the game's own terrain, buildings and objects by NeverQuest's tools
-- (tools/nav: the terrain and collision are read from the game's files, the polygons are made
-- with Recast, github.com/recastnavigation/recastnavigation, zlib licence). Only the polygons are
-- shipped, in the Nav folder (plain packed data, read at login; a tile is unpacked when first walked).
--
-- What it holds: per map tile (533 yards square, the game's own tiles) the polygons you can stand
-- on (slopes up to 50 degrees, steps up to 1.25 yards, 2 yards of headroom, half a yard clear of
-- walls), each with what it is (ground, water to swim, lava, a building's or object's floor),
-- which polygons it touches, and which connected piece of the world it belongs to.
--
-- What it does: the cheapest way between two points over those polygons (A* over the polygons,
-- then pulled tight through the gaps between them, so it turns exactly at the corners of
-- things), a little each frame so the game never stutters. Paths:Route hands these out in place
-- of its own coarser corners as soon as one is ready; until then, and wherever there's no mesh
-- (inside dungeons, places only a lift or a jump down reaches), the coarse way is used as before.

local ADDON, ns = ...
local TR = ns.L
local M = {}
ns.Mesh = M

local floor, sqrt, huge, max, min, abs = math.floor, math.sqrt, math.huge, math.max, math.min, math.abs
local byte = string.byte

local TILE = 1600 / 3            -- yards a tile
local CS = TILE / 1024           -- yards a unit of the packed corners
local BUCKETS = 16               -- a tile's polygons are sorted into 16 x 16 squares to find the one under a point
local BW = TILE / BUCKETS
local RATE = { [1] = 1, [2] = 1.48, [3] = 3, [4] = 1 }   -- ground, swimming, lava, a floor of something built
local SNAP = 20                  -- yards a point may be moved to reach the mesh
local SNAP_PIECE = 12            -- yards an end may be moved to reach the piece of the world the other end is on
local MAX_TILES = 40             -- tiles kept unpacked
local MAX_NODES = 60000          -- polygons a search may open before it gives up
local KEEP_WAYS = 48             -- ways kept
local NEAR_WAY = 15              -- yards from a kept way within which it's still yours
local STALE_WAY = 60             -- further than this from it, it's dropped while a new one is found
local SAME_WAY = 6               -- yards another kept way has to be nearer before you're moved onto it
local JUMP_COST = 4               -- yards a jump down counts for on top of its length (you slow to line it up)
-- Maps that lie under other ground: a spot on one is on the lower floor (Undercity, under the Ruins of Lordaeron).
local UNDER = { [1458] = true }
local OPP = { [0] = 2, [1] = 3, [2] = 0, [3] = 1 }

M.RATE = RATE

---------------------------------------------------------------------------
-- The data
---------------------------------------------------------------------------
local function Source(cont)
	local d = _G.NeverQuestNav
	return d and d[cont] or nil
end

function M:Loaded() return _G.NeverQuestNav ~= nil end

function M:Load() return _G.NeverQuestNav ~= nil end

function M:On()
	return not self.paused and ns.db and ns.db.nav and ns.db.nav.mesh ~= false and self:Load()
end

local function Inflate(s)
	local f = C_EncodingUtil and C_EncodingUtil.DecompressString
	local how = Enum and Enum.CompressionMethod and Enum.CompressionMethod.Zlib
	if not (f and how) then return nil end
	local ok, out = pcall(f, s, how)
	if ok and type(out) == "string" then return out end
	return nil
end

local tiles, tileCount, stamp = {}, 0, 0    -- [cont * 4096 + key] = tile or false

local function U16(s, i) local a, b = byte(s, i, i + 1) return a + b * 256 end

-- One tile, unpacked: corners in world yards, and for each polygon where its corners and
-- neighbours start in the two long lists.
local function Unpack(cont, key)
	local src = Source(cont)
	local packed = src and src[key]
	if not packed then return false end
	local s = Inflate(packed)
	if not s or #s < 4 then return false end
	local nv, np = U16(s, 1), U16(s, 3)
	local tx = floor(key / 64)
	local ty = key - tx * 64
	local X0, Y0 = (31 - ty) * TILE, (31 - tx) * TILE
	local vx, vy, vh = {}, {}, {}
	local p = 5
	for i = 1, nv do vy[i] = Y0 + U16(s, p + 2 * i - 2) * CS end
	p = p + 2 * nv
	for i = 1, nv do vx[i] = X0 + U16(s, p + 2 * i - 2) * CS end
	p = p + 2 * nv
	for i = 1, nv do vh[i] = U16(s, p + 2 * i - 2) / 8 - 1000 end
	p = p + 2 * nv
	local first, area, comp, group = {}, {}, {}, {}
	local at = 1
	for i = 1, np do
		first[i] = at
		at = at + byte(s, p + i - 1)
	end
	first[np + 1] = at
	p = p + np
	for i = 1, np do area[i] = byte(s, p + i - 1) end
	p = p + np
	-- comp: the piece of the world you can walk all over (1 = the biggest); group: the pieces
	-- that jumps down join, which is as far as a way can go (1.35.0: one number did for both,
	-- so a rock's top you can only jump off looked like ground you could walk up to)
	for i = 1, np do comp[i] = U16(s, p + 2 * i - 2) end
	p = p + 2 * np
	for i = 1, np do group[i] = U16(s, p + 2 * i - 2) end
	p = p + 2 * np
	local total = at - 1
	local pv, pn = {}, {}
	for i = 1, total do pv[i] = U16(s, p + 2 * i - 2) + 1 end
	p = p + 2 * total
	for i = 1, total do
		local e = U16(s, p + 2 * i - 2)
		-- a neighbour in this tile (1-based), 0 for none, -1 .. -4 for the tile across side 0 .. 3
		pn[i] = e == 65535 and 0 or (e >= 32768 and -(e - 32768) - 1 or e + 1)
	end
	-- jumps down: from a polygon's rim to walkable ground up to 13 yards below, one way
	p = p + 2 * total
	local drops
	if p + 1 <= #s then
		local nd = U16(s, p)
		p = p + 2
		for _ = 1, nd do
			local from = U16(s, p) + 1
			drops = drops or {}
			local l = drops[from]
			if not l then l = {} drops[from] = l end
			-- { polygon landed on, where you step off (X, Y), where you land (X, Y), yards down }
			l[#l + 1] = { U16(s, p + 2) + 1, X0 + U16(s, p + 6) * CS / 2, Y0 + U16(s, p + 4) * CS / 2,
				X0 + U16(s, p + 10) * CS / 2, Y0 + U16(s, p + 8) * CS / 2, byte(s, p + 12) }
			p = p + 13
		end
	end
	-- which polygons touch each square of the tile
	local grid = {}
	for i = 1, np do
		local x0, x1, y0, y1 = huge, -huge, huge, -huge
		for k = first[i], first[i + 1] - 1 do
			local v = pv[k]
			local x, y = vx[v], vy[v]
			if x < x0 then x0 = x end if x > x1 then x1 = x end
			if y < y0 then y0 = y end if y > y1 then y1 = y end
		end
		local bx0, bx1 = max(0, floor((x0 - X0) / BW)), min(BUCKETS - 1, floor((x1 - X0) / BW))
		local by0, by1 = max(0, floor((y0 - Y0) / BW)), min(BUCKETS - 1, floor((y1 - Y0) / BW))
		for bx = bx0, bx1 do
			for by = by0, by1 do
				local b = bx * BUCKETS + by
				local l = grid[b]
				if not l then l = {} grid[b] = l end
				l[#l + 1] = i
			end
		end
	end
	return { cont = cont, key = key, tx = tx, ty = ty, X0 = X0, Y0 = Y0, np = np, vx = vx, vy = vy, vh = vh,
		first = first, area = area, comp = comp, group = group, pv = pv, pn = pn, grid = grid, drops = drops, base = (cont * 4096 + key) * 65536 }
end

local function Tile(cont, key)
	local id = cont * 4096 + key
	local t = tiles[id]
	if t == nil then
		if tileCount >= MAX_TILES then
			-- the one used longest ago goes
			local oldId, old
			for k, v in pairs(tiles) do
				if v and (not old or v.used < old.used) then oldId, old = k, v end
			end
			if oldId then tiles[oldId] = nil tileCount = tileCount - 1 end
		end
		t = Unpack(cont, key)
		tiles[id] = t
		if t then tileCount = tileCount + 1 end
	end
	if t then stamp = stamp + 1 t.used = stamp end
	return t
end

local function KeyOf(X, Y)
	local tx, ty = floor(32 - Y / TILE), floor(32 - X / TILE)
	if tx < 0 or tx > 63 or ty < 0 or ty > 63 then return nil end
	return tx * 64 + ty
end

function M:Reset() tiles, tileCount = {}, 0 self.ways, self.queue, self.job = {}, {}, nil end

---------------------------------------------------------------------------
-- The polygon under (or nearest) a point
---------------------------------------------------------------------------
local function Inside(t, i, X, Y)
	local pv, vx, vy = t.pv, t.vx, t.vy
	local a, b = t.first[i], t.first[i + 1] - 1
	local sign = 0
	local px, py = vx[pv[b]], vy[pv[b]]
	for k = a, b do
		local qx, qy = vx[pv[k]], vy[pv[k]]
		local c = (qx - px) * (Y - py) - (qy - py) * (X - px)
		if c > 1e-7 then
			if sign < 0 then return false end
			sign = 1
		elseif c < -1e-7 then
			if sign > 0 then return false end
			sign = -1
		end
		px, py = qx, qy
	end
	return true
end

-- The nearest point of a polygon's rim to a point, and how far it is.
local function RimPoint(t, i, X, Y)
	local pv, vx, vy = t.pv, t.vx, t.vy
	local a, b = t.first[i], t.first[i + 1] - 1
	local best, bx, by = huge, X, Y
	local px, py = vx[pv[b]], vy[pv[b]]
	for k = a, b do
		local qx, qy = vx[pv[k]], vy[pv[k]]
		local dx, dy = qx - px, qy - py
		local len = dx * dx + dy * dy
		local u = len > 0 and ((X - px) * dx + (Y - py) * dy) / len or 0
		if u < 0 then u = 0 elseif u > 1 then u = 1 end
		local cx, cy = px + u * dx, py + u * dy
		local d = (cx - X) * (cx - X) + (cy - Y) * (cy - Y)
		if d < best then best, bx, by = d, cx, cy end
		px, py = qx, qy
	end
	return sqrt(best), bx, by
end

local function Height(t, i)
	local sum, n = 0, 0
	for k = t.first[i], t.first[i + 1] - 1 do sum, n = sum + t.vh[t.pv[k]], n + 1 end
	return sum / n
end

-- tile, polygon, and the point itself or the nearest one on the mesh. Where floors lie over
-- each other the game doesn't say which you're on (addons get no height): open ground or water
-- is taken before a floor of something built, then the higher one. wantComp: only that piece
-- of the world (the goal's), so a start under a bridge finds the side that leads there.
-- Every polygon under a point, one for each floor there: { { area, comp, group, height }, ... }.
function M:Under(cont, X, Y)
	local key = KeyOf(X, Y)
	local t = key and Tile(cont, key)
	local out = {}
	if t then
		local l = t.grid[min(BUCKETS - 1, max(0, floor((X - t.X0) / BW))) * BUCKETS + min(BUCKETS - 1, max(0, floor((Y - t.Y0) / BW)))]
		for n = 1, l and #l or 0 do
			local i = l[n]
			if Inside(t, i, X, Y) then out[#out + 1] = { t.area[i], t.comp[i], t.group[i], Height(t, i) } end
		end
	end
	return out
end

function M:Find(cont, X, Y, wantComp, wantGroup, low)
	local key = KeyOf(X, Y)
	local t = key and Tile(cont, key)
	local best, bestScore
	if t then
		local l = t.grid[min(BUCKETS - 1, max(0, floor((X - t.X0) / BW))) * BUCKETS + min(BUCKETS - 1, max(0, floor((Y - t.Y0) / BW)))]
		for n = 1, l and #l or 0 do
			local i = l[n]
			if (not wantComp or t.comp[i] == wantComp) and (not wantGroup or t.group[i] == wantGroup) and Inside(t, i, X, Y) then
				-- (1.35.1) Which floor, where there are several: the main walkable world before a piece
				-- cut off from it (the ground a city's floor was laid over, a roof), then open ground
				-- before something built, then the higher. On a map that lies under other ground
				-- (low: Undercity, under the ruins) the lower floor instead. Before, open ground came
				-- first: in Orgrimmar that was the buried ground under the streets, and in Undercity
				-- the ruins' courtyard overhead, so a way there ran out through the sewers and back.
				local score = -(t.group[i] * 1000 + min(t.comp[i], 999)) * 1e7 + ((t.area[i] == 4) == (low and true or false) and 1e6 or 0) + (low and -Height(t, i) or Height(t, i))
				if not bestScore or score > bestScore then best, bestScore = i, score end
			end
		end
		if best then return t, best, X, Y end
	end
	-- Not on it: the nearest polygon within SNAP yards, this tile's and its neighbours'.
	local bt, bi, bd, bx, by, bw
	local tried = {}
	for dx = -1, 1 do
		for dy = -1, 1 do
			local k = KeyOf(X + dx * SNAP, Y + dy * SNAP)
			local tt = k and not tried[k] and Tile(cont, k)
			if k then tried[k] = true end
			if tt then
				local b0x, b1x = max(0, floor((X - SNAP - tt.X0) / BW)), min(BUCKETS - 1, floor((X + SNAP - tt.X0) / BW))
				local b0y, b1y = max(0, floor((Y - SNAP - tt.Y0) / BW)), min(BUCKETS - 1, floor((Y + SNAP - tt.Y0) / BW))
				local seen = {}
				for gx = b0x, b1x do
					for gy = b0y, b1y do
						local l = tt.grid[gx * BUCKETS + gy]
						for n = 1, l and #l or 0 do
							local i = l[n]
							if not seen[i] and (not wantComp or tt.comp[i] == wantComp) and (not wantGroup or tt.group[i] == wantGroup) then
								seen[i] = true
								local d, cx, cy = RimPoint(tt, i, X, Y)
								-- (a piece off the main world has to be clearly nearer to be the one meant)
								local w = d + (tt.group[i] ~= 1 and 5 or 0) + (tt.comp[i] ~= 1 and 3 or 0)
								if d <= SNAP and (not bw or w < bw) then bt, bi, bd, bx, by, bw = tt, i, d, cx, cy, w end
							end
						end
					end
				end
			end
		end
	end
	if bt then
		-- (a hair inside, so the point is in the polygon and not on its rim)
		local cx, cy, n = 0, 0, 0
		for k = bt.first[bi], bt.first[bi + 1] - 1 do cx, cy, n = cx + bt.vx[bt.pv[k]], cy + bt.vy[bt.pv[k]], n + 1 end
		cx, cy = cx / n, cy / n
		local dx, dy = cx - bx, cy - by
		local len = sqrt(dx * dx + dy * dy)
		if len > 0.2 then bx, by = bx + dx / len * 0.1, by + dy / len * 0.1 end
		return bt, bi, bx, by, bd
	end
	return nil
end

---------------------------------------------------------------------------
-- Across a tile's edge
---------------------------------------------------------------------------
-- A tile's rim edges on one side: { lo, hi (along the side), height at lo, at hi, polygon, edge }.
local function Rim(t, side)
	t.rim = t.rim or {}
	local r = t.rim[side]
	if r then return r end
	r = {}
	local alongX = side == 0 or side == 2
	local pv, pn, first = t.pv, t.pn, t.first
	local along = alongX and t.vx or t.vy
	for i = 1, t.np do
		local a, b = first[i], first[i + 1] - 1
		for k = a, b do
			if pn[k] == -side - 1 then
				local v1, v2 = pv[k], pv[k == b and a or k + 1]
				local lo, hi, hlo, hhi = along[v1], along[v2], t.vh[v1], t.vh[v2]
				if lo > hi then lo, hi, hlo, hhi = hi, lo, hhi, hlo end
				r[#r + 1] = { lo, hi, hlo, hhi, i, k }
			end
		end
	end
	t.rim[side] = r
	return r
end

local function HeightAt(e, x)
	if e[2] <= e[1] then return e[3] end
	return e[3] + (e[4] - e[3]) * (x - e[1]) / (e[2] - e[1])
end

-- What lies across edge k of polygon i on the tile's rim: a list of { tile, polygon, lo, hi }.
local function Across(t, i, k, side)
	t.links = t.links or {}
	local l = t.links[k]
	if l then return l end
	l = {}
	local tx, ty = t.tx, t.ty
	if side == 0 then tx = tx + 1 elseif side == 2 then tx = tx - 1 elseif side == 1 then ty = ty - 1 else ty = ty + 1 end
	local other = tx >= 0 and tx < 64 and ty >= 0 and ty < 64 and Tile(t.cont, tx * 64 + ty)
	if other then
		local mine
		for _, e in ipairs(Rim(t, side)) do if e[6] == k then mine = e break end end
		if mine then
			for _, e in ipairs(Rim(other, OPP[side])) do
				local lo, hi = max(mine[1], e[1]), min(mine[2], e[2])
				if hi - lo > 0.25 then
					local mid = (lo + hi) / 2
					if abs(HeightAt(mine, mid) - HeightAt(e, mid)) < 2.5 then l[#l + 1] = { other, e[5], lo, hi } end
				end
			end
		end
	end
	t.links[k] = l
	return l
end

---------------------------------------------------------------------------
-- The search
---------------------------------------------------------------------------
local function Push(heap, n, id, f)
	n = n + 1
	local i = n
	while i > 1 do
		local p = floor(i / 2)
		if heap[p * 2] <= f then break end
		heap[i * 2 - 1], heap[i * 2] = heap[p * 2 - 1], heap[p * 2]
		i = p
	end
	heap[i * 2 - 1], heap[i * 2] = id, f
	return n
end

local function Pop(heap, n)
	local id, f = heap[1], heap[2]
	local lid, lf = heap[n * 2 - 1], heap[n * 2]
	n = n - 1
	local i = 1
	while true do
		local c = i * 2
		if c > n then break end
		if c < n and heap[c * 2 + 2] < heap[c * 2] then c = c + 1 end
		if heap[c * 2] >= lf then break end
		heap[i * 2 - 1], heap[i * 2] = heap[c * 2 - 1], heap[c * 2]
		i = c
	end
	heap[i * 2 - 1], heap[i * 2] = lid, lf
	return id, f, n
end

-- Where a walk from (ex, ey) toward the goal crosses the gap (ax, ay)-(bx, by): on the straight
-- line when that goes through it, else the nearer end, a little in from the corner.
local function Through(ex, ey, gx, gy, ax, ay, bx, by)
	local dx, dy = bx - ax, by - ay
	local den = (gx - ex) * dy - (gy - ey) * dx
	local u
	if abs(den) > 1e-9 then
		u = ((ax - ex) * (gy - ey) - (ay - ey) * (gx - ex)) / den
	else
		u = 0.5
	end
	local len = sqrt(dx * dx + dy * dy)
	local inset = len > 0 and min(0.45, 0.3 / len) or 0
	if u < inset then u = inset elseif u > 1 - inset then u = 1 - inset end
	return ax + u * dx, ay + u * dy
end

local function NewJob(cont, sx, sy, gx, gy, low)
	return { low = low, cont = cont, sx = sx, sy = sy, gx = gx, gy = gy, state = "new", jumps = not (ns.db and ns.db.nav and ns.db.nav.jumps == false) }
end

-- Does up to `budget` polygons of a job's search. True when it's finished (job.state: "done" with
-- job.pts and job.cost, or "noway").
local function Step(job, budget)
	if job.state == "new" then
		-- Each end on the mesh; when they land on pieces that don't join (a floor above or below,
		-- a rock's top), the other end's piece is looked for close by before giving up.
		local gt, gp, gx, gy = M:Find(job.cont, job.gx, job.gy, nil, nil, job.low)
		local st, sp, sx, sy = M:Find(job.cont, job.sx, job.sy, nil, nil, job.low)
		if not gt or not st then job.state = "noway" return true end
		if gt.comp[gp] ~= st.comp[sp] then
			local t2, p2, x2, y2, d2 = M:Find(job.cont, job.gx, job.gy, st.comp[sp], nil, job.low)
			if t2 and (d2 or 0) <= SNAP_PIECE then
				gt, gp, gx, gy = t2, p2, x2, y2
			else
				t2, p2, x2, y2, d2 = M:Find(job.cont, job.sx, job.sy, gt.comp[gp], nil, job.low)
				if t2 and (d2 or 0) <= SNAP_PIECE then st, sp, sx, sy = t2, p2, x2, y2
				-- two pieces with no walk between them: only a jump down can join them
				elseif not job.jumps then job.state = "noway" return true
				elseif gt.group[gp] ~= st.group[sp] then
					-- not even a jump joins them: an end may still be moved to the other's group
					t2, p2, x2, y2, d2 = M:Find(job.cont, job.gx, job.gy, nil, st.group[sp], job.low)
					if t2 and (d2 or 0) <= SNAP_PIECE then
						gt, gp, gx, gy = t2, p2, x2, y2
					else
						t2, p2, x2, y2, d2 = M:Find(job.cont, job.sx, job.sy, nil, gt.group[gp], job.low)
						if t2 and (d2 or 0) <= SNAP_PIECE then st, sp, sx, sy = t2, p2, x2, y2 else job.state = "noway" return true end
					end
				end
			end
		end
		job.gx, job.gy, job.sx, job.sy = gx, gy, sx, sy
		job.goal = gt.base + gp
		local start = st.base + sp
		job.g, job.ex, job.ey, job.from, job.pa, job.closed = { [start] = 0 }, { [start] = sx }, { [start] = sy }, {}, {}, {}
		job.tileOf = { [start] = st, [job.goal] = gt }
		job.heap, job.n = {}, 0
		job.n = Push(job.heap, job.n, start, sqrt((gx - sx) ^ 2 + (gy - sy) ^ 2))
		job.opened = 0
		job.state = "search"
	end
	local heap, n, g, ex, ey, from, pa, closed, tileOf = job.heap, job.n, job.g, job.ex, job.ey, job.from, job.pa, job.closed, job.tileOf
	local gx, gy, goal = job.gx, job.gy, job.goal
	while n > 0 and budget > 0 do
		local id
		id, _, n = Pop(heap, n)
		if not closed[id] then
			closed[id] = true
			if id == goal then
				job.n = n
				job.state = "found"
				break
			end
			budget = budget - 1
			job.opened = job.opened + 1
			if job.opened > (job.limit or MAX_NODES) then job.state = "noway" job.n = n return true end
			local t = tileOf[id]
			local i = id - t.base
			local rate = RATE[t.area[i]] or 1
			local cx, cy, cg = ex[id], ey[id], g[id]
			local pv, pn, vx, vy = t.pv, t.pn, t.vx, t.vy
			local a, b = t.first[i], t.first[i + 1] - 1
			local dl = job.jumps and t.drops and t.drops[i]
			for q = 1, dl and #dl or 0 do
				local d = dl[q]
				local nid = t.base + d[1]
				if not closed[nid] then
					local ng = cg + sqrt((d[2] - cx) ^ 2 + (d[3] - cy) ^ 2) * rate + sqrt((d[4] - d[2]) ^ 2 + (d[5] - d[3]) ^ 2) + JUMP_COST
					if not g[nid] or ng < g[nid] then
						g[nid], ex[nid], ey[nid], from[nid], tileOf[nid] = ng, d[4], d[5], id, t
						pa[nid] = d
						n = Push(heap, n, nid, ng + sqrt((gx - d[4]) ^ 2 + (gy - d[5]) ^ 2))
					end
				end
			end
			for k = a, b do
				local e = pn[k]
				if e ~= 0 then
					local v1, v2 = pv[k], pv[k == b and a or k + 1]
					local ax, ay, bx, by = vx[v1], vy[v1], vx[v2], vy[v2]
					if e > 0 then
						local nid = t.base + e
						if not closed[nid] then
							local qx, qy = Through(cx, cy, gx, gy, ax, ay, bx, by)
							local ng = cg + sqrt((qx - cx) ^ 2 + (qy - cy) ^ 2) * rate
							if not g[nid] or ng < g[nid] then
								g[nid], ex[nid], ey[nid], from[nid], tileOf[nid] = ng, qx, qy, id, t
								pa[nid] = k
								n = Push(heap, n, nid, ng + sqrt((gx - qx) ^ 2 + (gy - qy) ^ 2))
							end
						end
					else
						local side = -e - 1
						local alongX = side == 0 or side == 2
						for _, l in ipairs(Across(t, i, k, side)) do
							local ot, oi = l[1], l[2]
							local nid = ot.base + oi
							if not closed[nid] then
								local lx1, ly1, lx2, ly2
								if alongX then lx1, ly1, lx2, ly2 = l[3], ay, l[4], ay else lx1, ly1, lx2, ly2 = ax, l[3], ax, l[4] end
								local qx, qy = Through(cx, cy, gx, gy, lx1, ly1, lx2, ly2)
								local ng = cg + sqrt((qx - cx) ^ 2 + (qy - cy) ^ 2) * rate
								if not g[nid] or ng < g[nid] then
									g[nid], ex[nid], ey[nid], from[nid], tileOf[nid] = ng, qx, qy, id, ot
									pa[nid] = { lx1, ly1, lx2, ly2 }
									n = Push(heap, n, nid, ng + sqrt((gx - qx) ^ 2 + (gy - qy) ^ 2))
								end
							end
						end
					end
				end
			end
		end
	end
	job.n = n
	if job.state == "search" then
		if n == 0 then job.state = "noway" return true end
		return false
	end
	-- Found: the gaps the way goes through, start to goal, then pulled tight through them.
	local gaps, id, falls = {}, goal, nil
	while from[id] do
		local p, prev = pa[id], from[id]
		local ax, ay, bx, by
		if type(p) == "table" and #p == 6 then
			-- a jump down: the way goes through where you land, and before that where you step off
			gaps[#gaps + 1] = { p[4], p[5], p[4], p[5], p[2], p[3] }
			ax, ay, bx, by = p[2], p[3], p[2], p[3]
			falls = falls or {}
			falls[#falls + 1] = { p[2], p[3], p[6] }
		elseif type(p) == "table" then
			ax, ay, bx, by = p[1], p[2], p[3], p[4]
		else
			local t = tileOf[prev]
			local i = prev - t.base
			local a, b = t.first[i], t.first[i + 1] - 1
			local v1, v2 = t.pv[p], t.pv[p == b and a or p + 1]
			ax, ay, bx, by = t.vx[v1], t.vy[v1], t.vx[v2], t.vy[v2]
		end
		gaps[#gaps + 1] = { ax, ay, bx, by, ex[prev], ey[prev] }
		id = prev
	end
	-- (in walking order; each gap's ends sorted left and right as you come to it)
	local L, R = {}, {}
	for k = #gaps, 1, -1 do
		local q = gaps[k]
		local ax, ay, bx, by, fx, fy = q[1], q[2], q[3], q[4], q[5], q[6]
		-- a little in from each end, so the line clears the corner it turns at
		local dx, dy = bx - ax, by - ay
		local len = sqrt(dx * dx + dy * dy)
		local inset = len > 0 and min(0.45, 0.3 / len) or 0
		ax, ay, bx, by = ax + dx * inset, ay + dy * inset, bx - dx * inset, by - dy * inset
		if (ax - fx) * (by - fy) - (ay - fy) * (bx - fx) > 0 then ax, ay, bx, by = bx, by, ax, ay end
		L[#L + 1] = { ax, ay }
		R[#R + 1] = { bx, by }
	end
	L[#L + 1] = { gx, gy }
	R[#R + 1] = { gx, gy }
	local function Area2(ax, ay, bx, by, cx, cy) return (bx - ax) * (cy - ay) - (by - ay) * (cx - ax) end
	local pts = { job.sx, job.sy }
	local apx, apy = job.sx, job.sy
	local lx, ly, rx, ry = apx, apy, apx, apy
	local li, ri = 0, 0
	local k = 1
	local guard = 0
	while k <= #L do
		guard = guard + 1
		if guard > 20 * #L + 100 then break end
		local nlx, nly, nrx, nry = L[k][1], L[k][2], R[k][1], R[k][2]
		local moved = false
		-- the right side
		if Area2(apx, apy, rx, ry, nrx, nry) >= 0 then
			if (apx == rx and apy == ry) or Area2(apx, apy, lx, ly, nrx, nry) < 0 then
				rx, ry, ri = nrx, nry, k
			else
				pts[#pts + 1], pts[#pts + 2] = lx, ly
				apx, apy = lx, ly
				k = li
				lx, ly, rx, ry, ri = apx, apy, apx, apy, k
				moved = true
			end
		end
		if not moved and Area2(apx, apy, lx, ly, nlx, nly) <= 0 then
			if (apx == lx and apy == ly) or Area2(apx, apy, rx, ry, nlx, nly) > 0 then
				lx, ly, li = nlx, nly, k
			else
				pts[#pts + 1], pts[#pts + 2] = rx, ry
				apx, apy = rx, ry
				k = ri
				lx, ly, rx, ry, li = apx, apy, apx, apy, k
			end
		end
		k = k + 1
	end
	pts[#pts + 1], pts[#pts + 2] = gx, gy
	local len = 0
	for q = 3, #pts, 2 do len = len + sqrt((pts[q] - pts[q - 2]) ^ 2 + (pts[q + 1] - pts[q - 1]) ^ 2) end
	job.pts, job.length, job.cost = pts, len, g[goal] + sqrt((gx - ex[goal]) ^ 2 + (gy - ey[goal]) ^ 2) * 1
	job.falls = falls
	job.state = "done"
	job.g, job.ex, job.ey, job.from, job.pa, job.closed, job.tileOf, job.heap = nil, nil, nil, nil, nil, nil, nil, nil
	return true
end

-- The whole way at once (the tools and the tests): pts { X, Y, ... } in world yards, length, cost; or nil.
function M:Solve(cont, sx, sy, gx, gy, jumps, limit, low)
	local job = NewJob(cont, sx, sy, gx, gy, low)
	if jumps ~= nil then job.jumps = jumps end
	job.limit = limit
	while not Step(job, 1000) do end
	if job.state ~= "done" then return nil end
	return job.pts, job.length, job.cost, job.opened, job.falls
end

-- Can you walk straight from one point to the other? Goes polygon to polygon along the line;
-- true when it gets there without meeting a rim. (The tools use it to tell an open stretch from
-- one with something in the way without a whole search.)
function M:Sight(cont, X1, Y1, X2, Y2)
	local gt, gp = self:Find(cont, X2, Y2)
	if not gt then return false end
	local t, i = self:Find(cont, X1, Y1, gt.comp[gp])
	if not t then return false end
	local dx, dy = X2 - X1, Y2 - Y1
	local last
	for _ = 1, 400 do
		if t == gt and i == gp then return true end
		if Inside(t, i, X2, Y2) then return false end   -- over or under it: another floor
		local pv, pn, vx, vy = t.pv, t.pn, t.vx, t.vy
		local a, b = t.first[i], t.first[i + 1] - 1
		local cx, cy, n = 0, 0, 0
		for k = a, b do cx, cy, n = cx + vx[pv[k]], cy + vy[pv[k]], n + 1 end
		cx, cy = cx / n, cy / n
		local bestK, bestAt, bestU
		for k = a, b do
			local v1, v2 = pv[k], pv[k == b and a or k + 1]
			local ax, ay = vx[v1], vy[v1]
			local ex, ey = vx[v2] - ax, vy[v2] - ay
			local inSide = ex * (cy - ay) - ey * (cx - ax)
			local goalSide = ex * (Y2 - ay) - ey * (X2 - ax)
			if inSide * goalSide < 0 then
				local den = dx * ey - dy * ex
				if abs(den) > 1e-12 then
					local at = ((ax - X1) * ey - (ay - Y1) * ex) / den
					local u = ((ax - X1) * dy - (ay - Y1) * dx) / den
					if u >= -1e-4 and u <= 1 + 1e-4 and at <= 1 + 1e-6 and (not bestAt or at > bestAt) then bestK, bestAt, bestU = k, at, u end
				end
			end
		end
		if not bestK then return false end
		local e = pn[bestK]
		if e == 0 then return false end
		local nt, ni
		if e > 0 then
			nt, ni = t, e
		else
			local side = -e - 1
			local px, py = X1 + dx * bestAt, Y1 + dy * bestAt
			local along = (side == 0 or side == 2) and px or py
			for _, l in ipairs(Across(t, i, bestK, side)) do
				if along >= l[3] - 0.05 and along <= l[4] + 0.05 then nt, ni = l[1], l[2] break end
			end
			if not nt then return false end
		end
		if last and nt == last[1] and ni == last[2] then return false end
		last = { t, i }
		t, i = nt, ni
	end
	return false
end

---------------------------------------------------------------------------
-- Ways, kept and handed out
---------------------------------------------------------------------------
M.ways, M.queue = {}, {}

local function ToWorld(m, x, y)
	if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
	local ok, cont, v = pcall(C_Map.GetWorldPosFromMapPos, m, CreateVector2D(x, y))
	if not ok or not cont or not v then return nil end
	local X, Y = v.x, v.y
	if v.GetXY then X, Y = v:GetXY() end
	if type(X) ~= "number" or (ns.IsSecret and ns.IsSecret(X)) then return nil end
	return cont, X, Y
end

local function ToMap(cont, X, Y, m)
	local ok, _, v = pcall(C_Map.GetMapPosFromWorldPos, cont, CreateVector2D(X, Y), m)
	if not ok or not v then return nil end
	local x, y = v.x, v.y
	if v.GetXY then x, y = v:GetXY() end
	return x, y
end

-- (1.35.2) Can you walk straight from one spot to the other, both on a zone's map? true, false,
-- or nil when it can't be told (no mesh here). The arrow asks before it turns for the corner
-- after the next one (Nav.lua).
function M:SightOnMap(m, x1, y1, x2, y2)
	if not self:On() then return nil end
	local cont, X1, Y1 = ToWorld(m, x1, y1)
	local cont2, X2, Y2 = ToWorld(m, x2, y2)
	if not cont or cont ~= cont2 or not Source(cont) then return nil end
	local ok, seen = pcall(self.Sight, self, cont, X1, Y1, X2, Y2)
	if not ok then return nil end
	return seen and true or false
end

-- How far a point is from a way, and where along it that is: distance, the segment (index of
-- its first number), how far along the segment.
local function Nearest(pts, X, Y)
	local best, seg, at = huge, 1, 0
	for q = 1, #pts - 3, 2 do
		local ax, ay, bx, by = pts[q], pts[q + 1], pts[q + 2], pts[q + 3]
		local dx, dy = bx - ax, by - ay
		local len = dx * dx + dy * dy
		local u = len > 0 and ((X - ax) * dx + (Y - ay) * dy) / len or 0
		if u < 0 then u = 0 elseif u > 1 then u = 1 end
		local d = (ax + u * dx - X) ^ 2 + (ay + u * dy - Y) ^ 2
		if d < best then best, seg, at = d, q, u end
	end
	return sqrt(best), seg, at
end

local function Ask(self, way, cont, X1, Y1)
	if way.job then return end
	way.job = NewJob(cont, X1, Y1, way.gx, way.gy, way.low)
	self.queue[#self.queue + 1] = way
end

-- The corners of the way on foot from the first spot to the second on a zone's map:
-- { x, y, x, y, ... } between the two (empty for a straight walk), or nil when it isn't known
-- (yet): the caller draws the coarser way meanwhile and is told (PATHS_READY) when this one is in.
function M:Way(m, x1, y1, x2, y2)
	if not self:On() then return nil end
	local cont, X1, Y1 = ToWorld(m, x1, y1)
	local cont2, X2, Y2 = ToWorld(m, x2, y2)
	if not cont or cont ~= cont2 or not Source(cont) then return nil end
	local low = UNDER[m] or nil
	local key = cont .. ":" .. floor(X2 + 0.5) .. ":" .. floor(Y2 + 0.5) .. (low and ":u" or "")
	local list = self.ways[key]
	if not list then list = {} self.ways[key] = list end
	stamp = stamp + 1
	local best, bestD, bestSeg, bestAt
	for _, way in ipairs(list) do
		if way.pts then
			local d, seg, at = Nearest(way.pts, X1, Y1)
			-- (1.35.2) The way you're on is kept while you're near it: with two kept ways to the
			-- same place a few yards apart, whichever was nearer this half second used to win,
			-- and the arrow and the line swapped between them as you walked.
			if way == list.cur and d <= NEAR_WAY then d = d - SAME_WAY end
			if not bestD or d < bestD then best, bestD, bestSeg, bestAt = way, d, seg, at end
		elseif way.fail and (way.sx - X1) ^ 2 + (way.sy - Y1) ^ 2 < NEAR_WAY * NEAR_WAY then
			way.used = stamp
			return nil
		end
	end
	if not best or bestD > NEAR_WAY then
		-- None from here: one is asked for (one at a time for a goal).
		local pending
		for _, way in ipairs(list) do if way.job then pending = way end end
		if not pending then
			local way = { gx = X2, gy = Y2, sx = X1, sy = Y1, used = stamp, key = key, low = low }
			list[#list + 1] = way
			self.count = (self.count or 0) + 1
			Ask(self, way, cont, X1, Y1)
			self:Trim()
		end
		if not best or bestD > STALE_WAY then return nil end
	end
	best.used = stamp
	list.cur = best
	local pts, out = best.pts, {}
	-- from where you are on it: the corners still ahead
	for q = bestSeg + 2, #pts - 3, 2 do
		local x, y = ToMap(cont, pts[q], pts[q + 1], m)
		if not x then return nil end
		out[#out + 1], out[#out + 2] = x, y
	end
	-- (1.35.0) where the way jumps down, on the same map: { x, y, yards down }, ...
	local falls
	for _, f in ipairs(best.falls or {}) do
		local x, y = ToMap(cont, f[1], f[2], m)
		if x then falls = falls or {} falls[#falls + 1] = { x, y, f[3] } end
	end
	return out, best.length, falls
end

-- No more than KEEP_WAYS: the ones asked for longest ago go.
function M:Trim()
	while (self.count or 0) > KEEP_WAYS do
		local oldKey, oldAt, old
		for key, list in pairs(self.ways) do
			for n, way in ipairs(list) do
				if not way.job and (not old or way.used < old.used) then oldKey, oldAt, old = key, n, way end
			end
		end
		if not old then return end
		table.remove(self.ways[oldKey], oldAt)
		if #self.ways[oldKey] == 0 then self.ways[oldKey] = nil end
		self.count = self.count - 1
	end
end

local function Now()
	if debugprofilestop then return debugprofilestop() end
	return (os and os.clock and os.clock() or 0) * 1000
end

-- A slice of the search at the head of the line, for at most `ms` milliseconds. True while there's more.
function M:Work(ms)
	local way = self.queue[1]
	if not way then return false end
	local till = Now() + (ms or 2)
	repeat
		local ok, done = pcall(Step, way.job, 150)
		if not ok or done then
			table.remove(self.queue, 1)
			local job = way.job
			way.job = nil
			if ok and job.state == "done" then
				way.pts, way.length, way.cost, way.falls = job.pts, job.length, job.cost, job.falls
			else
				way.fail = true
			end
			-- (older ways to the same goal from near the same start are replaced by this one)
			local list = self.ways[way.key]
			for n = #(list or {}), 1, -1 do
				local o = list[n]
				if o ~= way and not o.job and (o.fail or way.pts) and (o.sx - way.sx) ^ 2 + (o.sy - way.sy) ^ 2 < STALE_WAY * STALE_WAY then
					table.remove(list, n)
					self.count = self.count - 1
				end
			end
			if way.pts then ns:SendMessage("PATHS_READY") end
			return #self.queue > 0
		end
	until Now() >= till
	return true
end

function M:Finish() while self:Work(1000) do end end
function M:Busy() return #self.queue > 0 end

ns:AddSlash("mesh", function(rest)
	rest = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	if rest == "on" or rest == "off" then
		ns.db.nav.mesh = rest == "on"
		ns:SendMessage("PATHS_READY")
	elseif rest == "jumps" or rest == "jumps on" or rest == "jumps off" then
		-- ways already worked out were made with the old setting
		ns.db.nav.jumps = rest == "jumps on" or (rest == "jumps" and ns.db.nav.jumps == false)
		M.ways, M.queue, M.count = {}, {}, 0
		ns:SendMessage("PATHS_READY")
		ns.Print(ns.db.nav.jumps and TR["exact walking lines take jumps down and steep slopes down when that's shorter."] or TR["exact walking lines keep to ground you can walk both ways: no jumps down."])
		return
	end
	if ns.db.nav.mesh == false then
		ns.Print(TR["exact walking lines are off: lines go round hills and deep water only."])
	elseif not M:Load() then
		ns.Print(TR["exact walking lines are on, but the fine map didn't load: reinstall NeverQuest."])
	else
		ns.Print(TR["exact walking lines are on: lines and the arrow go round buildings, rocks and cliffs."])
	end
end, "/nq mesh [on|off|jumps] - exact walking lines round buildings, rocks and cliffs; jumps: whether they may jump down ledges")
