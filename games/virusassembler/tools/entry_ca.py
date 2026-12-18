"""The test data: an entry's alpha carbons and its symmetry, nothing else.

    python3 tools/entry_ca.py 3DKT.pdb tests/data/3DKT_ca.pdb.gz

PDB entries are free to use (CC0). Kept as they are: HEADER, TITLE, REMARK 350
(the matrices that build the shell) and the CA atoms, first alternate.
"""
import gzip, sys

src, out = sys.argv[1:]
keep = []
for line in open(src):
    if line.startswith(("HEADER", "TITLE", "REMARK 350")):
        keep.append(line)
    elif line.startswith(("ATOM  ", "HETATM")) and line[12:16] == " CA " and line[16] in " A":
        keep.append(line)
    elif line.startswith("ENDMDL"):
        break
with open(out, "wb") as f, gzip.GzipFile("", "wb", 9, f, mtime=0) as z:
    z.write("".join(keep + ["END\n"]).encode())
