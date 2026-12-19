# FoldPark's tools

FoldPark's own scripts go here. VMDKit's are in the repository's
`vendor/vmdkit/tools`.

## The reference fixtures

The tests compare FoldPark with the website's own code, through fixtures
that code writes. `<web>` is the Foldpark web app and
`<FoldPark>` this game's folder (`games/foldpark`); its files are read,
never changed. Run with Node 22 (the fixtures were made with 22.19: a
newer Node changes the last digits of some numbers):

    cd <web> && npm ci                                  # once
    node <FoldPark>/tools/reference_tracks.mjs --web <web>   # tests/fixtures/case_*.json, curves.json, …
    node <FoldPark>/tools/reference_chromosomes.mjs --web <web>  # tests/fixtures/chrom_*.json, tests/data/synthetic_*.ndb
    node <FoldPark>/tools/reference_scenery.mjs --web <web>  # tests/fixtures/scenery.json
    cd <FoldPark> && python3 tools/panoramas.py --web <web>  # scenery_sky.json, scenery/*-panorama.jpg

- `reference_tracks.mjs`: the tracks, rides (physics and cruise), seats,
  cameras, colours, contacts and stops of twelve cases.
- `reference_chromosomes.mjs`: synthetic chromosome models, and the same of
  fourteen cases of them.
- `reference_scenery.mjs`: the seeded random numbers, and the shapes,
  stars and cells of the website's scenery.
- `panoramas.py` (needs Pillow, which reads WebP): the two colours of the
  fallback sky of Aurora, Reef and Nebula, and the JPEG copies of their
  panoramas that VMD shows (VMD does not read WebP), with the SHA-256 of
  each file.

Development only: the plugin never runs Node or Python.
