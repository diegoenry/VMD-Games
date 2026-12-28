# 0001 · Built on VMDKit 1.9.0

- **Date:** 2026-12-21
- **Status:** superseded by 0003 (2026-12-27)

Kinesin Run is built on VMDKit, release 1.9.0, the repository's one copy in
`vendor/vmdkit`, and says when it loads which releases it takes: `vmdkit need KinesinRun
1.9`. A fault found in the kit is mended in VMDKit and released, never in the copy.

The game keeps its own list of the molecules it made instead of the kit's ownership: the
kit refuses to delete a molecule whose look was changed, which these do in every frame.
