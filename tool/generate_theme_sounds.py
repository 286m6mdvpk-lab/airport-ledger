"""Synthesize original offline UI feedback sounds for all five app themes.

No external samples are used. Every WAV is generated from sine/FM/noise/percussion
math and normalized with short fades to avoid clipping and speaker pops.
"""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUTPUT_ROOT = ROOT / "assets" / "audio"
SAMPLE_RATE = 44100
TAU = math.tau

EFFECTS = (
    "new_task",
    "notify",
    "arrive",
    "leave",
    "edit_time",
    "copy_sentence",
    "scan_start",
    "scan_ok",
    "scan_fail",
    "shutter",
    "battery_ok",
    "wechat_sent",
    "pdf_done",
    "warn_reset_delete",
    "teach_next",
    "teach_prev",
    "theme_switch",
)


def blank(duration: float) -> list[float]:
    return [0.0] * int(duration * SAMPLE_RATE)


def add(buffer: list[float], start: float, signal: list[float], gain: float = 1.0) -> None:
    offset = int(start * SAMPLE_RATE)
    end = min(len(buffer), offset + len(signal))
    for index in range(max(0, offset), end):
        buffer[index] += signal[index - offset] * gain


def envelope(t: float, duration: float, attack: float, decay: float) -> float:
    rise = min(1.0, t / max(0.0001, attack))
    fall = math.exp(-decay * max(0.0, t - attack))
    end_fade = min(1.0, max(0.0, (duration - t) / 0.035))
    return rise * fall * end_fade


def tone(
    frequency: float,
    duration: float,
    wave_type: str = "sine",
    attack: float = 0.008,
    decay: float = 5.0,
) -> list[float]:
    result: list[float] = []
    phase = 0.0
    for index in range(int(duration * SAMPLE_RATE)):
        t = index / SAMPLE_RATE
        phase += TAU * frequency / SAMPLE_RATE
        if wave_type == "square":
            raw = 1.0 if math.sin(phase) >= 0 else -1.0
        elif wave_type == "triangle":
            raw = 2.0 / math.pi * math.asin(math.sin(phase))
        elif wave_type == "saw":
            raw = 2.0 * ((phase / TAU) % 1.0) - 1.0
        else:
            raw = math.sin(phase)
        result.append(raw * envelope(t, duration, attack, decay))
    return result


def fm_tone(
    carrier: float,
    duration: float,
    ratio: float = 2.01,
    index: float = 2.0,
    decay: float = 5.0,
) -> list[float]:
    result: list[float] = []
    for sample in range(int(duration * SAMPLE_RATE)):
        t = sample / SAMPLE_RATE
        mod = math.sin(TAU * carrier * ratio * t) * index * math.exp(-t * 7)
        value = math.sin(TAU * carrier * t + mod)
        result.append(value * envelope(t, duration, 0.006, decay))
    return result


def noisy(
    duration: float,
    lowpass: float = 0.65,
    decay: float = 30.0,
    seed: int = 1,
) -> list[float]:
    rng = random.Random(seed)
    result: list[float] = []
    state = 0.0
    for sample in range(int(duration * SAMPLE_RATE)):
        t = sample / SAMPLE_RATE
        state = state * lowpass + rng.uniform(-1, 1) * (1 - lowpass)
        result.append(state * math.exp(-t * decay))
    return result


def sweep(
    start_hz: float,
    end_hz: float,
    duration: float,
    decay: float = 3.0,
    wave_type: str = "sine",
) -> list[float]:
    result: list[float] = []
    phase = 0.0
    for sample in range(int(duration * SAMPLE_RATE)):
        t = sample / SAMPLE_RATE
        ratio = t / duration
        hz = start_hz + (end_hz - start_hz) * ratio
        phase += TAU * hz / SAMPLE_RATE
        value = math.sin(phase) if wave_type == "sine" else (
            1.0 if math.sin(phase) >= 0 else -1.0
        )
        result.append(value * envelope(t, duration, 0.006, decay))
    return result


def kick(start_hz: float = 118, end_hz: float = 42, duration: float = 0.28) -> list[float]:
    result: list[float] = []
    phase = 0.0
    for sample in range(int(duration * SAMPLE_RATE)):
        t = sample / SAMPLE_RATE
        hz = end_hz + (start_hz - end_hz) * math.exp(-t * 24)
        phase += TAU * hz / SAMPLE_RATE
        result.append(math.sin(phase) * math.exp(-t * 11))
    return result


def echo(signal: list[float], taps: tuple[tuple[float, float], ...]) -> list[float]:
    extra = max((delay for delay, _ in taps), default=0.0)
    result = signal + [0.0] * int(extra * SAMPLE_RATE)
    for delay, gain in taps:
        add(result, delay, signal, gain)
    return result


def wood_tock(
    pitch: float = 205.0,
    duration: float = 0.16,
    hardness: float = 1.0,
) -> list[float]:
    """A dry, layered wooden block hit rather than a musical beep."""
    result = blank(duration)
    phase = 0.0
    for sample in range(int(duration * SAMPLE_RATE)):
        t = sample / SAMPLE_RATE
        hz = pitch * (1.0 + 0.34 * math.exp(-t * 38))
        phase += TAU * hz / SAMPLE_RATE
        body = math.sin(phase) * math.exp(-t * 25)
        overtone = math.sin(phase * 2.87) * math.exp(-t * 42) * 0.24
        result[sample] = (body + overtone) * hardness
    add(result, 0, noisy(0.052, lowpass=0.38, decay=72, seed=int(pitch)), 0.5)
    return result


def stone_hit(seed: int, hardness: float = 1.0) -> list[float]:
    """Short granular stone impact with a low body thump."""
    duration = 0.2
    result = blank(duration)
    add(result, 0, noisy(0.15, lowpass=0.3, decay=49, seed=seed), 0.9 * hardness)
    add(result, 0.008, noisy(0.09, lowpass=0.14, decay=80, seed=seed + 7), 0.52 * hardness)
    add(result, 0, kick(108, 64, 0.17), 0.38 * hardness)
    return result


def piston_click(seed: int) -> list[float]:
    """A compact redstone/piston two-stage mechanical click."""
    result = blank(0.19)
    add(result, 0, noisy(0.025, lowpass=0.16, decay=120, seed=seed), 0.8)
    add(result, 0.018, tone(310, 0.055, "square", attack=0.002, decay=48), 0.26)
    add(result, 0.064, noisy(0.12, lowpass=0.36, decay=36, seed=seed + 1), 0.44)
    add(result, 0.08, tone(118, 0.09, "triangle", decay=35), 0.34)
    return result


def chest_creak(seed: int) -> list[float]:
    """Wooden hinge squeak followed by a small latch knock."""
    result = blank(0.48)
    add(result, 0, noisy(0.22, lowpass=0.82, decay=9, seed=seed), 0.16)
    add(result, 0.02, sweep(145, 335, 0.25, decay=3.8, wave_type="saw"), 0.21)
    add(result, 0.15, wood_tock(178, 0.14, 0.6), 0.52)
    add(result, 0.34, wood_tock(238, 0.12, 0.55), 0.44)
    return result


def xp_glint(seed: int) -> list[float]:
    """Bright glassy pickup tones with airy sparkle."""
    result = blank(0.42)
    notes = (659.25, 880.0, 1318.51, 1760.0)
    for index, frequency in enumerate(notes):
        add(
            result,
            index * 0.045,
            tone(frequency, 0.24, "triangle", attack=0.003, decay=12),
            0.22,
        )
        add(
            result,
            index * 0.045,
            fm_tone(frequency * 2, 0.18, ratio=2.0, index=1.2, decay=16),
            0.08,
        )
    add(result, 0, noisy(0.2, lowpass=0.12, decay=24, seed=seed), 0.12)
    return result


def motif(buffer: list[float], notes: list[float], spacing: float, duration: float, wave_type: str = "sine", gain: float = 1.0) -> None:
    for index, frequency in enumerate(notes):
        add(buffer, index * spacing, tone(frequency, duration, wave_type), gain)


def base_duration(theme: str, effect: str) -> float:
    if theme == "rose":
        return 1.05 if effect == "new_task" else 1.3 if effect == "pdf_done" else 0.85 if effect == "theme_switch" else 0.34
    if theme == "sanrio":
        return 0.62 if effect == "new_task" else 0.72 if effect == "pdf_done" else 0.18
    if theme == "spiderverse":
        return 0.85 if effect == "new_task" else 1.05 if effect == "pdf_done" else 0.45
    if theme == "elden":
        return 1.55 if effect == "new_task" else 1.25 if effect == "leave" else 1.8 if effect == "pdf_done" else 1.35 if effect == "theme_switch" else 0.55
    if effect == "new_task":
        return 0.42
    if effect in {"leave", "pdf_done", "theme_switch"}:
        return 0.72
    return 0.24


def rose_sound(effect: str) -> list[float]:
    duration = base_duration("rose", effect)
    buffer = blank(duration)
    d9 = (293.66, 369.99, 440.0, 554.37)
    action_motifs = {
        "notify": (880.0, 1174.66),
        "arrive": (523.25, 659.25),
        "leave": (440.0, 329.63),
        "edit_time": (1480.0, 1480.0),
        "copy_sentence": (1046.5, 1318.51),
        "scan_start": (520.0, 920.0),
        "scan_ok": (1174.66, 1760.0),
        "scan_fail": (196.0, 174.61),
        "battery_ok": (1174.66, 1567.98),
        "wechat_sent": (987.77, 1318.51),
        "teach_next": (740.0, 880.0),
        "teach_prev": (440.0, 523.25),
    }
    if effect == "new_task":
        for frequency in d9:
            add(buffer, 0, fm_tone(frequency, 0.95, ratio=1.01, index=1.4, decay=2.8), 0.3)
        add(buffer, 0, kick(104, 58, 0.32), 0.8)
        add(buffer, 0.34, noisy(0.1, decay=38, seed=11), 0.45)
        add(buffer, 0.52, fm_tone(1174.66, 0.45, ratio=2.0, index=2.4, decay=7), 0.42)
    elif effect == "pdf_done":
        motif(buffer, [880.0, 1108.73, 1318.51], 0.18, 0.65, gain=0.64)
        for frequency in (293.66, 440.0, 554.37):
            add(buffer, 0.25, fm_tone(frequency, 0.95, ratio=1.0, index=1.2, decay=2.8), 0.25)
        add(buffer, 0.85, fm_tone(1760, 0.35, index=2.5), 0.3)
    elif effect == "theme_switch":
        motif(buffer, [293.66, 440.0, 587.33, 739.99], 0.11, 0.48, gain=0.5)
        add(buffer, 0.52, fm_tone(1318.51, 0.34, ratio=2.0, index=2.0), 0.44)
    elif effect == "warn_reset_delete":
        add(buffer, 0, fm_tone(146.83, 0.34, ratio=0.5, index=3.5, decay=7), 0.7)
        add(buffer, 0.11, fm_tone(138.59, 0.3, ratio=0.5, index=3.5, decay=7), 0.45)
    elif effect == "shutter":
        add(buffer, 0, noisy(0.09, lowpass=0.35, decay=55, seed=12), 0.8)
        add(buffer, 0.04, tone(1500, 0.04, decay=65), 0.45)
    elif effect == "scan_start":
        add(buffer, 0, sweep(520, 920, 0.34, decay=1.8), 0.65)
    elif effect == "scan_fail":
        add(buffer, 0, fm_tone(196, 0.34, ratio=0.5, index=3.2, decay=6), 0.58)
        add(buffer, 0.07, fm_tone(174.61, 0.27, ratio=0.5, index=3.2, decay=6), 0.34)
    elif effect == "edit_time":
        add(buffer, 0, noisy(0.055, decay=90, seed=13), 0.7)
        add(buffer, 0.08, noisy(0.055, decay=90, seed=14), 0.55)
        add(buffer, 0.01, tone(1480, 0.07, decay=55), 0.35)
    else:
        notes = action_motifs.get(effect, (740.0, 880.0))
        for index, frequency in enumerate(notes):
            add(buffer, index * 0.095, fm_tone(frequency, 0.3, ratio=2.01, index=2.0), 0.56)
        if effect in {"copy_sentence", "wechat_sent"}:
            add(buffer, 0.03, noisy(0.12, lowpass=0.45, decay=28, seed=15), 0.2)
    return echo(buffer, ((0.075, 0.14), (0.14, 0.07)))


def sanrio_sound(effect: str) -> list[float]:
    duration = base_duration("sanrio", effect)
    buffer = blank(duration)
    music_box = {
        "new_task": (523.25, 659.25, 783.99, 1046.5),
        "notify": (783.99, 987.77),
        "arrive": (659.25, 880.0),
        "leave": (880.0, 659.25),
        "copy_sentence": (783.99, 1046.5),
        "scan_start": (523.25, 659.25, 783.99),
        "scan_ok": (659.25, 783.99, 987.77, 1318.51),
        "scan_fail": (392.0, 329.63),
        "battery_ok": (987.77, 1318.51),
        "wechat_sent": (783.99, 1046.5),
        "teach_next": (523.25, 659.25),
        "teach_prev": (440.0, 523.25),
        "theme_switch": (523.25, 659.25, 783.99, 1046.5),
        "pdf_done": (523.25, 659.25, 783.99),
        "warn_reset_delete": (392.0, 349.23),
    }
    notes = music_box.get(effect, (659.25, 783.99))
    for index, frequency in enumerate(notes):
        add(buffer, index * 0.08, tone(frequency, 0.32, decay=7), 0.4)
        add(buffer, index * 0.08, tone(frequency * 2, 0.2, decay=11), 0.16)
    if effect in {"new_task", "theme_switch"}:
        add(buffer, 0, sweep(520, 1180, 0.23, decay=1.6), 0.2)
        add(buffer, 0.19, noisy(0.08, lowpass=0.25, decay=45, seed=21), 0.16)
    if effect == "scan_start":
        add(buffer, 0, sweep(400, 980, 0.23, decay=2.2), 0.36)
    if effect == "scan_ok":
        add(buffer, 0.28, tone(1567.98, 0.28, decay=8), 0.25)
    if effect == "scan_fail":
        add(buffer, 0.13, tone(261.63, 0.3, decay=5), 0.28)
    if effect in {"copy_sentence", "wechat_sent"}:
        add(buffer, 0.02, sweep(900, 1400, 0.16, decay=2.8), 0.16)
    if effect == "shutter":
        add(buffer, 0, sweep(1200, 760, 0.11, decay=8), 0.38)
        add(buffer, 0.05, noisy(0.07, lowpass=0.2, decay=55, seed=22), 0.22)
    if effect == "pdf_done":
        add(buffer, 0.25, sweep(700, 1700, 0.36, decay=2.2), 0.22)
        add(buffer, 0.38, tone(1567.98, 0.26, decay=7), 0.25)
    return echo(buffer, ((0.09, 0.18), (0.18, 0.08)))


def spider_sound(effect: str) -> list[float]:
    duration = base_duration("spiderverse", effect)
    buffer = blank(duration)
    chord_map = {
        "new_task": (130.81, 164.81, 196.0),
        "leave": (146.83, 174.61, 220.0),
        "scan_ok": (196.0, 246.94, 293.66),
        "theme_switch": (110.0, 164.81, 220.0, 329.63),
        "pdf_done": (130.81, 196.0, 261.63, 329.63),
    }
    for frequency in chord_map.get(effect, (146.83, 220.0)):
        add(buffer, 0, tone(frequency, min(duration, 0.65), "saw", attack=0.004, decay=4.5), 0.16)
    if effect == "new_task":
        add(buffer, 0, sweep(260, 1250, 0.24, wave_type="square"), 0.42)
        add(buffer, 0.18, kick(120, 44, 0.36), 0.8)
        add(buffer, 0.34, noisy(0.15, lowpass=0.3, decay=20, seed=31), 0.5)
        add(buffer, 0.5, sweep(1500, 320, 0.23), 0.3)
    elif effect == "notify":
        add(buffer, 0, noisy(0.09, decay=55, seed=32), 0.55)
        add(buffer, 0.08, sweep(1800, 650, 0.2), 0.45)
        add(buffer, 0.19, noisy(0.06, decay=80, seed=33), 0.35)
    elif effect == "arrive":
        add(buffer, 0, kick(105, 48, 0.26), 0.75)
        add(buffer, 0.13, kick(95, 44, 0.26), 0.62)
        add(buffer, 0.1, tone(329.63, 0.34, "triangle", decay=7), 0.35)
    elif effect == "leave":
        add(buffer, 0, noisy(0.16, lowpass=0.2, decay=28, seed=34), 0.75)
        add(buffer, 0.03, kick(135, 39, 0.45), 0.9)
        add(buffer, 0.28, sweep(1700, 380, 0.36), 0.42)
        motif(buffer, [293.66, 369.99, 440.0], 0.1, 0.45, wave_type="triangle", gain=0.28)
    elif effect == "scan_ok":
        add(buffer, 0, noisy(0.11, lowpass=0.22, decay=32, seed=35), 0.65)
        add(buffer, 0.07, sweep(1700, 520, 0.23), 0.52)
        motif(buffer, [392.0, 493.88, 587.33], 0.08, 0.35, gain=0.38)
    elif effect == "scan_fail":
        add(buffer, 0, sweep(520, 210, 0.28, wave_type="square"), 0.4)
        add(buffer, 0.12, noisy(0.24, decay=16, seed=36), 0.35)
        add(buffer, 0.22, kick(76, 40, 0.25), 0.5)
    elif effect == "warn_reset_delete":
        add(buffer, 0, kick(88, 36, 0.42), 0.9)
        add(buffer, 0, noisy(0.25, lowpass=0.18, decay=20, seed=37), 0.4)
        add(buffer, 0.15, sweep(700, 280, 0.2, wave_type="square"), 0.3)
    elif effect == "pdf_done":
        for index in range(3):
            add(buffer, index * 0.16, kick(118, 45, 0.3), 0.72)
        motif(buffer, [261.63, 329.63, 392.0, 523.25], 0.11, 0.55, "triangle", 0.32)
    elif effect == "wechat_sent":
        add(buffer, 0, sweep(300, 1700, 0.38), 0.42)
        add(buffer, 0.3, tone(659.25, 0.24, "triangle"), 0.34)
        add(buffer, 0.38, tone(880.0, 0.27, "triangle"), 0.28)
    elif effect == "shutter":
        add(buffer, 0, noisy(0.08, lowpass=0.25, decay=60, seed=38), 0.82)
        add(buffer, 0.03, sweep(1800, 700, 0.1), 0.4)
    elif effect == "theme_switch":
        add(buffer, 0, sweep(240, 1500, 0.21, wave_type="square"), 0.42)
        add(buffer, 0.19, kick(120, 42, 0.34), 0.78)
        motif(buffer, [164.81, 220.0, 329.63], 0.09, 0.4, "saw", 0.23)
    else:
        add(buffer, 0, sweep(1500 if effect == "teach_next" else 650, 650 if effect == "teach_next" else 1500, 0.14), 0.34)
        add(buffer, 0.06, noisy(0.05, decay=85, seed=39), 0.32)
    return buffer


def elden_sound(effect: str) -> list[float]:
    duration = base_duration("elden", effect)
    buffer = blank(duration)
    motifs = {
        "new_task": (146.83, 220.0, 233.08, 220.0, 293.66),
        "leave": (293.66, 349.23, 329.63, 293.66),
        "scan_ok": (293.66, 440.0, 587.33),
        "scan_fail": (146.83, 138.59),
        "battery_ok": (440.0, 587.33),
        "wechat_sent": (293.66, 440.0),
        "theme_switch": (146.83, 220.0, 233.08, 220.0, 293.66),
        "warn_reset_delete": (110.0, 103.83),
        "teach_next": (293.66, 349.23),
        "teach_prev": (220.0, 174.61),
    }
    notes = motifs.get(effect, (293.66, 440.0))
    spacing = 0.15 if duration > 1.0 else 0.09
    for index, frequency in enumerate(notes):
        # Choir/brass blend: warm harmonics, slow attack, light breath noise.
        add(buffer, index * spacing, tone(frequency, min(1.25, duration), "saw", attack=0.08, decay=2.3), 0.17)
        add(buffer, index * spacing, tone(frequency * 2, min(1.1, duration), "triangle", attack=0.07, decay=2.8), 0.09)
    for frequency in (73.42, 110.0):
        add(buffer, 0, tone(frequency, duration, "sine", attack=0.12, decay=2.0), 0.28)
    add(buffer, 0, noisy(duration, lowpass=0.72, decay=4.5, seed=41), 0.12)
    if effect == "new_task":
        add(buffer, 0, kick(84, 38, 0.5), 0.45)
        add(buffer, 0.82, fm_tone(880, 0.65, ratio=1.0, index=0.7, decay=3.0), 0.16)
    if effect == "leave":
        add(buffer, 0.2, kick(82, 38, 0.48), 0.5)
        add(buffer, 0.48, tone(220.0, 0.8, "saw", attack=0.09, decay=2.2), 0.18)
    if effect == "scan_ok":
        add(buffer, 0, fm_tone(1174.66, 0.7, ratio=1.5, index=1.1, decay=3.2), 0.28)
        add(buffer, 0.08, tone(587.33, 0.7, "triangle", attack=0.04, decay=3.5), 0.24)
    if effect == "scan_fail":
        add(buffer, 0, tone(73.42, 0.55, "saw", attack=0.03, decay=4.5), 0.38)
        add(buffer, 0.06, kick(68, 36, 0.42), 0.45)
    if effect == "pdf_done":
        for time in (0.0, 0.22, 0.44):
            add(buffer, time, kick(86, 38, 0.38), 0.55)
        for frequency in (146.83, 220.0, 293.66, 440.0):
            add(buffer, 0.5, tone(frequency, 1.2, "saw", attack=0.08, decay=2.2), 0.13)
        add(buffer, 1.25, fm_tone(73.42, 0.55, ratio=2.0, index=1.1, decay=3.0), 0.36)
        add(buffer, 1.34, noisy(0.16, lowpass=0.35, decay=25, seed=42), 0.28)
    if effect == "warn_reset_delete":
        add(buffer, 0, noisy(0.26, lowpass=0.2, decay=22, seed=43), 0.45)
        add(buffer, 0.08, tone(82.41, 0.55, "saw", attack=0.015, decay=4.0), 0.36)
    if effect == "shutter":
        add(buffer, 0, noisy(0.1, lowpass=0.38, decay=44, seed=44), 0.55)
        add(buffer, 0.02, tone(146.83, 0.13, "triangle", decay=22), 0.28)
    return echo(buffer, ((0.16, 0.28), (0.31, 0.18), (0.52, 0.1)))


def minecraft_sound(effect: str) -> list[float]:
    duration = base_duration("minecraft", effect)
    buffer = blank(duration)
    random_seed = 50 + EFFECTS.index(effect)
    if effect == "new_task":
        add(buffer, 0, chest_creak(random_seed), 0.86)
        add(buffer, 0.24, xp_glint(random_seed + 1), 0.62)
        return buffer
    pitch_map = {
        "notify": (220.0, 330.0),
        "arrive": (196.0, 293.66),
        "leave": (659.25, 987.77),
        "edit_time": (180.0, 210.0),
        "copy_sentence": (880.0, 1318.51),
        "scan_start": (330.0, 740.0),
        "scan_ok": (659.25, 880.0, 1318.51),
        "scan_fail": (146.83, 110.0),
        "battery_ok": (740.0, 987.77),
        "wechat_sent": (392.0, 523.25),
        "pdf_done": (523.25, 659.25, 783.99, 1046.5),
        "warn_reset_delete": (110.0, 98.0),
        "teach_next": (440.0, 587.33),
        "teach_prev": (293.66, 220.0),
        "theme_switch": (392.0, 659.25),
    }
    notes = pitch_map.get(effect, (440.0, 523.25))
    wave_type = "square" if effect not in {"arrive", "leave", "edit_time"} else "triangle"
    for index, frequency in enumerate(notes):
        add(buffer, index * 0.055, tone(frequency, min(0.36, duration), wave_type, attack=0.004, decay=10), 0.38)
    if effect in {"notify", "arrive", "edit_time"}:
        if effect == "notify":
            add(buffer, 0, wood_tock(216, 0.15, 0.9), 0.76)
        elif effect == "arrive":
            add(buffer, 0, stone_hit(random_seed, 0.82), 0.78)
        else:
            add(buffer, 0, piston_click(random_seed), 0.76)
    if effect in {"leave", "pdf_done", "theme_switch"}:
        if effect == "pdf_done":
            add(buffer, 0, chest_creak(random_seed), 0.66)
            add(buffer, 0.25, xp_glint(random_seed + 1), 0.60)
        elif effect == "theme_switch":
            add(buffer, 0, piston_click(random_seed), 0.64)
            add(buffer, 0.10, wood_tock(264, 0.14, 0.7), 0.48)
        else:
            add(buffer, 0, xp_glint(random_seed), 0.72)
    if effect == "scan_start":
        add(buffer, 0, piston_click(random_seed), 0.72)
        add(buffer, 0.12, sweep(280, 720, 0.2, wave_type="triangle"), 0.2)
    if effect == "scan_ok":
        add(buffer, 0, xp_glint(random_seed), 0.74)
        for index, frequency in enumerate((880.0, 1318.51, 1760.0)):
            add(buffer, 0.12 + index * 0.06, tone(frequency, 0.22, "triangle", decay=9), 0.28)
    if effect == "scan_fail":
        add(buffer, 0, stone_hit(random_seed, 0.66), 0.72)
        add(buffer, 0.08, wood_tock(122, 0.17, 0.54), 0.6)
    if effect == "warn_reset_delete":
        add(buffer, 0, stone_hit(random_seed, 1.0), 0.92)
        add(buffer, 0.06, stone_hit(random_seed + 2, 0.72), 0.68)
        add(buffer, 0, kick(88, 48, 0.29), 0.62)
    if effect == "shutter":
        add(buffer, 0, noisy(0.07, lowpass=0.2, decay=70, seed=random_seed), 0.75)
        add(buffer, 0.02, tone(1600, 0.07, "square", decay=40), 0.35)
    if effect == "copy_sentence":
        add(buffer, 0, wood_tock(272, 0.12, 0.58), 0.64)
        add(buffer, 0.1, tone(1567.98, 0.2, "triangle", decay=12), 0.3)
    if effect == "pdf_done":
        add(buffer, 0.26, sweep(660, 1760, 0.38, wave_type="triangle"), 0.25)
    if effect in {"battery_ok", "wechat_sent"}:
        add(buffer, 0, xp_glint(random_seed), 0.64)
    if effect in {"teach_next", "teach_prev"}:
        add(buffer, 0, wood_tock(238 if effect == "teach_next" else 184, 0.14, 0.62), 0.58)
    return buffer


SUBTLE_PROFILES = {
    "rose": {"pitch": 1.00, "length": 1.00, "wave": "sine", "harmonic": 0.12, "tint": "clean"},
    "sanrio": {"pitch": 1.035, "length": 0.96, "wave": "sine", "harmonic": 0.22, "tint": "bell"},
    "spiderverse": {"pitch": 0.965, "length": 0.92, "wave": "triangle", "harmonic": 0.06, "tint": "pluck"},
    "elden": {"pitch": 0.92, "length": 1.12, "wave": "sine", "harmonic": 0.05, "tint": "warm"},
    "minecraft": {"pitch": 0.985, "length": 0.88, "wave": "triangle", "harmonic": 0.04, "tint": "tap"},
}


def subtle_sound(effect: str, theme: str = "rose") -> list[float]:
    """Restrained common UI language with small, recognizable theme tints."""
    profile = SUBTLE_PROFILES[theme]
    durations = {
        "new_task": 0.44,
        "notify": 0.30,
        "arrive": 0.36,
        "leave": 0.36,
        "edit_time": 0.18,
        "copy_sentence": 0.24,
        "scan_start": 0.34,
        "scan_ok": 0.36,
        "scan_fail": 0.34,
        "shutter": 0.16,
        "battery_ok": 0.34,
        "wechat_sent": 0.40,
        "pdf_done": 0.56,
        "warn_reset_delete": 0.42,
        "teach_next": 0.20,
        "teach_prev": 0.20,
        "theme_switch": 0.38,
    }
    buffer = blank(durations[effect] * profile["length"])

    def note(
        start: float,
        hz: float,
        length: float,
        gain: float = 0.42,
        wave_type: str = "sine",
    ) -> None:
        pitched = hz * profile["pitch"]
        actual_wave = profile["wave"] if wave_type == "sine" else wave_type
        add(
            buffer,
            start,
            tone(pitched, length, actual_wave, attack=0.008, decay=11),
            gain,
        )
        add(
            buffer,
            start,
            tone(pitched * 2, min(length, 0.18), "sine", attack=0.008, decay=16),
            gain * profile["harmonic"],
        )
        if profile["tint"] == "warm":
            add(
                buffer,
                start,
                tone(pitched * 0.5, length, "sine", attack=0.012, decay=9),
                gain * 0.075,
            )
        elif profile["tint"] == "bell":
            add(
                buffer,
                start,
                fm_tone(pitched * 2, min(length, 0.2), ratio=2.0, index=0.55, decay=18),
                gain * 0.055,
            )
        elif profile["tint"] == "tap":
            add(
                buffer,
                start,
                noisy(min(length, 0.035), lowpass=0.42, decay=88, seed=210 + int(pitched)),
                gain * 0.095,
            )

    if effect == "new_task":
        note(0.00, 392.0, 0.24, 0.42)
        note(0.12, 523.25, 0.28, 0.36)
    elif effect == "notify":
        add(buffer, 0, noisy(0.045, lowpass=0.3, decay=76, seed=100), 0.22)
        note(0.035, 659.25, 0.20, 0.38)
    elif effect == "arrive":
        note(0.00, 440.0, 0.24, 0.36)
        note(0.11, 659.25, 0.25, 0.34)
    elif effect == "leave":
        note(0.00, 523.25, 0.22, 0.36)
        note(0.11, 392.0, 0.25, 0.34)
    elif effect == "edit_time":
        add(buffer, 0, noisy(0.035, lowpass=0.32, decay=92, seed=101), 0.42)
        note(0.045, 987.77, 0.10, 0.26)
    elif effect == "copy_sentence":
        note(0.00, 1046.5, 0.10, 0.26)
        note(0.095, 1318.51, 0.12, 0.24)
    elif effect == "scan_start":
        add(buffer, 0, sweep(480, 760, 0.30, decay=4.8), 0.38)
        add(buffer, 0, noisy(0.16, lowpass=0.5, decay=18, seed=102), 0.09)
    elif effect == "scan_ok":
        note(0.00, 659.25, 0.20, 0.32)
        note(0.115, 880.0, 0.23, 0.34)
    elif effect == "scan_fail":
        note(0.00, 293.66, 0.20, 0.34, "triangle")
        note(0.12, 246.94, 0.20, 0.32, "triangle")
    elif effect == "shutter":
        add(buffer, 0, noisy(0.06, lowpass=0.24, decay=78, seed=103), 0.64)
        add(buffer, 0.015, tone(1760, 0.035, "sine", attack=0.002, decay=80), 0.22)
    elif effect == "battery_ok":
        note(0.00, 783.99, 0.17, 0.33)
        note(0.105, 987.77, 0.20, 0.32)
    elif effect == "wechat_sent":
        note(0.00, 659.25, 0.13, 0.28)
        note(0.085, 783.99, 0.15, 0.29)
        note(0.18, 987.77, 0.20, 0.31)
    elif effect == "pdf_done":
        for index, hz in enumerate((523.25, 659.25, 783.99, 1046.5)):
            note(index * 0.095, hz, 0.23, 0.27 if index < 3 else 0.34)
    elif effect == "warn_reset_delete":
        note(0.00, 164.81, 0.22, 0.40, "triangle")
        note(0.14, 146.83, 0.24, 0.38, "triangle")
        add(buffer, 0, noisy(0.11, lowpass=0.2, decay=34, seed=104), 0.14)
    elif effect == "teach_next":
        note(0.00, 880.0, 0.16, 0.30)
        add(buffer, 0, noisy(0.025, lowpass=0.34, decay=110, seed=105), 0.12)
    elif effect == "teach_prev":
        note(0.00, 659.25, 0.16, 0.30)
        add(buffer, 0, noisy(0.025, lowpass=0.34, decay=110, seed=106), 0.12)
    else:
        add(buffer, 0, sweep(360, 640, 0.30, decay=4.5), 0.28)
        add(buffer, 0.02, noisy(0.22, lowpass=0.62, decay=13, seed=107), 0.10)
        note(0.16, 659.25, 0.18, 0.25)
    if profile["tint"] == "pluck":
        add(buffer, 0, noisy(0.035, lowpass=0.5, decay=82, seed=311), 0.045)
    return buffer


def finalize(samples: list[float], target_peak: float = 0.82) -> list[float]:
    if not samples:
        return [0.0]
    fade = min(int(0.012 * SAMPLE_RATE), len(samples) // 4)
    for index in range(fade):
        gain = index / max(1, fade)
        samples[index] *= gain
        samples[-1 - index] *= gain
    peak = max(0.001, max(abs(value) for value in samples))
    scale = target_peak / peak
    return [max(-0.95, min(0.95, value * scale)) for value in samples]


def write_wave(path: Path, samples: list[float], target_peak: float = 0.82) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SAMPLE_RATE)
        handle.writeframes(
            b"".join(
                struct.pack("<h", int(value * 32767))
                for value in finalize(samples, target_peak)
            )
        )


GENERATORS = {
    "rose": rose_sound,
    "sanrio": sanrio_sound,
    "spiderverse": spider_sound,
    "elden": elden_sound,
    "minecraft": minecraft_sound,
}


def main() -> None:
    generated = 0
    for theme in GENERATORS:
        for effect in EFFECTS:
            path = OUTPUT_ROOT / theme / f"{effect}.wav"
            write_wave(path, subtle_sound(effect, theme), target_peak=0.64)
            generated += 1
    print(f"generated {generated} restrained neutral WAV files under {OUTPUT_ROOT}")


if __name__ == "__main__":
    main()
