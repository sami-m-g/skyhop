"""Shared chiptune-plus synth for Skyhop audio generators (tools/audio/gen_*.py).

numpy only (+ scipy.signal for fast filters). Deterministic: noise takes a seed.

Signals are float64 numpy arrays in [-1, 1]: shape (n,) mono or (n, 2) stereo.

Quick SFX:
    import sys, pathlib
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
    import synth as sy
    f = sy.slide(sy.hz("C5"), sy.hz("C6"), 0.12)
    x = sy.pulse(f, duty=0.25) * sy.adsr(len(f), 0.002, 0.05, 0.4, 0.05)
    sy.save_sfx("jump", sy.finish(x))

Music (tracker style, one token per step, see Song):
    song = sy.Song(bpm=128, steps_per_beat=4, swing=0.1)
    song.channel("lead", sy.inst_pulse(0.25), gain=0.35, pan=-0.2)
    song.channel("drums", sy.drum_kit(), gain=0.5)
    song.pattern("A", lead="C5 . E5 . G5 . - .", drums="k . h . s . h .")
    loop = song.render(["A", "A"], loop=True)  # seamless: tails wrap to the start
    wet = sy.seamless(loop, lambda x: sy.reverb(x, 0.2))
    sy.save_music("title", sy.finish(wet, loop=True))
"""

from __future__ import annotations

import math
import pathlib
import subprocess
import tempfile
import wave
from typing import Callable, Mapping, Sequence

import numpy as np
from scipy import signal as sps

SR = 44100
ROOT = pathlib.Path(__file__).resolve().parents[2]
SFX_DIR = ROOT / "assets" / "audio" / "sfx"
MUSIC_DIR = ROOT / "assets" / "audio" / "music"
FFMPEG = "/opt/homebrew/bin/ffmpeg"
PREVIEW_DIR = pathlib.Path("/tmp/skyhop-preview/audio")

FloatOrArray = float | np.ndarray

# --------------------------------------------------------------------------- pitch
_NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def midi(note: str | int) -> int:
    """'C4' / 'F#3' / 'Bb5' / 60 -> MIDI number (C4 = 60, A4 = 69)."""
    if isinstance(note, int):
        return note
    s = note.strip()
    n = _NOTE[s[0].upper()]
    i = 1
    while i < len(s) and s[i] in "#b":
        n += 1 if s[i] == "#" else -1
        i += 1
    octave = int(s[i:]) if i < len(s) else 4
    return 12 * (octave + 1) + n


def hz(note: str | int | float) -> float:
    if isinstance(note, float):
        return note
    return 440.0 * 2.0 ** ((midi(note) - 69) / 12.0)


def transpose(freq: FloatOrArray, semitones: float) -> FloatOrArray:
    return freq * 2.0 ** (semitones / 12.0)


def samples(seconds: float) -> int:
    return max(0, int(round(seconds * SR)))


def t_axis(n: int) -> np.ndarray:
    return np.arange(n) / SR


def _freq_array(freq: FloatOrArray, dur: float | None) -> np.ndarray:
    if isinstance(freq, np.ndarray):
        return freq.astype(np.float64)
    return np.full(samples(dur or 0.0), float(freq))


def slide(f0: float, f1: float, dur: float, curve: str = "exp") -> np.ndarray:
    """Frequency curve from f0 to f1 over dur seconds ('exp' sounds musical, 'lin')."""
    n = samples(dur)
    if curve == "exp" and f0 > 0 and f1 > 0:
        return f0 * (f1 / f0) ** np.linspace(0, 1, n)
    return np.linspace(f0, f1, n)


def arpeggio(base: float, semitones: Sequence[float], dur: float, rate: float = 30.0) -> np.ndarray:
    """Classic chip arpeggio: cycles base + semitones at `rate` steps per second."""
    n = samples(dur)
    step = np.floor(t_axis(n) * rate).astype(int) % len(semitones)
    offs = np.array(semitones, dtype=np.float64)[step]
    return base * 2.0 ** (offs / 12.0)


def vibrato(freq: FloatOrArray, dur: float | None = None, rate: float = 5.5,
            depth_cents: float = 18.0, delay: float = 0.12) -> np.ndarray:
    """Adds a sine vibrato that fades in after `delay` seconds."""
    f = _freq_array(freq, dur)
    t = t_axis(len(f))
    fade = np.clip((t - delay) / 0.15, 0, 1)
    return f * 2.0 ** (depth_cents * fade * np.sin(2 * np.pi * rate * t) / 1200.0)


# --------------------------------------------------------------------------- oscillators
def _phase(freq: FloatOrArray, dur: float | None) -> np.ndarray:
    f = _freq_array(freq, dur)
    return np.cumsum(f / SR) % 1.0


def pulse(freq: FloatOrArray, dur: float | None = None, duty: float | np.ndarray = 0.5) -> np.ndarray:
    """Band-limited-ish pulse (PolyBLEP) with duty 0.125 / 0.25 / 0.5 for NES-like timbres."""
    f = _freq_array(freq, dur)
    ph = np.cumsum(f / SR) % 1.0
    dt = np.clip(f / SR, 1e-9, 0.5)
    d = np.broadcast_to(np.asarray(duty, dtype=np.float64), ph.shape)
    out = np.where(ph < d, 1.0, -1.0)
    out += _polyblep(ph, dt)
    out -= _polyblep((ph - d) % 1.0, dt)
    return out * 0.8


def square(freq: FloatOrArray, dur: float | None = None) -> np.ndarray:
    return pulse(freq, dur, 0.5)


def _polyblep(ph: np.ndarray, dt: np.ndarray) -> np.ndarray:
    out = np.zeros_like(ph)
    a = ph < dt
    t = ph[a] / dt[a]
    out[a] = t + t - t * t - 1.0
    b = ph > 1.0 - dt
    t = (ph[b] - 1.0) / dt[b]
    out[b] = t * t + t + t + 1.0
    return out


def triangle(freq: FloatOrArray, dur: float | None = None, steps: int = 0) -> np.ndarray:
    """Triangle; steps=16 gives the 4-bit stepped chip triangle."""
    ph = _phase(freq, dur)
    out = 4.0 * np.abs(ph - 0.5) - 1.0
    if steps:
        out = np.round(out * steps / 2) / (steps / 2)
    return out


def saw(freq: FloatOrArray, dur: float | None = None) -> np.ndarray:
    f = _freq_array(freq, dur)
    ph = np.cumsum(f / SR) % 1.0
    dt = np.clip(f / SR, 1e-9, 0.5)
    return (2.0 * ph - 1.0 - _polyblep(ph, dt)) * 0.7


def sine(freq: FloatOrArray, dur: float | None = None) -> np.ndarray:
    return np.sin(2 * np.pi * _phase(freq, dur))


def supersaw(freq: FloatOrArray, dur: float | None = None, voices: int = 5,
             detune_cents: float = 14.0) -> np.ndarray:
    f = _freq_array(freq, dur)
    out = np.zeros_like(f)
    for i in range(voices):
        c = (i - (voices - 1) / 2) / max(1, (voices - 1) / 2) * detune_cents
        out += saw(f * 2 ** (c / 1200.0))
    return out / math.sqrt(voices)


def noise(dur: float, seed: int = 1, color: str = "white") -> np.ndarray:
    """'white', 'pink' (soft), or 'chip' (short-period 1-bit LFSR, metallic)."""
    n = samples(dur)
    rng = np.random.default_rng(seed)
    if color == "chip":
        reg = 0x7FFF ^ (seed & 0x7FFF) or 1
        bits = np.empty(min(n, 93 * 64), dtype=np.float64)
        for i in range(len(bits)):
            fb = (reg ^ (reg >> 6)) & 1
            reg = (reg >> 1) | (fb << 14)
            bits[i] = 1.0 if reg & 1 else -1.0
        return np.resize(bits, n)
    w = rng.uniform(-1, 1, n)
    if color == "pink":
        b, a = [0.049922035, -0.095993537, 0.050612699, -0.004408786], [1, -2.494956002, 2.017265875, -0.522189400]
        w = sps.lfilter(b, a, w) * 3.5
    return w


def sample_hold_noise(dur: float, rate: float, seed: int = 1) -> np.ndarray:
    """Noise held at `rate` Hz: crunchy chip noise whose 'pitch' follows rate."""
    n = samples(dur)
    rng = np.random.default_rng(seed)
    steps = rng.uniform(-1, 1, int(dur * rate) + 2)
    idx = np.floor(t_axis(n) * rate).astype(int)
    return steps[idx]


def fm(freq: FloatOrArray, dur: float | None = None, ratio: float = 2.0,
       index: FloatOrArray = 2.0, feedback: float = 0.0) -> np.ndarray:
    """2-operator FM (bells, plucks, glassy keys). index may be an envelope array."""
    f = _freq_array(freq, dur)
    mph = 2 * np.pi * np.cumsum(f * ratio / SR)
    mod = np.sin(mph)
    if feedback:
        mod = np.sin(mph + feedback * mod)
    cph = 2 * np.pi * np.cumsum(f / SR)
    return np.sin(cph + np.asarray(index) * mod)


# --------------------------------------------------------------------------- envelopes
def adsr(n: int | float, a: float = 0.005, d: float = 0.05, s: float = 0.7, r: float = 0.08,
         curve: float = 2.0) -> np.ndarray:
    """Envelope of n samples (or seconds if float). The release starts at n - r."""
    if isinstance(n, float):
        n = samples(n)
    na, nd, nr = samples(a), samples(d), samples(r)
    ns = max(0, n - na - nd - nr)
    env = np.concatenate([
        np.linspace(0, 1, na, endpoint=False) ** (1 / curve) if na else np.zeros(0),
        s + (1 - s) * (1 - np.linspace(0, 1, nd, endpoint=False)) ** curve if nd else np.zeros(0),
        np.full(ns, s),
        s * (1 - np.linspace(0, 1, nr)) ** curve if nr else np.zeros(0),
    ])
    if len(env) < n:
        env = np.pad(env, (0, n - len(env)))
    return env[:n]


def decay(n: int | float, time: float = 0.2, curve: float = 1.0) -> np.ndarray:
    """Exponential decay that drops ~60 dB over `time` seconds (plucks, drums)."""
    if isinstance(n, float):
        n = samples(n)
    t = t_axis(n)
    return np.exp(-6.9 * t / max(time, 1e-4)) ** curve


def fade(x: np.ndarray, fade_in: float = 0.002, fade_out: float = 0.01) -> np.ndarray:
    y = x.copy()
    ni, no = min(samples(fade_in), len(y)), min(samples(fade_out), len(y))
    if ni:
        y[:ni] *= np.linspace(0, 1, ni)[:, None] if y.ndim == 2 else np.linspace(0, 1, ni)
    if no:
        ramp = np.linspace(1, 0, no)
        y[-no:] *= ramp[:, None] if y.ndim == 2 else ramp
    return y


# --------------------------------------------------------------------------- filters + fx
def _coef(cutoff: float) -> float:
    return 1.0 - math.exp(-2 * math.pi * min(cutoff, SR * 0.45) / SR)


def lowpass(x: np.ndarray, cutoff: FloatOrArray, passes: int = 1) -> np.ndarray:
    """One-pole low-pass (passes=2 for 12 dB/oct). cutoff may be an array (sweeps)."""
    y = x
    for _ in range(passes):
        y = _onepole(y, cutoff)
    return y


def highpass(x: np.ndarray, cutoff: FloatOrArray) -> np.ndarray:
    return x - _onepole(x, cutoff)


def _onepole(x: np.ndarray, cutoff: FloatOrArray) -> np.ndarray:
    if x.ndim == 2:
        return np.stack([_onepole(x[:, c], cutoff) for c in range(x.shape[1])], axis=1)
    if np.isscalar(cutoff) or np.ndim(cutoff) == 0:
        a = _coef(float(cutoff))
        return sps.lfilter([a], [1, a - 1], x)
    # time-varying: process in 64-sample blocks with carried state
    cut = np.asarray(cutoff, dtype=np.float64)
    y = np.empty_like(x)
    zi = np.zeros(1)
    for i in range(0, len(x), 64):
        a = _coef(float(cut[min(i, len(cut) - 1)]))
        y[i : i + 64], zi = sps.lfilter([a], [1, a - 1], x[i : i + 64], zi=zi)
    return y


def bandpass(x: np.ndarray, low: float, high: float) -> np.ndarray:
    return highpass(lowpass(x, high), low)


def bitcrush(x: np.ndarray, bits: int = 6, downsample: int = 1) -> np.ndarray:
    y = x
    if downsample > 1:
        y = np.repeat(y[::downsample], downsample, axis=0)[: len(x)]
    q = 2 ** (bits - 1)
    return np.round(y * q) / q


def drive(x: np.ndarray, amount: float = 2.0) -> np.ndarray:
    return np.tanh(x * amount) / math.tanh(amount)


def delay(x: np.ndarray, time: float = 0.25, feedback: float = 0.35, mix: float = 0.25,
          tone: float = 4000.0, tail: bool = True) -> np.ndarray:
    """Feedback echo with a darkening loop. tail=True extends the signal so repeats ring."""
    d = samples(time)
    if d <= 0:
        return x
    extra = d * int(math.log(0.01) / math.log(max(feedback, 1e-3)) + 1) if tail else 0
    pad = ((0, extra),) + (((0, 0),) if x.ndim == 2 else ())
    dry = np.pad(x, pad)
    wet = np.zeros_like(dry)
    buf = dry.copy()
    gain = 1.0
    for k in range(1, 64):
        gain *= feedback if k > 1 else 1.0
        if gain < 0.005 or k * d >= len(dry):
            break
        buf = lowpass(buf, tone)
        shifted = np.zeros_like(dry)
        shifted[k * d :] = buf[: len(dry) - k * d]
        wet += shifted * gain
    return dry * (1 - mix * 0.5) + wet * mix


def reverb(x: np.ndarray, mix: float = 0.2, size: float = 0.7, damp: float = 5000.0,
           tail: float = 1.2) -> np.ndarray:
    """Light Schroeder reverb (4 combs + 2 allpasses). Returns stereo (slight L/R spread)."""
    mono = to_mono(x)
    n = len(mono) + samples(tail)
    dry = np.pad(mono, (0, n - len(mono)))
    outs = []
    for spread in (0, 23):
        acc = np.zeros(n)
        for ms in (29.7, 37.1, 41.1, 43.7):
            d = samples(ms / 1000.0) + spread
            g = 0.70 + 0.28 * size
            b = np.zeros(d + 1)
            b[0] = 0.0
            b[d] = 1.0
            a = np.zeros(d + 1)
            a[0] = 1.0
            a[d] = -g
            acc += sps.lfilter(b, a, lowpass(dry, damp))
        for ms, g in ((5.0, 0.7), (1.7, 0.7)):
            d = samples(ms / 1000.0) + spread // 3
            b = np.zeros(d + 1)
            b[0] = -g
            b[d] = 1.0
            a = np.zeros(d + 1)
            a[0] = 1.0
            a[d] = -g
            acc = sps.lfilter(b, a, acc)
        outs.append(acc * 0.12)
    wet = np.stack(outs, axis=1)
    base = to_stereo(np.pad(x, ((0, n - len(x)),) + (((0, 0),) if x.ndim == 2 else ())))
    return base * (1 - mix * 0.3) + wet * mix


def chorus(x: np.ndarray, rate: float = 0.8, depth_ms: float = 3.0, mix: float = 0.4) -> np.ndarray:
    mono = to_mono(x)
    n = len(mono)
    t = t_axis(n)
    outs = []
    for phase in (0.0, math.pi / 2):
        d = (depth_ms * 0.5 * (1 + np.sin(2 * np.pi * rate * t + phase)) + 5.0) * SR / 1000.0
        idx = np.clip(np.arange(n) - d, 0, n - 1)
        i0 = np.floor(idx).astype(int)
        frac = idx - i0
        i1 = np.minimum(i0 + 1, n - 1)
        outs.append(mono[i0] * (1 - frac) + mono[i1] * frac)
    return to_stereo(x) * (1 - mix) + np.stack(outs, axis=1) * mix


# --------------------------------------------------------------------------- mixing
def to_mono(x: np.ndarray) -> np.ndarray:
    return x.mean(axis=1) if x.ndim == 2 else x


def to_stereo(x: np.ndarray) -> np.ndarray:
    return x if x.ndim == 2 else np.stack([x, x], axis=1)


def pan(x: np.ndarray, position: float) -> np.ndarray:
    """Equal-power pan, -1 (left) .. 1 (right). Returns stereo."""
    m = to_mono(x)
    ang = (position + 1) * math.pi / 4
    return np.stack([m * math.cos(ang), m * math.sin(ang)], axis=1) * math.sqrt(2)


def mix(*tracks: np.ndarray) -> np.ndarray:
    """Sum signals of any lengths (mono and stereo mixed -> stereo)."""
    if not tracks:
        return np.zeros(0)
    n = max(len(t) for t in tracks)
    stereo = any(t.ndim == 2 for t in tracks)
    out = np.zeros((n, 2)) if stereo else np.zeros(n)
    for t in tracks:
        t = to_stereo(t) if stereo else t
        out[: len(t)] += t
    return out


def place(dst: np.ndarray, src: np.ndarray, at_seconds: float, gain: float = 1.0) -> np.ndarray:
    """Add src into dst at a time offset (dst grows if needed). Returns dst."""
    i = samples(at_seconds)
    need = i + len(src)
    if need > len(dst):
        pad = ((0, need - len(dst)),) + (((0, 0),) if dst.ndim == 2 else ())
        dst = np.pad(dst, pad)
    if dst.ndim == 2 and src.ndim == 1:
        src = to_stereo(src)
    dst[i:need] += src * gain
    return dst


def silence(seconds: float, stereo: bool = False) -> np.ndarray:
    n = samples(seconds)
    return np.zeros((n, 2)) if stereo else np.zeros(n)


def db(v: float) -> float:
    return 10 ** (v / 20.0)


def normalize(x: np.ndarray, peak_db: float = -1.0) -> np.ndarray:
    peak = float(np.max(np.abs(x))) if len(x) else 0.0
    return x if peak < 1e-9 else x * (db(peak_db) / peak)


def limiter(x: np.ndarray, ceiling_db: float = -1.0, release: float = 0.08) -> np.ndarray:
    """Simple peak limiter: instant attack, smooth release, then a soft clip safety."""
    c = db(ceiling_db)
    env = np.abs(to_mono(x)) if x.ndim == 1 else np.max(np.abs(x), axis=1)
    need = np.maximum(env / c, 1.0)
    # smooth gain reduction (peak hold then release)
    a = math.exp(-1.0 / max(1, samples(release)))
    g = sps.lfilter([1 - a], [1, -a], need)
    g = np.maximum(g, need)
    gain = 1.0 / g
    y = x * (gain[:, None] if x.ndim == 2 else gain)
    return np.tanh(y / c * 0.9) * c / math.tanh(0.9)


def finish(x: np.ndarray, peak_db: float = -1.0, loop: bool = False, dc: bool = True) -> np.ndarray:
    """Final polish: DC removal, normalize, limiter; short fades for one-shots only."""
    y = highpass(x, 20.0) if dc else x
    y = normalize(y, peak_db + 0.5)
    y = limiter(y, peak_db)
    if not loop:
        y = fade(y, 0.001, 0.005)
    return y


# --------------------------------------------------------------------------- files
def write_wav(path: pathlib.Path | str, x: np.ndarray, sr: int = SR) -> pathlib.Path:
    """16-bit PCM WAV, mono (n,) or stereo (n, 2)."""
    path = pathlib.Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    data = np.clip(x, -1.0, 1.0)
    pcm = (data * 32767.0).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2 if x.ndim == 2 else 1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())
    return path


def encode_ogg(wav_path: pathlib.Path | str, ogg_path: pathlib.Path | str, quality: int = 6) -> pathlib.Path:
    """ffmpeg's built-in Vorbis encoder (the only one available here). Deterministic
    output bytes are not guaranteed across ffmpeg versions; the audio is."""
    ogg_path = pathlib.Path(ogg_path)
    ogg_path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [FFMPEG, "-y", "-loglevel", "error", "-i", str(wav_path), "-c:a", "vorbis",
         "-strict", "-2", "-q:a", str(quality), "-fflags", "+bitexact",
         "-flags:a", "+bitexact", "-map_metadata", "-1", str(ogg_path)],
        check=True,
    )
    return ogg_path


def save_ogg(x: np.ndarray, ogg_path: pathlib.Path | str, quality: int = 6,
             keep_wav: bool = True) -> pathlib.Path:
    """Write WAV (kept in /tmp/skyhop-preview/audio for listening) then encode OGG.
    The vorbis encoder only accepts stereo here, so mono is duplicated."""
    ogg_path = pathlib.Path(ogg_path)
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    wav = PREVIEW_DIR / (ogg_path.stem + ".wav")
    write_wav(wav, to_stereo(x))
    encode_ogg(wav, ogg_path, quality)
    if not keep_wav:
        wav.unlink(missing_ok=True)
    return ogg_path


def save_sfx(sfx_id: str, x: np.ndarray, quality: int = 6) -> pathlib.Path:
    """assets/audio/sfx/<id>.ogg (AudioService.SFX_PATHS)."""
    return save_ogg(x, SFX_DIR / f"{sfx_id}.ogg", quality)


def save_music(music_id: str, x: np.ndarray, quality: int = 6) -> pathlib.Path:
    """assets/audio/music/<id>.ogg (AudioService.MUSIC_PATHS). Loops play end -> start."""
    return save_ogg(x, MUSIC_DIR / f"{music_id}.ogg", quality)


# --------------------------------------------------------------------------- instruments
# An instrument is f(freq_hz, dur_seconds, velocity 0..1) -> mono np.ndarray. It may
# return more than dur seconds (release tail); the sequencer mixes the overhang.
Instrument = Callable[[float, float, float], np.ndarray]


def inst_pulse(duty: float = 0.25, a: float = 0.004, d: float = 0.08, s: float = 0.6,
               r: float = 0.06, vib: float = 12.0, cutoff: float = 7000.0) -> Instrument:
    def play(f: float, dur: float, vel: float) -> np.ndarray:
        n = dur + r
        freq = vibrato(f, n, depth_cents=vib, delay=0.15) if vib else _freq_array(f, n)
        return lowpass(pulse(freq, duty=duty), cutoff) * adsr(len(freq), a, d, s, r) * vel
    return play


def inst_triangle_bass(r: float = 0.03, steps: int = 16) -> Instrument:
    def play(f: float, dur: float, vel: float) -> np.ndarray:
        n = dur + r
        x = triangle(f, n, steps=steps) + 0.25 * sine(f / 2, n)
        return x * adsr(n, 0.002, 0.05, 0.85, r) * vel
    return play


def inst_pluck(bright: float = 3500.0, time: float = 0.35, duty: float = 0.5) -> Instrument:
    """Soft guitar/harp-like pluck: pulse through a closing filter, exponential decay."""
    def play(f: float, dur: float, vel: float) -> np.ndarray:
        n = max(dur, time) + 0.05
        x = pulse(f, n, duty)
        cut = bright * decay(n, time * 0.6) + f * 1.5
        return lowpass(x, cut, passes=2) * decay(n, time) * vel
    return play


def inst_bell(ratio: float = 3.5, index: float = 2.5, time: float = 0.9) -> Instrument:
    def play(f: float, dur: float, vel: float) -> np.ndarray:
        n = max(dur, time)
        env = decay(n, time)
        return fm(f, n, ratio, index * decay(n, time * 0.4)) * env * vel * 0.8
    return play


def inst_pad(cutoff: float = 1800.0, a: float = 0.25, r: float = 0.5, detune: float = 9.0) -> Instrument:
    def play(f: float, dur: float, vel: float) -> np.ndarray:
        n = dur + r
        x = supersaw(f, n, voices=3, detune_cents=detune)
        return lowpass(x, cutoff, passes=2) * adsr(n, a, 0.2, 0.8, r) * vel * 0.6
    return play


def inst_fm_keys(ratio: float = 1.0, index: float = 1.6, time: float = 0.6) -> Instrument:
    def play(f: float, dur: float, vel: float) -> np.ndarray:
        n = dur + 0.12
        idx = index * (0.35 + 0.65 * decay(n, time))
        return fm(f, n, ratio, idx) * adsr(n, 0.003, time, 0.5, 0.12) * vel * 0.8
    return play


def drum_kick(vel: float = 1.0, pitch: float = 1.0) -> np.ndarray:
    n = 0.28
    f = 50 * pitch + 110 * pitch * decay(n, 0.05)
    body = sine(f) * decay(n, 0.26)
    click = lowpass(noise(n, 3), 4000) * decay(n, 0.008) * 0.25
    return drive(body + click, 1.5) * vel


def drum_snare(vel: float = 1.0, seed: int = 7) -> np.ndarray:
    n = 0.2
    body = triangle(slide(220, 160, n)) * decay(n, 0.07)
    nz = bandpass(noise(n, seed), 900, 8000) * decay(n, 0.16)
    return (0.55 * body + 0.9 * nz) * vel


def drum_hat(vel: float = 1.0, open_: bool = False, seed: int = 11) -> np.ndarray:
    n = 0.22 if open_ else 0.05
    return highpass(noise(n, seed), 7000) * decay(n, n * 0.9) * vel * 0.6


def drum_clap(vel: float = 1.0, seed: int = 5) -> np.ndarray:
    n = 0.18
    nz = bandpass(noise(n, seed), 900, 5000)
    env = decay(n, 0.12)
    t = t_axis(samples(n))
    for k in (0.0, 0.011, 0.022):
        env = env + 0.8 * np.exp(-((t - k) / 0.003) ** 2)
    return nz * env * vel * 0.5


def drum_tom(vel: float = 1.0, base: float = 140.0) -> np.ndarray:
    n = 0.25
    return sine(slide(base * 1.6, base, n)) * decay(n, 0.22) * vel


def drum_shaker(vel: float = 1.0, seed: int = 13) -> np.ndarray:
    n = 0.07
    env = adsr(n, 0.02, 0.02, 0.4, 0.03)
    return highpass(noise(n, seed), 5000) * env * vel * 0.35


DRUMS: dict[str, Callable[[float], np.ndarray]] = {
    "k": drum_kick,
    "s": drum_snare,
    "h": drum_hat,
    "o": lambda v: drum_hat(v, open_=True),
    "c": drum_clap,
    "t": drum_tom,
    "T": lambda v: drum_tom(v, 95.0),
    "x": drum_shaker,
}


def drum_kit(kit: Mapping[str, Callable[[float], np.ndarray]] | None = None) -> Instrument:
    """Drum channel: tokens are kit letters (k kick, s snare, h hat, o open hat, c clap,
    t/T toms, x shaker). Combine with '+': 'k+h'. The freq argument carries the token."""
    use = dict(DRUMS)
    if kit:
        use.update(kit)

    def play(f: float, dur: float, vel: float) -> np.ndarray:  # pragma: no cover - dispatch
        raise RuntimeError("drum_kit instruments are dispatched by Song")

    play.kit = use  # type: ignore[attr-defined]
    return play


# --------------------------------------------------------------------------- sequencer
class Song:
    """Tracker-style sequencer.

    Pattern strings hold one whitespace-separated token per step:
      'C5', 'F#4', 'Bb3'   note on (optional velocity suffix ':0'..':9', e.g. 'C5:6')
      '.'                  hold / continue the previous note (or stay silent)
      '-'                  note off (rest)
      drums: 'k', 's', 'h', 'k+h', 's:5' (see drum_kit)
      chords: 'C4+E4+G4'
    Steps are 1/steps_per_beat of a beat. swing (0..0.5) delays every odd step.
    Each pattern may cover several channels; every channel in a pattern should have the
    same number of steps (shorter ones are padded with rests)."""

    def __init__(self, bpm: float, steps_per_beat: int = 4, swing: float = 0.0) -> None:
        self.bpm = bpm
        self.steps_per_beat = steps_per_beat
        self.swing = swing
        self.channels: dict[str, dict] = {}
        self.patterns: dict[str, dict[str, list[str]]] = {}

    @property
    def step_seconds(self) -> float:
        return 60.0 / self.bpm / self.steps_per_beat

    def channel(self, name: str, instrument: Instrument, gain: float = 0.5, pan: float = 0.0,
                transpose: int = 0, fx: Callable[[np.ndarray], np.ndarray] | None = None) -> "Song":
        """fx receives the channel's mono track and may return mono or stereo."""
        self.channels[name] = {
            "inst": instrument, "gain": gain, "pan": pan, "transpose": transpose, "fx": fx,
        }
        return self

    def pattern(self, name: str, **channel_rows: str) -> "Song":
        self.patterns[name] = {ch: row.split() for ch, row in channel_rows.items()}
        return self

    def pattern_steps(self, name: str) -> int:
        return max((len(v) for v in self.patterns[name].values()), default=0)

    def length_seconds(self, order: Sequence[str]) -> float:
        return sum(self.pattern_steps(p) for p in order) * self.step_seconds

    def _step_time(self, step: int) -> float:
        t = step * self.step_seconds
        if step % 2 == 1:
            t += self.swing * self.step_seconds
        return t

    def _events(self, order: Sequence[str], ch: str) -> list[tuple[int, int, str, float]]:
        """(start_step, length_steps, token, velocity) per note for a channel."""
        events: list[tuple[int, int, str, float]] = []
        step = 0
        current: list | None = None
        for pname in order:
            rows = self.patterns[pname]
            steps = self.pattern_steps(pname)
            row = rows.get(ch, [])
            for i in range(steps):
                tok = row[i] if i < len(row) else "-"
                if tok == ".":
                    if current is not None:
                        current[1] += 1
                elif tok == "-":
                    current = None
                else:
                    vel = 1.0
                    if ":" in tok:
                        tok, v = tok.split(":", 1)
                        vel = (int(v) + 1) / 10.0
                    current = [step + i, 1, tok, vel]
                    events.append(current)  # type: ignore[arg-type]
            step += steps
        return [tuple(e) for e in events]  # type: ignore[misc]

    def render(self, order: Sequence[str], loop: bool = True, tail: float = 2.0) -> np.ndarray:
        """Stereo render. loop=True renders the order twice and returns the second pass,
        so release tails, delays and reverb from the end wrap into the start: the
        result loops seamlessly with Godot's loop (end -> start)."""
        total = self.length_seconds(order)
        seq = list(order) * (2 if loop else 1)
        out = np.zeros((samples(total * (2 if loop else 1) + tail), 2))
        for ch, cfg in self.channels.items():
            track = np.zeros(len(out))
            inst = cfg["inst"]
            kit = getattr(inst, "kit", None)
            for start, length, tok, vel in self._events(seq, ch):
                t0 = self._step_time(start)
                dur = length * self.step_seconds
                if kit is not None:
                    for part in tok.split("+"):
                        if part in kit:
                            track = place(track, kit[part](vel), t0)
                    continue
                for part in tok.split("+"):
                    f = hz(part)
                    if cfg["transpose"]:
                        f = transpose(f, cfg["transpose"])
                    track = place(track, inst(f, dur, vel), t0)
            track = track[: len(out)]
            st = cfg["fx"](track) if cfg["fx"] else track
            st = pan(st, cfg["pan"]) if st.ndim == 1 else st
            st = st[: len(out)]
            out[: len(st)] += st * cfg["gain"]
        if loop:
            n = samples(total)
            return out[n : 2 * n]
        return out[: samples(total + tail)]


def loop_wrap(x: np.ndarray, loop_samples: int) -> np.ndarray:
    """Fold everything past loop_samples back onto the start (for hand-built loops)."""
    head = x[:loop_samples].copy()
    rest = x[loop_samples:]
    while len(rest):
        k = min(len(rest), loop_samples)
        head[:k] += rest[:k]
        rest = rest[k:]
    return head


def seamless(loop: np.ndarray, fx: Callable[[np.ndarray], np.ndarray]) -> np.ndarray:
    """Apply a tail-producing effect (reverb, delay) to a loop without a seam: the loop is
    played twice through fx and the second pass is kept, so the end's tail is already
    ringing at the start.  e.g. seamless(loop, lambda x: reverb(x, 0.25))"""
    n = len(loop)
    twice = np.concatenate([loop, loop], axis=0)
    y = fx(twice)
    return y[n : 2 * n]
