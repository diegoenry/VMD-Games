"""The website's three panoramas, for FoldPark's scenery.

    python3 tools/panoramas.py --web <web>        (run from the plugin's folder)

<web> is the Foldpark web app (default ../Foldpark beside this plugin). For
each of public/scenery/<name>-panorama.webp (aurora, reef, nebula), read and
never changed:

- the two colours of the fallback sky, for VMDs without background pictures:
  the mean sRGB colour of the rows at elevation 20 to 35 degrees ("top") and
  0 to 5 degrees ("horizon") of the equirectangular picture, whose row 0 is
  the zenith;
- a JPEG copy, scenery/<name>-panorama.jpg (RGB, quality 90, same size, no
  metadata): VMD reads PNG, JPEG, TGA, BMP and PNM, not WebP.

Writes tests/fixtures/scenery_sky.json with the SHA-256 of both files.
Needs Pillow (it reads WebP). Development only: the plugin never runs Python.
"""

import argparse
import hashlib
import json
import os

from PIL import Image

NAMES = ("aurora", "reef", "nebula")


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 16), b""):
            h.update(block)
    return h.hexdigest()


def band_mean(image, low, high):
    """The mean sRGB colour of the rows whose elevation is in [low, high] degrees."""
    width, height = image.size
    # Row r's centre is at elevation 90 - 180 * (r + .5) / height.
    rows = [r for r in range(height) if low <= 90 - 180 * (r + 0.5) / height <= high]
    band = image.crop((0, rows[0], width, rows[-1] + 1))
    pixels = band.getdata()
    n = len(pixels)
    return tuple(sum(p[c] for p in pixels) / n for c in range(3))


def hex_colour(rgb):
    return "#" + "".join("%02x" % max(0, min(255, int(round(v)))) for v in rgb)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.dirname(here)
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--web", default=os.path.join(root, "..", "..", "..", "Foldpark"))
    web = os.path.abspath(parser.parse_args().web)

    pictures = os.path.join(root, "scenery")
    os.makedirs(pictures, exist_ok=True)
    out = {}
    for name in NAMES:
        rel = os.path.join("public", "scenery", name + "-panorama.webp")
        source = os.path.join(web, rel)
        image = Image.open(source).convert("RGB")
        jpeg_rel = "scenery/" + name + "-panorama.jpg"
        jpeg = os.path.join(root, jpeg_rel)
        image.save(jpeg, "JPEG", quality=90, optimize=True)
        out[name] = {
            "top": hex_colour(band_mean(image, 20, 35)),
            "horizon": hex_colour(band_mean(image, 0, 5)),
            "source": "%s %s" % (rel, sha256(source)),
            "picture": "%s %s" % (jpeg_rel, sha256(jpeg)),
        }
        print("%s: %dx%d, top %s, horizon %s" % (name, image.size[0], image.size[1],
                                                 out[name]["top"], out[name]["horizon"]))
    with open(os.path.join(root, "tests", "fixtures", "scenery_sky.json"), "w") as f:
        json.dump(out, f, indent=1, sort_keys=True)
        f.write("\n")


if __name__ == "__main__":
    main()
