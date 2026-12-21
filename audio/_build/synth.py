"""Agent C: procedural music loops + UI sounds for Sunnyside. python3 -I audio/_build/synth.py [music|ui|all]
Writes OGG files into assets/audio/music and assets/audio/ui (ffmpeg libvorbis)."""
import numpy as np, os, sys, subprocess
from scipy.signal import lfilter, butter, sosfilt
SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
rng = np.random.default_rng(7)

def mtof(m): return 440.0 * 2 ** ((m - 69) / 12.0)
def env_adsr(n, a, d, s, r, sus_len):
    a, d, r = int(a*SR), int(d*SR), int(r*SR); sl = max(0, int(sus_len*SR))
    e = np.concatenate([np.linspace(0,1,max(a,1)), np.linspace(1,s,max(d,1)), np.full(sl, s), np.linspace(s,0,max(r,1))])
    return e[:n] if len(e) >= n else np.pad(e, (0, n-len(e)))
def lp(x, fc, order=2):
    return sosfilt(butter(order, fc/(SR/2), 'low', output='sos'), x, axis=0)
def hp(x, fc, order=2):
    return sosfilt(butter(order, fc/(SR/2), 'high', output='sos'), x, axis=0)
def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo/(SR/2), hi/(SR/2)], 'band', output='sos'), x, axis=0)

# ---------------- instruments ----------------
def epiano(f, dur, vel=0.5):
    n = int((dur + 1.6) * SR); t = np.arange(n) / SR
    idx = 1.6 * np.exp(-t * 6.0) * vel + 0.15
    mod = np.sin(2*np.pi*f*t) * idx
    car = np.sin(2*np.pi*f*t + mod)
    tine = 0.18 * np.sin(2*np.pi*f*7.0*t) * np.exp(-t*18)
    body = 0.25 * np.sin(2*np.pi*f*2*t) * np.exp(-t*3.0)
    e = np.exp(-t * 1.1) * np.minimum(1, t*400)
    rel = np.ones(n); k = int(dur*SR)
    if k < n: rel[k:] = np.exp(-np.arange(n-k)/SR * 7)
    return (car*0.8 + body + tine) * e * rel * vel

def bass(f, dur, vel=0.6):
    n = int((dur + 0.3) * SR); t = np.arange(n) / SR
    x = np.sin(2*np.pi*f*t) + 0.25*np.sin(2*np.pi*2*f*t) + 0.08*np.sin(2*np.pi*3*f*t)
    e = np.minimum(1, t*200) * np.exp(-t*1.4)
    k = int(dur*SR); rel = np.ones(n)
    if k < n: rel[k:] = np.exp(-np.arange(n-k)/SR*25)
    return x * e * rel * vel

def pluck(f, dur, vel=0.5, bright=0.5):
    """Karplus-Strong, block-vectorised."""
    N = int(SR / f); n = int((dur + 1.0) * SR)
    y = np.zeros(n + N + 1)
    burst = rng.uniform(-1, 1, N); burst = lfilter([bright, 1-bright], [1], burst)
    y[:N] = burst
    decay = 0.996
    i = N
    while i < n:
        j = min(i + N, n)
        seg = y[i-N:j-N]; seg1 = y[i-N-1:j-N-1] if i-N-1 >= 0 else np.concatenate([[0], y[i-N:j-N-1]])
        y[i:j] = decay * 0.5 * (seg + seg1)
        i = j
    y = y[:n]; t = np.arange(n)/SR
    k = int(dur*SR); rel = np.ones(n)
    if k < n: rel[k:] = np.exp(-np.arange(n-k)/SR*6)
    return lp(y * rel * vel, 5000)

def bell(f, dur=1.2, vel=0.4):
    n = int(dur*SR); t = np.arange(n)/SR
    x = np.sin(2*np.pi*f*t) + 0.35*np.sin(2*np.pi*f*2.76*t)*np.exp(-t*6) + 0.2*np.sin(2*np.pi*f*5.4*t)*np.exp(-t*12)
    return x * np.exp(-t*4.0) * np.minimum(1, t*800) * vel

def kick(vel=0.6):
    n = int(0.35*SR); t = np.arange(n)/SR
    f = 50 + 60*np.exp(-t*30)
    ph = 2*np.pi*np.cumsum(f)/SR
    return np.sin(ph) * np.exp(-t*12) * vel

def brush(vel=0.3, length=0.25):
    n = int(length*SR); t = np.arange(n)/SR
    x = bp(rng.uniform(-1,1,n), 1500, 7000)
    e = np.minimum(1, t/0.03) * np.exp(-t*14)
    return x * e * vel

def hat(vel=0.12):
    n = int(0.08*SR); t = np.arange(n)/SR
    return hp(rng.uniform(-1,1,n), 7000) * np.exp(-t*60) * vel

def shaker(vel=0.1):
    n = int(0.12*SR); t = np.arange(n)/SR
    return bp(rng.uniform(-1,1,n), 4000, 10000) * np.sin(np.pi*t/t[-1])**2 * vel

def add(buf, x, at, pan=0.0):
    i = int(at*SR)
    if i >= len(buf): return
    x = x[:len(buf)-i]
    l = np.cos((pan+1)*np.pi/4); r = np.sin((pan+1)*np.pi/4)
    buf[i:i+len(x), 0] += x * l * 1.414; buf[i:i+len(x), 1] += x * r * 1.414

def reverb(x, wet=0.25, size=1.0):
    out = np.zeros_like(x)
    combs = [1557, 1617, 1491, 1422, 1277, 1356, 1188, 1116]
    for ch in range(2):
        s = x[:, ch]; acc = np.zeros(len(s))
        for k, c in enumerate(combs):
            D = int((c + (23 if ch else 0)) * size)
            a = np.zeros(D+1); a[0] = 1; a[D] = -0.84
            acc += lfilter([1], a, lp(s, 4500, 1))
        acc /= len(combs)
        for D in [556, 441, 341, 225]:
            g = 0.5; b = np.zeros(D+1); b[0] = -g; b[D] = 1; a = np.zeros(D+1); a[0] = 1; a[D] = -g
            acc = lfilter(b, a, acc)
        out[:, ch] = acc
    return x * (1-wet) + out * wet

def wow_flutter(x, L, depth_ms=1.6):
    n = len(x); t = np.arange(n)
    cycles = max(1, round(L / SR / 2.5))
    d = depth_ms/1000*SR * (0.7*np.sin(2*np.pi*cycles*t/n) + 0.3*np.sin(2*np.pi*cycles*7*t/n))
    idx = (t + d) % n
    out = np.zeros_like(x)
    xp = np.arange(n+1)
    for ch in range(2):
        s = np.append(x[:, ch], x[0, ch])
        out[:, ch] = np.interp(idx, xp, s)
    return out

def vinyl(n, level=0.006):
    noise = lp(rng.normal(0, 1, (n, 2)), 3000) * level
    crack = np.zeros((n, 2))
    for _ in range(int(n/SR*3)):
        i = rng.integers(0, n-50); a = rng.uniform(0.02, 0.08)
        crack[i:i+30, :] += (rng.uniform(-1, 1, (30, 1)) * a * np.exp(-np.arange(30)/6)[:, None])
    return noise + lp(crack, 6000)

# ---------------- songs ----------------
def chord_notes(root, kind):
    iv = {"maj7": [0,4,7,11], "m7": [0,3,7,10], "7": [0,4,7,10], "6": [0,4,7,9], "m9": [0,3,7,10,14],
          "maj9": [0,4,7,11,14], "sus": [0,5,7,10], "add9": [0,4,7,14]}[kind]
    return [root + i for i in iv]

def voicing(notes, center=62):
    out = []
    for m in notes[1:]:
        while m < center-5: m += 12
        while m > center+7: m -= 12
        out.append(m)
    return sorted(out)

def song(name, bpm, prog, bars, style, seed, vel=1.0):
    global rng
    rng = np.random.default_rng(seed)
    beat = 60/bpm; bar = beat*4
    L = int(round(bars*bar*SR)); tail = 6*SR
    buf = np.zeros((L+tail, 2))
    scale_pc = None
    swing = 0.06*beat
    for b in range(bars):
        root, kind = prog[b % len(prog)]
        t0 = b*bar
        notes = chord_notes(root, kind); vo = voicing(notes, 64 if style != "guitar" else 60)
        # bass
        bnote = root
        while bnote > 45: bnote -= 12
        while bnote < 33: bnote += 12
        add(buf, bass(mtof(bnote), beat*1.7, 0.42*vel), t0, -0.05)
        add(buf, bass(mtof(bnote + (7 if b % 2 else 12)), beat*0.8, 0.3*vel), t0 + beat*2.5 + swing, -0.05)
        if style == "epiano":
            add(buf, sum_pad([epiano(mtof(m), beat*1.6, 0.17) for m in vo]), t0 + 0.012, 0.1)
            add(buf, sum_pad([epiano(mtof(m), beat*1.2, 0.12) for m in vo[1:]]), t0 + beat*2.5 + swing, 0.15)
        elif style == "mellow":
            add(buf, sum_pad([epiano(mtof(m), bar*0.95, 0.15) for m in vo]), t0 + 0.02, 0.0)
            if b % 2 == 1:
                add(buf, sum_pad([epiano(mtof(m+12), beat, 0.06) for m in vo[:2]]), t0 + beat*3 + swing, 0.3)
        else:  # guitar arpeggio
            pattern = [0, 2, 1, 3, 2, 1, 3, 2]
            gv = [voicing(notes, 57)[0] - 12 + 12] + voicing(notes, 62)
            for k, p in enumerate(pattern):
                m = gv[p % len(gv)]
                add(buf, pluck(mtof(m), beat*0.9, 0.22 if k % 2 == 0 else 0.16, 0.45), t0 + k*beat/2 + (swing if k % 2 else 0), -0.25 + 0.1*(p))
        # melody: sparse pentatonic phrases on even bar pairs
        if (b // 2) % 2 == 1 and b < bars - 1:
            pent = [0, 2, 4, 7, 9]
            key = prog[0][0] % 12
            phrase_t = [0.5, 1.5, 2.0, 3.0] if b % 2 == 0 else [0.0, 1.0, 2.5]
            for pt in phrase_t:
                if rng.random() < 0.8:
                    deg = pent[rng.integers(0, 5)]
                    m = 72 + key + deg
                    if m > 84: m -= 12
                    inst = bell(mtof(m), 1.5, 0.09) if style != "guitar" else pluck(mtof(m), beat, 0.16, 0.7)
                    add(buf, inst, t0 + pt*beat + (swing if (pt*2) % 2 else 0), 0.35)
        # drums
        for k in range(8):
            tt = t0 + k*beat/2 + (swing if k % 2 else 0)
            if style != "mellow":
                if k in (0, 5): add(buf, kick(0.33*vel), tt)
                if k in (2, 6): add(buf, brush(0.17*vel, 0.3), tt, 0.1)
                if style == "guitar": add(buf, shaker(0.05 + 0.03*(k % 2 == 0)), tt, 0.4)
                else: add(buf, hat(0.05 if k % 2 else 0.07), tt, -0.3)
            else:
                if k == 0: add(buf, kick(0.22), tt)
                if k in (2, 6): add(buf, brush(0.1, 0.4), tt, 0.1)
    buf = reverb(buf, 0.3 if style == "mellow" else 0.22, 1.1)
    buf[:tail] += buf[L:L+tail]
    buf = buf[:L]
    buf = wow_flutter(buf, L)
    buf += vinyl(L)
    buf = lp(buf, 7500, 2)
    # gentle compression-ish normalisation
    peak = np.max(np.abs(buf)); buf = np.tanh(buf / peak * 1.2) * 0.6
    write_ogg(buf, f"{ROOT}/assets/audio/music/{name}.ogg", q=3)
    print(name, round(L/SR, 1), "s")

def sum_pad(xs):
    n = max(len(x) for x in xs); out = np.zeros(n)
    for x in xs: out[:len(x)] += x
    return out

def write_ogg(x, path, q=4):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if x.ndim == 1: x = x[:, None]
    pcm = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    ch = pcm.shape[1]
    p = subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", str(ch), "-i", "-",
                        "-c:a", "libvorbis", "-q:a", str(q), path], input=pcm.tobytes())
    assert p.returncode == 0

# ---------------- UI sounds ----------------
def ui_sounds():
    out = f"{ROOT}/assets/audio/ui"
    def t_(d): return np.arange(int(d*SR))/SR
    def norm(x, g=0.7): return x / (np.max(np.abs(x)) + 1e-9) * g
    def tone(f0, f1, d, dec, shape="sine"):
        t = t_(d); f = f0 + (f1-f0)*np.minimum(1, t/d); ph = 2*np.pi*np.cumsum(f)/SR
        x = np.sin(ph) if shape == "sine" else (np.sin(ph) + 0.3*np.sin(2*ph) + 0.15*np.sin(3*ph))
        return x * np.exp(-t*dec) * np.minimum(1, t*2000)
    def cat(*xs, gap=0.0):
        n = int(gap*SR); res = np.zeros(sum(len(x) for x in xs) + n*len(xs))
        i = 0
        for x in xs: res[i:i+len(x)] += x; i += n
        return res
    def at(total, parts):
        res = np.zeros(int(total*SR))
        for when, x in parts:
            i = int(when*SR); x = x[:len(res)-i]; res[i:i+len(x)] += x
        return res
    def marimba(f, d=0.5, v=1.0):
        t = t_(d); return (np.sin(2*np.pi*f*t) + 0.4*np.sin(2*np.pi*f*4*t)*np.exp(-t*30)) * np.exp(-t*10) * np.minimum(1, t*3000) * v
    def sparkle(d=0.6, n=7, base=84):
        parts = []
        for k in range(n):
            parts.append((k*d/n*0.8, bell(mtof(base + [0,4,7,12,16,19,24,28][k % 8]), 0.6, 0.3*(1-k/(n+2)))))
        return at(d+0.6, parts)
    noise = lambda d: rng.uniform(-1, 1, int(d*SR))
    S = {}
    S["click"] = norm(tone(950, 620, 0.07, 55) + 0.15*hp(noise(0.07), 3000)*np.exp(-t_(0.07)*200), 0.55)
    S["tap"] = norm(tone(1300, 1000, 0.05, 80), 0.4)
    S["back"] = norm(tone(700, 450, 0.09, 45), 0.5)
    S["toggle"] = norm(at(0.15, [(0, tone(800, 800, 0.06, 70)), (0.05, tone(1200, 1200, 0.08, 60))]), 0.45)
    S["open"] = norm(at(0.4, [(0, bp(noise(0.3), 600, 3000)*np.sin(np.pi*t_(0.3)/0.3)**2*0.4), (0.08, marimba(mtof(79), 0.3)), (0.14, marimba(mtof(84), 0.3))]), 0.5)
    S["close"] = norm(at(0.35, [(0, bp(noise(0.25), 400, 2000)*np.sin(np.pi*t_(0.25)/0.25)**2*0.4), (0.05, marimba(mtof(76), 0.3)), (0.1, marimba(mtof(72), 0.3))]), 0.45)
    S["whoosh"] = norm(bp(noise(0.35), 500, 4000) * np.sin(np.pi*t_(0.35)/0.35)**3, 0.35)
    S["confirm"] = norm(at(0.8, [(0, bell(mtof(84), 0.7)), (0.08, bell(mtof(91), 0.7))]), 0.55)
    S["coin"] = norm(at(0.45, [(0, tone(mtof(83), mtof(83), 0.08, 20, "sq")), (0.07, tone(mtof(88), mtof(88), 0.35, 9, "sq"))]), 0.45)
    S["coin_tick"] = norm(tone(mtof(95), mtof(95), 0.05, 70), 0.25)
    S["purchase"] = norm(at(1.0, [(0, hp(noise(0.12), 2500)*np.exp(-t_(0.12)*30)*0.5), (0.05, bell(mtof(79), 0.9)), (0.12, bell(mtof(83), 0.9)), (0.19, bell(mtof(86), 0.9)), (0.26, bell(mtof(91), 0.8))]), 0.6)
    S["level_up"] = norm(at(1.6, [(i*0.09, bell(mtof(m), 1.2, 0.5)) for i, m in enumerate([72, 76, 79, 84, 88, 91])] + [(0.55, sum_pad([epiano(mtof(m), 0.8, 0.3) for m in [60, 64, 67, 72]])[:int(1.0*SR)])]), 0.7)
    S["fanfare"] = norm(at(2.4, [(i*0.12, bell(mtof(m), 1.4, 0.5)) for i, m in enumerate([67, 72, 76, 79, 84])] + [(0.65, sum_pad([epiano(mtof(m), 1.4, 0.3) for m in [53, 65, 69, 72, 77]])[:int(1.7*SR)]), (0.65, sparkle(1.0, 8, 88))]), 0.7)
    S["sticker"] = norm(sparkle(0.5, 6, 86), 0.55)
    S["toast"] = norm(at(0.5, [(0, marimba(mtof(81), 0.4)), (0.07, marimba(mtof(88), 0.4))]), 0.4)
    S["error"] = norm(at(0.4, [(0, marimba(mtof(64), 0.3)), (0.1, marimba(mtof(60), 0.3))]), 0.4)
    S["photo"] = norm(at(0.35, [(0, hp(noise(0.03), 2000)*0.8), (0.09, hp(noise(0.05), 1500)*np.exp(-t_(0.05)*60))]), 0.5)
    S["wish"] = norm(at(1.2, [(0, bell(mtof(79), 1.0)), (0.1, bell(mtof(84), 1.0)), (0.2, bell(mtof(88), 1.0)), (0.3, sparkle(0.6, 5, 91))]), 0.55)
    S["pop"] = norm(tone(500, 1400, 0.06, 50), 0.35)
    S["xp"] = norm(at(0.3, [(0, bell(mtof(91), 0.3, 0.5)), (0.04, bell(mtof(96), 0.3, 0.4))]), 0.3)
    S["unlock"] = norm(at(0.9, [(0, hp(noise(0.04), 1500)*0.6), (0.05, tone(300, 300, 0.05, 80)), (0.15, bell(mtof(84), 0.7)), (0.22, bell(mtof(88), 0.7)), (0.29, bell(mtof(91), 0.6))]), 0.55)
    S["restore"] = norm(at(2.0, [(0, hp(noise(0.5), 800)*np.exp(-t_(0.5)*6)*0.3)] + [(0.1+i*0.1, marimba(mtof(m), 0.5, 0.8)) for i, m in enumerate([60, 64, 67, 72, 76, 79])] + [(0.7, sparkle(1.0, 8, 84))]), 0.65)
    for k, x in S.items():
        fade = np.ones(len(x)); fl = min(len(x)//4, int(0.01*SR)); fade[-fl:] = np.linspace(1, 0, fl)
        write_ogg(x * fade, f"{out}/{k}.ogg", q=4)
    print("ui sounds:", len(S))

if __name__ == "__main__":
    what = sys.argv[1] if len(sys.argv) > 1 else "all"
    if what in ("ui", "all"): ui_sounds()
    if what in ("music", "all"):
        # (root midi, chord kind)
        song("sunny_morning", 84, [(53, "maj9"), (52, "m7"), (50, "m9"), (48, "maj7"), (46, "maj7"), (45, "m7"), (43, "m9"), (48, "sus")], 24, "epiano", 11)
        song("harbor_breeze", 78, [(50, "add9"), (47, "m7"), (43, "maj7"), (45, "6"), (50, "add9"), (47, "m7"), (40, "m7"), (45, "sus")], 24, "guitar", 23)
        song("evening_porch", 66, [(51, "maj9"), (48, "m9"), (44, "maj7"), (46, "6")], 20, "mellow", 37)
