/*
 * VMDKit's compiled accelerator (decision 0023): what every source file of
 * lib/native shares. core.c holds the library's start, the argument
 * readers and the list of areas; each other file is one area of twins
 * (neighbours.c, maps.c, voronoi.c, ...), registered by its own
 * kit_area_<name> and touched by no other area. docs/modules/native.md
 * says how to add a twin.
 *
 * A twin is the compiled version of one Tcl procedure of the kit: the
 * same formulas in the same order, in doubles, so that its answer, as
 * text, is the Tcl procedure's. Built with -ffp-contract=off (no fused
 * multiply-add), never -ffast-math, and -fno-builtin (libm's functions
 * stay calls). An argument a twin does not take as the Tcl procedure
 * would is an error with the code {VMDKIT NATIVE ARGS}: the Tcl procedure
 * then answers.
 */
#ifndef VMDKIT_NATIVE_H
#define VMDKIT_NATIVE_H

#include <tcl.h>

#include <math.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

#ifndef VMDKIT_NATIVE_KIT
#define VMDKIT_NATIVE_KIT "unknown"
#endif
#ifndef VMDKIT_NATIVE_SOURCE
#define VMDKIT_NATIVE_SOURCE "unknown"
#endif
/* The library's interface with lib/core/native.tcl (its info, how twins
 * are named and fail): changed only when that changes. */
#define VMDKIT_NATIVE_ABI 1

/* A length, in Tcl 8.6 and 9. */
#if TCL_MAJOR_VERSION >= 9
typedef Tcl_Size kit_size;
#else
typedef int kit_size;
#endif

/* "none" in a record: the Tcl procedures' "" (as an empty Tcl value). */
#define KIT_NONE NAN

/* --- memory a twin frees in one call --------------------------------- */

/* Every block a twin takes from the scratch, freed by kit_scratch_free at
 * its end, whatever path it leaves by. */
typedef struct {
    void **blocks;
    size_t n, cap;
} KitScratch;
#define KIT_SCRATCH_INIT {NULL, 0, 0}
/* A block of n bytes (never NULL for n 0): NULL when there is no memory. */
void *kit_alloc(KitScratch *sc, size_t n);
void *kit_calloc(KitScratch *sc, size_t count, size_t size);
void kit_scratch_free(KitScratch *sc);

/* --- errors ---------------------------------------------------------- */

/* An error with the code {VMDKIT NATIVE ARGS}: the Tcl procedure answers. */
int kit_refuse(Tcl_Interp *interp, const char *twin, const char *why);
/* Out of memory: the code {VMDKIT NATIVE MEMORY}; the Tcl procedure answers. */
int kit_no_memory(Tcl_Interp *interp);

/* --- arguments (each copied into the twin's memory before the next is
 * read: one Tcl value given for two arguments frees nothing another
 * points into) ---------------------------------------------------------- */

/* A list of numbers as doubles. isint (NULL to not ask): 1 for a value
 * Tcl's expr takes as an integer (an integer stays one through + - *:
 * where the Tcl procedure's arithmetic keeps it an integer, a twin
 * refuses it). */
typedef struct {
    double *v;
    char *isint;
    kit_size n;
} KitDoubles;
int kit_doubles(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, KitDoubles *out, int want_isint);
/* One number. intok 0: an integer is refused. */
int kit_double(Tcl_Interp *interp, Tcl_Obj *o, double *v, int intok);
/* One integer (an index, a count). */
int kit_int(Tcl_Interp *interp, Tcl_Obj *o, int *v);
/* A list of integers (indices), each within [lo, hi] unless lo > hi. */
typedef struct {
    int *v;
    kit_size n;
} KitInts;
int kit_ints(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, KitInts *out, int lo, int hi);
/* A list of lists of integers (each lipid's atoms): the values in one
 * array, list i at v[start[i]] .. v[start[i+1] - 1]. */
typedef struct {
    int *v, *start;
    kit_size n;
} KitIntLists;
int kit_int_lists(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, KitIntLists *out, int lo, int hi);
/* A string of ASCII letters (a leaflet a lipid). */
int kit_letters(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, char **out, kit_size *n);
/* Bytes (VMD's gettimestep: 4-byte floats, x y z of every atom). */
int kit_floats(Tcl_Interp *interp, KitScratch *sc, Tcl_Obj *o, float **out, kit_size *n);

/* A coordinate a grid can take: finite and below 1e12 in size (the pass
 * refuses others before any procedure sees them). */
int kit_usable(double v);
/* Tcl's integer modulo: the sign of the divisor. */
int kit_imod(int a, int n);
/* Tcl's int() of a double the caller knows is finite and in range:
 * truncation toward zero. */
int kit_trunc(double v);

/* --- answers ---------------------------------------------------------- */

/* A list answer, built in order. */
typedef struct {
    Tcl_Obj *list, *empty;
} KitList;
void kit_list_begin(KitList *l);
void kit_list_double(KitList *l, double v);   /* KIT_NONE (a NaN) as "" */
void kit_list_int(KitList *l, Tcl_WideInt v);
void kit_list_empty(KitList *l);
void kit_list_obj(KitList *l, Tcl_Obj *o);
/* The list as the interpreter's result (TCL_OK); kit_list_drop otherwise. */
int kit_list_end(Tcl_Interp *interp, KitList *l);
void kit_list_drop(KitList *l);

/* --- the search grid of membrane.tcl (_neighbours, _pair_thickness_box,
 * _grid_cells): cells at least R wide, at most 1024 a side ----------- */
int kit_grid_cells(double L, double R);
/* The members of one kind in each cell, in index order (as lappend made
 * them): cell q holds idx[start[q]] .. idx[start[q+1] - 1]. */
typedef struct {
    int *start, *idx;
} KitCells;
int kit_cells(KitScratch *sc, KitCells *c, int ncell, const int *cellof, const char *kind, char want, int n);

/* --- the box (cell.c: _cell, _mi, _mio, _mia, _frac, _unfrac) -------- */

/* Tcl's round(): half away from zero, as a double, and never -0 (Tcl's
 * round gives an integer: Lp * round(...) is then Lp * 0.0, not -0.0). */
double kit_round(double v);
/* _cell's oblique cell {a bx by b Ln lim2}; oblique 0 for a rectangular
 * box (_cell's ""). */
typedef struct {
    int oblique;
    double a, bx, by, b, Ln, lim2;
} KitCell;
/* The cell of a box (_cell a b Ln g). */
void kit_cell_of(double a, double b, double Ln, double g, KitCell *c);
/* The cell given as _cell's list (or ""). */
int kit_cell(Tcl_Interp *interp, Tcl_Obj *o, KitCell *c);
/* The minimum image of a displacement: _mi (rectangular), _mio (oblique),
 * _mia (either). out: dx dy dz. With no box height (Ln <= 0) dz is given
 * back unchanged: a twin answering it passes the Tcl value it was given. */
void kit_mi(double dx, double dy, double dz, double Lp, double Lq, double Ln, double out[3]);
void kit_mio(double dx, double dy, double dz, const KitCell *c, double out[3]);
void kit_mia(double dx, double dy, double dz, double Lp, double Lq, double Ln, const KitCell *c, double out[3]);
/* A point's fractions of the cell's sides (_frac), and back (_unfrac). */
void kit_frac(double x, double y, double Lp, double Lq, const KitCell *c, double *fa, double *fb);
void kit_unfrac(double fa, double fb, double Lp, double Lq, const KitCell *c, double *x, double *y);

/* --- registration ---------------------------------------------------- */

/* The twin of the Tcl procedure NAME: the command
 * ::vmdkit::native::_c_NAME, called only by ::vmdkit::native::_twin. */
void kit_twin(Tcl_Interp *interp, const char *name, Tcl_ObjCmdProc *proc);

/* Helpers the areas share (core.c, cell.c): each was static in two or
 * three of them. */
int kit_is_integer(Tcl_Obj *o);               /* Tcl's expr would take o as an integer */
long long kit_imod64(long long a, long long n);   /* Tcl's %, n > 0, 64 bits */
int kit_checked(double r);                    /* libm's result as Tcl's expr checks it (errno cleared first) */
int kit_coords_len(Tcl_Interp *interp, const char *twin, Tcl_Obj *const *o, int *n);
int kit_cell_of_doubles(Tcl_Interp *interp, Tcl_Obj *o, KitCell *c);   /* _cell's list, no integer */
typedef struct {
    double Lp, Lq, Ln;
    KitCell c;
} KitBox;
int kit_box(Tcl_Interp *interp, const char *twin, Tcl_Obj *oLp, Tcl_Obj *oLq, Tcl_Obj *oLn, Tcl_Obj *oob, KitBox *b);

/* The areas: each file's own, listed once in core.c (a new area is one
 * line there and one here). */
int kit_area_cell(Tcl_Interp *interp);        /* cell.c: the tests' hooks */
int kit_area_neighbours(Tcl_Interp *interp);  /* neighbours.c (N1) */
int kit_area_maps(Tcl_Interp *interp);        /* maps.c (N2) */
int kit_area_basic(Tcl_Interp *interp);       /* basic.c (N3) */
int kit_area_voronoi(Tcl_Interp *interp);     /* voronoi.c (N3) */
int kit_area_order(Tcl_Interp *interp);       /* order.c (N3) */
int kit_area_orient(Tcl_Interp *interp);      /* orient.c (N3) */
int kit_area_geometry(Tcl_Interp *interp);    /* geometry.c (N3) */
int kit_area_protein(Tcl_Interp *interp);     /* protein.c (N3) */
int kit_area_surfaces(Tcl_Interp *interp);    /* surfaces.c (N3) */
int kit_area_density(Tcl_Interp *interp);     /* density.c (N3) */

#endif
