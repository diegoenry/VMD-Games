# Code from others

VMDKit carries code from others only in `vendor/`, unchanged, each with its
licence and where it came from. A test fails when a file there differs from
the digest written in its folder's README.

| Folder | What | Licence | Used for |
|---|---|---|---|
| `vendor/tcl8.6/` | `tcl.h`, `tclDecls.h`, `tclPlatDecls.h` and `tclStubLib.c` from Tcl 8.6.16 (`generic/`), https://sourceforge.net/projects/tcl/files/Tcl/8.6.16/, checked against https://github.com/tcltk/tcl at tag `core-8-6-16` | Tcl's (`license.terms`, BSD-style) | building the compiled accelerator for Tcl 8.6 with a C compiler only (decision 0023, `vmdkit native build`) |
| `vendor/tcllib/` | `sha256.tcl` from Tcllib 2.0 (package `sha256` 1.0.6, © 2005 Pat Thoyts), https://github.com/tcltk/tcllib at tag `tcllib-2-0` | Tcllib's (`license.terms`, BSD-style) | SHA-256 when no system tool computes it (`vmdkit files sha256`) |

VMD itself is not part of VMDKit and is not distributed with it: plugins run
inside VMD, under VMD's own licence.
