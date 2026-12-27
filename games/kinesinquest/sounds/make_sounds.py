#!/usr/bin/env python3
"""Makes Kinesin Quest's sounds: python3 make_sounds.py   (from any folder)

Every sound is reckoned here from sines, saws and noise (the repository's
shared/arcade/synth.py); none comes from elsewhere. The same script gives the same bytes.
"""
import functools, os, sys
from multiprocessing import Pool

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, '..', '..', '..', 'shared', 'arcade'))
import synth
from synth import BELL, SAW, SOFT, blank, noise, note, tone

write = functools.partial(synth.write, HERE)


def chord(name, secs, notes, step, long, decay, peak, partials=BELL):
    s = blank(secs)
    for i, m in enumerate(notes): tone(s, step * i, long, note(m), vol=0.55, decay=decay, partials=partials)
    write(name, s, peak)


def glide(name, secs, f0, f1, decay, peak, partials=SOFT, hiss=0, seed=1):
    s = blank(secs); tone(s, 0, secs - 0.01, f0, f1, 0.8, decay=decay, partials=partials)
    if hiss: noise(s, 0, secs * 0.6, hiss, 0.5, 0.08, decay=16, seed=seed)
    write(name, s, peak)


def effects():
    glide('jump', 0.22, 260, 620, 9, 0.4); glide('leap', 0.26, 200, 480, 8, 0.45)
    glide('land', 0.12, 150, 70, 26, 0.4, hiss=0.3); glide('bump', 0.12, 210, 130, 24, 0.45, hiss=0.3, seed=2)
    glide('crust', 0.35, 190, 60, 13, 0.6, hiss=1.8, seed=3); glide('shot', 0.16, 980, 420, 18, 0.4, hiss=0.3, seed=4)
    glide('poof', 0.12, 320, 160, 26, 0.35, hiss=0.7, seed=5); glide('dry', 0.1, 150, 140, 24, 0.35, SAW[:3])
    glide('tau', 0.4, 520, 110, 9, 0.55, SAW[:4], 0.8, 6); glide('stomp', 0.26, 420, 120, 12, 0.6, hiss=0.7, seed=7)
    glide('down', 0.35, 640, 90, 9, 0.6, SAW[:4], 0.6, 8); glide('acid', 0.5, 120, 420, 6, 0.4, SAW[:3], 0.7, 9)
    glide('drop', 0.16, 420, 240, 14, 0.45); glide('gone', 0.5, 520, 130, 5, 0.45)
    chord('atp', 0.24, (88, 93), 0.045, 0.18, 14, 0.4); chord('vesicle', 0.5, (81, 85, 88, 93), 0.06, 0.3, 9, 0.5)
    chord('grab', 0.7, (62, 69, 74, 78, 81), 0.05, 0.45, 6, 0.65, SOFT); chord('secret', 1.3, (74, 78, 81, 86, 90), 0.09, 0.9, 3.4, 0.65)
    chord('legs', 0.7, (57, 64, 69, 76, 81), 0.06, 0.4, 7, 0.6, SOFT); glide('short', 0.45, 700, 150, 6, 0.65, SAW[:4], 0.6, 11)
    glide('boost', 0.4, 240, 900, 6, 0.45, SAW[:3], 1.0, 12); chord('looped', 0.7, (74, 81, 86, 93), 0.06, 0.4, 6, 0.6)
    s = blank(1.5); tone(s, 0, 0.75, 300, 820, 0.6, attack=0.05, decay=1.0, partials=SOFT); tone(s, 0.72, 0.75, 820, 300, 0.6, attack=0.03, decay=1.5, partials=SOFT); noise(s, 0, 1.4, 0.4, 0.5, 0.1, decay=1.6, seed=13); write('loop', s, 0.45)
    glide('boing', 0.4, 170, 520, 6, 0.5); glide('snap', 0.14, 1300, 300, 28, 0.5, SAW[:3], 0.9, 14); glide('spit', 0.3, 420, 150, 10, 0.55, SAW[:4], 0.9, 15)
    glide('clang', 0.35, 1250, 1180, 11, 0.45, BELL); glide('bosshit', 0.4, 300, 70, 9, 0.75, SAW[:4], 1.2, 16)
    chord('taxol', 0.9, (76, 79, 83, 88), 0.07, 0.6, 5, 0.55)
    s = blank(1.6); noise(s, 0, 1.5, 1.4, 0.5, 0.05, decay=2.4, seed=17); tone(s, 0, 1.4, 90, 38, 1.0, decay=2.2, partials=SAW[:3]); write('crumble', s, 0.8)
    s = blank(2.2); noise(s, 0, 1.4, 1.6, 0.5, 0.05, decay=3, seed=18); tone(s, 0, 1.2, 220, 40, 1.0, decay=3, partials=SAW[:4])
    for i, m in enumerate((62, 69, 74, 78, 81, 86)): tone(s, 0.7 + 0.08 * i, 1.2, note(m), vol=0.6, decay=3, partials=BELL)
    write('bossdead', s, 0.9)
    chord('check', 0.9, (69, 74, 81), 0.1, 0.6, 5, 0.55); chord('begin', 0.9, (62, 69, 74), 0.09, 0.6, 5, 0.55, SOFT); chord('back', 0.5, (62, 69), 0.1, 0.3, 8, 0.4, SOFT)
    s = blank(0.5); tone(s, 0, 0.45, 220, 900, 0.8, decay=5, partials=SOFT, vib=0.03); tone(s, 0, 0.3, 440, 1500, 0.3, decay=8); write('spring', s, 0.5)
    s = blank(0.6); tone(s, 0, 0.5, 500, 130, 1.0, decay=7, partials=SAW[:4]); noise(s, 0, 0.3, 1.2, 0.5, 0.05, decay=10, seed=10); write('loose', s, 0.75)
    s = blank(1.1)
    for i, m in enumerate((69, 65, 62, 57)): tone(s, 0.13 * i, 0.5, note(m), note(m) * 0.96, 0.7, decay=5, partials=SOFT)
    write('die', s, 0.7)
    s = blank(1.8)
    for i, m in enumerate((62, 60, 57, 50)): tone(s, 0.24 * i, 0.9, note(m), note(m) * 0.97, 0.7, decay=3, partials=SOFT)
    write('over', s, 0.7)
    s = blank(3.0)
    for i, m in enumerate((74, 78, 81, 86, 81, 86, 90)): tone(s, 0.13 * i, 1.6, note(m), vol=0.5, decay=2.2, partials=BELL)
    for m in (50, 57, 62, 66): tone(s, 0.78, 2.1, note(m), vol=0.42, attack=0.04, decay=1.4, partials=SOFT)
    write('won', s, 0.85)
    s = blank(0.2); tone(s, 0, 0.08, 880, vol=0.6, decay=30); tone(s, 0.08, 0.1, 660, vol=0.6, decay=30); write('pause', s, 0.45)
    glide('menu', 0.08, 740, 740, 35, 0.35)


BEAT, BARS = 60 / 126, 8
CHORDS = [(38, (62, 66, 69)), (43, (62, 67, 71)), (45, (61, 64, 69)), (38, (62, 66, 69)), (35, (62, 66, 71)), (43, (62, 67, 71)), (40, (64, 67, 71)), (45, (61, 64, 69))]


def layer(n):
    """eight bars at 126 beats a minute, bright and bouncing; the third layer is for who carries a cargo"""
    s = blank(BEAT * 4 * BARS)
    for b, (root, ch) in enumerate(CHORDS):
        t0 = b * 4 * BEAT
        if n == 1:
            for i in range(4):
                tone(s, t0 + i * BEAT, 0.3, note(root + (0, 7, 12, 7)[i]), vol=0.9, decay=7, partials=SOFT, wrap=True)
                noise(s, t0 + (i + 0.5) * BEAT, 0.06, 0.3, 0.5, decay=50, seed=20 + i, wrap=True, high=True)
        if n == 2:
            for i in range(8):
                if i % 2:
                    for m in ch: tone(s, t0 + i * BEAT / 2, 0.18, note(m), vol=0.35, decay=14, partials=BELL, wrap=True)
            for i in (1, 3): noise(s, t0 + i * BEAT, 0.12, 0.7, 0.5, 0.2, decay=26, seed=40 + i, wrap=True)
        if n == 3:
            for i in range(16): tone(s, t0 + i * BEAT / 4, 0.2, note(ch[(i * 2) % 3] + 12 * (1 + (i % 4 == 3))), vol=0.6 if i % 4 == 0 else 0.35, decay=13, partials=BELL, wrap=True)
    if n == 4:
        for at, m, long in [(0, 74, 1), (1, 78, .5), (1.5, 81, 1.5), (3, 78, 1), (4, 79, 1), (5, 83, .5), (5.5, 86, 1.5), (7, 83, 1), (8, 81, 1.5), (9.5, 76, .5), (10, 73, 1), (11, 76, 1), (12, 78, 2), (14, 74, 1), (15, 76, 1),
                            (16, 78, 1), (17, 83, .5), (17.5, 81, 1.5), (19, 78, 1), (20, 79, 1.5), (21.5, 78, .5), (22, 74, 2), (24, 76, 1), (25, 79, 1), (26, 83, 1), (27, 79, 1), (28, 81, 2), (30, 76, .5), (30.5, 73, 1)]:
            tone(s, at * BEAT, long * BEAT + 0.1, note(m), vol=0.7, attack=0.01, decay=2.6, partials=SAW[:4], wrap=True, vib=0.004)
    write('music%d' % n, s, (0.32, 0.2, 0.13, 0.18)[n - 1])


if __name__ == '__main__':
    with Pool(5) as pool:
        r = pool.apply_async(effects); pool.map(layer, (1, 2, 3, 4)); r.get()
