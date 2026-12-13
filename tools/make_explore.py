#!/usr/bin/env python3
"""Writes ExploreData.lua: every area the Explore achievements count in WoW Forever, per zone map.

Sources, all from the game's own data for build 1.60.1.70245 (wago.tools, as tools/map-data does):
  Achievement, CriteriaTree, Criteria   "Explore Eastern Kingdoms" / "Explore Kalimdor" -> the 43
                                        zone achievements -> one criterion per area (type 43,
                                        asset = a WorldMapOverlay)
  WorldMapOverlay, UiMapXMapArt         the areas each criterion's overlay stands for, and the
                                        overlays the zone's current map art draws for the same
                                        areas (C_MapExplorationInfo reports those, keyed by size
                                        and offset, once found)
  AreaTable                             names, levels
  UiMap, UiMapAssignment                each zone map's rectangle in world yards
  root ADTs (cached by terrain/fetch_adt.py, read by explore/chunks.py)
                                        every 33-yard terrain chunk's area id: where each area's
                                        ground really is, so the guide sends you inside it
Run: python3 tools/make_explore.py  (needs /tmp/explore_db/*.csv and /home/claude/explore/chunks.pkl)
"""
import csv, collections, math, pickle, sys

D = "/tmp/explore_db/"
OUT = sys.argv[1] if len(sys.argv) > 1 else "ExploreData.lua"
R = lambda f: list(csv.DictReader(open(D + f, encoding="utf-8")))
CT = {int(r["ID"]): r for r in R("CriteriaTree.csv")}
kids = collections.defaultdict(list)
for r in CT.values(): kids[int(r["Parent"])].append(r)
C = {int(r["ID"]): r for r in R("Criteria.csv")}
A = {int(r["ID"]): r for r in R("Achievement.csv")}
W = {int(r["ID"]): r for r in R("WorldMapOverlay.csv")}
AT = {int(r["ID"]): r for r in R("AreaTable.csv")}
UM = {int(r["ID"]): r for r in R("UiMap.csv")}
X = {int(r["UiMapID"]): int(r["UiMapArtID"]) for r in R("UiMapXMapArt.csv")}
UA = {}
for r in R("UiMapAssignment.csv"):
    if UM[int(r["UiMapID"])]["Type"] == "3" and r["MapID"] in ("0", "1"): UA[int(r["UiMapID"])] = r
byname = {UM[m]["Name_lang"].lower(): m for m in UA}
byart = collections.defaultdict(list)
for w in W.values(): byart[int(w["UiMapArtID"])].append(w)
CH = pickle.load(open("/home/claude/explore/chunks.pkl", "rb"))
byarea = collections.defaultdict(list)
for mapid, rows in CH.items():
    for a, wx, wy in rows: byarea[(mapid, a)].append((wx, wy))
CHUNK = 533.33333 / 16
SPACING = 260          # yards: every bit of an area is within about this of one of its points
CAPITALS = {1519: "A", 1537: "A", 1657: "A", 1497: "H", 1637: "H", 1638: "H"}

def pct(z, wx, wy):
    x0, y0, x1, y1 = float(z["Region_0"]), float(z["Region_1"]), float(z["Region_3"]), float(z["Region_4"])
    return (y1 - wy) / (y1 - y0), (x1 - wx) / (x1 - x0)

def picks(pts):
    """A spread-out handful of chunk centres, inside the area where it has an inside."""
    s = set((round(x / CHUNK), round(y / CHUNK)) for x, y in pts)
    inner = [p for p in pts if all((round(p[0] / CHUNK) + dx, round(p[1] / CHUNK) + dy) in s
                                   for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
    cand = inner or pts
    cx = sum(x for x, _ in pts) / len(pts); cy = sum(y for _, y in pts) / len(pts)
    out = [min(cand, key=lambda p: (p[0] - cx) ** 2 + (p[1] - cy) ** 2)]
    dist = {p: math.dist(p, out[0]) for p in pts}
    while len(out) < 8:
        far = max(pts, key=lambda p: dist[p])
        if dist[far] <= SPACING: break
        nxt = min(cand, key=lambda p: math.dist(p, far))
        if nxt in out: nxt = far
        out.append(nxt)
        for p in pts: dist[p] = min(dist[p], math.dist(p, nxt))
    return out

def q(s): return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'

lines = ["-- NeverQuest exploration data (1.32): every area the Explore achievements count in WoW Forever,",
         "-- for the zone maps the continent achievements name. Written by tools/make_explore.py from the",
         "-- game's own data (build 1.60.1.70245); don't edit by hand.",
         "-- Each area: { criterion, English name, area level, { area ids }, { overlay keys }, { x, y, ... }, capital }",
         "--   overlay keys: \"width:height:offsetX:offsetY\" of the world map overlays that show it once found",
         "--   x, y: thousandths of the zone map, points inside the area's ground, spread out",
         "--   capital: \"A\" or \"H\" for a faction's capital city",
         "local ADDON, ns = ...", "", "ns.ExploreData = {"]
conts = []
zl = []
for cname, cmap, ach in (("Eastern Kingdoms", 1415, 62353), ("Kalimdor", 1414, 62355)):
    zones = []
    for k in sorted(kids[int(A[ach]["Criteria_tree"])], key=lambda r: int(r["OrderIndex"])):
        za = int(C[int(k["CriteriaID"])]["Asset"])
        name = A[za]["Title_lang"][len("Explore "):]
        m = byname[name.lower()]
        zones.append(m)
        zl.append((m, za, name))
    conts.append((cname, cmap, ach, zones))
lines.append("\tazeroth = 62053,")
lines.append("\tcontinents = {")
for cname, cmap, ach, zones in conts:
    lines.append("\t\t{ name = %s, map = %d, ach = %d, zones = { %s } }," % (q(cname), cmap, ach, ", ".join(map(str, zones))))
lines.append("\t},")
lines.append("\tzones = {")
total = 0
for m, za, name in zl:
    z = UA[m]; mapid = int(z["MapID"])
    cur = byart.get(X.get(m), [])
    lines.append("\t\t[%d] = { ach = %d, name = %s," % (m, za, q(name)))
    for k in sorted(kids[int(A[za]["Criteria_tree"])], key=lambda r: int(r["OrderIndex"])):
        crit = int(k["CriteriaID"]); c = C[crit]; w = W[int(c["Asset"])]
        ids = [int(w["AreaID_%d" % i]) for i in range(4) if w["AreaID_%d" % i] != "0"]
        keys = {"%s:%s:%s:%s" % (w["TextureWidth"], w["TextureHeight"], w["OffsetX"], w["OffsetY"])}
        for o in cur:
            if ({int(o["AreaID_%d" % i]) for i in range(4)} - {0}) & set(ids):
                keys.add("%s:%s:%s:%s" % (o["TextureWidth"], o["TextureHeight"], o["OffsetX"], o["OffsetY"]))
        pts = [p for a in ids for p in byarea[(mapid, a)]]
        pts = [p for p in pts if 0 <= pct(z, *p)[0] <= 1 and 0 <= pct(z, *p)[1] <= 1]
        if pts:
            P = [pct(z, *p) for p in picks(pts)]
        else:   # no ground of its own (Undercity is all underground): the overlay's middle
            P = [((int(w["HitRectLeft"]) + int(w["HitRectRight"])) / 2 / 1002, (int(w["HitRectTop"]) + int(w["HitRectBottom"])) / 2 / 668)]
        nm = k["Description_lang"] or AT[ids[0]]["AreaName_lang"]
        lv = max(int(AT[i]["ExplorationLevel"]) for i in ids)
        cap = next((CAPITALS[i] for i in ids if i in CAPITALS), None)
        xy = ", ".join("%d, %d" % (round(x * 1000), round(y * 1000)) for x, y in P)
        lines.append("\t\t\t{ %d, %s, %d, { %s }, { %s }, { %s }%s }," % (
            crit, q(nm), lv, ", ".join(map(str, ids)), ", ".join(q(s) for s in sorted(keys)), xy, (", " + q(cap)) if cap else ""))
        total += 1
    lines.append("\t\t},")
lines.append("\t},")
lines.append("}")
open(OUT, "w", encoding="utf-8").write("\n".join(lines) + "\n")
print(OUT, len(zl), "zones,", total, "areas")
