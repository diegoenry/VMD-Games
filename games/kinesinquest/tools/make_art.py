#!/usr/bin/env python3
"""Makes Kinesin Quest's pictures: python3 tools/make_art.py   (from any folder)

Writes art/<z>/<row>.png, art/<z>/back.png for each size z, and art/index.tcl. All is drawn here;
nothing comes from a structure or from elsewhere. Needs Pillow and numpy; the game needs neither.
"""
import math, os, random, sys
from multiprocessing import Pool
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageOps

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, '..', '..', '..', 'shared', 'arcade'))
import paint
from paint import S, ball, blank, disc, edged, glow, keep, put

OUT = os.path.join(HERE, '..', 'art')
SIZES = ['0.75', '1', '1.25', '1.5']
ORANGE, TEAL, CREAM = (255, 150, 60), (60, 205, 215), (250, 226, 190)
ALPHA, BETA = (62, 128, 214), (54, 182, 190)      # the two halves of tubulin


def pen(im):
    return ImageDraw.Draw(im)


def line(g, pts, colour, width):
    g.line([(x * S, y * S) for x, y in pts], fill=colour, width=round(width * S), joint='curve')
    for x, y in (pts[0], pts[-1]):
        r = width / 2
        g.ellipse(((x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S), fill=colour)


def eyes(im, x, y, r, cross=False, wide=False):
    """two eyes that look to the right"""
    g = pen(im)
    for dx in (-0.75 * r, 1.05 * r):
        q = r * (1.15 if wide else 1)
        g.ellipse(((x + dx - q * 0.8) * S, (y - q) * S, (x + dx + q * 0.8) * S, (y + q) * S), fill=(255, 255, 255, 255))
        g.ellipse(((x + dx - q * 0.1) * S, (y - q * 0.45) * S, (x + dx + q * 0.75) * S, (y + q * 0.6) * S), fill=(24, 20, 48, 255))
    if cross:
        line(g, [(x - 1.9 * r, y - 1.5 * r), (x - 0.1 * r, y - 0.7 * r)], (60, 12, 40, 255), 2)
        line(g, [(x + 2.2 * r, y - 1.5 * r), (x + 0.5 * r, y - 0.7 * r)], (60, 12, 40, 255), 2)


def cargo(r):
    """a vesicle: a clear skin with what it carries inside"""
    im = blank(2 * r + 20, 2 * r + 20); m = r + 10
    put(im, ball(r, (255, 196, 70)), m, m)
    for a, c in ((0.4, (255, 120, 90)), (2.5, (255, 240, 170)), (4.6, (120, 220, 255))):
        put(im, ball(r * 0.3, c), m + 0.42 * r * math.cos(a), m + 0.42 * r * math.sin(a))
    pen(im).ellipse((10 * S, 10 * S, (2 * r + 10) * S, (2 * r + 10) * S), outline=(255, 244, 200, 255), width=int(1.6 * S))
    return im


def leg(g, hip, foot, bend, width):
    """from the hip to the foot, the knee so far out"""
    knee = ((hip[0] + foot[0]) / 2 + bend, (hip[1] + foot[1]) / 2 - abs(bend) * 0.2)
    line(g, [hip, knee, foot] if bend else [hip, foot], (214, 178, 240, 255), width)


def figure(big, long, step=-1, air=False, down=0):
    """kinesin, looking right, its feet 6 above the picture's bottom. big: its cargo held up, else its tail
    tucked in; long: on long legs; step: where in the stride, -1 standing; down: 1 ducked, 2 and 3 crawling"""
    high = {(0, 0): 40, (1, 0): 84, (0, 1): 84, (1, 1): 108}[big, long]
    w, h = (76 if big or long else 60) + (24 if down else 0), high + (20 if big or long else 16); im = blank(w, h); x, floor = w / 2, h - 6
    r, heel = (14.5, 8.5) if big or long else (14, 7.5)
    bob = 0 if step < 0 else 1.6 * abs(math.sin(step))
    if down: by = floor - {(0, 0): 12, (1, 0): 16, (0, 1): 25, (1, 1): 16}[big, long]; r = 12 if not (big or long) else 14
    else: by = floor - {(0, 0): 24, (1, 0): 37, (0, 1): 66, (1, 1): 61}[big, long] - bob
    if down:
        out = 17 if not long else 24; k = {1: 0, 2: 5, 3: -5}[down]
        spots = [(x - out + k, floor - heel + 0.5), (x + out + k, floor - heel + 0.5 - (3 if down == 2 else 0))]
    elif air: spots = [(x - 9, floor - heel - 3), (x + 10, floor - heel - (14 if long else 9))]
    elif step < 0: spots = [(x - 8, floor - heel + 0.5), (x + 8, floor - heel + 0.5)]
    else: spots = [(x + (17 if long else 12) * math.cos(step + o), floor - heel + 0.5 - (15 if long else 9) * max(0, math.sin(step + o))) for o in (0, math.pi)]
    g = pen(im)
    for n, (fx, fy) in enumerate(spots):
        bend = 0
        if long: bend = ((-13, 13)[n] if down else 8 if step >= 0 or (air and n) else 3)
        hip = (x, by + (2 if down else 7)); leg(g, hip, (fx, fy), bend, 5 if big or long else 4)
    if not big: line(g, [(x - 9, by - 2), (x - 17, by + (1 if down else 3)), (x - 13, by + (6 if down else 10))], (190, 150, 226, 255), 5)
    put(im, ball(heel, TEAL), *spots[1])
    cy = by - (22 if down else 28) + bob * 0.4
    if big: put(im, cargo(18 if down else 20), x, cy)
    put(im, ball(r, CREAM), x, by); put(im, ball(heel, ORANGE), *spots[0])
    if big:
        g = pen(im)
        for side in (-1, 1): line(g, [(x + side * 11, by + 1), (x + side * 21, by - 9), (x + side * 18, cy + 8)], (190, 150, 226, 255), 5)
    eyes(im, x + 4, by - (0 if down else 2), 4.6, wide=air)
    return glow(edged(im, S), (255, 200, 90) if big else (255, 200, 130), (4 if big or long else 3) * S, 0.5)


def kinesin():
    """small s, with a cargo b, on long legs t, with both g"""
    for kind, big, long in (('s', 0, 0), ('b', 1, 0), ('t', 0, 1), ('g', 1, 1)):
        for i in range(6): both('%s_run%d' % (kind, i), figure(big, long, i * math.tau / 6))
        both(kind + '_stand', figure(big, long)); both(kind + '_jump', figure(big, long, air=True))
        for i, name in enumerate(('duck', 'crawl0', 'crawl1')): both('%s_%s' % (kind, name), figure(big, long, down=i + 1))
        # round a loop, a sixteenth of a turn at a time, about the body's middle
        high = {'s': 40, 'b': 84, 't': 84, 'g': 108}[kind]
        for i in range(16):
            im = figure(big, long, (i % 6) * math.tau / 6); n = round(math.hypot(im.width / S, im.height / S)) + 2
            whole = blank(n, n); whole.alpha_composite(im, (round((n * S - im.width) / 2), round(n * S / 2 - (im.height - 6 * S - high * S / 2))))
            whole = whole.rotate(i * 22.5, Image.BICUBIC); keep('%s_loop%d' % (kind, i), whole)
    im = disc(112, {0: (120, 230, 255, 0), 0.74: (120, 230, 255, 10), 0.9: (130, 235, 255, 130), 0.95: (220, 250, 255, 190), 1.0: (120, 230, 255, 0)})
    keep('bubble', im)
    # the streaks behind a boost
    im = blank(84, 48); g = pen(im)
    for y, a, q in ((10, 34, 3), (20, 6, 5), (31, 22, 4), (40, 44, 3)):
        for k in range(8): line(g, [(a + (80 - a) * k / 8, y), (80, y)], (255, 190 + 6 * k, 80 + 10 * k, 24 + 14 * k), q)
    both('dash', glow(im, (255, 170, 60), 3 * S, 0.6))


def both(name, im):
    keep(name + '_r', im); keep(name + '_l', ImageOps.mirror(im))


def ring(im, x, y, r, colour, turn):
    """dynein's motor: six parts in a ring"""
    for i in range(6):
        a = turn + i * math.tau / 6
        put(im, ball(r * 0.46, tuple(int(c * (0.82 + 0.18 * (i % 2))) for c in colour)), x + r * 0.66 * math.cos(a), y + r * 0.66 * math.sin(a))
    put(im, ball(r * 0.5, colour), x, y)


def dynein():
    for i in range(4):
        t = i * math.tau / 4
        w, h = 64, 62; im = blank(w, h); x, floor = w / 2, h - 6; by = floor - 27 - 1.5 * abs(math.sin(t))
        g = pen(im)
        for o, c in ((math.pi, (150, 50, 110, 255)), (0, (206, 74, 140, 255))):
            fx, fy = x + 13 * math.cos(t + o), floor - 4 - 6 * max(0, math.sin(t + o))
            line(g, [(x + 5 * math.cos(o), by + 9), (fx, fy)], c, 5); line(g, [(fx - 2, fy + 1), (fx + 6, fy + 1)], c, 6)
        ring(im, x, by, 21, (226, 72, 132), 0.26 + 0.08 * math.sin(t))
        eyes(im, x + 5, by - 2, 5.4, cross=True)
        both('dynein%d' % i, glow(edged(im, S), (255, 70, 130), 3 * S, 0.5))
        # the great one, 132 wide, its back flat; what is stood on is 8 under the picture's top
        w, h = 168, 104; im = blank(w, h); g = pen(im)
        for o, fx0 in ((0, 54), (math.pi, 116)):
            fx, fy = fx0 + 11 * math.cos(t + o), 92 - 7 * max(0, math.sin(t + o))
            line(g, [(fx0, 58), (fx, fy)], (104, 78, 178, 255), 9); line(g, [(fx - 4, fy), (fx + 9, fy)], (104, 78, 178, 255), 9)
        for x in (52, 116): ring(im, x, 44, 27, (142, 108, 226), 0.1 * math.sin(t))
        g.rounded_rectangle((18 * S, 8 * S, 150 * S, 24 * S), 8 * S, fill=(236, 214, 255, 255)); g.rounded_rectangle((18 * S, 17 * S, 150 * S, 24 * S), 5 * S, fill=(168, 134, 232, 255))
        eyes(im, 122, 44, 6)
        both('great%d' % i, glow(edged(im, S), (150, 120, 255), 4 * S, 0.5))


def track():
    """the microtubule: pairs of tubulin in rows, round (in pieces of 1, 2, 4 and 8 tiles)"""
    for n in (1, 2, 4, 8):
        w, h = 48 * n, 84; im = blank(w + 24, h); r = 13.2
        for row, (y, dark) in enumerate(((66, 0.38), (52, 0.6), (35, 0.84), (15, 1.08))):
            for i in range(-1, 2 * n + 1):
                c = tuple(int(v * dark) for v in (ALPHA, BETA)[(i + row // 2) % 2])
                put(im, ball(r, c), 12 + 24 * i + 12 + (row % 2) * 6 - 3, y)
        g = pen(im)
        im = im.crop((12 * S, 0, (12 + w) * S, h * S))
        shade = np.asarray(im).astype(float); shade[: 3 * S, :, :3] = shade[: 3 * S, :, :3] * 0.4 + np.array((210, 246, 255)) * 0.6
        keep('floor%d' % n, Image.fromarray(shade.clip(0, 255).astype('uint8'), 'RGBA'))
    for name, n in (('actin1', 1), ('actin2', 2), ('actin4', 4)):
        im = blank(48 * n, 30)
        for i in range(4 * n):
            for k in (0, 1):
                put(im, ball(7.4, ((236, 120, 92), (206, 86, 84))[k]), 6 + 12 * i, 9 + (5 if k else 0) + 3 * math.sin((i / 4 + k / 2) * math.tau) * 0.8)
        keep(name, edged(im, S))
    # a ring: a microtubule seen from its end, thirteen round
    im = blank(48, 48); g = pen(im)
    g.rounded_rectangle((1 * S, 1 * S, 47 * S, 47 * S), 9 * S, fill=(20, 38, 84, 255), outline=(74, 118, 190, 255), width=int(1.5 * S))
    for i in range(13):
        a = i * math.tau / 13; put(im, ball(5.2, (ALPHA, BETA)[i % 2]), 24 + 16.5 * math.cos(a), 24 + 16.5 * math.sin(a))
    keep('ring', im)
    r = random.Random(3); im = blank(48, 48); g = pen(im)
    g.rounded_rectangle((1 * S, 1 * S, 47 * S, 47 * S), 8 * S, fill=(96, 70, 52, 255))
    for _ in range(34): put(im, ball(r.uniform(4, 7.5), r.choice(((176, 128, 84), (148, 104, 74), (200, 152, 98)))), r.uniform(6, 42), r.uniform(6, 42))
    g = pen(im); g.rounded_rectangle((1 * S, 1 * S, 47 * S, 47 * S), 8 * S, outline=(60, 42, 34, 255), width=2 * S)
    line(g, [(14, 4), (20, 17), (13, 27), (22, 44)], (52, 34, 28, 255), 2.2); line(g, [(20, 17), (34, 22)], (52, 34, 28, 255), 2)
    keep('crust', im)
    for name, c, a in (('vesicle', (255, 206, 80), 255), ('vesicle_off', (92, 100, 132), 220)):
        im = blank(56, 56); g = pen(im); put(im, ball(23, c, alpha=a), 28, 28)
        if a == 255:
            g = pen(im); g.polygon([(q * S, p * S) for q, p in ((30, 13), (19, 31), (27, 31), (25, 43), (37, 25), (29, 25))], fill=(255, 255, 255, 255), outline=(170, 100, 10, 255))
        g = pen(im); g.ellipse((5 * S, 5 * S, 51 * S, 51 * S), outline=(255, 240, 190, 255) if a == 255 else (140, 150, 184, 255), width=2 * S)
        keep(name, glow(im, c, 3 * S, 0.5 if a == 255 else 0))


def things():
    im = blank(46, 46)
    for i, (x, y) in enumerate(((15, 23), (23, 17), (31, 23))): put(im, ball(5.6, (255, 130, 60)), x, y)
    put(im, ball(7, (130, 230, 120)), 23, 29)
    keep('atp', glow(edged(im, S), (255, 214, 90), 4 * S, 1.0))
    # a phosphate: one in the middle, four round it
    im = blank(46, 46)
    for x, y in ((15, 18), (31, 17), (18, 31), (30, 30)): put(im, ball(5, (240, 70, 60)), x, y)
    put(im, ball(6.4, (255, 176, 50)), 23, 24); keep('shot', glow(im, (255, 150, 50), 4 * S, 1.3))
    keep('cargo', glow(cargo(20), (255, 214, 110), 4 * S, 0.8))
    im = blank(60, 60); put(im, ball(17, (196, 120, 255)), 30, 30); g = pen(im)
    pts = [(30 + (12 if i % 2 == 0 else 5.4) * math.sin(i * math.tau / 10), 30 - (12 if i % 2 == 0 else 5.4) * math.cos(i * math.tau / 10)) for i in range(10)]
    g.polygon([(x * S, y * S) for x, y in pts], fill=(255, 255, 255, 255)); keep('hidden', glow(im, (200, 130, 255), 5 * S, 1.1))
    im = blank(60, 60); put(im, ball(15, (60, 60, 92)), 30, 30); g = pen(im)
    g.polygon([(x * S, y * S) for x, y in pts], fill=(104, 104, 144, 255)); keep('hidden_off', im)
    # tau: a tangle of threads
    r = random.Random(12); im = blank(64, 60); g = pen(im)
    for i in range(26):
        a = r.uniform(math.pi, math.tau); q = r.uniform(12, 25); x, y = 32 + q * math.cos(a), 53 + q * 1.55 * math.sin(a)
        c = r.choice(((150, 230, 60), (98, 190, 50), (190, 245, 90)))
        line(g, [(32 + r.uniform(-18, 18), 53), (32 + r.uniform(-15, 15), 38 + r.uniform(-9, 9)), (x, y)], c + (255,), 3.4)
        put(im, ball(3.2, c), x, y)
    keep('tau', glow(edged(im, S), (150, 240, 60), 3 * S, 0.6))
    keep('tau_down', ImageOps.flip(paint.pictures['tau']))
    # neck linkers: two springy legs
    im = blank(60, 60); g = pen(im)
    for side in (-1, 1): line(g, [(30, 14)] + [(30 + side * (9 + 5 * (i % 2)), 20 + 6 * i) for i in range(5)], (150, 245, 130, 255), 4)
    put(im, ball(7, CREAM), 30, 14); put(im, ball(6, ORANGE), 18, 47); put(im, ball(6, TEAL), 42, 47); keep('linkers', glow(edged(im, S), (150, 255, 120), 5 * S, 1.1))
    for name, k in (('lyso', 0.0), ('lyso_on', 1.0)):
        im = blank(112, 76); c = (int(72 + 70 * k), int(150 + 80 * k), 70)
        for x, y, q in ((56, 46, 27), (34, 52, 19), (78, 52, 19)): put(im, ball(q, c), x, y)
        g = pen(im); g.ellipse((40 * S, 18 * S, 72 * S, 32 * S), fill=(26, 50, 30, 255), outline=(190, 250, 130, 255), width=2 * S)
        eyes(im, 54, 46, 5.5, cross=True); keep(name, glow(edged(im, S), (150, 255, 80), (3 + 5 * k) * S, 0.5 + 0.9 * k))
    keep('acid', disc(44, {0: (255, 255, 220, 255), 0.3: (225, 255, 130, 255), 0.5: (140, 240, 50, 255), 0.64: (70, 200, 30, 130), 1.0: (30, 150, 0, 0)}))
    for name, high in (('spring', 30), ('spring_up', 44)):
        im = blank(60, 60); g = pen(im); top = 54 - high
        for i in range(4):
            y = 52 - i * (high - 8) / 3.4; line(g, [(16, y), (44, y - (high - 8) / 6.8)], (120, 210, 255, 255), 4)
        g.rounded_rectangle((9 * S, top * S, 51 * S, (top + 9) * S), 4 * S, fill=(255, 110, 170, 255), outline=(255, 210, 230, 255), width=S)
        keep(name, edged(im, S))
    # the vesicle that is ridden: 132 wide, stood on 8 under the picture's top
    im = blank(168, 84); g = pen(im)
    g.rounded_rectangle((18 * S, 8 * S, 150 * S, 66 * S), 28 * S, fill=(46, 130, 176, 235), outline=(176, 240, 255, 255), width=3 * S)
    for x, y, q, c in ((50, 40, 12, (120, 220, 255)), (84, 44, 10, (255, 170, 120)), (118, 38, 12, (160, 240, 180))): put(im, ball(q, c, alpha=230), x, y)
    g = pen(im); g.rounded_rectangle((36 * S, 14 * S, 130 * S, 20 * S), 3 * S, fill=(230, 252, 255, 200)); keep('ride', glow(im, (100, 210, 255), 4 * S, 0.6))
    im = blank(84, 76); g = pen(im)      # the station a cargo waits on
    g.rounded_rectangle((14 * S, 56 * S, 70 * S, 70 * S), 6 * S, fill=(58, 74, 136, 255), outline=(150, 180, 250, 255), width=2 * S)
    line(g, [(24, 58), (24, 48)], (150, 180, 250, 255), 4); line(g, [(60, 58), (60, 48)], (150, 180, 250, 255), 4); keep('station', im)
    for name, c in (('check', (110, 120, 170)), ('check_on', (90, 240, 160))):
        im = blank(60, 108); g = pen(im); line(g, [(30, 100), (30, 32)], (200, 212, 240, 255), 5)
        put(im, ball(15, c), 30, 24); g = pen(im); g.rounded_rectangle((16 * S, 94 * S, 44 * S, 102 * S), 3 * S, fill=(120, 134, 184, 255))
        keep(name, glow(im, c, 4 * S, 0.9 if name == 'check_on' else 0.2))
    loop(); synapse()


def loop():
    """a microtubule bent into a ring: run round on its inside, 120 from the middle"""
    n = 312; im = blank(n, n); m = n / 2
    for row, (q, dark) in enumerate(((146, 0.5), (131, 1.0))):
        for i in range(48):
            c = tuple(int(v * dark) for v in (ALPHA, BETA)[(i + row) % 2])
            put(im, ball(9.6, c), m + q * math.cos((i + row / 2) * math.tau / 48), m + q * math.sin((i + row / 2) * math.tau / 48))
    pen(im).ellipse([(m + k * 121.5) * S for k in (-1, -1, 1, 1)], outline=(210, 246, 255, 235), width=2 * S)
    keep('loop', edged(im, S))


def synapse():
    """the end: a nerve ending, with vesicles in it"""
    w, h = 300, 330; im = blank(w, h); g = pen(im)
    skin, inside = (255, 170, 210, 255), (112, 48, 118, 255)
    for grow, c in ((6, skin), (0, inside)):
        g.ellipse(((30 - grow) * S, (30 - grow) * S, (270 + grow) * S, (352 + grow) * S), fill=c)
    r = random.Random(8)
    for _ in range(26):
        a, q = r.uniform(0, math.tau), r.uniform(0, 1) ** 0.6; put(im, ball(r.uniform(8, 14), r.choice(((255, 206, 90), (255, 150, 120), (140, 220, 255)))), 150 + 84 * q * math.cos(a), 170 + 108 * q * math.sin(a))
    im = im.crop((0, 0, w * S, 324 * S)); keep('synapse', glow(im, (255, 130, 200), 6 * S, 0.8))
    keep('nerve', paint.pictures['synapse'].resize((70 * S, 76 * S), Image.LANCZOS))


def dangers():
    """the Golgi's sacs, SNAREs, the proteasome and what it spits, taxol"""
    im = blank(156, 48); g = pen(im)
    for i, (y, q) in enumerate(((32, 40), (20, 16), (8, 0))):
        c = ((196, 104, 60), (226, 132, 70), (255, 176, 96))[i]
        g.rounded_rectangle(((4 + q / 4) * S, y * S, (152 - q / 4) * S, (y + 11) * S), 5.5 * S, fill=c + (255,), outline=(255, 226, 180, 255), width=int(1.4 * S))
    for x in (12, 144): put(im, ball(6, (255, 196, 120)), x, 38)
    keep('sac3', glow(edged(im, S), (255, 170, 90), 2 * S, 0.5))
    keep('sac_icon', paint.pictures['sac3'].resize((80 * S, 25 * S), Image.LANCZOS))
    for name, gap, lit in (('snare_open', 25, 0.4), ('snare_near', 17, 0.9), ('snare_shut', 4.5, 1.5)):
        im = blank(84, 160)
        for i in range(27):
            y = 8 + i * 5.4; a = i * 0.75
            for side, cs in ((-1, ((90, 150, 255), (60, 110, 230))), (1, ((255, 96, 96), (220, 60, 80)))):
                for k in (0, 1): put(im, ball(4.6, cs[k]), 42 + side * gap + 5.5 * math.sin(a + k * math.pi), y)
        g = pen(im); g.rounded_rectangle((8 * S, 150 * S, 76 * S, 158 * S), 3 * S, fill=(120, 134, 184, 255)); keep(name, glow(edged(im, S), (255, 120, 150), 3 * S, lit))
    keep('snare_icon', paint.pictures['snare_near'].resize((50 * S, 95 * S), Image.LANCZOS))
    for name, open_, c in (('shut', 0, (150, 92, 190)), ('glow', 0.35, (214, 110, 190)), ('open', 1, (186, 84, 176)), ('hit', 1, (255, 190, 200))):
        w, h = 240, 258; im = blank(w, h); r = random.Random(5)
        # four rings of seven, seen from the side; the mouth looks left, at its foot
        for ringn in range(4):
            x = 62 + ringn * 46; d = 1.0 if ringn in (0, 3) else 0.78
            for i in range(7):
                put(im, ball(24, tuple(int(v * d * (0.86 + 0.14 * (i % 2))) for v in c)), x, 30 + i * 33)
        for i in range(5): put(im, ball(17, tuple(int(v * 0.9) for v in (96, 150, 220))), 30, 26 + i * 21)
        g = pen(im); m = 172; q = 12 + 46 * open_
        g.ellipse((6 * S, (m - 64) * S, 84 * S, (m + 64) * S), fill=(70, 34, 96, 255), outline=(236, 190, 255, 255), width=3 * S)
        g.ellipse((14 * S, (m - q) * S, 76 * S, (m + q) * S), fill=(18, 6, 30, 255), outline=(255, 120, 160, 255), width=int((2 + 2 * open_) * S))
        if open_ == 1:
            for a in range(8):
                t = a * math.tau / 8; x, y = 45 + 29 * math.cos(t), m + 55 * math.sin(t)
                g.polygon([(x * S + 6 * S * math.sin(t), y * S - 6 * S * math.cos(t)), (x * S - 6 * S * math.sin(t), y * S + 6 * S * math.cos(t)), ((x - 13 * math.cos(t)) * S, (y - 16 * math.sin(t)) * S)], fill=(255, 236, 220, 255))
        eyes(im, 62, 84, 11, cross=True, wide=name == 'hit')
        keep('boss_' + name, glow(edged(im, S), (255, 90, 170), 5 * S, 0.5 + 0.7 * open_))
    keep('barrel', paint.pictures['boss_open'].resize((84 * S, 90 * S), Image.LANCZOS))
    for i in (0, 1):
        im = blank(40, 40)
        for k in range(5): put(im, ball(5.4, ((255, 150, 120), (255, 214, 110), (150, 220, 255))[k % 3]), 8 + 6 * k, 20 + 7 * math.sin(k * 1.4 + i * 2.2))
        keep('frag%d' % i, glow(edged(im, S), (255, 110, 110), 3 * S, 1.0))
    im = blank(60, 60); g = pen(im); pts = [(30 + 17 * math.cos(a * math.tau / 6), 30 + 17 * math.sin(a * math.tau / 6)) for a in range(6)]
    for a in range(6): line(g, [pts[a], pts[(a + 1) % 6]], (190, 255, 200, 255), 4)
    for a, p in enumerate(pts): put(im, ball(6, ((90, 220, 130), (60, 180, 110))[a % 2]), *p)
    put(im, ball(7, (255, 120, 120)), 30, 30); keep('taxol', glow(edged(im, S), (120, 255, 160), 5 * S, 1.2))


def bursts():
    r = random.Random(4)
    dots = [(r.uniform(0, math.tau), r.uniform(0.35, 1.0), r.uniform(1.6, 4.6)) for _ in range(30)]
    for name, c in (('gold', (255, 214, 90)), ('blue', (110, 210, 255)), ('red', (255, 96, 110)), ('green', (150, 245, 100))):
        for i in range(6):
            u = (i + 0.5) / 7; w = 110; im = blank(w, w); g = pen(im); m = w / 2
            R = 48 * (1 - (1 - u) ** 2.2); fade = (1 - u) ** 0.8
            g.ellipse([(m + k * R) * S for k in (-1, -1, 1, 1)], outline=c + (int(220 * fade),), width=max(1, int(7 * S * (1 - u) ** 1.4)))
            for a, far, size in dots:
                d = 50 * far * (1 - (1 - u) ** 2.6); q = size * (1 - u) ** 0.7; x, y = m + d * math.cos(a), m + d * math.sin(a)
                g.ellipse(((x - q) * S, (y - q) * S, (x + q) * S, (y + q) * S), fill=((255, 255, 255) if size > 3.4 else c) + (int(255 * fade),))
            keep('%s%d' % (name, i), glow(im, c, 3 * S, 0.6))
    for i in range(4):
        u = (i + 0.5) / 4; im = blank(60, 26); g = pen(im)
        for side in (-1, 1):
            for k in range(3):
                x, y, q = 30 + side * (6 + 7 * k * u + 12 * u), 20 - 5 * k * u, (5 - k) * (1 - u) + 1
                g.ellipse(((x - q) * S, (y - q) * S, (x + q) * S, (y + q) * S), fill=(200, 226, 255, int(190 * (1 - u))))
        keep('dust%d' % i, im)


def cards():
    keep('dark', Image.new('RGBA', (32 * S, 32 * S), (8, 12, 36, 214))); keep('pale', Image.new('RGBA', (32 * S, 32 * S), (30, 44, 96, 150)))
    for name, c in (('gold', (255, 206, 72)), ('silver', (206, 218, 232)), ('bronze', (214, 140, 82))):
        im = blank(120, 120); put(im, ball(48, c), 60, 60); g = pen(im)
        g.ellipse((12 * S, 12 * S, 108 * S, 108 * S), outline=tuple(int(v * 0.7) for v in c) + (255,), width=6 * S)
        line(g, [(38, 62), (54, 78), (84, 44)], (255, 255, 255, 255), 9); keep('medal_' + name, glow(im, c, 5 * S, 0.6))


def far():
    """what drifts by behind, soft, in two distances"""
    r = random.Random(21)
    for i in range(3):
        for j, (k, blur, dim) in enumerate(((1.0, 3, 0.55), (0.55, 5, 0.34))):
            w, h = 300 * k, 170 * k; im = blank(w, h); g = pen(im); c = ((150, 86, 150), (70, 110, 176), (60, 146, 150))[i]
            shade = lambda f: tuple(int(v * f) for v in c) + (255,)
            if i == 0:      # a mitochondrion
                g.rounded_rectangle((14 * S, 14 * S, (w - 14) * S, (h - 14) * S), (h / 2 - 14) * S, fill=shade(0.55), outline=shade(1), width=int(7 * k * S))
                for q in range(6): line(g, [(w * (0.2 + 0.12 * q), h * (0.18 if q % 2 else 0.82)), (w * (0.2 + 0.12 * q), h * 0.55)], shade(1), 7 * k)
            elif i == 1:    # the Golgi's stack
                for q in range(5): g.arc((w * 0.08 * S, (h * (0.09 * q - 0.35)) * S, w * 0.92 * S, h * (0.45 + 0.09 * q) * S), 25, 155, fill=shade(0.7 + 0.08 * q), width=int(13 * k * S))
            else:           # vesicles
                for q in range(9): put(im, ball(r.uniform(12, 30) * k, c), r.uniform(0.15, 0.85) * w, r.uniform(0.22, 0.78) * h)
            a = np.asarray(im.filter(ImageFilter.GaussianBlur(blur * S))).astype(float); a[..., :3] = a[..., :3] * dim + np.array((16, 26, 66)) * (1 - dim); a[..., 3] *= 0.9
            keep('far%d%d' % (j, i), Image.fromarray(a.astype('uint8'), 'RGBA'))


def back(z, name='back', tint=None):
    W, H = 640, 360; y, x = np.mgrid[0:H, 0:W]; u, v = x / W, y / H
    base = np.dstack([14 + 34 * v, 24 + 26 * v + 10 * np.sin(u * 5), 66 + 34 * v + 0 * u])
    base += np.exp(-((u - 0.75) ** 2 / 0.09 + (v - 0.25) ** 2 / 0.12))[..., None] * np.array((38, 26, 52))
    base += np.exp(-((u - 0.2) ** 2 / 0.1 + (v - 0.8) ** 2 / 0.1))[..., None] * np.array((0, 40, 44))
    im = Image.fromarray(base.clip(0, 255).astype('uint8'), 'RGB').resize((1280, 720), Image.BICUBIC).convert('RGBA')
    r = random.Random(2); over = Image.new('RGBA', im.size); g = ImageDraw.Draw(over)
    for _ in range(22):
        a, b = (r.uniform(-100, 1300), r.uniform(0, 720)), r.uniform(-0.5, 0.5)
        g.line((a, (a[0] + 500 * math.cos(b), a[1] + 500 * math.sin(b))), fill=(90, 150, 220, 34), width=r.randint(3, 9))
    im = Image.alpha_composite(im, over.filter(ImageFilter.GaussianBlur(5))).convert('RGB')
    if tint: im = Image.fromarray((np.asarray(im).astype(float) @ np.array(tint).T).clip(0, 255).astype('uint8'), 'RGB')
    k = float(z); im.resize((int(1280 * k), int(720 * k)), Image.LANCZOS).quantize(256, dither=Image.Dither.FLOYDSTEINBERG).save(f'{OUT}/{z}/{name}.png', optimize=True)


def given(made):
    paint.pictures.update(made)


def size(z):
    at = paint.strips(OUT, z); back(z)
    # the Golgi's amber, the proteasome's red, the axon's green
    back(z, 'back1', ((0.7, 0.35, 0.28), (0.1, 0.6, 0.16), (0, 0.1, 0.55)))
    back(z, 'back2', ((0.8, 0.3, 0.3), (0.05, 0.45, 0.05), (0.1, 0.1, 0.6)))
    back(z, 'back3', ((0.6, 0.1, 0.0), (0.1, 0.8, 0.2), (0, 0.3, 0.6)))
    return z, at


if __name__ == '__main__':
    kinesin(); dynein(); track(); things(); dangers(); bursts(); cards(); far()
    with Pool(4, initializer=given, initargs=(paint.pictures,)) as pool: paint.index(OUT, pool.map(size, SIZES))
    print(len(paint.pictures), 'pictures')
