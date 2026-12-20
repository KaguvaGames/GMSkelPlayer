"""Makes the demo's four short sounds. python make_sounds.py <project's sounds folder>"""
import math, os, random, struct, sys, wave
random.seed(4)
RATE = 22050


def save(name, seconds, f):
    data = [f(i / RATE) for i in range(int(seconds * RATE))]
    top = max(abs(v) for v in data)
    d = os.path.join(sys.argv[1], name)
    os.makedirs(d, exist_ok=True)
    with wave.open(os.path.join(d, name + ".wav"), "wb") as w:
        w.setnchannels(1), w.setsampwidth(2), w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(v / top * 24000)) for v in data))


low = [0.0]


def noise(amount):
    low[0] += (random.uniform(-1, 1) - low[0]) * amount
    return low[0]


tone = lambda t, a, b, s: math.sin(2 * math.pi * (a * t + (b - a) * t * t / (2 * s)))
save("snd_step", 0.09, lambda t: (tone(t, 150, 60, 0.09) + noise(0.25) * 1.2) * math.exp(-t * 60))
save("snd_jump", 0.2, lambda t: tone(t, 260, 620, 0.2) * math.exp(-t * 12) * min(1, t * 200))
save("snd_shot", 0.16, lambda t: (tone(t, 900, 160, 0.16) + noise(0.7) * 0.6) * math.exp(-t * 24))
save("snd_hit", 0.18, lambda t: (tone(t, 240, 90, 0.18) + noise(0.5)) * math.exp(-t * 22))
