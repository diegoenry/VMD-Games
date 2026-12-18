# FoldPark's tools

FoldPark's own scripts go here. VMDKit's are in `vendor/vmdkit/tools`:
`lint.tcl` (the rules for plugins), `check_node.tcl` and `scaffold.tcl`
(nodes). `vendor.tcl` makes a copy from the kit's tags: run it from
VMDKit's repository.

## The reference fixtures

The tests compare FoldPark with the website's own code, through fixtures
that code writes. `<web>` is the Foldpark web app; its files are read,
never changed. Run with Node 22 (the fixtures were made with 22.19: a
newer Node changes the last digits of some numbers):

    cd <web> && npm ci                                  # once
    node <plugin>/tools/reference_tracks.mjs --web <web>   # tests/fixtures/case_*.json, curves.json, …
    node <plugin>/tools/reference_scenery.mjs --web <web>  # tests/fixtures/scenery.json
    cd <plugin> && python3 tools/panoramas.py --web <web>  # scenery_sky.json, scenery/*-panorama.jpg

- `reference_tracks.mjs`: the tracks, rides (physics and cruise), seats,
  cameras, colours, contacts and stops of twelve cases.
- `reference_scenery.mjs`: the seeded random numbers, and the shapes,
  stars and cells of the website's scenery.
- `panoramas.py` (needs Pillow, which reads WebP): the two colours of the
  fallback sky of Aurora, Reef and Nebula, and the JPEG copies of their
  panoramas that VMD shows (VMD does not read WebP), with the SHA-256 of
  each file.

Development only: the plugin never runs Node or Python.
