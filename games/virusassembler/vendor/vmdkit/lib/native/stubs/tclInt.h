/*
 * VMDKit's own (decision 0023), not Tcl's: what Tcl 8.6's tclStubLib.c
 * (vendor/tcl8.6, unchanged) takes from Tcl's internal header tclInt.h,
 * which the kit does not carry (it needs Tcl's own build): MODULE_SCOPE,
 * the names of the internal stub tables (used through pointers only), and
 * the first four fields of Tcl's Interp. Tcl keeps those four as they are
 * for this file's sake: "the first three fields must match exactly the
 * fields in a Tcl_Interp struct", and the fourth, stubTable, is how a stub
 * library finds the interpreter's table. Checked against Tcl 8.6.16's
 * tclInt.h (2026-11-12). Only builds against vendor/tcl8.6 read it.
 */
#ifndef VMDKIT_TCLINT_SHIM_H
#define VMDKIT_TCLINT_SHIM_H

#include "tcl.h"

#ifndef MODULE_SCOPE
#define MODULE_SCOPE extern
#endif

typedef struct TclIntStubs TclIntStubs;
typedef struct TclIntPlatStubs TclIntPlatStubs;

typedef struct Interp {
    char *result;
    Tcl_FreeProc *freeProc;
    int errorLine;
    const struct TclStubs *stubTable;
} Interp;

#endif
