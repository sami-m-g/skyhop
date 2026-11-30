"""Skyhop sound effects: every id in AudioService.SFX_PATHS (docs/ASSET_CONTRACT.md §E).

A cohesive "chiptune-plus" set: pulse/triangle/noise chip voices layered with FM bells,
filtered noise transients, sub thumps and a small shared room. Every sound is rendered
mono at 44.1 kHz / 16-bit (WAV preview in /tmp/skyhop-preview/audio) and encoded to
assets/audio/sfx/<id>.ogg.

Loudness: each sound is K-weighted and measured by its loudest 100 ms window (a
"momentary" measure, so short transients like stomp and kick are not underestimated the
way an integrated measure does), gained to its target (gameplay hits all within about
+-1 dB of each other, quieter for secondary, UI and tiny repeated ticks), then
peak-limited to CEILING_DB so nothing clips after encoding.

Deterministic: every noise source has a fixed seed. Run: tools/.venv/bin/python
tools/audio/gen_sfx.py [id ...]   (no ids = all)
"""

from __future__ import annotations

import math
import pathlib
import sys
from typing import Callable

import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import synth as sy  # noqa: E402

CEILING_DB = -1.5
# Targets for the loudest 100 ms (K-weighted) window. Music loops peak around -17.5 dBFS
# over 400 ms windows (before the 0.7 default music volume), so gameplay hits sit
# clearly on top of the mix.
GAMEPLAY = -10.5
SOFT = -13.5
UI = -16.5
TICK = -17.5

Sfx = Callable[[], np.ndarray]
REGISTRY: dict[str, tuple[Sfx, float]] = {}


def sfx(sfx_id: str, target: float = GAMEPLAY) -> Callable[[Sfx], Sfx]:
    def wrap(fn: Sfx) -> Sfx:
        REGISTRY[sfx_id] = (fn, target)
        return fn
    return wrap


# --------------------------------------------------------------------------- helpers
def n_of(x: np.ndarray) -> int:
    return len(x)


def env_exp(dur: float, time: float, attack: float = 0.002) -> np.ndarray:
    """Fast attack + exponential decay."""
    n = sy.samples(dur)
    e = sy.decay(n, time)
    na = min(n, sy.samples(attack))
    if na:
        e[:na] *= np.linspace(0, 1, na)
    return e


def tone(freq: sy.FloatOrArray, dur: float, wave: str = "pulse", duty: float = 0.25) -> np.ndarray:
    f = sy._freq_array(freq, dur)
    if wave == "pulse":
        return sy.pulse(f, duty=duty)
    if wave == "tri":
        return sy.triangle(f, steps=16)
    if wave == "sine":
        return sy.sine(f)
    if wave == "saw":
        return sy.saw(f)
    raise ValueError(wave)


def blip(note: str | float, dur: float, decay_time: float, duty: float = 0.25,
         cutoff: float = 6500.0, wave: str = "pulse") -> np.ndarray:
    f = sy.hz(note) if isinstance(note, str) else float(note)
    x = tone(f, dur, wave, duty)
    return sy.lowpass(x, cutoff) * env_exp(dur, decay_time)


def bell(note: str | float, dur: float, time: float, ratio: float = 3.5,
         index: float = 2.2) -> np.ndarray:
    f = sy.hz(note) if isinstance(note, str) else float(note)
    n = sy.samples(dur)
    return sy.fm(f, dur, ratio, index * sy.decay(n, time * 0.35)) * env_exp(dur, time)


def thump(f0: float, f1: float, dur: float, time: float) -> np.ndarray:
    """Pitched-down sine body for weight (kicks, landings, impacts)."""
    f = sy.slide(f0, f1, dur)
    return sy.drive(sy.sine(f) * env_exp(dur, time, 0.001), 1.4)


def click(dur: float = 0.012, seed: int = 1, low: float = 2500.0,
          high: float = 12000.0) -> np.ndarray:
    return sy.bandpass(sy.noise(dur, seed), low, high) * env_exp(dur, dur * 0.7, 0.0005)


def noise_burst(dur: float, time: float, low: float, high: float, seed: int,
                color: str = "white") -> np.ndarray:
    return sy.bandpass(sy.noise(dur, seed, color), low, high) * env_exp(dur, time, 0.001)


def sweep_noise(dur: float, c0: float, c1: float, seed: int, time: float) -> np.ndarray:
    """Noise through a moving low-pass (whooshes, squish)."""
    cut = sy.slide(c0, c1, dur)
    return sy.lowpass(sy.noise(dur, seed), cut, passes=2) * env_exp(dur, time, 0.003)


def seq(*parts: tuple[float, np.ndarray, float]) -> np.ndarray:
    """Place (at_seconds, signal, gain) parts into one mono buffer."""
    out = np.zeros(1)
    for at, x, gain in parts:
        out = sy.place(out, sy.to_mono(x), at, gain)
    return out


def room(x: np.ndarray, mix: float = 0.12, tail: float = 0.35, size: float = 0.35) -> np.ndarray:
    """The shared small 'chiptune-plus' room; folded back to mono content."""
    return sy.to_mono(sy.reverb(x, mix=mix, size=size, damp=4500.0, tail=tail))


def echo(x: np.ndarray, time: float = 0.09, feedback: float = 0.3, mix: float = 0.3) -> np.ndarray:
    return sy.delay(x, time, feedback, mix, tone=3500.0)


# --------------------------------------------------------------------------- loudness
def _k_weight(x: np.ndarray) -> np.ndarray:
    """Approximate ITU K-weighting: high-pass ~60 Hz, +4 dB shelf above ~1.5 kHz."""
    y = sy.highpass(sy.highpass(x, 60.0), 60.0)
    return y + 0.58 * sy.highpass(y, 1500.0)


def loudness(x: np.ndarray, window: float = 0.1) -> float:
    """Momentary loudness: the loudest `window`-second K-weighted block (10 ms hop).
    Sounds shorter than the window are measured as if padded with silence."""
    k = _k_weight(sy.to_mono(x)).astype(np.float64)
    n = sy.samples(window)
    if len(k) < n:
        k = np.concatenate([k, np.zeros(n - len(k))])
    acc = np.concatenate([[0.0], np.cumsum(k * k)])
    starts = np.arange(0, len(k) - n + 1, max(1, sy.samples(0.01)))
    power = float(np.max((acc[starts + n] - acc[starts]) / n))
    return -0.691 + 10 * math.log10(max(power, 1e-12))


def trim_tail(x: np.ndarray, floor_db: float = -56.0) -> np.ndarray:
    level = np.abs(x)
    above = np.nonzero(level > sy.db(floor_db) * max(float(level.max()), 1e-9))[0]
    end = int(above[-1]) + sy.samples(0.01) if len(above) else len(x)
    return x[: min(len(x), end)]


def master(x: np.ndarray, target: float) -> np.ndarray:
    y = sy.highpass(sy.to_mono(x), 25.0)
    y = trim_tail(y)
    y = sy.normalize(y, -6.0)
    gain = 0.0
    out = y
    for _ in range(6):  # the limiter's soft knee shifts loudness, so solve for the pre-gain
        out = sy.limiter(y * sy.db(gain), CEILING_DB, release=0.05)
        miss = target - loudness(out)
        if abs(miss) < 0.1:
            break
        gain += miss
    return sy.fade(out, 0.0005, 0.006)


# --------------------------------------------------------------------------- movement
@sfx("jump")
def jump() -> np.ndarray:
    d = 0.17
    f = sy.slide(sy.hz("D5"), sy.hz("A6"), d)
    duty = np.linspace(0.25, 0.125, sy.samples(d))
    lead = sy.lowpass(sy.pulse(f, duty=duty), 7000) * env_exp(d, 0.16)
    sub = sy.triangle(f / 2, steps=16) * env_exp(d, 0.09) * 0.5
    air = noise_burst(0.03, 0.02, 2500, 11000, seed=11) * 0.35
    return room(seq((0, lead, 0.8), (0, sub, 1.0), (0, air, 1.0)), 0.08)


@sfx("jump_big")
def jump_big() -> np.ndarray:
    d = 0.22
    f = sy.slide(sy.hz("G4"), sy.hz("E6"), d)
    a = sy.pulse(f, duty=0.5) * 0.6 + sy.pulse(f * 1.006, duty=0.25) * 0.5
    lead = sy.lowpass(a, 5200) * env_exp(d, 0.2)
    sub = sy.triangle(f / 2, steps=16) * env_exp(d, 0.14) * 0.7
    body = thump(140, 70, 0.08, 0.06) * 0.5
    air = noise_burst(0.04, 0.025, 1800, 9000, seed=12) * 0.4
    return room(seq((0, lead, 0.75), (0, sub, 1), (0, body, 1), (0, air, 1)), 0.1)


@sfx("double_jump")
def double_jump() -> np.ndarray:
    # Brighter, airier sibling of "jump": a quick two-step upward flick plus a whoosh, so
    # the second jump is audibly distinct without being louder.
    d = 0.16
    f1 = sy.slide(sy.hz("A5"), sy.hz("E6"), 0.06)
    f2 = sy.slide(sy.hz("E6"), sy.hz("B6"), d - 0.05)
    flick = np.concatenate([sy.pulse(f1, duty=0.25), sy.pulse(f2, duty=0.125)])
    lead = sy.lowpass(flick, 8000) * env_exp(len(flick) / sy.SR, 0.12)
    sparkle = sy.triangle(sy.slide(sy.hz("E7"), sy.hz("B7"), 0.08), steps=16) * env_exp(0.08, 0.05)
    whoosh = sweep_noise(0.12, 1800, 7000, seed=13, time=0.09) * 0.45
    return room(seq((0, lead, 0.75), (0.03, sparkle, 0.25), (0, whoosh, 1.0)), 0.1)


@sfx("land", TICK)
def land() -> np.ndarray:
    body = thump(130, 55, 0.09, 0.05)
    dust = sweep_noise(0.08, 2400, 500, seed=21, time=0.05) * 0.6
    return seq((0, body, 1.0), (0.002, dust, 1.0))


@sfx("skid", SOFT)
def skid() -> np.ndarray:
    d = 0.2
    rattle = sy.sample_hold_noise(d, 2600, seed=31)
    scrape = sy.lowpass(sy.bandpass(rattle, 700, 4500), 7000)
    am = 0.65 + 0.35 * np.sign(np.sin(2 * np.pi * 38 * sy.t_axis(sy.samples(d))))
    scrape = scrape * am * sy.adsr(d, 0.006, 0.05, 0.6, 0.09)
    squeak = sy.lowpass(sy.pulse(sy.slide(1500, 1100, d), duty=0.125), 5000)
    squeak = squeak * sy.adsr(d, 0.004, 0.06, 0.4, 0.1) * 0.25
    return seq((0, scrape, 1.0), (0, squeak, 1.0))


# --------------------------------------------------------------------------- pickups
@sfx("coin")
def coin() -> np.ndarray:
    a = blip("B5", 0.07, 0.25, duty=0.5, cutoff=9000)
    b = blip("E6", 0.42, 0.3, duty=0.25, cutoff=9000)
    sparkle = bell("E7", 0.35, 0.22, ratio=2.0, index=1.2) * 0.35
    ping = bell("B6", 0.06, 0.05, ratio=3.0, index=1.0) * 0.3
    x = seq((0, a, 0.8), (0, ping, 1), (0.065, b, 0.8), (0.065, sparkle, 1))
    return room(echo(x, 0.085, 0.22, 0.22), 0.1)


@sfx("one_up")
def one_up() -> np.ndarray:
    notes = ["G5", "C6", "E6", "G6", "C7"]
    step = 0.065
    parts: list[tuple[float, np.ndarray, float]] = []
    for i, nt in enumerate(notes):
        last = i == len(notes) - 1
        dur = 0.45 if last else 0.09
        parts.append((i * step, blip(nt, dur, 0.3 if last else 0.08, duty=0.25, cutoff=8000), 0.7))
        parts.append((i * step, bell(nt, dur, 0.25, ratio=2.0, index=1.0), 0.25))
    t_end = (len(notes) - 1) * step
    parts.append((t_end, bell("G7", 0.6, 0.45, ratio=3.5, index=1.5), 0.3))
    parts.append((t_end, sy.triangle(sy.hz("C5"), 0.3, steps=16) * env_exp(0.3, 0.25), 0.5))
    return room(echo(seq(*parts), 0.11, 0.25, 0.25), 0.14, 0.5)


@sfx("power_seed_appear", SOFT)
def power_seed_appear() -> np.ndarray:
    d = 0.5
    base = sy.slide(sy.hz("C4"), sy.hz("C5"), d)
    stepped = sy.arpeggio(1.0, [0, 4, 7, 12], d, rate=24.0) * base
    sprout = sy.lowpass(sy.pulse(stepped, duty=0.25), 4500) * sy.adsr(d, 0.01, 0.1, 0.7, 0.15)
    wobble = sy.triangle(sy.vibrato(base, depth_cents=60, rate=14, delay=0.0), steps=16)
    wobble = wobble * sy.adsr(d, 0.02, 0.1, 0.6, 0.2) * 0.5
    shimmer = bell("C7", 0.35, 0.25, ratio=2.0, index=1.0) * 0.25
    return room(seq((0, sprout, 0.7), (0, wobble, 1), (0.3, shimmer, 1)), 0.15, 0.45)


@sfx("power_up")
def power_up() -> np.ndarray:
    # Rising major arpeggios climbing an octave and a half, then a bell bloom.
    roots = ["C5", "E5", "G5", "C6"]
    step = 0.075
    parts: list[tuple[float, np.ndarray, float]] = []
    for i, r in enumerate(roots):
        arp = sy.arpeggio(sy.hz(r), [0, 4, 7, 12], step + 0.02, rate=55.0)
        body = sy.lowpass(sy.pulse(arp, duty=0.25), 7500) * sy.adsr(step + 0.02, 0.002, 0.03, 0.75, 0.02)
        parts.append((i * step, body, 0.6))
        parts.append((i * step, sy.triangle(sy.hz(r) / 2, step, steps=16) * env_exp(step, 0.2), 0.45))
    end = len(roots) * step
    parts.append((end, bell("C7", 0.5, 0.4, ratio=2.0, index=1.4), 0.4))
    parts.append((end, bell("G7", 0.45, 0.35, ratio=3.5, index=1.0), 0.2))
    parts.append((end, blip("C6", 0.4, 0.28, duty=0.125, cutoff=8000), 0.4))
    for k, nt in enumerate(["E7", "G7", "C8"]):
        parts.append((end + 0.05 + k * 0.05, bell(nt, 0.2, 0.12, ratio=1.0, index=0.6), 0.15))
    return room(echo(seq(*parts), 0.1, 0.25, 0.22), 0.14, 0.5)


@sfx("power_down")
def power_down() -> np.ndarray:
    d = 0.5
    base = sy.slide(sy.hz("G5"), sy.hz("C4"), d)
    arp = sy.arpeggio(1.0, [12, 7, 3, 0], d, rate=22.0) * base / 2
    lead = sy.lowpass(sy.pulse(arp, duty=0.5), sy.slide(6000, 1200, d)) * sy.adsr(d, 0.003, 0.05, 0.8, 0.2)
    sub = sy.triangle(base / 4, steps=16) * sy.adsr(d, 0.003, 0.05, 0.7, 0.2) * 0.6
    return room(seq((0, lead, 0.7), (0, sub, 1)), 0.12, 0.4)


# --------------------------------------------------------------------------- enemies
@sfx("stomp")
def stomp() -> np.ndarray:
    body = thump(220, 55, 0.16, 0.08)
    d = 0.12
    squish_f = sy.slide(520, 180, d) * (1 + 0.12 * np.sin(2 * np.pi * 45 * sy.t_axis(sy.samples(d))))
    squish = sy.lowpass(sy.pulse(squish_f, duty=0.25), 2200) * env_exp(d, 0.1) * 0.5
    goo = sweep_noise(0.1, 3500, 300, seed=41, time=0.08) * 0.5
    snap = click(0.01, seed=42, low=1500) * 0.6
    return room(seq((0, snap, 1), (0, body, 1), (0.004, squish, 1), (0.006, goo, 1)), 0.08)


@sfx("kick")
def kick() -> np.ndarray:
    snap = click(0.015, seed=51, low=1800) * 0.8
    whack = sy.lowpass(sy.pulse(sy.slide(260, 900, 0.07), duty=0.125), 6000) * env_exp(0.07, 0.06)
    body = thump(170, 60, 0.12, 0.07)
    zip_ = sweep_noise(0.09, 1500, 7000, seed=52, time=0.07) * 0.35
    return room(seq((0, snap, 1), (0, body, 0.9), (0, whack, 0.5), (0.01, zip_, 1)), 0.08)


@sfx("enemy_hit")
def enemy_hit() -> np.ndarray:
    d = 0.2
    f = sy.slide(1100, 140, d)
    zap = sy.bitcrush(sy.pulse(f, duty=0.5), bits=5) * env_exp(d, 0.18)
    burst = sy.lowpass(noise_burst(0.07, 0.05, 700, 6000, seed=61), 7000) * 0.7
    body = thump(180, 60, 0.12, 0.08) * 0.8
    return room(seq((0, burst, 1), (0, body, 1), (0, sy.lowpass(zap, 5000), 0.55)), 0.1)


@sfx("shell_bounce", -12.0)
def shell_bounce() -> np.ndarray:
    tonk = bell(330, 0.18, 0.12, ratio=1.41, index=2.5)
    knock = thump(240, 120, 0.08, 0.04) * 0.7
    tick = click(0.008, seed=71, low=2000) * 0.5
    return room(seq((0, tick, 1), (0, knock, 1), (0, tonk, 0.5)), 0.1)


@sfx("throw", SOFT)
def throw() -> np.ndarray:
    # A soft "fwip": a short rising tonal body with a band-limited air layer (no hiss above
    # ~5 kHz, since powered players spam it).
    d = 0.14
    whoosh = sy.bandpass(sy.noise(d, 81), 1200, 4200)
    cut = np.concatenate([sy.slide(900, 4500, d * 0.4), sy.slide(4500, 1400, d * 0.6)])
    whoosh = sy.lowpass(whoosh[: len(cut)], cut, passes=2) * sy.adsr(d, 0.015, 0.05, 0.4, 0.07)
    fwip_f = sy.slide(520, 1250, 0.09)
    fwip = sy.lowpass(sy.pulse(fwip_f, duty=0.25), 3200) * env_exp(0.09, 0.06, 0.004)
    body = sy.triangle(fwip_f / 2, steps=16) * env_exp(0.09, 0.05) * 0.5
    return sy.lowpass(seq((0, whoosh, 0.6), (0, fwip, 0.55), (0, body, 1.0)), 5500)


# --------------------------------------------------------------------------- blocks
@sfx("bump")
def bump() -> np.ndarray:
    body = thump(190, 85, 0.14, 0.08)
    wood = sy.triangle(sy.slide(330, 250, 0.1), steps=16) * env_exp(0.1, 0.06) * 0.45
    knock = noise_burst(0.03, 0.015, 500, 3500, seed=91) * 0.7
    return room(seq((0, knock, 1), (0, body, 1), (0, wood, 1)), 0.1)


@sfx("brick_break")
def brick_break() -> np.ndarray:
    d = 0.34
    rate = sy.slide(9000, 700, d)
    crunch = np.concatenate([
        sy.sample_hold_noise(0.02, float(r), seed=100 + i)
        for i, r in enumerate(rate[:: sy.samples(0.02)])
    ])[: sy.samples(d)]
    crunch = sy.bitcrush(crunch, bits=4) * env_exp(d, 0.26, 0.001)
    crunch = sy.lowpass(crunch, 7000)
    boom = thump(150, 38, 0.3, 0.18)
    rng = np.random.default_rng(102)
    parts: list[tuple[float, np.ndarray, float]] = [(0, crunch, 0.75), (0, boom, 1.0)]
    for k in range(6):
        at = 0.05 + float(rng.uniform(0, 0.22))
        pebble = blip(float(rng.uniform(900, 2200)), 0.03, 0.02, duty=0.5, cutoff=5000)
        parts.append((at, pebble, 0.22 * (1 - k * 0.1)))
        parts.append((at, click(0.01, seed=110 + k, low=2500), 0.25))
    return room(seq(*parts), 0.12, 0.4)


# --------------------------------------------------------------------------- props
@sfx("spring")
def spring() -> np.ndarray:
    d = 0.42
    t = sy.t_axis(sy.samples(d))
    rise = sy.slide(160, 520, d)
    wob = 1 + 0.16 * np.sin(2 * np.pi * 16 * t) * np.exp(-t / 0.18)
    f = rise * wob
    body = sy.triangle(f, steps=16) * 0.8 + sy.lowpass(sy.pulse(f, duty=0.25), 2500) * 0.35
    body = body * sy.adsr(d, 0.002, 0.08, 0.65, 0.22)
    clank = thump(260, 120, 0.06, 0.03) * 0.5
    return room(seq((0, clank, 1), (0, body, 1)), 0.1)


@sfx("checkpoint")
def checkpoint() -> np.ndarray:
    a = bell("G5", 0.5, 0.45, ratio=3.0, index=1.8)
    b = bell("D6", 0.8, 0.65, ratio=3.0, index=1.8)
    glow = blip("D6", 0.6, 0.45, duty=0.125, cutoff=5000) * 0.3
    sparkle = bell("A7", 0.3, 0.2, ratio=1.0, index=0.5) * 0.18
    x = seq((0, a, 0.7), (0.1, b, 0.7), (0.1, glow, 1), (0.16, sparkle, 1))
    return room(echo(x, 0.13, 0.3, 0.25), 0.18, 0.7, 0.55)


@sfx("flag")
def flag() -> np.ndarray:
    # A quick upward glissando run (the grab) landing on a bright bell "tick".
    notes = ["F5", "A5", "C6", "F6", "A6", "C7"]
    step = 0.035
    parts: list[tuple[float, np.ndarray, float]] = []
    for i, nt in enumerate(notes):
        parts.append((i * step, blip(nt, 0.06, 0.05, duty=0.25, cutoff=8000), 0.55))
    end = len(notes) * step
    parts.append((end, bell("F7", 0.55, 0.4, ratio=2.0, index=1.6), 0.4))
    parts.append((end, blip("F6", 0.4, 0.3, duty=0.5, cutoff=6000), 0.35))
    parts.append((end, sy.triangle(sy.hz("F4"), 0.3, steps=16) * env_exp(0.3, 0.2), 0.5))
    parts.append((0, click(0.012, seed=121), 0.5))
    return room(echo(seq(*parts), 0.1, 0.25, 0.2), 0.15, 0.55)


@sfx("tally", TICK)
def tally() -> np.ndarray:
    beep = blip("E7", 0.035, 0.02, duty=0.5, cutoff=9000)
    tick = click(0.006, seed=131, low=3000) * 0.5
    return seq((0, tick, 1), (0, beep, 0.6))


@sfx("time_warning", SOFT)
def time_warning() -> np.ndarray:
    parts: list[tuple[float, np.ndarray, float]] = []
    for k in range(2):
        t0 = k * 0.24
        parts.append((t0, blip("A5", 0.1, 0.2, duty=0.5, cutoff=6000), 0.6))
        parts.append((t0 + 0.1, blip("E6", 0.1, 0.2, duty=0.5, cutoff=6000), 0.6))
        parts.append((t0, bell("A6", 0.18, 0.12, ratio=1.0, index=0.8), 0.18))
    return room(seq(*parts), 0.1)


# --------------------------------------------------------------------------- player state
@sfx("hurt")
def hurt() -> np.ndarray:
    # The one sound for losing the Power Seed: a hit and yelp, then a short descending
    # "shrink" arpeggio tail (folds in what power_down used to add on top).
    d = 0.22
    f = sy.slide(820, 210, d)
    yelp = sy.bitcrush(sy.pulse(f, duty=0.125), bits=5)
    yelp = sy.lowpass(yelp, 5000) * env_exp(d, 0.2)
    hit = sy.lowpass(noise_burst(0.05, 0.03, 700, 6000, seed=141), 7000) * 0.8
    body = thump(200, 70, 0.1, 0.06) * 0.8
    t = 0.32
    base = sy.slide(sy.hz("E5"), sy.hz("E4"), t)
    arp = sy.arpeggio(1.0, [12, 7, 3, 0], t, rate=20.0) * base / 2
    shrink = sy.lowpass(sy.pulse(arp, duty=0.5), sy.slide(5000, 1200, t))
    shrink = shrink * sy.adsr(t, 0.004, 0.05, 0.7, 0.14)
    return room(seq((0, hit, 1), (0, body, 1), (0.005, yelp, 0.6), (0.14, shrink, 0.45)),
                0.1, 0.4)


@sfx("die")
def die() -> np.ndarray:
    d = 0.4
    # D and A falling an octave: sits inside jingle_death's D minor (A-F-D) figure.
    fa = sy.slide(sy.hz("D5"), sy.hz("D4"), d)
    fb = sy.slide(sy.hz("A4"), sy.hz("A3"), d)
    sting = (sy.pulse(fa, duty=0.5) + sy.pulse(fb, duty=0.25) * 0.8) * 0.5
    sting = sy.lowpass(sting, sy.slide(6000, 900, d)) * sy.adsr(d, 0.002, 0.05, 0.7, 0.18)
    hit = noise_burst(0.08, 0.05, 500, 8000, seed=151)
    body = thump(160, 40, 0.25, 0.14)
    return room(seq((0, hit, 0.8), (0, body, 1), (0, sting, 0.6)), 0.14, 0.4)


# --------------------------------------------------------------------------- menus
@sfx("pause", SOFT)
def pause() -> np.ndarray:
    a = blip("E6", 0.07, 0.06, duty=0.5, cutoff=4500)
    b = blip("B5", 0.16, 0.12, duty=0.5, cutoff=4500)
    glass = bell("B6", 0.25, 0.18, ratio=2.0, index=0.8) * 0.25
    return room(seq((0, a, 0.7), (0.065, b, 0.7), (0.065, glass, 1)), 0.15, 0.4)


@sfx("ui_move", UI)
def ui_move() -> np.ndarray:
    tick = sy.lowpass(sy.pulse(sy.hz("A6"), 0.03, duty=0.5), 3800) * env_exp(0.03, 0.022)
    tap = click(0.006, seed=161, low=3000, high=9000) * 0.4
    return seq((0, tap, 1), (0, tick, 0.7))


@sfx("ui_accept", UI)
def ui_accept() -> np.ndarray:
    a = blip("D6", 0.05, 0.05, duty=0.25, cutoff=5000)
    b = blip("A6", 0.14, 0.1, duty=0.25, cutoff=5000)
    glint = bell("A6", 0.18, 0.12, ratio=2.0, index=0.7) * 0.3
    tap = click(0.006, seed=171, low=3000) * 0.3
    return room(seq((0, tap, 1), (0, a, 0.7), (0.045, b, 0.7), (0.045, glint, 1)), 0.1)


@sfx("ui_back", UI)
def ui_back() -> np.ndarray:
    a = blip("A5", 0.05, 0.05, duty=0.25, cutoff=4000)
    b = blip("D5", 0.13, 0.09, duty=0.25, cutoff=3500)
    tap = click(0.006, seed=181, low=2000, high=7000) * 0.3
    return room(seq((0, tap, 1), (0, a, 0.7), (0.045, b, 0.7)), 0.1)


@sfx("countdown", SOFT)
def countdown() -> np.ndarray:
    beep = blip("A5", 0.16, 0.13, duty=0.25, cutoff=6000)
    ring = bell("A6", 0.22, 0.16, ratio=2.0, index=0.9) * 0.3
    body = sy.triangle(sy.hz("A4"), 0.1, steps=16) * env_exp(0.1, 0.07) * 0.4
    return room(seq((0, beep, 0.7), (0, ring, 1), (0, body, 1)), 0.1)


@sfx("countdown_go")
def countdown_go() -> np.ndarray:
    d = 0.42
    chord = sum(blip(nt, d, 0.32, duty=duty, cutoff=8000) for nt, duty in
                (("A5", 0.5), ("C#6", 0.25), ("E6", 0.25), ("A6", 0.125)))
    ring = bell("A7", 0.45, 0.35, ratio=2.0, index=1.2) * 0.3
    body = sy.triangle(sy.hz("A3"), 0.2, steps=16) * env_exp(0.2, 0.15) * 0.6
    return room(echo(seq((0, chord, 0.3), (0, ring, 1), (0, body, 1)), 0.1, 0.25, 0.2), 0.12)


# --------------------------------------------------------------------------- main
def render(sfx_id: str) -> np.ndarray:
    fn, target = REGISTRY[sfx_id]
    return master(fn(), target)


def main(argv: list[str]) -> None:
    ids = argv or sorted(REGISTRY)
    for sfx_id in ids:
        x = render(sfx_id)
        sy.save_sfx(sfx_id, x)
        peak = 20 * math.log10(max(float(np.max(np.abs(x))), 1e-9))
        print(f"  {sfx_id:18s} {len(x) / sy.SR:5.2f}s  {loudness(x):6.1f} LU  peak {peak:5.1f} dB")


if __name__ == "__main__":
    main(sys.argv[1:])
