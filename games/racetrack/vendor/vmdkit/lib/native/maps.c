/*
 * Area maps (N2, decision 0023): the stamped maps (membrane map,
 * MembraneView's qmap and map answers). The twins of lib/vmd/membrane.tcl's
 * _stamp (with _stamp_frame), _stamp_ob and _map_stats, each answer as
 * text the Tcl procedure's. Registered here only (kit_area_maps); the Tcl
 * procedure calls ::vmdkit::native::_twin NAME first.
 * docs/modules/native.md, "How to add a twin", says the rest.
 *
 *   stamp  <-  _stamp heads leafs vals boxes pcs als in leaf mode nx ny x0 y0 dx dy Lp Lq r nblocks
 *     -> {S S2 RHO CNT SB RB npt nst}: S S2 RHO CNT nx*ny doubles each, row by
 *     row (a point never reached keeps its 0.0); SB RB nblocks*nx*ny doubles;
 *     npt nst integers. _stamp_frame's sums are part of it (the frames'
 *     order, each lipid's in index order: the same sums). 1e30 or more is
 *     "none" in vals; Tcl's round, int(ceil()), floor and % (a negative j
 *     % ny) kept. records: map (via _lipid_map: mean sd se rho cnt stamps
 *     points)
 *
 *   stamp_ob  <-  _stamp_ob heads leafs vals boxes pcs in leaf mode nx ny a bx by r nblocks
 *     -> as stamp's, in an oblique cell (kit_cell_of, kit_frac)
 *     records: map, a hexagonal box
 *
 *   map_stats  <-  _map_stats S S2 RHO SB RB G nblocks
 *     -> {mean sd se}: G values each, "" where a point was never reached
 *     records: map
 *
 *   mq_raw  <-  _mq_raw b compact
 *     -> a record's value of a frame as numbers: compact, its 4-byte floats
 *     as doubles (binary scan f*); else each value as it is, "1e30" for a
 *     blank one (num::blank: no text, not a number without text)
 *     records: map (the heads, the mapping atoms), and every reader of a
 *     record's frame
 *
 *   mq_values  <-  _mq_values rec q k mode   (a quantity not of the contacts)
 *     -> the value of quantity q for every lipid at frame k, 1e30 for none:
 *     area order tilt splay distance neighbours pair_thickness (the record
 *     as _mq_raw reads it), height (the heads' z), axisx axisy axisz (the
 *     lipid axis turned into the map's frame, z outward); refused: one, the
 *     geometry's quantities (the Tcl procedure answers)
 *     records: map, qmap. With the stamps compiled, reading the records was
 *     most of a map's time (2026-11-12: 98 ms of a 154 ms map of 598
 *     lipids, 41 frames, records not compact).
 *
 * What the twins refuse (the Tcl procedure then answers, or raises its own
 * error): lists of other lengths than the lipids' (`in`), a box side that
 * is an integer (x / Bp would be an integer division in Tcl) or not more
 * than 0, a place or value of a lipid that stamps that is not finite, an
 * integer value of 2^53 or more, grid indices beyond a billion, a grid of
 * no points, a zero step, a stamp of more than 1e8 points, a leaflet that
 * is not one letter, non-ASCII leaflets; for _mq_values, a quantity it does
 * not read, an integer z to negate, an axis Tcl's arithmetic would not take.
 */
#include "kit_native.h"

/* --- the arguments, read one at a time -------------------------------- */

/* A list's elements, each held (Tcl_IncrRefCount) until objs_drop: the
 * list itself may then change type (one Tcl value given for two
 * arguments) without the elements going. */
typedef struct {
    Tcl_Obj **e;
    kit_size n;
} Objs;

static int objs_take(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, Objs *out) {
    Tcl_Obj **e = NULL;
    kit_size n = 0, i;
    out->e = NULL;
    out->n = 0;
    if (Tcl_ListObjGetElements(interp, o, &n, &e) != TCL_OK) return TCL_ERROR;
    out->e = (Tcl_Obj **)kit_alloc(sc, sizeof(Tcl_Obj *) * (size_t)n);
    if (!out->e) return kit_no_memory(interp);
    for (i = 0; i < n; ++i) {
        out->e[i] = e[i];
        Tcl_IncrRefCount(e[i]);
    }
    out->n = n;
    return TCL_OK;
}

static void objs_drop(Objs *o) {
    kit_size i;
    for (i = 0; i < o->n; ++i) Tcl_DecrRefCount(o->e[i]);
    o->n = 0;
}

/* The list o's length (TCL_ERROR when it is not a list). */
static int list_length(Tcl_Interp *interp, Tcl_Obj *o, kit_size *n) {
    return Tcl_ListObjLength(interp, o, n);
}

static const Tcl_ObjType *double_type = NULL;

/* 1 for a number (the caller read it) Tcl's expr takes as an integer: not
 * a double, and written without a point, an exponent, Inf or NaN. */
static int int_like(Tcl_Obj *o) {
    const char *s;
    if (double_type && o->typePtr == double_type) return 0;
    for (s = Tcl_GetString(o); *s; ++s) {
        if (strchr(".eEnNiI", *s)) return 0;
    }
    return 1;
}

/* 1 for an integer of 2^53 or more, where Tcl's comparison with a double
 * (val > 1e29) is exact and C's of the double it becomes is not. */
static int big_integer(Tcl_Obj *o, double v) {
    return fabs(v) >= 9007199254740992.0 && int_like(o);
}

/* Exactly n numbers of list o into buf (copied before anything else is
 * read). exact_cmp: the values are compared with a double (val > 1e29):
 * an integer of 2^53 or more refused. */
static int doubles_exact(Tcl_Interp *interp, Tcl_Obj *o, double *buf, kit_size n, const char *what, int exact_cmp) {
    Tcl_Obj **e = NULL;
    kit_size m = 0, i;
    if (Tcl_ListObjGetElements(interp, o, &m, &e) != TCL_OK) return TCL_ERROR;
    if (m != n) return kit_refuse(interp, "stamp", what);
    for (i = 0; i < m; ++i) {
        if (Tcl_GetDoubleFromObj(NULL, e[i], &buf[i]) != TCL_OK) return kit_refuse(interp, "stamp", "a value is not a number");
        if (exact_cmp && big_integer(e[i], buf[i])) return kit_refuse(interp, "stamp", "an integer value of 2^53 or more");
    }
    return TCL_OK;
}

/* A frame's leaflets: exactly n ASCII letters into buf. */
static int letters_exact(Tcl_Interp *interp, Tcl_Obj *o, char *buf, kit_size n) {
    kit_size m = 0, i;
    const char *s = Tcl_GetStringFromObj(o, &m);
    if (m != n) return kit_refuse(interp, "stamp", "a frame's leaflets are not one letter a lipid");
    for (i = 0; i < m; ++i) {
        if ((unsigned char)s[i] >= 0x80) return kit_refuse(interp, "stamp", "a string of ASCII letters is taken");
        buf[i] = s[i];
    }
    return TCL_OK;
}

/* A frame's box {Bp Bq ?Bn? ?Bg?} as the Tcl procedures take it (lassign):
 * Bp and Bq doubles more than 0 (an integer side refused: x / Bp would be
 * an integer division in Tcl); Bg "" or missing for a rectangular box;
 * the cell made as _cell makes it. */
static int frame_box(Tcl_Interp *interp, Tcl_Obj *o, double *Bp, double *Bq, KitCell *cell) {
    Tcl_Obj **e = NULL;
    kit_size n = 0;
    double Bn = 0.0, Bg = 90.0;
    int oblique = 0;
    if (Tcl_ListObjGetElements(interp, o, &n, &e) != TCL_OK) return TCL_ERROR;
    if (n < 2) return kit_refuse(interp, "stamp", "a frame's box has no two sides");
    if (kit_double(interp, e[0], Bp, 0) != TCL_OK || kit_double(interp, e[1], Bq, 0) != TCL_OK) return TCL_ERROR;
    if (!(*Bp > 0) || !(*Bq > 0) || !kit_usable(*Bp) || !kit_usable(*Bq)) return kit_refuse(interp, "stamp", "a bad box");
    if (n >= 4) {
        kit_size len = 0;
        Tcl_GetStringFromObj(e[3], &len);
        if (len > 0) {
            if (kit_double(interp, e[3], &Bg, 1) != TCL_OK) return TCL_ERROR;
            if (!isfinite(Bg)) return kit_refuse(interp, "stamp", "a bad box angle");
            oblique = !(Bg == 90.0);
        }
    }
    if (oblique) {
        /* (the box height is _cell's Ln, used by nothing a map asks: any
         * value) */
        if (n >= 3 && Tcl_GetDoubleFromObj(NULL, e[2], &Bn) != TCL_OK) Bn = 0.0;
        kit_cell_of(*Bp, *Bq, Bn, Bg, cell);
        if (!(cell->by > 0) || !kit_usable(cell->bx) || !kit_usable(cell->by) || !isfinite(cell->lim2)) {
            return kit_refuse(interp, "stamp", "a bad cell");
        }
    } else {
        memset(cell, 0, sizeof(*cell));
    }
    return TCL_OK;
}

/* Two numbers, the first two of list o (lassign; at least two). */
static int two_doubles(Tcl_Interp *interp, Tcl_Obj *o, double *a, double *b, int exact) {
    Tcl_Obj **e = NULL;
    kit_size n = 0;
    if (Tcl_ListObjGetElements(interp, o, &n, &e) != TCL_OK) return TCL_ERROR;
    if (n < 2 || (exact && n != 2)) return kit_refuse(interp, "stamp", "a protein's centre is two numbers");
    if (Tcl_GetDoubleFromObj(NULL, e[0], a) != TCL_OK || Tcl_GetDoubleFromObj(NULL, e[1], b) != TCL_OK) {
        return kit_refuse(interp, "stamp", "a value is not a number");
    }
    if (!kit_usable(*a) || !kit_usable(*b)) return kit_refuse(interp, "stamp", "a protein's centre is not usable");
    return TCL_OK;
}

/* A number of a grid's arithmetic: finite. */
static int scalar(Tcl_Interp *interp, Tcl_Obj *o, double *v) {
    if (kit_double(interp, o, v, 1) != TCL_OK) return TCL_ERROR;
    if (!isfinite(*v) || fabs(*v) >= 1e12) return kit_refuse(interp, "stamp", "a grid's number is not usable");
    return TCL_OK;
}

/* int(ceil(v)) or int(floor(v)) of Tcl, for a v the caller made from
 * usable numbers: refused beyond a billion (a stamp that large never
 * ends in Tcl either). */
static int grid_index(Tcl_Interp *interp, double v, int *out) {
    if (!(fabs(v) < 1e9)) return kit_refuse(interp, "stamp", "a stamp beyond the grid's reach");
    *out = kit_trunc(v);
    return TCL_OK;
}

/* --- the sums of a map (_stamp's, _stamp_ob's and _stamp_frame's) ------ */

typedef struct {
    int G, nblocks, weighted;
    double *S, *S2, *RHO, *CNT, *SB, *RB, *FS, *WS;
    int *W, *touched;
    int nt;
    Tcl_WideInt npt, nst;
} Sums;

static int sums_init(Tcl_Interp *interp, KitScratch *sc, Sums *s, int nx, int ny, int nblocks, const double *in, kit_size N) {
    kit_size p;
    size_t G, GB;
    if (nx < 1 || ny < 1) return kit_refuse(interp, "stamp", "a grid of no points");
    if (nblocks < 1) return kit_refuse(interp, "stamp", "no blocks of frames");
    if ((double)nx * (double)ny > 1e8 || (double)nx * (double)ny * (double)nblocks > 1e9) {
        return kit_refuse(interp, "stamp", "a grid too large");
    }
    G = (size_t)nx * (size_t)ny;
    GB = G * (size_t)nblocks;
    memset(s, 0, sizeof(*s));
    s->G = (int)G;
    s->nblocks = nblocks;
    s->S = (double *)kit_calloc(sc, G, sizeof(double));
    s->S2 = (double *)kit_calloc(sc, G, sizeof(double));
    s->RHO = (double *)kit_calloc(sc, G, sizeof(double));
    s->CNT = (double *)kit_calloc(sc, G, sizeof(double));
    s->FS = (double *)kit_calloc(sc, G, sizeof(double));
    s->WS = (double *)kit_calloc(sc, G, sizeof(double));
    s->SB = (double *)kit_calloc(sc, GB, sizeof(double));
    s->RB = (double *)kit_calloc(sc, GB, sizeof(double));
    s->W = (int *)kit_calloc(sc, G, sizeof(int));
    s->touched = (int *)kit_alloc(sc, G * sizeof(int));
    if (!s->S || !s->S2 || !s->RHO || !s->CNT || !s->FS || !s->WS || !s->SB || !s->RB || !s->W || !s->touched) {
        return kit_no_memory(interp);
    }
    /* (since 1.6.0: weights other than 0 and 1, the mapping atoms' shares
     * of their lipids; the counts are then their sums) */
    for (p = 0; p < N; ++p) {
        if (in[p] != 0 && in[p] != 1) { s->weighted = 1; break; }
    }
    return TCL_OK;
}

/* A lipid's stamp at grid point q: _stamp's lines after `incr npt`. */
static void stamp_point(Sums *s, int q, double val, double use) {
    int w = s->W[q];
    if (!w) s->touched[s->nt++] = q;
    s->W[q] = w + 1;
    s->FS[q] = s->FS[q] + val;
    if (s->weighted) s->WS[q] = s->WS[q] + use;
}

/* _stamp_frame: a frame's value at each point reached, the mean of its
 * lipids, added to the sums, and the frame's counts cleared. */
static void frame_end(Sums *s, int blk) {
    size_t b0 = (size_t)blk * (size_t)s->G;
    int t;
    for (t = 0; t < s->nt; ++t) {
        int q = s->touched[t];
        int w = s->W[q];
        double f = s->FS[q] / (double)w;
        size_t qb = b0 + (size_t)q;
        s->S[q] = s->S[q] + f;
        s->S2[q] = s->S2[q] + f * f;
        s->RHO[q] = s->RHO[q] + 1.0;
        if (s->weighted) {
            s->CNT[q] = s->CNT[q] + s->WS[q];
            s->WS[q] = 0.0;
        } else {
            s->CNT[q] = s->CNT[q] + (double)w;
        }
        s->SB[qb] = s->SB[qb] + f;
        s->RB[qb] = s->RB[qb] + 1.0;
        s->W[q] = 0;
        s->FS[q] = 0.0;
    }
    s->nt = 0;
}

/* A list of n doubles, a 0.0 (a point never reached, or a sum of 0) the
 * one value zero (as lrepeat's 0.0 is one value). */
static Tcl_Obj *double_list(const double *v, size_t n, Tcl_Obj *zero) {
    Tcl_Obj *l = Tcl_NewListObj(0, NULL);
    size_t i;
    for (i = 0; i < n; ++i) {
        if (v[i] == 0.0 && !signbit(v[i])) Tcl_ListObjAppendElement(NULL, l, zero);
        else Tcl_ListObjAppendElement(NULL, l, Tcl_NewDoubleObj(v[i]));
    }
    return l;
}

/* {S S2 RHO CNT SB RB npt nst} */
static int sums_answer(Tcl_Interp *interp, const Sums *s) {
    Tcl_Obj *zero = Tcl_NewDoubleObj(0.0), *out = Tcl_NewListObj(0, NULL);
    size_t G = (size_t)s->G, GB = G * (size_t)s->nblocks;
    Tcl_IncrRefCount(zero);
    Tcl_ListObjAppendElement(NULL, out, double_list(s->S, G, zero));
    Tcl_ListObjAppendElement(NULL, out, double_list(s->S2, G, zero));
    Tcl_ListObjAppendElement(NULL, out, double_list(s->RHO, G, zero));
    Tcl_ListObjAppendElement(NULL, out, double_list(s->CNT, G, zero));
    Tcl_ListObjAppendElement(NULL, out, double_list(s->SB, GB, zero));
    Tcl_ListObjAppendElement(NULL, out, double_list(s->RB, GB, zero));
    Tcl_ListObjAppendElement(NULL, out, Tcl_NewWideIntObj(s->npt));
    Tcl_ListObjAppendElement(NULL, out, Tcl_NewWideIntObj(s->nst));
    Tcl_DecrRefCount(zero);
    Tcl_SetObjResult(interp, out);
    return TCL_OK;
}

/* The answers a sum must give as Tcl's expr would: finite (Tcl raises an
 * error where C goes to an infinity). */
static int sums_finite(Tcl_Interp *interp, const Sums *s) {
    size_t i, G = (size_t)s->G, GB = G * (size_t)s->nblocks;
    for (i = 0; i < G; ++i) {
        if (!isfinite(s->S[i]) || !isfinite(s->S2[i]) || !isfinite(s->CNT[i])) {
            return kit_refuse(interp, "stamp", "a sum beyond a double");
        }
    }
    for (i = 0; i < GB; ++i) {
        if (!isfinite(s->SB[i])) return kit_refuse(interp, "stamp", "a sum beyond a double");
    }
    return TCL_OK;
}

/* The frames' lists, read as the Tcl procedures' foreach reads them. */
typedef struct {
    Objs heads, leafs, vals, boxes, pcs, als;
    double *in, *h, *v;
    char *ls;
    kit_size N;
    char leaf;    /* u, l, or b: u or l */
    int mode;     /* 0 box, 1 centred, 2 protein */
} Frames;

static int frames_read(Tcl_Interp *interp, KitScratch *sc, Frames *f, Tcl_Obj *const objv[], int with_als, int base) {
    /* objv[base]: heads leafs vals boxes pcs ?als? in leaf mode */
    KitDoubles in;
    kit_size n = 0;
    const char *s;
    int k = base;
    memset(f, 0, sizeof(*f));
    /* (the scalars first: no list is held while a value changes type) */
    s = Tcl_GetStringFromObj(objv[k + (with_als ? 7 : 6)], &n);
    if (n != 1 || (s[0] != 'u' && s[0] != 'l' && s[0] != 'b')) return kit_refuse(interp, "stamp", "the leaflet is u, l or b");
    f->leaf = s[0];
    s = Tcl_GetString(objv[k + (with_als ? 8 : 7)]);
    if (strcmp(s, "protein") == 0) f->mode = 2;
    else if (strcmp(s, "centred") == 0) f->mode = 1;
    else f->mode = 0;
    if (kit_doubles(interp, sc, objv[k + (with_als ? 6 : 5)], &in, 0) != TCL_OK) return TCL_ERROR;
    f->in = in.v;
    f->N = in.n;
    if (objs_take(interp, sc, objv[k], &f->heads) != TCL_OK) return TCL_ERROR;
    if (objs_take(interp, sc, objv[k + 1], &f->leafs) != TCL_OK) return TCL_ERROR;
    if (objs_take(interp, sc, objv[k + 2], &f->vals) != TCL_OK) return TCL_ERROR;
    if (objs_take(interp, sc, objv[k + 3], &f->boxes) != TCL_OK) return TCL_ERROR;
    if (objs_take(interp, sc, objv[k + 4], &f->pcs) != TCL_OK) return TCL_ERROR;
    if (with_als && objs_take(interp, sc, objv[k + 5], &f->als) != TCL_OK) return TCL_ERROR;
    {
        kit_size p;
        for (p = 0; p < f->N; ++p) {
            if (!isfinite(f->in[p])) return kit_refuse(interp, "stamp", "a lipid's weight is not finite");
        }
    }
    f->h = (double *)kit_alloc(sc, sizeof(double) * 3 * (size_t)f->N);
    f->v = (double *)kit_alloc(sc, sizeof(double) * (size_t)f->N);
    f->ls = (char *)kit_alloc(sc, (size_t)f->N + 1);
    if (!f->h || !f->v || !f->ls) return kit_no_memory(interp);
    /* (every frame has its leaflets, values and box; a centred or
     * protein-fixed map its protein's centre, and angle) */
    if (f->leafs.n != f->heads.n || f->vals.n != f->heads.n || f->boxes.n != f->heads.n) {
        return kit_refuse(interp, "stamp", "the frames' lists are not of one length");
    }
    if (f->mode != 0 && (f->pcs.n != f->heads.n || (with_als && f->mode == 2 && f->als.n != f->heads.n))) {
        return kit_refuse(interp, "stamp", "the frames' lists are not of one length");
    }
    return TCL_OK;
}

static void frames_drop(Frames *f) {
    objs_drop(&f->heads);
    objs_drop(&f->leafs);
    objs_drop(&f->vals);
    objs_drop(&f->boxes);
    objs_drop(&f->pcs);
    objs_drop(&f->als);
}

/* Frame fi's lists into f->h, f->v, f->ls: 0 when its values are none
 * (the frame is skipped), 1 read, -1 refused. */
static int frame_read(Tcl_Interp *interp, Frames *f, kit_size fi) {
    kit_size nv = 0;
    if (list_length(interp, f->vals.e[fi], &nv) != TCL_OK) return -1;
    if (nv == 0) return 0;
    if (doubles_exact(interp, f->vals.e[fi], f->v, f->N, "a frame's values are not one a lipid", 1) != TCL_OK) return -1;
    if (doubles_exact(interp, f->heads.e[fi], f->h, 3 * f->N, "a frame's heads are not x y z a lipid", 0) != TCL_OK) return -1;
    if (letters_exact(interp, f->leafs.e[fi], f->ls, f->N) != TCL_OK) return -1;
    return 1;
}

/* 1 when lipid p stamps (it counts, has a value, is of the leaflet);
 * refused (-1) when a lipid that stamps has a value or place Tcl's expr
 * would not take. */
static int stamps(Tcl_Interp *interp, const Frames *f, kit_size p) {
    double use = f->in[p], val = f->v[p];
    char c = f->ls[p];
    if (use == 0 || val > 1e29) return 0;
    if (f->leaf == 'b') {
        if (c != 'u' && c != 'l') return 0;
    } else if (c != f->leaf) {
        return 0;
    }
    if (!isfinite(val)) { kit_refuse(interp, "stamp", "a value is not finite"); return -1; }
    /* (a head far out stamps where Tcl's arithmetic puts it; the grid's
     * indices are checked) */
    if (!isfinite(f->h[3 * p]) || !isfinite(f->h[3 * p + 1])) {
        kit_refuse(interp, "stamp", "a head's place is not finite");
        return -1;
    }
    return 1;
}

/* _stamp heads leafs vals boxes pcs als in leaf mode nx ny x0 y0 dx dy Lp Lq r nblocks */
static int stamp_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    Frames f;
    Sums s;
    int nx, ny, nblocks, rc = TCL_ERROR;
    double x0, y0, dx, dy, Lp, Lq, r, r2;
    kit_size fi, nu;
    (void)cd;
    memset(&f, 0, sizeof(f));
    if (objc != 20) {
        Tcl_WrongNumArgs(interp, 1, objv, "heads leafs vals boxes pcs als in leaf mode nx ny x0 y0 dx dy Lp Lq r nblocks");
        return TCL_ERROR;
    }
    /* (the scalars first) */
    if (kit_int(interp, objv[10], &nx) != TCL_OK || kit_int(interp, objv[11], &ny) != TCL_OK ||
        scalar(interp, objv[12], &x0) != TCL_OK || scalar(interp, objv[13], &y0) != TCL_OK ||
        scalar(interp, objv[14], &dx) != TCL_OK || scalar(interp, objv[15], &dy) != TCL_OK ||
        scalar(interp, objv[16], &Lp) != TCL_OK || scalar(interp, objv[17], &Lq) != TCL_OK ||
        scalar(interp, objv[18], &r) != TCL_OK || kit_int(interp, objv[19], &nblocks) != TCL_OK) goto done;
    if (!(dx > 0) || !(dy > 0)) { kit_refuse(interp, "stamp", "a grid step not more than 0"); goto done; }
    if (frames_read(interp, &sc, &f, objv, 1, 1) != TCL_OK) goto done;
    if (sums_init(interp, &sc, &s, nx, ny, nblocks, f.in, f.N) != TCL_OK) goto done;
    r2 = r * r;
    nu = f.heads.n;
    for (fi = 0; fi < nu; ++fi) {
        int blk = (int)(((Tcl_WideInt)fi * nblocks) / (Tcl_WideInt)nu);
        int got, periodic = f.mode != 2;
        double Bp, Bq, ox = 0.0, oy = 0.0, cs = 1.0, sn = 0.0, cx = 0.0, cy = 0.0;
        KitCell ob;
        kit_size p;
        got = frame_read(interp, &f, fi);
        if (got < 0) goto done;
        if (got == 0) continue;
        if (frame_box(interp, f.boxes.e[fi], &Bp, &Bq, &ob) != TCL_OK) goto done;
        if (f.mode == 1) {
            if (two_doubles(interp, f.pcs.e[fi], &cx, &cy, 0) != TCL_OK) goto done;
            ox = cx / Bp - 0.5;
            oy = cy / Bq - 0.5;
        } else if (f.mode == 2) {
            double al;
            if (two_doubles(interp, f.pcs.e[fi], &cx, &cy, 0) != TCL_OK) goto done;
            if (kit_double(interp, f.als.e[fi], &al, 1) != TCL_OK) goto done;
            if (!kit_usable(al)) { kit_refuse(interp, "stamp", "a protein's angle is not usable"); goto done; }
            cs = cos(al);
            sn = sin(al);
        }
        for (p = 0; p < f.N; ++p) {
            double x, y, gu, gv, val = f.v[p], use = f.in[p];
            int i0, i1, j0, j1, i, j, st;
            st = stamps(interp, &f, p);
            if (st < 0) goto done;
            if (!st) continue;
            x = f.h[3 * p];
            y = f.h[3 * p + 1];
            /* the head in the frame of the map, from the grid's corner */
            if (f.mode == 2) {
                double ex = x - cx, ey = y - cy;
                if (!ob.oblique) {
                    ex = ex - Bp * kit_round(ex / Bp);
                    ey = ey - Bq * kit_round(ey / Bq);
                } else {
                    double out[3];
                    kit_mio(ex, ey, 0.0, &ob, out);
                    ex = out[0];
                    ey = out[1];
                }
                gu = ex * cs + ey * sn - x0;
                gv = -ex * sn + ey * cs - y0;
            } else {
                double fx = x / Bp - ox, fy = y / Bq - oy;
                gu = (fx - floor(fx)) * Lp;
                gv = (fy - floor(fy)) * Lq;
            }
            /* the grid points within r of it */
            if (grid_index(interp, ceil((gu - r) / dx - 0.5), &i0) != TCL_OK ||
                grid_index(interp, floor((gu + r) / dx - 0.5), &i1) != TCL_OK ||
                grid_index(interp, ceil((gv - r) / dy - 0.5), &j0) != TCL_OK ||
                grid_index(interp, floor((gv + r) / dy - 0.5), &j1) != TCL_OK) goto done;
            if (i1 >= i0 && j1 >= j0 && (double)(i1 - i0 + 1) * (double)(j1 - j0 + 1) > 1e8) {
                kit_refuse(interp, "stamp", "a stamp of too many points");
                goto done;
            }
            s.nst++;
            for (j = j0; j <= j1; ++j) {
                double ey = (j + 0.5) * dy - gv;
                int rowok = 1, row = 0;
                if (periodic) {
                    row = kit_imod(j, ny) * nx;
                } else if (j < 0 || j >= ny) {
                    rowok = 0;
                } else {
                    row = j * nx;
                }
                for (i = i0; i <= i1; ++i) {
                    double ex = (i + 0.5) * dx - gu;
                    int q;
                    if (ex * ex + ey * ey > r2) continue;
                    s.npt++;
                    if (!rowok) continue;
                    if (periodic) {
                        q = row + kit_imod(i, nx);
                    } else if (i < 0 || i >= nx) {
                        continue;
                    } else {
                        q = row + i;
                    }
                    stamp_point(&s, q, val, use);
                }
            }
        }
        frame_end(&s, blk);
    }
    if (sums_finite(interp, &s) != TCL_OK) goto done;
    rc = sums_answer(interp, &s);
done:
    frames_drop(&f);
    kit_scratch_free(&sc);
    return rc;
}

/* _stamp_ob heads leafs vals boxes pcs in leaf mode nx ny a bx by r nblocks */
static int stamp_ob_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    Frames f;
    Sums s;
    int nx, ny, nblocks, rc = TCL_ERROR;
    double a, bx, by, r, r2, b, sg, ra, rb;
    kit_size fi, nu;
    (void)cd;
    memset(&f, 0, sizeof(f));
    if (objc != 16) {
        Tcl_WrongNumArgs(interp, 1, objv, "heads leafs vals boxes pcs in leaf mode nx ny a bx by r nblocks");
        return TCL_ERROR;
    }
    if (kit_int(interp, objv[9], &nx) != TCL_OK || kit_int(interp, objv[10], &ny) != TCL_OK ||
        scalar(interp, objv[11], &a) != TCL_OK || scalar(interp, objv[12], &bx) != TCL_OK ||
        scalar(interp, objv[13], &by) != TCL_OK || scalar(interp, objv[14], &r) != TCL_OK ||
        kit_int(interp, objv[15], &nblocks) != TCL_OK) goto done;
    if (frames_read(interp, &sc, &f, objv, 0, 1) != TCL_OK) goto done;
    if (sums_init(interp, &sc, &s, nx, ny, nblocks, f.in, f.N) != TCL_OK) goto done;
    r2 = r * r;
    b = hypot(bx, by);
    if (!(b > 0)) { kit_refuse(interp, "stamp_ob", "a cell of no side"); goto done; }
    sg = by / b;
    if (!(a * sg != 0) || !(b * sg != 0)) { kit_refuse(interp, "stamp_ob", "a flat cell"); goto done; }
    ra = r / (a * sg);
    rb = r / (b * sg);
    if (!kit_usable(ra) || !kit_usable(rb)) { kit_refuse(interp, "stamp_ob", "a flat cell"); goto done; }
    nu = f.heads.n;
    for (fi = 0; fi < nu; ++fi) {
        int blk = (int)(((Tcl_WideInt)fi * nblocks) / (Tcl_WideInt)nu);
        int got;
        double Bp, Bq, ox = 0.0, oy = 0.0;
        KitCell ob;
        kit_size p;
        got = frame_read(interp, &f, fi);
        if (got < 0) goto done;
        if (got == 0) continue;
        if (frame_box(interp, f.boxes.e[fi], &Bp, &Bq, &ob) != TCL_OK) goto done;
        if (f.mode == 1) {
            double cx, cy, pa, pb;
            /* (_frac {*}$pc: exactly two) */
            if (two_doubles(interp, f.pcs.e[fi], &cx, &cy, 1) != TCL_OK) goto done;
            kit_frac(cx, cy, Bp, Bq, &ob, &pa, &pb);
            ox = pa - 0.5;
            oy = pb - 0.5;
        }
        for (p = 0; p < f.N; ++p) {
            double fa, fb, val = f.v[p], use = f.in[p];
            int i0, i1, j0, j1, i, j, st;
            st = stamps(interp, &f, p);
            if (st < 0) goto done;
            if (!st) continue;
            kit_frac(f.h[3 * p], f.h[3 * p + 1], Bp, Bq, &ob, &fa, &fb);
            fa = fa - ox;
            fb = fb - oy;
            fa = fa - floor(fa);
            fb = fb - floor(fb);
            if (grid_index(interp, ceil((fa - ra) * nx - 0.5), &i0) != TCL_OK ||
                grid_index(interp, floor((fa + ra) * nx - 0.5), &i1) != TCL_OK ||
                grid_index(interp, ceil((fb - rb) * ny - 0.5), &j0) != TCL_OK ||
                grid_index(interp, floor((fb + rb) * ny - 0.5), &j1) != TCL_OK) goto done;
            if (i1 >= i0 && j1 >= j0 && (double)(i1 - i0 + 1) * (double)(j1 - j0 + 1) > 1e8) {
                kit_refuse(interp, "stamp_ob", "a stamp of too many points");
                goto done;
            }
            s.nst++;
            for (j = j0; j <= j1; ++j) {
                double db = (j + 0.5) / ny - fb;
                double ey = db * by, eb = db * bx;
                int row = kit_imod(j, ny) * nx;
                for (i = i0; i <= i1; ++i) {
                    double ex = ((i + 0.5) / nx - fa) * a + eb;
                    if (ex * ex + ey * ey > r2) continue;
                    s.npt++;
                    stamp_point(&s, row + kit_imod(i, nx), val, use);
                }
            }
        }
        frame_end(&s, blk);
    }
    if (sums_finite(interp, &s) != TCL_OK) goto done;
    rc = sums_answer(interp, &s);
done:
    frames_drop(&f);
    kit_scratch_free(&sc);
    return rc;
}

/* --- a record's values (_mq_raw, _mq_values) -------------------------- */

/* num::blank: a value with no text that is a number is not blank;
 * otherwise blank when its text is empty. */
static int blank(Tcl_Obj *o) {
    kit_size n = 0;
    double d;
    if (o->bytes) return o->length == 0;
    if (Tcl_GetDoubleFromObj(NULL, o, &d) == TCL_OK) return 0;
    Tcl_GetStringFromObj(o, &n);
    return n == 0;
}

/* binary scan b f*: the whole 4-byte floats of b's bytes (a byte or three
 * left over are not read), copied. */
static int floats_of(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, float **out, kit_size *n) {
#if TCL_MAJOR_VERSION >= 9
    Tcl_Size len = 0;
    const unsigned char *b = Tcl_GetBytesFromObj(interp, o, &len);
    if (!b) return TCL_ERROR;
#else
    int len = 0;
    const unsigned char *b = Tcl_GetByteArrayFromObj(o, &len);
#endif
    *n = len / (kit_size)sizeof(float);
    *out = (float *)kit_alloc(sc, (size_t)*n * sizeof(float));
    if (!*out) return kit_no_memory(interp);
    memcpy(*out, b, (size_t)*n * sizeof(float));
    return TCL_OK;
}

/* _mq_raw b compact, its values appended to out: compact, the 4-byte
 * floats as binary scan f* gives them; else each value, none (the text
 * 1e30) for a blank one. */
static int raw_into(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *b, int compact, Tcl_Obj *out, Tcl_Obj *none) {
    if (compact) {
        float *f = NULL;
        kit_size n = 0, i;
        if (floats_of(interp, sc, b, &f, &n) != TCL_OK) return TCL_ERROR;
        for (i = 0; i < n; ++i) Tcl_ListObjAppendElement(NULL, out, Tcl_NewDoubleObj((double)f[i]));
    } else {
        Tcl_Obj **e = NULL;
        kit_size n = 0, i;
        if (Tcl_ListObjGetElements(interp, b, &n, &e) != TCL_OK) return TCL_ERROR;
        for (i = 0; i < n; ++i) Tcl_ListObjAppendElement(NULL, out, blank(e[i]) ? none : e[i]);
    }
    return TCL_OK;
}

/* _mq_raw b compact */
static int mq_raw_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    Tcl_Obj *out, *none;
    int compact, rc;
    (void)cd;
    if (objc != 3) { Tcl_WrongNumArgs(interp, 1, objv, "b compact"); return TCL_ERROR; }
    /* (the flag first: b may be the same value) */
    if (Tcl_GetBooleanFromObj(NULL, objv[2], &compact) != TCL_OK) return kit_refuse(interp, "mq_raw", "compact is not a boolean");
    out = Tcl_NewListObj(0, NULL);
    none = Tcl_NewStringObj("1e30", 4);
    Tcl_IncrRefCount(out);
    Tcl_IncrRefCount(none);
    rc = raw_into(interp, &sc, objv[1], compact, out, none);
    if (rc == TCL_OK) Tcl_SetObjResult(interp, out);
    Tcl_DecrRefCount(none);
    Tcl_DecrRefCount(out);
    kit_scratch_free(&sc);
    return rc;
}

/* The record key's frame k ("" when there is no such frame, as lindex),
 * held: NULL with a refusal when the records have no such key. */
static Tcl_Obj *record_frame(Tcl_Interp *interp, Tcl_Obj *rec, const char *key, int k) {
    Tcl_Obj *kobj = Tcl_NewStringObj(key, -1), *list = NULL, *f = NULL;
    Tcl_IncrRefCount(kobj);
    if (Tcl_DictObjGet(interp, rec, kobj, &list) != TCL_OK || !list) {
        Tcl_DecrRefCount(kobj);
        if (!list) kit_refuse(interp, "mq_values", "the records have no such key");
        return NULL;
    }
    Tcl_DecrRefCount(kobj);
    if (k >= 0 && Tcl_ListObjIndex(interp, list, k, &f) != TCL_OK) return NULL;
    if (!f) f = Tcl_NewObj();
    Tcl_IncrRefCount(f);
    return f;
}

/* _mq_values rec q k mode (q not a contact quantity: the Tcl procedure
 * asks after its own test) */
static int mq_values_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    static const char *const direct[][2] = {
        {"area", "voronoi"}, {"order", "order_lipid"}, {"tilt", "tilt"}, {"splay", "splay"},
        {"distance", "pdist"}, {"neighbours", "neighbours"}, {"pair_thickness", "pair_thickness"}};
    KitScratch sc = KIT_SCRATCH_INIT;
    Tcl_Obj *raw = NULL, *out = NULL, *none = NULL, *frame = NULL, *leafo = NULL, *cobj = NULL, *ckey;
    const char *q, *mode;
    int k, c = 0, rc = TCL_ERROR, kind = -1;
    size_t d;
    (void)cd;
    if (objc != 5) { Tcl_WrongNumArgs(interp, 1, objv, "rec q k mode"); return TCL_ERROR; }
    /* (the words and the frame first, then the records) */
    q = Tcl_GetString(objv[2]);
    mode = Tcl_GetString(objv[4]);
    if (kit_int(interp, objv[3], &k) != TCL_OK) return TCL_ERROR;
    for (d = 0; d < sizeof(direct) / sizeof(direct[0]); ++d) {
        if (strcmp(q, direct[d][0]) == 0) { kind = (int)d; break; }
    }
    if (kind < 0) {
        if (strcmp(q, "height") == 0) kind = 100;
        else if (strcmp(q, "axisx") == 0) kind = 101;
        else if (strcmp(q, "axisy") == 0) kind = 102;
        else if (strcmp(q, "axisz") == 0) kind = 103;
        else return kit_refuse(interp, "mq_values", "a quantity the Tcl procedure reads (one, the geometry's)");
    }
    ckey = Tcl_NewStringObj("compact", 7);
    Tcl_IncrRefCount(ckey);
    if (Tcl_DictObjGet(interp, objv[1], ckey, &cobj) != TCL_OK) { Tcl_DecrRefCount(ckey); return TCL_ERROR; }
    Tcl_DecrRefCount(ckey);
    if (cobj && Tcl_GetBooleanFromObj(NULL, cobj, &c) != TCL_OK) return kit_refuse(interp, "mq_values", "compact is not a boolean");
    none = Tcl_NewStringObj("1e30", 4);
    raw = Tcl_NewListObj(0, NULL);
    Tcl_IncrRefCount(none);
    Tcl_IncrRefCount(raw);
    if (kind < 100) {
        frame = record_frame(interp, objv[1], direct[kind][1], k);
        if (!frame || raw_into(interp, &sc, frame, c, raw, none) != TCL_OK) goto done;
        Tcl_SetObjResult(interp, raw);
        rc = TCL_OK;
        goto done;
    }
    out = Tcl_NewListObj(0, NULL);
    Tcl_IncrRefCount(out);
    if (kind == 100) {
        /* foreach {x y z} the heads: lappend z ("" past the end) */
        Tcl_Obj **e = NULL;
        kit_size n = 0, g;
        frame = record_frame(interp, objv[1], "heads", k);
        if (!frame || raw_into(interp, &sc, frame, c, raw, none) != TCL_OK) goto done;
        if (Tcl_ListObjGetElements(interp, raw, &n, &e) != TCL_OK) goto done;
        for (g = 2; g < n + 2; g += 3) Tcl_ListObjAppendElement(NULL, out, g < n ? e[g] : Tcl_NewObj());
    } else {
        /* the lipid axis: z along the leaflet's outward normal; x, y in the
         * map's frame (turned with the protein in its own) */
        Tcl_Obj **e = NULL;
        kit_size n = 0, nl = 0, p, np;
        const char *ls;
        char *letters;
        double cs = 1.0, sn = 0.0;
        if (strcmp(mode, "protein") == 0) {
            Tcl_Obj *ao = record_frame(interp, objv[1], "protein_angle", k);
            double a;
            if (!ao) goto done;
            if (kit_double(interp, ao, &a, 1) != TCL_OK) { Tcl_DecrRefCount(ao); goto done; }
            Tcl_DecrRefCount(ao);
            if (!kit_usable(a)) { kit_refuse(interp, "mq_values", "a protein's angle is not usable"); goto done; }
            cs = cos(a);
            sn = sin(a);
        }
        leafo = record_frame(interp, objv[1], "leaf", k);
        if (!leafo) goto done;
        ls = Tcl_GetStringFromObj(leafo, &nl);
        letters = (char *)kit_alloc(&sc, (size_t)nl + 1);
        if (!letters) { kit_no_memory(interp); goto done; }
        for (p = 0; p < nl; ++p) {
            if ((unsigned char)ls[p] >= 0x80) { kit_refuse(interp, "mq_values", "a string of ASCII letters is taken"); goto done; }
            letters[p] = ls[p];
        }
        frame = record_frame(interp, objv[1], "axis", k);
        if (!frame || raw_into(interp, &sc, frame, c, raw, none) != TCL_OK) goto done;
        if (Tcl_ListObjGetElements(interp, raw, &n, &e) != TCL_OK) goto done;
        /* (foreach over both: the axes x y z a lipid, and as many leaflets
         * or fewer) */
        if (n % 3 != 0 || nl > n / 3) { kit_refuse(interp, "mq_values", "the axes and leaflets are not one a lipid"); goto done; }
        np = n / 3;
        for (p = 0; p < np; ++p) {
            double v[3];
            int j;
            for (j = 0; j < 3; ++j) {
                if (Tcl_GetDoubleFromObj(NULL, e[3 * p + j], &v[j]) != TCL_OK || !(fabs(v[j]) < 1e300)) {
                    kit_refuse(interp, "mq_values", "an axis' component is not a number Tcl's arithmetic takes");
                    goto done;
                }
            }
            if (fabs(v[0]) + fabs(v[1]) + fabs(v[2]) == 0 || v[0] > 1e29) {
                Tcl_ListObjAppendElement(NULL, out, none);
                continue;
            }
            if (kind == 101) {
                Tcl_ListObjAppendElement(NULL, out, Tcl_NewDoubleObj(v[0] * cs + v[1] * sn));
            } else if (kind == 102) {
                Tcl_ListObjAppendElement(NULL, out, Tcl_NewDoubleObj(-v[0] * sn + v[1] * cs));
            } else if (p < nl && letters[p] == 'l') {
                /* (-$nz: an integer would stay one) */
                if (int_like(e[3 * p + 2])) {
                    kit_refuse(interp, "mq_values", "an integer axis' component");
                    goto done;
                }
                Tcl_ListObjAppendElement(NULL, out, Tcl_NewDoubleObj(-v[2]));
            } else {
                Tcl_ListObjAppendElement(NULL, out, e[3 * p + 2]);
            }
        }
    }
    Tcl_SetObjResult(interp, out);
    rc = TCL_OK;
done:
    if (frame) Tcl_DecrRefCount(frame);
    if (leafo) Tcl_DecrRefCount(leafo);
    if (out) Tcl_DecrRefCount(out);
    if (raw) Tcl_DecrRefCount(raw);
    if (none) Tcl_DecrRefCount(none);
    kit_scratch_free(&sc);
    return rc;
}

/* --- _map_stats ---------------------------------------------------------- */

/* A list of exactly n numbers, doubles (an integer refused: Tcl's
 * arithmetic on two would stay an integer), finite. */
static int stats_list(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, size_t n, double **out) {
    KitDoubles d;
    kit_size i;
    if (kit_doubles(interp, sc, o, &d, 1) != TCL_OK) return TCL_ERROR;
    if ((size_t)d.n != n) return kit_refuse(interp, "map_stats", "a list of another length than the grid's");
    for (i = 0; i < d.n; ++i) {
        if (d.isint[i]) return kit_refuse(interp, "map_stats", "an integer where the Tcl procedure's arithmetic would keep one");
        if (!isfinite(d.v[i])) return kit_refuse(interp, "map_stats", "a value is not finite");
    }
    *out = d.v;
    return TCL_OK;
}

/* _map_stats S S2 RHO SB RB G nblocks -> {mean sd se} */
static int map_stats_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    KitScratch sc = KIT_SCRATCH_INIT;
    KitList lm = {NULL, NULL}, ld = {NULL, NULL}, le = {NULL, NULL};
    double *S, *S2, *RHO, *SB, *RB, *bm;
    int G, nblocks, q, rc = TCL_ERROR;
    (void)cd;
    if (objc != 8) { Tcl_WrongNumArgs(interp, 1, objv, "S S2 RHO SB RB G nblocks"); return TCL_ERROR; }
    if (kit_int(interp, objv[6], &G) != TCL_OK || kit_int(interp, objv[7], &nblocks) != TCL_OK) goto done;
    if (G < 0 || nblocks < 0 || (double)G * (double)nblocks > 1e9) { kit_refuse(interp, "map_stats", "a bad grid"); goto done; }
    if (stats_list(interp, &sc, objv[1], (size_t)G, &S) != TCL_OK || stats_list(interp, &sc, objv[2], (size_t)G, &S2) != TCL_OK ||
        stats_list(interp, &sc, objv[3], (size_t)G, &RHO) != TCL_OK ||
        stats_list(interp, &sc, objv[4], (size_t)G * (size_t)nblocks, &SB) != TCL_OK ||
        stats_list(interp, &sc, objv[5], (size_t)G * (size_t)nblocks, &RB) != TCL_OK) goto done;
    bm = (double *)kit_alloc(&sc, sizeof(double) * ((size_t)nblocks + 1));
    if (!bm) { kit_no_memory(interp); goto done; }
    kit_list_begin(&lm);
    kit_list_begin(&ld);
    kit_list_begin(&le);
    for (q = 0; q < G; ++q) {
        double s = S[q], s2 = S2[q], n = RHO[q], mean, d = 0.0;
        int hasd = 0, nb = 0, b;
        if (n <= 0) { kit_list_empty(&lm); kit_list_empty(&ld); kit_list_empty(&le); continue; }
        mean = s / n;
        if (n > 1) {
            double x = (s2 - s * s / n) / (n - 1);
            d = sqrt(x > 0.0 ? x : 0.0);
            hasd = 1;
        }
        for (b = 0; b < nblocks; ++b) {
            size_t k = (size_t)b * (size_t)G + (size_t)q;
            double rb = RB[k];
            if (rb > 0) bm[nb++] = SB[k] / rb;
        }
        if (!isfinite(mean) || !isfinite(d)) { kit_refuse(interp, "map_stats", "a value beyond a double"); goto done; }
        kit_list_double(&lm, mean);
        if (hasd) kit_list_double(&ld, d); else kit_list_empty(&ld);
        if (nb >= 3) {
            /* _msd_sample bm / sqrt(the blocks) */
            double m = 0.0, ss = 0.0, se;
            int k;
            for (k = 0; k < nb; ++k) {
                if (!isfinite(bm[k])) { kit_refuse(interp, "map_stats", "a value beyond a double"); goto done; }
                m = m + bm[k];
            }
            m = m / nb;
            for (k = 0; k < nb; ++k) ss = ss + (bm[k] - m) * (bm[k] - m);
            se = sqrt(ss / (nb - 1)) / sqrt((double)nb);
            if (!isfinite(se)) { kit_refuse(interp, "map_stats", "a value beyond a double"); goto done; }
            kit_list_double(&le, se);
        } else if (!hasd) {
            kit_list_empty(&le);
        } else {
            kit_list_double(&le, d / sqrt(n));
        }
    }
    {
        Tcl_Obj *out = Tcl_NewListObj(0, NULL);
        Tcl_ListObjAppendElement(NULL, out, lm.list);
        Tcl_ListObjAppendElement(NULL, out, ld.list);
        Tcl_ListObjAppendElement(NULL, out, le.list);
        Tcl_SetObjResult(interp, out);
    }
    rc = TCL_OK;
done:
    kit_list_drop(&lm);
    kit_list_drop(&ld);
    kit_list_drop(&le);
    kit_scratch_free(&sc);
    return rc;
}

int kit_area_maps(Tcl_Interp *interp) {
    double_type = Tcl_GetObjType("double");
    kit_twin(interp, "stamp", stamp_cmd);
    kit_twin(interp, "stamp_ob", stamp_ob_cmd);
    kit_twin(interp, "map_stats", map_stats_cmd);
    kit_twin(interp, "mq_raw", mq_raw_cmd);
    kit_twin(interp, "mq_values", mq_values_cmd);
    return TCL_OK;
}
