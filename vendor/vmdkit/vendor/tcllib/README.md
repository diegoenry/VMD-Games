# Tcllib's SHA-256

`sha256.tcl`, unchanged, from Tcllib 2.0 (the Tcl Standard Library:
`modules/sha1/sha256.tcl`, package `sha256` 1.0.6, Copyright (C) 2005 Pat
Thoyts), https://github.com/tcltk/tcllib at tag `tcllib-2-0`; and Tcllib's
`license.terms`, unchanged, from the same tag. Both came into VMDKit from the
first VMDFlow (`vmdflow/vendor/tcllib`), where they were checked against the
tag on 2026-11-05.

| File | SHA-256 |
|---|---|
| `sha256.tcl` | `f99b5719523bd0505efd50e0f0b1f088f2e63e38e7881fdf075316a4148bd1eb` |
| `license.terms` | `38e1f556213f4008cfd280457af57c76a1fe043dc026ece1c704c09b5f6e865c` |

They are under Tcllib's terms (`license.terms`: use, copy, modify and
distribute, the copyright notices and those terms kept). `tests/t0/files.tcl`
fails when either file differs from the digests above.

The kit uses it only when the computer has no tool that computes SHA-256
(sha256sum, gsha256sum, shasum, openssl, certutil): `vmdkit files sha256`
(`lib/core/files.tcl`). It is slow, about 1.4 s a megabyte. An installed
Tcllib `sha256` package of the same or a higher version is taken first
(`pkgIndex.tcl` offers this copy as `sha256 1.0.6`).
