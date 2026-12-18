"""Generate small original block-style UI sounds.

The files are synthesized locally and do not copy any game asset.
"""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path


SAMPLE_RATE = 44100
OUTPUT_DIR = Path(__file__).resolve().parents[1] / "assets" / "audio"


def clamp(value: float) -> float:
    return max(-1.0, min(1.0, value))


def write_wave(name: str, samples: list[float]) -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    path = OUTPUT_DIR / name
    peak = max(0.001, max(abs(value) for value in samples))
    scale = 0.82 / peak
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SAMPLE_RATE)
        frames = b"".join(
            struct.pack("<h", int(clamp(value * scale) * 32767))
            for value in samples
        )
        handle.writeframes(frames)


def stone_dig() -> list[float]:
    rng = random.Random(7101)
    length = int(0.16 * SAMPLE_RATE)
    samples: list[float] = []
    filtered_noise = 0.0
    for index in range(length):
        t = index / SAMPLE_RATE
        decay = math.exp(-t * 28.0)
        noise = rng.uniform(-1.0, 1.0)
        filtered_noise = filtered_noise * 0.72 + noise * 0.28
        thump = math.sin(2 * math.pi * (105.0 - 38.0 * t) * t)
        grit = filtered_noise * (0.55 + 0.45 * math.sin(2 * math.pi * 43 * t))
        click = rng.uniform(-1.0, 1.0) * math.exp(-t * 150.0)
        samples.append((thump * 0.62 + grit * 0.45 + click * 0.5) * decay)
    return samples


def wood_dig() -> list[float]:
    rng = random.Random(7102)
    length = int(0.19 * SAMPLE_RATE)
    samples: list[float] = []
    for index in range(length):
        t = index / SAMPLE_RATE
        decay = math.exp(-t * 22.0)
        knock = (
            math.sin(2 * math.pi * 205.0 * t) * 0.45
            + math.sin(2 * math.pi * 318.0 * t) * 0.26
            + math.sin(2 * math.pi * 465.0 * t) * 0.12
        )
        crack = rng.uniform(-1.0, 1.0) * math.exp(-t * 115.0) * 0.42
        second = 0.0
        if t > 0.075:
            t2 = t - 0.075
            second = (
                math.sin(2 * math.pi * 178.0 * t2)
                * math.exp(-t2 * 35.0)
                * 0.34
            )
        samples.append((knock + crack + second) * decay)
    return samples


def chest_open() -> list[float]:
    rng = random.Random(7103)
    length = int(0.43 * SAMPLE_RATE)
    samples: list[float] = []
    phase = 0.0
    for index in range(length):
        t = index / SAMPLE_RATE
        latch = (
            math.sin(2 * math.pi * 150.0 * t)
            + 0.55 * math.sin(2 * math.pi * 265.0 * t)
        ) * math.exp(-t * 34.0)
        frequency = 125.0 + 170.0 * (t / 0.43) + 18.0 * math.sin(42 * t)
        phase += 2 * math.pi * frequency / SAMPLE_RATE
        creak_envelope = min(1.0, t * 14.0) * math.exp(-t * 5.2)
        creak = (
            math.sin(phase)
            + 0.28 * math.sin(phase * 2.03)
            + rng.uniform(-1.0, 1.0) * math.exp(-t * 48.0)
        )
        samples.append(latch * 0.62 + creak * creak_envelope * 0.28)
    return samples


def ui_tap() -> list[float]:
    rng = random.Random(7104)
    length = int(0.065 * SAMPLE_RATE)
    samples: list[float] = []
    for index in range(length):
        t = index / SAMPLE_RATE
        decay = math.exp(-t * 58.0)
        body = math.sin(2 * math.pi * 175.0 * t) * 0.72
        edge = rng.uniform(-1.0, 1.0) * math.exp(-t * 190.0) * 0.38
        samples.append((body + edge) * decay)
    return samples


def main() -> None:
    write_wave("stone_dig.wav", stone_dig())
    write_wave("wood_dig.wav", wood_dig())
    write_wave("chest_open.wav", chest_open())
    write_wave("ui_tap.wav", ui_tap())
    print(f"generated 4 sounds in {OUTPUT_DIR}")


if __name__ == "__main__":
    main()
