/*
 * Area protein (N3, decision 0023): the lipids' distances to the protein,
 * and its centre, the twins of lib/vmd/membrane.tcl's
 *
 *   pdist  <-  _pdist hx hy leaf PX PY PZ Lp Lq ob slab rmax
 *     (with _protein_sides and _pdist_every)
 *     -> a distance a lipid, "" beyond rmax and for a lipid in the middle;
 *     records pdist
 *
 *   pcentre  <-  _pcentre PX PY Lp Lq ob
 *     -> {cx cy}: the circular mean in the plane; records pcentre
 *
 * The protein's reference atoms on each side are those of _protein_sides
 * (within the slab, one per 1.5 Å cell, wrapped into the box, the first of
 * a cell kept); a head's nearest atom is looked for in the same rings of
 * cells in the same order, with the same arithmetic for each pair, so
 * each distance, as text, is the Tcl procedure's. Registered in
 * kit_area_protein only; the Tcl procedures ask ::vmdkit::native::_twin
 * first.
 */
#include "kit_native.h"

/* A grid of at most this many cells (beyond, the Tcl procedure answers:
 * its own lists would be as large). */
#define PROT_MAX_CELLS 40000000.0

/* --- the cells of _protein_sides: a set of {a b} keys ------------------ */

typedef struct {
    long long *a, *b;
    unsigned char *used;
    size_t cap; /* a power of two */
} KeySet;

static int keys_init(KitScratch *sc, KeySet *s, size_t n) {
    size_t cap = 16;
    while (cap < 2 * n + 16) cap *= 2;
    s->a = (long long *)kit_alloc(sc, sizeof(long long) * cap);
    s->b = (long long *)kit_alloc(sc, sizeof(long long) * cap);
    s->used = (unsigned char *)kit_calloc(sc, cap, 1);
    s->cap = cap;
    return s->a && s->b && s->used;
}

/* 1 when {a b} was not there (and is now). */
static int keys_add(KeySet *s, long long a, long long b) {
    unsigned long long h = (unsigned long long)a * 0x9E3779B97F4A7C15ULL ^ (unsigned long long)b * 0xC2B2AE3D27D4EB4FULL;
    size_t i;
    h ^= h >> 29;
    i = (size_t)h & (s->cap - 1);
    while (s->used[i]) {
        if (s->a[i] == a && s->b[i] == b) return 0;
        i = (i + 1) & (s->cap - 1);
    }
    s->used[i] = 1;
    s->a[i] = a;
    s->b[i] = b;
    return 1;
}

/* Tcl's % of wide integers: the sign of the divisor. */
static long long lmod(long long a, long long n) {
    long long r = a % n;
    return r < 0 ? r + n : r;
}

/* The protein's atoms of one side: x y of each, in order. */
typedef struct {
    double *x, *y;
    int n;
} Side;

/*
 * _protein_sides PX PY PZ slab 1.5 1 Lp Lq ob: the atoms within the slab,
 * wrapped into the box, one per 1.5 Å cell a side (the first of a cell),
 * above (z >= 0: u) and below (z <= 0: l) the midplane.
 */
static int sides(Tcl_Interp *interp, KitScratch *sc, const KitDoubles *PX, const KitDoubles *PY, const KitDoubles *PZ,
                 double slab, double Lp, double Lq, const KitCell *ob, Side *u, Side *l) {
    KeySet su, sl;
    int i, np = (int)PX->n;
    u->x = (double *)kit_alloc(sc, sizeof(double) * (size_t)np);
    u->y = (double *)kit_alloc(sc, sizeof(double) * (size_t)np);
    l->x = (double *)kit_alloc(sc, sizeof(double) * (size_t)np);
    l->y = (double *)kit_alloc(sc, sizeof(double) * (size_t)np);
    u->n = l->n = 0;
    if (!u->x || !u->y || !l->x || !l->y || !keys_init(sc, &su, (size_t)np) || !keys_init(sc, &sl, (size_t)np)) return kit_no_memory(interp);
    for (i = 0; i < np; ++i) {
        double x = PX->v[i], y = PY->v[i];
        const double z = PZ->v[i];
        long long ka, kb;
        if (z > slab || z < -slab) continue;
        if (!ob->oblique) {
            x = x - Lp * floor(x / Lp);
            y = y - Lq * floor(y / Lq);
        } else {
            double fa, fb;
            kit_frac(x, y, Lp, Lq, ob, &fa, &fb);
            kit_unfrac(fa - floor(fa), fb - floor(fb), Lp, Lq, ob, &x, &y);
        }
        ka = (long long)floor(x / 1.5);
        kb = (long long)floor(y / 1.5);
        if (z >= 0 && keys_add(&su, ka, kb)) { u->x[u->n] = x; u->y[u->n] = y; u->n++; }
        if (z <= 0 && keys_add(&sl, ka, kb)) { l->x[l->n] = x; l->y[l->n] = y; l->n++; }
    }
    return TCL_OK;
}

/* _pdist_every: every pair (an oblique cell, or a box too small for the
 * rings). */
static void every(KitList *out, const KitDoubles *hx, const KitDoubles *hy, const char *leaf, const Side *u, const Side *l,
                  double Lp, double Lq, const KitCell *ob, double best0) {
    int i, n = (int)hx->n;
    for (i = 0; i < n; ++i) {
        const double x = hx->v[i], y = hy->v[i];
        const Side *s;
        double best = best0;
        int k;
        if (leaf[i] == 'm') { kit_list_empty(out); continue; }
        s = leaf[i] == 'u' ? u : l;
        if (!ob->oblique) {
            for (k = 0; k < s->n; ++k) {
                const double px = s->x[k], py = s->y[k];
                const double dx = (px - x) - Lp * kit_round((px - x) / Lp);
                const double dy = (py - y) - Lq * kit_round((py - y) / Lq);
                const double d2 = dx * dx + dy * dy;
                if (d2 < best) best = d2;
            }
        } else {
            for (k = 0; k < s->n; ++k) {
                double d[3], d2;
                kit_mio(s->x[k] - x, s->y[k] - y, 0.0, ob, d);
                d2 = d[0] * d[0] + d[1] * d[1];
                if (d2 < best) best = d2;
            }
        }
        if (best < best0) kit_list_double(out, sqrt(best)); else kit_list_empty(out);
    }
}

/* One side's atoms in the grid's cells, in order (as lappend made them). */
static int side_grid(KitScratch *sc, const Side *s, int nx, int ny, double cx, double cy, int **start, int **idx) {
    int k, q, nc = nx * ny, *cellof, *fill;
    *start = (int *)kit_calloc(sc, (size_t)nc + 1, sizeof(int));
    *idx = (int *)kit_alloc(sc, sizeof(int) * (size_t)(s->n > 0 ? s->n : 1));
    cellof = (int *)kit_alloc(sc, sizeof(int) * (size_t)(s->n > 0 ? s->n : 1));
    fill = (int *)kit_alloc(sc, sizeof(int) * (size_t)nc);
    if (!*start || !*idx || !cellof || !fill) return 0;
    for (k = 0; k < s->n; ++k) {
        /* (an atom wrapped into the box: its cell within the grid, or on
         * its edge) */
        long long gx = (long long)(s->x[k] / cx), gy = (long long)(s->y[k] / cy);
        if (gx < 0) gx = 0; else if (gx >= nx) gx = nx - 1;
        if (gy < 0) gy = 0; else if (gy >= ny) gy = ny - 1;
        cellof[k] = (int)(gy * nx + gx);
        (*start)[cellof[k] + 1]++;
    }
    for (q = 0; q < nc; ++q) (*start)[q + 1] += (*start)[q];
    memcpy(fill, *start, sizeof(int) * (size_t)nc);
    for (k = 0; k < s->n; ++k) (*idx)[fill[cellof[k]]++] = k;
    return 1;
}

/*
 * pdist hx hy leaf PX PY PZ Lp Lq ob slab rmax
 *   hx hy: the heads (numbers); leaf: u, l or m a lipid; PX PY PZ: the
 *   protein's reference atoms in the plane and from the centre; Lp Lq: the
 *   box's sides (doubles); ob: _cell's list or ""; slab, rmax: numbers
 *   (integers too).
 *   -> a list: each lipid's in-plane distance to the nearest atom of its
 *   side, "" beyond rmax and for a lipid in the middle, as _pdist.
 */
static int pdist_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    KitDoubles hx, hy, PX, PY, PZ;
    KitCell ob;
    KitList out = {NULL, NULL};
    Side U, L;
    char *leaf = NULL;
    double Lp, Lq, slab, rmax, best0, w, nxd, nyd, cx, cy, cmin, ckd, wc = 0.0, hc = 0.0;
    int n, i, nx, ny, K, coarse, code = TCL_ERROR;
    long long mc = 0, nc2 = 0;
    int *start[2], *idx[2];
    unsigned char *CO[2] = {NULL, NULL};
    int *ring = NULL, *rstart = NULL;
    kit_size nl = 0;
    (void)cd;
    if (objc != 12) { Tcl_WrongNumArgs(interp, 1, objv, "hx hy leaf PX PY PZ Lp Lq ob slab rmax"); return TCL_ERROR; }
    if (kit_doubles(interp, &sc, objv[1], &hx, 0) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[2], &hy, 0) != TCL_OK) goto done;
    if (kit_letters(interp, &sc, objv[3], &leaf, &nl) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[4], &PX, 0) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[5], &PY, 0) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[6], &PZ, 0) != TCL_OK) goto done;
    if (kit_double(interp, objv[7], &Lp, 0) != TCL_OK || kit_double(interp, objv[8], &Lq, 0) != TCL_OK) goto done;
    if (kit_cell(interp, objv[9], &ob) != TCL_OK) goto done;
    if (kit_double(interp, objv[10], &slab, 1) != TCL_OK || kit_double(interp, objv[11], &rmax, 1) != TCL_OK) goto done;
    if (hx.n != nl || hy.n != nl || nl > 50000000) { kit_refuse(interp, "pdist", "heads and leaflets of different lengths"); goto done; }
    if (PX.n != PY.n || PX.n != PZ.n || PX.n > 50000000) { kit_refuse(interp, "pdist", "the protein's x, y and z of different lengths"); goto done; }
    if (!(Lp > 0) || !(Lq > 0) || !kit_usable(Lp) || !kit_usable(Lq)) { kit_refuse(interp, "pdist", "a bad box"); goto done; }
    /* (rmax and slab: rmax * rmax exact, as Tcl's for an integer) */
    if (!(rmax > 0) || !(rmax < 1e6) || !kit_usable(slab)) { kit_refuse(interp, "pdist", "a bad rmax or slab"); goto done; }
    n = (int)nl;
    for (i = 0; i < n; ++i) {
        if (leaf[i] != 'u' && leaf[i] != 'l' && leaf[i] != 'm') { kit_refuse(interp, "pdist", "a leaflet is u, l or m"); goto done; }
        if (!kit_usable(hx.v[i]) || !kit_usable(hy.v[i])) { kit_refuse(interp, "pdist", "a coordinate is not a finite number"); goto done; }
    }
    for (i = 0; i < (int)PX.n; ++i) {
        if (!kit_usable(PX.v[i]) || !kit_usable(PY.v[i]) || !kit_usable(PZ.v[i])) { kit_refuse(interp, "pdist", "a coordinate is not a finite number"); goto done; }
    }
    if (sides(interp, &sc, &PX, &PY, &PZ, slab, Lp, Lq, &ob, &U, &L) != TCL_OK) goto done;
    best0 = rmax * rmax;
    kit_list_begin(&out);
    w = 0.5 * rmax > 2.0 ? 0.5 * rmax : 2.0;
    nxd = Lp / w; nyd = Lq / w;
    if (ob.oblique || !(nxd < PROT_MAX_CELLS) || !(nyd < PROT_MAX_CELLS)) {
        if (!ob.oblique) { kit_refuse(interp, "pdist", "a grid of too many cells"); goto done; }
        every(&out, &hx, &hy, leaf, &U, &L, Lp, Lq, &ob, best0);
        code = kit_list_end(interp, &out);
        goto done;
    }
    nx = kit_trunc(nxd); if (nx < 1) nx = 1;
    ny = kit_trunc(nyd); if (ny < 1) ny = 1;
    cx = Lp / (double)nx; cy = Lq / (double)ny;
    cmin = cx < cy ? cx : cy;
    /* rings out to rmax, and one more for a head or atom on a cell's edge */
    ckd = ceil(rmax / cmin);
    if (!(ckd < 1e6)) { kit_refuse(interp, "pdist", "too many rings"); goto done; }
    K = kit_trunc(ckd) + 1;
    if (2 * K + 1 > nx || 2 * K + 1 > ny) {
        every(&out, &hx, &hy, leaf, &U, &L, Lp, Lq, &ob, best0);
        code = kit_list_end(interp, &out);
        goto done;
    }
    if ((double)nx * (double)ny > PROT_MAX_CELLS) { kit_refuse(interp, "pdist", "a grid of too many cells"); goto done; }
    if (!side_grid(&sc, &U, nx, ny, cx, cy, &start[0], &idx[0]) || !side_grid(&sc, &L, nx, ny, cx, cy, &start[1], &idx[1])) {
        kit_no_memory(interp); goto done;
    }
    /* a coarse grid of cells more than rmax wide: a head with no atom in
     * the 3 x 3 coarse cells around its own has none within rmax */
    {
        const double mcd = Lp / (rmax + 1.0), ncd = Lq / (rmax + 1.0);
        if (!(mcd < PROT_MAX_CELLS) || !(ncd < PROT_MAX_CELLS)) { kit_refuse(interp, "pdist", "a grid of too many cells"); goto done; }
        mc = (long long)mcd; nc2 = (long long)ncd;
    }
    coarse = mc >= 3 && nc2 >= 3;
    if (coarse) {
        int s;
        if ((double)mc * (double)nc2 > PROT_MAX_CELLS) { kit_refuse(interp, "pdist", "a grid of too many cells"); goto done; }
        wc = Lp / (double)mc; hc = Lq / (double)nc2;
        for (s = 0; s < 2; ++s) {
            const Side *sd = s == 0 ? &U : &L;
            int k;
            CO[s] = (unsigned char *)kit_calloc(&sc, (size_t)(mc * nc2), 1);
            if (!CO[s]) { kit_no_memory(interp); goto done; }
            for (k = 0; k < sd->n; ++k) {
                long long a = (long long)(sd->x[k] / wc), b = (long long)(sd->y[k] / hc);
                if (a < 0) a = 0;
                if (a > mc - 1) a = mc - 1;
                if (b < 0) b = 0;
                if (b > nc2 - 1) b = nc2 - 1;
                CO[s][b * mc + a] = 1;
            }
        }
    }
    /* the rings: ring 0 the cell itself; ring r the cells r away, a over b
     * as the Tcl procedure lists them */
    {
        int r, a, b, m = 0;
        rstart = (int *)kit_alloc(&sc, sizeof(int) * ((size_t)K + 2));
        ring = (int *)kit_alloc(&sc, sizeof(int) * 2 * ((size_t)(2 * K + 1) * (size_t)(2 * K + 1)));
        if (!rstart || !ring) { kit_no_memory(interp); goto done; }
        rstart[0] = 0;
        ring[m++] = 0; ring[m++] = 0;
        rstart[1] = m;
        for (r = 1; r <= K; ++r) {
            for (a = -r; a <= r; ++a) {
                for (b = -r; b <= r; ++b) {
                    const int aa = a < 0 ? -a : a, bb = b < 0 ? -b : b;
                    if ((aa > bb ? aa : bb) == r) { ring[m++] = a; ring[m++] = b; }
                }
            }
            rstart[r + 1] = m;
        }
    }
    for (i = 0; i < n; ++i) {
        const double x = hx.v[i], y = hy.v[i];
        const int s = leaf[i] == 'u' ? 0 : 1;
        const Side *sd = s == 0 ? &U : &L;
        double best, lim;
        long long g0x, g0y;
        int gx0, gy0, r;
        if (leaf[i] == 'm') { kit_list_empty(&out); continue; }
        if (coarse) {
            static const int nine[18] = {0, 0, -1, -1, -1, 0, -1, 1, 0, -1, 0, 1, 1, -1, 1, 0, 1, 1};
            long long a0 = (long long)(x / wc), b0 = (long long)(y / hc);
            int near = 0, k;
            if (a0 < 0) a0 = 0;
            if (a0 > mc - 1) a0 = mc - 1;
            if (b0 < 0) b0 = 0;
            if (b0 > nc2 - 1) b0 = nc2 - 1;
            for (k = 0; k < 18; k += 2) {
                if (CO[s][lmod(b0 + nine[k + 1], nc2) * mc + lmod(a0 + nine[k], mc)]) { near = 1; break; }
            }
            if (!near) { kit_list_empty(&out); continue; }
        }
        g0x = (long long)(x / cx); g0y = (long long)(y / cy);
        if (g0x < 0) g0x = 0; else if (g0x >= nx) g0x = nx - 1;
        if (g0y < 0) g0y = 0; else if (g0y >= ny) g0y = ny - 1;
        gx0 = (int)g0x; gy0 = (int)g0y;
        best = best0;
        lim = best0 + 1e-6;
        for (r = 0; r <= K; ++r) {
            int p;
            /* an atom of ring r is (r - 1) cells away at least */
            if (r >= 2 && ((double)(r - 1) * cmin - 1e-6) * ((double)(r - 1) * cmin - 1e-6) >= best) break;
            for (p = rstart[r]; p < rstart[r + 1]; p += 2) {
                const int vx = gx0 + ring[p], vy = gy0 + ring[p + 1];
                const int gx = kit_imod(vx, nx), gy = kit_imod(vy, ny);
                const double ox = (double)((vx - gx) / nx) * Lp - x, oy = (double)((vy - gy) / ny) * Lq - y;
                const int q = gy * nx + gx;
                int k;
                for (k = start[s][q]; k < start[s][q + 1]; ++k) {
                    const int j = idx[s][k];
                    const double px = sd->x[j], py = sd->y[j];
                    double dx, dy, d2;
                    if ((px + ox) * (px + ox) + (py + oy) * (py + oy) >= lim) continue;
                    dx = (px - x) - Lp * kit_round((px - x) / Lp);
                    dy = (py - y) - Lq * kit_round((py - y) / Lq);
                    d2 = dx * dx + dy * dy;
                    if (d2 < best) { best = d2; lim = d2 + 1e-6; }
                }
            }
        }
        if (best < best0) kit_list_double(&out, sqrt(best)); else kit_list_empty(&out);
    }
    code = kit_list_end(interp, &out);
done:
    kit_list_drop(&out);
    kit_scratch_free(&sc);
    return code;
}

/*
 * pcentre PX PY Lp Lq ob
 *   the protein's reference atoms in the plane (numbers); Lp Lq the box's
 *   sides; ob _cell's list or "".
 *   -> {cx cy}: their circular mean, in the box (through the cell's
 *   fractions in an oblique cell), as _pcentre.
 */
static int pcentre_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    KitDoubles PX, PY;
    KitCell ob;
    KitList out = {NULL, NULL};
    double Lp, Lq, x, y;
    kit_size i;
    int code = TCL_ERROR;
    (void)cd;
    if (objc != 6) { Tcl_WrongNumArgs(interp, 1, objv, "PX PY Lp Lq ob"); return TCL_ERROR; }
    if (kit_doubles(interp, &sc, objv[1], &PX, 0) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[2], &PY, 0) != TCL_OK) goto done;
    if (kit_double(interp, objv[3], &Lp, 0) != TCL_OK || kit_double(interp, objv[4], &Lq, 0) != TCL_OK) goto done;
    if (kit_cell(interp, objv[5], &ob) != TCL_OK) goto done;
    if (PX.n != PY.n) { kit_refuse(interp, "pcentre", "x and y of different lengths"); goto done; }
    if (!(Lp > 0) || !(Lq > 0) || !kit_usable(Lp) || !kit_usable(Lq)) { kit_refuse(interp, "pcentre", "a bad box"); goto done; }
    for (i = 0; i < PX.n; ++i) {
        if (!kit_usable(PX.v[i]) || !kit_usable(PY.v[i])) { kit_refuse(interp, "pcentre", "a coordinate is not a finite number"); goto done; }
    }
    if (!ob.oblique) {
        /* (MembraneView's arithmetic, as it is) */
        const double kx = 6.283185307179586 / Lp, ky = 6.283185307179586 / Lq;
        double cx = 0.0, sx = 0.0, cy = 0.0, sy = 0.0;
        for (i = 0; i < PX.n; ++i) {
            cx = cx + cos(kx * PX.v[i]); sx = sx + sin(kx * PX.v[i]);
            cy = cy + cos(ky * PY.v[i]); sy = sy + sin(ky * PY.v[i]);
        }
        x = atan2(sx, cx) / kx; y = atan2(sy, cy) / ky;
        x = x - Lp * floor(x / Lp);
        y = y - Lq * floor(y / Lq);
    } else {
        const double k = 6.283185307179586;
        double ca = 0.0, sa = 0.0, cb = 0.0, sb = 0.0, fa, fb;
        for (i = 0; i < PX.n; ++i) {
            kit_frac(PX.v[i], PY.v[i], Lp, Lq, &ob, &fa, &fb);
            ca = ca + cos(k * fa); sa = sa + sin(k * fa);
            cb = cb + cos(k * fb); sb = sb + sin(k * fb);
        }
        fa = atan2(sa, ca) / k; fb = atan2(sb, cb) / k;
        kit_unfrac(fa - floor(fa), fb - floor(fb), Lp, Lq, &ob, &x, &y);
    }
    kit_list_begin(&out);
    kit_list_double(&out, x);
    kit_list_double(&out, y);
    code = kit_list_end(interp, &out);
done:
    kit_list_drop(&out);
    kit_scratch_free(&sc);
    return code;
}

int kit_area_protein(Tcl_Interp *interp) {
    kit_twin(interp, "pdist", pdist_cmd);
    kit_twin(interp, "pcentre", pcentre_cmd);
    return TCL_OK;
}
