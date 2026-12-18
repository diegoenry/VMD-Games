/*
 * VMDKit's compiled accelerator (decision 0023): its start, the argument
 * readers and answer builders every twin uses, and the list of areas.
 * lib/core/native.tcl loads it; tools/native.tcl and `vmdkit native build`
 * build it. kit_native.h says what a twin is.
 */
#include "kit_native.h"

#include <errno.h>

#if defined(_WIN32)
#define KIT_EXPORT __declspec(dllexport)
#else
#define KIT_EXPORT __attribute__((visibility("default")))
#endif

/* Tcl's types of a double and of an integer (Tcl 9 registers no "int"
 * type: NULL there, and a value with no internal type has a NULL type
 * too, so the integer type is compared only when there is one). */
static const Tcl_ObjType *double_type = NULL;
static const Tcl_ObjType *int_type = NULL;

/* --- memory ----------------------------------------------------------- */

void *kit_alloc(KitScratch *sc, size_t n) {
    void *p;
    if (sc->n == sc->cap) {
        size_t cap = sc->cap ? 2 * sc->cap : 16;
        void **b = (void **)realloc(sc->blocks, cap * sizeof(void *));
        if (!b) return NULL;
        sc->blocks = b;
        sc->cap = cap;
    }
    p = malloc(n ? n : 1);
    if (!p) return NULL;
    sc->blocks[sc->n++] = p;
    return p;
}
void *kit_calloc(KitScratch *sc, size_t count, size_t size) {
    void *p;
    if (size && count > ((size_t)-1) / size) return NULL;
    p = kit_alloc(sc, count * size);
    if (p) memset(p, 0, count * size ? count * size : 1);
    return p;
}
void kit_scratch_free(KitScratch *sc) {
    size_t i;
    for (i = 0; i < sc->n; ++i) free(sc->blocks[i]);
    free(sc->blocks);
    sc->blocks = NULL;
    sc->n = sc->cap = 0;
}

/* --- errors ----------------------------------------------------------- */

int kit_refuse(Tcl_Interp *interp, const char *twin, const char *why) {
    Tcl_Obj *m = Tcl_ObjPrintf("vmdkit native %s: %s", twin, why);
    Tcl_SetObjResult(interp, m);
    Tcl_SetErrorCode(interp, "VMDKIT", "NATIVE", "ARGS", NULL);
    return TCL_ERROR;
}
int kit_no_memory(Tcl_Interp *interp) {
    Tcl_SetObjResult(interp, Tcl_NewStringObj("vmdkit native: not enough memory", -1));
    Tcl_SetErrorCode(interp, "VMDKIT", "NATIVE", "MEMORY", NULL);
    return TCL_ERROR;
}

/* --- numbers as Tcl's expr takes them --------------------------------- */

/* 1 when Tcl's expr would take o as an integer. A double stays a double:
 * no text is made for it. */
int kit_is_integer(Tcl_Obj *o) {
    Tcl_WideInt w;
    if (o->typePtr == double_type) return 0;
    if (int_type && o->typePtr == int_type) return 1;
    return Tcl_GetWideIntFromObj(NULL, o, &w) == TCL_OK;
}

int kit_double(Tcl_Interp *interp, Tcl_Obj *o, double *v, int intok) {
    if (!intok && kit_is_integer(o)) return kit_refuse(interp, "argument", "an integer where the Tcl procedure's arithmetic would keep one");
    if (Tcl_GetDoubleFromObj(NULL, o, v) != TCL_OK) return kit_refuse(interp, "argument", "a value is not a number");
    return TCL_OK;
}

int kit_int(Tcl_Interp *interp, Tcl_Obj *o, int *v) {
    if (Tcl_GetIntFromObj(NULL, o, v) != TCL_OK) return kit_refuse(interp, "argument", "a value is not an integer");
    return TCL_OK;
}

int kit_doubles(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, KitDoubles *out, int want_isint) {
    Tcl_Obj **e = NULL;
    kit_size m = 0, i;
    out->v = NULL; out->isint = NULL; out->n = 0;
    if (Tcl_ListObjGetElements(interp, o, &m, &e) != TCL_OK) return TCL_ERROR;
    out->v = (double *)kit_alloc(sc, sizeof(double) * (size_t)m);
    if (!out->v) return kit_no_memory(interp);
    if (want_isint) {
        out->isint = (char *)kit_calloc(sc, (size_t)m, 1);
        if (!out->isint) return kit_no_memory(interp);
    }
    for (i = 0; i < m; ++i) {
        if (want_isint && kit_is_integer(e[i])) out->isint[i] = 1;
        if (Tcl_GetDoubleFromObj(NULL, e[i], &out->v[i]) != TCL_OK) return kit_refuse(interp, "argument", "a value is not a number");
    }
    out->n = m;
    return TCL_OK;
}

int kit_ints(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, KitInts *out, int lo, int hi) {
    Tcl_Obj **e = NULL;
    kit_size m = 0, i;
    out->v = NULL; out->n = 0;
    if (Tcl_ListObjGetElements(interp, o, &m, &e) != TCL_OK) return TCL_ERROR;
    out->v = (int *)kit_alloc(sc, sizeof(int) * (size_t)m);
    if (!out->v) return kit_no_memory(interp);
    for (i = 0; i < m; ++i) {
        if (Tcl_GetIntFromObj(NULL, e[i], &out->v[i]) != TCL_OK) return kit_refuse(interp, "argument", "a value is not an integer");
        if (lo <= hi && (out->v[i] < lo || out->v[i] > hi)) return kit_refuse(interp, "argument", "an index is out of range");
    }
    out->n = m;
    return TCL_OK;
}

int kit_int_lists(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, KitIntLists *out, int lo, int hi) {
    Tcl_Obj **e = NULL, **f = NULL;
    kit_size m = 0, i, j, k, total = 0;
    out->v = NULL; out->start = NULL; out->n = 0;
    if (Tcl_ListObjGetElements(interp, o, &m, &e) != TCL_OK) return TCL_ERROR;
    out->start = (int *)kit_alloc(sc, sizeof(int) * ((size_t)m + 1));
    if (!out->start) return kit_no_memory(interp);
    /* (the lengths first; the elements' own lists are read again below,
     * and nothing else is read in between) */
    for (i = 0; i < m; ++i) {
        if (Tcl_ListObjGetElements(interp, e[i], &k, &f) != TCL_OK) return TCL_ERROR;
        if (total > 2000000000 - k) return kit_refuse(interp, "argument", "too many values");
        out->start[i] = (int)total;
        total += k;
    }
    out->start[m] = (int)total;
    out->v = (int *)kit_alloc(sc, sizeof(int) * (size_t)total);
    if (!out->v) return kit_no_memory(interp);
    for (i = 0; i < m; ++i) {
        if (Tcl_ListObjGetElements(interp, e[i], &k, &f) != TCL_OK) return TCL_ERROR;
        if (k != out->start[i + 1] - out->start[i]) return kit_refuse(interp, "argument", "a list changed while it was read");
        for (j = 0; j < k; ++j) {
            int *x = &out->v[out->start[i] + j];
            if (Tcl_GetIntFromObj(NULL, f[j], x) != TCL_OK) return kit_refuse(interp, "argument", "a value is not an integer");
            if (lo <= hi && (*x < lo || *x > hi)) return kit_refuse(interp, "argument", "an index is out of range");
        }
    }
    out->n = m;
    return TCL_OK;
}

int kit_letters(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, char **out, kit_size *n) {
    kit_size m = 0, i;
    const char *s = Tcl_GetStringFromObj(o, &m);
    *out = (char *)kit_alloc(sc, (size_t)m + 1);
    if (!*out) return kit_no_memory(interp);
    for (i = 0; i < m; ++i) {
        if ((unsigned char)s[i] >= 0x80) return kit_refuse(interp, "argument", "a string of ASCII letters is taken");
        (*out)[i] = s[i];
    }
    (*out)[m] = '\0';
    *n = m;
    return TCL_OK;
}

int kit_floats(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, float **out, kit_size *n) {
#if TCL_MAJOR_VERSION >= 9
    Tcl_Size len = 0;
    const unsigned char *b = Tcl_GetBytesFromObj(interp, o, &len);
    if (!b) return TCL_ERROR;
#else
    int len = 0;
    const unsigned char *b = Tcl_GetByteArrayFromObj(o, &len);
#endif
    if (len % (kit_size)sizeof(float) != 0) return kit_refuse(interp, "argument", "not 4-byte floats");
    *out = (float *)kit_alloc(sc, (size_t)len);
    if (!*out) return kit_no_memory(interp);
    memcpy(*out, b, (size_t)len);
    *n = len / (kit_size)sizeof(float);
    return TCL_OK;
}

int kit_usable(double v) { return isfinite(v) && fabs(v) < 1e12; }

int kit_imod(int a, int n) {
    int r = a % n;
    return r < 0 ? r + n : r;
}

int kit_trunc(double v) { return (int)v; }

/* --- answers ---------------------------------------------------------- */

void kit_list_begin(KitList *l) {
    l->list = Tcl_NewListObj(0, NULL);
    l->empty = Tcl_NewObj();
    Tcl_IncrRefCount(l->list);
    Tcl_IncrRefCount(l->empty);
}
void kit_list_double(KitList *l, double v) {
    if (isnan(v)) Tcl_ListObjAppendElement(NULL, l->list, l->empty);
    else Tcl_ListObjAppendElement(NULL, l->list, Tcl_NewDoubleObj(v));
}
void kit_list_int(KitList *l, Tcl_WideInt v) { Tcl_ListObjAppendElement(NULL, l->list, Tcl_NewWideIntObj(v)); }
void kit_list_empty(KitList *l) { Tcl_ListObjAppendElement(NULL, l->list, l->empty); }
void kit_list_obj(KitList *l, Tcl_Obj *o) { Tcl_ListObjAppendElement(NULL, l->list, o); }
int kit_list_end(Tcl_Interp *interp, KitList *l) {
    Tcl_SetObjResult(interp, l->list);
    kit_list_drop(l);
    return TCL_OK;
}
void kit_list_drop(KitList *l) {
    if (l->list) Tcl_DecrRefCount(l->list);
    if (l->empty) Tcl_DecrRefCount(l->empty);
    l->list = l->empty = NULL;
}

/* --- the search grid --------------------------------------------------- */

int kit_grid_cells(double L, double R) {
    double m = L / R;
    if (!(m >= 1.0)) return 1;
    if (m >= 1024.0) return 1024;
    return (int)m;
}

int kit_cells(KitScratch *sc, KitCells *c, int ncell, const int *cellof, const char *kind, char want, int n) {
    int i, q, *fill;
    c->start = (int *)kit_calloc(sc, (size_t)ncell + 1, sizeof(int));
    c->idx = (int *)kit_alloc(sc, sizeof(int) * (size_t)n);
    fill = (int *)kit_alloc(sc, sizeof(int) * (size_t)ncell);
    if (!c->start || !c->idx || !fill) return 0;
    for (i = 0; i < n; ++i) if (kind[i] == want) c->start[cellof[i] + 1]++;
    for (q = 0; q < ncell; ++q) c->start[q + 1] += c->start[q];
    memcpy(fill, c->start, sizeof(int) * (size_t)ncell);
    for (i = 0; i < n; ++i) if (kind[i] == want) c->idx[fill[cellof[i]]++] = i;
    return 1;
}

/* --- registration and start ------------------------------------------- */

void kit_twin(Tcl_Interp *interp, const char *name, Tcl_ObjCmdProc *proc) {
    Tcl_Obj *n = Tcl_ObjPrintf("::vmdkit::native::_c_%s", name);
    Tcl_IncrRefCount(n);
    Tcl_CreateObjCommand(interp, Tcl_GetString(n), proc, NULL, NULL);
    Tcl_DecrRefCount(n);
}

/* The areas, each its own file's: a new area is one line here. */
static int (*const areas[])(Tcl_Interp *) = {
    kit_area_cell,
    kit_area_neighbours,
    kit_area_maps,
    kit_area_basic,
    kit_area_voronoi,
    kit_area_order,
    kit_area_orient,
    kit_area_geometry,
    kit_area_protein,
    kit_area_surfaces,
    kit_area_density,
};

/* info -> {kit K source S abi A tcl T}: what this library was built from. */
static int info_cmd(ClientData cd, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    Tcl_Obj *d;
    (void)cd;
    if (objc != 1) { Tcl_WrongNumArgs(interp, 1, objv, ""); return TCL_ERROR; }
    d = Tcl_NewListObj(0, NULL);
    Tcl_ListObjAppendElement(NULL, d, Tcl_NewStringObj("kit", -1));
    Tcl_ListObjAppendElement(NULL, d, Tcl_NewStringObj(VMDKIT_NATIVE_KIT, -1));
    Tcl_ListObjAppendElement(NULL, d, Tcl_NewStringObj("source", -1));
    Tcl_ListObjAppendElement(NULL, d, Tcl_NewStringObj(VMDKIT_NATIVE_SOURCE, -1));
    Tcl_ListObjAppendElement(NULL, d, Tcl_NewStringObj("abi", -1));
    Tcl_ListObjAppendElement(NULL, d, Tcl_NewIntObj(VMDKIT_NATIVE_ABI));
    Tcl_ListObjAppendElement(NULL, d, Tcl_NewStringObj("tcl", -1));
    Tcl_ListObjAppendElement(NULL, d, Tcl_NewStringObj(TCL_VERSION, -1));
    Tcl_SetObjResult(interp, d);
    return TCL_OK;
}

/* The only symbol the library exports. */
KIT_EXPORT int Vmdkit_native_Init(Tcl_Interp *interp) {
    size_t i;
#if TCL_MAJOR_VERSION >= 9
    if (Tcl_InitStubs(interp, "9.0", 0) == NULL) return TCL_ERROR;
#else
    if (Tcl_InitStubs(interp, "8.6", 0) == NULL) return TCL_ERROR;
#endif
    double_type = Tcl_GetObjType("double");
    int_type = Tcl_GetObjType("int");
    if (!double_type) {
        Tcl_SetObjResult(interp, Tcl_NewStringObj("vmdkit native: this Tcl has no double type", -1));
        return TCL_ERROR;
    }
    Tcl_CreateObjCommand(interp, "::vmdkit::native::_c_info", info_cmd, NULL, NULL);
    for (i = 0; i < sizeof(areas) / sizeof(areas[0]); ++i) {
        if (areas[i](interp) != TCL_OK) return TCL_ERROR;
    }
    return Tcl_PkgProvide(interp, "vmdkit_native", VMDKIT_NATIVE_KIT);
}

/* --- helpers the areas share (each was static in two or three of them) --- */

/* Tcl's % of two integers (the sign of the divisor, n > 0), in 64 bits. */
long long kit_imod64(long long a, long long n) {
    long long r = a % n;
    return r < 0 ? r + n : r;
}

/* libm's result r as Tcl's expr checks it (ExprUnaryFunc, ExprBinaryFunc:
 * errno cleared before the call): 0 when Tcl would raise an error. */
int kit_checked(double r) {
    if (isnan(r)) return 0;
    if (errno == ERANGE && (r == 0.0 || isinf(r))) return 1;
    return errno == 0;
}

/* The length n of a selection's three coordinate lists o[0..2]: refused
 * unless they are of one length (at most 1e8). */
int kit_coords_len(Tcl_Interp *interp, const char *twin, Tcl_Obj *const *o, int *n) {
    kit_size a = 0, b = 0, c = 0;
    if (Tcl_ListObjLength(interp, o[0], &a) != TCL_OK || Tcl_ListObjLength(interp, o[1], &b) != TCL_OK ||
        Tcl_ListObjLength(interp, o[2], &c) != TCL_OK) return TCL_ERROR;
    if (a != b || a != c || a > 100000000) return kit_refuse(interp, twin, "coordinates of different lengths");
    *n = (int)a;
    return TCL_OK;
}
