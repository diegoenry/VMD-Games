/*
 * Area voronoi (N3, decision 0023): the lipids' Voronoi areas, the twins of
 * lib/vmd/membrane.tcl's
 *
 *   cells  <-  _cells xs ys Lx Ly only  (with _clip)
 *     -> {areas {}}: an area a point of the first `only` ("" for every
 *     point); records voronoi, protein_area (through _areas,
 *     _areas_protein) and `membrane voronoi`
 *
 *   cells_oblique  <-  _cells_oblique xs ys a bx by only  (with _clip)
 *     -> {areas {}}, in an oblique periodic cell A = (a, 0), B = (bx, by)
 *
 * Each cell is the square of half-side R around its point clipped by the
 * bisectors of its neighbours, nearest first; the candidates are found in
 * the same grid cells in the same order, sorted as Tcl's lsort -real
 * sorts them (stable: of two as near, the one found first first), and
 * every vertex is made by the same arithmetic, so each area, as text, is
 * the Tcl procedure's. Registered in kit_area_voronoi only; the Tcl
 * procedures ask ::vmdkit::native::_twin first.
 */
#include "kit_native.h"

/* The grid of either kind: at most this many cells (beyond, the Tcl
 * procedure answers: its own list of cells would be as large). */
#define VOR_MAX_CELLS 40000000.0

/* --- candidates and polygons (freed by vor_free) ---------------------- */

typedef struct {
    double d2, dx, dy;
    size_t k; /* the order found in: lsort is stable */
} Cand;
typedef struct {
    Cand *v;
    size_t n, cap;
} Cands;
typedef struct {
    double *v;
    size_t n, cap; /* n values, two a vertex */
} Vals;
typedef struct {
    Cands cand;
    Vals poly, out;
} Work;

static void vor_free(Work *w) {
    free(w->cand.v);
    free(w->poly.v);
    free(w->out.v);
    memset(w, 0, sizeof(*w));
}

static int cand_push(Cands *c, double d2, double dx, double dy) {
    if (c->n == c->cap) {
        size_t cap = c->cap ? 2 * c->cap : 64;
        Cand *p = (Cand *)realloc(c->v, cap * sizeof(Cand));
        if (!p) return 0;
        c->v = p;
        c->cap = cap;
    }
    c->v[c->n].d2 = d2;
    c->v[c->n].dx = dx;
    c->v[c->n].dy = dy;
    c->v[c->n].k = c->n;
    c->n++;
    return 1;
}

static int vals_reserve(Vals *v, size_t n) {
    if (v->cap < n) {
        size_t cap = v->cap ? v->cap : 16;
        double *p;
        while (cap < n) cap *= 2;
        p = (double *)realloc(v->v, cap * sizeof(double));
        if (!p) return 0;
        v->v = p;
        v->cap = cap;
    }
    return 1;
}

/* lsort -real -stride 3 -index 0: by d2, ties in the order found. */
static int cand_cmp(const void *pa, const void *pb) {
    const Cand *a = (const Cand *)pa, *b = (const Cand *)pb;
    if (a->d2 < b->d2) return -1;
    if (a->d2 > b->d2) return 1;
    return a->k < b->k ? -1 : (a->k > b->k ? 1 : 0);
}

/*
 * _clip cand R: the square of half-side R around the origin clipped by the
 * bisectors of the candidates (nearest first); stops once no later
 * bisector can cut. The polygon in w->poly, the farthest vertex's squared
 * distance in *m2out. 0 when there is no memory.
 */
static int clip(Work *w, double R, double *m2out) {
    Vals *poly = &w->poly, *out = &w->out;
    double m2 = 2.0 * R * R;
    size_t i, j;
    if (!vals_reserve(poly, 8)) return 0;
    /* (Tcl's list -$R -$R $R -$R $R $R -$R $R: -R exactly) */
    poly->n = 8;
    poly->v[0] = -R; poly->v[1] = -R;
    poly->v[2] = R;  poly->v[3] = -R;
    poly->v[4] = R;  poly->v[5] = R;
    poly->v[6] = -R; poly->v[7] = R;
    for (i = 0; i < w->cand.n; ++i) {
        const double d2 = w->cand.v[i].d2, a = w->cand.v[i].dx, b = w->cand.v[i].dy;
        double h, px, py;
        int cut = 0, pin;
        Vals t;
        if (0.25 * d2 >= m2) break;
        h = 0.5 * d2;
        for (j = 0; j < poly->n; j += 2) {
            if (a * poly->v[j] + b * poly->v[j + 1] > h) { cut = 1; break; }
        }
        if (!cut) continue;
        /* (a vertex gives two points at most: a crossing and itself) */
        if (!vals_reserve(out, 2 * poly->n + 4)) return 0;
        out->n = 0;
        px = poly->v[poly->n - 2];
        py = poly->v[poly->n - 1];
        pin = a * px + b * py <= h;
        for (j = 0; j < poly->n; j += 2) {
            const double x = poly->v[j], y = poly->v[j + 1];
            const int in = a * x + b * y <= h;
            if (in != pin) {
                const double den = a * (x - px) + b * (y - py);
                if (den != 0) {
                    const double tt = (h - a * px - b * py) / den;
                    out->v[out->n++] = px + tt * (x - px);
                    out->v[out->n++] = py + tt * (y - py);
                }
            }
            if (in) {
                out->v[out->n++] = x;
                out->v[out->n++] = y;
            }
            px = x; py = y; pin = in;
        }
        t = *poly; *poly = *out; *out = t;
        if (poly->n < 6) break;
        m2 = 0.0;
        for (j = 0; j < poly->n; j += 2) {
            const double q = poly->v[j] * poly->v[j] + poly->v[j + 1] * poly->v[j + 1];
            if (q > m2) m2 = q;
        }
    }
    *m2out = m2;
    return 1;
}

/* The polygon's area: abs(0.5 * the shoelace sum), each term as Tcl's
 * A + px * y - x * py. */
static double area_of(const Vals *poly) {
    double A = 0.0, px, py;
    size_t j;
    if (poly->n >= 2) {
        px = poly->v[poly->n - 2];
        py = poly->v[poly->n - 1];
        for (j = 0; j < poly->n; j += 2) {
            const double x = poly->v[j], y = poly->v[j + 1];
            A = A + px * y - x * py;
            px = x; py = y;
        }
    }
    return fabs(0.5 * A);
}

static int sort_and_clip(Work *w, double R, double *m2) {
    if (w->cand.n > 1) qsort(w->cand.v, w->cand.n, sizeof(Cand), cand_cmp);
    return clip(w, R, m2);
}

/* The points of each grid cell in index order (as lappend made them):
 * cell q holds idx[start[q]] .. idx[start[q+1] - 1]. */
static int grid_of(KitScratch *sc, int ncell, const int *cellof, int n, int **start, int **idx) {
    int i, q, *fill;
    *start = (int *)kit_calloc(sc, (size_t)ncell + 1, sizeof(int));
    *idx = (int *)kit_alloc(sc, sizeof(int) * (size_t)n);
    fill = (int *)kit_alloc(sc, sizeof(int) * (size_t)ncell);
    if (!*start || !*idx || !fill) return 0;
    for (i = 0; i < n; ++i) (*start)[cellof[i] + 1]++;
    for (q = 0; q < ncell; ++q) (*start)[q + 1] += (*start)[q];
    memcpy(fill, *start, sizeof(int) * (size_t)ncell);
    for (i = 0; i < n; ++i) (*idx)[fill[cellof[i]]++] = i;
    return 1;
}

/* The arguments both twins share: the points and `only`. */
static int read_points(Tcl_Interp *interp, KitScratch *sc, const char *twin, Tcl_Obj *ox, Tcl_Obj *oy, Tcl_Obj *oonly,
                       KitDoubles *xs, KitDoubles *ys, int *only) {
    kit_size i;
    if (kit_doubles(interp, sc, ox, xs, 0) != TCL_OK) return TCL_ERROR;
    if (kit_doubles(interp, sc, oy, ys, 0) != TCL_OK) return TCL_ERROR;
    if (xs->n != ys->n || xs->n > 50000000) return kit_refuse(interp, twin, "x and y of different lengths");
    for (i = 0; i < xs->n; ++i) {
        if (!kit_usable(xs->v[i]) || !kit_usable(ys->v[i])) return kit_refuse(interp, twin, "a coordinate is not a finite number");
    }
    /* (only: "" for every point, else an integer, as llength gives it) */
    if (Tcl_GetCharLength(oonly) == 0) {
        *only = (int)xs->n;
    } else {
        if (kit_int(interp, oonly, only) != TCL_OK) return TCL_ERROR;
        if (*only > (int)xs->n) *only = (int)xs->n;
    }
    return TCL_OK;
}

/* {{} {}} for no point, {{area} {}} for one. */
static int few(Tcl_Interp *interp, kit_size n, double area) {
    Tcl_Obj *l = Tcl_NewListObj(0, NULL), *a = Tcl_NewListObj(0, NULL);
    if (n == 1) Tcl_ListObjAppendElement(NULL, a, Tcl_NewDoubleObj(area));
    Tcl_ListObjAppendElement(NULL, l, a);
    Tcl_ListObjAppendElement(NULL, l, Tcl_NewObj());
    Tcl_SetObjResult(interp, l);
    return TCL_OK;
}

static int answer(Tcl_Interp *interp, const double *areas, int only) {
    Tcl_Obj *l = Tcl_NewListObj(0, NULL), *a = Tcl_NewListObj(0, NULL);
    int i;
    for (i = 0; i < only; ++i) Tcl_ListObjAppendElement(NULL, a, Tcl_NewDoubleObj(areas[i]));
    Tcl_ListObjAppendElement(NULL, l, a);
    Tcl_ListObjAppendElement(NULL, l, Tcl_NewObj());
    Tcl_SetObjResult(interp, l);
    return TCL_OK;
}

/*
 * cells xs ys Lx Ly only
 *   xs ys: the points (numbers, integers too); Lx Ly: the box's sides
 *   (doubles: an integer side would make Lx / nx a floor division); only:
 *   "" or an integer, the cells of the first `only` points only.
 *   -> {areas {}}, as _cells.
 */
static int cells_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    Work w;
    KitDoubles xs, ys;
    double Lx, Ly, sp, half, R0, cs, cx, cy, hLx, hLy, *X, *Y, *areas;
    int n, only, nx, ny, i, *GX, *GY, *cellof, *start, *idx, code = TCL_ERROR;
    (void)cd;
    memset(&w, 0, sizeof(w));
    if (objc != 6) { Tcl_WrongNumArgs(interp, 1, objv, "xs ys Lx Ly only"); return TCL_ERROR; }
    if (read_points(interp, &sc, "cells", objv[1], objv[2], objv[5], &xs, &ys, &only) != TCL_OK) goto done;
    if (kit_double(interp, objv[3], &Lx, 0) != TCL_OK || kit_double(interp, objv[4], &Ly, 0) != TCL_OK) goto done;
    if (!(Lx > 0) || !(Ly > 0) || !kit_usable(Lx) || !kit_usable(Ly)) { kit_refuse(interp, "cells", "a bad box"); goto done; }
    n = (int)xs.n;
    if (n <= 1) { code = few(interp, xs.n, Lx * Ly); goto done; }
    sp = sqrt(Lx * Ly / (double)n);
    half = 0.5 * (Ly < Lx ? Ly : Lx);
    R0 = 2.5 * sp < half ? 2.5 * sp : half;
    cs = R0 / 2.0 > 1e-3 ? R0 / 2.0 : 1e-3;
    if (!(Lx / cs < VOR_MAX_CELLS) || !(Ly / cs < VOR_MAX_CELLS) || (double)kit_trunc(Lx / cs) * (double)kit_trunc(Ly / cs) > VOR_MAX_CELLS) {
        kit_refuse(interp, "cells", "a grid of too many cells"); goto done;
    }
    nx = kit_trunc(Lx / cs); if (nx < 1) nx = 1;
    ny = kit_trunc(Ly / cs); if (ny < 1) ny = 1;
    cx = Lx / nx; cy = Ly / ny;
    X = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    Y = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    GX = (int *)kit_alloc(&sc, sizeof(int) * (size_t)n);
    GY = (int *)kit_alloc(&sc, sizeof(int) * (size_t)n);
    cellof = (int *)kit_alloc(&sc, sizeof(int) * (size_t)n);
    areas = (double *)kit_alloc(&sc, sizeof(double) * (size_t)(only > 0 ? only : 1));
    if (!X || !Y || !GX || !GY || !cellof || !areas) { kit_no_memory(interp); goto done; }
    for (i = 0; i < n; ++i) {
        const double x = xs.v[i], y = ys.v[i];
        int gx, gy;
        X[i] = x - Lx * floor(x / Lx);
        Y[i] = y - Ly * floor(y / Ly);
        gx = kit_trunc(X[i] / cx); if (gx > nx - 1) gx = nx - 1;
        gy = kit_trunc(Y[i] / cy); if (gy > ny - 1) gy = ny - 1;
        GX[i] = gx; GY[i] = gy;
        cellof[i] = gy * nx + gx;
    }
    if (!grid_of(&sc, nx * ny, cellof, n, &start, &idx)) { kit_no_memory(interp); goto done; }
    hLx = 0.5 * Lx; hLy = 0.5 * Ly;
    for (i = 0; i < only; ++i) {
        const double xi = X[i], yi = Y[i];
        const int gx0 = GX[i], gy0 = GY[i];
        double R = R0, m2 = 0.0;
        for (;;) {
            const double R2 = R * R;
            const int kx = kit_trunc(ceil(R / cx)), ky = kit_trunc(ceil(R / cy));
            w.cand.n = 0;
            if (2 * kx + 1 <= nx && 2 * ky + 1 <= ny) {
                /* the grid cells around, each once: the neighbours' images
                 * across the box's edge shifted by a box length */
                int a, b;
                for (b = -ky; b <= ky; ++b) {
                    const int vy = gy0 + b, gy = kit_imod(vy, ny);
                    const double oy = (double)((vy - gy) / ny) * Ly - yi;
                    const int row = gy * nx;
                    for (a = -kx; a <= kx; ++a) {
                        const int vx = gx0 + a, gx = kit_imod(vx, nx);
                        const double ox = (double)((vx - gx) / nx) * Lx - xi;
                        const int q = row + gx;
                        int k;
                        for (k = start[q]; k < start[q + 1]; ++k) {
                            const int j = idx[k];
                            const double dx = X[j] + ox, dy = Y[j] + oy;
                            const double d2 = dx * dx + dy * dy;
                            if (d2 <= R2 && d2 > 1e-12 && !cand_push(&w.cand, d2, dx, dy)) { kit_no_memory(interp); goto done; }
                        }
                    }
                }
            } else {
                /* a radius near half the box: every point, minimum image */
                int j;
                for (j = 0; j < n; ++j) {
                    double dx = X[j] - xi, dy = Y[j] - yi, d2;
                    if (dx > hLx) dx = dx - Lx; else if (dx < -hLx) dx = dx + Lx;
                    if (dy > hLy) dy = dy - Ly; else if (dy < -hLy) dy = dy + Ly;
                    d2 = dx * dx + dy * dy;
                    if (d2 <= R2 && d2 > 1e-12 && !cand_push(&w.cand, d2, dx, dy)) { kit_no_memory(interp); goto done; }
                }
            }
            if (!sort_and_clip(&w, R, &m2)) { kit_no_memory(interp); goto done; }
            if (4.0 * m2 <= R2 * 1.000001) break;
            if (R >= half - 1e-9) {
                /* a cell reaching half the box: every point with its eight
                 * periodic images */
                int j, k2x, k2y;
                w.cand.n = 0;
                for (j = 0; j < n; ++j) {
                    double dx0 = X[j] - xi, dy0 = Y[j] - yi;
                    if (dx0 > hLx) dx0 = dx0 - Lx; else if (dx0 < -hLx) dx0 = dx0 + Lx;
                    if (dy0 > hLy) dy0 = dy0 - Ly; else if (dy0 < -hLy) dy0 = dy0 + Ly;
                    for (k2x = -1; k2x <= 1; ++k2x) {
                        for (k2y = -1; k2y <= 1; ++k2y) {
                            const double dx = dx0 + (double)k2x * Lx, dy = dy0 + (double)k2y * Ly;
                            const double d2 = dx * dx + dy * dy;
                            if (d2 > 1e-12 && !cand_push(&w.cand, d2, dx, dy)) { kit_no_memory(interp); goto done; }
                        }
                    }
                }
                if (!sort_and_clip(&w, Lx > Ly ? Lx : Ly, &m2)) { kit_no_memory(interp); goto done; }
                break;
            }
            R = R * 1.7 < half ? R * 1.7 : half;
        }
        areas[i] = area_of(&w.poly);
    }
    code = answer(interp, areas, only);
done:
    vor_free(&w);
    kit_scratch_free(&sc);
    return code;
}

/*
 * cells_oblique xs ys a bx by only
 *   the points; the cell's sides A = (a, 0), B = (bx, by) (doubles); only
 *   as cells'. -> {areas {}}, as _cells_oblique.
 */
static int cells_oblique_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    Work w;
    KitDoubles xs, ys;
    double a, bx, by, area, b, sing, sp, R0, cs, ha, hb, Rmax, t1, t2, *X, *Y, *areas;
    int n, only, nx, ny, i, *GX, *GY, *cellof, *start, *idx, code = TCL_ERROR;
    (void)cd;
    memset(&w, 0, sizeof(w));
    if (objc != 7) { Tcl_WrongNumArgs(interp, 1, objv, "xs ys a bx by only"); return TCL_ERROR; }
    if (read_points(interp, &sc, "cells_oblique", objv[1], objv[2], objv[6], &xs, &ys, &only) != TCL_OK) goto done;
    if (kit_double(interp, objv[3], &a, 0) != TCL_OK || kit_double(interp, objv[4], &bx, 0) != TCL_OK ||
        kit_double(interp, objv[5], &by, 0) != TCL_OK) goto done;
    if (!(a > 0) || !(by > 0) || !kit_usable(a) || !kit_usable(bx) || !kit_usable(by)) { kit_refuse(interp, "cells_oblique", "a bad cell"); goto done; }
    n = (int)xs.n;
    area = a * by;
    if (n <= 1) { code = few(interp, xs.n, area); goto done; }
    b = sqrt(bx * bx + by * by);
    sing = by / b;
    sp = sqrt(area / (double)n);
    R0 = 2.5 * sp;
    cs = R0 / 2.0 > 1e-3 ? R0 / 2.0 : 1e-3;
    if (!(a / cs < VOR_MAX_CELLS) || !(b / cs < VOR_MAX_CELLS) || (double)kit_trunc(a / cs) * (double)kit_trunc(b / cs) > VOR_MAX_CELLS) {
        kit_refuse(interp, "cells_oblique", "a grid of too many cells"); goto done;
    }
    nx = kit_trunc(a / cs); if (nx < 1) nx = 1;
    ny = kit_trunc(b / cs); if (ny < 1) ny = 1;
    ha = a * sing; hb = b * sing;
    /* (Tcl's ** of doubles is pow) */
    t1 = pow(a + bx, 2.0) + by * by;
    t2 = pow(a - bx, 2.0) + by * by;
    Rmax = sqrt(t1 > t2 ? t1 : t2);
    X = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    Y = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    GX = (int *)kit_alloc(&sc, sizeof(int) * (size_t)n);
    GY = (int *)kit_alloc(&sc, sizeof(int) * (size_t)n);
    cellof = (int *)kit_alloc(&sc, sizeof(int) * (size_t)n);
    areas = (double *)kit_alloc(&sc, sizeof(double) * (size_t)(only > 0 ? only : 1));
    if (!X || !Y || !GX || !GY || !cellof || !areas) { kit_no_memory(interp); goto done; }
    for (i = 0; i < n; ++i) {
        const double x = xs.v[i], y = ys.v[i];
        double sb = y / by, sa = (x - sb * bx) / a;
        int gx, gy;
        sa = sa - floor(sa);
        sb = sb - floor(sb);
        X[i] = sa * a + sb * bx;
        Y[i] = sb * by;
        gx = kit_trunc(sa * nx); if (gx > nx - 1) gx = nx - 1;
        gy = kit_trunc(sb * ny); if (gy > ny - 1) gy = ny - 1;
        GX[i] = gx; GY[i] = gy;
        cellof[i] = gy * nx + gx;
    }
    if (!grid_of(&sc, nx * ny, cellof, n, &start, &idx)) { kit_no_memory(interp); goto done; }
    for (i = 0; i < only; ++i) {
        const double xi = X[i], yi = Y[i];
        const int gx0 = GX[i], gy0 = GY[i];
        double R = R0 < Rmax ? R0 : Rmax, m2 = 0.0;
        for (;;) {
            const double R2 = R * R;
            const double ckx = ceil(R * nx / ha), cky = ceil(R * ny / hb);
            int kx, ky, j, k;
            /* (a disk spanning this many grid cells: beyond, the Tcl
             * procedure answers) */
            if (!(ckx < 100000.0) || !(cky < 100000.0) || (2.0 * ckx + 1.0) * (2.0 * cky + 1.0) > VOR_MAX_CELLS) {
                kit_refuse(interp, "cells_oblique", "a disk over too many grid cells"); goto done;
            }
            kx = kit_trunc(ckx); ky = kit_trunc(cky);
            w.cand.n = 0;
            for (j = -ky; j <= ky; ++j) {
                const int vy = gy0 + j, gy = kit_imod(vy, ny);
                const int sB = (vy - gy) / ny;
                const int row = gy * nx;
                for (k = -kx; k <= kx; ++k) {
                    const int vx = gx0 + k, gx = kit_imod(vx, nx);
                    const int sA = (vx - gx) / nx;
                    const double ox = (double)sA * a + (double)sB * bx - xi, oy = (double)sB * by - yi;
                    const int q = row + gx;
                    int p;
                    for (p = start[q]; p < start[q + 1]; ++p) {
                        const int m = idx[p];
                        const double dx = X[m] + ox, dy = Y[m] + oy;
                        const double d2 = dx * dx + dy * dy;
                        if (d2 <= R2 && d2 > 1e-12 && !cand_push(&w.cand, d2, dx, dy)) { kit_no_memory(interp); goto done; }
                    }
                }
            }
            if (!sort_and_clip(&w, R, &m2)) { kit_no_memory(interp); goto done; }
            if (4.0 * m2 <= R2 * 1.000001 || R >= Rmax) break;
            R = R * 1.7 < Rmax ? R * 1.7 : Rmax;
        }
        areas[i] = area_of(&w.poly);
    }
    code = answer(interp, areas, only);
done:
    vor_free(&w);
    kit_scratch_free(&sc);
    return code;
}

int kit_area_voronoi(Tcl_Interp *interp) {
    kit_twin(interp, "cells", cells_cmd);
    kit_twin(interp, "cells_oblique", cells_oblique_cmd);
    return TCL_OK;
}
