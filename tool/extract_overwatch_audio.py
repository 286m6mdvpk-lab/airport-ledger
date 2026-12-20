"""Cut a consistent UI sound pack from the user's local Overwatch highlights.

Only the already-exported highlight videos in Documents/Overwatch are read.
The script does not open or unpack the encrypted game data archives.
"""

from __future__ import annotations

import json
import math
import struct
import wave
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = Path(r"D:\ppt\out\phase3-preview\overwatch-audio-source")
OUTPUT = ROOT / "preview" / "asset_library" / "overwatch" / "audio"
SAMPLE_RATE = 44100

# start/duration are chosen near pronounced in-game transients and action peaks.
CLIPS = {
    "new_task": ("video-3.wav", 0.55, 1.65, "开场蓄势与重击"),
    "notify": ("video-1.wav", 4.82, 0.62, "紫焰技能触发"),
    "arrive": ("video-3.wav", 7.82, 0.72, "重装落地冲击"),
    "leave": ("video-4.wav", 10.40, 0.92, "战斗收束"),
    "edit_time": ("video-2.wav", 5.42, 0.42, "短促机械点击"),
    "copy_sentence": ("video-1.wav", 8.80, 0.55, "清脆确认反馈"),
    "scan_start": ("video-2.wav", 7.56, 0.88, "能力启动蓄力"),
    "scan_ok": ("video2.wav", 0, 0, ""),
    "scan_fail": ("video-1.wav", 6.00, 0.68, "低沉失败冲击"),
    "shutter": ("video-3.wav", 8.20, 0.34, "尖锐瞬时撞击"),
    "battery_ok": ("video-4.wav", 9.39, 0.62, "能量充能反馈"),
    "wechat_sent": ("video-2.wav", 11.42, 0.64, "清晰命中确认"),
    "pdf_done": ("video-4.wav", 8.86, 2.25, "连续终结高光"),
    "warn_reset_delete": ("video-3.wav", 1.16, 1.05, "重型冲撞警告"),
    "teach_next": ("video-1.wav", 11.92, 0.43, "轻快前进反馈"),
    "teach_prev": ("video-2.wav", 10.02, 0.43, "较短后退反馈"),
    "theme_switch": ("video-4.wav", 3.02, 1.22, "英雄登场转场"),
}
# Correct the long key separately to keep the table aligned and readable.
CLIPS["scan_ok"] = ("video-2.wav", 13.91, 0.72, "清晰技能完成")


def read_mono(path: Path) -> tuple[list[float], int]:
    with wave.open(str(path), "rb") as handle:
        channels = handle.getnchannels()
        width = handle.getsampwidth()
        rate = handle.getframerate()
        frames = handle.readframes(handle.getnframes())
    if width != 2:
        raise ValueError(f"Expected 16-bit PCM: {path}")
    values = struct.unpack("<" + "h" * (len(frames) // 2), frames)
    if channels > 1:
        values = values[::channels]
    return [sample / 32768.0 for sample in values], rate


def finalize(samples: list[float], rate: int) -> list[int]:
    if not samples:
        return [0]
    mean = sum(samples) / len(samples)
    samples = [value - mean for value in samples]

    fade_in = min(int(rate * 0.012), len(samples) // 4)
    fade_out = min(int(rate * 0.075), len(samples) // 3)
    for index in range(fade_in):
        samples[index] *= index / max(1, fade_in)
    for index in range(fade_out):
        samples[-1 - index] *= index / max(1, fade_out)

    peak = max(abs(value) for value in samples)
    target = 0.88
    scale = target / max(peak, 1e-6)
    pcm: list[int] = []
    for value in samples:
        shaped = max(-0.94, min(0.94, value * scale))
        pcm.append(int(shaped * 32767))
    return pcm


def write_wave(path: Path, samples: list[int], rate: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(rate)
        handle.writeframes(b"".join(struct.pack("<h", value) for value in samples))


def main() -> None:
    manifest: dict[str, dict[str, object]] = {}
    for effect, (source_name, start, duration, description) in CLIPS.items():
        samples, rate = read_mono(SOURCE / source_name)
        begin = int(start * rate)
        end = min(len(samples), begin + int(duration * rate))
        clip = finalize(samples[begin:end], rate)
        destination = OUTPUT / f"{effect}.wav"
        write_wave(destination, clip, rate)
        rms = math.sqrt(sum((value / 32768.0) ** 2 for value in clip) / len(clip))
        manifest[effect] = {
            "label": effect.replace("_", " "),
            "description": description,
            "path": f"asset_library/overwatch/audio/{effect}.wav",
            "source": source_name,
            "sourceStart": start,
            "duration": round(len(clip) / rate, 3),
            "rmsDb": round(20 * math.log10(max(rms, 1e-6)), 1),
        }

    metadata = {
        "label": "守望先锋本地高光音效",
        "description": "来自当前电脑已导出的 4K 高光视频；未读取或解密游戏加密数据包。",
        "effects": manifest,
    }
    (OUTPUT / "manifest.json").write_text(
        json.dumps(metadata, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"extracted {len(manifest)} normalized Overwatch sound clips to {OUTPUT}")


if __name__ == "__main__":
    main()
