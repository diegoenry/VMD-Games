# Tcl 8.6's public headers and stub library

`tcl.h`, `tclDecls.h`, `tclPlatDecls.h` (`generic/`) and `tclStubLib.c`
(`generic/`), unchanged, from Tcl 8.6.16, the Tcl of VMD 2.1a1; and Tcl's
`license.terms`, unchanged. Taken on 2026-11-12 from the release's source,
`tcl8.6.16-src.tar.gz`
(https://sourceforge.net/projects/tcl/files/Tcl/8.6.16/, SHA-256
`91cb8fa61771c63c262efb553059b7c7ad6757afa5857af6265e4b0bdc2a14a5`), and
checked against two other sources: the same five files of Tcl's repository
at tag `core-8-6-16` (https://github.com/tcltk/tcl), and the three headers
of the Tcl 8.6.16 installed on the computer they were taken on
(`/Library/Frameworks/Tcl.framework/Versions/8.6/Headers`). All alike.

| File | SHA-256 |
|---|---|
| `tcl.h` | `5d7f0d8901bc79fa6cf997bcf606955959c7ae79465527184de09bd271f38a53` |
| `tclDecls.h` | `b4072e658d9026bd81a0706e9ff02bf40f8f1f137bcd882d2a23dd25b335a144` |
| `tclPlatDecls.h` | `9498557f03c1a6fa8b6f6c3b16988cba9efda86bbed8d1c6b4851b09db0da7de` |
| `tclStubLib.c` | `85e87a497c83b697d3ba45c8cb245e2580dee1995c15959c1ed36b0b378ec92d` |
| `license.terms` | `c0a69a2bfd757361ec7e6143973b103c90409316b49e9c88db26ad6388e79f16` |

They are under Tcl's terms (`license.terms`, BSD-style: use, copy, modify
and distribute, the copyright notices and those terms kept).
`tests/t0/native.tcl` fails when any file differs from the digests above.

The kit's compiled accelerator (decision 0023, `lib/native/`) is built
against them for Tcl 8.6, so that a computer needs a C compiler only: VMD
ships no headers of its Tcl, and Tcl's headers are not installed on most
computers. `tclStubLib.c` includes Tcl's internal `tclInt.h`, which is not
here: the kit's `lib/native/stubs/tclInt.h` declares the four things it
takes from it. An extension built against Tcl 8.6.16's headers through
the stubs loads in any Tcl 8.6.
