#!/usr/bin/env python3
"""Procedural audio generator for Pyweekend (son of Cantuna, San Francisco church, Quito).

Every sound in assets/audio/ is made here from oscillators, noise, envelopes and filters:
no recordings, no downloaded samples. Re-run to rebuild all files:

    python3 tools/audio/generate_audio.py            # all
    python3 tools/audio/generate_audio.py sfx        # only effects + steps
    python3 tools/audio/generate_audio.py music      # only music
    python3 tools/audio/generate_audio.py final      # one music track by name

Needs: numpy. Music is written as Ogg Vorbis if the `soundfile` package is installed
(pip install numpy soundfile); otherwise it falls back to 16-bit WAV (bigger).
Output: mono, 22050 Hz. SFX and steps are 16-bit WAV (Godot compresses them on import).

Instruments (all synthetic): quena (Andean flute), charango (Karplus-Strong double strings),
bombo (Andean bass drum), chacchas (hoof rattle), church organ, church bell.
Shared motif "Cantuna": E5 D5 C5 A4 . G4 A4 C5 D5 (A minor pentatonic).
"""
import os
import sys
import wave

import numpy as np

SR = 22050
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_SFX = os.path.join(ROOT, "assets", "audio", "sfx")
OUT_STEPS = os.path.join(ROOT, "assets", "audio", "steps")
OUT_MUSIC = os.path.join(ROOT, "assets", "audio", "music")
PEAK = 0.7          # about -3 dBFS: nothing clips
OGG_LEVEL = 0.55    # soundfile Vorbis compression_level (0 = best quality, 1 = smallest)

rng = np.random.default_rng(1531)  # fixed seed: same files every run (1531 ~ the legend's era)


# =============================================================== basic building blocks

def t_axis(dur):
    return np.arange(int(dur * SR)) / SR


def midi(m):
    return 440.0 * 2.0 ** ((m - 69) / 12.0)


def phase_of(freq, n):
    """Phase (radians) for a constant or per-sample frequency array."""
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    return 2 * np.pi * np.cumsum(f) / SR


def sine(freq, dur):
    n = int(dur * SR)
    return np.sin(phase_of(freq, n))


def tri(freq, dur):
    n = int(dur * SR)
    p = phase_of(freq, n) / (2 * np.pi)
    return 2 * np.abs(2 * (p - np.floor(p + 0.5))) - 1


def square(freq, dur, duty=0.5):
    n = int(dur * SR)
    p = phase_of(freq, n) / (2 * np.pi)
    return np.where((p % 1.0) < duty, 1.0, -1.0)


def saw(freq, dur):
    n = int(dur * SR)
    p = phase_of(freq, n) / (2 * np.pi)
    return 2 * (p % 1.0) - 1


def noise(dur):
    return rng.uniform(-1, 1, int(dur * SR))


def env_exp(dur, decay, attack=0.002):
    """Fast attack, exponential decay (decay = seconds to fall to ~37%)."""
    t = t_axis(dur)
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-t / decay)


def env_adsr(dur, a=0.01, d=0.05, s=0.7, r=0.1):
    n = int(dur * SR)
    t = np.arange(n) / SR
    e = np.where(t < a, t / max(a, 1e-4), s + (1 - s) * np.exp(-(t - a) / max(d, 1e-4)))
    rel = np.clip((dur - t) / max(r, 1e-4), 0, 1)
    return e * rel


def fft_filter(x, lo=0.0, hi=None, order=2):
    """Band-pass by FFT mask with Butterworth-like edges (lo/hi in Hz). Fast and vectorised."""
    if len(x) == 0:
        return x
    hi = hi or SR / 2
    spec = np.fft.rfft(x)
    f = np.maximum(np.fft.rfftfreq(len(x), 1 / SR), 1e-3)
    mask = np.ones_like(f)
    if lo > 0:
        mask /= np.sqrt(1 + (lo / f) ** (2 * order))
    if hi < SR / 2:
        mask /= np.sqrt(1 + (f / hi) ** (2 * order))
    return np.fft.irfft(spec * mask, len(x))


def onepole_sweep(x, cutoff):
    """Low-pass with a cutoff that can change per sample (for whooshes). Short sounds only."""
    c = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    a = 1 - np.exp(-2 * np.pi * c / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc)
        y[i] = acc
    return y


def pad_to(x, n):
    return x[:n] if len(x) >= n else np.concatenate([x, np.zeros(n - len(x))])


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def at(x, delay):
    """Delay a sound by `delay` seconds (prepends silence)."""
    return np.concatenate([np.zeros(int(delay * SR)), x])


def fade_edges(x, fin=0.002, fout=0.01):
    x = x.copy()
    a, b = int(fin * SR), int(fout * SR)
    if a:
        x[:a] *= np.linspace(0, 1, a)
    if b:
        x[-b:] *= np.linspace(1, 0, b)
    return x


def normalize(x, peak=PEAK):
    m = np.max(np.abs(x))
    return x if m == 0 else x * (peak / m)


# =============================================================== reverb (church space)

def _comb(x, d, g, damp=True):
    y = np.zeros_like(x)
    for s in range(0, len(x), d):
        e = min(s + d, len(x))
        if s >= d:
            fb = y[s - d:e - d]
            if damp and len(fb) > 2:
                fb = np.convolve(fb, [0.3, 0.4, 0.3], mode="same")
            y[s:e] = x[s:e] + g * fb
        else:
            y[s:e] = x[s:e]
    return y


def _allpass(x, d, g=0.5):
    y = np.zeros_like(x)
    for s in range(0, len(x), d):
        e = min(s + d, len(x))
        xd = x[s - d:e - d] if s >= d else np.zeros(e - s)
        yd = y[s - d:e - d] if s >= d else np.zeros(e - s)
        y[s:e] = -g * x[s:e] + xd + g * yd
    return y


def reverb(x, wet=0.3, size=1.0, fb=0.86):
    """Small Schroeder reverb: 4 damped combs + 2 allpasses."""
    combs = [int(d * size) for d in (558, 594, 639, 678)]
    wet_sig = sum(_comb(x, d, fb) for d in combs) / 4
    for d in (278, 112):
        wet_sig = _allpass(wet_sig, d)
    wet_sig = fft_filter(wet_sig, 120, 4500)
    return (1 - wet) * x + wet * wet_sig


def loop_reverb(x, **kw):
    """Reverb for a loop: the tail of the end wraps into the start (seamless)."""
    n = len(x)
    return reverb(np.concatenate([x, x]), **kw)[n:]


# =============================================================== instruments

def quena(freq, dur, vel=1.0, vib=0.006):
    """Andean cane flute: soft sine with breath, a small scoop up and delayed vibrato."""
    t = t_axis(dur)
    scoop = 1 - 0.02 * np.exp(-t / 0.04)                       # starts slightly flat
    vibrato = 1 + vib * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.18) / 0.3, 0, 1)
    f = freq * scoop * vibrato
    ph = phase_of(f, len(t))
    tone = np.sin(ph) + 0.22 * np.sin(2 * ph) + 0.07 * np.sin(3 * ph)
    breath = fft_filter(noise(dur), freq * 0.8, freq * 3.5) * (0.10 + 0.35 * np.exp(-t / 0.05))
    e = env_adsr(dur, a=0.05, d=0.15, s=0.8, r=min(0.15, dur / 3))
    return (tone + breath) * e * vel


def _ks(freq, dur, bright=0.6, decay=0.996):
    n = int(dur * SR)
    d = max(2, int(round(SR / freq)))
    burst = rng.uniform(-1, 1, d)
    burst = bright * burst + (1 - bright) * np.convolve(burst, [0.5, 0.5], mode="same")
    y = np.zeros(n + d)
    y[:d] = burst
    for s in range(d, n + d, d):
        e = min(s + d, n + d)
        prev = y[s - d:e - d + 1]
        if len(prev) < e - s + 1:
            prev = np.append(prev, prev[-1])
        y[s:e] = decay * 0.5 * (prev[:-1] + prev[1:])
    return y[d:n + d]


def charango(freq, dur=1.2, vel=1.0):
    """Charango: paired steel-ish strings (two Karplus-Strong voices slightly detuned)."""
    a = _ks(freq, dur, bright=0.8)
    b = _ks(freq * 1.004, dur, bright=0.7)
    x = (a + b) * 0.5
    x = fft_filter(x, 150, 5500)
    return fade_edges(x, 0.001, 0.05) * vel


def organ(freq, dur, vel=1.0, full=False):
    """Pipe organ: harmonic stops, slow swell, gentle tremulant, tiny chiff."""
    t = t_axis(dur)
    harm = [(1, 1.0), (2, 0.55), (3, 0.3), (4, 0.22), (6, 0.1), (8, 0.06)]
    if full:
        harm += [(0.5, 0.6), (5, 0.12), (10, 0.05)]
    x = np.zeros(len(t))
    for h, w in harm:
        if freq * h < SR / 2 - 500:
            x += w * (np.sin(2 * np.pi * freq * h * t) + 0.6 * np.sin(2 * np.pi * freq * h * 1.0015 * t + 1.3))
    x *= 1 + 0.06 * np.sin(2 * np.pi * 5.3 * t)
    chiff = fft_filter(noise(dur), freq * 2, freq * 6) * 0.3 * np.exp(-t / 0.03)
    e = env_adsr(dur, a=0.35, d=0.4, s=0.9, r=min(0.8, dur / 3))
    return (x / 3 + chiff) * e * vel


def bell(freq, dur=4.0, vel=1.0):
    """Church bell: hum, prime, minor third, fifth, octave and upper partials."""
    t = t_axis(dur)
    parts = [(0.5, 1.0, 2.2), (1.0, 0.8, 1.6), (1.19, 0.5, 1.1), (1.5, 0.35, 0.9),
             (2.0, 0.4, 0.8), (2.52, 0.25, 0.5), (3.01, 0.15, 0.35)]
    x = np.zeros(len(t))
    for r, a, d in parts:
        x += a * np.sin(2 * np.pi * freq * r * t + r) * np.exp(-t / (d * dur / 4))
    strike = fft_filter(noise(0.03), 1000, 5000) * np.exp(-t_axis(0.03) / 0.008)
    return mix(x * env_exp(dur, 10, 0.003), strike * 0.5) * vel / 2.5


def bombo(dur=0.45, vel=1.0, low=48.0):
    """Andean bass drum: pitch-dropping skin + beater thump."""
    t = t_axis(dur)
    f = low + (low * 1.9) * np.exp(-t / 0.035)
    body = np.sin(phase_of(f, len(t))) * np.exp(-t / 0.16)
    click = fft_filter(noise(dur), 60, 1500) * np.exp(-t / 0.012)
    ring = np.sin(2 * np.pi * low * 3.7 * t) * 0.15 * np.exp(-t / 0.05)
    return (body + 0.45 * click + ring) * env_exp(dur, 10, 0.001) * vel


def chacchas(dur=0.12, vel=1.0):
    """Goat-hoof rattle: a cluster of tiny dry clicks."""
    x = np.zeros(int(dur * SR))
    for _ in range(9):
        pos = int(rng.uniform(0, dur * 0.6) * SR)
        c = fft_filter(noise(0.012), 2500, 9000) * np.exp(-t_axis(0.012) / 0.003)
        x[pos:pos + len(c)] += c[:len(x) - pos] * rng.uniform(0.3, 1.0)
    return x * vel * 0.6


def bass(freq, dur, vel=1.0):
    x = 0.7 * tri(freq, dur) + 0.3 * sine(freq, dur)
    return fft_filter(x, 30, 700) * env_adsr(dur, 0.005, 0.12, 0.6, 0.04) * vel


# =============================================================== sequencing (circular = seamless loops)

class Track:
    """Mix buffer. In loop mode notes that pass the end wrap around to the start."""

    def __init__(self, beats, bpm, loop=True):
        self.spb = 60.0 / bpm
        self.n = int(round(beats * self.spb * SR))
        self.buf = np.zeros(self.n)
        self.loop = loop

    def add(self, x, beat, gain=1.0):
        start = int(round(beat * self.spb * SR))
        if self.loop:
            idx = (start + np.arange(len(x))) % self.n
            np.add.at(self.buf, idx, x * gain)
        else:
            e = min(self.n, start + len(x))
            if e > start:
                self.buf[start:e] += x[:e - start] * gain

    def beats(self, b):
        return b * self.spb


# The shared motif (beat offset, midi note, length in beats), A minor pentatonic.
MOTIF = [(0, 76, 1), (1, 74, 0.5), (1.5, 72, 0.5), (2, 69, 1.5), (3.5, 67, 0.5),
         (4, 69, 1), (5, 72, 1), (6, 74, 2)]
ANSWER = [(0, 76, 1.5), (1.5, 74, 0.5), (2, 72, 1), (3, 74, 0.5), (3.5, 72, 0.5), (4, 69, 4)]


def play_phrase(tr, phrase, beat0, transpose=0, gain=0.5, inst=quena, legato=1.05):
    for b, m, d in phrase:
        tr.add(inst(midi(m + transpose), tr.beats(d) * legato), beat0 + b, gain)


# Chords as midi roots + voicing
CHORDS = {
    "Am": [45, 52, 57, 60, 64], "F": [41, 48, 53, 57, 60], "G": [43, 50, 55, 59, 62],
    "C": [48, 55, 60, 64, 67], "E": [40, 47, 52, 56, 59], "Dm": [38, 45, 50, 53, 57],
    "Bb": [46, 53, 58, 62, 65], "A": [45, 52, 57, 61, 64],
}


# =============================================================== music

def music_explore():
    """Exploration: empty dark church. Organ drone, distant bell, sparse charango, quena motif."""
    bpm, bars = 66, 8
    tr = Track(bars * 4, bpm)
    prog = ["Am", "F", "Am", "G"]                       # 2 bars each
    for i, ch in enumerate(prog):
        notes = CHORDS[ch]
        for m in notes[:2]:                              # low drone (root + fifth)
            tr.add(organ(midi(m), tr.beats(8.6)), i * 8, 0.32)
        tr.add(organ(midi(notes[2]), tr.beats(8.6)), i * 8, 0.12)
    tr.add(bell(midi(57), 6.0), 0, 0.35)                 # distant bell, once per loop
    tr.add(bell(midi(57), 6.0), 16, 0.18)
    arp = [57, 64, 69, 72, 69, 64]                       # charango, sparse
    for k, m in enumerate(arp):
        tr.add(charango(midi(m), 1.6), 1 + k * 1.0, 0.18)
    for k, m in enumerate([55, 62, 67, 71, 67, 62]):
        tr.add(charango(midi(m), 1.6), 25 + k * 1.0, 0.15)
    play_phrase(tr, MOTIF, 8, transpose=-12, gain=0.3)   # quena low and soft
    play_phrase(tr, ANSWER, 18, transpose=-12, gain=0.26)
    for b in range(0, bars * 4, 4):                      # heartbeat bombo, very soft
        tr.add(bombo(0.5, low=44), b, 0.22)
    wind = fft_filter(noise(tr.n / SR), 200, 900) * 0.025
    out = tr.buf + wind
    return loop_reverb(out, wet=0.45, size=1.3, fb=0.88)


def music_combat():
    """Combat: huayno pulse (bombo + chacchas), charango ostinato, bass, quena motif."""
    bpm, bars = 132, 12
    tr = Track(bars * 4, bpm)
    prog = ["Am", "Am", "G", "Am", "F", "G", "Am", "Am", "F", "G", "E", "E"]
    for bar, ch in enumerate(prog):
        notes = CHORDS[ch]
        b0 = bar * 4
        for beat in range(4):                            # bombo: huayno long-short-short
            tr.add(bombo(0.35, vel=1.0 if beat % 2 == 0 else 0.7), b0 + beat, 0.55)
            if beat % 2 == 1:
                tr.add(bombo(0.25, vel=0.5), b0 + beat + 0.5, 0.4)
        for s in range(8):                               # chacchas on eighths
            tr.add(chacchas(0.1, 1.0 if s % 2 == 0 else 0.6), b0 + s * 0.5, 0.35)
        pattern = [notes[2], notes[3], notes[4], notes[3]]
        for s in range(16):                              # charango 16ths
            m = pattern[s % 4] + (12 if s in (6, 14) else 0)
            tr.add(charango(midi(m), 0.35, vel=1.0 if s % 4 == 0 else 0.7), b0 + s * 0.25, 0.22)
        for s in range(8):                               # bass eighths
            m = notes[0] - 12 + (7 if s in (3, 7) else 0)
            tr.add(bass(midi(m + 12), tr.beats(0.45)), b0 + s * 0.5, 0.42)
        tr.add(organ(midi(notes[0]), tr.beats(4.2)), b0, 0.12)
    play_phrase(tr, MOTIF, 16, gain=0.32, legato=0.9)
    play_phrase(tr, ANSWER, 24, gain=0.3, legato=0.9)
    play_phrase(tr, MOTIF, 32, transpose=-5, gain=0.3, legato=0.9)
    return loop_reverb(tr.buf, wet=0.22, size=1.0, fb=0.8)


def music_boss():
    """Boss (Diablo mayor): full organ, phrygian Bb, tolling bell, heavy bombo, low motif."""
    bpm, bars = 96, 12
    tr = Track(bars * 4, bpm)
    prog = ["Am", "Bb", "Am", "E", "Dm", "Bb", "Am", "E", "Am", "Bb", "Dm", "E"]
    for bar, ch in enumerate(prog):
        notes = CHORDS[ch]
        b0 = bar * 4
        for m in notes[:4]:
            tr.add(organ(midi(m), tr.beats(4.3), full=True), b0, 0.14)
        for beat, v in ((0, 1.0), (1.5, 0.7), (2, 0.9), (3.5, 0.6)):
            tr.add(bombo(0.5, vel=v, low=40), b0 + beat, 0.6)
        for s in range(8):                               # ostinato pulse (root / b2)
            m = notes[0] + (1 if s in (2, 6) and ch == "Am" else 0)
            tr.add(bass(midi(m), tr.beats(0.4)), b0 + s * 0.5, 0.45)
        for s in range(0, 16, 2):                        # charango tremolo, nervous
            tr.add(charango(midi(notes[3] + 12), 0.25, vel=0.6), b0 + s * 0.25, 0.12)
        if bar % 2 == 0:
            tr.add(bell(midi(45), 5.0), b0, 0.5)         # low toll
    play_phrase(tr, MOTIF, 8, transpose=-12, gain=0.32)
    play_phrase(tr, MOTIF, 24, transpose=-11, gain=0.3)  # a semitone up: tension
    play_phrase(tr, ANSWER, 36, transpose=-12, gain=0.32)
    return loop_reverb(tr.buf, wet=0.32, size=1.25, fb=0.86)


def music_intro():
    """Intro / cinematic: bell, organ swell, the motif in full on quena. Loops if the scene is long."""
    bpm, bars = 60, 6
    tr = Track(bars * 4, bpm)
    prog = ["Am", "F", "C", "G", "Am", "E"]
    for bar, ch in enumerate(prog):
        notes = CHORDS[ch]
        for m in notes[:3]:
            tr.add(organ(midi(m), tr.beats(4.6)), bar * 4, 0.2)
    tr.add(bell(midi(57), 6.0), 0, 0.45)
    tr.add(bell(midi(52), 6.0), 12, 0.25)
    play_phrase(tr, MOTIF, 4, gain=0.34)
    play_phrase(tr, ANSWER, 12, gain=0.32)
    for k, m in enumerate([57, 64, 69, 64, 57, 64, 68, 64]):
        tr.add(charango(midi(m), 1.5), 16 + k, 0.16)
    wind = fft_filter(noise(tr.n / SR), 150, 700) * 0.03
    return loop_reverb(tr.buf + wind, wet=0.45, size=1.35, fb=0.88)


def music_final():
    """Ending (Cantuna's soul is freed): tender start, dawn swell at ~36-45 s, calm A-major close.
    Same father's motif as the intro, slower; no percussion. 60 bpm, 18 bars = 72 s."""
    bpm = 60
    tr = Track(72, bpm)
    prog = ["Am", "F", "C", "G", "F", "C", "G", "Am", "F", "G", "C", "G", "Am", "F", "C", "G", "A", "A"]
    swell = [0.12, 0.12, 0.13, 0.13, 0.13, 0.13, 0.14, 0.15, 0.22, 0.3, 0.34, 0.3,
             0.22, 0.17, 0.15, 0.14, 0.14, 0.12]                 # organ level per bar (dawn at bars 10-12)
    for bar, ch in enumerate(prog):
        notes = CHORDS[ch]
        for m in notes[:3]:
            tr.add(organ(midi(m), tr.beats(4.6), full=8 <= bar <= 12), bar * 4, swell[bar])
        if 4 <= bar <= 15:                                        # charango: quarters, eighths at dawn
            step = 0.5 if 9 <= bar <= 12 else 1.0
            arp = [notes[2], notes[3], notes[4], notes[3]]
            for k in range(int(4 / step)):
                tr.add(charango(midi(arp[k % 4] + 12), 1.4), bar * 4 + k * step, 0.12 if step == 1.0 else 0.14)
    tr.add(bell(midi(57), 6.0), 0, 0.3)                          # distant bell: the cage breaks
    tr.add(bell(midi(64), 6.0), 36, 0.32)                         # dawn
    tr.add(bell(midi(57), 7.0), 64, 0.25)                         # peace
    slow = [(b * 1.5, m, d * 1.5) for b, m, d in MOTIF]
    play_phrase(tr, slow, 2, gain=0.2)                           # the father's motif, tender
    play_phrase(tr, [(b * 1.5, m, d * 1.5) for b, m, d in ANSWER], 18, gain=0.2)
    play_phrase(tr, [(b * 1.25, m, d * 1.25) for b, m, d in MOTIF], 37, gain=0.32)   # dawn: full voice
    play_phrase(tr, [(0, 73, 1.5), (1.5, 76, 1.5), (3, 81, 6)], 61, gain=0.3)        # A major: resolved
    for k, m in enumerate([57, 61, 64, 69, 73]):                  # rolled A-major strum
        tr.add(charango(midi(m), 2.5), 64 + k * 0.12, 0.14)
    wind = fft_filter(noise(tr.n / SR), 150, 700) * 0.02
    return loop_reverb(tr.buf + wind, wet=0.45, size=1.35, fb=0.88)


# =============================================================== footsteps

def step_stone(variant):
    """Soft sandal step on stone, <= 0.12 s. Variants change pitch, grit and length."""
    f0 = [105, 92, 118, 99][variant]
    grit = [0.35, 0.25, 0.45, 0.3][variant]
    dur = [0.10, 0.11, 0.09, 0.12][variant]
    t = t_axis(dur)
    thud = np.sin(phase_of(f0 * (1 + 0.6 * np.exp(-t / 0.01)), len(t))) * np.exp(-t / 0.022)
    scuff = fft_filter(noise(dur), 300, 2200 + 400 * variant) * np.exp(-t / 0.018)
    sand = fft_filter(noise(dur), 2500, 7000) * np.exp(-(t - 0.012).clip(0) / 0.01) * (t > 0.008)
    return fade_edges(thud + 0.6 * scuff + grit * 0.3 * sand, 0.001, 0.01)


# =============================================================== fight effects

def whoosh(dur=0.25, lo=300, hi=2500, vel=1.0):
    t = t_axis(dur)
    shape = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 2
    cut = lo + (hi - lo) * shape
    return onepole_sweep(noise(dur), cut) * shape * vel


def sfx_golpe():
    """Golpe (punch): short swing, then a dull body hit."""
    t = t_axis(0.3)
    thud = np.sin(phase_of(55 + 70 * np.exp(-t / 0.03), len(t))) * np.exp(-t / 0.09)
    smack = onepole_sweep(noise(0.3), 1200) * np.exp(-t / 0.025)
    return mix(whoosh(0.12, 200, 1500, 0.5), at(thud + 1.4 * smack, 0.06))


def sfx_cerbatana():
    """Cerbatana: breath puff into the cane + small tick of the dart leaving."""
    t = t_axis(0.12)
    puff = fft_filter(noise(0.12), 500, 2200) * (np.clip(t / 0.006, 0, 1) * np.exp(-t / 0.035))
    tt = t_axis(0.06)
    thwip = np.sin(phase_of(2200 - 1200 * tt / 0.06, len(tt))) * np.exp(-tt / 0.02)
    tick = fft_filter(noise(0.015), 3000, 8000) * np.exp(-t_axis(0.015) / 0.003)
    return mix(puff, at(0.35 * thwip, 0.03), at(0.5 * tick, 0.05), np.zeros(int(0.25 * SR)))


def sfx_dardo_fuego():
    """Dardo de fuego: puff, rising flame whoosh, crackles."""
    dur = 0.65
    t = t_axis(dur)
    fl = whoosh(0.45, 250, 3200, 0.9)
    crack = np.zeros(len(t))
    for _ in range(26):
        p = rng.uniform(0.05, dur - 0.02)
        i = int(p * SR)
        c = fft_filter(noise(0.01), 1500, 7000) * np.exp(-t_axis(0.01) / 0.002)
        crack[i:i + len(c)] += c[:len(crack) - i] * rng.uniform(0.3, 1.0) * np.exp(-p / 0.35)
    roar = fft_filter(noise(dur), 80, 500) * np.exp(-t / 0.2) * 0.6
    return mix(0.7 * sfx_cerbatana()[:int(0.1 * SR)], at(fl, 0.03), crack * 0.8, roar)


def sfx_throw():
    """Flask throw: a soft spinning whoosh."""
    return whoosh(0.22, 250, 1800, 0.6)


def sfx_agua_bendita():
    """Agua bendita: glass clink, splash, soft holy chime."""
    t = t_axis(0.25)
    clink = sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t / d)
                for f, a, d in ((2637, 1.0, 0.06), (3950, 0.6, 0.04), (5274, 0.35, 0.03)))
    sd = 0.45
    ts = t_axis(sd)
    splash = onepole_sweep(noise(sd), 3000 * np.exp(-ts / 0.15) + 400) * np.exp(-ts / 0.12)
    drops = np.zeros(len(ts))
    for _ in range(7):
        p = rng.uniform(0.05, 0.35)
        f = rng.uniform(500, 1100)
        tb = t_axis(0.05)
        b = np.sin(phase_of(f * (1 + 0.8 * tb / 0.05), len(tb))) * np.exp(-tb / 0.015)
        i = int(p * SR)
        drops[i:i + len(b)] += b[:len(drops) - i] * 0.25
    tc = t_axis(0.8)
    chime = (np.sin(2 * np.pi * 880 * tc) + 0.6 * np.sin(2 * np.pi * 1318.5 * tc)
             + 0.25 * np.sin(2 * np.pi * 1760 * tc)) * env_exp(0.8, 0.28, 0.01)
    return mix(0.5 * clink, at(1.1 * splash + drops, 0.02), at(0.32 * chime, 0.1))


def sfx_defender():
    """Defender: the poncho is raised (wool swish) and braced (soft low thud)."""
    sw = whoosh(0.22, 200, 1100, 0.8)
    t = t_axis(0.25)
    thud = np.sin(2 * np.pi * 110 * t) * np.exp(-t / 0.06)
    wool = fft_filter(noise(0.25), 150, 800) * np.exp(-t / 0.05)
    return mix(sw, at(0.8 * thud + 0.6 * wool, 0.16))


def sfx_bloqueo():
    """The poncho absorbs an enemy hit: muffled thump, no sharp crack."""
    t = t_axis(0.3)
    thump = np.sin(phase_of(70 + 40 * np.exp(-t / 0.02), len(t))) * np.exp(-t / 0.07)
    cloth = fft_filter(noise(0.3), 100, 700) * np.exp(-t / 0.04)
    tone = np.sin(2 * np.pi * 220 * t) * np.exp(-t / 0.1) * 0.15
    return thump + 0.9 * cloth + tone


def sfx_enemy_hurt(base=720, end=330, dur=0.32):
    """Devil yelp: buzzy falling chirp with fast vibrato + small impact."""
    t = t_axis(dur)
    f = (base + (end - base) * (t / dur) ** 0.6) * (1 + 0.05 * np.sin(2 * np.pi * 28 * t))
    yelp = fft_filter(square(f, dur, 0.3), 150, 3000) * env_adsr(dur, 0.005, 0.08, 0.55, 0.1)
    hit = onepole_sweep(noise(0.08), 2000) * np.exp(-t_axis(0.08) / 0.015)
    return mix(0.5 * yelp, hit)


def sfx_boss_hurt():
    """Diablo mayor hurt: low, growling version with a sub layer."""
    dur = 0.5
    t = t_axis(dur)
    sub = np.sin(phase_of(90 - 40 * t / dur, len(t))) * env_adsr(dur, 0.005, 0.1, 0.6, 0.15)
    return mix(sfx_enemy_hurt(320, 120, dur), 0.6 * sub)


def sfx_player_hurt():
    """The son of Cantuna is hit: body thud, cloth, short low 'uh' tone."""
    t = t_axis(0.35)
    thud = np.sin(phase_of(60 + 60 * np.exp(-t / 0.025), len(t))) * np.exp(-t / 0.08)
    smack = onepole_sweep(noise(0.35), 1500) * np.exp(-t / 0.02)
    uh = fft_filter(tri(170 - 40 * t / 0.35, 0.35), 100, 900) * env_adsr(0.35, 0.02, 0.1, 0.5, 0.1)
    return thud + 1.1 * smack + at(0.35 * uh, 0.03)[:len(t)]


def sfx_critico():
    """Weak point / critical: bright quick rising two-note chime with sparkle."""
    def ping(f, d=0.3):
        tt = t_axis(d)
        return (np.sin(2 * np.pi * f * tt) + 0.3 * np.sin(2 * np.pi * 2 * f * tt)) * env_exp(d, 0.09, 0.002)
    sparkle = fft_filter(noise(0.3), 5000, 10000) * env_exp(0.3, 0.07) * 0.3
    return mix(0.6 * ping(1318.5), at(0.7 * ping(1760, 0.4), 0.07), at(sparkle, 0.05))


def sfx_quemadura():
    """Burn tick: crackle and low flame flutter."""
    dur = 0.5
    t = t_axis(dur)
    fl = fft_filter(noise(dur), 100, 900) * (0.6 + 0.4 * np.sin(2 * np.pi * 11 * t)) * np.sin(np.pi * t / dur)
    crack = np.zeros(len(t))
    for _ in range(18):
        i = int(rng.uniform(0, dur - 0.02) * SR)
        c = fft_filter(noise(0.01), 1500, 7000) * np.exp(-t_axis(0.01) / 0.002)
        crack[i:i + len(c)] += c[:len(crack) - i] * rng.uniform(0.3, 1.0)
    return 0.6 * fl + 0.7 * crack


def sfx_enemy_attack():
    """Claw swipe: fast bright whoosh with a scratchy edge."""
    sw = whoosh(0.18, 800, 5000, 1.0)
    scr = fft_filter(noise(0.08), 2500, 8000) * np.exp(-t_axis(0.08) / 0.02)
    return mix(sw, at(0.6 * scr, 0.1))


def sfx_enemy_charge():
    """Charging up: rising growl, amplitude-rumbled."""
    dur = 0.7
    t = t_axis(dur)
    f = 65 + 55 * (t / dur) ** 1.5
    g = fft_filter(saw(f, dur) + 0.5 * saw(f * 1.5, dur), 40, 900)
    g *= (0.6 + 0.4 * np.sin(2 * np.pi * 23 * t)) * env_adsr(dur, 0.15, 0.2, 0.9, 0.12)
    return g


def sfx_susto():
    """Scare: eerie descending warble with whisper noise."""
    dur = 0.9
    t = t_axis(dur)
    f = 900 * np.exp(-t / 0.5) + 220
    v = 1 + 0.04 * np.sin(2 * np.pi * 7 * t)
    w = np.sin(phase_of(f * v, len(t))) + np.sin(phase_of(f * v * 1.06, len(t)))
    ring = w * np.sin(2 * np.pi * 37 * t)
    whisper = fft_filter(noise(dur), 1500, 5000) * 0.25
    return (0.5 * w + 0.3 * ring + whisper) * env_adsr(dur, 0.05, 0.3, 0.7, 0.3)


def sfx_huir():
    """Flee: quick accelerating steps and a whoosh away."""
    out = np.zeros(int(0.6 * SR))
    for k, p in enumerate((0.0, 0.11, 0.2, 0.27, 0.33)):
        s = step_stone(k % 4) * (1 - k * 0.12)
        i = int(p * SR)
        out[i:i + len(s)] += s[:len(out) - i]
    return mix(out, at(whoosh(0.3, 300, 1500, 0.5), 0.25))


def sfx_huir_falla():
    """Flee fails: two steps and a stumble thud."""
    t = t_axis(0.25)
    thud = np.sin(phase_of(55 + 50 * np.exp(-t / 0.03), len(t))) * np.exp(-t / 0.08)
    cloth = fft_filter(noise(0.25), 150, 900) * np.exp(-t / 0.05)
    return mix(step_stone(0), at(step_stone(2), 0.1), at(thud + 0.7 * cloth, 0.2))


def sfx_cambio_jefe():
    """Boss changes colour: rising shimmering tone."""
    dur = 0.65
    t = t_axis(dur)
    f = 180 * 2 ** (2.2 * t / dur)
    tone = fft_filter(square(f, dur, 0.25) + saw(f * 1.5, dur) * 0.5, 100, 3000)
    shimmer = sum(np.sin(2 * np.pi * f * k * t) / k for k in (2, 3, 4)) * 0.3
    return (0.5 * tone + shimmer) * env_adsr(dur, 0.05, 0.2, 0.8, 0.2)


def sfx_victoria():
    """Victory stinger: charango strum and quena rising to a bright A (picardy third)."""
    out = np.zeros(int(2.6 * SR))
    def add(x, p, g):
        i = int(p * SR)
        out[i:i + len(x)] += x[:len(out) - i] * g
    for k, m in enumerate([48, 55, 60, 64, 67]):        # C major strum
        add(charango(midi(m + 12), 1.0), 0.0 + k * 0.015, 0.25)
    for k, m in enumerate([45, 52, 57, 61, 64]):        # A major strum
        add(charango(midi(m + 12), 1.8), 0.45 + k * 0.015, 0.28)
    for p, m, d in ((0.0, 72, 0.15), (0.15, 76, 0.15), (0.3, 79, 0.15), (0.45, 81, 1.6)):
        add(quena(midi(m), d + 0.05), p, 0.4)
    add(bombo(0.5), 0.45, 0.5)
    add(chacchas(0.15), 0.45, 0.5)
    return reverb(out, wet=0.25, fb=0.8)


def sfx_derrota():
    """Defeat stinger: slow descending organ line with a low bell."""
    out = np.zeros(int(2.8 * SR))
    for k, m in enumerate([57, 55, 52, 45]):
        x = organ(midi(m), 0.75 if k < 3 else 1.4)
        i = int(k * 0.5 * SR)
        out[i:i + len(x)] += x[:len(out) - i] * 0.5
    b = bell(midi(45), 2.8)
    out[:len(b)] += b[:len(out)] * 0.4
    t = np.arange(len(out)) / SR
    out *= np.clip((2.8 - t) / 0.8, 0, 1)
    return reverb(out, wet=0.35, size=1.3, fb=0.85)


# =============================================================== objects, doors, boss room

def _chime_notes(notes, gap=0.07, dur=0.6, gain=0.5):
    """Small bright arpeggio (quena-like sine bells) used as the 'you got it' reward."""
    out = np.zeros(int((gap * len(notes) + dur) * SR))
    for k, m in enumerate(notes):
        tt = t_axis(dur)
        f = midi(m)
        x = (np.sin(2 * np.pi * f * tt) + 0.3 * np.sin(2 * np.pi * 2 * f * tt)) * env_exp(dur, dur / 3.5, 0.004)
        i = int(k * gap * SR)
        out[i:i + len(x)] += x[:len(out) - i] * gain
    return out


def _resonate(exc, modes, length=0.08):
    """Excite a bank of decaying sines (wood/iron body) with an excitation signal."""
    tt = t_axis(length)
    ir = sum(a * np.sin(2 * np.pi * f * tt) * np.exp(-tt / d) for f, a, d in modes)
    n = len(exc) + len(ir) - 1
    return np.fft.irfft(np.fft.rfft(exc, n) * np.fft.rfft(ir, n), n)[:len(exc)]


WOOD = [(170, 1.0, 0.05), (390, 0.7, 0.03), (820, 0.45, 0.02), (1460, 0.25, 0.012)]
IRON = [(620, 0.8, 0.06), (1530, 0.6, 0.05), (2710, 0.5, 0.04), (4100, 0.3, 0.03)]


def creak(dur, rate0, rate1, modes=WOOD, jitter=0.25):
    """Door hinge creak: stick-slip friction pulses at a drifting rate, through a wooden body."""
    exc = np.zeros(int(dur * SR))
    t, k = 0.0, 0
    while t < dur:
        r = rate0 + (rate1 - rate0) * (t / dur) + 15 * np.sin(2 * np.pi * 1.3 * t)
        i = int(t * SR)
        exc[i] += rng.uniform(0.5, 1.0)
        t += (1.0 / max(r, 5)) * (1 + rng.uniform(-jitter, jitter))
        k += 1
    x = _resonate(exc, modes)
    shape = np.sin(np.pi * np.clip(t_axis(dur) / dur, 0, 1)) ** 0.5
    return x * shape


def wood_thud(dur=0.4, low=60):
    t = t_axis(dur)
    body = np.sin(phase_of(low + low * np.exp(-t / 0.02), len(t))) * np.exp(-t / 0.12)
    knock = _resonate(fft_filter(noise(0.01), 100, 3000), WOOD, 0.1)
    return mix(body, 0.5 * knock)


def sfx_recoger_cerbatana():
    """Pick up the blowgun: hollow reed knocks + a short breathy quena phrase (motif start)."""
    knock = mix(_resonate(fft_filter(noise(0.006), 200, 4000), [(520, 1, 0.03), (1560, 0.5, 0.02)], 0.08),
                at(_resonate(fft_filter(noise(0.006), 200, 4000), [(610, 1, 0.03), (1830, 0.5, 0.02)], 0.08), 0.07))
    phrase = mix(quena(midi(69), 0.14), at(quena(midi(72), 0.14), 0.12), at(quena(midi(76), 0.45), 0.24))
    return mix(0.9 * knock, at(0.5 * phrase, 0.12))


def sfx_recoger_agua():
    """Pick up holy water: glass clink + bright major chime (A major: holy)."""
    t = t_axis(0.25)
    clink = sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t / d)
                for f, a, d in ((2637, 1.0, 0.05), (3950, 0.6, 0.04), (5274, 0.35, 0.03)))
    slosh = onepole_sweep(noise(0.3), 900) * np.sin(np.pi * t_axis(0.3) / 0.3) * 0.3
    return mix(0.5 * clink, at(slosh, 0.03), at(_chime_notes([81, 85, 88, 93], 0.08, 0.8, 0.45), 0.1))


def sfx_recoger_fuego():
    """Take the fire of the chalice: ignition whoosh, crackles, warm chime."""
    ign = whoosh(0.35, 150, 2500, 0.9)
    crack = np.zeros(int(0.8 * SR))
    for _ in range(20):
        p = rng.uniform(0.05, 0.75)
        i = int(p * SR)
        c = fft_filter(noise(0.01), 1500, 7000) * np.exp(-t_axis(0.01) / 0.002)
        crack[i:i + len(c)] += c[:len(crack) - i] * rng.uniform(0.2, 0.8)
    return mix(ign, 0.6 * crack, at(_chime_notes([69, 76, 81], 0.09, 0.7, 0.4), 0.18))


def sfx_recoger():
    """Any other item: charango pluck arpeggio (motif notes)."""
    out = np.zeros(int(0.9 * SR))
    for k, m in enumerate([69, 72, 76, 81]):
        x = charango(midi(m), 0.8)
        i = int(k * 0.06 * SR)
        out[i:i + len(x)] += x[:len(out) - i] * 0.5
    return out


def sfx_interactuar():
    """Generic interaction (lantern, brick, plank...): soft wooden tick."""
    return mix(_resonate(fft_filter(noise(0.005), 300, 5000), [(880, 1, 0.025), (2100, 0.4, 0.015)], 0.08),
               np.zeros(int(0.15 * SR)))


def sfx_bloqueado():
    """Missing something: two dull low thunks."""
    a = wood_thud(0.18, 70)
    return mix(a, at(0.8 * wood_thud(0.18, 62), 0.11))


def sfx_puerta():
    """Ordinary church door: short creak + soft thud."""
    return mix(0.8 * creak(0.5, 60, 110), at(wood_thud(0.35, 55), 0.45))


def sfx_puerta_cerrada():
    """Locked door: iron latch rattles against the wood."""
    out = np.zeros(int(0.5 * SR))
    for p, v in ((0.0, 1.0), (0.07, 0.7), (0.15, 0.9), (0.22, 0.5)):
        hit = _resonate(fft_filter(noise(0.004), 500, 8000), IRON, 0.12) * v
        thump = wood_thud(0.12, 80) * 0.4 * v
        i = int(p * SR)
        x = mix(hit, thump)
        out[i:i + len(x)] += x[:len(out) - i]
    return out


def sfx_puerta_jefe():
    """Final boss door: long, slow heavy creak, deep wood/stone boom, low rumble."""
    dur = 2.6
    cr = mix(creak(1.7, 25, 70, jitter=0.35), at(0.5 * creak(0.6, 80, 40), 1.2))
    boom = wood_thud(1.2, 38)
    stone = fft_filter(noise(0.6), 40, 400) * np.exp(-t_axis(0.6) / 0.15)
    rumble = fft_filter(noise(dur), 25, 160) * np.sin(np.pi * t_axis(dur) / dur) * 0.5
    out = mix(cr, at(mix(boom, 0.7 * stone), 1.75), rumble)
    return reverb(out, wet=0.35, size=1.3, fb=0.86)


def sfx_entrada_jefe():
    """Entering the Diablo mayor's hall: low bell toll, dark organ chord (Am + Bb), rumble, low motif."""
    dur = 5.0
    out = np.zeros(int(dur * SR))
    def add(x, p, g):
        i = int(p * SR)
        out[i:i + len(x)] += x[:len(out) - i] * g
    add(bell(midi(33), 5.0), 0.0, 0.9)
    for m in (33, 45, 52, 57):
        add(organ(midi(m), 2.0, full=True), 0.15, 0.22)
    for m in (34, 46, 53, 58):                       # phrygian b2: the devil's shadow
        add(organ(midi(m), 2.6, full=True), 1.9, 0.2)
    for b, m, d in MOTIF[:4]:
        add(quena(midi(m - 24), d * 0.45), 0.6 + b * 0.45, 0.35)
    add(fft_filter(noise(dur), 20, 140) * np.sin(np.pi * t_axis(dur) / dur), 0.0, 0.5)
    tt = np.arange(len(out)) / SR
    out *= np.clip((dur - tt) / 1.2, 0, 1)
    return reverb(out, wet=0.4, size=1.35, fb=0.87)


# =============================================================== writers + checks

def write_wav(path, x, sr=SR):
    x = np.clip(x, -1, 1)
    data = (x * 32767).astype("<i2").tobytes()
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(data)


def write_music(name, x):
    try:
        import soundfile as sf
        path = os.path.join(OUT_MUSIC, name + ".ogg")
        sf.write(path, x.astype(np.float32), SR, format="OGG", subtype="VORBIS",
                 compression_level=OGG_LEVEL)
    except ImportError:
        path = os.path.join(OUT_MUSIC, name + ".wav")
        write_wav(path, x)
    return path


def report(path, x, loop=False):
    peak = np.max(np.abs(x))
    db = 20 * np.log10(peak) if peak > 0 else -99
    info = "%-34s %6.2fs peak %5.1f dBFS start %.3f end %.3f %6.1f KB" % (
        os.path.relpath(path, ROOT), len(x) / SR, db, abs(x[0]), abs(x[-1]), os.path.getsize(path) / 1024)
    if loop:
        info += "  seam |last-first| %.4f" % abs(x[-1] - x[0])
    print(info)


SFX = {
    "golpe": sfx_golpe, "cerbatana": sfx_cerbatana, "dardo_fuego": sfx_dardo_fuego,
    "lanzar": sfx_throw, "agua_bendita": sfx_agua_bendita, "defender": sfx_defender,
    "bloqueo": sfx_bloqueo, "diablito_herido": sfx_enemy_hurt, "jefe_herido": sfx_boss_hurt,
    "jugador_herido": sfx_player_hurt, "critico": sfx_critico, "quemadura": sfx_quemadura,
    "zarpazo": sfx_enemy_attack, "carga": sfx_enemy_charge, "susto": sfx_susto,
    "huir": sfx_huir, "huir_falla": sfx_huir_falla, "cambio_jefe": sfx_cambio_jefe,
    "victoria": sfx_victoria, "derrota": sfx_derrota,
    # objects, doors, boss room
    "recoger_cerbatana": sfx_recoger_cerbatana, "recoger_agua_bendita": sfx_recoger_agua,
    "recoger_dardo_fuego": sfx_recoger_fuego, "recoger": sfx_recoger, "interactuar": sfx_interactuar,
    "bloqueado": sfx_bloqueado, "puerta": sfx_puerta, "puerta_cerrada": sfx_puerta_cerrada,
    "puerta_jefe": sfx_puerta_jefe, "entrada_jefe": sfx_entrada_jefe,
}
MUSIC = {"explorar": music_explore, "combate": music_combat, "jefe": music_boss, "intro": music_intro,
         "final": music_final}


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else "all"
    for d in (OUT_SFX, OUT_STEPS, OUT_MUSIC):
        os.makedirs(d, exist_ok=True)
    if what in ("all", "sfx"):
        for v in range(4):
            x = normalize(step_stone(v), 0.5)          # steps are soft (-6 dB)
            p = os.path.join(OUT_STEPS, "step_stone_%d.wav" % (v + 1))
            write_wav(p, x)
            report(p, x)
        for name, fn in SFX.items():
            x = fade_edges(normalize(fn()), 0.001, 0.02)
            p = os.path.join(OUT_SFX, name + ".wav")
            write_wav(p, x)
            report(p, x)
    if what in ("all", "music"):
        for name, fn in MUSIC.items():
            x = normalize(fn())
            p = write_music(name, x)
            report(p, x, loop=True)
    elif what in MUSIC:
        # One track only (e.g. "final"): own fixed seed, the other files are not touched.
        # Note: Ogg files are never byte-identical between encodes (random stream serial),
        # so regenerate only the track you are changing.
        global rng
        rng = np.random.default_rng(1531 + list(MUSIC).index(what))
        x = normalize(MUSIC[what]())
        p = write_music(what, x)
        report(p, x, loop=True)


if __name__ == "__main__":
    main()
