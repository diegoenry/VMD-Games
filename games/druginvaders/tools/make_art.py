#!/usr/bin/env python3
"""Makes the game's pictures: python3 tools/make_art.py <folder with render.tcl's pictures>

Writes art/<z>/<row>.png (every small picture, see-through, in rows), art/<z>/back.png for each
size z the game is drawn at, and art/index.tcl. Needs Pillow and numpy; the game needs neither.
"""
import math, os, random, sys
from multiprocessing import Pool
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'art')
SIZES = ['0.75', '1', '1.25', '1.5']
# what each button is coloured, on the controller and here
SLOT = {'A': (84, 214, 106), 'B': (255, 92, 92), 'X': (76, 156, 255), 'Y': (255, 205, 64)}
KINDS = ['abl', 'hivpr', 'a2a', 'er', 'na', 'dhfr', 'pde5', 'egfr', 'ache']
RIM = {'abl': (255, 150, 50), 'hivpr': (70, 230, 100), 'a2a': (70, 210, 225), 'er': (255, 160, 180), 'na': (250, 220, 70),
       'dhfr': (250, 85, 80), 'pde5': (200, 215, 255), 'egfr': (100, 160, 255), 'ache': (205, 110, 255)}
DRUGS = {'imatinib': 'abl', 'indinavir': 'hivpr', 'caffeine': 'a2a', 'tamoxifen': 'er', 'oseltamivir': 'na',
         'methotrexate': 'dhfr', 'sildenafil': 'pde5', 'erlotinib': 'egfr', 'donepezil': 'ache',
         'ponatinib': 'ablm', 'zanamivir': 'nam', 'osimertinib': 'egfrm'}
S = 3   # everything is painted this many times larger, then made small


def raw(name):
    """a rendered picture, its transparency from what differs between black and white behind it"""
    b = np.asarray(Image.open(f'{SRC}/{name}_b.tga').convert('RGB')).astype(float)
    w = np.asarray(Image.open(f'{SRC}/{name}_w.tga').convert('RGB')).astype(float)
    a = np.clip(255 - (w - b).mean(2), 0, 255)
    a = np.clip((a - 14) * 255 / 241, 0, 255)   # (the white behind is not quite white)
    c = np.where(a[..., None] > 0, b * 255 / np.maximum(a[..., None], 1), 0).clip(0, 255)
    im = Image.fromarray(np.dstack([c, a]).round().astype('uint8'), 'RGBA')
    return im.crop(im.getchannel('A').point(lambda v: 255 if v > 8 else 0).getbbox())


def fit(im, w, h):
    k = min(w / im.width, h / im.height)
    out = Image.new('RGBA', (w, h))
    im = im.convert('RGBa').resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS).convert('RGBA')
    out.paste(im, ((w - im.width) // 2, (h - im.height) // 2))
    return out


def tinted(im, colour, k):
    """towards a colour by k"""
    flat = Image.new('RGBA', im.size, colour + (255,))
    out = Image.blend(im, flat, k)
    out.putalpha(im.getchannel('A'))
    return out


def glow(im, colour, radius, strength):
    """a soft light around it"""
    a = im.getchannel('A')
    halo = a.filter(ImageFilter.GaussianBlur(radius)).point(lambda v: min(255, int(v * strength)))
    under = Image.new('RGBA', im.size, colour + (0,))
    under.putalpha(halo)
    return Image.alpha_composite(under, im)


def edged(im, width, colour=(6, 8, 22)):
    """a dark edge, so that it stands out from what is behind"""
    a = im.getchannel('A').filter(ImageFilter.MaxFilter(width * 2 + 1)).filter(ImageFilter.GaussianBlur(width / 2))
    under = Image.new('RGBA', im.size, colour + (0,))
    under.putalpha(a.point(lambda v: int(v * 0.85)))
    return Image.alpha_composite(under, im)


def disc(size, stops):
    """a round light: stops {how far out: colour with alpha}"""
    y, x = np.mgrid[0:size, 0:size]
    r = np.hypot(x - (size - 1) / 2, y - (size - 1) / 2) / (size / 2)
    at = sorted(stops)
    ch = [np.interp(r, at, [stops[k][i] for k in at]) for i in range(4)]
    return Image.fromarray(np.dstack(ch).clip(0, 255).astype('uint8'), 'RGBA')


pictures = {}      # name -> picture at S times its size


def keep(name, im):
    pictures[name] = im


def proteins():
    for k in KINDS:
        w = 104 * S
        im = Image.new('RGBA', (w, w))
        p = fit(raw('p_' + k), 84 * S, 84 * S)
        im.paste(p, (10 * S, 10 * S))
        im = edged(im, 2 * S)
        keep('p_' + k, glow(im, RIM[k], 5 * S, 0.55))
        keep('w_' + k, glow(tinted(im, (255, 255, 255), 0.82), (255, 255, 255), 5 * S, 0.9))
        keep('c_' + k, glow(tinted(im, (255, 90, 60), 0.35), (255, 80, 40), 6 * S, 1.1))
    for k, m, rim in (('abl', 'ablm', (255, 80, 50)), ('na1', 'nam', (255, 140, 40)), ('egfr', 'egfrm', (170, 90, 255))):
        for n, src in ((k, k), (m, m)):
            w = 252 * S
            im = Image.new('RGBA', (w, w))
            p = fit(raw('p_' + src), 212 * S, 212 * S)
            im.paste(p, (20 * S, 20 * S))
            im = edged(im, 2 * S)
            c = RIM.get(n[:-1] if n == 'na1' else n, rim)
            name = 'boss_' + {'na1': 'na', 'nam': 'nam'}.get(n, n)
            keep(name, glow(im, c if n == k else rim, 9 * S, 0.6))
            keep(name + '_w', glow(tinted(im, (255, 255, 255), 0.6), (255, 255, 255), 9 * S, 0.9))
            keep(name + '_c', glow(tinted(im, (255, 120, 60), 0.3), (255, 90, 30), 14 * S, 1.3))


def drugs():
    for name, src in DRUGS.items():
        d = raw('d_' + src)
        im = Image.new('RGBA', (92 * S, 60 * S)); im.paste(fit(d, 84 * S, 52 * S), (4 * S, 4 * S)); keep('d_' + name, edged(im, S))
        im = Image.new('RGBA', (92 * S, 40 * S)); im.paste(fit(d, 86 * S, 36 * S), (3 * S, 2 * S)); keep('i_' + name, edged(im, S))
        # the shot: the drug itself, upright, in its button's light
        up = d.rotate(90, expand=True) if d.width > d.height else d
        for b, c in SLOT.items():
            im = Image.new('RGBA', (44 * S, 60 * S)); im.paste(fit(up, 30 * S, 44 * S), (7 * S, 8 * S))
            keep(f's_{b}_{name}', glow(tinted(im, c, 0.30), c, 5 * S, 2.2))
        # the capsule that brings it
        im = Image.new('RGBA', (112 * S, 64 * S)); g = ImageDraw.Draw(im)
        g.rounded_rectangle((8 * S, 8 * S, 104 * S, 56 * S), 24 * S, fill=(20, 60, 90, 215), outline=(150, 235, 255, 255), width=2 * S)
        g.rounded_rectangle((18 * S, 12 * S, 94 * S, 22 * S), 5 * S, fill=(255, 255, 255, 60))
        q = fit(d, 72 * S, 36 * S); im.alpha_composite(q, (20 * S, 15 * S))
        keep('k_' + name, glow(im, (90, 220, 255), 4 * S, 0.8))


def ship():
    """the ship: a capsule, half white and half blue, with fins and a cannon"""
    for name, lean in (('ship_l', -1), ('ship', 0), ('ship_r', 1)):
        w, h = 88 * S, 84 * S
        im = Image.new('RGBA', (w, h)); g = ImageDraw.Draw(im); cx = w // 2
        near, far = 34 - 9 * (lean > 0) + 2 * (lean < 0), 34 - 9 * (lean < 0) + 2 * (lean > 0)
        for side, reach in ((-1, near), (1, far)):
            wing = [(cx + side * 9 * S, 34 * S), (cx + side * reach * S, 60 * S), (cx + side * reach * S, 70 * S), (cx + side * 9 * S, 62 * S)]
            g.polygon(wing, fill=(52, 92, 170, 255)); g.line(wing + wing[:1], fill=(150, 200, 255, 255), width=S)
            g.rounded_rectangle((cx + (side * reach - 3) * S, 46 * S, cx + (side * reach + 3) * S, 72 * S), 3 * S, fill=(225, 235, 250, 255))
            g.rounded_rectangle((cx + (side * reach - 3) * S, 46 * S, cx + (side * reach + 3) * S, 52 * S), 3 * S, fill=(80, 220, 255, 255))
        g.rounded_rectangle((cx - 4 * S, 4 * S, cx + 4 * S, 26 * S), 3 * S, fill=(170, 185, 210, 255))
        g.rounded_rectangle((cx - 2 * S, 2 * S, cx + 2 * S, 12 * S), 2 * S, fill=(120, 240, 255, 255))
        # the pill, shaded round
        pill = Image.new('RGBA', (w, h)); p = ImageDraw.Draw(pill)
        p.rounded_rectangle((cx - 14 * S, 14 * S, cx + 14 * S, 76 * S), 14 * S, fill=(240, 244, 252, 255))
        low = Image.new('RGBA', (w, h)); q = ImageDraw.Draw(low)
        q.rounded_rectangle((cx - 14 * S, 14 * S, cx + 14 * S, 76 * S), 14 * S, fill=(38, 120, 235, 255)); low.paste((0, 0, 0, 0), (0, 0, w, 46 * S))
        pill.alpha_composite(low)
        arr = np.asarray(pill).astype(float)
        x = (np.arange(w) - cx) / (14.0 * S) - 0.25 * lean
        shade = np.clip(1.08 - 0.55 * np.clip(np.abs(x + 0.25), 0, 1.4) ** 1.8, 0.35, 1.1)
        arr[..., :3] = np.clip(arr[..., :3] * shade[None, :, None], 0, 255)
        im.alpha_composite(Image.fromarray(arr.astype('uint8'), 'RGBA'))
        g = ImageDraw.Draw(im)
        g.ellipse((cx + (-7 + 2 * lean) * S, 24 * S, cx + (7 + 2 * lean) * S, 42 * S), fill=(18, 40, 80, 255), outline=(120, 230, 255, 255), width=S)
        g.ellipse((cx + (-4 + 2 * lean) * S, 26 * S, cx + (1 + 2 * lean) * S, 32 * S), fill=(170, 240, 255, 230))
        im = edged(im, S)
        keep(name, glow(im, (80, 180, 255), 4 * S, 0.5))
        keep(name + '_w', glow(tinted(im, (255, 255, 255), 0.8), (255, 255, 255), 4 * S, 0.8))
    for i, long in enumerate((26, 36, 30)):
        im = Image.new('RGBA', (24 * S, 48 * S)); g = ImageDraw.Draw(im)
        g.polygon([(5 * S, 4 * S), (19 * S, 4 * S), (12 * S, (4 + long) * S)], fill=(80, 190, 255, 210))
        g.polygon([(8 * S, 4 * S), (16 * S, 4 * S), (12 * S, (4 + long * 0.6) * S)], fill=(235, 250, 255, 255))
        keep(f'fire{i}', glow(im.filter(ImageFilter.GaussianBlur(S)), (60, 150, 255), 3 * S, 1.2))
    im = disc(96 * S, {0: (120, 230, 255, 0), 0.74: (120, 230, 255, 12), 0.88: (130, 235, 255, 150), 0.94: (220, 250, 255, 220), 1.0: (120, 230, 255, 0)})
    keep('shield', im)


def bullets():
    keep('phosphate', disc(36 * S, {0: (255, 255, 240, 255), 0.30: (255, 246, 190, 255), 0.46: (255, 150, 40, 255), 0.56: (255, 90, 20, 190), 1.0: (255, 60, 0, 0)}))
    keep('dart', disc(30 * S, {0: (255, 255, 255, 255), 0.26: (250, 220, 255, 255), 0.44: (205, 90, 255, 255), 0.6: (160, 40, 255, 120), 1.0: (140, 0, 255, 0)}))
    keep('half', disc(32 * S, {0: (255, 255, 255, 255), 0.26: (225, 255, 225, 255), 0.44: (70, 230, 100, 255), 0.6: (20, 180, 60, 130), 1.0: (0, 160, 40, 0)}))
    im = Image.new('RGBA', (56 * S, 56 * S))
    for i, (x, y) in enumerate(((16, 20), (28, 32), (40, 24))):
        b = disc(30 * S, {0: (255, 255, 255, 255), 0.3: (220, 255, 220, 255), 0.5: (70, 230, 100, 255), 0.6: (20, 180, 60, 120), 1.0: (0, 160, 40, 0)}); im.alpha_composite(b, ((x - 15) * S, (y - 15) * S))
    keep('peptide', im)
    keep('adenosine', disc(76 * S, {0: (90, 220, 230, 30), 0.5: (90, 220, 230, 45), 0.62: (110, 235, 245, 210), 0.68: (220, 255, 255, 240), 0.76: (90, 220, 230, 150), 1.0: (60, 180, 200, 0)}))
    # a small virus: a ball with knobs
    im = Image.new('RGBA', (52 * S, 52 * S)); g = ImageDraw.Draw(im); c = 26 * S
    for k in range(10):
        a = k * math.tau / 10; x, y = c + 17 * S * math.cos(a), c + 17 * S * math.sin(a)
        g.line((c, c, x, y), fill=(230, 200, 60, 255), width=2 * S); g.ellipse((x - 3 * S, y - 3 * S, x + 3 * S, y + 3 * S), fill=(255, 225, 90, 255))
    im.alpha_composite(disc(28 * S, {0: (255, 250, 200, 255), 0.5: (240, 190, 50, 255), 0.92: (150, 95, 10, 255), 1.0: (120, 70, 0, 0)}), (12 * S, 12 * S))
    keep('virion', glow(edged(im, S), (255, 200, 40), 3 * S, 0.5))


def bursts():
    """what a hit leaves: six pictures each, in four colours of light"""
    r = random.Random(4)
    dots = [(r.uniform(0, math.tau), r.uniform(0.35, 1.0), r.uniform(1.6, 4.6)) for _ in range(34)]
    for name, c in (('gold', (255, 214, 90)), ('blue', (110, 210, 255)), ('red', (255, 96, 70)), ('green', (120, 245, 140))):
        for i in range(6):
            u = (i + 0.5) / 7; w = 132 * S; mid = w / 2
            im = Image.new('RGBA', (w, w)); g = ImageDraw.Draw(im)
            R = 60 * S * (1 - (1 - u) ** 2.2); fade = (1 - u) ** 0.8
            g.ellipse((mid - R, mid - R, mid + R, mid + R), outline=c + (int(230 * fade),), width=max(1, int(9 * S * (1 - u) ** 1.4)))
            for a, far, size in dots:
                d = 62 * S * far * (1 - (1 - u) ** 2.6); q = size * S * (1 - u) ** 0.7
                x, y = mid + d * math.cos(a), mid + d * math.sin(a)
                g.ellipse((x - q, y - q, x + q, y + q), fill=(255, 255, 255, int(255 * fade)) if size > 3.4 else c + (int(255 * fade),))
            if i < 3:
                f = disc(int((92 - 18 * i) * S), {0: (255, 255, 255, 250 - 70 * i), 0.45: c + (210 - 60 * i,), 1.0: c + (0,)}); im.alpha_composite(f, ((w - f.width) // 2, (w - f.height) // 2))
            keep(f'{name}{i}', glow(im, c, 3 * S, 0.7))
    for i in range(4):
        u = (i + 0.5) / 4; w = 40 * S; im = Image.new('RGBA', (w, w)); g = ImageDraw.Draw(im)
        for k in range(6):
            a = k * math.tau / 6 + 0.3; p, q = (5 + 9 * u) * S, (9 + 10 * u) * S
            g.line((w / 2 + p * math.cos(a), w / 2 + p * math.sin(a), w / 2 + q * math.cos(a), w / 2 + q * math.sin(a)), fill=(200, 215, 240, int(255 * (1 - u) + 40)), width=2 * S)
        keep(f'clink{i}', im)


def pads():
    """the buttons, the hearts, the stick"""
    for b, c in SLOT.items():
        for name, k in (('', 1.0), ('_on', 1.35)):
            im = Image.new('RGBA', (40 * S, 40 * S)); g = ImageDraw.Draw(im)
            dark = tuple(int(v * 0.34) for v in c)
            g.ellipse((4 * S, 4 * S, 36 * S, 36 * S), fill=(tuple(min(255, int(v * 0.95)) for v in c) if name else dark) + (255,), outline=c + (255,), width=int(2.5 * S))
            keep('b_' + b + name, glow(im, c, 3 * S, 0.9 if name else 0.35))
    for name, c in (('heart', (255, 84, 104)), ('heart_off', (70, 60, 84))):
        im = Image.new('RGBA', (34 * S, 32 * S)); g = ImageDraw.Draw(im)
        pts = []
        for k in range(120):
            t = k * math.tau / 120
            pts.append(((17 + 0.80 * 16 * math.sin(t) ** 3) * S, (15 - 0.80 * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))) * S))
        g.polygon(pts, fill=c + (255,)); g.ellipse((8 * S, 7 * S, 14 * S, 12 * S), fill=(255, 255, 255, 150 if name == 'heart' else 40))
        keep(name, edged(im, S))
    for name, c in (('gold', (255, 206, 72)), ('silver', (206, 218, 232)), ('bronze', (214, 140, 82))):
        im = Image.new('RGBA', (120 * S, 120 * S)); g = ImageDraw.Draw(im)
        g.ellipse((12 * S, 12 * S, 108 * S, 108 * S), fill=tuple(int(v * 0.62) for v in c) + (255,), outline=c + (255,), width=5 * S)
        im.alpha_composite(disc(84 * S, {0: tuple(min(255, int(v * 1.12)) for v in c) + (255,), 0.9: tuple(int(v * 0.8) for v in c) + (255,), 1.0: c + (0,)}), (18 * S, 18 * S))
        g.line([(38 * S, 62 * S), (54 * S, 78 * S), (84 * S, 44 * S)], fill=(255, 255, 255, 255), width=8 * S, joint='curve')
        keep('medal_' + name, glow(im, c, 5 * S, 0.6))


def panels():
    """see-through dark, to lay under words"""
    im = Image.new('RGBA', (32 * S, 32 * S), (8, 12, 36, 214)); keep('dark', im)
    im = Image.new('RGBA', (32 * S, 32 * S), (30, 44, 96, 150)); keep('pale', im)


def back(z):
    """what is behind: a vessel's deep blue and wine, soft cells far away"""
    k = 2 * float(z); w, h = int(1280 * float(z)), int(720 * float(z))
    W, H = 640, 360
    y, x = np.mgrid[0:H, 0:W]
    u, v = x / W, y / H
    base = np.zeros((H, W, 3))
    for i, (a, b, c) in enumerate(((10, 26, 84), (10, 14, 26), (38, 40, 92))):
        base[..., i] = a * (1 - v) + c * v * 0.8 + b * 0.2
    base[..., 0] += 46 * np.exp(-((u - 0.82) ** 2 / 0.07 + (v - 0.18) ** 2 / 0.10)); base[..., 2] += 34 * np.exp(-((u - 0.2) ** 2 / 0.08 + (v - 0.55) ** 2 / 0.16))
    base[..., 1] += 16 * np.exp(-((u - 0.2) ** 2 / 0.08 + (v - 0.55) ** 2 / 0.16))
    im = Image.fromarray(base.clip(0, 255).astype('uint8'), 'RGB').resize((1280, 720), Image.BICUBIC).convert('RGBA')
    r = random.Random(9)
    for layer, (n, lo, hi, blur, alpha) in enumerate(((26, 20, 46, 7, 58), (12, 50, 96, 13, 50))):
        over = Image.new('RGBA', im.size); g = ImageDraw.Draw(over)
        for _ in range(n):
            cx, cy, R = r.uniform(0, 1280), r.uniform(0, 720), r.uniform(lo, hi); q = R * r.uniform(0.5, 0.95)
            g.ellipse((cx - R, cy - q, cx + R, cy + q), fill=(176, 34, 66, alpha)); g.ellipse((cx - R * 0.5, cy - q * 0.45, cx + R * 0.5, cy + q * 0.45), fill=(80, 14, 48, alpha))
        im = Image.alpha_composite(im, over.filter(ImageFilter.GaussianBlur(blur)))
    shade = np.asarray(im.convert('RGB')).astype(float)
    yy, xx = np.mgrid[0:720, 0:1280]
    shade *= (1.06 - 0.5 * np.clip(np.hypot((xx - 640) / 820, (yy - 330) / 520), 0, 1.3) ** 2.2)[..., None]
    Image.fromarray(shade.clip(0, 255).astype('uint8'), 'RGB').resize((w, h), Image.LANCZOS).quantize(256, dither=Image.Dither.FLOYDSTEINBERG).save(f'{OUT}/{z}/back.png', optimize=True)


def atlas(z):
    """rows of pictures, a file each; name -> {row x y w h} at this size"""
    k = float(z); small = {}
    for n, im in pictures.items():
        w, h = round(im.width / S * k), round(im.height / S * k)
        small[n] = im.convert('RGBa').resize((w, h), Image.LANCZOS).convert('RGBA')
    W = round(1280 * max(1, k)); x = 0; rows = [{}]
    for n in sorted(small, key=lambda n: (-small[n].height, n)):
        im = small[n]
        if x + im.width > W: x = 0; rows.append({})
        rows[-1][n] = (x, 0, im.width, im.height); x += im.width
    at = {}
    for i, names in enumerate(rows):
        sheet = Image.new('RGBA', (max(a + c for a, b, c, d in names.values()), max(d for a, b, c, d in names.values())))
        for n, r in names.items(): sheet.paste(small[n], r[:2]); at[n] = ('%02d' % i,) + r
        # (finer steps than the eye sees only make the file larger)
        a = np.asarray(sheet).astype(int); a = np.minimum(255, (a + 2) // 4 * 4); a[a[..., 3] < 6] = 0
        Image.fromarray(a.astype('uint8'), 'RGBA').save(f'{OUT}/{z}/{i:02d}.png', optimize=True)
    return at


def given(made):
    pictures.update(made)


def size(z):
    os.makedirs(f'{OUT}/{z}', exist_ok=True)
    for f in os.listdir(f'{OUT}/{z}'): os.remove(f'{OUT}/{z}/{f}')
    back(z)
    return z, atlas(z)


if __name__ == '__main__':
    proteins(); drugs(); ship(); bullets(); bursts(); pads(); panels()
    lines = ['# Where each picture is in the atlas of each size: name {row x y w h}. Made by tools/make_art.py.']
    with Pool(4, initializer=given, initargs=(pictures,)) as pool:
        for z, at in pool.map(size, SIZES):
            lines.append('set at(%s) {' % z + ' '.join('%s {%s %d %d %d %d}' % ((n,) + at[n]) for n in sorted(at)) + '}')
    open(f'{OUT}/index.tcl', 'w').write('\n'.join(lines) + '\n')
    print(len(pictures), 'pictures')
