/*
 * Area orient (N3, decision 0023): the lipids' axes, headgroup vectors,
 * splay and tilt. The twins of lib/vmd/membrane.tcl's
 *
 *   orientation  <-  _orientation P Q Z Lp Lq Ln HP EP VP CP ob  (with _unit3_box, _unit3)
 *     -> {axes hvec splay}: axes and hvec 3 values a lipid (unit vectors in the
 *     membrane's frame; {0 0 0} as integers when the vector has no length,
 *     as _unit3 returns them), splay degrees or ""
 *     records: axis, hvec, splay, tilt (_tilts_of_axes)
 *
 *   tilts  <-  _tilts P Q Z Lp Lq Ln HP EP leaf ob
 *     -> a tilt a lipid (degrees), "" where the axis has no length
 *     records: tilt
 *
 * _unit3's minimum image is cell.c's kit_mia: _mi in a rectangular box
 * (the box's Ln), _mio in an oblique cell (the cell's own Ln, as _mio
 * reads it). Refused (the Tcl procedure then answers): an integer box or
 * cell side (Tcl would divide integers), coordinates not finite or of
 * 1e12 and more, sides under 1e-6, lists of different lengths (Tcl's
 * foreach would give "" to some), indices out of the coordinates, and a
 * result Tcl's expr would raise an error on (a NaN; libm's errno as
 * Tcl's CheckDoubleResult reads it).
 */
#include "kit_native.h"

#include <errno.h>

/* --- this file's own helpers -------------------------------------------- */

static int f_sqrt(double x, double *r) { errno = 0; *r = sqrt(x); return kit_checked(*r); }
static int f_acos(double x, double *r) { errno = 0; *r = acos(x); return kit_checked(*r); }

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


/*
 * _unit3 (and _unit3_box): the unit vector from the mean of atoms `from`
 * to the mean of atoms `to`, each brought next to the first `from` atom
 * by the minimum image. 1 and v, or 0 for _unit3's {0 0 0} (no atoms, or
 * a vector shorter than 1e-9); -1 when Tcl's sqrt would raise an error.
 */
static int unit3(const Coords *c, const KitBox *b, const int *from, int nf, const int *to, int nt, double v[3]) {
    double x0, y0, z0, ax = 0.0, ay = 0.0, az = 0.0, bx = 0.0, by = 0.0, bz = 0.0, d[3], vx, vy, vz, len;
    int i, r;
    if (nf == 0 || nt == 0) return 0;
    r = from[0];
    x0 = c->P[r]; y0 = c->Q[r]; z0 = c->Z[r];
    for (i = 0; i < nf; ++i) {
        int q = from[i];
        kit_mia(c->P[q] - x0, c->Q[q] - y0, c->Z[q] - z0, b->Lp, b->Lq, b->Ln, &b->c, d);
        ax = ax + d[0]; ay = ay + d[1]; az = az + d[2];
    }
    for (i = 0; i < nt; ++i) {
        int q = to[i];
        kit_mia(c->P[q] - x0, c->Q[q] - y0, c->Z[q] - z0, b->Lp, b->Lq, b->Ln, &b->c, d);
        bx = bx + d[0]; by = by + d[1]; bz = bz + d[2];
    }
    ax = ax / nf; ay = ay / nf; az = az / nf;
    vx = bx / nt - ax; vy = by / nt - ay; vz = bz / nt - az;
    if (!f_sqrt(vx * vx + vy * vy + vz * vz, &len)) return -1;
    if (len < 1e-9) return 0;
    v[0] = vx / len; v[1] = vy / len; v[2] = vz / len;
    return 1;
}

/* acos(max(-1.0, min(1.0, c))) * 57.29577951308232, as Tcl's min and max
 * choose (the first of two equal values). 0 when acos raises an error. */
static int degrees(double c, double *deg) {
    double m = c < 1.0 ? c : 1.0, t;
    m = m > -1.0 ? m : -1.0;
    if (!f_acos(m, &t)) return 0;
    *deg = t * 57.29577951308232;
    return 1;
}

/* Each index of a list of lists within the coordinates. */
static int positions(Tcl_Interp *interp, KitScratch *sc, const char *twin, Tcl_Obj *o, int n, KitIntLists *out) {
    if (kit_int_lists(interp, sc, o, out, 0, n - 1) != TCL_OK) return TCL_ERROR;
    if (n == 0 && out->start[out->n] > 0) return kit_refuse(interp, twin, "an index into no coordinates");
    return TCL_OK;
}

/* --- the twins ------------------------------------------------------------- */

/*
 * orientation P Q Z Lp Lq Ln HP EP VP CP ob
 *   HP: each lipid's head; EP: its tail ends; VP: its headgroup vector's
 *   two atoms (any other length: none); CP: its chains' roots and ends
 *   {r1 e1 r2 e2} (any other length: no splay); positions in P Q Z.
 */
static int orientation_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    Coords c;
    KitBox b;
    KitInts HP;
    KitIntLists EP, VP, CP;
    KitList ax = {NULL, NULL}, hv = {NULL, NULL}, sp = {NULL, NULL};
    Idx use[4];
    kit_size i;
    int na, code = TCL_ERROR;
    (void)cd;
    if (objc != 12) { Tcl_WrongNumArgs(interp, 1, objv, "P Q Z Lp Lq Ln HP EP VP CP ob"); return TCL_ERROR; }
    if (kit_coords_len(interp, "orientation", objv + 1, &na) != TCL_OK) goto done;
    if (kit_box(interp, "orientation", objv[4], objv[5], objv[6], objv[11], &b) != TCL_OK) goto done;
    if (kit_ints(interp, &sc, objv[7], &HP, 0, na - 1) != TCL_OK) goto done;
    if (na == 0 && HP.n > 0) { kit_refuse(interp, "orientation", "an index into no coordinates"); goto done; }
    if (positions(interp, &sc, "orientation", objv[8], na, &EP) != TCL_OK) goto done;
    if (positions(interp, &sc, "orientation", objv[9], na, &VP) != TCL_OK) goto done;
    if (positions(interp, &sc, "orientation", objv[10], na, &CP) != TCL_OK) goto done;
    if (EP.n != HP.n || VP.n != HP.n || CP.n != HP.n) { kit_refuse(interp, "orientation", "lists of different lengths"); goto done; }
    use[0].v = HP.v; use[0].n = HP.n; use[1].v = EP.v; use[1].n = EP.start[EP.n];
    use[2].v = VP.v; use[2].n = VP.start[VP.n]; use[3].v = CP.v; use[3].n = CP.start[CP.n];
    if (coords(interp, &sc, "orientation", objv + 1, na, use, 4, &c) != TCL_OK) goto done;
    kit_list_begin(&ax); kit_list_begin(&hv); kit_list_begin(&sp);
    for (i = 0; i < HP.n; ++i) {
        double v[3];
        int ne = EP.start[i + 1] - EP.start[i], nv = VP.start[i + 1] - VP.start[i], nc = CP.start[i + 1] - CP.start[i], u, j;
        /* the long axis: the tail ends' mean to the head */
        u = ne ? unit3(&c, &b, EP.v + EP.start[i], ne, HP.v + i, 1, v) : 0;
        if (u < 0) { kit_refuse(interp, "orientation", "sqrt raised an error"); goto done; }
        if (u) { for (j = 0; j < 3; ++j) kit_list_double(&ax, v[j]); } else { for (j = 0; j < 3; ++j) kit_list_int(&ax, 0); }
        /* the headgroup vector */
        u = nv == 2 ? unit3(&c, &b, VP.v + VP.start[i], 1, VP.v + VP.start[i] + 1, 1, v) : 0;
        if (u < 0) { kit_refuse(interp, "orientation", "sqrt raised an error"); goto done; }
        if (u) { for (j = 0; j < 3; ++j) kit_list_double(&hv, v[j]); } else { for (j = 0; j < 3; ++j) kit_list_int(&hv, 0); }
        /* the splay of the first two chains ({0 0 0}'s integers count as
         * 0.0: their products and sums are the same values) */
        if (nc == 4) {
            const int *cp = CP.v + CP.start[i];
            double v1[3] = {0.0, 0.0, 0.0}, v2[3] = {0.0, 0.0, 0.0}, cc, deg;
            if (unit3(&c, &b, cp, 1, cp + 1, 1, v1) < 0 || unit3(&c, &b, cp + 2, 1, cp + 3, 1, v2) < 0) {
                kit_refuse(interp, "orientation", "sqrt raised an error"); goto done;
            }
            cc = v1[0] * v2[0] + v1[1] * v2[1] + v1[2] * v2[2];
            if (!degrees(cc, &deg)) { kit_refuse(interp, "orientation", "acos raised an error"); goto done; }
            kit_list_double(&sp, deg);
        } else {
            kit_list_empty(&sp);
        }
    }
    {
        Tcl_Obj *r = Tcl_NewListObj(0, NULL);
        Tcl_ListObjAppendElement(NULL, r, ax.list);
        Tcl_ListObjAppendElement(NULL, r, hv.list);
        Tcl_ListObjAppendElement(NULL, r, sp.list);
        Tcl_SetObjResult(interp, r);
        code = TCL_OK;
    }
done:
    kit_list_drop(&ax); kit_list_drop(&hv); kit_list_drop(&sp);
    kit_scratch_free(&sc);
    return code;
}

/*
 * tilts P Q Z Lp Lq Ln HP EP leaf ob
 *   the tilt of each lipid (degrees): its long axis (tail ends' mean to
 *   head) against its leaflet's outward normal (u: the normal, l: its
 *   opposite, any other letter: either); "" where the axis has no length.
 */
static int tilts_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    Coords c;
    KitBox b;
    KitInts HP;
    KitIntLists EP;
    KitList out = {NULL, NULL};
    Idx use[2];
    char *leaf = NULL;
    kit_size nl = 0, i;
    int na, code = TCL_ERROR;
    (void)cd;
    if (objc != 11) { Tcl_WrongNumArgs(interp, 1, objv, "P Q Z Lp Lq Ln HP EP leaf ob"); return TCL_ERROR; }
    if (kit_coords_len(interp, "tilts", objv + 1, &na) != TCL_OK) goto done;
    if (kit_box(interp, "tilts", objv[4], objv[5], objv[6], objv[10], &b) != TCL_OK) goto done;
    if (kit_ints(interp, &sc, objv[7], &HP, 0, na - 1) != TCL_OK) goto done;
    if (na == 0 && HP.n > 0) { kit_refuse(interp, "tilts", "an index into no coordinates"); goto done; }
    if (positions(interp, &sc, "tilts", objv[8], na, &EP) != TCL_OK) goto done;
    if (kit_letters(interp, &sc, objv[9], &leaf, &nl) != TCL_OK) goto done;
    if (EP.n != HP.n || nl != HP.n) { kit_refuse(interp, "tilts", "lists of different lengths"); goto done; }
    use[0].v = HP.v; use[0].n = HP.n; use[1].v = EP.v; use[1].n = EP.start[EP.n];
    if (coords(interp, &sc, "tilts", objv + 1, na, use, 2, &c) != TCL_OK) goto done;
    kit_list_begin(&out);
    for (i = 0; i < HP.n; ++i) {
        double v[3], cc, deg;
        int ne = EP.start[i + 1] - EP.start[i];
        int u = unit3(&c, &b, EP.v + EP.start[i], ne, HP.v + i, 1, v);
        if (u < 0) { kit_refuse(interp, "tilts", "sqrt raised an error"); goto done; }
        if (!u) { kit_list_empty(&out); continue; }
        if (leaf[i] == 'u') cc = v[2]; else if (leaf[i] == 'l') cc = -v[2]; else cc = fabs(v[2]);
        if (!degrees(cc, &deg)) { kit_refuse(interp, "tilts", "acos raised an error"); goto done; }
        kit_list_double(&out, deg);
    }
    code = kit_list_end(interp, &out);
done:
    kit_list_drop(&out);
    kit_scratch_free(&sc);
    return code;
}

int kit_area_orient(Tcl_Interp *interp) {
    kit_twin(interp, "orientation", orientation_cmd);
    kit_twin(interp, "tilts", tilts_cmd);
    return TCL_OK;
}
