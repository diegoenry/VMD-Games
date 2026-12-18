/*
 * Area geometry (N3, decision 0023): each lipid's geometry. The twin of
 * lib/vmd/membrane.tcl's
 *
 *   geometry  <-  _geometry P Q Z Lp Lq Ln GA GM GC GP ob   (and _geometry_box, its rectangular box)
 *     -> 3 + pairs values a lipid: the end-to-end distance of each of its two
 *     chains, its radius of gyration (mass-weighted, its atoms brought next to
 *     the first by the minimum image), each named pair's distance; "" where
 *     none
 *     records: geometry
 *
 * The minimum image is cell.c's kit_mia (_geometry_box writes _mi out;
 * _geometry calls _mia: the same arithmetic). Refused (the Tcl procedure
 * then answers): an integer box or cell side (Tcl would divide integers),
 * coordinates or masses not finite or of 1e12 and more, sides under 1e-6,
 * lists of different lengths (Tcl's foreach would give "" to some), a
 * chains' or pairs' list of an odd length (_geometry_box and _geometry
 * would pair them apart), an index beyond the coordinates (negative ones
 * are Tcl's "none"), a total mass under 1e-100 (its square would
 * underflow), and a result Tcl's expr would raise an error on (a NaN;
 * libm's errno as Tcl's CheckDoubleResult reads it).
 */
#include "kit_native.h"

#include <errno.h>

/* --- this file's own helpers -------------------------------------------- */

static int f_sqrt(double x, double *r) { errno = 0; *r = sqrt(x); return kit_checked(*r); }

/* P Q Z: the selection's coordinates, of one length (kit_coords_len, read
 * before the indices), then each list read at the positions the twin uses
 * only (ix: the indices read already; negative ones skipped), each value
 * finite and under 1e12: the Tcl procedure reads no other. Each list is
 * read whole before the next. (basic.c's, without the integers' flags.) */
typedef struct {
    double *P, *Q, *Z;
    int n;
} Coords;
typedef struct {
    const int *v;
    kit_size n;
} Idx;
static int coord_list(Tcl_Interp *interp, KitScratch *sc, const char *twin, Tcl_Obj *o, int n, const Idx *ix, int nix, double **v) {
    Tcl_Obj **e = NULL;
    kit_size m = 0, j;
    int k;
    if (Tcl_ListObjGetElements(interp, o, &m, &e) != TCL_OK) return TCL_ERROR;
    if (m != n) return kit_refuse(interp, twin, "a list changed while it was read");
    *v = (double *)kit_alloc(sc, sizeof(double) * (size_t)n);
    if (!*v) return kit_no_memory(interp);
    for (k = 0; k < nix; ++k) {
        for (j = 0; j < ix[k].n; ++j) {
            int q = ix[k].v[j];
            if (q < 0) continue;
            if (Tcl_GetDoubleFromObj(NULL, e[q], &(*v)[q]) != TCL_OK) return kit_refuse(interp, twin, "a coordinate is not a number");
            if (!kit_usable((*v)[q])) return kit_refuse(interp, twin, "a coordinate is not a finite number");
        }
    }
    return TCL_OK;
}
static int coords(Tcl_Interp *interp, KitScratch *sc, const char *twin, Tcl_Obj *const *o, int n, const Idx *ix, int nix, Coords *c) {
    c->n = n;
    if (coord_list(interp, sc, twin, o[0], n, ix, nix, &c->P) != TCL_OK) return TCL_ERROR;
    if (coord_list(interp, sc, twin, o[1], n, ix, nix, &c->Q) != TCL_OK) return TCL_ERROR;
    return coord_list(interp, sc, twin, o[2], n, ix, nix, &c->Z);
}


/* A list of lists of numbers (each lipid's masses): the values in one
 * array, list i at v[start[i]] .. v[start[i+1] - 1]; each finite and under
 * 1e12. (kit_int_lists' way: every list copied before the next is read.) */
typedef struct {
    double *v;
    int *start;
    kit_size n;
} DoubleLists;
static int double_lists(Tcl_Interp *interp, KitScratch *sc, const char *twin, Tcl_Obj *o, DoubleLists *out) {
    Tcl_Obj **e = NULL, **f = NULL;
    kit_size m = 0, i, j, k, total = 0;
    out->v = NULL; out->start = NULL; out->n = 0;
    if (Tcl_ListObjGetElements(interp, o, &m, &e) != TCL_OK) return TCL_ERROR;
    out->start = (int *)kit_alloc(sc, sizeof(int) * ((size_t)m + 1));
    if (!out->start) return kit_no_memory(interp);
    for (i = 0; i < m; ++i) {
        if (Tcl_ListObjGetElements(interp, e[i], &k, &f) != TCL_OK) return TCL_ERROR;
        if (total > 2000000000 - k) return kit_refuse(interp, twin, "too many values");
        out->start[i] = (int)total;
        total += k;
    }
    out->start[m] = (int)total;
    out->v = (double *)kit_alloc(sc, sizeof(double) * (size_t)total);
    if (!out->v) return kit_no_memory(interp);
    for (i = 0; i < m; ++i) {
        if (Tcl_ListObjGetElements(interp, e[i], &k, &f) != TCL_OK) return TCL_ERROR;
        if (k != out->start[i + 1] - out->start[i]) return kit_refuse(interp, twin, "a list changed while it was read");
        for (j = 0; j < k; ++j) {
            double *x = &out->v[out->start[i] + j];
            if (Tcl_GetDoubleFromObj(NULL, f[j], x) != TCL_OK) return kit_refuse(interp, twin, "a mass is not a number");
            if (!kit_usable(*x)) return kit_refuse(interp, twin, "a mass is not a finite number");
        }
    }
    out->n = m;
    return TCL_OK;
}

/* The distance of two atoms by the minimum image: 1, 0 for "" (either
 * index negative), -1 when sqrt raises an error. */
static int pair(const Coords *c, const KitBox *b, int a, int q, double *r) {
    double d[3];
    if (a < 0 || q < 0) return 0;
    kit_mia(c->P[q] - c->P[a], c->Q[q] - c->Q[a], c->Z[q] - c->Z[a], b->Lp, b->Lq, b->Ln, &b->c, d);
    if (!f_sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2], r)) return -1;
    return 1;
}

/* --- the twin -------------------------------------------------------------- */

/*
 * geometry P Q Z Lp Lq Ln GA GM GC GP ob
 *   GA: each lipid's atoms (positions in P Q Z); GM: their masses; GC: its
 *   chains' ends {r1 e1 r2 e2}; GP: each named pair's two atoms; -1 (any
 *   negative) for none.
 */
static int geometry_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    Coords c;
    KitBox b;
    KitIntLists GA, GC, GP;
    DoubleLists GM;
    KitList out = {NULL, NULL};
    Idx use[3];
    kit_size i;
    int j, ncoord, code = TCL_ERROR;
    (void)cd;
    if (objc != 12) { Tcl_WrongNumArgs(interp, 1, objv, "P Q Z Lp Lq Ln GA GM GC GP ob"); return TCL_ERROR; }
    if (kit_coords_len(interp, "geometry", objv + 1, &ncoord) != TCL_OK) goto done;
    if (kit_box(interp, "geometry", objv[4], objv[5], objv[6], objv[11], &b) != TCL_OK) goto done;
    if (kit_int_lists(interp, &sc, objv[7], &GA, 0, ncoord - 1) != TCL_OK) goto done;
    if (ncoord == 0 && GA.start[GA.n] > 0) { kit_refuse(interp, "geometry", "an index into no coordinates"); goto done; }
    if (double_lists(interp, &sc, "geometry", objv[8], &GM) != TCL_OK) goto done;
    /* (the chains' ends and pairs: -1 is none, so no range here; below) */
    if (kit_int_lists(interp, &sc, objv[9], &GC, 1, 0) != TCL_OK) goto done;
    if (kit_int_lists(interp, &sc, objv[10], &GP, 1, 0) != TCL_OK) goto done;
    if (GM.n != GA.n || GC.n != GA.n || GP.n != GA.n) { kit_refuse(interp, "geometry", "lists of different lengths"); goto done; }
    for (i = 0; i < GA.n; ++i) {
        if (GM.start[i + 1] - GM.start[i] != GA.start[i + 1] - GA.start[i]) { kit_refuse(interp, "geometry", "atoms and masses of different lengths"); goto done; }
        if ((GC.start[i + 1] - GC.start[i]) % 2 || (GP.start[i + 1] - GP.start[i]) % 2) { kit_refuse(interp, "geometry", "a chains' or pairs' list of an odd length"); goto done; }
    }
    for (j = 0; j < GC.start[GC.n]; ++j) if (GC.v[j] >= ncoord) { kit_refuse(interp, "geometry", "an index beyond the coordinates"); goto done; }
    for (j = 0; j < GP.start[GP.n]; ++j) if (GP.v[j] >= ncoord) { kit_refuse(interp, "geometry", "an index beyond the coordinates"); goto done; }
    use[0].v = GA.v; use[0].n = GA.start[GA.n]; use[1].v = GC.v; use[1].n = GC.start[GC.n]; use[2].v = GP.v; use[2].n = GP.start[GP.n];
    if (coords(interp, &sc, "geometry", objv + 1, ncoord, use, 3, &c) != TCL_OK) goto done;
    kit_list_begin(&out);
    for (i = 0; i < GA.n; ++i) {
        const int *at = GA.v + GA.start[i];
        const double *ms = GM.v + GM.start[i];
        int na = GA.start[i + 1] - GA.start[i], k, u;
        double r;
        /* the chains' end-to-end distances */
        for (k = GC.start[i]; k < GC.start[i + 1]; k += 2) {
            u = pair(&c, &b, GC.v[k], GC.v[k + 1], &r);
            if (u < 0) { kit_refuse(interp, "geometry", "sqrt raised an error"); goto done; }
            if (u) kit_list_double(&out, r); else kit_list_empty(&out);
        }
        /* the radius of gyration, mass-weighted */
        if (na == 0) {
            kit_list_empty(&out);
        } else {
            double x0 = c.P[at[0]], y0 = c.Q[at[0]], z0 = c.Z[at[0]];
            double sm = 0.0, sx = 0.0, sy = 0.0, sz = 0.0, s2 = 0.0, d[3];
            for (k = 0; k < na; ++k) {
                int q = at[k];
                double w = ms[k];
                kit_mia(c.P[q] - x0, c.Q[q] - y0, c.Z[q] - z0, b.Lp, b.Lq, b.Ln, &b.c, d);
                sm = sm + w;
                sx = sx + w * d[0]; sy = sy + w * d[1]; sz = sz + w * d[2];
                s2 = s2 + w * (d[0] * d[0] + d[1] * d[1] + d[2] * d[2]);
            }
            if (sm > 0) {
                double q1, q2, v;
                if (sm < 1e-100) { kit_refuse(interp, "geometry", "a total mass under 1e-100"); goto done; }
                q1 = s2 / sm;
                q2 = (sx * sx + sy * sy + sz * sz) / (sm * sm);
                v = q1 - q2;
                if (isnan(q1) || isnan(q2) || isnan(v)) { kit_refuse(interp, "geometry", "a NaN, Tcl's domain error"); goto done; }
                /* (max(0.0, v): the first of two equal values) */
                v = v > 0.0 ? v : 0.0;
                if (!f_sqrt(v, &r)) { kit_refuse(interp, "geometry", "sqrt raised an error"); goto done; }
                kit_list_double(&out, r);
            } else {
                kit_list_empty(&out);
            }
        }
        /* each named pair's distance */
        for (k = GP.start[i]; k < GP.start[i + 1]; k += 2) {
            u = pair(&c, &b, GP.v[k], GP.v[k + 1], &r);
            if (u < 0) { kit_refuse(interp, "geometry", "sqrt raised an error"); goto done; }
            if (u) kit_list_double(&out, r); else kit_list_empty(&out);
        }
    }
    code = kit_list_end(interp, &out);
done:
    kit_list_drop(&out);
    kit_scratch_free(&sc);
    return code;
}

int kit_area_geometry(Tcl_Interp *interp) {
    kit_twin(interp, "geometry", geometry_cmd);
    return TCL_OK;
}
