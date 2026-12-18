# RaceTrack's tools

RaceTrack's own scripts go here. VMDKit's are in `vendor/vmdkit/tools`:
`lint.tcl` (the rules for plugins), `check_node.tcl` and `scaffold.tcl`
(nodes). `vendor.tcl` makes a copy from the kit's tags: run it from
VMDKit's repository.

- `foldpark_copy.tcl <FoldPark folder>` copies FoldPark's cars and chain
  reader into `lib/fp`.
- `record_prototype.py` records the design's prototype into
  `tests/fixtures`, which the circuit, the car and the drivers are tested
  against. Run it again when the prototype changes (needs numpy).
