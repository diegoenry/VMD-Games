# Levels

The five levels of the game are files in `levels/`. They are data: the game
checks every number in one before it uses it, and runs nothing from it.

## Making one

`tools/make_level.tcl` makes a level from a virus shell's entry in the Protein
Data Bank. It runs in plain Tcl, without VMD:

```sh
tclsh8.6 tools/make_level.tcl 1abc.pdb my.level \
    -name "My virus" -entry 1ABC -paper "Nobody et al., J. Nothing 1, 1 (2026)" \
    -about "What is worth knowing about it." -T 3 -pace 0.25
```

Then, in VMD: `virusassembler play my.level`.

| Option | |
|---|---|
| `-name` `-entry` `-paper` `-about` | the words of the level; all four are needed |
| `-T` | its triangulation number, when it has one |
| `-pace` | capsomers arriving a second, against the clock (0.25) |
| `-par` | the pieces a good player needs. Without it, it is worked out: the median of 200 games of the best player, which takes minutes on a large shell |
| `-open "lo hi"` | only what lies outside lo to hi (Å) along the shell's long axis is to be built; the rest is there already. The axis points to the wide end |
| `-depth` | how far under a capsomer the view turns about, Å (the shell's radius) |
| `-then` `-thenname` `-thenentry` `-thenpaper` | a second state of the same shell, which it grows into when it closes |

What it can read: a PDB file with the matrices that build the shell (`REMARK
350`), or an mmCIF file that holds every chain; gzipped or not.

What it looks for: rings of five and six copies of one protein, making one
closed surface, each ring with as many neighbours as it has chains. It says so when it
finds none, and leaves a level that is there already as it was. A shell of rings of five with six
neighbours (the papillomaviruses), a helical tube and a shell with a portal are
such cases: they cannot be levels yet.

`-again 1QGT 1qgt.pdb 3.level` makes one of the game's own levels as it was
made; for HK97 the second state's file goes before the level's.

## How it finds the shell

1. **Rings.** In a ring of chains some residue of each is near the ring's axis.
   The copies of that residue come together in fives and sixes, at least 1.5
   times nearer to each other than to any others. One residue in five is tried,
   and the clearest wins.
2. **Neighbours.** A ring of *n* has the *n* nearest rings beside it. They must
   agree with each other, and close the surface: V − E + F = 2.
3. **Outlines.** Three rings meet at a point over the middle of their centres.
4. **The net.** The surface is opened along a tree of its edges and laid flat so
   that nothing lies over anything else.
5. **The protein.** The α carbons of each different chain once, and for every
   chain which one it is and where. Chains within 1 Å rms count as one.

This was written for the game from the geometry alone (`docs/decisions/0002`).

## The file

JSON in UTF-8, gzipped. Coordinates are whole tenths of an Å, normals are whole
ten-thousandths and the net whole thousandths of a side. Lists of numbers are
strings, separated by spaces. Capsomers count from 0.

| Field | |
|---|---|
| `format`, `version` | `"virus-assembler level"`, `1` |
| `name` `T` `entry` `paper` `about` | the words |
| `pace` `par` `depth` `open` | as the options; `open` lists the sites to build |
| `capsomers` | for each `{ring centre normal neighbours outline}`: the neighbours in order round it, anticlockwise seen from outside; the outline's corner *k* lies between neighbours *k* and *k* + 1 |
| `net` | a polygon for each capsomer, its side *k* toward neighbour *k* |
| `shapes` | the α carbons of each different chain |
| `chains` | for each chain: its capsomer, its shape, and the twelve numbers of its matrix, row by row |
| `then` | the second state: `{name entry paper from to chains}`; `from` and `to` are the α carbons that both states have |
