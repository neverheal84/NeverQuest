// nmbuild in.bin out.bin : one tile of triangles (Recast axes) -> polygon mesh
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cmath>
#include <vector>
#include "Recast.h"
int main(int argc, char** argv) {
  if (argc < 3) return 2;
  FILE* f = fopen(argv[1], "rb"); if (!f) return 2;
  float bmin[3], bmax[3], cs, ch, slope, wh, wc; int cells, nv, nt, minReg, mergeReg; float simp;
  fread(bmin, 4, 3, f); fread(bmax, 4, 3, f); fread(&cs, 4, 1, f); fread(&ch, 4, 1, f); fread(&cells, 4, 1, f);
  fread(&slope, 4, 1, f); fread(&wh, 4, 1, f); fread(&wc, 4, 1, f); fread(&simp, 4, 1, f); fread(&minReg, 4, 1, f); fread(&mergeReg, 4, 1, f);
  fread(&nv, 4, 1, f); fread(&nt, 4, 1, f);
  std::vector<float> verts(nv * 3); std::vector<int> tris(nt * 3); std::vector<unsigned char> areas(nt);
  fread(verts.data(), 4, nv * 3, f); fread(tris.data(), 4, nt * 3, f); fread(areas.data(), 1, nt, f); fclose(f);
  rcContext ctx(false);
  rcConfig cfg; memset(&cfg, 0, sizeof cfg);
  cfg.cs = cs; cfg.ch = ch; cfg.walkableSlopeAngle = slope;
  cfg.walkableHeight = (int)ceilf(wh / ch); cfg.walkableClimb = (int)floorf(wc / ch); cfg.walkableRadius = 1;
  cfg.maxEdgeLen = 0; cfg.maxSimplificationError = simp; cfg.minRegionArea = minReg; cfg.mergeRegionArea = mergeReg;
  cfg.maxVertsPerPoly = 6; cfg.tileSize = cells; cfg.borderSize = cfg.walkableRadius + 3;
  cfg.width = cells + cfg.borderSize * 2; cfg.height = cells + cfg.borderSize * 2;
  rcVcopy(cfg.bmin, bmin); rcVcopy(cfg.bmax, bmax);
  cfg.bmin[0] -= cfg.borderSize * cs; cfg.bmin[2] -= cfg.borderSize * cs; cfg.bmax[0] += cfg.borderSize * cs; cfg.bmax[2] += cfg.borderSize * cs;
  rcHeightfield* hf = rcAllocHeightfield();
  if (!rcCreateHeightfield(&ctx, *hf, cfg.width, cfg.height, cfg.bmin, cfg.bmax, cs, ch)) return 3;
  std::vector<unsigned char> mark(nt, 0);
  rcMarkWalkableTriangles(&ctx, cfg.walkableSlopeAngle, verts.data(), nv, tris.data(), nt, mark.data());
  for (int i = 0; i < nt; i++) if (mark[i]) mark[i] = areas[i];
  if (!rcRasterizeTriangles(&ctx, verts.data(), nv, tris.data(), mark.data(), nt, *hf, cfg.walkableClimb)) return 3;
  rcFilterLowHangingWalkableObstacles(&ctx, cfg.walkableClimb, *hf);
  rcFilterLedgeSpans(&ctx, cfg.walkableHeight, cfg.walkableClimb, *hf);
  rcFilterWalkableLowHeightSpans(&ctx, cfg.walkableHeight, *hf);
  rcCompactHeightfield* chf = rcAllocCompactHeightfield();
  if (!rcBuildCompactHeightfield(&ctx, cfg.walkableHeight, cfg.walkableClimb, *hf, *chf)) return 4;
  rcErodeWalkableArea(&ctx, cfg.walkableRadius, *chf);
  // One-way drops: from the rim of the walkable ground, outward up to K cells with nothing solid
  // at body height, to walkable ground between walkableClimb and maxDrop below.
  std::vector<short> drops;
  {
    // From each cell on the rim of the walkable ground: the nearest walkable ground you reach by
    // going down over ground too steep to climb (you can walk down any slope) or off a ledge
    // (no single fall over maxDrop), with nothing solid at body height on the way.
    const int maxDrop = (int)(13.0f / ch), bs = cfg.borderSize, W = cfg.width, H = cfg.height;
    const int wh = cfg.walkableHeight, wc = cfg.walkableClimb, MAXV = 260, FLAT = 3, DESC = 2;
    struct N { int x, z, y, flat; };
    std::vector<N> q; std::vector<int> seenAt(W * H, -1); int stampN = 0;
    for (int z = bs; z < H - bs; z++) for (int x = bs; x < W - bs; x++) {
      const rcCompactCell& c = chf->cells[x + z * W];
      for (int i = (int)c.index, ni = (int)(c.index + c.count); i < ni; i++) {
        if (chf->areas[i] == RC_NULL_AREA) continue;
        const rcCompactSpan& s = chf->spans[i];
        bool rim = false;
        for (int dir = 0; dir < 4 && !rim; dir++) {
          if (rcGetCon(s, dir) == RC_NOT_CONNECTED) rim = true;
          else {
            int ax = x + rcGetDirOffsetX(dir), az = z + rcGetDirOffsetY(dir);
            if (chf->areas[(int)chf->cells[ax + az * W].index + rcGetCon(s, dir)] == RC_NULL_AREA) rim = true;
          }
        }
        if (!rim) continue;
        int sy = (int)s.y;
        q.clear(); stampN++; q.push_back({ x, z, sy, 0 }); seenAt[x + z * W] = stampN;
        bool done = false;
        for (size_t h = 0; h < q.size() && !done && (int)q.size() < MAXV; h++) {
          N cur = q[h];
          for (int dir = 0; dir < 4 && !done; dir++) {
            int cx = cur.x + rcGetDirOffsetX(dir), cz = cur.z + rcGetDirOffsetY(dir);
            if (cx < bs || cz < bs || cx >= W - bs || cz >= H - bs) continue;
            if (seenAt[cx + cz * W] == stampN) continue;
            int floorY = -100000; bool blocked = false;
            for (rcSpan* sp = hf->spans[cx + cz * W]; sp; sp = sp->next) {
              int smax = (int)sp->smax;
              if (smax <= cur.y + wc && smax > floorY) floorY = smax;
            }
            if (floorY == -100000) continue;
            int top = (cur.y > floorY ? cur.y : floorY);
            for (rcSpan* sp = hf->spans[cx + cz * W]; sp; sp = sp->next) {
              int smin = (int)sp->smin, smax = (int)sp->smax;
              if (smax > floorY && smin < top + wh) { blocked = true; break; }
            }
            if (blocked) continue;
            int step = cur.y - floorY;
            if (step > maxDrop) continue;
            int flat = step >= DESC ? 0 : cur.flat + 1;
            if (flat > FLAT) continue;
            seenAt[cx + cz * W] = stampN;
            const rcCompactCell& lc = chf->cells[cx + cz * W]; bool walk = false;
            for (int j = (int)lc.index, nj = (int)(lc.index + lc.count); j < nj; j++)
              if ((int)chf->spans[j].y == floorY && chf->areas[j] != RC_NULL_AREA) walk = true;
            if (sy - floorY > wc) {
              if (walk) {
                short d[6] = { (short)(x - bs), (short)(z - bs), (short)sy, (short)(cx - bs), (short)(cz - bs), (short)floorY };
                drops.insert(drops.end(), d, d + 6); done = true; break;
              }
            } else if (walk) continue;   // still at the top: only over the rim itself, not back onto the mesh
            q.push_back({ cx, cz, floorY, flat });
          }
        }
        if (done) continue;
        // Not close by: straight down the slope like water, to the first walkable ground (a long
        // steep side of a mesa or a valley: you can walk down what you can't walk up).
        stampN++;
        int px = x, pz = z, py = sy, flat = 0;
        static const int DX[8] = { -1, 0, 1, 0, -1, 1, 1, -1 }, DZ[8] = { 0, 1, 0, -1, 1, 1, -1, -1 };
        for (int stepN = 0; stepN < 500 && !done; stepN++) {
          seenAt[px + pz * W] = stampN;
          int bx = -1, bz = -1, bestY = 100000; bool bwalk = false;
          for (int dir = 0; dir < 8; dir++) {
            int cx = px + DX[dir], cz = pz + DZ[dir];
            if (cx < bs || cz < bs || cx >= W - bs || cz >= H - bs) continue;
            if (seenAt[cx + cz * W] == stampN) continue;
            int floorY = -100000; bool blocked = false;
            for (rcSpan* sp = hf->spans[cx + cz * W]; sp; sp = sp->next) {
              int smax = (int)sp->smax;
              if (smax <= py + wc && smax > floorY) floorY = smax;
            }
            if (floorY == -100000 || floorY > py || py - floorY > maxDrop) continue;
            for (rcSpan* sp = hf->spans[cx + cz * W]; sp; sp = sp->next) {
              int smin = (int)sp->smin, smax = (int)sp->smax;
              if (smax > floorY && smin < py + wh) { blocked = true; break; }
            }
            if (blocked) continue;
            const rcCompactCell& lc = chf->cells[cx + cz * W]; bool walk = false;
            for (int j = (int)lc.index, nj = (int)(lc.index + lc.count); j < nj; j++)
              if ((int)chf->spans[j].y == floorY && chf->areas[j] != RC_NULL_AREA) walk = true;
            if (walk && sy - floorY <= wc) continue;   // back onto the top: not a way down
            if (floorY < bestY) { bestY = floorY; bx = cx; bz = cz; bwalk = walk; }
          }
          if (bx < 0) break;
          if (bwalk) {
            short d[6] = { (short)(x - bs), (short)(z - bs), (short)sy, (short)(bx - bs), (short)(bz - bs), (short)bestY };
            drops.insert(drops.end(), d, d + 6); done = true; break;
          }
          flat = (py - bestY >= DESC) ? 0 : flat + 1;
          if (flat > 6) break;
          px = bx; pz = bz; py = bestY;
        }
      }
    }
  }
  rcFreeHeightField(hf);
  rcBuildDistanceField(&ctx, *chf);
  rcBuildRegions(&ctx, *chf, cfg.borderSize, cfg.minRegionArea, cfg.mergeRegionArea);
  rcContourSet* cset = rcAllocContourSet();
  rcBuildContours(&ctx, *chf, cfg.maxSimplificationError, cfg.maxEdgeLen, *cset);
  rcPolyMesh* pm = rcAllocPolyMesh();
  FILE* o = fopen(argv[2], "wb");
  int zero = 0;
  if (cset->nconts == 0 || !rcBuildPolyMesh(&ctx, *cset, cfg.maxVertsPerPoly, *pm) || pm->npolys == 0) { fwrite(&zero, 4, 1, o); fwrite(&zero, 4, 1, o); fclose(o); return 0; }
  fwrite(&pm->nverts, 4, 1, o); fwrite(&pm->npolys, 4, 1, o); fwrite(&pm->nvp, 4, 1, o); fwrite(pm->bmin, 4, 3, o);
  fwrite(pm->verts, 2, pm->nverts * 3, o); fwrite(pm->polys, 2, pm->npolys * pm->nvp * 2, o); fwrite(pm->areas, 1, pm->npolys, o);
  int nd = (int)(drops.size() / 6); fwrite(&nd, 4, 1, o); if (nd) fwrite(drops.data(), 2, drops.size(), o);
  fclose(o);
  return 0;
}
