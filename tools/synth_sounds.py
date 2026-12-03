#!/usr/bin/env python3
"""Synthesizes the prototype's placeholder sound effects into assets/audio/*.wav.

No samples, no licences: every sound is built from noise, sines and filters, so it can be
regenerated or tweaked at any time. Replace with recorded/library sounds later (GDD §17.3).

Usage:  python3 tools/synth_sounds.py
"""
import math
import os
import wave

import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
rng = np.random.default_rng(7)


# ---------------------------------------------------------------- building blocks

def t(dur):
    return np.arange(int(SR * dur)) / SR


def noise(dur):
    return rng.uniform(-1.0, 1.0, int(SR * dur))


def biquad(x, kind, f0, q=0.707):
    """RBJ biquad: kind in lowpass/highpass/bandpass."""
    w0 = 2 * math.pi * f0 / SR
    alpha = math.sin(w0) / (2 * q)
    c = math.cos(w0)
    if kind == "lowpass":
        b = [(1 - c) / 2, 1 - c, (1 - c) / 2]
    elif kind == "highpass":
        b = [(1 + c) / 2, -(1 + c), (1 + c) / 2]
    else:  # bandpass, constant peak gain
        b = [alpha, 0.0, -alpha]
    a = [1 + alpha, -2 * c, 1 - alpha]
    b = [v / a[0] for v in b]
    a1, a2 = a[1] / a[0], a[2] / a[0]
    y = np.zeros_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for i, xi in enumerate(x):
        yi = b[0] * xi + b[1] * x1 + b[2] * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, xi, y1, yi
        y[i] = yi
    return y


def env_exp(dur, decay, attack=0.002):
    tt = t(dur)
    e = np.exp(-tt / decay)
    if attack > 0:
        e *= np.clip(tt / attack, 0, 1)
    return e


def env_ad(dur, attack, release):
    tt = t(dur)
    up = np.clip(tt / max(attack, 1e-4), 0, 1)
    down = np.clip((dur - tt) / max(release, 1e-4), 0, 1)
    return np.minimum(up, down)


def sine(freq, dur, phase=0.0):
    return np.sin(2 * math.pi * freq * t(dur) + phase)


def sweep(f_start, f_end, dur):
    f = np.linspace(f_start, f_end, int(SR * dur))
    return np.sin(2 * math.pi * np.cumsum(f) / SR)


def pad(x, dur):
    n = int(SR * dur)
    return np.pad(x, (0, max(0, n - len(x))))[:n]


def mix(*parts):
    n = max(len(p) for p in parts)
    return sum(np.pad(p, (0, n - len(p))) for p in parts)


def reverb(x, tail=0.6, wet=0.25, tone=2500):
    ir = noise(tail) * np.exp(-t(tail) / (tail / 5))
    ir = biquad(ir, "lowpass", tone)
    wet_sig = np.convolve(x, ir)[: len(x) + int(SR * tail)] * wet / max(1e-6, np.abs(ir).sum() / 40)
    return mix(x, wet_sig)


def save(name, x, gain=0.9):
    x = np.asarray(x, dtype=np.float64)
    peak = np.max(np.abs(x)) or 1.0
    x = np.clip(x / peak * gain, -1, 1)
    # tiny fades avoid clicks
    f = min(64, len(x) // 4)
    x[:f] *= np.linspace(0, 1, f)
    x[-f:] *= np.linspace(1, 0, f)
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())
    print("wrote", name, f"{len(x) / SR:.2f}s")


# ---------------------------------------------------------------- sounds

def step_concrete():
    d = 0.14
    click = biquad(noise(d), "bandpass", 1800, 1.2) * env_exp(d, 0.018)
    thump = sine(95, d) * env_exp(d, 0.03) * 0.8
    return mix(click, thump)


def step_ash():
    d = 0.2
    x = np.zeros(int(SR * d))
    for _ in range(6):  # gritty crunch: a few tiny grains
        start = rng.integers(0, int(SR * 0.08))
        g = biquad(noise(0.03), "bandpass", rng.uniform(900, 2600), 2.0) * env_exp(0.03, 0.006)
        x[start:start + len(g)] += g[: len(x) - start]
    body = biquad(noise(d), "lowpass", 500) * env_exp(d, 0.05) * 0.6
    return mix(x, body)


def breath_loop():
    # inhale through the filter (higher, rasping), short pause, exhale through the valve (lower)
    inhale = biquad(noise(1.1), "bandpass", 1300, 0.9) * env_ad(1.1, 0.5, 0.35) ** 1.5
    valve = biquad(noise(0.05), "bandpass", 3000, 3) * env_exp(0.05, 0.01) * 0.6
    exhale = biquad(noise(1.3), "bandpass", 650, 0.8) * env_ad(1.3, 0.25, 0.7) ** 1.3
    return np.concatenate([inhale, pad(valve, 0.25), exhale, np.zeros(int(SR * 0.55))])


def door_grind():
    d = 1.8
    rumble = biquad(noise(d), "lowpass", 160) * 1.6
    squeal = sweep(620, 430, d) * (0.5 + 0.5 * np.sin(2 * math.pi * 7 * t(d))) * 0.25
    scrape = biquad(noise(d), "bandpass", 900, 4) * (0.5 + 0.5 * np.sin(2 * math.pi * 3.3 * t(d))) * 0.6
    x = (rumble + squeal + scrape) * env_ad(d, 0.15, 0.3)
    return reverb(x, 0.5, 0.2, 1500)


def door_clunk():
    d = 0.9
    thump = sine(55, d) * env_exp(d, 0.09)
    ring = (sine(182, d) * 0.4 + sine(431, d) * 0.25 + sine(977, d) * 0.1) * env_exp(d, 0.25)
    hit = biquad(noise(d), "lowpass", 900) * env_exp(d, 0.03)
    return reverb(mix(thump, ring, hit), 0.7, 0.3, 1200)


def generator_loop():
    d = 2.0  # every frequency below completes whole cycles in 2 s -> seamless loop
    tt = t(d)
    hum = sum(np.sin(2 * math.pi * f * tt) / (k + 1) for k, f in enumerate([50, 100, 150, 200, 300]))
    chug = 0.65 + 0.35 * np.sin(2 * math.pi * 12.5 * tt) ** 2
    rattle = biquad(noise(d), "bandpass", 700, 1.5) * (0.5 + 0.5 * np.sin(2 * math.pi * 25 * tt)) * 0.35
    x = hum * chug * 0.6 + rattle
    n = int(SR * 0.05)  # crossfade the noise seam
    x[-n:] = x[-n:] * np.linspace(1, 0, n) + x[:n] * np.linspace(0, 1, n)
    return x


def ghoul_shriek():
    d = 1.1
    tt = t(d)
    f = 520 + 380 * np.sin(math.pi * tt / d) + 40 * np.sin(2 * math.pi * 9 * tt)
    mod = np.sin(2 * math.pi * np.cumsum(f * 1.5) / SR) * 2.5
    carrier = np.sin(2 * math.pi * np.cumsum(f) / SR + mod)
    breath = biquad(noise(d), "bandpass", 2200, 1.0) * 0.5
    x = np.tanh((carrier + breath) * 2.2) * env_ad(d, 0.06, 0.45)
    return reverb(x, 0.6, 0.25, 3000)


def hit():
    d = 0.3
    thud = sine(70, d) * env_exp(d, 0.05)
    wet = biquad(noise(d), "lowpass", 1200) * env_exp(d, 0.035)
    return mix(thud, wet * 0.9)


def gunshot():
    d = 0.35
    crack = noise(d) * env_exp(d, 0.012, 0.0005)
    body = biquad(noise(d), "lowpass", 1400) * env_exp(d, 0.06)
    boom = sine(58, d) * env_exp(d, 0.09)
    x = np.tanh(mix(crack, body * 1.2, boom) * 3.0)
    return reverb(x, 1.2, 0.45, 1800)


def swing():
    d = 0.32
    tt = t(d)
    x = np.zeros(int(SR * d))
    src = noise(d)
    # whoosh: three overlapping band-passes standing in for a sweep
    for f, c in [(500, 0.2), (1200, 0.5), (700, 0.8)]:
        x += biquad(src, "bandpass", f, 1.5) * np.exp(-((tt / d - c) ** 2) / 0.02)
    return x


def shower_loop():
    d = 2.0
    hiss = biquad(noise(d), "highpass", 2500) * 0.6 + biquad(noise(d), "bandpass", 1200, 0.7) * 0.4
    drops = np.zeros(int(SR * d))
    for _ in range(140):
        s = rng.integers(0, len(drops) - 200)
        drop = biquad(rng.uniform(-1.0, 1.0, 120), "bandpass", rng.uniform(1500, 4000), 4) * np.exp(-np.arange(120) / 25)
        drops[s:s + 120] += drop
    x = hiss + drops * 0.8
    n = int(SR * 0.05)
    x[-n:] = x[-n:] * np.linspace(1, 0, n) + x[:n] * np.linspace(0, 1, n)
    return x


def decon_door():
    d = 0.9
    hiss = biquad(noise(d), "highpass", 3000) * env_exp(d, 0.18, 0.01)
    motor = (sine(110, d) + 0.5 * sine(220, d)) * env_ad(d, 0.05, 0.2) * 0.3
    return mix(hiss, motor)


def click():
    d = 0.06
    return biquad(noise(d), "bandpass", 3500, 3) * env_exp(d, 0.004) + sine(1800, d) * env_exp(d, 0.003) * 0.5


def pickup():
    d = 0.25
    x = np.zeros(int(SR * d))
    for s in (0, int(SR * 0.07), int(SR * 0.13)):
        g = biquad(noise(0.08), "bandpass", rng.uniform(1500, 3000), 1.2) * env_exp(0.08, 0.02)
        x[s:s + len(g)] += g[: len(x) - s]
    return x


def reload_sound():
    d = 0.6
    a = click()
    b = mix(sine(1200, 0.08) * env_exp(0.08, 0.01), biquad(noise(0.08), "bandpass", 2500, 2) * env_exp(0.08, 0.01))
    x = np.zeros(int(SR * d))
    x[: len(a)] += a
    s = int(SR * 0.35)
    x[s:s + len(b)] += b * 1.2
    return x


def hound_bark():
    """Two rough barks: a short pitched burst, gravelly with noise."""
    out = []
    for f0, d in ((330, 0.16), (300, 0.2)):
        tt = t(d)
        f = f0 * (1.0 + 0.5 * np.exp(-tt / 0.03)) * (1.0 - 0.25 * tt / d)
        tone = np.sin(2 * math.pi * np.cumsum(f) / SR)
        tone += 0.5 * np.sin(2 * math.pi * np.cumsum(f * 2.02) / SR)
        rasp = biquad(noise(d), "bandpass", 900, 0.9) * 0.9
        out.append(np.tanh((tone + rasp) * 2.5) * env_ad(d, 0.008, d * 0.6))
        out.append(np.zeros(int(SR * 0.09)))
    return reverb(np.concatenate(out), 0.5, 0.2, 2500)


def _loopify(x, fade=0.08):
    n = int(SR * fade)
    x[-n:] = x[-n:] * np.linspace(1, 0, n) + x[:n] * np.linspace(0, 1, n)
    return x


def rain_loop():
    d = 3.0
    hiss = biquad(noise(d), "lowpass", 5000) * 0.5 + biquad(noise(d), "bandpass", 700, 0.6) * 0.3
    drops = np.zeros(int(SR * d))
    for _ in range(420):
        s = rng.integers(0, len(drops) - 300)
        drop = biquad(rng.uniform(-1.0, 1.0, 260), "bandpass", rng.uniform(900, 3500), 5) * np.exp(-np.arange(260) / 50)
        drops[s:s + 260] += drop * rng.uniform(0.3, 1.0)
    return _loopify(hiss + drops * 0.6)


def wind_loop():
    d = 4.0
    tt = t(d)
    base = noise(d)
    gust = 0.55 + 0.45 * np.sin(2 * math.pi * tt / d) * np.sin(2 * math.pi * 3 * tt / d)
    howl = biquad(base, "bandpass", 420, 4.0) * 1.6 + biquad(noise(d), "lowpass", 600) * 0.8
    return _loopify(howl * gust)


if __name__ == "__main__":
    save("step_concrete", step_concrete(), 0.6)
    save("step_ash", step_ash(), 0.6)
    save("breath_loop", breath_loop(), 0.7)
    save("door_grind", door_grind())
    save("door_clunk", door_clunk())
    save("generator_loop", generator_loop(), 0.7)
    save("ghoul_shriek", ghoul_shriek())
    save("hit", hit())
    save("gunshot", gunshot(), 0.95)
    save("swing", swing(), 0.7)
    save("shower_loop", shower_loop(), 0.6)
    save("decon_door", decon_door(), 0.7)
    save("click", click(), 0.6)
    save("pickup", pickup(), 0.6)
    save("reload", reload_sound(), 0.7)
    save("hound_bark", hound_bark(), 0.8)
    save("rain_loop", rain_loop(), 0.6)
    save("wind_loop", wind_loop(), 0.7)
