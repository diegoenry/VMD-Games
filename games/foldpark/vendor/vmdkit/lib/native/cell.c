/*
 * The box and the minimum image, for every area (decision 0023): the
 * twins of membrane.tcl's _cell, _mi, _mio, _mia, _frac and _unfrac, the
 * same arithmetic, operation for operation. Tested alone through the
 * hooks ::vmdkit::native::_t_cell, _t_mia, _t_frac and _t_unfrac
 * (tests/t0/native.tcl), against the Tcl procedures, bit for bit.
 */
#include "kit_native.h"

double kit_round(double v) {
    /* Tcl's round() gives an integer: half away from zero, and no -0 */
    double r = round(v);
    return r == 0.0 ? 0.0 : r;
}

void kit_cell_of(double a, double b, double Ln, double g, KitCell *c) {
    double r, l2, t1, t2;
    c->oblique = !(g == 90.0);
    c->a = a; c->b = b; c->Ln = Ln;
    c->bx = c->by = c->lim2 = 0.0;
    if (!c->oblique) return;
    r = g * 0.017453292519943295;
    c->bx = b * cos(r);
    c->by = b * sin(r);
    /* (Tcl's ** of doubles is pow) */
    t1 = pow(a + c->bx, 2.0) + c->by * c->by;
    t2 = pow(a - c->bx, 2.0) + c->by * c->by;
    l2 = a * a;
    if (b * b < l2) l2 = b * b;
    if (t1 < l2) l2 = t1;
    if (t2 < l2) l2 = t2;
    c->lim2 = 0.25 * l2 * (1.0 - 1e-12);
}

int kit_cell(Tcl_Interp *interp, Tcl_Obj *o, KitCell *c) {
    Tcl_Obj **e = NULL;
    kit_size n = 0;
    double v[6];
    int i;
    memset(c, 0, sizeof(*c));
    if (Tcl_ListObjGetElements(interp, o, &n, &e) != TCL_OK) return TCL_ERROR;
    if (n == 0) return TCL_OK;
    if (n != 6) return kit_refuse(interp, "argument", "a cell is {a bx by b Ln lim2} or \"\"");
    for (i = 0; i < 6; ++i) {
        if (kit_double(interp, e[i], &v[i], 1) != TCL_OK) return TCL_ERROR;
    }
    c->oblique = 1;
    c->a = v[0]; c->bx = v[1]; c->by = v[2]; c->b = v[3]; c->Ln = v[4]; c->lim2 = v[5];
    if (!(c->a > 0) || !(c->by > 0) || !kit_usable(c->a) || !kit_usable(c->bx) || !kit_usable(c->by)) {
        return kit_refuse(interp, "argument", "a bad cell");
    }
    return TCL_OK;
}

void kit_mi(double dx, double dy, double dz, double Lp, double Lq, double Ln, double out[3]) {
    out[0] = dx - Lp * kit_round(dx / Lp);
    out[1] = dy - Lq * kit_round(dy / Lq);
    out[2] = Ln > 0 ? dz - Ln * kit_round(dz / Ln) : dz;
}

void kit_mio(double dx, double dy, double dz, const KitCell *c, double out[3]) {
    double rb = kit_round(dy / c->by);
    double ra = kit_round((dx - dy / c->by * c->bx) / c->a);
    double d2;
    dx = dx - ra * c->a - rb * c->bx;
    dy = dy - rb * c->by;
    d2 = dx * dx + dy * dy;
    if (d2 > c->lim2) {
        double ux = dx, uy = dy;
        int i, j;
        for (i = -1; i <= 1; ++i) {
            for (j = -1; j <= 1; ++j) {
                double ex = ux + i * c->a + j * c->bx, ey = uy + j * c->by;
                double e2 = ex * ex + ey * ey;
                if (e2 < d2) { d2 = e2; dx = ex; dy = ey; }
            }
        }
    }
    out[0] = dx; out[1] = dy;
    out[2] = c->Ln > 0 ? dz - c->Ln * kit_round(dz / c->Ln) : dz;
}

void kit_mia(double dx, double dy, double dz, double Lp, double Lq, double Ln, const KitCell *c, double out[3]) {
    if (!c->oblique) kit_mi(dx, dy, dz, Lp, Lq, Ln, out);
    else kit_mio(dx, dy, dz, c, out);
}

void kit_frac(double x, double y, double Lp, double Lq, const KitCell *c, double *fa, double *fb) {
    if (!c->oblique) { *fa = x / Lp; *fb = y / Lq; return; }
    *fb = y / c->by;
    *fa = (x - *fb * c->bx) / c->a;
}

void kit_unfrac(double fa, double fb, double Lp, double Lq, const KitCell *c, double *x, double *y) {
    if (!c->oblique) { *x = fa * Lp; *y = fb * Lq; return; }
    *x = fa * c->a + fb * c->bx;
    *y = fb * c->by;
}

/* --- the hooks the tests call (not twins: no Tcl procedure calls them) -- */

static int list3(Tcl_Interp *interp, const double v[3], int n) {
    KitList l = {NULL, NULL};
    int i;
    kit_list_begin(&l);
    for (i = 0; i < n; ++i) kit_list_double(&l, v[i]);
    return kit_list_end(interp, &l);
}

/* _t_cell a b Ln g -> _cell's list, or "" for a rectangular box */
static int t_cell(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    double a, b, Ln, g;
    KitCell c;
    KitList l = {NULL, NULL};
    (void)cd;
    if (objc != 5) { Tcl_WrongNumArgs(interp, 1, objv, "a b Ln g"); return TCL_ERROR; }
    if (kit_double(interp, objv[1], &a, 0) != TCL_OK || kit_double(interp, objv[2], &b, 0) != TCL_OK ||
        kit_double(interp, objv[3], &Ln, 0) != TCL_OK || kit_double(interp, objv[4], &g, 0) != TCL_OK) return TCL_ERROR;
    kit_cell_of(a, b, Ln, g, &c);
    if (!c.oblique) { Tcl_ResetResult(interp); return TCL_OK; }
    kit_list_begin(&l);
    kit_list_double(&l, c.a); kit_list_double(&l, c.bx); kit_list_double(&l, c.by);
    kit_list_double(&l, c.b); kit_list_double(&l, c.Ln); kit_list_double(&l, c.lim2);
    return kit_list_end(interp, &l);
}

/* _t_mia dx dy dz Lp Lq Ln ob -> {dx dy dz} */
static int t_mia(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    double v[6], out[3];
    KitCell c;
    int i;
    (void)cd;
    if (objc != 8) { Tcl_WrongNumArgs(interp, 1, objv, "dx dy dz Lp Lq Ln ob"); return TCL_ERROR; }
    for (i = 0; i < 6; ++i) {
        if (kit_double(interp, objv[i + 1], &v[i], i < 3) != TCL_OK) return TCL_ERROR;
    }
    if (kit_cell(interp, objv[7], &c) != TCL_OK) return TCL_ERROR;
    kit_mia(v[0], v[1], v[2], v[3], v[4], v[5], &c, out);
    {
        /* (no box height: dz as it was given, the same Tcl value) */
        double Ln = c.oblique ? c.Ln : v[5];
        KitList l = {NULL, NULL};
        kit_list_begin(&l);
        kit_list_double(&l, out[0]);
        kit_list_double(&l, out[1]);
        if (Ln > 0) kit_list_double(&l, out[2]); else kit_list_obj(&l, objv[3]);
        return kit_list_end(interp, &l);
    }
}

/* _t_frac x y Lp Lq ob, _t_unfrac fa fb Lp Lq ob -> two values */
static int t_frac_or_unfrac(Tcl_Interp *interp, int objc, Tcl_Obj *const objv[], int un) {
    double v[4], out[3] = {0.0, 0.0, 0.0};
    KitCell c;
    int i;
    if (objc != 6) { Tcl_WrongNumArgs(interp, 1, objv, un ? "fa fb Lp Lq ob" : "x y Lp Lq ob"); return TCL_ERROR; }
    for (i = 0; i < 4; ++i) {
        if (kit_double(interp, objv[i + 1], &v[i], i < 2) != TCL_OK) return TCL_ERROR;
    }
    if (kit_cell(interp, objv[5], &c) != TCL_OK) return TCL_ERROR;
    if (un) kit_unfrac(v[0], v[1], v[2], v[3], &c, &out[0], &out[1]);
    else kit_frac(v[0], v[1], v[2], v[3], &c, &out[0], &out[1]);
    return list3(interp, out, 2);
}
static int t_frac(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) { (void)cd; return t_frac_or_unfrac(interp, objc, objv, 0); }
static int t_unfrac(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) { (void)cd; return t_frac_or_unfrac(interp, objc, objv, 1); }

int kit_area_cell(Tcl_Interp *interp) {
    Tcl_CreateObjCommand(interp, "::vmdkit::native::_t_cell", t_cell, NULL, NULL);
    Tcl_CreateObjCommand(interp, "::vmdkit::native::_t_mia", t_mia, NULL, NULL);
    Tcl_CreateObjCommand(interp, "::vmdkit::native::_t_frac", t_frac, NULL, NULL);
    Tcl_CreateObjCommand(interp, "::vmdkit::native::_t_unfrac", t_unfrac, NULL, NULL);
    return TCL_OK;
}

/* --- cells and boxes the areas share (each was static in two or three) --- */

/* A cell given as _cell's list, with no integer in it: _cell makes it of
 * doubles, and an integer side would make a quotient a floor division in
 * Tcl. */
int kit_cell_of_doubles(Tcl_Interp *interp, Tcl_Obj *o, KitCell *c) {
    Tcl_Obj **e = NULL;
    kit_size n = 0, i;
    double v;
    if (kit_cell(interp, o, c) != TCL_OK) return TCL_ERROR;
    if (!c->oblique) return TCL_OK;
    if (Tcl_ListObjGetElements(interp, o, &n, &e) != TCL_OK) return TCL_ERROR;
    for (i = 0; i < n; ++i) {
        if (kit_double(interp, e[i], &v, 0) != TCL_OK) return TCL_ERROR;
    }
    return TCL_OK;
}

/* The box: Lp Lq Ln as _mi takes them (doubles, Lp and Lq at least 1e-6,
 * Ln 0 or less for none), or the oblique cell ob (_cell's list), whose
 * first five are doubles and a, by, b at least 1e-6. In an oblique cell
 * Lp, Lq and Ln are not read by the Tcl procedures: not looked at. */
int kit_box(Tcl_Interp *interp, const char *twin, Tcl_Obj *oLp, Tcl_Obj *oLq, Tcl_Obj *oLn, Tcl_Obj *oob, KitBox *b) {
    Tcl_Obj **e = NULL;
    kit_size n = 0;
    double v[6];
    int i;
    memset(b, 0, sizeof(*b));
    if (Tcl_ListObjGetElements(interp, oob, &n, &e) != TCL_OK) return TCL_ERROR;
    if (n != 0) {
        if (n != 6) return kit_refuse(interp, twin, "a cell is {a bx by b Ln lim2} or \"\"");
        for (i = 0; i < 6; ++i) {
            if (kit_double(interp, e[i], &v[i], i == 5) != TCL_OK) return TCL_ERROR;
            if (!kit_usable(v[i])) return kit_refuse(interp, twin, "a bad cell");
        }
        if (!(v[0] >= 1e-6) || !(v[2] >= 1e-6) || !(v[3] >= 1e-6) || (v[4] > 0 && !(v[4] >= 1e-6))) return kit_refuse(interp, twin, "a bad cell");
        b->c.oblique = 1;
        b->c.a = v[0]; b->c.bx = v[1]; b->c.by = v[2]; b->c.b = v[3]; b->c.Ln = v[4]; b->c.lim2 = v[5];
        return TCL_OK;
    }
    if (kit_double(interp, oLp, &b->Lp, 0) != TCL_OK || kit_double(interp, oLq, &b->Lq, 0) != TCL_OK) return TCL_ERROR;
    if (!kit_usable(b->Lp) || !kit_usable(b->Lq) || !(b->Lp >= 1e-6) || !(b->Lq >= 1e-6)) return kit_refuse(interp, twin, "a bad box side");
    if (kit_double(interp, oLn, &b->Ln, 1) != TCL_OK) return TCL_ERROR;
    if (!kit_usable(b->Ln)) return kit_refuse(interp, twin, "a bad box side");
    if (b->Ln > 0) {
        if (kit_double(interp, oLn, &b->Ln, 0) != TCL_OK) return TCL_ERROR;
        if (!(b->Ln >= 1e-6)) return kit_refuse(interp, twin, "a bad box side");
    }
    return TCL_OK;
}
