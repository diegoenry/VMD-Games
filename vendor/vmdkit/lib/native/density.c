/*
 * Area density (N3, decision 0023): the density profiles, the twin of
 * membrane.tcl's _density after it has read its selections (each group's
 * heights, and with profiles from the local midplane the atoms' places in
 * the plane): _above, the counts of the small classes atom by atom and of
 * the large ones between bin edges (the counts Tcl's lsort -real and
 * lsearch -bisect give, its edges' arithmetic, found atom by atom), the four profiles a group from its classes' counts and
 * weights (VMD's vecscale and vecadd, or the Tcl loops: the same products
 * and sums in the same order), and the groups made of others (Lipids). Its
 * answer, as text, is the Tcl procedure's (record density).
 */
#include "kit_native.h"



/* The midplane and the plane's box, for _above. */
typedef struct {
    int on, mnx, mny;
    const double *h;
    double Lp, Lq;
    KitCell cell;
} Above;

/* One selection's heights read by the Tcl procedure: {zs} or {zs xs ys}
 * (xs and ys with profiles from the midplane), as the heights above it
 * when there is one. */
static int heights_of(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, const Above *ab, double **zs, kit_size *n) {
    Tcl_Obj **e = NULL;
    kit_size m = 0, i;
    KitDoubles z, x, y;
    if (Tcl_ListObjGetElements(interp, o, &m, &e) != TCL_OK) return TCL_ERROR;
    if (m != (ab->on ? 3 : 1)) return kit_refuse(interp, "density", "a selection's heights are {zs} (or {zs xs ys} from the midplane)");
    if (kit_doubles(interp, sc, e[0], &z, 0) != TCL_OK) return TCL_ERROR;
    for (i = 0; i < z.n; ++i) {
        if (!kit_usable(z.v[i])) return kit_refuse(interp, "density", "a height is not a finite number");
    }
    *zs = z.v; *n = z.n;
    if (!ab->on) return TCL_OK;
    if (Tcl_ListObjGetElements(interp, o, &m, &e) != TCL_OK) return TCL_ERROR;
    if (m != 3) return kit_refuse(interp, "density", "a list changed while it was read");
    if (kit_doubles(interp, sc, e[1], &x, 0) != TCL_OK) return TCL_ERROR;
    if (Tcl_ListObjGetElements(interp, o, &m, &e) != TCL_OK) return TCL_ERROR;
    if (m != 3) return kit_refuse(interp, "density", "a list changed while it was read");
    if (kit_doubles(interp, sc, e[2], &y, 0) != TCL_OK) return TCL_ERROR;
    if (x.n != z.n || y.n != z.n) return kit_refuse(interp, "density", "a selection's places and heights of different lengths");
    /* _above: each atom takes the value of the node it is in */
    if (!ab->cell.oblique) {
        double ix = ab->mnx / ab->Lp, iy = ab->mny / ab->Lq;
        for (i = 0; i < z.n; ++i) {
            double fy = floor(y.v[i] * iy), fx = floor(x.v[i] * ix);
            if (!(fabs(fx) < 1e15) || !(fabs(fy) < 1e15)) return kit_refuse(interp, "density", "a place too far from the box");
            z.v[i] = z.v[i] - ab->h[kit_imod64((long long)fy, ab->mny) * ab->mnx + kit_imod64((long long)fx, ab->mnx)];
        }
    } else {
        for (i = 0; i < z.n; ++i) {
            double sb = y.v[i] / ab->cell.by;
            double sa = (x.v[i] - sb * ab->cell.bx) / ab->cell.a;
            double fy = floor(sb * ab->mny), fx = floor(sa * ab->mnx);
            if (!(fabs(fx) < 1e15) || !(fabs(fy) < 1e15)) return kit_refuse(interp, "density", "a place too far from the cell");
            z.v[i] = z.v[i] - ab->h[kit_imod64((long long)fy, ab->mny) * ab->mnx + kit_imod64((long long)fx, ab->mnx)];
        }
    }
    return TCL_OK;
}

/*
 * density got cz Ln nb vol iL mid mnx mny Lp Lq ob
 *   got: a group a list, {cls W from small large}: its classes a small
 *   atom (cls), the weights {1 mass electrons charge} of each class (W),
 *   the groups it is the sum of (from: earlier groups; then nothing else),
 *   its small atoms' heights (small: {} or {zs ?xs ys?}) and its large
 *   classes', {class {zs ?xs ys?} …} (large); cz, the bilayer's centre;
 *   Ln, the box's side along the normal; nb, the bins; vol, a bin's volume;
 *   iL, 1 / Ln (each as the Tcl procedure made it); mid, the midplane on
 *   mnx × mny nodes ({} for profiles from the centre); Lp Lq, the box's
 *   sides; ob, _cell's cell or "".
 *   -> per group the four kinds (number, mass, electrons, charge) in nb
 *   bins, per Å³, one flat list.
 */
static int density_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    KitDoubles mid;
    Above ab;
    Tcl_Obj **G = NULL;
    kit_size ng = 0, gi;
    double cz, Ln, vol, iL, **sums;
    int nb, mnx, mny, code = TCL_ERROR;
    Tcl_Obj *out = NULL;
    (void)cd;
    if (objc != 13) { Tcl_WrongNumArgs(interp, 1, objv, "got cz Ln nb vol iL mid mnx mny Lp Lq ob"); return TCL_ERROR; }
    memset(&ab, 0, sizeof(ab));
    /* (the groups are walked after every other argument is read: one Tcl
     * value given for got and a number would lose its list as it is read;
     * an integer Ln or vol would make Ln * (b + 1) / nb and wk / vol floor
     * divisions) */
    if (kit_double(interp, objv[2], &cz, 1) != TCL_OK || kit_double(interp, objv[3], &Ln, 0) != TCL_OK ||
        kit_int(interp, objv[4], &nb) != TCL_OK || kit_double(interp, objv[5], &vol, 0) != TCL_OK ||
        kit_double(interp, objv[6], &iL, 0) != TCL_OK) goto done;
    if (kit_doubles(interp, &sc, objv[7], &mid, 0) != TCL_OK) goto done;
    if (kit_int(interp, objv[8], &mnx) != TCL_OK || kit_int(interp, objv[9], &mny) != TCL_OK) goto done;
    if (kit_double(interp, objv[10], &ab.Lp, 0) != TCL_OK || kit_double(interp, objv[11], &ab.Lq, 0) != TCL_OK) goto done;
    if (kit_cell_of_doubles(interp, objv[12], &ab.cell) != TCL_OK) goto done;
    if (!kit_usable(cz) || !(Ln > 0) || !kit_usable(Ln) || !kit_usable(vol) || !(vol != 0) || !kit_usable(iL)) {
        kit_refuse(interp, "density", "a bad centre, box or bin"); goto done;
    }
    if (nb < 1 || nb > 1000000) { kit_refuse(interp, "density", "a bad count of bins"); goto done; }
    ab.on = mid.n > 0;
    if (ab.on) {
        kit_size i;
        if (mnx < 1 || mny < 1 || mid.n != (kit_size)mnx * mny) { kit_refuse(interp, "density", "a midplane of other than mnx × mny values"); goto done; }
        for (i = 0; i < mid.n; ++i) {
            if (!kit_usable(mid.v[i])) { kit_refuse(interp, "density", "a midplane's value is not a finite number"); goto done; }
        }
        if (!ab.cell.oblique && (!(ab.Lp > 0) || !(ab.Lq > 0) || !kit_usable(ab.Lp) || !kit_usable(ab.Lq))) {
            kit_refuse(interp, "density", "a bad box"); goto done;
        }
        ab.mnx = mnx; ab.mny = mny; ab.h = mid.v;
    }
    if (Tcl_ListObjGetElements(interp, objv[1], &ng, &G) != TCL_OK) goto done;
    if (ng > 100000) { kit_refuse(interp, "density", "too many groups"); goto done; }
    sums =(double **)kit_calloc(&sc, (size_t)ng + 1, sizeof(double *));
    if (!sums) { kit_no_memory(interp); goto done; }
    out = Tcl_NewListObj(0, NULL);
    Tcl_IncrRefCount(out);
    for (gi = 0; gi < ng; ++gi) {
        Tcl_Obj **E = NULL, **W = NULL, **LG = NULL;
        kit_size ne = 0, nw = 0, nlg = 0, i, b;
        KitInts cls, from;
        double *prof, *wt;
        long long *CNT, ncls;
        int kind;
        if (Tcl_ListObjGetElements(interp, G[gi], &ne, &E) != TCL_OK) goto done;
        if (ne != 5) { kit_refuse(interp, "density", "a group is {cls W from small large}"); goto done; }
        prof = (double *)kit_alloc(&sc, sizeof(double) * 4 * (size_t)nb);
        if (!prof) { kit_no_memory(interp); goto done; }
        sums[gi] = prof;
        if (kit_ints(interp, &sc, E[2], &from, 0, (int)gi - 1) != TCL_OK) goto done;
        if (Tcl_ListObjGetElements(interp, G[gi], &ne, &E) != TCL_OK) goto done;
        if (ne != 5) { kit_refuse(interp, "density", "a list changed while it was read"); goto done; }
        if (from.n) {
            /* a group made of others (Lipids: the sum of the species) */
            kit_size k;
            if (gi == 0) { kit_refuse(interp, "density", "a group made of none before it"); goto done; }
            memcpy(prof, sums[from.v[0]], sizeof(double) * 4 * (size_t)nb);
            for (k = 1; k < from.n; ++k) {
                const double *r = sums[from.v[k]];
                for (b = 0; b < 4 * (kit_size)nb; ++b) prof[b] = prof[b] + r[b];
            }
        } else {
            if (Tcl_ListObjGetElements(interp, E[1], &nw, &W) != TCL_OK) goto done;
            ncls = (long long)nw;
            if (ncls * nb > 100000000) { kit_refuse(interp, "density", "too many classes"); goto done; }
            wt = (double *)kit_alloc(&sc, sizeof(double) * 4 * ((size_t)nw + 1));
            CNT = (long long *)kit_calloc(&sc, (size_t)(ncls * nb) + 1, sizeof(long long));
            if (!wt || !CNT) { kit_no_memory(interp); goto done; }
            for (i = 0; i < nw; ++i) {
                Tcl_Obj **w = NULL;
                kit_size n4 = 0;
                int k;
                if (Tcl_ListObjGetElements(interp, W[i], &n4, &w) != TCL_OK) goto done;
                if (n4 != 4) { kit_refuse(interp, "density", "a class's weights are 4 numbers"); goto done; }
                for (k = 0; k < 4; ++k) {
                    if (kit_double(interp, w[k], &wt[4 * i + k], 1) != TCL_OK) goto done;
                    if (!kit_usable(wt[4 * i + k])) { kit_refuse(interp, "density", "a weight is not a finite number"); goto done; }
                }
            }
            if (Tcl_ListObjGetElements(interp, G[gi], &ne, &E) != TCL_OK) goto done;
            if (ne != 5) { kit_refuse(interp, "density", "a list changed while it was read"); goto done; }
            if (kit_ints(interp, &sc, E[0], &cls, 0, (int)ncls - 1) != TCL_OK) goto done;
            /* (no class: kit_ints checked no range) */
            if (!ncls && cls.n) { kit_refuse(interp, "density", "a class out of range"); goto done; }
            if (Tcl_ListObjGetElements(interp, G[gi], &ne, &E) != TCL_OK) goto done;
            if (ne != 5) { kit_refuse(interp, "density", "a list changed while it was read"); goto done; }
            {
                Tcl_Obj **S = NULL;
                kit_size ns = 0;
                if (Tcl_ListObjGetElements(interp, E[3], &ns, &S) != TCL_OK) goto done;
                if (ns) {
                    double *zs;
                    kit_size nz;
                    if (heights_of(interp, &sc, E[3], &ab, &zs, &nz) != TCL_OK) goto done;
                    if (nz != cls.n) { kit_refuse(interp, "density", "a selection's heights and classes of different lengths"); goto done; }
                    for (i = 0; i < nz; ++i) {
                        double u = (zs[i] - cz) * iL + 0.5;
                        double t = u - floor(u);
                        long long k = (long long)cls.v[i] * nb + kit_imod64((long long)(t * nb), nb);
                        CNT[k] = CNT[k] + 1;
                    }
                }
            }
            /* large classes: sorted heights, counted between bin edges */
            if (Tcl_ListObjGetElements(interp, G[gi], &ne, &E) != TCL_OK) goto done;
            if (ne != 5) { kit_refuse(interp, "density", "a list changed while it was read"); goto done; }
            if (Tcl_ListObjGetElements(interp, E[4], &nlg, &LG) != TCL_OK) goto done;
            if (nlg % 2) { kit_refuse(interp, "density", "large classes are pairs {class heights}"); goto done; }
            for (i = 0; i < nlg; i += 2) {
                double *Z, a0, a1;
                kit_size nz;
                long long m0, m1, mm, k0;
                int c;
                if (Tcl_ListObjGetElements(interp, G[gi], &ne, &E) != TCL_OK) goto done;
                if (ne != 5 || Tcl_ListObjGetElements(interp, E[4], &nlg, &LG) != TCL_OK || i + 1 >= nlg) {
                    kit_refuse(interp, "density", "a list changed while it was read"); goto done;
                }
                if (kit_int(interp, LG[i], &c) != TCL_OK) goto done;
                if (c < 0 || c >= ncls) { kit_refuse(interp, "density", "a class out of range"); goto done; }
                if (Tcl_ListObjGetElements(interp, G[gi], &ne, &E) != TCL_OK || ne != 5 ||
                    Tcl_ListObjGetElements(interp, E[4], &nlg, &LG) != TCL_OK || i + 1 >= nlg) {
                    kit_refuse(interp, "density", "a list changed while it was read"); goto done;
                }
                if (heights_of(interp, &sc, LG[i + 1], &ab, &Z, &nz) != TCL_OK) goto done;
                if (!nz) continue;
                {
                    /* The Tcl procedure sorts the heights and counts those
                     * between a box's bin edges by bisection: from the
                     * lowest's box (m0) to the highest's (m1), bin bb of box
                     * mm takes the heights in (E[bb], E[bb+1]], E[0] its base
                     * and E[bb+1] base + Ln (bb + 1) / nb as it computes them.
                     * The same counts here atom by atom, no sort: each height
                     * looked for in the boxes around its own, its bin found
                     * among the edges by bisection. */
                    double zmin = Z[0], zmax = Z[0], *E;
                    long long np, p, q;
                    kit_size a;
                    for (a = 1; a < nz; ++a) {
                        if (Z[a] < zmin) zmin = Z[a];
                        if (Z[a] > zmax) zmax = Z[a];
                    }
                    a0 = floor((zmin - cz) * iL + 0.5); a1 = floor((zmax - cz) * iL + 0.5);
                    if (!(fabs(a0) < 1e15) || !(fabs(a1) < 1e15) || (a1 - a0 + 1) * (nb + 1.0) > 1e7) {
                        kit_refuse(interp, "density", "heights spanning too many boxes"); goto done;
                    }
                    m0 = (long long)a0; m1 = (long long)a1;
                    np = m1 - m0 + 1;
                    k0 = (long long)c * nb;
                    E = (double *)kit_alloc(&sc, sizeof(double) * (size_t)(np * (nb + 1)));
                    if (!E) { kit_no_memory(interp); goto done; }
                    for (p = 0, mm = m0; mm <= m1; ++mm, ++p) {
                        double base = cz + Ln * ((double)mm - 0.5);
                        int bb;
                        E[p * (nb + 1)] = base;
                        for (bb = 0; bb < nb; ++bb) E[p * (nb + 1) + bb + 1] = base + Ln * (bb + 1) / nb;
                    }
                    for (a = 0; a < nz; ++a) {
                        double z = Z[a];
                        q = (long long)floor((z - cz) * iL + 0.5) - m0;
                        for (p = q - 1; p <= q + 1; ++p) {
                            const double *e;
                            long long lo, hi;
                            if (p < 0 || p >= np) continue;
                            e = E + p * (nb + 1);
                            if (!(z > e[0] && z <= e[nb])) continue;
                            /* the first edge at or above z, of e[1..nb] */
                            lo = 1; hi = nb;
                            while (lo < hi) {
                                long long md = (lo + hi) / 2;
                                if (e[md] >= z) hi = md; else lo = md + 1;
                            }
                            CNT[k0 + lo - 1] = CNT[k0 + lo - 1] + 1;
                        }
                    }
                }
            }
            /* the four profiles: each class's counts times its weights */
            for (kind = 0; kind < 4; ++kind) {
                double *acc = prof + (size_t)kind * nb;
                int any = 0;
                long long c;
                for (c = 0; c < ncls; ++c) {
                    double wk = wt[4 * c + kind], s;
                    if (wk == 0) continue;
                    s = wk / vol;
                    for (b = 0; b < (kit_size)nb; ++b) {
                        double v = s * (double)CNT[c * nb + b];
                        acc[b] = any ? acc[b] + v : v;
                    }
                    any = 1;
                }
                if (!any) for (b = 0; b < (kit_size)nb; ++b) acc[b] = 0.0;
            }
        }
        for (b = 0; b < 4 * (kit_size)nb; ++b) Tcl_ListObjAppendElement(NULL, out, Tcl_NewDoubleObj(prof[b]));
    }
    Tcl_SetObjResult(interp, out);
    code = TCL_OK;
done:
    if (out) Tcl_DecrRefCount(out);
    kit_scratch_free(&sc);
    return code;
}

int kit_area_density(Tcl_Interp *interp) {
    kit_twin(interp, "density", density_cmd);
    return TCL_OK;
}
