/*
 * Area surfaces (N3, decision 0023): the leaflets' smooth surfaces, the
 * twins of membrane.tcl's
 *   _sfit          (with _sheights, _sfill)  -> sfit
 *   _sfit_oblique  (with _sheights, _sfill)  -> sfit_oblique
 *   _area_factors  (with _slopes, _sgradient, _sneighbours) -> area_factors
 *   _refine                                   -> refine
 * each its Tcl procedure's arithmetic, operation for operation, so that
 * its answer, as text, is the Tcl procedure's (records surface,
 * surface_empty, surface_area, and the profiles' local midplane).
 */
#include "kit_native.h"


/* A number Tcl's int(floor(v)) gives exactly in 64 bits (and the twins'
 * loops stay small). */
static int small_floor(double v) { return isfinite(v) && fabs(v) < 1e15; }


/* Numbers a twin takes: finite and below 1e12 in size. */
static int all_usable(const KitDoubles *d) {
    kit_size i;
    for (i = 0; i < d->n; ++i) {
        if (!kit_usable(d->v[i])) return 0;
    }
    return 1;
}

/* A list of doubles as a Tcl list (no "" in it). */
static Tcl_Obj *doubles_obj(const double *v, long long n) {
    Tcl_Obj *l = Tcl_NewListObj(0, NULL);
    long long i;
    for (i = 0; i < n; ++i) Tcl_ListObjAppendElement(NULL, l, Tcl_NewDoubleObj(v[i]));
    return l;
}

/*
 * _sheights, then _sfill when a node is empty: h the heights, the count of
 * empty nodes returned. (_sfill: nodes without a value take the mean of
 * their neighbours that have one, layer by layer, the 8 neighbours in the
 * Tcl procedure's order; those left without one are 0.0.)
 */
static int heights(KitScratch *sc, const double *S0, const double *S1, int nx, int ny, double *h, int *empty) {
    static const int off[16] = {-1, 0, 1, 0, 0, -1, 0, 1, -1, -1, 1, 1, -1, 1, 1, -1};
    long long nc = (long long)nx * ny, q;
    char *has, *nhas;
    double *nh;
    int pass, e = 0;
    has = (char *)kit_alloc(sc, (size_t)nc);
    if (!has) return 0;
    for (q = 0; q < nc; ++q) {
        if (S0[q] > 1e-3) { h[q] = S1[q] / S0[q]; has[q] = 1; } else { h[q] = 0.0; has[q] = 0; ++e; }
    }
    *empty = e;
    if (!e) return 1;
    nh = (double *)kit_alloc(sc, sizeof(double) * (size_t)nc);
    nhas = (char *)kit_alloc(sc, (size_t)nc);
    if (!nh || !nhas) return 0;
    for (pass = 0; pass < nx + ny; ++pass) {
        long long filled = 0;
        int left = 0;
        for (q = 0; q < nc; ++q) if (!has[q]) { left = 1; break; }
        if (!left) return 1;
        memcpy(nh, h, sizeof(double) * (size_t)nc);
        memcpy(nhas, has, (size_t)nc);
        for (q = 0; q < nc; ++q) {
            long long x, y;
            double s = 0.0;
            int n = 0, k;
            if (has[q]) continue;
            x = q % nx; y = q / nx;
            for (k = 0; k < 16; k += 2) {
                long long j = kit_imod64(y + off[k + 1], ny) * nx + kit_imod64(x + off[k], nx);
                if (has[j]) { s = s + h[j]; ++n; }
            }
            if (n) { nh[q] = s / n; nhas[q] = 1; ++filled; }
        }
        memcpy(h, nh, sizeof(double) * (size_t)nc);
        memcpy(has, nhas, (size_t)nc);
        if (!filled) break;
    }
    for (q = 0; q < nc; ++q) if (!has[q]) h[q] = 0.0;
    return 1;
}

/* {heights empty}, the answer of _sfit and _sfit_oblique. */
static int heights_answer(Tcl_Interp *interp, KitScratch *sc, const double *S0, const double *S1, int nx, int ny) {
    long long nc = (long long)nx * ny;
    double *h = (double *)kit_alloc(sc, sizeof(double) * (size_t)nc);
    int empty = 0;
    KitList out = {NULL, NULL};
    if (!h || !heights(sc, S0, S1, nx, ny, h, &empty)) return kit_no_memory(interp);
    kit_list_begin(&out);
    kit_list_obj(&out, doubles_obj(h, nc));
    kit_list_int(&out, empty);
    return kit_list_end(interp, &out);
}

/* The grid's sides: nodes, at least 1 a side, at most 1e7 in all. */
static int grid_sides(Tcl_Interp *interp, const char *twin, Tcl_Obj *a, Tcl_Obj *b, int *nx, int *ny) {
    if (kit_int(interp, a, nx) != TCL_OK || kit_int(interp, b, ny) != TCL_OK) return TCL_ERROR;
    if (*nx < 1 || *ny < 1 || (long long)*nx * *ny > 10000000) return kit_refuse(interp, twin, "a grid of fewer than 1 or more than 1e7 nodes");
    return TCL_OK;
}

/* A width and the kernel's cut: numbers above 0 (an integer width stays
 * exact: at most 1e6). */
static int width_and_cut(Tcl_Interp *interp, const char *twin, Tcl_Obj *s, Tcl_Obj *c, double *sigma, double *cut) {
    if (kit_double(interp, s, sigma, 1) != TCL_OK || kit_double(interp, c, cut, 1) != TCL_OK) return TCL_ERROR;
    if (!(*sigma > 0) || !(*sigma <= 1e6) || !(*cut > 0) || !(*cut <= 1e6)) return kit_refuse(interp, twin, "a width or cut that is not a number above 0");
    return TCL_OK;
}

/*
 * sfit xs ys zs Lp Lq nx ny sigma cut
 *   _sfit's: the points (lists of one length), the box's sides (doubles),
 *   the grid's nodes (integers), the kernel's width and its cut (in widths:
 *   surf_cut).
 *   -> {heights empty}: nx*ny heights, node (ix, iy) at iy*nx + ix; the
 *   count of nodes no point reached, filled from their neighbours.
 */
static int sfit_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    KitDoubles xs, ys, zs;
    double Lp, Lq, sigma, cut, cx, cy, ax, ay, *S0, *S1, *wx;
    long long kx, ky, *qx, nc;
    int nx, ny, code = TCL_ERROR;
    kit_size p;
    (void)cd;
    if (objc != 10) { Tcl_WrongNumArgs(interp, 1, objv, "xs ys zs Lp Lq nx ny sigma cut"); return TCL_ERROR; }
    if (kit_doubles(interp, &sc, objv[1], &xs, 0) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[2], &ys, 0) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[3], &zs, 0) != TCL_OK) goto done;
    /* (an integer side would make Lp / nx a floor division) */
    if (kit_double(interp, objv[4], &Lp, 0) != TCL_OK || kit_double(interp, objv[5], &Lq, 0) != TCL_OK) goto done;
    if (grid_sides(interp, "sfit", objv[6], objv[7], &nx, &ny) != TCL_OK) goto done;
    if (width_and_cut(interp, "sfit", objv[8], objv[9], &sigma, &cut) != TCL_OK) goto done;
    if (xs.n != ys.n || xs.n != zs.n) { kit_refuse(interp, "sfit", "points of different lengths"); goto done; }
    if (!(Lp > 0) || !(Lq > 0) || !kit_usable(Lp) || !kit_usable(Lq)) { kit_refuse(interp, "sfit", "a bad box"); goto done; }
    if (!all_usable(&xs) || !all_usable(&ys) || !all_usable(&zs)) { kit_refuse(interp, "sfit", "a coordinate is not a finite number"); goto done; }
    nc = (long long)nx * ny;
    cx = Lp / nx; cy = Lq / ny;
    {
        double tx = ceil(cut * sigma / cx), ty = ceil(cut * sigma / cy);
        if (!(tx >= 0 && tx <= 100000) || !(ty >= 0 && ty <= 100000)) { kit_refuse(interp, "sfit", "a width of too many nodes"); goto done; }
        kx = (long long)tx; ky = (long long)ty;
    }
    ax = 0.5 * cx * cx / (sigma * sigma); ay = 0.5 * cy * cy / (sigma * sigma);
    S0 = (double *)kit_calloc(&sc, (size_t)nc, sizeof(double));
    S1 = (double *)kit_calloc(&sc, (size_t)nc, sizeof(double));
    wx = (double *)kit_alloc(&sc, sizeof(double) * (size_t)(2 * kx + 1));
    qx = (long long *)kit_alloc(&sc, sizeof(long long) * (size_t)(2 * kx + 1));
    if (!S0 || !S1 || !wx || !qx) { kit_no_memory(interp); goto done; }
    for (p = 0; p < xs.n; ++p) {
        double x = xs.v[p], y = ys.v[p], z = zs.v[p];
        double fx = x / cx - 0.5, fy = y / cy - 0.5;
        long long ix, iy, a, b, m;
        if (!small_floor(fx + 0.5) || !small_floor(fy + 0.5)) { kit_refuse(interp, "sfit", "a point too far from the box"); goto done; }
        ix = (long long)floor(fx + 0.5); iy = (long long)floor(fy + 0.5);
        for (a = ix - kx, m = 0; a <= ix + kx; ++a, ++m) {
            double d = (double)a - fx;
            wx[m] = exp(-ax * d * d);
            qx[m] = kit_imod64(a, nx);
        }
        for (b = iy - ky; b <= iy + ky; ++b) {
            double d = (double)b - fy;
            double wy = exp(-ay * d * d), wz = wy * z;
            long long row = kit_imod64(b, ny) * nx;
            for (m = 0; m <= 2 * kx; ++m) {
                long long j = row + qx[m];
                S0[j] = S0[j] + wy * wx[m];
                S1[j] = S1[j] + wz * wx[m];
            }
        }
    }
    code = heights_answer(interp, &sc, S0, S1, nx, ny);
done:
    kit_scratch_free(&sc);
    return code;
}

/*
 * sfit_oblique fa fb zs a b g nx ny sigma cut
 *   _sfit_oblique's: the points as fractions of the cell's sides, their
 *   heights; the sides a and b and their angle g (degrees); nx ny sigma
 *   cut as sfit's.
 *   -> as sfit's.
 */
static int sfit_oblique_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    KitDoubles fa, fb, zs;
    double a, b, g, sigma, cut, r, cs, sn, cx, cy, k2, *S0, *S1, *us;
    long long kx, ky, *qx, nc;
    int nx, ny, code = TCL_ERROR;
    kit_size p;
    (void)cd;
    if (objc != 11) { Tcl_WrongNumArgs(interp, 1, objv, "fa fb zs a b g nx ny sigma cut"); return TCL_ERROR; }
    if (kit_doubles(interp, &sc, objv[1], &fa, 0) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[2], &fb, 0) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[3], &zs, 0) != TCL_OK) goto done;
    /* (a, b and g may be integers: double(a) / nx, g * 0.0174…) */
    if (kit_double(interp, objv[4], &a, 1) != TCL_OK || kit_double(interp, objv[5], &b, 1) != TCL_OK ||
        kit_double(interp, objv[6], &g, 1) != TCL_OK) goto done;
    if (grid_sides(interp, "sfit_oblique", objv[7], objv[8], &nx, &ny) != TCL_OK) goto done;
    if (width_and_cut(interp, "sfit_oblique", objv[9], objv[10], &sigma, &cut) != TCL_OK) goto done;
    if (fa.n != fb.n || fa.n != zs.n) { kit_refuse(interp, "sfit_oblique", "points of different lengths"); goto done; }
    if (!(a > 0) || !(b > 0) || !kit_usable(a) || !kit_usable(b) || !kit_usable(g)) { kit_refuse(interp, "sfit_oblique", "a bad cell"); goto done; }
    if (!all_usable(&fa) || !all_usable(&fb) || !all_usable(&zs)) { kit_refuse(interp, "sfit_oblique", "a coordinate is not a finite number"); goto done; }
    nc = (long long)nx * ny;
    r = g * 0.017453292519943295;
    cs = cos(r); sn = sin(r);
    if (!(sn > 0)) { kit_refuse(interp, "sfit_oblique", "a cell's angle whose sine is not above 0"); goto done; }
    cx = a / nx; cy = b / ny;
    {
        double tx = ceil(cut * sigma / (cx * sn)), ty = ceil(cut * sigma / (cy * sn));
        if (!(tx >= 0 && tx <= 100000) || !(ty >= 0 && ty <= 100000)) { kit_refuse(interp, "sfit_oblique", "a width of too many nodes"); goto done; }
        kx = (long long)tx; ky = (long long)ty;
    }
    k2 = 0.5 / (sigma * sigma);
    S0 = (double *)kit_calloc(&sc, (size_t)nc, sizeof(double));
    S1 = (double *)kit_calloc(&sc, (size_t)nc, sizeof(double));
    us = (double *)kit_alloc(&sc, sizeof(double) * (size_t)(2 * kx + 1));
    qx = (long long *)kit_alloc(&sc, sizeof(long long) * (size_t)(2 * kx + 1));
    if (!S0 || !S1 || !us || !qx) { kit_no_memory(interp); goto done; }
    for (p = 0; p < fa.n; ++p) {
        double sa = fa.v[p], sb = fb.v[p], z = zs.v[p];
        double fx = sa * nx - 0.5, fy = sb * ny - 0.5;
        long long ix, iy, i, j, m;
        if (!small_floor(fx + 0.5) || !small_floor(fy + 0.5)) { kit_refuse(interp, "sfit_oblique", "a point too far from the cell"); goto done; }
        ix = (long long)floor(fx + 0.5); iy = (long long)floor(fy + 0.5);
        for (i = ix - kx, m = 0; i <= ix + kx; ++i, ++m) {
            us[m] = ((double)i - fx) * cx;
            qx[m] = kit_imod64(i, nx);
        }
        for (j = iy - ky; j <= iy + ky; ++j) {
            double v = ((double)j - fy) * cy;
            double vv = v * v, vc = 2.0 * v * cs;
            long long row = kit_imod64(j, ny) * nx;
            for (m = 0; m <= 2 * kx; ++m) {
                double u = us[m];
                double w = exp(-k2 * (u * u + vv + u * vc));
                long long k = row + qx[m];
                S0[k] = S0[k] + w;
                S1[k] = S1[k] + w * z;
            }
        }
    }
    code = heights_answer(interp, &sc, S0, S1, nx, ny);
done:
    kit_scratch_free(&sc);
    return code;
}

/*
 * _sgradient: first derivatives along the grid's two directions, nodes dx
 * and dy apart, fourth-order central differences, periodic (_sneighbours'
 * indices), into hx and hy.
 */
static void gradient(const double *h, int nx, int ny, double dx, double dy, double *hx, double *hy) {
    double fx = 1.0 / (12.0 * dx), fy = 1.0 / (12.0 * dy);
    long long y, x;
    for (y = 0; y < ny; ++y) {
        long long r = y * nx;
        long long yp = kit_imod64(y + 1, ny) * nx, ym = kit_imod64(y - 1, ny) * nx;
        long long ypp = kit_imod64(y + 2, ny) * nx, ymm = kit_imod64(y - 2, ny) * nx;
        for (x = 0; x < nx; ++x) {
            long long q = r + x;
            long long a = r + kit_imod64(x + 1, nx), b = r + kit_imod64(x - 1, nx);
            long long c = r + kit_imod64(x + 2, nx), d = r + kit_imod64(x - 2, nx);
            hx[q] = (8.0 * (h[a] - h[b]) - h[c] + h[d]) * fx;
            hy[q] = (8.0 * (h[yp + x] - h[ym + x]) - h[ypp + x] + h[ymm + x]) * fy;
        }
    }
}

/* _slopes: {hx hy} in the plane, an oblique cell's derivatives along its
 * sides turned into x and y. */
static void slopes(const double *h, int nx, int ny, double Lp, double Lq, const KitCell *c, double *hx, double *hy) {
    long long q, nc = (long long)nx * ny;
    double sn, cs;
    if (!c->oblique) { gradient(h, nx, ny, Lp / nx, Lq / ny, hx, hy); return; }
    sn = c->by / c->b; cs = c->bx / c->b;
    gradient(h, nx, ny, c->a / (double)nx, c->b / (double)ny, hx, hy);
    for (q = 0; q < nc; ++q) hy[q] = (hy[q] - hx[q] * cs) / sn;
}

/*
 * area_factors zu zl nx ny Lp Lq ob
 *   _area_factors': the upper and lower surfaces (nx*ny heights each), the
 *   grid, the box's sides (doubles) and its cell (_cell's, or "").
 *   -> {upper lower midplane}: the means of sqrt(1 + hx² + hy²).
 */
static int area_factors_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    KitDoubles zu, zl;
    KitCell cell;
    KitList out = {NULL, NULL};
    double Lp, Lq, su = 0.0, sl = 0.0, sm = 0.0, n, *ux, *uy, *lx, *ly;
    long long q, nc;
    int nx, ny, code = TCL_ERROR;
    (void)cd;
    if (objc != 8) { Tcl_WrongNumArgs(interp, 1, objv, "zu zl nx ny Lp Lq ob"); return TCL_ERROR; }
    if (kit_doubles(interp, &sc, objv[1], &zu, 0) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[2], &zl, 0) != TCL_OK) goto done;
    if (grid_sides(interp, "area_factors", objv[3], objv[4], &nx, &ny) != TCL_OK) goto done;
    if (kit_double(interp, objv[5], &Lp, 0) != TCL_OK || kit_double(interp, objv[6], &Lq, 0) != TCL_OK) goto done;
    if (kit_cell_of_doubles(interp, objv[7], &cell) != TCL_OK) goto done;
    nc = (long long)nx * ny;
    if (zu.n != nc || zl.n != nc) { kit_refuse(interp, "area_factors", "surfaces of other than nx × ny heights"); goto done; }
    if (!all_usable(&zu) || !all_usable(&zl)) { kit_refuse(interp, "area_factors", "a height is not a finite number"); goto done; }
    if (!cell.oblique && (!(Lp > 0) || !(Lq > 0) || !kit_usable(Lp) || !kit_usable(Lq))) { kit_refuse(interp, "area_factors", "a bad box"); goto done; }
    if (cell.oblique && (!(cell.b > 0) || !kit_usable(cell.b))) { kit_refuse(interp, "area_factors", "a bad cell"); goto done; }
    ux = (double *)kit_alloc(&sc, sizeof(double) * (size_t)nc);
    uy = (double *)kit_alloc(&sc, sizeof(double) * (size_t)nc);
    lx = (double *)kit_alloc(&sc, sizeof(double) * (size_t)nc);
    ly = (double *)kit_alloc(&sc, sizeof(double) * (size_t)nc);
    if (!ux || !uy || !lx || !ly) { kit_no_memory(interp); goto done; }
    slopes(zu.v, nx, ny, Lp, Lq, &cell, ux, uy);
    slopes(zl.v, nx, ny, Lp, Lq, &cell, lx, ly);
    for (q = 0; q < nc; ++q) {
        double a = ux[q], b = uy[q], c = lx[q], d = ly[q], mx, my;
        su = su + sqrt(1.0 + a * a + b * b);
        sl = sl + sqrt(1.0 + c * c + d * d);
        mx = 0.5 * (a + c); my = 0.5 * (b + d);
        sm = sm + sqrt(1.0 + mx * mx + my * my);
    }
    n = (double)nc;
    kit_list_begin(&out);
    kit_list_double(&out, su / n);
    kit_list_double(&out, sl / n);
    kit_list_double(&out, sm / n);
    code = kit_list_end(interp, &out);
done:
    kit_list_drop(&out);
    kit_scratch_free(&sc);
    return code;
}

/*
 * refine h nx ny ?f?
 *   _refine's: a grid's nx*ny values, f (an integer, 3 when not given).
 *   -> {values nx*f ny*f}: the grid f times finer, bilinear between the
 *   nodes, periodic.
 */
static int refine_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    KitDoubles h;
    KitList out = {NULL, NULL}, vals = {NULL, NULL};
    long long NX, NY, i, j, *ca, *cc;
    double *tx;
    int nx, ny, f = 3, code = TCL_ERROR;
    (void)cd;
    if (objc != 4 && objc != 5) { Tcl_WrongNumArgs(interp, 1, objv, "h nx ny ?f?"); return TCL_ERROR; }
    if (kit_doubles(interp, &sc, objv[1], &h, 0) != TCL_OK) goto done;
    if (grid_sides(interp, "refine", objv[2], objv[3], &nx, &ny) != TCL_OK) goto done;
    if (objc == 5 && kit_int(interp, objv[4], &f) != TCL_OK) goto done;
    if (f < 1 || f > 64) { kit_refuse(interp, "refine", "a factor of 1 to 64 is taken"); goto done; }
    if (h.n != (kit_size)nx * ny) { kit_refuse(interp, "refine", "a grid of other than nx × ny values"); goto done; }
    if (!all_usable(&h)) { kit_refuse(interp, "refine", "a value is not a finite number"); goto done; }
    NX = (long long)nx * f; NY = (long long)ny * f;
    if (NX * NY > 100000000) { kit_refuse(interp, "refine", "a refined grid of more than 1e8 values"); goto done; }
    ca = (long long *)kit_alloc(&sc, sizeof(long long) * (size_t)NX);
    cc = (long long *)kit_alloc(&sc, sizeof(long long) * (size_t)NX);
    tx = (double *)kit_alloc(&sc, sizeof(double) * (size_t)NX);
    if (!ca || !cc || !tx) { kit_no_memory(interp); goto done; }
    for (i = 0; i < NX; ++i) {
        double fx = ((double)i + 0.5) / f - 0.5;
        long long a = (long long)floor(fx);
        ca[i] = kit_imod64(a, nx); cc[i] = kit_imod64(a + 1, nx); tx[i] = fx - (double)a;
    }
    kit_list_begin(&vals);
    for (j = 0; j < NY; ++j) {
        double fy = ((double)j + 0.5) / f - 0.5;
        long long b = (long long)floor(fy);
        double ty = fy - (double)b, sy = 1.0 - ty;
        const double *r0 = h.v + kit_imod64(b, ny) * nx, *r1 = h.v + kit_imod64(b + 1, ny) * nx;
        for (i = 0; i < NX; ++i) {
            double t = tx[i];
            kit_list_double(&vals, sy * ((1.0 - t) * r0[ca[i]] + t * r0[cc[i]]) + ty * ((1.0 - t) * r1[ca[i]] + t * r1[cc[i]]));
        }
    }
    kit_list_begin(&out);
    kit_list_obj(&out, vals.list);
    kit_list_int(&out, NX);
    kit_list_int(&out, NY);
    code = kit_list_end(interp, &out);
done:
    kit_list_drop(&vals);
    kit_list_drop(&out);
    kit_scratch_free(&sc);
    return code;
}

int kit_area_surfaces(Tcl_Interp *interp) {
    kit_twin(interp, "sfit", sfit_cmd);
    kit_twin(interp, "sfit_oblique", sfit_oblique_cmd);
    kit_twin(interp, "area_factors", area_factors_cmd);
    kit_twin(interp, "refine", refine_cmd);
    return TCL_OK;
}
