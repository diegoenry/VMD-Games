/*
 * Area order (N3, decision 0023): the order parameters, the twin of
 * membrane.tcl's
 *   _order  -> order
 * its arithmetic operation for operation (the three kinds of term: ch, a
 * carbon's C–H bonds; ua, a united-atom CH2's bonds rebuilt; any other, a
 * bond between beads, P2), so that its answer, as text, is the Tcl
 * procedure's (records order and order_lipid).
 */
#include "kit_native.h"


/* A term of a lipid: its slot, its kind (0 ch, 1 ua, 2 any other) and its
 * atoms (positions in P Q Z), at atoms[start] .. atoms[start + n - 1]. */
typedef struct {
    int slot, kind, start, n;
} Term;

/* OT, a list a lipid of terms {slot kind atoms}: the terms in one array,
 * lipid i's at terms[first[i]] .. terms[first[i + 1] - 1]; every atom
 * within [0, natoms). */
static int read_terms(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, int natoms, Term **terms, int **first, int **atoms, kit_size *nlip) {
    Tcl_Obj **L = NULL, **T = NULL, **E = NULL, **A = NULL;
    kit_size nl = 0, nt = 0, ne = 0, na = 0, i, j, k, tt = 0, ta = 0, TT, TA;
    if (Tcl_ListObjGetElements(interp, o, &nl, &L) != TCL_OK) return TCL_ERROR;
    if (nl > 100000000) return kit_refuse(interp, "order", "too many lipids");
    /* (the sizes first; each list is read again below, nothing else between) */
    for (i = 0; i < nl; ++i) {
        if (Tcl_ListObjGetElements(interp, L[i], &nt, &T) != TCL_OK) return TCL_ERROR;
        for (j = 0; j < nt; ++j) {
            if (Tcl_ListObjGetElements(interp, T[j], &ne, &E) != TCL_OK) return TCL_ERROR;
            if (ne != 3) return kit_refuse(interp, "order", "a term is {slot kind atoms}");
            if (Tcl_ListObjGetElements(interp, E[2], &na, &A) != TCL_OK) return TCL_ERROR;
            if (tt > 2000000000 - 1 || ta > 2000000000 - na) return kit_refuse(interp, "order", "too many terms");
            ++tt; ta += na;
        }
    }
    TT = tt; TA = ta;
    *terms = (Term *)kit_alloc(sc, sizeof(Term) * (size_t)tt);
    *first = (int *)kit_alloc(sc, sizeof(int) * ((size_t)nl + 1));
    *atoms = (int *)kit_alloc(sc, sizeof(int) * (size_t)ta);
    if (!*terms || !*first || !*atoms) return kit_no_memory(interp);
    tt = 0; ta = 0;
    for (i = 0; i < nl; ++i) {
        if (Tcl_ListObjGetElements(interp, L[i], &nt, &T) != TCL_OK) return TCL_ERROR;
        (*first)[i] = (int)tt;
        for (j = 0; j < nt; ++j) {
            Term *t;
            const char *kind;
            if (Tcl_ListObjGetElements(interp, T[j], &ne, &E) != TCL_OK) return TCL_ERROR;
            if (ne != 3 || tt >= TT) return kit_refuse(interp, "order", "a list changed while it was read");
            t = &(*terms)[tt];
            /* (the slot and kind before the atoms' list is walked: one Tcl
             * value given for the slot and the atoms loses its list as the
             * slot is read) */
            if (kit_int(interp, E[0], &t->slot) != TCL_OK) return TCL_ERROR;
            kind = Tcl_GetString(E[1]);
            t->kind = strcmp(kind, "ch") == 0 ? 0 : strcmp(kind, "ua") == 0 ? 1 : 2;
            if (Tcl_ListObjGetElements(interp, T[j], &ne, &E) != TCL_OK) return TCL_ERROR;
            if (ne != 3) return kit_refuse(interp, "order", "a list changed while it was read");
            if (Tcl_ListObjGetElements(interp, E[2], &na, &A) != TCL_OK) return TCL_ERROR;
            if (na > TA - ta) return kit_refuse(interp, "order", "a list changed while it was read");
            t->start = (int)ta; t->n = (int)na;
            for (k = 0; k < na; ++k) {
                int *x = &(*atoms)[ta + k];
                if (Tcl_GetIntFromObj(NULL, A[k], x) != TCL_OK) return kit_refuse(interp, "order", "an atom is not an integer");
                if (*x < 0 || *x >= natoms) return kit_refuse(interp, "order", "an atom is out of range");
            }
            ++tt; ta += na;
        }
    }
    (*first)[nl] = (int)tt;
    *nlip = nl;
    return TCL_OK;
}

/* Coordinates a twin takes: finite and below 1e12 in size; an integer at
 * most 1e6 in size (its squares and their sums stay exact in a double, as
 * Tcl keeps them exact as integers). */
static int coords_ok(const KitDoubles *d) {
    kit_size i;
    for (i = 0; i < d->n; ++i) {
        if (!kit_usable(d->v[i])) return 0;
        if (d->isint[i] && fabs(d->v[i]) > 1e6) return 0;
    }
    return 1;
}

/*
 * order P Q Z Lp Lq Ln OT leaf nslot ob
 *   _order's: the coordinates in the plane (P Q) and along the normal (Z)
 *   of the atoms used; the box's sides (doubles; Ln 0.0 for none); OT, a
 *   list a lipid of its terms {slot kind atoms}; leaf, a letter a lipid
 *   (u, l, other: neither leaflet); nslot, the slots; ob, _cell's cell or "".
 *   -> {per-lipid means, slot sums}: a lipid's mean over its terms ("" for
 *   none), then for each slot {sum count} in the upper then the lower
 *   leaflet (4 doubles a slot).
 */
static int order_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    KitDoubles P, Q, Z;
    KitCell cell;
    KitList out = {NULL, NULL}, lipm = {NULL, NULL};
    Term *terms = NULL;
    int *first = NULL, *atoms = NULL, nslot, code = TCL_ERROR;
    char *leaf = NULL;
    double Lp, Lq, Ln, *sums;
    kit_size nl = 0, nlip = 0, i;
    (void)cd;
    if (objc != 11) { Tcl_WrongNumArgs(interp, 1, objv, "P Q Z Lp Lq Ln OT leaf nslot ob"); return TCL_ERROR; }
    if (kit_doubles(interp, &sc, objv[1], &P, 1) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[2], &Q, 1) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[3], &Z, 1) != TCL_OK) goto done;
    /* (an integer side would make dx / Lp a floor division) */
    if (kit_double(interp, objv[4], &Lp, 0) != TCL_OK || kit_double(interp, objv[5], &Lq, 0) != TCL_OK ||
        kit_double(interp, objv[6], &Ln, 0) != TCL_OK) goto done;
    if (P.n != Q.n || P.n != Z.n || P.n > 100000000) { kit_refuse(interp, "order", "coordinates of different lengths"); goto done; }
    if (read_terms(interp, &sc, objv[7], (int)P.n, &terms, &first, &atoms, &nlip) != TCL_OK) goto done;
    if (kit_letters(interp, &sc, objv[8], &leaf, &nl) != TCL_OK) goto done;
    if (kit_int(interp, objv[9], &nslot) != TCL_OK) goto done;
    if (kit_cell_of_doubles(interp, objv[10], &cell) != TCL_OK) goto done;
    if (nl != nlip) { kit_refuse(interp, "order", "terms and leaflets of different lengths"); goto done; }
    if (nslot < 0 || nslot > 10000000) { kit_refuse(interp, "order", "a bad count of slots"); goto done; }
    if (!(Lp > 0) || !(Lq > 0) || !kit_usable(Lp) || !kit_usable(Lq) || !kit_usable(Ln)) { kit_refuse(interp, "order", "a bad box"); goto done; }
    if (!coords_ok(&P) || !coords_ok(&Q) || !coords_ok(&Z)) { kit_refuse(interp, "order", "a coordinate the twin does not take"); goto done; }
    sums = (double *)kit_calloc(&sc, (size_t)nslot * 4 + 1, sizeof(double));
    if (!sums) { kit_no_memory(interp); goto done; }
    kit_list_begin(&lipm);
    for (i = 0; i < nlip; ++i) {
        const char st = leaf[i];
        double ls = 0.0;
        int ln = 0, t;
        for (t = first[i]; t < first[i + 1]; ++t) {
            const Term *o = &terms[t];
            const int *ps = atoms + o->start;
            double v, m[3];
            int j;
            if (o->kind == 0) {
                /* ch: S = <3 cos² θ − 1>/2 of the carbon's C–H bonds */
                double x0, y0, z0, s = 0.0;
                int k = 0, hh;
                if (o->n < 2) continue;
                x0 = P.v[ps[0]]; y0 = Q.v[ps[0]]; z0 = Z.v[ps[0]];
                for (hh = 1; hh < o->n; ++hh) {
                    int h = ps[hh];
                    double dx = P.v[h] - x0, dy = Q.v[h] - y0, dz = Z.v[h] - z0;
                    double r2 = dx * dx + dy * dy + dz * dz;
                    if (r2 > 4.0) {
                        /* (split by the box) */
                        kit_mia(dx, dy, dz, Lp, Lq, Ln, &cell, m);
                        dx = m[0]; dy = m[1]; dz = m[2];
                        r2 = dx * dx + dy * dy + dz * dz;
                    }
                    if (r2 < 1e-12) continue;
                    s = s + 1.5 * dz * dz / r2 - 0.5;
                    ++k;
                }
                if (!k) continue;
                v = s / k;
            } else if (o->kind == 1) {
                /* ua: a united-atom CH2's two C–H bonds rebuilt, {a c b} */
                double ax, ay, az, bx, by, bz, la, lb, ux, uy, uz, lu, nx, ny, nz, ln2, h1, h2;
                int a, c, b;
                if (o->n < 3) { kit_refuse(interp, "order", "a ua term of fewer than 3 atoms"); goto done; }
                a = ps[0]; c = ps[1]; b = ps[2];
                kit_mia(P.v[a] - P.v[c], Q.v[a] - Q.v[c], Z.v[a] - Z.v[c], Lp, Lq, Ln, &cell, m);
                ax = m[0]; ay = m[1]; az = m[2];
                kit_mia(P.v[b] - P.v[c], Q.v[b] - Q.v[c], Z.v[b] - Z.v[c], Lp, Lq, Ln, &cell, m);
                bx = m[0]; by = m[1]; bz = m[2];
                la = sqrt(ax * ax + ay * ay + az * az); lb = sqrt(bx * bx + by * by + bz * bz);
                if (la < 1e-9 || lb < 1e-9) continue;
                ux = -(ax / la + bx / lb); uy = -(ay / la + by / lb); uz = -(az / la + bz / lb);
                lu = sqrt(ux * ux + uy * uy + uz * uz);
                nx = ay * bz - az * by; ny = az * bx - ax * bz; nz = ax * by - ay * bx;
                ln2 = sqrt(nx * nx + ny * ny + nz * nz);
                if (lu < 1e-9 || ln2 < 1e-9) continue;
                uz = uz / lu; nz = nz / ln2;
                h1 = 0.5771 * uz + 0.8167 * nz; h2 = 0.5771 * uz - 0.8167 * nz;
                v = 0.75 * (h1 * h1 + h2 * h2) - 0.5;
            } else {
                /* a bond between beads: P2 */
                double dx, dy, dz, r2;
                int a, b;
                if (o->n < 2) { kit_refuse(interp, "order", "a bond term of fewer than 2 atoms"); goto done; }
                a = ps[0]; b = ps[1];
                dx = P.v[b] - P.v[a]; dy = Q.v[b] - Q.v[a]; dz = Z.v[b] - Z.v[a];
                if (!cell.oblique) {
                    dx = dx - Lp * kit_round(dx / Lp); dy = dy - Lq * kit_round(dy / Lq);
                    if (Ln > 0) dz = dz - Ln * kit_round(dz / Ln);
                } else {
                    kit_mio(dx, dy, dz, &cell, m);
                    dx = m[0]; dy = m[1]; dz = m[2];
                }
                r2 = dx * dx + dy * dy + dz * dz;
                if (r2 < 1e-12) continue;
                v = 1.5 * dz * dz / r2 - 0.5;
            }
            ls = ls + v; ++ln;
            if (st != 'u' && st != 'l') continue;
            if (o->slot < 0 || o->slot >= nslot) { kit_refuse(interp, "order", "a slot out of range"); goto done; }
            j = st == 'u' ? 4 * o->slot : 4 * o->slot + 2;
            sums[j] = sums[j] + v;
            sums[j + 1] = sums[j + 1] + 1;
        }
        if (ln) kit_list_double(&lipm, ls / ln); else kit_list_empty(&lipm);
    }
    kit_list_begin(&out);
    kit_list_obj(&out, lipm.list);
    {
        Tcl_Obj *s = Tcl_NewListObj(0, NULL);
        long long q;
        for (q = 0; q < (long long)nslot * 4; ++q) Tcl_ListObjAppendElement(NULL, s, Tcl_NewDoubleObj(sums[q]));
        kit_list_obj(&out, s);
    }
    code = kit_list_end(interp, &out);
done:
    kit_list_drop(&lipm);
    kit_list_drop(&out);
    kit_scratch_free(&sc);
    return code;
}

int kit_area_order(Tcl_Interp *interp) {
    kit_twin(interp, "order", order_cmd);
    return TCL_OK;
}
