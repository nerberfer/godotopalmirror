"""The kill glow's two sounds (EnemyLooks, KillBurst; Drayton, Dec 24 2026: seeing it should make you excited to land the
last hit). kill_ready: the light catching, a short warm breath in with a low bowl under it, soft enough to come up in
every fight. kill_finish: the hit it promised, a deep thump and a crack, then a warm chord that opens and is gone.
Low and round on purpose: Drayton found bright metallic combo sounds "too ding-y".
Mono 16-bit 44.1 kHz. Usage: python3 make_kill_sfx.py <out_dir>"""
import sys, wave
import numpy as np

SR = 44100
rng = np.random.default_rng(11)


def save(path, x, peak):
    x = x / max(np.max(np.abs(x)), 1e-9) * peak
    fade = int(SR * 0.02)
    x[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


def air(n, lo, hi):
    """Noise between two pitches."""
    f = np.fft.rfft(rng.standard_normal(n))
    hz = np.fft.rfftfreq(n, 1 / SR)
    f *= np.exp(-0.5 * (np.log2(np.maximum(hz, 1) / np.sqrt(lo * hi)) / (np.log2(hi / lo) / 2)) ** 2)
    x = np.fft.irfft(f, n)
    return x / np.max(np.abs(x))


def tone(t, f, attack, decay, bend=0.0):
    ph = 2 * np.pi * np.cumsum(f * (1 + bend * np.exp(-t / 0.05))) / SR
    return (np.sin(ph) + 0.25 * np.sin(2 * ph) + 0.08 * np.sin(3 * ph)) * np.clip(t / attack, 0, 1) * np.exp(-t / decay)


def ready():
    n = int(SR * 0.5)
    t = np.arange(n) / SR
    breath = air(n, 500, 2600) * np.clip(t / 0.13, 0, 1) ** 2 * np.exp(-np.maximum(t - 0.13, 0) / 0.05)
    late = np.maximum(t - 0.11, 0)
    on = (t > 0.11).astype(float)
    bowl = (tone(late, 220.0, 0.012, 0.16) + 0.7 * tone(late, 330.0, 0.012, 0.13)) * on
    return breath * 0.55 + bowl * 0.6


def finish():
    n = int(SR * 0.95)
    t = np.arange(n) / SR
    f = 52 + 70 * np.exp(-t / 0.035)
    thump = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.13)
    crack = air(n, 900, 5000) * np.exp(-t / 0.018)
    late = np.maximum(t - 0.05, 0)
    on = (t > 0.05).astype(float)
    chord = sum(g * tone(late + 0.0, hz, 0.03, d) for hz, g, d in
                [(146.8, 0.8, 0.30), (220.0, 0.8, 0.28), (293.7, 0.6, 0.25), (370.0, 0.45, 0.22), (587.3, 0.2, 0.18)]) * on
    home = air(n, 1500, 6000) * np.exp(-((t - 0.40) / 0.09) ** 2)          # the sparks coming home
    return thump * 1.0 + crack * 0.5 + chord * 0.30 + home * 0.12


out = sys.argv[1]
save(out + "/kill_ready.wav", ready(), 0.6)
save(out + "/kill_finish.wav", finish(), 0.85)
