/*
 * Area basic (N3, decision 0023): each frame's centre, leaflets and heads,
 * and the maps' points. The twins of lib/vmd/membrane.tcl's
 *
 *   basic  <-  _basic P Q Z Lp Lq Ln HP EP lmode midcell midzone   (a rectangular box)
 *     -> {cz leaf hx hy hz hloc}: cz a double; leaf a letter a lipid (u l m);
 *     hx hy hz hloc a double a lipid
 *     records: centre, leaf, heads, thickness, counts
 *
 *   basic_oblique  <-  _basic_oblique P Q Z Ln HP EP lmode midcell midzone ob
 *     -> as basic's, in an oblique cell (_cell's list)
 *
 *   map_points  <-  _map_points P Q Z MP Lp Lq Ln cz ob
 *     -> x y z of every mapping atom, one flat list (doubles)
 *     records: map_points
 *
 * The same lines as the Tcl procedures, in their order. Refused (the Tcl
 * procedure then answers): an integer box side, cell side or centre (Tcl
 * would divide or subtract integers), coordinates that are not finite or
 * of 1e12 and more, a box side under 1e-6, indices out of the lists, a
 * midplane grid Tcl's int() would not take, and every result Tcl's expr
 * would raise an error on (a NaN; libm's errno as Tcl's
 * CheckDoubleResult reads it).
 */
#include "kit_native.h"

#include <errno.h>

/* --- this file's own helpers -------------------------------------------- */

/* libm's functions as Tcl's expr calls them (ExprUnaryFunc,
 * ExprBinaryFunc: errno cleared, the result checked): 0 when Tcl would
 * raise an error. */
static int f_cos(double x, double *r) { errno = 0; *r = cos(x); return kit_checked(*r); }
static int f_sin(double x, double *r) { errno = 0; *r = sin(x); return kit_checked(*r); }
static int f_atan2(double y, double x, double *r) { errno = 0; *r = atan2(y, x); return kit_checked(*r); }


/* P Q Z: the selection's coordinates, of one length (kit_coords_len, read
 * before the indices), then each list read at the positions the twin uses
 * only (ix: the indices read already; negative ones skipped), each value
 * finite and under 1e12, zint which of Z are integers: the Tcl procedure
 * reads no other (a membrane's every atom, for the geometry, is 155,000
 * values a list, of which the heads and tail ends are a few thousand).
 * Each list is read whole before the next. */
typedef struct {
    double *P, *Q, *Z;
    char *zint;
    int n;
} Coords;
typedef struct {
    const int *v;
    kit_size n;
} Idx;
static int coord_list(Tcl_Interp *interp, KitScratch *sc, const char *twin, Tcl_Obj *o, int n, const Idx *ix, int nix,
                      double **v, char **isint) {
    Tcl_Obj **e = NULL;
    kit_size m = 0, j;
    int k;
    if (Tcl_ListObjGetElements(interp, o, &m, &e) != TCL_OK) return TCL_ERROR;
    if (m != n) return kit_refuse(interp, twin, "a list changed while it was read");
    *v = (double *)kit_alloc(sc, sizeof(double) * (size_t)n);
    if (!*v) return kit_no_memory(interp);
    if (isint) {
        *isint = (char *)kit_alloc(sc, (size_t)n);
        if (!*isint) return kit_no_memory(interp);
    }
    for (k = 0; k < nix; ++k) {
        for (j = 0; j < ix[k].n; ++j) {
            int q = ix[k].v[j];
            if (q < 0) continue;
            if (isint) (*isint)[q] = (char)kit_is_integer(e[q]);
            if (Tcl_GetDoubleFromObj(NULL, e[q], &(*v)[q]) != TCL_OK) return kit_refuse(interp, twin, "a coordinate is not a number");
            if (!kit_usable((*v)[q])) return kit_refuse(interp, twin, "a coordinate is not a finite number");
        }
    }
    return TCL_OK;
}
static int coords(Tcl_Interp *interp, KitScratch *sc, const char *twin, Tcl_Obj *const *o, int n, const Idx *ix, int nix,
                  Coords *c, int zint) {
    c->n = n;
    c->zint = NULL;
    if (coord_list(interp, sc, twin, o[0], n, ix, nix, &c->P, NULL) != TCL_OK) return TCL_ERROR;
    if (coord_list(interp, sc, twin, o[1], n, ix, nix, &c->Q, NULL) != TCL_OK) return TCL_ERROR;
    return coord_list(interp, sc, twin, o[2], n, ix, nix, &c->Z, zint ? &c->zint : NULL);
}

/* A box side in the plane: a double (an integer would make x / Lp Tcl's
 * floor division), at least 1e-6, finite. */
static int side(Tcl_Interp *interp, const char *twin, Tcl_Obj *o, double *v) {
    if (kit_double(interp, o, v, 0) != TCL_OK) return TCL_ERROR;
    if (!kit_usable(*v) || !(*v >= 1e-6)) return kit_refuse(interp, twin, "a bad box side");
    return TCL_OK;
}
/* The box's side along the normal: 0 or less for none; a double when it
 * is one (dz / Ln of two integers would be a floor division). */
static int height(Tcl_Interp *interp, const char *twin, Tcl_Obj *o, double *v) {
    if (kit_double(interp, o, v, 1) != TCL_OK) return TCL_ERROR;
    if (!kit_usable(*v)) return kit_refuse(interp, twin, "a bad box side");
    if (*v > 0) {
        if (kit_double(interp, o, v, 0) != TCL_OK) return TCL_ERROR;
        if (!(*v >= 1e-6)) return kit_refuse(interp, twin, "a bad box side");
    }
    return TCL_OK;
}
/* An oblique cell, _cell's {a bx by b Ln lim2}: "" gives oblique 0 (a
 * rectangular box) unless need; its first five doubles (an integer would
 * divide as integers), a, by and b at least 1e-6. */
static int cell(Tcl_Interp *interp, const char *twin, Tcl_Obj *o, KitCell *c, int need) {
    Tcl_Obj **e = NULL;
    kit_size n = 0;
    double v[6];
    int i;
    memset(c, 0, sizeof(*c));
    if (Tcl_ListObjGetElements(interp, o, &n, &e) != TCL_OK) return TCL_ERROR;
    if (n == 0 && !need) return TCL_OK;
    if (n != 6) return kit_refuse(interp, twin, "a cell is {a bx by b Ln lim2}");
    for (i = 0; i < 6; ++i) {
        if (kit_double(interp, e[i], &v[i], i == 5) != TCL_OK) return TCL_ERROR;
        if (!kit_usable(v[i])) return kit_refuse(interp, twin, "a bad cell");
    }
    if (!(v[0] >= 1e-6) || !(v[2] >= 1e-6) || !(v[3] >= 1e-6) || (v[4] > 0 && !(v[4] >= 1e-6))) return kit_refuse(interp, twin, "a bad cell");
    c->oblique = 1;
    c->a = v[0]; c->bx = v[1]; c->by = v[2]; c->b = v[3]; c->Ln = v[4]; c->lim2 = v[5];
    return TCL_OK;
}

/* Tcl's int(floor(v)) and int(v) where Tcl 8.6 and 9 agree (|v| < 9e15):
 * 0 when they may not. */
static int floor_int(double v, long long *r) {
    if (!(fabs(v) < 9e15)) return 0;
    *r = (long long)floor(v);
    return 1;
}
static int trunc_int(double v, long long *r) {
    if (!(fabs(v) < 9e15)) return 0;
    *r = (long long)v;
    return 1;
}
/* max(1, min(200, int(round(L / midcell)))): 0 when Tcl's round or int
 * would not give it (an infinite or too large ratio). */
static int grid_side(double L, double midcell, int *nx) {
    double r = L / midcell, q;
    long long k;
    if (!isfinite(r) || !(fabs(r) < 1e15)) return 0;
    q = kit_round(r);
    k = (long long)q;
    if (k > 200) k = 200;
    if (k < 1) k = 1;
    *nx = (int)k;
    return 1;
}

/* The bilayer's centre along the normal (_basic's and _basic_oblique's
 * first lines): the circular mean of the heads' and tail ends' heights,
 * refined by the plain mean of them brought next to it; with no box
 * height, their plain mean (::tcl::mathop::+ from the first value, then
 * / double(n)). */
static int centre(Tcl_Interp *interp, const char *twin, const Coords *c, const KitInts *HP, const KitIntLists *EP,
                  double Ln, double *cz) {
    kit_size i;
    const int ne = EP->start[EP->n];
    if (Ln > 0) {
        double k = 6.283185307179586 / Ln, co = 0.0, si = 0.0, sum = 0.0, t, z, d;
        long long n = 0;
        for (i = 0; i < HP->n + ne; ++i) {
            z = i < HP->n ? c->Z[HP->v[i]] : c->Z[EP->v[i - HP->n]];
            if (!f_cos(k * z, &t)) return kit_refuse(interp, twin, "cos raised an error");
            co = co + t;
            if (!f_sin(k * z, &t)) return kit_refuse(interp, twin, "sin raised an error");
            si = si + t;
        }
        if (!f_atan2(si, co, &t)) return kit_refuse(interp, twin, "atan2 raised an error");
        *cz = t / k;
        for (i = 0; i < HP->n + ne; ++i) {
            z = i < HP->n ? c->Z[HP->v[i]] : c->Z[EP->v[i - HP->n]];
            d = z - *cz;
            sum = sum + d - Ln * kit_round(d / Ln);
            ++n;
        }
        *cz = *cz + sum / (double)(n > 1 ? n : 1);
    } else {
        double s = 0.0;
        int allint = 1;
        kit_size nz = HP->n + ne;
        if (nz == 0) return kit_refuse(interp, twin, "no heights: Tcl's 0 / 0.0");
        for (i = 0; i < nz; ++i) {
            int q = i < HP->n ? HP->v[i] : EP->v[i - HP->n];
            double z = c->Z[q];
            s = i == 0 ? z : s + z;
            /* (integers summed as Tcl does, exactly: refused beyond 2^53) */
            allint = allint && c->zint[q];
            if (allint && !(fabs(s) < 9007199254740992.0)) return kit_refuse(interp, twin, "an integer sum beyond 2^53");
        }
        *cz = s / (double)nz;
    }
    return TCL_OK;
}

/* The local midplane's means (_basic's M): the 3 x 3 cells around each of
 * the nx x ny cells, over the tail ends' sums S and counts C. */
static void midplane_means(const double *S, const long long *C, int nx, int ny, double *M) {
    int gx, gy;
    for (gy = 0; gy < ny; ++gy) {
        int r0 = (int)kit_imod64(gy - 1, ny) * nx, r1 = gy * nx, r2 = (int)kit_imod64(gy + 1, ny) * nx;
        for (gx = 0; gx < nx; ++gx) {
            int a = (int)kit_imod64(gx - 1, nx), b = (int)kit_imod64(gx + 1, nx);
            int ks[9];
            double s = 0.0;
            long long n = 0;
            int j;
            ks[0] = r0 + a; ks[1] = r1 + a; ks[2] = r2 + a; ks[3] = r0 + gx; ks[4] = r1 + gx;
            ks[5] = r2 + gx; ks[6] = r0 + b; ks[7] = r1 + b; ks[8] = r2 + b;
            for (j = 0; j < 9; ++j) { s = s + S[ks[j]]; n += C[ks[j]]; }
            M[gy * nx + gx] = n ? s / (double)n : 0.0;
        }
    }
}

/* {cz leaf hx hy hz hloc} as the interpreter's result. */
static int answer(Tcl_Interp *interp, double cz, const char *leaf, int n, const double *hx, const double *hy, const double *hz,
                  const double *loc) {
    Tcl_Obj *r = Tcl_NewListObj(0, NULL);
    const double *cols[4];
    int j, i;
    cols[0] = hx; cols[1] = hy; cols[2] = hz; cols[3] = loc;
    Tcl_ListObjAppendElement(NULL, r, Tcl_NewDoubleObj(cz));
    Tcl_ListObjAppendElement(NULL, r, Tcl_NewStringObj(leaf, n));
    for (j = 0; j < 4; ++j) {
        Tcl_Obj *l = Tcl_NewListObj(0, NULL);
        for (i = 0; i < n; ++i) Tcl_ListObjAppendElement(NULL, l, Tcl_NewDoubleObj(cols[j][i]));
        Tcl_ListObjAppendElement(NULL, r, l);
    }
    Tcl_SetObjResult(interp, r);
    return TCL_OK;
}

/* The leaflets: each head's height over its midplane, u above midzone, l
 * below -midzone, m between. */
static void leaflets(int n, const double *hz, const double *mid, double midzone, char *leaf, double *loc) {
    int i;
    for (i = 0; i < n; ++i) {
        double d = hz[i] - mid[i];
        loc[i] = d;
        if (d > midzone) leaf[i] = 'u'; else if (d < -midzone) leaf[i] = 'l'; else leaf[i] = 'm';
    }
    leaf[n] = '\0';
}

/* --- the twins ------------------------------------------------------------- */

/*
 * basic P Q Z Lp Lq Ln HP EP lmode midcell midzone
 *   P Q Z: coordinates (lists); Lp Lq Ln: the box (doubles; Ln 0 for no
 *   height); HP: each lipid's head (a position in P Q Z); EP: each lipid's
 *   tail ends (a list of positions); lmode: local or global; midcell: the
 *   midplane's cell; midzone: the middle's half width.
 */
static int basic_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    Coords c;
    KitInts HP;
    KitIntLists EP;
    Idx use[2];
    double Lp, Lq, Ln, midcell, midzone, cz, *hx, *hy, *hz, *mid, *loc;
    char *leaf;
    int local, n, na, i, code = TCL_ERROR;
    (void)cd;
    if (objc != 12) { Tcl_WrongNumArgs(interp, 1, objv, "P Q Z Lp Lq Ln HP EP lmode midcell midzone"); return TCL_ERROR; }
    if (kit_coords_len(interp, "basic", objv + 1, &na) != TCL_OK) goto done;
    if (side(interp, "basic", objv[4], &Lp) != TCL_OK || side(interp, "basic", objv[5], &Lq) != TCL_OK ||
        height(interp, "basic", objv[6], &Ln) != TCL_OK) goto done;
    if (kit_ints(interp, &sc, objv[7], &HP, 0, na - 1) != TCL_OK) goto done;
    if (kit_int_lists(interp, &sc, objv[8], &EP, 0, na - 1) != TCL_OK) goto done;
    if (na == 0 && (HP.n > 0 || EP.start[EP.n] > 0)) { kit_refuse(interp, "basic", "an index into no coordinates"); goto done; }
    local = strcmp(Tcl_GetString(objv[9]), "local") == 0;
    if (kit_double(interp, objv[10], &midcell, 1) != TCL_OK || kit_double(interp, objv[11], &midzone, 1) != TCL_OK) goto done;
    if (!kit_usable(midcell) || !kit_usable(midzone)) { kit_refuse(interp, "basic", "a bad midcell or midzone"); goto done; }
    use[0].v = HP.v; use[0].n = HP.n; use[1].v = EP.v; use[1].n = EP.start[EP.n];
    if (coords(interp, &sc, "basic", objv + 1, na, use, 2, &c, 1) != TCL_OK) goto done;
    if (HP.n > 100000000) { kit_refuse(interp, "basic", "too many lipids"); goto done; }
    n = (int)HP.n;
    if (centre(interp, "basic", &c, &HP, &EP, Ln, &cz) != TCL_OK) goto done;
    hx = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    hy = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    hz = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    mid = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    loc = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    leaf = (char *)kit_alloc(&sc, (size_t)n + 1);
    if (!hx || !hy || !hz || !mid || !loc || !leaf) { kit_no_memory(interp); goto done; }
    for (i = 0; i < n; ++i) {
        int h = HP.v[i];
        double x = c.P[h], y = c.Q[h], d;
        hx[i] = x - Lp * floor(x / Lp);
        hy[i] = y - Lq * floor(y / Lq);
        d = c.Z[h] - cz;
        if (Ln > 0) d = d - Ln * kit_round(d / Ln);
        hz[i] = d;
    }
    if (local && EP.start[EP.n] > 0) {
        int nx, ny, nc, k;
        double ix, iy, *S, *M;
        long long *C;
        if (!grid_side(Lp, midcell, &nx) || !grid_side(Lq, midcell, &ny)) { kit_refuse(interp, "basic", "a midplane grid Tcl's int() would not make"); goto done; }
        nc = nx * ny;
        ix = nx / Lp; iy = ny / Lq;
        S = (double *)kit_calloc(&sc, (size_t)nc, sizeof(double));
        M = (double *)kit_alloc(&sc, sizeof(double) * (size_t)nc);
        C = (long long *)kit_calloc(&sc, (size_t)nc, sizeof(long long));
        if (!S || !M || !C) { kit_no_memory(interp); goto done; }
        for (k = 0; k < EP.start[EP.n]; ++k) {
            int q = EP.v[k];
            long long ty, tx;
            double d;
            int kk;
            if (!floor_int(c.Q[q] * iy, &ty) || !floor_int(c.P[q] * ix, &tx)) { kit_refuse(interp, "basic", "a cell index Tcl's int() would not make"); goto done; }
            kk = (int)(kit_imod64(ty, ny) * nx + kit_imod64(tx, nx));
            d = c.Z[q] - cz;
            if (Ln > 0) d = d - Ln * kit_round(d / Ln);
            S[kk] = S[kk] + d;
            C[kk] = C[kk] + 1;
        }
        midplane_means(S, C, nx, ny, M);
        for (i = 0; i < n; ++i) {
            long long ty, tx, kk;
            if (!trunc_int(hy[i] * iy, &ty) || !trunc_int(hx[i] * ix, &tx)) { kit_refuse(interp, "basic", "a cell index Tcl's int() would not make"); goto done; }
            if (ty > ny - 1) ty = ny - 1;
            if (tx > nx - 1) tx = nx - 1;
            kk = ty * nx + tx;
            if (kk < 0 || kk >= nc) { kit_refuse(interp, "basic", "a head outside the midplane's grid"); goto done; }
            mid[i] = M[kk];
        }
    } else {
        for (i = 0; i < n; ++i) mid[i] = 0.0;
    }
    leaflets(n, hz, mid, midzone, leaf, loc);
    code = answer(interp, cz, leaf, n, hx, hy, hz, loc);
done:
    kit_scratch_free(&sc);
    return code;
}

/*
 * basic_oblique P Q Z Ln HP EP lmode midcell midzone ob
 *   as basic's, ob an oblique cell (_cell's list): positions in the plane
 *   as fractions of a and b wrapped into [0, 1); the midplane's cells in
 *   those fractions.
 */
static int basic_oblique_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    Coords c;
    KitInts HP;
    KitIntLists EP;
    KitCell ob;
    Idx use[2];
    double Ln, midcell, midzone, cz, a, bx, by, b, *hx, *hy, *hz, *mid, *loc, *fa, *fb;
    char *leaf;
    int local, n, na, i, code = TCL_ERROR;
    (void)cd;
    if (objc != 11) { Tcl_WrongNumArgs(interp, 1, objv, "P Q Z Ln HP EP lmode midcell midzone ob"); return TCL_ERROR; }
    if (kit_coords_len(interp, "basic_oblique", objv + 1, &na) != TCL_OK) goto done;
    if (height(interp, "basic_oblique", objv[4], &Ln) != TCL_OK) goto done;
    if (kit_ints(interp, &sc, objv[5], &HP, 0, na - 1) != TCL_OK) goto done;
    if (kit_int_lists(interp, &sc, objv[6], &EP, 0, na - 1) != TCL_OK) goto done;
    if (na == 0 && (HP.n > 0 || EP.start[EP.n] > 0)) { kit_refuse(interp, "basic_oblique", "an index into no coordinates"); goto done; }
    local = strcmp(Tcl_GetString(objv[7]), "local") == 0;
    if (kit_double(interp, objv[8], &midcell, 1) != TCL_OK || kit_double(interp, objv[9], &midzone, 1) != TCL_OK) goto done;
    if (!kit_usable(midcell) || !kit_usable(midzone)) { kit_refuse(interp, "basic_oblique", "a bad midcell or midzone"); goto done; }
    if (cell(interp, "basic_oblique", objv[10], &ob, 1) != TCL_OK) goto done;
    use[0].v = HP.v; use[0].n = HP.n; use[1].v = EP.v; use[1].n = EP.start[EP.n];
    if (coords(interp, &sc, "basic_oblique", objv + 1, na, use, 2, &c, 1) != TCL_OK) goto done;
    if (HP.n > 100000000) { kit_refuse(interp, "basic_oblique", "too many lipids"); goto done; }
    a = ob.a; bx = ob.bx; by = ob.by; b = ob.b;
    n = (int)HP.n;
    if (centre(interp, "basic_oblique", &c, &HP, &EP, Ln, &cz) != TCL_OK) goto done;
    hx = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    hy = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    hz = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    mid = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    loc = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    fa = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    fb = (double *)kit_alloc(&sc, sizeof(double) * (size_t)n);
    leaf = (char *)kit_alloc(&sc, (size_t)n + 1);
    if (!hx || !hy || !hz || !mid || !loc || !fa || !fb || !leaf) { kit_no_memory(interp); goto done; }
    for (i = 0; i < n; ++i) {
        int h = HP.v[i];
        double y = c.Q[h], sb, sa, d;
        sb = y / by;
        sa = (c.P[h] - sb * bx) / a;
        sa = sa - floor(sa); sb = sb - floor(sb);
        fa[i] = sa; fb[i] = sb;
        hx[i] = sa * a + sb * bx;
        hy[i] = sb * by;
        d = c.Z[h] - cz;
        if (Ln > 0) d = d - Ln * kit_round(d / Ln);
        hz[i] = d;
    }
    if (local && EP.start[EP.n] > 0) {
        int nx, ny, nc, k;
        double *S, *M;
        long long *C;
        if (!grid_side(a, midcell, &nx) || !grid_side(b, midcell, &ny)) { kit_refuse(interp, "basic_oblique", "a midplane grid Tcl's int() would not make"); goto done; }
        nc = nx * ny;
        S = (double *)kit_calloc(&sc, (size_t)nc, sizeof(double));
        M = (double *)kit_alloc(&sc, sizeof(double) * (size_t)nc);
        C = (long long *)kit_calloc(&sc, (size_t)nc, sizeof(long long));
        if (!S || !M || !C) { kit_no_memory(interp); goto done; }
        for (k = 0; k < EP.start[EP.n]; ++k) {
            int q = EP.v[k];
            long long ty, tx;
            double sb, sa, d;
            int kk;
            sb = c.Q[q] / by;
            sa = (c.P[q] - sb * bx) / a;
            if (!floor_int(sb * ny, &ty) || !floor_int(sa * nx, &tx)) { kit_refuse(interp, "basic_oblique", "a cell index Tcl's int() would not make"); goto done; }
            kk = (int)(kit_imod64(ty, ny) * nx + kit_imod64(tx, nx));
            d = c.Z[q] - cz;
            if (Ln > 0) d = d - Ln * kit_round(d / Ln);
            S[kk] = S[kk] + d;
            C[kk] = C[kk] + 1;
        }
        midplane_means(S, C, nx, ny, M);
        for (i = 0; i < n; ++i) {
            long long ty, tx, kk;
            if (!trunc_int(fb[i] * ny, &ty) || !trunc_int(fa[i] * nx, &tx)) { kit_refuse(interp, "basic_oblique", "a cell index Tcl's int() would not make"); goto done; }
            if (ty > ny - 1) ty = ny - 1;
            if (tx > nx - 1) tx = nx - 1;
            kk = ty * nx + tx;
            if (kk < 0 || kk >= nc) { kit_refuse(interp, "basic_oblique", "a head outside the midplane's grid"); goto done; }
            mid[i] = M[kk];
        }
    } else {
        for (i = 0; i < n; ++i) mid[i] = 0.0;
    }
    leaflets(n, hz, mid, midzone, leaf, loc);
    code = answer(interp, cz, leaf, n, hx, hy, hz, loc);
done:
    kit_scratch_free(&sc);
    return code;
}

/*
 * map_points P Q Z MP Lp Lq Ln cz ob
 *   MP: the mapping atoms (positions in P Q Z); cz: the frame's centre (a
 *   double); ob: "" or an oblique cell. -> x y z each: in the plane
 *   wrapped into the box (an oblique cell's through its fractions), along
 *   the normal from cz by the minimum image.
 */
static int map_points_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    Coords c;
    KitInts MP;
    KitCell ob;
    KitList out = {NULL, NULL};
    Idx use[1];
    double Lp = 0.0, Lq = 0.0, Ln, cz;
    kit_size i;
    int na, code = TCL_ERROR;
    (void)cd;
    if (objc != 10) { Tcl_WrongNumArgs(interp, 1, objv, "P Q Z MP Lp Lq Ln cz ob"); return TCL_ERROR; }
    if (kit_coords_len(interp, "map_points", objv + 1, &na) != TCL_OK) goto done;
    if (kit_ints(interp, &sc, objv[4], &MP, 0, na - 1) != TCL_OK) goto done;
    if (na == 0 && MP.n > 0) { kit_refuse(interp, "map_points", "an index into no coordinates"); goto done; }
    if (cell(interp, "map_points", objv[9], &ob, 0) != TCL_OK) goto done;
    if (!ob.oblique) {
        if (side(interp, "map_points", objv[5], &Lp) != TCL_OK || side(interp, "map_points", objv[6], &Lq) != TCL_OK) goto done;
    }
    if (height(interp, "map_points", objv[7], &Ln) != TCL_OK) goto done;
    if (kit_double(interp, objv[8], &cz, 0) != TCL_OK) goto done;
    if (!kit_usable(cz)) { kit_refuse(interp, "map_points", "a bad centre"); goto done; }
    use[0].v = MP.v; use[0].n = MP.n;
    if (coords(interp, &sc, "map_points", objv + 1, na, use, 1, &c, 0) != TCL_OK) goto done;
    kit_list_begin(&out);
    for (i = 0; i < MP.n; ++i) {
        int p = MP.v[i];
        double x = c.P[p], y = c.Q[p], d;
        if (!ob.oblique) {
            x = x - Lp * floor(x / Lp);
            y = y - Lq * floor(y / Lq);
        } else {
            double sb = y / ob.by, sa = (x - sb * ob.bx) / ob.a;
            sa = sa - floor(sa); sb = sb - floor(sb);
            x = sa * ob.a + sb * ob.bx; y = sb * ob.by;
        }
        d = c.Z[p] - cz;
        if (Ln > 0) d = d - Ln * kit_round(d / Ln);
        kit_list_double(&out, x);
        kit_list_double(&out, y);
        kit_list_double(&out, d);
    }
    code = kit_list_end(interp, &out);
done:
    kit_list_drop(&out);
    kit_scratch_free(&sc);
    return code;
}

int kit_area_basic(Tcl_Interp *interp) {
    kit_twin(interp, "basic", basic_cmd);
    kit_twin(interp, "basic_oblique", basic_oblique_cmd);
    kit_twin(interp, "map_points", map_points_cmd);
    return TCL_OK;
}
