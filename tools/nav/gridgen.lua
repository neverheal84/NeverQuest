-- The coarse grid (PathData.lua) worked out again from the fine mesh.
-- args: navdir zones.tsv outdir [only-zone]
local dir, zonesF, outDir, only = arg[1], arg[2], arg[3], arg[4]
local ns = { db = { nav = { mesh = true } }, SendMessage = function() end, AddSlash = function() end, L = setmetatable({}, { __index = function(_, k) return k end }) }
C_EncodingUtil = { DecompressString = function(s) return zinflate(s) end }
Enum = { CompressionMethod = { Zlib = 1 } }
for _, c in ipairs({ 0, 1, 2991 }) do
	for i = 1, 200 do
		local f = io.open(dir .. "/Nav" .. c .. "_" .. i .. ".lua", "rb")
		if not f then break end
		f:close()
		dofile(dir .. "/Nav" .. c .. "_" .. i .. ".lua")
	end
end
assert(loadfile("/home/claude/neverquest/Mesh.lua"))("NeverQuest", ns)
local M = ns.Mesh
local LIMIT = 8
local function Letter(r, base)
	if r < base then r = base end
	local n = math.floor(4 * math.log(r) / math.log(2) + 4 + 0.5)
	if n > 25 then n = 25 end
	return string.char(97 + n)
end
for line in io.lines(zonesF) do
	local m, cont, minX, minY, maxX, maxY, w, h = line:match("^(%d+)\t(%d+)\t(%S+)\t(%S+)\t(%S+)\t(%S+)\t(%d+)\t(%d+)")
	if m and (not only or only == m) and not io.open(outDir .. "/" .. m .. ".txt", "rb") then
		cont, minX, minY, maxX, maxY, w, h = tonumber(cont), tonumber(minX), tonumber(minY), tonumber(maxX), tonumber(maxY), tonumber(w), tonumber(h)
		local t0 = os.clock()
		local cw, chh = (maxY - minY) / w, (maxX - minX) / h
		local size = (cw + chh) / 2
		-- each cell's spot: its middle, moved onto the mesh; first pass finds the zone's main piece
		local X, Y, T, I, comps = {}, {}, {}, {}, {}
		for cy = 0, h - 1 do
			for cx = 0, w - 1 do
				local k = cy * w + cx + 1
				local wx, wy = maxX - (cy + 0.5) * chh, maxY - (cx + 0.5) * cw
				local t, i, sx, sy, d = M:Find(cont, wx, wy)
				if t and (d or 0) <= 17 then
					X[k], Y[k], T[k], I[k] = sx, sy, t.area[i], t.comp[i]
					comps[I[k]] = (comps[I[k]] or 0) + 1
				end
			end
		end
		local main, mainN = nil, 0
		for c, n in pairs(comps) do if n > mainN then main, mainN = c, n end end
		-- a cell not on the main piece at its middle: anywhere in the cell will do (a path through its corner)
		local Q = { { 0, 0 }, { -0.25, -0.25 }, { 0.25, -0.25 }, { -0.25, 0.25 }, { 0.25, 0.25 } }
		for cy = 0, h - 1 do
			for cx = 0, w - 1 do
				local k = cy * w + cx + 1
				if I[k] ~= main then
					local bd
					for _, q in ipairs(Q) do
						local wx, wy = maxX - (cy + 0.5 + q[2]) * chh, maxY - (cx + 0.5 + q[1]) * cw
						local t, i, sx, sy, d = M:Find(cont, wx, wy, main)
						if t and math.abs(sx - (maxX - (cy + 0.5) * chh)) <= chh / 2 + 3 and math.abs(sy - (maxY - (cx + 0.5) * cw)) <= cw / 2 + 3 then
							local dd = (d or 0) + (q[1] ~= 0 and 10 or 0)
							if not bd or dd < bd then bd, X[k], Y[k], T[k], I[k] = dd, sx, sy, t.area[i], main end
						end
					end
				end
			end
		end
		local cells, e = {}, { {}, {}, {}, {} }
		local STEP = { { 1, 0, 1 }, { 1, 1, math.sqrt(2) }, { 0, 1, 1 }, { -1, 1, math.sqrt(2) } }
		local sights, solves, noway, far = 0, 0, 0, 0
		-- the walk between two neighbouring cells' spots, as the letter PathData keeps
		local function Edge(k, k2, st)
			if not (X[k] and X[k2] and I[k] == I[k2]) then return "." end
			local d = math.sqrt((X[k] - X[k2]) ^ 2 + (Y[k] - Y[k2]) ^ 2)
			local rate = math.max(M.RATE[T[k]] or 1, M.RATE[T[k2]] or 1)
			local cost
			if T[k] == T[k2] and M:Sight(cont, X[k], Y[k], X[k2], Y[k2]) then
				cost = d * rate
				sights = sights + 1
			else
				local pts, len, c = M:Solve(cont, X[k], Y[k], X[k2], Y[k2], false, 2500)
				local c2
				if c then pts, len, c2 = M:Solve(cont, X[k2], Y[k2], X[k], Y[k], false, 2500) end
				solves = solves + 1
				if c and c2 then cost = math.max(c, c2) else noway = noway + 1 end
			end
			if cost and cost <= LIMIT * size * st[3] then return Letter(cost / size, st[3]) end
			if cost then far = far + 1 end
			return "."
		end
		local function Edges(cx, cy)
			local k = cy * w + cx + 1
			for dnum, st in ipairs(STEP) do
				local nx, ny = cx + st[1], cy + st[2]
				e[dnum][k] = (nx >= 0 and nx < w and ny < h) and Edge(k, ny * w + nx + 1, st) or "."
			end
		end
		for cy = 0, h - 1 do for cx = 0, w - 1 do Edges(cx, cy) end end
		-- Stitching. A cell has one spot, and a path through a cell's corner or under a ledge is
		-- lost when its spot lands elsewhere: the grid then falls into pieces where the ground
		-- doesn't. So for every piece off the grid's main one, the real walk to the nearest cell of
		-- the main piece is found on the mesh, and the cells it goes through get their spot on it.
		local par = {}
		local function Root(a) while par[a] ~= a do par[a] = par[par[a]] a = par[a] end return a end
		local function Pieces()
			for k = 1, w * h do par[k] = k end
			for cy = 0, h - 1 do
				for cx = 0, w - 1 do
					local k = cy * w + cx + 1
					for dnum, st in ipairs(STEP) do
						if e[dnum][k] ~= "." then
							local a, b = Root(k), Root((cy + st[2]) * w + cx + st[1] + 1)
							if a ~= b then par[a] = b end
						end
					end
				end
			end
			local n, best, bestN = {}, nil, 0
			for k = 1, w * h do if X[k] and I[k] == main then local r = Root(k) n[r] = (n[r] or 0) + 1 end end
			for r, c in pairs(n) do if c > bestN then best, bestN = r, c end end
			return best, bestN, n
		end
		local stitched = 0
		for round = 1, 6 do
			local mainRoot, mainCells, sizes = Pieces()
			local changed = {}
			local tried = {}
			local any = false
			for cy = 0, h - 1 do
				for cx = 0, w - 1 do
					local k = cy * w + cx + 1
					local r = X[k] and I[k] == main and Root(k)
					if r and r ~= mainRoot and not tried[r] then
						-- the nearest cell of the main piece, looking out in rings
						local tk
						for ring = 1, 12 do
							local bd
							for dy = -ring, ring do
								for dx = -ring, ring do
									if math.max(math.abs(dx), math.abs(dy)) == ring then
										local nx, ny = cx + dx, cy + dy
										if nx >= 0 and nx < w and ny >= 0 and ny < h then
											local k2 = ny * w + nx + 1
											if X[k2] and I[k2] == main and Root(k2) == mainRoot then
												local d = dx * dx + dy * dy
												if not bd or d < bd then bd, tk = d, k2 end
											end
										end
									end
								end
							end
							if tk then break end
						end
						if tk then
							tried[r] = true
							local pts, len = M:Solve(cont, X[k], Y[k], X[tk], Y[tk], false, 30000)
							if os.getenv('DBG') then io.stderr:write(string.format('  round %d piece at %d,%d (%d cells) -> %d,%d: %s\n', round, cx, cy, sizes[r] or 0, (tk - 1) % w, math.floor((tk - 1) / w), pts and string.format('%.0f yd = %.1f cells', len, len / size) or 'no way')) end
							if pts and len <= 60 * size then
								-- every 4 yards along it: which cell, and how far along
								local run = {}   -- cell -> { first sample, last sample, points }
								local order = {}
								for q = 1, #pts - 3, 2 do
									local ax, ay, bx, by = pts[q], pts[q + 1], pts[q + 2], pts[q + 3]
									local seg = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
									local nstep = math.max(1, math.ceil(seg / 4))
									for sI = 0, nstep do
										local px, py = ax + (bx - ax) * sI / nstep, ay + (by - ay) * sI / nstep
										local ccx, ccy = math.floor((maxY - py) / cw), math.floor((maxX - px) / chh)
										if ccx >= 0 and ccx < w and ccy >= 0 and ccy < h then
											local ck = ccy * w + ccx + 1
											if not run[ck] then run[ck] = {} order[#order + 1] = ck end
											local l = run[ck]
											l[#l + 1] = px l[#l + 1] = py
										end
									end
								end
								for _, ck in ipairs(order) do
									if not (X[ck] and I[ck] == main and Root(ck) == mainRoot) and not changed[ck] then
										local l = run[ck]
										local mid = math.floor(#l / 4) * 2 + 1
										local t, i, sx, sy = M:Find(cont, l[mid], l[mid + 1], main)
										if t then
											X[ck], Y[ck], T[ck], I[ck] = sx, sy, t.area[i], main
											changed[ck] = true
											any = true
											stitched = stitched + 1
										end
									end
								end
							end
						end
					end
				end
			end
			if not any then break end
			local redo = {}
			for ck in pairs(changed) do
				local cx, cy = (ck - 1) % w, math.floor((ck - 1) / w)
				redo[ck] = true
				for _, st in ipairs(STEP) do
					local nx, ny = cx - st[1], cy - st[2]
					if nx >= 0 and nx < w and ny >= 0 then redo[ny * w + nx + 1] = true end
				end
			end
			for ck in pairs(redo) do Edges((ck - 1) % w, math.floor((ck - 1) / w)) end
		end
		local _, mainCells = Pieces()
		for k = 1, w * h do cells[k] = not X[k] and "i" or (T[k] == 2 and "d" or (T[k] == 3 and "h" or "a")) end
		if os.getenv('DBG') then
			local g = assert(io.open(outDir .. "/" .. m .. ".dbg", "w"))
			local mr = Pieces()
			for cy = 0, h - 1 do
				local row = {}
				for cx = 0, w - 1 do
					local k = cy * w + cx + 1
					row[#row + 1] = not X[k] and " " or (I[k] ~= main and "-" or (Root(k) == mr and "#" or "o"))
				end
				g:write(table.concat(row), "\n")
			end
			g:close()
		end
		local f = assert(io.open(outDir .. "/" .. m .. ".txt", "w"))
		f:write(table.concat(cells), "\n")
		for d = 1, 4 do f:write(table.concat(e[d]), "\n") end
		f:close()
		io.stderr:write(string.format("%s %dx%d main %d of %d cells, sights %d solves %d noway %d far %d stitched %d grid main %d, %.0f s\n", m, w, h, mainN, w * h, sights, solves, noway, far, stitched, mainCells, os.clock() - t0))
	end
end
