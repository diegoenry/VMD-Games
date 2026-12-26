"""What the arcade games' pictures are painted with, and the strips Tk reads them from. Used by a
game's tools/make_art.py; needs Pillow and numpy, which the games themselves do not.

Pictures are painted S times too large, kept by name in `pictures`, and made small by strips().
"""
import os
import numpy as np
from PIL import Image, ImageFilter

S = 3
pictures = {}


def keep(name, im):
    pictures[name] = im


def blank(w, h):
    return Image.new('RGBA', (round(w * S), round(h * S)))


def glow(im, colour, radius, strength):
    """a soft light around it"""
    halo = im.getchannel('A').filter(ImageFilter.GaussianBlur(radius)).point(lambda v: min(255, int(v * strength)))
    under = Image.new('RGBA', im.size, colour + (0,))
    under.putalpha(halo)
    return Image.alpha_composite(under, im)


def edged(im, width, colour=(6, 8, 22)):
    """a dark edge, so that it stands out from what is behind"""
    a = im.getchannel('A').filter(ImageFilter.MaxFilter(width * 2 + 1)).filter(ImageFilter.GaussianBlur(width / 2))
    under = Image.new('RGBA', im.size, colour + (0,))
    under.putalpha(a.point(lambda v: int(v * 0.85)))
    return Image.alpha_composite(under, im)


def ball(radius, colour, light=(-0.35, -0.4), alpha=255):
    """a ball lit from the upper left, its size the diameter (in units)"""
    n = max(2, round(2 * radius * S))
    y, x = np.mgrid[0:n, 0:n] * 2.0 / (n - 1) - 1
    r = np.hypot(x, y)
    d = np.hypot(x - light[0], y - light[1])
    k = np.clip(1.25 - 0.62 * d, 0.3, 1.25)[..., None]
    c = np.array(colour, float) * k + 150 * np.clip(1 - d / 0.38, 0, 1)[..., None] ** 2
    a = np.clip((1 - r) * n / 2 + 0.5, 0, 1) * alpha
    return Image.fromarray(np.dstack([c, a]).clip(0, 255).astype('uint8'), 'RGBA')


def put(im, part, x, y):
    """a part laid on a picture with its middle at x, y (units)"""
    im.alpha_composite(part, (round(x * S - part.width / 2), round(y * S - part.height / 2)))


def disc(size, stops):
    """a round light: stops {how far out: colour with alpha}, size in units"""
    n = round(size * S)
    y, x = np.mgrid[0:n, 0:n]
    r = np.hypot(x - (n - 1) / 2, y - (n - 1) / 2) / (n / 2)
    at = sorted(stops)
    return Image.fromarray(np.dstack([np.interp(r, at, [stops[k][i] for k in at]) for i in range(4)]).clip(0, 255).astype('uint8'), 'RGBA')


def small(im, z):
    size = (max(1, round(im.width / S * z)), max(1, round(im.height / S * z)))
    return im.convert('RGBa').resize(size, Image.LANCZOS).convert('RGBA')


def strips(folder, z, made=None):
    """rows of pictures, a file each (Tk reads one tall see-through sheet five times slower);
    name -> (row, x, y, w, h) at size z"""
    k = float(z)
    os.makedirs(os.path.join(folder, z), exist_ok=True)
    ready = {n: small(im, k) for n, im in (made or pictures).items()}
    W, x, rows = round(1536 * max(1, k)), 0, [{}]
    for n in sorted(ready, key=lambda n: (-ready[n].height, n)):
        im = ready[n]
        if x + im.width > W:
            x = 0; rows.append({})
        rows[-1][n] = (x, 0, im.width, im.height); x += im.width
    at = {}
    for i, names in enumerate(rows):
        sheet = Image.new('RGBA', (max(a + c for a, b, c, d in names.values()), max(d for a, b, c, d in names.values())))
        for n, r in names.items():
            sheet.paste(ready[n], r[:2]); at[n] = ('%02d' % i,) + r
        # (finer steps than the eye sees only make the file larger)
        a = np.asarray(sheet).astype(int); a = np.minimum(255, (a + 2) // 4 * 4); a[a[..., 3] < 6] = 0
        Image.fromarray(a.astype('uint8'), 'RGBA').save(os.path.join(folder, z, '%02d.png' % i), optimize=True)
    return at


def index(folder, sizes):
    """art/index.tcl: where each picture is, for each size"""
    lines = ['# Where each picture is in the strips of each size: name {row x y w h}. Made by tools/make_art.py.']
    for z, at in sizes:
        lines.append('set at(%s) {' % z + ' '.join('%s {%s %d %d %d %d}' % ((n,) + at[n]) for n in sorted(at)) + '}')
    with open(os.path.join(folder, 'index.tcl'), 'w') as f:
        f.write('\n'.join(lines) + '\n')
