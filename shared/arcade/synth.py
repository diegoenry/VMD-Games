"""What the arcade games' sounds are made of: tones and noise, reckoned with Python's standard
library alone. The same calls give the same bytes. Used by each game's sounds/make_sounds.py.
"""
import math, os, random, struct, wave

RATE = 24000
TAU = 2 * math.pi


def write(folder, name, data, peak):
    """a sound as a WAV file, its loudest place at peak (0 to 1)"""
    top = max(1e-9, max(abs(x) for x in data))
    k = peak * 32767 / top
    with wave.open(os.path.join(folder, name + '.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(struct.pack('<%dh' % len(data), *(int(round(x * k)) for x in data)))


def blank(secs):
    return [0.0] * int(secs * RATE)


def note(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


def tone(out, at, secs, f0, f1=None, vol=1.0, attack=0.004, decay=4.0, partials=((1, 1.0),), wrap=False, vib=0.0):
    """a tone gliding from f0 to f1, dying away; wrap: past the end it goes on at the start"""
    f1 = f1 or f0
    n, start, size, phase = int(secs * RATE), int(at * RATE), len(out), 0.0
    for i in range(n):
        t = i / RATE
        u = i / n
        phase += TAU * (f0 + (f1 - f0) * u) * (1 + vib * math.sin(TAU * 5.5 * t)) / RATE
        env = min(1.0, t / attack) * math.exp(-decay * t) * min(1.0, (n - i) / (0.004 * RATE))
        s = 0.0
        for k, a in partials:
            s += a * math.sin(k * phase)
        j = start + i
        if j >= size:
            if not wrap:
                break
            j %= size
        out[j] += vol * env * s


def noise(out, at, secs, vol=1.0, low=0.2, low1=None, decay=8.0, attack=0.002, seed=1, wrap=False, high=False):
    """noise through a soft filter whose opening goes from low to low1 (0 closed, 1 open)"""
    r = random.Random(seed)
    low1 = low if low1 is None else low1
    n, start, size, y = int(secs * RATE), int(at * RATE), len(out), 0.0
    for i in range(n):
        t = i / RATE
        k = low + (low1 - low) * i / n
        x = r.uniform(-1, 1)
        y += k * (x - y)
        env = min(1.0, t / attack) * math.exp(-decay * t) * min(1.0, (n - i) / (0.004 * RATE))
        j = start + i
        if j >= size:
            if not wrap:
                break
            j %= size
        out[j] += vol * env * ((x - y) if high else y)


BELL = ((1, 1.0), (2, 0.35), (3, 0.18), (4.2, 0.08))
SOFT = ((1, 1.0), (2, 0.25), (3, 0.08))
SAW = tuple((k, 1.0 / k) for k in range(1, 8))
