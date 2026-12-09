# Synthesises the glass sounds (assets/sfx/<key>/60-glass-collect.ogg and
# 61-solve.ogg): struck glass, as a free bar's inharmonic partials (1, 2.76,
# 5.40, 8.93) with a hard click on the attack and fast, high-first decay, so
# it's sharp and bright rather than soft.
#   60-glass-collect  stepping onto the prism: one clear glass "tink" (A6)
#   61-solve          the level solved: a quick rising run of glass notes
#                     (A major; A minor for the minor key) and a shimmer
# Run: python3 tools/sfx/make_glass.py   (needs numpy and ffmpeg)
import os
import subprocess
import tempfile
import wave
import numpy as np

SR = 44100
RATIOS = [1.0, 2.756, 5.404, 8.933]
AMPS = [1.0, 0.55, 0.32, 0.18]
DECAY = [5.0, 9.0, 16.0, 28.0]          # per second; higher partials die first
rng = np.random.default_rng(7)


def glass(freq, length, bright=1.0, detune=0.0):
    t = np.arange(int(SR * length)) / SR
    out = np.zeros_like(t)
    for r, a, d in zip(RATIOS, AMPS, DECAY):
        f = freq * r * (1.0 + detune)
        if f > SR * 0.45:
            continue
        out += a * (bright if r > 1 else 1.0) * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-d * t)
    # the strike: a 3 ms burst of bright noise
    n = int(SR * 0.003)
    click = rng.normal(0, 1, n) * np.linspace(1, 0, n) ** 2
    click = np.diff(np.concatenate([[0], click]))       # high-passed
    out[:n] += click * 0.9
    attack = np.minimum(1.0, t / 0.0015)                   # 1.5 ms: sharp
    return out * attack


def place(buf, sig, at):
    i = int(at * SR)
    end = min(len(buf), i + len(sig))
    buf[i:end] += sig[: end - i]


def stereo(fn, length):
    left = np.zeros(int(SR * length))
    right = np.zeros(int(SR * length))
    fn(left, -0.0015)
    fn(right, 0.0015)
    return left, right


def collect(buf, det):
    place(buf, glass(1760.0, 1.2, 1.0, det), 0.0)            # A6
    place(buf, 0.35 * glass(2637.0, 0.9, 0.8, det), 0.012)   # E7 a hair after: a glassy ring


def solve_notes(minor):
    # A5 C#6 E6 A6 (major) / A5 C6 E6 A6 (minor), then a high E7 shimmer
    third = 1046.5 if minor else 1108.7
    return [880.0, third, 1318.5, 1760.0]


def solve(minor):
    def fn(buf, det):
        for k, f in enumerate(solve_notes(minor)):
            place(buf, (0.7 + 0.1 * k) * glass(f, 1.0, 1.1, det), k * 0.055)
        for k in range(5):   # the shimmer: tiny high glints
            place(buf, 0.16 * glass(2637.0 * (1.0 + 0.5 * (k % 2)), 0.35, 1.2, det), 0.24 + k * 0.045)
    return fn


def write(path, left, right):
    peak = max(np.abs(left).max(), np.abs(right).max())
    g = 0.5 / peak                                     # -6 dBFS peak; sfx.gd's VOLUME trims it
    data = np.stack([left * g, right * g], axis=1)
    pcm = (np.clip(data, -1, 1) * 32767).astype(np.int16)
    tmp = tempfile.NamedTemporaryFile(suffix=".wav", delete=False).name
    with wave.open(tmp, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "6", path], check=True)
    os.remove(tmp)


root = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "sfx")
for key in ("major", "minor"):
    write(os.path.join(root, key, "60-glass-collect.ogg"), *stereo(collect, 1.3))
    write(os.path.join(root, key, "61-solve.ogg"), *stereo(solve(key == "minor"), 1.4))
print("ok")
