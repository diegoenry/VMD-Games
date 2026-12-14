/*
 * Area neighbours (N1, decision 0023): the twins of membrane.tcl's
 *   _neighbours          (a rectangular box: ob "")      -> neighbours
 *   _pair_thickness_box                                   -> pair_thickness
 * Both search heads in cells at least R wide (kit_grid_cells), each cell's
 * heads in index order, the cells around a head in the Tcl procedure's
 * order: so the same count, and the same partner of two as near.
 */
#include "kit_native.h"

/* The heads wrapped into the box, and the cell of each. */
static int place(Tcl_Interp *interp, const char *twin, KitScratch *sc, const double *x, const double *y, size_t stride, int n,
                 double Lp, double Lq, int mx, int my, double **X, double **Y, int **cellof) {
    int i;
    *X = (double *)kit_alloc(sc, sizeof(double) * (size_t)n);
    *Y = (double *)kit_alloc(sc, sizeof(double) * (size_t)n);
    *cellof = (int *)kit_alloc(sc, sizeof(int) * (size_t)n);
    if (!*X || !*Y || !*cellof) return kit_no_memory(interp);
    for (i = 0; i < n; ++i) {
        double a = x[(size_t)i * stride], b = y[(size_t)i * stride];
        int cx, cy;
        if (!kit_usable(a) || !kit_usable(b)) return kit_refuse(interp, twin, "a coordinate is not a finite number");
        a = a - Lp * floor(a / Lp);
        b = b - Lq * floor(b / Lq);
        (*X)[i] = a; (*Y)[i] = b;
        cy = kit_trunc(b / Lq * my); if (cy > my - 1) cy = my - 1;
        cx = kit_trunc(a / Lp * mx); if (cx > mx - 1) cx = mx - 1;
        (*cellof)[i] = cy * mx + cx;
    }
    return TCL_OK;
}

/*
 * neighbours hb leaf Lp Lq R
 *   hb: x y z of every lipid's head (a flat list); leaf: a letter a lipid
 *   (u, l, any other: neither leaflet); Lp Lq: the box's sides (doubles);
 *   R: the radius (a double or an integer).
 *   -> a list: each lipid's count of heads of its own leaflet within R in
 *   the plane (an integer), "" for a lipid in neither leaflet.
 */
static int neighbours_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    KitDoubles hb;
    KitCells G[2];
    KitList out = {NULL, NULL};
    char *leaf = NULL;
    double Lp, Lq, R, R2, hLp, hLq, *X, *Y;
    int *cellof, n, i, mx, my, code = TCL_ERROR;
    kit_size nl = 0;
    (void)cd;
    if (objc != 6) { Tcl_WrongNumArgs(interp, 1, objv, "hb leaf Lp Lq R"); return TCL_ERROR; }
    if (kit_doubles(interp, &sc, objv[1], &hb, 0) != TCL_OK) goto done;
    if (kit_letters(interp, &sc, objv[2], &leaf, &nl) != TCL_OK) goto done;
    /* (R may be an integer: R * R stays exact, Lp / R is a double division;
     * an integer side would make x / Lp a floor division) */
    if (kit_double(interp, objv[3], &Lp, 0) != TCL_OK || kit_double(interp, objv[4], &Lq, 0) != TCL_OK ||
        kit_double(interp, objv[5], &R, 1) != TCL_OK) goto done;
    if (hb.n % 3 != 0 || hb.n / 3 != nl || nl > 100000000) { kit_refuse(interp, "neighbours", "heads and leaflets of different lengths"); goto done; }
    if (!(Lp > 0) || !(Lq > 0) || !(R > 0) || !kit_usable(Lp) || !kit_usable(Lq) || !kit_usable(R)) { kit_refuse(interp, "neighbours", "a bad box or radius"); goto done; }
    n = (int)nl;
    R2 = R * R;
    mx = kit_grid_cells(Lp, R); my = kit_grid_cells(Lq, R);
    if (place(interp, "neighbours", &sc, hb.v, hb.v + 1, 3, n, Lp, Lq, mx, my, &X, &Y, &cellof) != TCL_OK) goto done;
    if (!kit_cells(&sc, &G[0], mx * my, cellof, leaf, 'u', n) || !kit_cells(&sc, &G[1], mx * my, cellof, leaf, 'l', n)) {
        kit_no_memory(interp); goto done;
    }
    hLp = 0.5 * Lp; hLq = 0.5 * Lq;
    kit_list_begin(&out);
    for (i = 0; i < n; ++i) {
        const char s = leaf[i];
        const KitCells *g;
        int c0, c1, a, b, a0, a1, b0, b1, cnt = 0;
        double x = X[i], y = Y[i];
        if (s != 'u' && s != 'l') { kit_list_empty(&out); continue; }
        g = &G[s == 'u' ? 0 : 1];
        c0 = kit_trunc(x / Lp * mx); if (c0 > mx - 1) c0 = mx - 1;
        c1 = kit_trunc(y / Lq * my); if (c1 > my - 1) c1 = my - 1;
        a0 = mx >= 3 ? -1 : 0; a1 = mx >= 3 ? 1 : mx - 1;
        b0 = my >= 3 ? -1 : 0; b1 = my >= 3 ? 1 : my - 1;
        for (b = b0; b <= b1; ++b) {
            int gy = my >= 3 ? kit_imod(c1 + b, my) : b;
            for (a = a0; a <= a1; ++a) {
                int gx = mx >= 3 ? kit_imod(c0 + a, mx) : a;
                int q = gy * mx + gx, k;
                for (k = g->start[q]; k < g->start[q + 1]; ++k) {
                    int j = g->idx[k];
                    double dx, dy;
                    if (j == i) continue;
                    dx = X[j] - x; dy = Y[j] - y;
                    if (dx > hLp) dx = dx - Lp; else if (dx < -hLp) dx = dx + Lp;
                    if (dy > hLq) dy = dy - Lq; else if (dy < -hLq) dy = dy + Lq;
                    if (dx * dx + dy * dy <= R2) ++cnt;
                }
            }
        }
        kit_list_int(&out, cnt);
    }
    code = kit_list_end(interp, &out);
done:
    kit_list_drop(&out);
    kit_scratch_free(&sc);
    return code;
}

/*
 * pair_thickness hx hy hz leaf Lp Lq R
 *   hx hy hz: the heads (lists, one value a lipid); leaf, Lp, Lq, R as
 *   neighbours'.
 *   -> a list: for each lipid the height between it and the nearest head
 *   of the other leaflet within R in the plane (the first found of two as
 *   near), upper minus lower, a double; "" for none, and for a lipid in
 *   neither leaflet. Two integer heights (Tcl subtracts them as integers):
 *   refused.
 */
static int pair_thickness_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    KitDoubles hx, hy, hz;
    KitCells G[2];
    KitList out = {NULL, NULL};
    char *leaf = NULL;
    double Lp, Lq, R, R2, hLp, hLq, *X, *Y;
    int *cellof, n, i, mx, my, code = TCL_ERROR;
    kit_size nl = 0;
    (void)cd;
    if (objc != 8) { Tcl_WrongNumArgs(interp, 1, objv, "hx hy hz leaf Lp Lq R"); return TCL_ERROR; }
    if (kit_doubles(interp, &sc, objv[1], &hx, 0) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[2], &hy, 0) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[3], &hz, 1) != TCL_OK) goto done;
    if (kit_letters(interp, &sc, objv[4], &leaf, &nl) != TCL_OK) goto done;
    if (kit_double(interp, objv[5], &Lp, 0) != TCL_OK || kit_double(interp, objv[6], &Lq, 0) != TCL_OK ||
        kit_double(interp, objv[7], &R, 1) != TCL_OK) goto done;
    if (hx.n != nl || hy.n != nl || hz.n != nl || nl > 100000000) { kit_refuse(interp, "pair_thickness", "heads and leaflets of different lengths"); goto done; }
    if (!(Lp > 0) || !(Lq > 0) || !(R > 0) || !kit_usable(Lp) || !kit_usable(Lq) || !kit_usable(R)) { kit_refuse(interp, "pair_thickness", "a bad box or radius"); goto done; }
    n = (int)nl;
    for (i = 0; i < n; ++i) {
        if (!kit_usable(hz.v[i])) { kit_refuse(interp, "pair_thickness", "a coordinate is not a finite number"); goto done; }
    }
    R2 = R * R;
    mx = kit_grid_cells(Lp, R); my = kit_grid_cells(Lq, R);
    if (place(interp, "pair_thickness", &sc, hx.v, hy.v, 1, n, Lp, Lq, mx, my, &X, &Y, &cellof) != TCL_OK) goto done;
    if (!kit_cells(&sc, &G[0], mx * my, cellof, leaf, 'u', n) || !kit_cells(&sc, &G[1], mx * my, cellof, leaf, 'l', n)) {
        kit_no_memory(interp); goto done;
    }
    hLp = 0.5 * Lp; hLq = 0.5 * Lq;
    kit_list_begin(&out);
    for (i = 0; i < n; ++i) {
        const char s = leaf[i];
        const KitCells *g;
        int c0, c1, a, b, a0, a1, b0, b1, best = -1;
        double x = X[i], y = Y[i], bd = R2;
        if (s != 'u' && s != 'l') { kit_list_empty(&out); continue; }
        g = &G[s == 'u' ? 1 : 0];
        c0 = kit_trunc(x / Lp * mx); if (c0 > mx - 1) c0 = mx - 1;
        c1 = kit_trunc(y / Lq * my); if (c1 > my - 1) c1 = my - 1;
        a0 = mx >= 3 ? -1 : 0; a1 = mx >= 3 ? 1 : mx - 1;
        b0 = my >= 3 ? -1 : 0; b1 = my >= 3 ? 1 : my - 1;
        for (b = b0; b <= b1; ++b) {
            int gy = my >= 3 ? kit_imod(c1 + b, my) : b;
            for (a = a0; a <= a1; ++a) {
                int gx = mx >= 3 ? kit_imod(c0 + a, mx) : a;
                int q = gy * mx + gx, k;
                for (k = g->start[q]; k < g->start[q + 1]; ++k) {
                    int j = g->idx[k];
                    double dx = X[j] - x, dy = Y[j] - y, d2;
                    if (dx > hLp) dx = dx - Lp; else if (dx < -hLp) dx = dx + Lp;
                    if (dy > hLq) dy = dy - Lq; else if (dy < -hLq) dy = dy + Lq;
                    d2 = dx * dx + dy * dy;
                    if (d2 < bd || (best < 0 && d2 <= bd)) { bd = d2; best = j; }
                }
            }
        }
        if (best < 0) {
            kit_list_empty(&out);
        } else {
            int up = s == 'u' ? i : best, low = s == 'u' ? best : i;
            if (hz.isint[up] && hz.isint[low]) { kit_refuse(interp, "pair_thickness", "integer heights: the Tcl procedure keeps them integers"); goto done; }
            kit_list_double(&out, hz.v[up] - hz.v[low]);
        }
    }
    code = kit_list_end(interp, &out);
done:
    kit_list_drop(&out);
    kit_scratch_free(&sc);
    return code;
}

int kit_area_neighbours(Tcl_Interp *interp) {
    kit_twin(interp, "neighbours", neighbours_cmd);
    kit_twin(interp, "pair_thickness", pair_thickness_cmd);
    return TCL_OK;
}
