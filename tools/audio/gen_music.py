"""Skyhop music generator: original chiptune-plus loops and jingles.

Writes assets/audio/music/<id>.ogg for every id in AudioService.MUSIC_PATHS:
  title, level_grass (meadow), level_sky (dusk ridge),
  jingle_level_complete, jingle_death, jingle_game_over.

All melodies, harmonies and arrangements here are original compositions. Run:
    tools/.venv/bin/python tools/audio/gen_music.py [--only title,level_grass] [--stats]

Deterministic: no randomness except seeded noise inside synth.py.
Notation used below (see `bars`): one bar is a whitespace-separated list of
`NOTE[:vel]/steps` or `-/steps` (rest); every bar must add up to 16 steps (4/4, 16ths).
"""

from __future__ import annotations

import argparse
import pathlib
import subprocess
import sys
from typing import Callable, Sequence

import numpy as np
from scipy import signal as sps

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import synth as sy  # noqa: E402

STEPS_PER_BAR = 16
NAMES = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]

# Loudness: music sits clearly under the SFX (which peak near -3 dBFS).
# Targets were lowered ~3.5 dB after a mix review: the loudest windows of the loops must
# sit at least 3-4 dB under the core gameplay SFX (stomp, kick, bump) at default volumes.
MUSIC_RMS_DB = -24.5
MUSIC_CEILING_DB = -3.0
JINGLE_RMS_DB = -22.0


# --------------------------------------------------------------------------- notation
def note_name(m: int) -> str:
    return f"{NAMES[m % 12]}{m // 12 - 1}"


def bars(*specs: str) -> str:
    """Bar specs -> tracker row. 'C5/2 -/2 E5:7/4 ...' (each bar = 16 steps)."""
    out: list[str] = []
    for i, spec in enumerate(specs):
        count = 0
        for tok in spec.split():
            note, length = tok.rsplit("/", 1)
            n = int(length)
            count += n
            out.append(note)
            out.extend(["."] * (n - 1))
        if count != STEPS_PER_BAR:
            raise ValueError(f"bar {i} has {count} steps: {spec!r}")
    return " ".join(out)


CHORD_TYPES: dict[str, list[int]] = {
    "": [0, 4, 7],
    "m": [0, 3, 7],
    "7": [0, 4, 7, 10],
    "m7": [0, 3, 7, 10],
    "maj7": [0, 4, 7, 11],
    "maj9": [0, 4, 7, 11, 14],
    "add9": [0, 4, 7, 14],
    "sus4": [0, 5, 7],
    "sus2": [0, 2, 7],
    "7sus4": [0, 5, 7, 10],
    "6": [0, 4, 7, 9],
    "m9": [0, 3, 7, 10, 14],
}


def parse_chord(name: str) -> tuple[int, list[int], int]:
    """'Bbmaj7/D' -> (root pc, intervals, bass pc)."""
    body, _, slash = name.partition("/")
    root_len = 2 if len(body) > 1 and body[1] in "#b" else 1
    root = sy.midi(body[:root_len] + "0") % 12
    ivs = CHORD_TYPES[body[root_len:]]
    bass = sy.midi(slash + "0") % 12 if slash else root
    return root, ivs, bass


def voicing(name: str, low: int, size: int = 0) -> list[int]:
    """Close voicing of the chord with every tone in [low, low + 12) (plus 9ths above)."""
    root, ivs, _ = parse_chord(name)
    notes = sorted(low + ((root + iv - low) % 12) for iv in ivs)
    if size and len(notes) > size:
        notes = notes[:size]
    return notes


def bass_note(name: str, low: int = 36) -> int:
    _, _, bass = parse_chord(name)
    return low + ((bass - low) % 12)


def chord_at(chords: Sequence[str], step: int) -> str:
    """chords: one entry per bar; 'Gm7 C7' splits a bar into halves."""
    parts = chords[step // STEPS_PER_BAR].split()
    return parts[(step % STEPS_PER_BAR) * len(parts) // STEPS_PER_BAR]


def bass_row(chords: Sequence[str], template: str, low: int = 36) -> str:
    """Template tokens per step: degree ('1','5','8','3','7','b7') with optional :vel,
    or '.'/'-'. Degrees are taken from the chord sounding at that step."""
    tpl = template.split()
    out: list[str] = []
    for step in range(len(chords) * STEPS_PER_BAR):
        tok = tpl[step % len(tpl)]
        if tok in (".", "-"):
            out.append(tok)
            continue
        deg, _, vel = tok.partition(":")
        ch = chord_at(chords, step)
        root, ivs, _ = parse_chord(ch)
        b = bass_note(ch, low)
        third = 3 if 3 in ivs else (4 if 4 in ivs else 5)
        fifth_up = low + ((root + 7 - low) % 12)
        offs = {
            "1": b,
            "8": b + 12,
            "5": fifth_up,
            "5d": fifth_up - 12 if fifth_up - 12 >= low - 7 else fifth_up,
            "3": low + ((root + third - low) % 12),
        }
        m = offs[deg]
        out.append(note_name(m) + (f":{vel}" if vel else ""))
    return " ".join(out)


def comp_row(chords: Sequence[str], template: str, low: int, size: int = 0) -> str:
    """'c' (optionally 'c:6') plays the current chord voicing, '.'/'-' hold/rest."""
    tpl = template.split()
    out: list[str] = []
    for step in range(len(chords) * STEPS_PER_BAR):
        tok = tpl[step % len(tpl)]
        if not tok.startswith("c"):
            out.append(tok)
            continue
        vel = tok[1:]
        notes = voicing(chord_at(chords, step), low, size)
        out.append("+".join(note_name(n) for n in notes) + vel)
    return " ".join(out)


def arp_row(chords: Sequence[str], order: Sequence[int], low: int, every: int = 2,
            vel: str = "") -> str:
    """Arpeggio over two octaves of the chord voicing; one note every `every` steps."""
    out: list[str] = []
    k = 0
    for step in range(len(chords) * STEPS_PER_BAR):
        if step % every:
            out.append(".")
            continue
        notes = voicing(chord_at(chords, step), low)
        pool = notes + [n + 12 for n in notes]
        idx = order[k % len(order)] % len(pool)
        out.append(note_name(pool[idx]) + vel)
        k += 1
        if step % STEPS_PER_BAR == STEPS_PER_BAR - every:
            k = 0
    return " ".join(out)


def pad_row(chords: Sequence[str], low: int, size: int = 4) -> str:
    """Held chords; re-struck when the chord changes."""
    out: list[str] = []
    prev = ""
    for step in range(len(chords) * STEPS_PER_BAR):
        ch = chord_at(chords, step)
        new_bar_part = step % (STEPS_PER_BAR // len(chords[step // STEPS_PER_BAR].split())) == 0
        if new_bar_part and (ch != prev or step % (STEPS_PER_BAR * 2) == 0):
            out.append("+".join(note_name(n) for n in voicing(ch, low, size)))
            prev = ch
        else:
            out.append(".")
    return " ".join(out)


def rep(row: str, times: int) -> str:
    return " ".join([row] * times)


def split_bars(chords: str) -> list[str]:
    """'F | C/E | Gm7 C7' -> ['F', 'C/E', 'Gm7 C7']."""
    return [c.strip() for c in chords.split("|")]


# --------------------------------------------------------------------------- instruments
def inst_lead(duty: float = 0.25, cutoff: float = 6500.0, vib: float = 14.0,
              detune: float = 5.0, a: float = 0.006, s: float = 0.65,
              r: float = 0.08) -> sy.Instrument:
    """Two slightly detuned pulses (chip core with a touch of analogue width)."""
    def play(f: float, dur: float, vel: float) -> np.ndarray:
        n = dur + r
        fr = sy.vibrato(f, n, rate=5.2, depth_cents=vib, delay=0.18)
        x = sy.pulse(fr * 2 ** (detune / 1200), duty=duty)
        x += 0.7 * sy.pulse(fr * 2 ** (-detune / 1200), duty=duty)
        env = sy.adsr(len(fr), a, 0.12, s, r)
        return sy.lowpass(x * 0.6, cutoff) * env * vel
    return play


def inst_soft_lead(cutoff: float = 3200.0) -> sy.Instrument:
    """Rounded flute-like pulse for the title: pulse 25% blended with a sine."""
    def play(f: float, dur: float, vel: float) -> np.ndarray:
        n = dur + 0.15
        fr = sy.vibrato(f, n, rate=4.8, depth_cents=16.0, delay=0.25)
        x = 0.55 * sy.pulse(fr, duty=0.25) + 0.6 * sy.sine(fr)
        env = sy.adsr(len(fr), 0.02, 0.15, 0.7, 0.15)
        return sy.lowpass(x, cutoff, passes=2) * env * vel
    return play


def inst_bass(cutoff: float = 2400.0) -> sy.Instrument:
    """Stepped chip triangle with a sine sub and a thin pulse edge for small speakers."""
    def play(f: float, dur: float, vel: float) -> np.ndarray:
        n = dur + 0.03
        x = sy.triangle(f, n, steps=16) + 0.35 * sy.sine(f, n)
        x += 0.12 * sy.lowpass(sy.pulse(f, n, 0.125), cutoff)
        return x * sy.adsr(n, 0.003, 0.08, 0.8, 0.03) * vel * 0.8
    return play


def inst_glock(time: float = 0.7) -> sy.Instrument:
    """Bright FM glockenspiel/celesta."""
    bell = sy.inst_bell(ratio=3.5, index=1.8, time=time)

    def play(f: float, dur: float, vel: float) -> np.ndarray:
        x = bell(f, dur, vel)
        return x + 0.25 * sy.sine(f * 2, len(x) / sy.SR) * sy.decay(len(x), time * 0.3) * vel
    return play


# --------------------------------------------------------------------------- fx
def _comb(x: np.ndarray, d: int, g: float) -> np.ndarray:
    """Feedback comb y[n] = x[n] + g*y[n-d], computed in d-sample blocks (fast)."""
    y = x.copy()
    for i in range(d, len(x), d):
        k = min(d, len(x) - i)
        y[i : i + k] += g * y[i - d : i - d + k]
    return y


def _allpass(x: np.ndarray, d: int, g: float) -> np.ndarray:
    """Schroeder allpass y[n] = -g*x[n] + x[n-d] + g*y[n-d], block-wise."""
    y = -g * x
    for i in range(d, len(x), d):
        k = min(d, len(x) - i)
        y[i : i + k] += x[i - d : i - d + k] + g * y[i - d : i - d + k]
    return y


def fast_reverb(x: np.ndarray, mix: float = 0.2, size: float = 0.7, damp: float = 5000.0,
                tail: float = 0.0) -> np.ndarray:
    """Same topology as synth.reverb (4 combs + 2 allpasses, L/R spread) but block-wise,
    which is ~100x faster on minute-long tracks. Returns stereo of len(x) + tail."""
    mono = sy.to_mono(x)
    n = len(mono) + sy.samples(tail)
    dry = sy.lowpass(np.pad(mono, (0, n - len(mono))), damp)
    g = 0.70 + 0.28 * size
    outs = []
    for spread in (0, 23):
        acc = np.zeros(n)
        for ms in (29.7, 37.1, 41.1, 43.7):
            acc += _comb(dry, sy.samples(ms / 1000.0) + spread, g)
        for ms in (5.0, 1.7):
            acc = _allpass(acc, sy.samples(ms / 1000.0) + spread // 3, 0.7)
        outs.append(acc * 0.12)
    wet = np.stack(outs, axis=1)
    pad = ((0, n - len(x)),) + (((0, 0),) if x.ndim == 2 else ())
    base = sy.to_stereo(np.pad(x, pad))
    return base * (1 - mix * 0.3) + wet * mix


def ping_pong(time: float, feedback: float = 0.35, mix: float = 0.3, tone: float = 3500.0,
              dry_pan: float = 0.0, width: float = 0.7) -> Callable[[np.ndarray], np.ndarray]:
    """Stereo echo whose repeats alternate left/right; dry signal panned at dry_pan."""
    def fx(x: np.ndarray) -> np.ndarray:
        d = sy.samples(time)
        out = sy.pan(x, dry_pan)
        buf = x.copy()
        gain = mix
        for k in range(1, 12):
            buf = sy.lowpass(buf, tone)
            tap = np.zeros_like(x)
            if k * d >= len(x):
                break
            tap[k * d:] = buf[: len(x) - k * d]
            side = -width if k % 2 else width
            out = out + sy.pan(tap, side) * gain
            gain *= feedback
            if gain < 0.01:
                break
        return out
    return fx


def verb(mix: float = 0.25, size: float = 0.7, pan_pos: float = 0.0,
         pre: Callable[[np.ndarray], np.ndarray] | None = None) -> Callable[[np.ndarray], np.ndarray]:
    def fx(x: np.ndarray) -> np.ndarray:
        y = pre(x) if pre else x
        y = sy.pan(y, pan_pos) if y.ndim == 1 else y
        return fast_reverb(y, mix=mix, size=size, damp=4500.0, tail=0.0)[: len(x)]
    return fx


def chain(*fxs: Callable[[np.ndarray], np.ndarray]) -> Callable[[np.ndarray], np.ndarray]:
    def fx(x: np.ndarray) -> np.ndarray:
        for f in fxs:
            x = f(x)
        return x
    return fx


def pad_fx(cutoff: float, pan_pos: float = 0.0, rev: float = 0.35) -> Callable[[np.ndarray], np.ndarray]:
    """Soft low-pass, chorus width, then room."""
    def fx(x: np.ndarray) -> np.ndarray:
        y = sy.lowpass(x, cutoff, passes=2)
        y = sy.chorus(y, rate=0.35, depth_ms=4.0, mix=0.5)
        return fast_reverb(y, mix=rev, size=0.8, damp=3500.0, tail=0.0)[: len(x)]
    return fx


def drum_fx(x: np.ndarray) -> np.ndarray:
    return fast_reverb(x, mix=0.08, size=0.4, damp=6000.0, tail=0.0)[: len(x)]


def drum_fx_soft(x: np.ndarray) -> np.ndarray:
    """drum_fx with the hats tamed (~3 dB less above 8 kHz) for long, busy loops."""
    return drum_fx(sy.lowpass(x, 8000.0))


def presence(x: np.ndarray, amount: float = 0.26) -> np.ndarray:
    """Gentle presence lift (~+2 dB around 2-3.5 kHz) so a mid-heavy mix speaks."""
    return x + amount * sy.bandpass(x, 1800.0, 3600.0)


# --------------------------------------------------------------------------- mastering
def _rms_db(x: np.ndarray) -> float:
    return 20 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-12)


def master(x: np.ndarray, rms_db: float, loop: bool,
           eq: Callable[[np.ndarray], np.ndarray] | None = None) -> np.ndarray:
    """DC/rumble removal, gain to a target RMS, then a gentle limiter. Loops are
    processed twice back to back and the second pass is kept, so filter and limiter
    state at the seam match the wrapped audio exactly."""
    n = len(x)
    y = np.concatenate([x, x], axis=0) if loop else x
    y = sy.highpass(y, 30.0)
    if eq is not None:
        y = eq(y)
    y = y * sy.db(rms_db - _rms_db(y))
    y = sy.limiter(y, MUSIC_CEILING_DB, release=0.12)
    if loop:
        return fit_loop_length(y[n:])
    return sy.fade(y, 0.002, 0.25)


def fit_loop_length(x: np.ndarray, block: int = 64) -> np.ndarray:
    """ffmpeg's vorbis encoder pads the stream to a multiple of 64 samples, which would
    put a tiny gap at the loop seam. Periodically (FFT) resample the loop to the nearest
    multiple; the change is a few samples per minute, far below audible pitch shift."""
    n = len(x)
    target = max(block, int(round(n / block)) * block)
    if target == n:
        return x
    return sps.resample(x, target, axis=0)


def stats(name: str, x: np.ndarray, loop: bool) -> str:
    peak = 20 * np.log10(np.max(np.abs(x)) + 1e-12)
    rms = _rms_db(x)
    seam = ""
    if loop:
        d = np.abs(np.diff(x, axis=0)).max(axis=1)
        jump = float(np.abs(x[0] - x[-1]).max())
        seam = f" seam_jump={jump:.4f} (p99 step {np.percentile(d, 99):.4f}, max {d.max():.4f})"
    return f"{name:24s} {len(x) / sy.SR:6.2f}s peak={peak:6.2f}dBFS rms={rms:6.2f}dBFS{seam}"


# =========================================================================== title
def song_title() -> tuple[np.ndarray, bool]:
    """C major, 100 BPM, 24 bars (57.6 s): A B A'. Airy: glock arpeggios, soft pad, flute-ish
    pulse melody. The Lydian lift is the D major (II) under the IV-area bars."""
    s = sy.Song(bpm=100, steps_per_beat=4, swing=0.0)
    beat = 60.0 / 100
    s.channel("lead", inst_soft_lead(), gain=0.36,
              fx=chain(ping_pong(beat * 0.75, 0.32, 0.28, 3000.0, 0.0), verb(0.3, 0.8)))
    s.channel("glock", inst_glock(0.9), gain=0.5, fx=verb(0.35, 0.8, pan_pos=0.35))
    s.channel("pad", sy.inst_pad(cutoff=1500.0, a=0.6, r=0.9, detune=10.0), gain=0.6,
              fx=pad_fx(1300.0))
    s.channel("bass", inst_bass(1500.0), gain=0.28)
    s.channel("counter", sy.inst_pluck(bright=2200.0, time=0.5, duty=0.25), gain=0.5,
              fx=verb(0.3, 0.7, pan_pos=-0.4))
    s.channel("drums", sy.drum_kit(), gain=0.6, fx=drum_fx)

    a_ch = split_bars("Cmaj7 | Em7 | Fmaj7 | D/F# | C/E | Am7 | Dm7 | G7sus4 G")
    b_ch = split_bars("Fmaj7 | G/F | Em7 | Am7 | Dm7 | D7 | Fmaj7 | Gsus4 G")
    lead_a = bars(
        "E5/6 D5/2 E5/2 G5/4 B5/2",
        "A5/6 G5/2 D5/8",
        "C5/2 D5/2 E5/2 A5/6 G5/2 E5/2",
        "F#5/8 E5/4 D5/4",
        "E5/6 D5/2 E5/2 G5/4 C6/2",
        "B5/6 A5/2 E5/8",
        "F5/4 E5/2 D5/2 A5/4 C6/4",
        "D6/8 B5/4 -/4",
    )
    lead_b = bars(
        "A5/4 C6/4 E6/6 C6/2",
        "D6/6 B5/2 G5/8",
        "B5/4 G5/2 E5/2 D6/6 B5/2",
        "C6/8 A5/4 G5/4",
        "F5/4 A5/4 C6/4 D6/4",
        "F#5/6 A5/2 C6/8",
        "E6/4 C6/2 A5/2 G5/4 E5/4",
        "D5/8 -/4 G4:5/2 B4:6/2",
    )
    counter_b = bars(
        "-/8 F4/4 E4/4",
        "D4/8 F4/8",
        "G4/8 B4/4 G4/4",
        "E4/8 C5/8",
        "A4/8 F4/8",
        "A4/8 F#4/8",
        "A4/8 C5/8",
        "B4/8 -/8",
    )
    arp = [0, 2, 1, 3, 2, 4, 3, 5]
    shake = "x:3 - x:5 - x:3 - x:6 - x:3 - x:5 - x:3 - x:7 x:4"
    d_a = " ".join(("k:6" if b % 2 == 0 else "x:3") + " " + " ".join(shake.split()[1:])
                   for b in range(8))
    groove_b = (
        "k:7 - x:4 - x:3 - x:5 - s:4 - x:4 - x:3 - x:6 x:3 "
        "k:6 - x:4 - x:3 - k:5 - s:4 - x:4 - x:3 - x:6 o:3"
    )
    d_b = rep(groove_b, 3) + " " + (
        "k:7 - x:4 - x:3 - x:5 - s:4 - x:4 - x:3 - x:6 x:3 "
        "k:6 - - - t:4 - - t:5 T:5 - T:6 - s:5 s:4 s:6 s:7"
    )
    s.pattern("A", lead=lead_a,
              glock=arp_row(a_ch, arp, 72, every=2, vel=":6"),
              pad=pad_row(a_ch, 55),
              bass=bass_row(a_ch, "1:8 . . . . . . . 5:6 . . . 8:5 . 5:5 ."),
              drums=d_a)
    s.pattern("B", lead=lead_b, counter=counter_b,
              glock=arp_row(b_ch, [0, 1, 2, 3, 4, 3, 2, 1], 72, every=2, vel=":7"),
              pad=pad_row(b_ch, 55),
              bass=bass_row(b_ch, "1:8 . . . . . 1:6 . 5:7 . . . 3:6 . 5:6 ."),
              drums=d_b)
    # A': the theme returns with a plucked counter-line and a busier glock, so the menu
    # loop is 24 bars and does not repeat as quickly.
    counter_a = bars(
        "-/8 E4/4 G4/4",
        "B4/8 G4/8",
        "A4/8 C5/4 A4/4",
        "F#4/8 A4/8",
        "G4/8 E4/8",
        "C5/8 A4/8",
        "F4/8 A4/4 D5/4",
        "D5/8 B4/8",
    )
    s.pattern("A2", lead=lead_a, counter=counter_a,
              glock=arp_row(a_ch, [0, 1, 2, 3, 4, 3, 2, 1], 72, every=2, vel=":6"),
              pad=pad_row(a_ch, 55),
              bass=bass_row(a_ch, "1:8 . . . . . 1:6 . 5:7 . . . 3:6 . 5:6 ."),
              drums=d_b)
    return s.render(["A", "B", "A2"], loop=True), True


# =========================================================================== meadow
def song_grass() -> tuple[np.ndarray, bool]:
    """F major, 140 BPM, swing 0.12, 36 bars (61.7 s): A A' B C(bridge, bVI-bVII lift)
    + 4-bar turnaround. Pulse lead with vibrato and echo, triangle bass, pluck offbeats."""
    s = sy.Song(bpm=140, steps_per_beat=4, swing=0.12)
    beat = 60.0 / 140
    s.channel("lead", inst_lead(0.25, cutoff=7500.0), gain=0.34,
              fx=chain(ping_pong(beat * 0.75, 0.3, 0.22, 3200.0, -0.05), verb(0.18, 0.6)))
    s.channel("counter", inst_lead(0.125, cutoff=4200.0, vib=8.0, detune=3.0, s=0.5),
              gain=0.2, fx=verb(0.22, 0.6, pan_pos=0.45))
    s.channel("pluck", sy.inst_pluck(bright=3200.0, time=0.22), gain=0.45,
              fx=verb(0.15, 0.5, pan_pos=-0.4))
    s.channel("glock", inst_glock(0.5), gain=0.45, fx=verb(0.3, 0.7, pan_pos=0.3))
    s.channel("pad", sy.inst_pad(cutoff=1600.0, a=0.3, r=0.6), gain=0.45,
              fx=pad_fx(1500.0, rev=0.3))
    s.channel("bass", inst_bass(), gain=0.3)
    s.channel("drums", sy.drum_kit(), gain=0.5, fx=drum_fx_soft)

    a_ch = split_bars("F | Am | Bb | C | F | Dm | Gm7 C7 | F")
    b_ch = split_bars("Bb | C | Am | Dm | Gm | C | Bb | Csus4 C")
    c_ch = split_bars("Bb | C | Am | Dm | Gm | Bb | Db | Eb")
    t_ch = split_bars("F | F | Bb/C | C7")

    lead_a1 = [
        "C5/2 F5/2 -/1 F5/1 G5/2 A5/3 C6/3 A5/2",
        "G5/2 E5/2 -/2 C5/2 E5/4 -/4",
        "D5/2 F5/2 -/1 F5/1 Bb5/2 A5/3 G5/3 F5/2",
        "G5/6 E5/2 C5/4 -/4",
        "C5/2 F5/2 -/1 F5/1 G5/2 A5/3 C6/3 D6/2",
        "C6/2 A5/2 -/2 F5/2 A5/4 D6/4",
        "Bb5/3 A5/3 G5/2 E5/3 G5/3 Bb5/2",
    ]
    lead_a = bars(*lead_a1, "A5/6 -/6 C5:6/2 E5:7/2")
    lead_a2 = bars(*lead_a1, "F5/4 C6/4 F6/6 -/2")
    counter_a2 = bars(
        "A4/8 C5/8", "C5/8 E5/8", "D5/8 F5/8", "E5/8 G5/8",
        "A4/8 C5/8", "D5/8 F5/8", "D5/8 E5/8", "C5/8 A4/8",
    )
    lead_b = bars(
        "F5/4 Bb5/4 D6/6 C6/2",
        "C6/4 G5/4 E5/8",
        "E5/4 A5/4 C6/6 A5/2",
        "D6/8 F6/4 E6/4",
        "D6/4 Bb5/4 G5/6 A5/2",
        "Bb5/4 G5/4 E5/4 C5/4",
        "D5/2 F5/2 Bb5/2 D6/2 C6/4 Bb5/4",
        "C6/6 Bb5/2 G5/4 E5/4",
    )
    counter_b = bars(
        "D5/2 -/2 D5/2 -/2 F5/2 -/2 F5/2 -/2",
        "E5/2 -/2 E5/2 -/2 G5/2 -/2 G5/2 -/2",
        "C5/2 -/2 C5/2 -/2 E5/2 -/2 E5/2 -/2",
        "F5/2 -/2 F5/2 -/2 A5/2 -/2 A5/2 -/2",
        "Bb4/2 -/2 Bb4/2 -/2 D5/2 -/2 D5/2 -/2",
        "C5/2 -/2 C5/2 -/2 E5/2 -/2 G5/2 -/2",
        "F5/2 -/2 F5/2 -/2 D5/2 -/2 D5/2 -/2",
        "F5/2 -/2 F5/2 -/2 E5/2 -/2 E5/2 -/2",
    )
    lead_c = bars(
        "F5/3 G5/3 A5/2 Bb5/4 A5/2 G5/2",
        "G5/3 A5/3 Bb5/2 C6/8",
        "C6/3 A5/3 E5/2 A5/8",
        "F5/3 E5/3 D5/2 A5/8",
        "Bb5/3 A5/3 G5/2 D6/8",
        "D6/3 C6/3 Bb5/2 F6/8",
        "F6/4 Eb6/4 Db6/4 Ab5/4",
        "G5/4 Bb5/4 Eb6/8",
    )
    lead_t = bars("F6/8 C6/4 A5/4", "F5/4 -/12", "-/16", "-/16")
    glock_t = bars("-/16", "-/8 A5:6/2 C6:6/2 F6:7/4", "E6:6/2 C6:6/2 G5:6/2 E6:6/2 D6:6/8",
                   "-/16")

    # Drums (16 steps per bar).
    beat_a = "k:9 - h:5 - s:8 - h:5 k:6 k:8 - h:5 - s:8 - h:5 h:3"
    beat_a2 = "k:9 - h:5 h:3 s:8 - h:5 k:6 k:8 - h:5 h:3 s:8 - o:4 -"
    fill = "k:9 - h:5 - s:8 - h:5 k:6 s:6 s:5 s:7 s:6 t:7 t:6 T:7 T:8"
    fill_b = "k:9 - h:5 - s:8 - s:5 - k:8 - s:6 s:6 s:7 s:7 s:8 s:9"
    half = "k:9 - x:4 - x:5 - x:4 - s:7 - x:4 - x:5 - x:4 x:3"
    d_a = rep(beat_a, 3) + " " + beat_a2 + " " + rep(beat_a, 3) + " " + fill
    d_a2 = rep(beat_a, 3) + " " + beat_a2 + " " + rep(beat_a, 3) + " " + fill_b
    d_b = rep(beat_a2, 7) + " " + fill
    d_c = rep(half, 4) + " " + rep(beat_a, 2) + " " + beat_a2 + " " + fill_b
    d_t = (
        "k:9 - h:5 - s:8 - h:5 k:6 k:8 - h:5 - s:8 - o:4 - "
        "k:9 - h:5 - s:8 - h:5 - k:8 - h:5 - s:8 - h:5 h:4 "
        "k:9 - - - s:7 - - - k:8 - - - s:7 - s:6 s:7 "
        "k:9 - s:6 s:6 s:7 s:7 t:7 t:7 t:7 t:8 T:8 T:8 T:8 T:9 s:9 s:9"
    )
    pluck_tpl = "- - c:6 . - - c:5 . - - c:6 . - - c:5 ."
    pluck_c = "c:6 . . - - - c:5 . - - c:6 . - - - -"
    bass_bounce = "1:9 . - 1:6 5:8 . - 1:6 8:8 . - 1:6 5:8 . 1:7 ."
    bass_walk = "1:9 . . . 5:7 . . . 8:8 . . . 5:7 . 3:6 ."

    s.pattern("A", lead=lead_a, pluck=comp_row(a_ch, pluck_tpl, 60, 3),
              bass=bass_row(a_ch, bass_bounce, 36), drums=d_a)
    s.pattern("A2", lead=lead_a2, counter=counter_a2, pluck=comp_row(a_ch, pluck_tpl, 60, 3),
              glock=arp_row(a_ch, [0, 1, 2, 4], 72, every=4, vel=":6"),
              bass=bass_row(a_ch, bass_bounce, 36), drums=d_a2)
    s.pattern("B", lead=lead_b, counter=counter_b, pad=pad_row(b_ch, 55),
              pluck=comp_row(b_ch, pluck_tpl, 60, 3),
              bass=bass_row(b_ch, bass_walk, 36), drums=d_b)
    s.pattern("C", lead=lead_c, pad=pad_row(c_ch, 55), pluck=comp_row(c_ch, pluck_c, 60, 3),
              glock=arp_row(c_ch, [0, 2, 4, 2], 74, every=2, vel=":5"),
              bass=bass_row(c_ch, bass_walk, 36), drums=d_c)
    s.pattern("T", lead=lead_t, glock=glock_t, pluck=comp_row(t_ch, pluck_tpl, 60, 3),
              bass=bass_row(t_ch, bass_bounce, 36), drums=d_t)
    return s.render(["A", "A2", "B", "C", "T"], loop=True), True


# =========================================================================== dusk
def song_sky() -> tuple[np.ndarray, bool]:
    """D Dorian, 128 BPM, swing 0.08, 32 bars (60 s): A A' B C. Pulse 50% lead through a
    ping-pong delay, FM-key comp, warm pad, shaker and soft snare."""
    s = sy.Song(bpm=128, steps_per_beat=4, swing=0.08)
    beat = 60.0 / 128
    s.channel("lead", inst_lead(0.5, cutoff=5200.0, vib=12.0, detune=4.0, s=0.7), gain=0.34,
              fx=chain(ping_pong(beat * 0.75, 0.38, 0.32, 2600.0, 0.0), verb(0.25, 0.75)))
    s.channel("keys", sy.inst_fm_keys(ratio=1.0, index=1.4, time=0.35), gain=0.2,
              fx=verb(0.2, 0.6, pan_pos=-0.35))
    s.channel("counter", inst_glock(0.6), gain=0.45, fx=verb(0.35, 0.8, pan_pos=0.4))
    s.channel("pad", sy.inst_pad(cutoff=1300.0, a=0.5, r=0.8, detune=12.0), gain=0.38,
              fx=pad_fx(1100.0, rev=0.4))
    s.channel("bass", inst_bass(1800.0), gain=0.32)
    s.channel("drums", sy.drum_kit(), gain=0.5, fx=drum_fx)

    a_ch = split_bars("Dm7 | Em7 | Fmaj7 | G | Dm7 | Em7 | Bbmaj7 | C")
    b_ch = split_bars("Bbmaj7 | C | Am7 | Dm7 | Bbmaj7 | C | G/B | A7")
    c_ch = split_bars("Dm | G | Dm | G | Fmaj7 | G | A7sus4 | A7")

    lead_a1 = [
        "A4/2 D5/2 E5/2 F5/4 E5/2 D5/2 C5/2",
        "D5/3 E5/3 G5/2 B4/8",
        "A4/2 C5/2 F5/2 G5/4 A5/2 G5/2 F5/2",
        "E5/6 D5/2 B4/8",
        "A4/2 D5/2 E5/2 F5/4 A5/2 G5/2 F5/2",
        "E5/3 G5/3 B5/2 D6/8",
        "D6/4 C6/2 Bb5/2 A5/4 F5/4",
    ]
    lead_a = bars(*lead_a1, "G5/6 E5/2 C5/4 E5/4")
    lead_a2 = bars(*lead_a1, "E5/4 G5/4 A5/8")
    counter_a2 = bars(
        "-/8 F5:6/2 A5:6/2 C6:7/4", "-/8 G5:6/2 B5:6/2 D6:7/4",
        "-/8 A5:6/2 C6:6/2 E6:7/4", "-/8 B5:6/2 D6:6/2 G6:7/4",
        "-/8 F5:6/2 A5:6/2 C6:7/4", "-/8 G5:6/2 B5:6/2 E6:7/4",
        "-/8 F5:6/2 A5:6/2 D6:7/4", "-/8 G5:6/2 C6:6/2 E6:7/4",
    )
    lead_b = bars(
        "F5/4 D6/6 C6/2 Bb5/4",
        "C6/4 E6/6 D6/2 C6/4",
        "E6/6 D6/2 C6/2 A5/6",
        "D6/8 A5/4 F5/4",
        "F5/2 G5/2 A5/2 Bb5/4 D6/2 C6/2 Bb5/2",
        "G5/2 A5/2 Bb5/2 C6/4 E6/2 D6/2 C6/2",
        "B5/8 D6/8",
        "C#6/8 E6/4 A5/4",
    )
    lead_c = bars(
        "D5/3 D5/3 F5/2 -/2 A5/2 G5/2 F5/2",
        "E5/3 D5/3 B4/2 -/8",
        "D5/3 D5/3 F5/2 -/2 A5/2 C6/2 D6/2",
        "B5/6 G5/2 -/8",
        "A5/3 G5/3 F5/2 E5/4 C5/4",
        "D5/3 E5/3 G5/2 B5/8",
        "D6/8 E6/8",
        "C#6/8 A5/4 E5/4",
    )
    counter_c = bars(
        "-/16", "-/4 D6:5/2 B5:5/2 G5:5/2 D5:5/2 -/4",
        "-/16", "-/4 D6:5/2 B5:5/2 G5:5/2 B5:5/2 -/4",
        "-/16", "-/4 G5:5/2 B5:5/2 D6:5/2 G6:6/2 -/4",
        "-/16", "-/8 E6:6/2 C#6:6/2 A5:6/2 E5:6/2",
    )
    keys_tpl = "- - c:7 . - - - c:6 - - c:7 . - - - -"
    keys_c = "c:7 . . c:6 - - c:6 . - - c:7 . . c:5 - -"
    bass_groove = "1:9 . . 1:6 - - 1:7 . 8:7 . - 1:6 . . 5:7 ."
    bass_c = "1:9 . . 1:6 . . 8:7 . - 1:7 5d:7 . 1:8 . 8:6 ."

    groove = "k:9 - x:4 x:3 s:6 - x:4 k:6 - - k:7 x:3 s:6 - x:5 x:3"
    groove2 = "k:9 - x:4 x:3 s:6 - x:4 k:6 - - k:7 x:3 s:6 - o:4 -"
    fill = "k:9 - x:4 x:3 s:6 - x:4 k:6 t:6 - t:6 t:7 T:7 - T:8 s:7"
    sparse = "k:8 - x:3 - x:4 - x:3 - c:5 - x:3 - x:4 - x:3 x:3"
    d_a = rep(groove, 3) + " " + groove2 + " " + rep(groove, 3) + " " + fill
    d_b = rep(groove2, 7) + " " + fill
    d_intro = rep(sparse, 3) + " " + groove2 + " " + rep(groove, 3) + " " + fill
    d_c = rep(groove, 6) + " " + groove2 + " " + (
        "k:9 - s:5 s:5 s:6 s:6 s:7 s:7 t:7 t:7 T:8 T:8 s:8 s:8 s:9 s:9"
    )

    s.pattern("A", lead=lead_a, keys=comp_row(a_ch, keys_tpl, 57, 4), pad=pad_row(a_ch, 50),
              bass=bass_row(a_ch, bass_groove, 33), drums=d_intro)
    s.pattern("A2", lead=lead_a2, counter=counter_a2, keys=comp_row(a_ch, keys_tpl, 57, 4),
              pad=pad_row(a_ch, 50), bass=bass_row(a_ch, bass_groove, 33), drums=d_a)
    s.pattern("B", lead=lead_b, keys=comp_row(b_ch, keys_tpl, 57, 4), pad=pad_row(b_ch, 52),
              counter=arp_row(b_ch, [0, 2, 1, 3, 2, 4, 3, 1], 69, every=2, vel=":4"),
              bass=bass_row(b_ch, bass_groove, 33), drums=d_b)
    s.pattern("C", lead=lead_c, counter=counter_c, keys=comp_row(c_ch, keys_c, 57, 4),
              pad=pad_row(c_ch, 50), bass=bass_row(c_ch, bass_c, 33), drums=d_c)
    return s.render(["A", "A2", "B", "C"], loop=True), True


# =========================================================================== jingles
def jingle_level_complete() -> tuple[np.ndarray, bool]:
    """F major, 140 BPM: rising fanfare (F -> Bb -> C -> F) ending on an Fmaj9 bell."""
    s = sy.Song(bpm=140, steps_per_beat=4)
    s.channel("lead", inst_lead(0.25, cutoff=6500.0, vib=18.0), gain=0.4,
              fx=chain(ping_pong(60 / 140 * 0.5, 0.3, 0.2, 3500.0), verb(0.25, 0.75)))
    s.channel("harm", inst_lead(0.125, cutoff=4000.0, vib=10.0), gain=0.2,
              fx=verb(0.25, 0.7, pan_pos=0.4))
    s.channel("bell", inst_glock(2.2), gain=0.45, fx=verb(0.4, 0.85, pan_pos=-0.2))
    s.channel("pad", sy.inst_pad(cutoff=2200.0, a=0.05, r=1.4), gain=0.35,
              fx=pad_fx(2000.0, rev=0.4))
    s.channel("bass", inst_bass(), gain=0.32)
    s.channel("drums", sy.drum_kit(), gain=0.45, fx=drum_fx)
    s.pattern(
        "J",
        lead=bars("C5/2 F5/2 A5/2 C6/2 Bb5/3 A5/1 Bb5/2 D6/2",
                  "C6/3 Bb5/1 C6/2 E6/2 F6/8", "-/16"),
        harm=bars("A4/2 C5/2 F5/2 A5/2 F5/3 F5/1 F5/2 Bb5/2",
                  "G5/3 G5/1 G5/2 C6/2 A5/8", "-/16"),
        bell=bars("-/16", "-/8 F5+A5+C6+E6+G6/8", "-/16"),
        pad=bars("F4+A4+C5/8 Bb3+D4+F4/8", "C4+E4+G4/8 F4+A4+C5+E5/8", "-/16"),
        bass=bars("F2/2 -/2 F2/2 -/2 Bb2/2 -/2 Bb2/2 -/2", "C3/2 -/2 C3/2 E3/2 F2/8", "-/16"),
        drums=(
            "k:8 - h:5 - s:7 - h:5 - k:8 - s:6 s:6 s:7 s:7 s:8 s:8 "
            "k:9 - s:6 s:6 s:7 s:7 s:8 s:9 k+o:9 - - - - - - - "
            + " ".join(["-"] * 16)
        ),
    )
    x = s.render(["J"], loop=False, tail=1.2)
    return x[: sy.samples(4.2)], False


def jingle_death() -> tuple[np.ndarray, bool]:
    """D minor, 90 BPM: a deflating three-note fall (A -> F -> D) whose last note sags."""
    beat = 60.0 / 90
    out = sy.silence(1.9, stereo=True)
    lead = inst_lead(0.5, cutoff=3500.0, vib=0.0, s=0.7, r=0.1)
    notes = [("A4", 0.0, beat * 0.5), ("F4", beat * 0.5, beat * 0.5)]
    for name, t0, dur in notes:
        out = sy.place(out, sy.pan(lead(sy.hz(name), dur * 0.9, 0.9), -0.1), t0, 0.5)
    # Last note: D4 that droops a whole tone with a widening vibrato.
    t0, dur = beat, 0.85
    n = dur + 0.1
    f = sy.slide(sy.hz("D4"), sy.hz("C4") * 0.97, n)
    f = sy.vibrato(f, rate=6.0, depth_cents=30.0, delay=0.1)
    x = sy.pulse(f * 1.003, duty=0.5) + 0.6 * sy.pulse(f * 0.997, duty=0.5)
    x = sy.lowpass(x * 0.5, sy.slide(3500.0, 700.0, n)) * sy.adsr(len(f), 0.005, 0.2, 0.7, 0.5)
    out = sy.place(out, sy.pan(x, -0.1), t0, 0.55)
    bass = inst_bass()
    out = sy.place(out, sy.pan(bass(sy.hz("D3"), 0.25, 0.8), 0.0), 0.0, 0.4)
    out = sy.place(out, sy.pan(bass(sy.hz("Bb2"), 0.25, 0.8), 0.0), beat * 0.5, 0.4)
    out = sy.place(out, sy.pan(bass(sy.hz("D2"), 0.8, 0.8), 0.0), beat, 0.4)
    out = sy.place(out, sy.pan(sy.drum_tom(0.6, 110.0), 0.2), beat, 0.4)
    out = fast_reverb(out, mix=0.25, size=0.7, tail=0.0)
    return out[: sy.samples(1.9)], False


def jingle_game_over() -> tuple[np.ndarray, bool]:
    """D minor -> F major, 80 BPM, ~4 s: gentle, ends on a hopeful major chord."""
    s = sy.Song(bpm=80, steps_per_beat=4)
    s.channel("lead", inst_soft_lead(3000.0), gain=0.45,
              fx=chain(ping_pong(60 / 80 * 0.5, 0.3, 0.22, 2800.0), verb(0.3, 0.8)))
    s.channel("bell", inst_glock(2.0), gain=0.4, fx=verb(0.4, 0.85, pan_pos=0.3))
    s.channel("pad", sy.inst_pad(cutoff=1600.0, a=0.15, r=1.2, detune=10.0), gain=0.45,
              fx=pad_fx(1400.0, rev=0.45))
    s.channel("bass", inst_bass(1200.0), gain=0.3)
    s.pattern(
        "G",
        lead=bars("A5/4 F5/2 D5/2 F5/4 D5/2 Bb4/2", "C5/2 D5/2 E5/4 F5/8"),
        bell=bars("-/16", "-/8 F5+A5+C6:6/8"),
        pad=bars("D4+F4+A4/8 Bb3+D4+F4/8", "C4+E4+G4/8 F4+A4+C5/8"),
        bass=bars("D3/8 Bb2/8", "C3/8 F2/8"),
    )
    x = s.render(["G"], loop=False, tail=1.8)
    return x[: sy.samples(4.6)], False


TRACKS: dict[str, Callable[[], tuple[np.ndarray, bool]]] = {
    "title": song_title,
    "level_grass": song_grass,
    "level_sky": song_sky,
    "jingle_level_complete": jingle_level_complete,
    "jingle_death": jingle_death,
    "jingle_game_over": jingle_game_over,
}


# Per-track master EQ (applied inside master(), so loop seams stay continuous).
TRACK_EQ: dict[str, Callable[[np.ndarray], np.ndarray]] = {"title": presence}


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--only", default="", help="comma-separated ids")
    ap.add_argument("--stats", action="store_true", help="print level/seam stats")
    args = ap.parse_args()
    ids = [i for i in args.only.split(",") if i] or list(TRACKS)
    for music_id in ids:
        x, loop = TRACKS[music_id]()
        y = master(x, MUSIC_RMS_DB if loop else JINGLE_RMS_DB, loop, TRACK_EQ.get(music_id))
        path = sy.save_music(music_id, y)
        print(stats(music_id, y, loop) if args.stats else f"wrote {path}")
        if loop:
            check_encoded_loop(path, len(y))


def check_encoded_loop(path: pathlib.Path, expected: int) -> None:
    """Decode the OGG and fail if the encoder changed the loop length (seam gap)."""
    raw = subprocess.run(
        [sy.FFMPEG, "-loglevel", "error", "-i", str(path), "-f", "f32le", "-ac", "2",
         "-ar", str(sy.SR), "-"], check=True, capture_output=True).stdout
    x = np.frombuffer(raw, dtype="<f4").reshape(-1, 2)
    if len(x) != expected:
        raise SystemExit(f"{path.name}: decoded {len(x)} samples, expected {expected}")
    steps = np.abs(np.diff(x, axis=0))
    step = float(np.percentile(steps, 99))
    # A drum hit on the downbeat starts with a steep attack at sample 0; the seam may be as
    # steep as that attack (it is the attack), but no steeper.
    onset = 1.5 * float(steps[:32].max())
    if float(np.abs(x[0] - x[-1]).max()) > max(step, onset):
        raise SystemExit(f"{path.name}: loop seam jump is larger than a normal sample step")


if __name__ == "__main__":
    main()
