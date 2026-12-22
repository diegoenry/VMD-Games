#!/usr/bin/env python3
"""Makes Drug Invaders' sounds: python3 make_sounds.py   (from any folder)

Every sound is reckoned here from sines, saws and noise (the repository's
shared/arcade/synth.py); none comes from elsewhere. The same script gives the same bytes.
Only Python's standard library is needed.
"""
import functools, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, '..', '..', '..', 'shared', 'arcade'))
import synth
from synth import BELL, SAW, SOFT, blank, noise, note, tone

write = functools.partial(synth.write, HERE)


def chord(name, secs, notes, step, long, decay, peak, partials=BELL):
    s = blank(secs)
    for i, m in enumerate(notes):
        tone(s, step * i, long, note(m), vol=0.55, decay=decay, partials=partials)
    write(name, s, peak)


def effects():
    s = blank(0.12); tone(s, 0, 0.11, 1250, 520, 0.7, decay=22, partials=SOFT); noise(s, 0, 0.04, 0.4, 0.7, 0.2, decay=50, seed=1); write('fire', s, 0.4)
    s = blank(0.4); tone(s, 0, 0.3, note(76), note(88), 0.6, decay=12, partials=BELL); tone(s, 0.02, 0.2, 190, 60, 0.9, decay=16, partials=SOFT); noise(s, 0, 0.22, 0.9, 0.5, 0.08, decay=16, seed=2); write('kill', s, 0.7)
    s = blank(0.16); tone(s, 0, 0.14, 300, 170, 0.8, decay=18, partials=SOFT); tone(s, 0, 0.1, 317, 180, 0.4, decay=22, partials=SAW[:3]); write('wrong', s, 0.5)
    s = blank(0.1); tone(s, 0, 0.09, 620, 980, 0.8, decay=26, partials=SOFT); write('pop', s, 0.4)
    s = blank(0.22); tone(s, 0, 0.2, note(96), vol=0.6, decay=16, partials=BELL); noise(s, 0, 0.12, 0.4, 0.2, 0.7, decay=20, seed=3); write('graze', s, 0.4)
    s = blank(0.7); tone(s, 0, 0.6, 150, 36, 1.3, decay=7, partials=SOFT); noise(s, 0, 0.45, 1.8, 0.5, 0.04, decay=9, seed=4); tone(s, 0, 0.25, 260, 80, 0.6, decay=12, partials=SAW); write('hit', s, 0.9)
    s = blank(0.35); noise(s, 0, 0.32, 1.5, 0.08, 0.55, decay=8, attack=0.03, seed=5); tone(s, 0, 0.25, 240, 620, 0.4, attack=0.02, decay=10, partials=SOFT); write('dash', s, 0.55)
    s = blank(1.6); tone(s, 0, 1.4, 90, 30, 1.4, decay=3, partials=SOFT); noise(s, 0, 1.3, 2.2, 0.7, 0.03, decay=3.2, seed=6)
    for i, m in enumerate((62, 69, 74, 81)): tone(s, 0.03 * i, 1.2, note(m), note(m + 12), 0.4, decay=3, partials=BELL)
    write('blast', s, 0.9)
    chord('full', 0.8, (74, 78, 81, 86), 0.07, 0.5, 7, 0.55)
    s = blank(0.5); tone(s, 0, 0.45, 180, 720, 0.7, attack=0.1, decay=1.2, partials=SAW[:4], vib=0.02); write('charge', s, 0.45)
    s = blank(0.7); tone(s, 0, 0.62, 98, 92, 0.9, attack=0.01, decay=2.5, partials=SAW); tone(s, 0, 0.62, 394, 368, 0.4, attack=0.01, decay=3, partials=SAW[:4]); noise(s, 0, 0.5, 0.8, 0.3, 0.1, decay=5, seed=7); write('beam', s, 0.6)
    s = blank(0.7); tone(s, 0, 0.65, 900, 210, 0.7, attack=0.03, decay=2.5, partials=SOFT, vib=0.01); write('dive', s, 0.45)
    s = blank(0.35); tone(s, 0, 0.14, note(67), vol=0.7, decay=12, partials=BELL); tone(s, 0.12, 0.2, note(67), vol=0.7, decay=12, partials=BELL); write('twin', s, 0.5)
    s = blank(0.9); tone(s, 0, 0.85, 440, 165, 0.8, attack=0.02, decay=2.8, partials=SOFT, vib=0.02); write('slow', s, 0.55)
    chord('capsule', 0.6, (81, 86), 0.12, 0.4, 7, 0.5)
    chord('took', 0.8, (74, 81, 86, 90), 0.06, 0.5, 6, 0.6)
    s = blank(0.5)
    for i in range(2): tone(s, 0.17 * i, 0.15, 466, 466, 0.8, decay=9, partials=SAW[:4])
    write('announce', s, 0.5)
    s = blank(1.5)
    for k, f in enumerate((110, 116.5, 155.6)): tone(s, 0, 1.4, f, f * 1.5, 0.6, attack=0.05, decay=1.6, partials=SAW, vib=0.02 + 0.01 * k)
    noise(s, 0, 1.2, 1.2, 0.05, 0.4, decay=2, attack=0.3, seed=8); write('mutate', s, 0.8)
    s = blank(2.6)
    for i in range(6): noise(s, 0.16 * i, 0.6, 1.5, 0.6, 0.04, decay=6, seed=10 + i); tone(s, 0.16 * i, 0.5, 140 - 12 * i, 40, 0.9, decay=7, partials=SOFT)
    for i, m in enumerate((62, 69, 74, 78, 81, 86)): tone(s, 0.9 + 0.07 * i, 1.3, note(m), vol=0.5, decay=2.4, partials=BELL)
    write('bossdown', s, 0.95)
    chord('row', 0.5, (81, 88), 0.06, 0.35, 9, 0.45)
    chord('begin', 1.0, (62, 69, 74), 0.09, 0.7, 5, 0.6, SOFT)
    s = blank(0.2); tone(s, 0, 0.08, 880, vol=0.6, decay=30); tone(s, 0.08, 0.1, 660, vol=0.6, decay=30); write('pause', s, 0.45)
    s = blank(0.08); tone(s, 0, 0.07, 740, vol=0.6, decay=35, partials=SOFT); write('menu', s, 0.35)
    s = blank(0.25); tone(s, 0, 0.07, 520, vol=0.7, decay=30, partials=SOFT); tone(s, 0.06, 0.18, 1040, vol=0.6, decay=16, partials=BELL); write('load', s, 0.5)
    chord('clear', 1.6, (69, 74, 78, 81), 0.1, 1.1, 3, 0.7)
    s = blank(1.6)
    for i, m in enumerate((62, 60, 57, 50)): tone(s, 0.22 * i, 0.8, note(m), note(m) * 0.97, 0.7, decay=3.2, partials=SOFT)
    write('lose', s, 0.7)
    s = blank(3.2)
    for i, m in enumerate((74, 78, 81, 86, 90, 93)): tone(s, 0.12 * i, 2.0, note(m), vol=0.5, decay=1.9, partials=BELL)
    for m in (50, 57, 62, 66): tone(s, 0.72, 2.3, note(m), vol=0.42, attack=0.04, decay=1.2, partials=SOFT)
    write('win', s, 0.85)


def music():
    """eight bars at 132 beats a minute, 14.5 s; what rings past the end rings on at the start"""
    beat, bars = 60 / 132, 8
    chords = [(38, (57, 62, 65)), (38, (57, 62, 65)), (34, (58, 62, 65)), (36, (55, 60, 64)),
              (38, (57, 62, 65)), (41, (57, 60, 65)), (43, (58, 62, 67)), (45, (57, 61, 64))]
    drums, bass, arp, lead = (blank(beat * 4 * bars) for _ in range(4))
    for b, (root, ch) in enumerate(chords):
        t0 = b * 4 * beat
        # 1: a kick on every beat, brushes between, a soft chord
        for i in range(4):
            tone(drums, t0 + i * beat, 0.22, 130, 42, 1.0, decay=15, wrap=True)
            noise(drums, t0 + (i + 0.5) * beat, 0.07, 0.35, 0.5, decay=50, seed=20 + i, wrap=True, high=True)
        for m in ch: tone(drums, t0, 4 * beat, note(m), vol=0.12, attack=0.2, decay=0.6, partials=SOFT, wrap=True)
        # 2: a bass that gallops, a snare
        for i in range(16):
            if i % 4 == 0: continue
            tone(bass, t0 + i * beat / 4, 0.2, note(root + (12 if i % 4 == 2 else 0)), vol=0.8, decay=10, partials=SAW[:4], wrap=True)
        for i in (1, 3): noise(bass, t0 + i * beat, 0.16, 0.8, 0.5, 0.2, decay=22, seed=40 + i, wrap=True)
        # 3: broken chords, high
        steps = [ch[0], ch[1], ch[2], ch[0] + 12, ch[2], ch[1], ch[2], ch[0] + 12]
        for i in range(16): tone(arp, t0 + i * beat / 4, 0.25, note(steps[i % 8] + 12), vol=0.6 if i % 4 == 0 else 0.35, decay=12, partials=BELL, wrap=True)
    # 4: the tune
    for at, m, n in [(0, 74, 1.5), (1.5, 77, .5), (2, 81, 2), (4, 79, 1.5), (5.5, 77, .5), (6, 74, 2), (8, 77, 1.5), (9.5, 74, .5), (10, 70, 2), (12, 72, 1), (13, 76, 1), (14, 79, 2),
                     (16, 81, 1.5), (17.5, 77, .5), (18, 74, 2), (20, 84, 1.5), (21.5, 81, .5), (22, 77, 2), (24, 82, 1), (25, 81, 1), (26, 79, 1), (27, 77, 1), (28, 76, 2), (30, 73, 1), (31, 76, 1)]:
        tone(lead, at * beat, n * beat + 0.15, note(m), vol=0.7, attack=0.01, decay=2.2, partials=SAW[:4], wrap=True, vib=0.005)
    # (together they stay under the top)
    for i, (data, peak) in enumerate(((drums, 0.34), (bass, 0.24), (arp, 0.12), (lead, 0.2))): write('music%d' % (i + 1), data, peak)


if __name__ == '__main__':
    effects()
    music()
