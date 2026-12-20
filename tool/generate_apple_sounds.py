"""Generate a restrained Apple-inspired UI feedback pack."""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "preview" / "asset_library" / "apple" / "audio"
SR = 44100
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


def blank(seconds: float) -> list[float]:
    return [0.0] * int(seconds * SR)


def add(dst: list[float], start: float, src: list[float], gain: float = 1.0) -> None:
    offset = int(start * SR)
    end = min(len(dst), offset + len(src))
    for index in range(max(0, offset), end):
        dst[index] += src[index - offset] * gain


def soft_tone(
    hz: float,
    seconds: float,
    *,
    attack: float = 0.006,
    decay: float = 12.0,
    wave_type: str = "sine",
) -> list[float]:
    result: list[float] = []
    phase = 0.0
    for sample in range(int(seconds * SR)):
        t = sample / SR
        phase += TAU * hz / SR
        if wave_type == "triangle":
            raw = 2 / math.pi * math.asin(math.sin(phase))
        else:
            raw = math.sin(phase)
        env = min(1.0, t / attack) * math.exp(-decay * max(0.0, t - attack))
        end = min(1.0, max(0.0, (seconds - t) / 0.035))
        result.append(raw * env * end)
    return result


def soft_noise(seconds: float, seed: int, lowpass: float = 0.3, decay: float = 55) -> list[float]:
    rng = random.Random(seed)
    state = 0.0
    result: list[float] = []
    for sample in range(int(seconds * SR)):
        t = sample / SR
        state = state * lowpass + rng.uniform(-1, 1) * (1 - lowpass)
        result.append(state * math.exp(-decay * t))
    return result


def sweep(start_hz: float, end_hz: float, seconds: float, decay: float = 4.2) -> list[float]:
    result: list[float] = []
    phase = 0.0
    for sample in range(int(seconds * SR)):
        t = sample / SR
        ratio = t / seconds
        hz = start_hz + (end_hz - start_hz) * ratio
        phase += TAU * hz / SR
        env = min(1.0, t / 0.008) * math.exp(-decay * t)
        result.append(math.sin(phase) * env)
    return result


def sound(effect: str) -> list[float]:
    durations = {
        "new_task": 0.38,
        "notify": 0.25,
        "arrive": 0.31,
        "leave": 0.31,
        "edit_time": 0.15,
        "copy_sentence": 0.22,
        "scan_start": 0.30,
        "scan_ok": 0.30,
        "scan_fail": 0.28,
        "shutter": 0.13,
        "battery_ok": 0.28,
        "wechat_sent": 0.34,
        "pdf_done": 0.48,
        "warn_reset_delete": 0.36,
        "teach_next": 0.18,
        "teach_prev": 0.18,
        "theme_switch": 0.32,
    }
    buf = blank(durations[effect])

    def note(start: float, hz: float, length: float, gain: float = 0.36, triangle: bool = False) -> None:
        add(buf, start, soft_tone(hz, length, decay=13, wave_type="triangle" if triangle else "sine"), gain)
        add(buf, start, soft_tone(hz * 2, min(length, 0.14), decay=18), gain * 0.08)

    if effect == "new_task":
        note(0, 440, 0.22, 0.34)
        note(0.11, 554.37, 0.24, 0.32)
    elif effect == "notify":
        add(buf, 0, soft_noise(0.035, 1, 0.28, 85), 0.18)
        note(0.025, 659.25, 0.18, 0.34)
    elif effect == "arrive":
        note(0, 440, 0.20, 0.31, True)
        note(0.10, 659.25, 0.21, 0.31)
    elif effect == "leave":
        note(0, 523.25, 0.19, 0.31)
        note(0.10, 392, 0.21, 0.30)
    elif effect == "edit_time":
        add(buf, 0, soft_noise(0.028, 2, 0.3, 96), 0.32)
        note(0.035, 987.77, 0.08, 0.22)
    elif effect == "copy_sentence":
        note(0, 1046.5, 0.085, 0.23)
        note(0.08, 1318.51, 0.10, 0.22)
    elif effect == "scan_start":
        add(buf, 0, sweep(480, 760, 0.27, 5.0), 0.34)
        add(buf, 0, soft_noise(0.12, 3, 0.55, 24), 0.07)
    elif effect == "scan_ok":
        note(0, 659.25, 0.18, 0.29)
        note(0.10, 880, 0.19, 0.31)
    elif effect == "scan_fail":
        note(0, 293.66, 0.18, 0.31, True)
        note(0.10, 246.94, 0.18, 0.30, True)
    elif effect == "shutter":
        add(buf, 0, soft_noise(0.05, 4, 0.22, 88), 0.52)
        add(buf, 0.012, soft_tone(1760, 0.032, decay=90), 0.18)
    elif effect == "battery_ok":
        note(0, 783.99, 0.15, 0.29)
        note(0.09, 987.77, 0.17, 0.30)
    elif effect == "wechat_sent":
        note(0, 659.25, 0.12, 0.25)
        note(0.075, 783.99, 0.13, 0.26)
        note(0.16, 987.77, 0.17, 0.28)
    elif effect == "pdf_done":
        for index, hz in enumerate((523.25, 659.25, 783.99, 1046.5)):
            note(index * 0.08, hz, 0.20, 0.25 if index < 3 else 0.31)
    elif effect == "warn_reset_delete":
        note(0, 164.81, 0.18, 0.36, True)
        note(0.12, 146.83, 0.20, 0.34, True)
    elif effect == "teach_next":
        note(0, 880, 0.15, 0.27)
    elif effect == "teach_prev":
        note(0, 659.25, 0.15, 0.27)
    else:
        add(buf, 0, sweep(360, 640, 0.25, 4.8), 0.25)
        add(buf, 0.02, soft_noise(0.18, 5, 0.65, 15), 0.085)
        note(0.13, 659.25, 0.16, 0.22)

    fade = min(int(0.01 * SR), len(buf) // 4)
    for index in range(fade):
        gain = index / max(1, fade)
        buf[index] *= gain
        buf[-1 - index] *= gain
    peak = max(abs(value) for value in buf)
    scale = 0.58 / max(peak, 1e-6)
    return [max(-0.9, min(0.9, value * scale)) for value in buf]


def write(path: Path, samples: list[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SR)
        handle.writeframes(
            b"".join(struct.pack("<h", int(value * 32767)) for value in samples)
        )


def main() -> None:
    for effect in EFFECTS:
        write(OUTPUT / f"{effect}.wav", sound(effect))
    print(f"generated {len(EFFECTS)} Apple-style UI sounds under {OUTPUT}")


if __name__ == "__main__":
    main()
