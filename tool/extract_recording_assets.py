"""Extract reviewable hero images, role tiles and UI sounds from fresh recordings."""

from __future__ import annotations

import json
import math
import struct
import wave
from pathlib import Path

import cv2
import numpy as np
from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
RECORDINGS = Path(r"D:\ppt\out\game-recordings")
AUDIO_SOURCES = Path(r"D:\ppt\out\phase3-preview\recording-audio-source")
OUTPUT = ROOT / "preview" / "asset_library" / "recorded"
BACKGROUNDS = OUTPUT / "backgrounds"
CARTOONS = OUTPUT / "cartoons"
SOUNDS = OUTPUT / "audio"
for directory in (BACKGROUNDS, CARTOONS, SOUNDS):
    directory.mkdir(parents=True, exist_ok=True)


def read_frame(video_name: str, seconds: float) -> Image.Image:
    capture = cv2.VideoCapture(str(RECORDINGS / video_name))
    fps = capture.get(cv2.CAP_PROP_FPS) or 30
    capture.set(cv2.CAP_PROP_POS_FRAMES, int(seconds * fps))
    ok, frame = capture.read()
    capture.release()
    if not ok:
        raise RuntimeError(f"Unable to read {video_name} at {seconds}s")
    return Image.fromarray(cv2.cvtColor(frame, cv2.COLOR_BGR2RGB))


def crop_cover(
    image: Image.Image, box: tuple[int, int, int, int], size: tuple[int, int]
) -> Image.Image:
    x, y, width, height = box
    return image.crop((x, y, x + width, y + height)).resize(
        size, Image.Resampling.LANCZOS
    )


def save_hero_assets() -> tuple[list[dict[str, str]], list[dict[str, str]]]:
    backgrounds: list[dict[str, str]] = []
    cartoons: list[dict[str, str]] = []
    specs = [
        (
            "bastion",
            "堡垒",
            "game_2026-12-20_13-45-21.mp4",
            2.0,
            (730, 45, 458, 990),
            (680, 150, 680, 680),
        ),
        (
            "genji",
            "源氏",
            "game_2026-12-20_13-45-38.mp4",
            2.0,
            (720, 45, 458, 990),
            (600, 150, 720, 720),
        ),
        (
            "hanzo",
            "半藏",
            "game_2026-12-20_13-45-58.mp4",
            1.0,
            (810, 45, 458, 990),
            (720, 80, 760, 760),
        ),
    ]
    for slug, label, video, seconds, bg_box, portrait_box in specs:
        image = read_frame(video, seconds)
        bg_name = f"recording_{slug}_showcase.jpg"
        portrait_name = f"recording_{slug}_portrait.jpg"
        crop_cover(image, bg_box, (780, 1688)).save(
            BACKGROUNDS / bg_name, quality=91
        )
        crop_cover(image, portrait_box, (512, 512)).save(
            CARTOONS / portrait_name, quality=92
        )
        backgrounds.append(
            {
                "id": f"recording_{slug}_showcase",
                "label": f"{label}选角展示",
                "path": f"asset_library/recorded/backgrounds/{bg_name}",
            }
        )
        cartoons.append(
            {
                "id": f"recording_{slug}_portrait",
                "label": f"{label}角色肖像",
                "path": f"asset_library/recorded/cartoons/{portrait_name}",
            }
        )
    return backgrounds, cartoons


def save_role_tiles() -> list[dict[str, str]]:
    image = read_frame("game_2026-12-20_13-45-08.mp4", 1.2)
    roles = [
        ("tank", "重装职责", (435, 430, 190, 190)),
        ("damage", "输出职责", (720, 430, 190, 190)),
        ("support", "支援职责", (1008, 430, 190, 190)),
        ("flex", "任意职责", (1300, 430, 190, 190)),
    ]
    result: list[dict[str, str]] = []
    for slug, label, box in roles:
        name = f"recording_role_{slug}.jpg"
        crop_cover(image, box, (512, 512)).save(CARTOONS / name, quality=93)
        result.append(
            {
                "id": f"recording_role_{slug}",
                "label": label,
                "path": f"asset_library/recorded/cartoons/{name}",
            }
        )
    return result


def read_wave(path: Path) -> tuple[list[float], int]:
    with wave.open(str(path), "rb") as handle:
        rate = handle.getframerate()
        frames = handle.readframes(handle.getnframes())
    values = struct.unpack("<" + "h" * (len(frames) // 2), frames)
    return [value / 32768.0 for value in values], rate


def write_normalized(path: Path, samples: list[float], rate: int) -> None:
    mean = sum(samples) / max(1, len(samples))
    samples = [value - mean for value in samples]
    fade_in = min(int(rate * 0.008), len(samples) // 4)
    fade_out = min(int(rate * 0.055), len(samples) // 3)
    for index in range(fade_in):
        samples[index] *= index / max(1, fade_in)
    for index in range(fade_out):
        samples[-1 - index] *= index / max(1, fade_out)
    peak = max(abs(value) for value in samples)
    scale = 0.88 / max(peak, 1e-6)
    pcm = [int(max(-0.94, min(0.94, value * scale)) * 32767) for value in samples]
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(rate)
        handle.writeframes(b"".join(struct.pack("<h", value) for value in pcm))


SOUND_CUTS = {
    "new_task": ("recording-09.wav", 0.90, 0.90, "半藏选角确认"),
    "notify": ("recording-05.wav", 1.12, 0.38, "职责选择确认"),
    "arrive": ("recording-08.wav", 1.84, 0.46, "源氏选角确认"),
    "leave": ("recording-09.wav", 2.46, 0.62, "进入训练场转场"),
    "edit_time": ("recording-04.wav", 0.32, 0.22, "职责卡片轻点击"),
    "copy_sentence": ("recording-04.wav", 1.16, 0.25, "菜单确认点击"),
    "scan_start": ("recording-05.wav", 1.08, 0.55, "职责切换启动"),
    "scan_ok": ("recording-08.wav", 2.98, 0.42, "英雄切换确认"),
    "scan_fail": ("recording-09.wav", 1.46, 0.48, "选角界面提示"),
    "shutter": ("recording-04.wav", 0.04, 0.16, "极短菜单点击"),
    "battery_ok": ("recording-05.wav", 2.42, 0.36, "职责勾选反馈"),
    "wechat_sent": ("recording-08.wav", 3.78, 0.40, "选角完成反馈"),
    "pdf_done": ("recording-09.wav", 0.94, 1.12, "半藏登场完整提示"),
    "warn_reset_delete": ("recording-09.wav", 11.40, 0.72, "低音提示"),
    "teach_next": ("recording-04.wav", 0.36, 0.20, "向前切换"),
    "teach_prev": ("recording-04.wav", 1.20, 0.20, "向后切换"),
    "theme_switch": ("recording-08.wav", 3.02, 0.72, "英雄展示切换"),
}


def save_sounds() -> list[dict[str, object]]:
    cache: dict[str, tuple[list[float], int]] = {}
    result: list[dict[str, object]] = []
    for effect, (source, start, duration, description) in SOUND_CUTS.items():
        if source not in cache:
            cache[source] = read_wave(AUDIO_SOURCES / source)
        samples, rate = cache[source]
        begin = int(start * rate)
        end = min(len(samples), begin + int(duration * rate))
        clip = samples[begin:end]
        destination = SOUNDS / f"{effect}.wav"
        write_normalized(destination, clip, rate)
        rms = math.sqrt(sum(value * value for value in clip) / max(1, len(clip)))
        result.append(
            {
                "effect": effect,
                "description": description,
                "path": f"asset_library/recorded/audio/{effect}.wav",
                "source": source,
                "sourceStart": start,
                "duration": round(len(clip) / rate, 3),
                "rmsDb": round(20 * math.log10(max(rms, 1e-6)), 1),
            }
        )
    return result


def main() -> None:
    backgrounds, portraits = save_hero_assets()
    roles = save_role_tiles()
    sounds = save_sounds()
    manifest = {
        "label": "本次本机实录素材",
        "backgrounds": backgrounds,
        "cartoons": portraits + roles,
        "audio": sounds,
    }
    (OUTPUT / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(
        f"extracted {len(backgrounds)} hero backgrounds, "
        f"{len(portraits) + len(roles)} portraits/icons and {len(sounds)} sounds"
    )


if __name__ == "__main__":
    main()
