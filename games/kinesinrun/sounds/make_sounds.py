#!/usr/bin/env python3
"""Makes Kinesin Run's sounds: python3 make_sounds.py   (from any folder)

Every sound is reckoned here from sines, saws and noise (the repository's
shared/arcade/synth.py); none comes from elsewhere. The same script gives the same bytes.
Only Python's standard library is needed.
"""
import functools, os, random, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, '..', '..', '..', 'shared', 'arcade'))
import synth
from synth import BELL, SAW, SOFT, blank, noise, note, tone

write = functools.partial(synth.write, HERE)


def effects():
    for i, f in enumerate((1900, 1650)):
        s = blank(0.05); tone(s, 0, 0.045, f, f * 0.7, decay=70); noise(s, 0, 0.02, 0.4, 0.6, decay=160, seed=i + 1); write('step%d' % i, s, 0.5)
    s = blank(0.32); tone(s, 0, 0.3, 260, 620, 0.8, decay=9, partials=SOFT); noise(s, 0, 0.28, 1.2, 0.05, 0.4, decay=9, attack=0.03, seed=3); write('jump', s, 0.7)
    s = blank(0.9); tone(s, 0, 0.8, 130, 780, 0.9, decay=3.5, partials=SAW); noise(s, 0, 0.8, 1.6, 0.02, 0.6, decay=3, attack=0.08, seed=4); write('mega', s, 0.8)
    s = blank(0.3); tone(s, 0, 0.26, 120, 46, 1.2, decay=13, partials=SOFT); noise(s, 0, 0.12, 0.8, 0.12, decay=30, seed=5); write('land', s, 0.85)
    # a streak climbs a pentatonic scale
    for i, m in enumerate((69, 72, 74, 76, 79, 81, 84, 88)):
        s = blank(0.42); tone(s, 0, 0.4, note(m), vol=0.8, decay=9, partials=BELL); tone(s, 0.055, 0.36, note(m + 7), vol=0.55, decay=10, partials=BELL); write('pickup%d' % (i + 1), s, 0.6)
    s = blank(0.55); noise(s, 0, 0.5, 2.0, 0.5, 0.05, decay=9, seed=6); tone(s, 0, 0.4, 190, 50, 1.2, decay=8, partials=SAW); tone(s, 0, 0.2, 233, 90, 0.6, decay=14, partials=SAW); write('hit', s, 0.9)
    s = blank(0.8)
    r = random.Random(7)
    for i in range(16):
        tone(s, 0.018 * i * r.uniform(0.5, 1.5), 0.4, r.uniform(2100, 5200), vol=r.uniform(0.2, 0.6), decay=r.uniform(9, 18))
    noise(s, 0, 0.2, 0.9, 0.5, decay=22, seed=8, high=True); write('glass', s, 0.7)
    s = blank(0.6); noise(s, 0, 0.5, 1.8, 0.7, 0.08, decay=8, seed=9); tone(s, 0, 0.35, 320, 60, 0.9, decay=9, partials=SAW)
    for i in range(6):
        noise(s, 0.05 + 0.05 * i, 0.05, 0.9, 0.6, decay=60, seed=20 + i)
    write('smash', s, 0.85)
    s = blank(1.2); tone(s, 0, 1.1, 90, 420, 0.7, attack=0.05, decay=2.2, partials=SAW); tone(s, 0, 1.1, 91.5, 426, 0.7, attack=0.05, decay=2.2, partials=SAW); noise(s, 0, 1.1, 1.4, 0.03, 0.5, decay=2.4, attack=0.06, seed=10); write('boost', s, 0.75)
    s = blank(1.3)
    for i, m in enumerate((69, 76, 81, 88)):
        tone(s, 0.07 * i, 1.0, note(m), vol=0.6, decay=4, partials=BELL)
    write('gate', s, 0.65)
    s = blank(0.9)
    for i in range(2):
        tone(s, 0.4 * i, 0.32, 392, 370, 0.8, decay=5, partials=SAW)
    write('last', s, 0.6)
    s = blank(2.6)
    for i, m in enumerate((69, 73, 76, 81, 85, 88)):
        tone(s, 0.11 * i, 1.8, note(m), vol=0.6, decay=2.2, partials=BELL)
    for m in (57, 64, 69):
        tone(s, 0.66, 1.9, note(m), vol=0.5, attack=0.02, decay=1.6, partials=SOFT)
    write('win', s, 0.8)
    s = blank(1.5)
    for i, m in enumerate((64, 60, 57, 52)):
        tone(s, 0.2 * i, 0.8, note(m), note(m) * 0.98, 0.7, decay=3.5, partials=SOFT)
    write('lose', s, 0.7)
    s = blank(0.2); tone(s, 0, 0.08, 880, vol=0.6, decay=30); tone(s, 0.08, 0.1, 660, vol=0.6, decay=30); write('pause', s, 0.45)


def music():
    """eight bars at 120 to the minute, 16 s; what rings past the end rings on at the start"""
    beat, bars = 0.5, 8
    chords = [(57, (57, 60, 64)), (53, (57, 60, 65)), (48, (55, 60, 64)), (55, (55, 59, 62))] * 2
    low, drums, arp, lead = (blank(beat * 4 * bars) for _ in range(4))
    for b, (root, chord) in enumerate(chords):
        t0 = b * 4 * beat
        # 1: a bass that pulses, and a soft chord behind it
        for i in range(8):
            tone(low, t0 + i * beat / 2, 0.24, note(root - 24 + (12 if i % 4 == 3 else 0)), vol=0.75, decay=7, partials=SAW[:4], wrap=True)
        for m in chord:
            tone(low, t0, 2.2, note(m), vol=0.13, attack=0.35, decay=0.6, partials=SOFT, wrap=True, vib=0.002)
        # 2: drums
        for i in range(4):
            tone(drums, t0 + i * beat, 0.22, 130, 42, 1.0, decay=14, wrap=True)
            noise(drums, t0 + (i + 0.5) * beat, 0.06, 0.45, 0.4, decay=60, seed=30 + i, wrap=True, high=True)
            if i % 2:
                noise(drums, t0 + i * beat, 0.18, 0.7, 0.5, decay=20, seed=40 + i, wrap=True)
        for i in range(16):
            noise(drums, t0 + i * beat / 4, 0.03, 0.16, 0.4, decay=110, seed=50 + i % 4, wrap=True, high=True)
        # 3: an arpeggio in sixteenths
        run = [chord[0], chord[1], chord[2], chord[0] + 12, chord[2], chord[1]]
        for i in range(16):
            tone(arp, t0 + i * beat / 4, 0.3, note(run[i % 6] + 12), vol=0.5 if i % 4 else 0.7, decay=11, partials=BELL, wrap=True)
    # 4: a tune over it
    tune = [(0, 76, 1.5), (1.5, 74, .5), (2, 72, 1), (3, 69, 1), (4, 72, 1.5), (5.5, 74, .5), (6, 76, 2), (8, 79, 1.5), (9.5, 76, .5), (10, 74, 1), (11, 72, 1),
            (12, 74, 2), (14, 71, 2), (16, 81, 1.5), (17.5, 79, .5), (18, 76, 1), (19, 72, 1), (20, 77, 1.5), (21.5, 76, .5), (22, 72, 2), (24, 76, 1), (25, 79, 1),
            (26, 84, 2), (28, 83, 1), (29, 79, 1), (30, 74, 2)]
    for at, m, n in tune:
        tone(lead, at * beat, n * beat + 0.25, note(m), vol=0.7, attack=0.02, decay=1.8, partials=SOFT, wrap=True, vib=0.004)
    # (together they stay under the top)
    for i, (data, peak) in enumerate(((low, 0.30), (drums, 0.26), (arp, 0.16), (lead, 0.20))):
        write('music%d' % (i + 1), data, peak)


if __name__ == '__main__':
    effects()
    music()
