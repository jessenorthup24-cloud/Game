"""Synthesizes the small set of cartoon sounds for on-foot action (foam blasters, axe, zombies)
into assets/audio/action/*.ogg. Plain numpy + scipy; run from the repo root. Deterministic."""
import numpy as np, subprocess, os, tempfile
from scipy.signal import butter, sosfilt
from scipy.io import wavfile
SR = 44100
rng = np.random.default_rng(7)
OUT = "assets/audio/action"

def t(d): return np.arange(int(SR * d)) / SR
def env(n, a=0.005, r=0.1, curve=4.0):
    x = np.linspace(0, 1, n); e = np.minimum(1, x * len(x) / SR / max(a, 1e-4))
    return e * np.exp(-curve * x) if r is None else e * (1 - x) ** curve
def bp(x, lo, hi, o=2): return sosfilt(butter(o, [lo, hi], 'band', fs=SR, output='sos'), x)
def lp(x, f, o=2): return sosfilt(butter(o, f, 'low', fs=SR, output='sos'), x)
def hp(x, f, o=2): return sosfilt(butter(o, f, 'high', fs=SR, output='sos'), x)
def sweep(f0, f1, d, kind='sine'):
    tt = t(d); f = f0 * (f1 / f0) ** (tt / d); ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) if kind == 'sine' else 2 * ((ph / (2 * np.pi)) % 1) - 1
def noise(d): return rng.standard_normal(int(SR * d))
def save(name, x, gain=0.9):
    x = x / (np.max(np.abs(x)) + 1e-9) * gain
    fd, wav = tempfile.mkstemp(suffix=".wav"); os.close(fd)
    wavfile.write(wav, SR, (x * 32767).astype(np.int16))
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "4", f"{OUT}/{name}.ogg"], check=True)
    os.remove(wav)

def mix(*parts):
    n = max(len(p) for p in parts); y = np.zeros(n)
    for p in parts: y[:len(p)] += p
    return y

# foam dart "thwip"
d = 0.14
save("dart_pew", mix(bp(noise(d), 900, 4500) * env(int(SR * d), 0.002, None, 18) * 0.8,
                     sweep(1500, 380, d) * env(int(SR * d), 0.002, None, 10) * 0.6))
# chunky foam cannon
d = 0.45
save("dart_boom", mix(sweep(160, 45, d) * env(int(SR * d), 0.003, None, 6),
                      lp(noise(d), 1200) * env(int(SR * d), 0.002, None, 9) * 0.9))
# dart hits: soft squishy pop
d = 0.11
save("dart_hit", mix(sweep(520, 160, d) * env(int(SR * d), 0.001, None, 14),
                     bp(noise(d), 300, 2500) * env(int(SR * d), 0.001, None, 25) * 0.5))
# axe into wood: thunk with a woody ring
d = 0.22
s = mix(np.sin(2 * np.pi * 190 * t(d)) * env(int(SR * d), 0.001, None, 16),
        np.sin(2 * np.pi * 540 * t(d)) * env(int(SR * d), 0.001, None, 26) * 0.6,
        bp(noise(0.03), 1500, 6000) * 0.7)
save("axe_chop", s)
# tree creaks over and lands
cr = sweep(95, 70, 0.7, 'saw') * (1 + 0.5 * np.sin(2 * np.pi * 9 * t(0.7))) * env(int(SR * 0.7), 0.1, 0.1, 0.6)
cr = bp(cr, 200, 1800) * 0.5
thud = mix(sweep(90, 38, 0.6) * env(int(SR * 0.6), 0.002, None, 6), lp(noise(0.6), 600) * env(int(SR * 0.6), 0.002, None, 8) * 0.8,
           bp(noise(0.5), 1500, 5000) * env(int(SR * 0.5), 0.004, None, 10) * 0.25)   # leaves rustle
save("tree_fall", np.concatenate([cr, thud]))
# zombie "uuuhhh" (cartoon): buzzy voice through two formants, wobbling pitch
for i, (f0, dur) in enumerate([(105, 0.9), (88, 1.1), (125, 0.75)]):
    tt = t(dur); f = f0 * (1 + 0.06 * np.sin(2 * np.pi * 5.5 * tt)) * (1 - 0.12 * tt / dur)
    ph = 2 * np.pi * np.cumsum(f) / SR; v = 2 * ((ph / (2 * np.pi)) % 1) - 1
    v = bp(v, 380, 760) * 1.0 + bp(v, 900, 1500) * 0.45
    e = np.minimum(1, tt / 0.12) * np.minimum(1, (dur - tt) / 0.3)
    save(f"zombie_groan_{i + 1}", v * e, 0.7)
# zombie goes poof (smoke + sparkle)
d = 0.6
save("zombie_poof", mix(lp(noise(d), 2500) * env(int(SR * d), 0.01, None, 5) * 0.8,
                        sweep(900, 2600, 0.35) * env(int(SR * 0.35), 0.005, None, 6) * 0.35))
# zombie climbs out of the ground
d = 0.9
save("zombie_rise", lp(noise(d), 400) * (0.5 + 0.5 * np.sin(2 * np.pi * 11 * t(d))) * env(int(SR * d), 0.15, 0.1, 1.2))
# squeaky plush toy (two little squeezes)
sq = []
for f0, d in [(1250, 0.12), (1500, 0.16)]:
    tt = t(d); f = f0 * (1 + 0.25 * np.sin(np.pi * tt / d)) * (1 + 0.03 * np.sin(2 * np.pi * 38 * tt))
    ph = 2 * np.pi * np.cumsum(f) / SR
    v = (np.sin(ph) + 0.35 * np.sin(2 * ph) + 0.2 * np.sign(np.sin(ph))) * np.sin(np.pi * tt / d) ** 0.6
    sq.append(v); sq.append(np.zeros(int(SR * 0.05)))
save("plush_squeak", bp(np.concatenate(sq), 500, 6000), 0.6)
# bush / hedge smashed: leafy rustle with a twig snap
d = 0.55
save("bush_rustle", mix(bp(noise(d), 1500, 7000) * env(int(SR * d), 0.01, None, 5) * 0.8,
                        bp(noise(0.04), 800, 3000) * 0.7))
# wooden fence / post snapping
d = 0.35
save("wood_snap", mix(np.sin(2 * np.pi * 260 * t(d)) * env(int(SR * d), 0.001, None, 18),
                      bp(noise(d), 900, 4500) * env(int(SR * d), 0.001, None, 10) * 0.9,
                      np.sin(2 * np.pi * 130 * t(d)) * env(int(SR * d), 0.002, None, 9) * 0.6))
print("ok")
