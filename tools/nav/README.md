# NeverQuest's walking mesh (the Nav folder)

How the polygons in Nav/ are made. Nothing here is shipped to players.

1. `prefetch.py` downloads the game's own terrain tiles (ADT), buildings (WMO) and objects (M2) for the build named in `wow.py`.
2. `build.py` turns one 533-yard tile into triangles (terrain with holes and water, building and object collision),
   and `nmbuild` (nmbuild.cpp, built against Recast: github.com/recastnavigation/recastnavigation, zlib licence)
   makes the walkable polygons: slopes to 50 degrees, steps to 1.25 yards, 2 yards of headroom, half a yard from walls.
   `buildall.py <part> <parts>` does every tile.
3. `packall.py <folder> <version>` joins the tiles, drops pieces of ground nothing leads to (under 1,500 square yards),
   and writes the packed Lua files (list them in both TOCs, before Mesh.lua).

Only the resulting polygons are shipped: none of the game's files, and nothing from any other addon.

Each polygon carries two numbers (1.35.0): `comp`, the piece of the world you can walk all over (1 is the biggest),
and `group`, the pieces that jumps down join. A way needs both ends in one group; within one `comp` it needs no jump.

## The planner's coarse costs (PathData.lua) and the zone crossings (Data/Crossings.lua)

4. `gridgen.lua <Nav folder> zones.tsv <out folder>` works out, for every 33-yard cell of a zone's map, a spot on the
   mesh and the real walk to each neighbouring cell's spot (run with the Lua 5.1 that has `zinflate`).
   zones.tsv: map id, continent, and the map's world rectangle and size in cells.
5. `gridpack.py` writes those into PathData.lua (`v = 2` marks a zone done this way). Where the mesh has no walk
   between two cells with ground and the older terrain costs had one, a dear link is kept (4 times the flat).
6. `gatefix.py <grid folder> <old Crossings.lua> <new Crossings.lua>` moves a crossing that stands on a cell with no
   ground onto the nearest ground both zones reach, and `crossgen.lua <out>` measures the walk between every two
   crossings of a zone with Paths.lua itself; its lines replace the `walks` rows.
