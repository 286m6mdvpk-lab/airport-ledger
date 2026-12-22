"""Synthesize OCR text-line training data from complete group ledgers.

Real held-out transactions are excluded before synthesis. Synthetic images are
added only to train; validation and test remain real photographed forms.
"""

from __future__ import annotations

import hashlib
import json
import random
import re
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

from verify_labels_from_group_ledgers import load_group_records


ROOT = Path(r"D:\ppt\airport_ledger")
DATASET = ROOT / "dataset" / "form_ocr" / "ppocr_rec"
OUTPUT = DATASET / "synthetic_train"
SEED = 20261222

NUMERIC_FONTS = (
    r"C:\Windows\Fonts\STXINGKA.TTF",
    r"C:\Windows\Fonts\simkai.ttf",
    r"C:\Windows\Fonts\LHANDW.TTF",
    r"C:\Windows\Fonts\STKAITI.TTF",
)
CHINESE_FONTS = (
    r"C:\Windows\Fonts\STXINGKA.TTF",
    r"C:\Windows\Fonts\FZSTK.TTF",
    r"C:\Windows\Fonts\FZYTK.TTF",
    r"C:\Windows\Fonts\STKAITI.TTF",
    r"C:\Windows\Fonts\simkai.ttf",
)


def form_date(value: str) -> str:
    match = re.fullmatch(r"(\d{4})\.(\d{1,2})\.(\d{1,2})", value)
    if not match:
        return value
    return f"{match.group(1)}.{int(match.group(2))}.{int(match.group(3))}"


def identity(record: dict[str, object]) -> tuple[object, ...]:
    return (
        record.get("flightDate"),
        record.get("flightNo"),
        record.get("aircraftNo"),
        record.get("gate"),
        record.get("baggageCount"),
    )


def field_captions(record: dict[str, object]) -> dict[str, str]:
    values: dict[str, str] = {
        "flightDate": form_date(str(record.get("flightDate", ""))),
        "flightNo": str(record.get("flightNo", "")),
        "aircraftNo": str(record.get("aircraftNo", "")),
        "gate": str(record.get("gate", "")),
    }
    if record.get("baggageCount") is not None:
        values["baggageCount"] = str(record["baggageCount"])
    staff = record.get("securityStaff") or []
    staff_text = " ".join(str(item) for item in staff if str(item))
    if staff_text:
        values["securityStaff"] = staff_text
    carrier = str(record.get("carrierRep", "")).strip()
    if carrier:
        values["carrierRep"] = carrier
    ground = str(record.get("groundStaff", "")).strip()
    if ground:
        values["groundStaff"] = ground
    return {key: value for key, value in values.items() if value}


def make_canvas(
    rng: random.Random,
    caption: str,
    field: str,
    variant: int,
) -> Image.Image:
    font_paths = NUMERIC_FONTS if field in {
        "flightDate",
        "flightNo",
        "aircraftNo",
        "gate",
        "baggageCount",
    } else CHINESE_FONTS
    font_path = font_paths[(variant + rng.randrange(len(font_paths))) % len(font_paths)]
    font_size = rng.randint(42, 58) if not field.endswith("Count") else rng.randint(48, 64)
    font = ImageFont.truetype(font_path, font_size)
    width = max(360, int(font.getlength(caption)) + rng.randint(70, 150))
    width = min(width, 720)
    height = 96
    paper = rng.choice([(238, 235, 224), (228, 232, 224), (244, 241, 232), (220, 229, 220)])
    image = Image.new("RGB", (width, height), paper)
    draw = ImageDraw.Draw(image)
    # Faint cell/table lines similar to the real form crops.
    for _ in range(rng.randint(1, 3)):
        y = rng.randint(0, height - 1)
        line_color = tuple(max(0, component - rng.randint(20, 45)) for component in paper)
        draw.line((0, y, width, y), fill=line_color, width=rng.choice([1, 2]))
    for _ in range(rng.randint(1, 4)):
        x = rng.randint(0, width - 1)
        draw.line((x, 0, x, height), fill=(204, 207, 200), width=1)
    ink = rng.choice([(22, 25, 28), (28, 36, 48), (24, 32, 65), (35, 35, 35)])
    bbox = draw.textbbox((0, 0), caption, font=font)
    text_width = bbox[2] - bbox[0]
    text_height = bbox[3] - bbox[1]
    x = max(10, (width - text_width) // 2 + rng.randint(-18, 18))
    y = max(4, (height - text_height) // 2 + rng.randint(-10, 10))
    draw.text((x, y), caption, font=font, fill=ink)
    return image


def augment(image: Image.Image, rng: random.Random) -> Image.Image:
    array = np.asarray(image).astype(np.float32)
    # Mild paper lighting variation.
    height, width = array.shape[:2]
    gradient = np.linspace(
        rng.uniform(0.92, 1.02),
        rng.uniform(0.94, 1.04),
        width,
        dtype=np.float32,
    )[None, :, None]
    array = np.clip(array * gradient, 0, 255)
    noise = np.random.default_rng(rng.randrange(1 << 32)).normal(
        0, rng.uniform(1.0, 4.5), array.shape
    )
    array = np.clip(array + noise, 0, 255).astype(np.uint8)
    image = Image.fromarray(array)
    angle = rng.uniform(-2.8, 2.8)
    image = image.rotate(
        angle,
        resample=Image.Resampling.BICUBIC,
        expand=False,
        fillcolor=(235, 233, 225),
    )
    blurred = cv2.GaussianBlur(np.asarray(image), (3, 3), rng.uniform(0.2, 0.8))
    return Image.fromarray(blurred)


def main() -> None:
    OUTPUT.mkdir(parents=True, exist_ok=True)

    test_labels = [
        json.loads(line)
        for line in (DATASET.parent / "test" / "labels.jsonl")
        .read_text(encoding="utf-8")
        .splitlines()
        if line.strip()
    ]
    test_identities = {
        (
            item["fields"]["flightDate"],
            item["fields"]["flightNo"],
            item["fields"]["aircraftNo"],
            item["fields"]["gate"],
            item["fields"]["baggageCount"],
        )
        for item in test_labels
        if item.get("verified") is True
    }

    records = [
        record
        for record in load_group_records()
        if identity(record) not in test_identities
    ]
    rng = random.Random(SEED)
    synthetic_lines: list[str] = []
    synthetic_key_lines: list[str] = []
    synthetic_other_lines: list[str] = []
    field_counts: dict[str, int] = {}
    for record_index, record in enumerate(records):
        for field, caption in field_captions(record).items():
            caption = re.sub(r"[\t\r\n]+", " ", caption).strip()
            if not caption:
                continue
            for variant in range(3):
                image = make_canvas(rng, caption, field, variant)
                image = augment(image, rng)
                digest = hashlib.sha1(
                    f"{record_index}|{field}|{variant}|{caption}".encode("utf-8")
                ).hexdigest()[:12]
                name = f"syn_{digest}_{variant}.jpg"
                image.save(OUTPUT / name, quality=88)
                line = f"synthetic_train/{name}\t{caption}"
                synthetic_lines.append(line)
                if field in {
                    "flightDate",
                    "flightNo",
                    "aircraftNo",
                    "gate",
                    "baggageCount",
                }:
                    synthetic_key_lines.append(line)
                else:
                    synthetic_other_lines.append(line)
                field_counts[field] = field_counts.get(field, 0) + 1

    real_train = [
        line
        for line in (DATASET / "train_list.txt").read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]
    real_weight = 8
    weighted_real = real_train * real_weight
    combined = weighted_real + synthetic_lines
    (DATASET / "train_list_combined.txt").write_text(
        "\n".join(combined) + "\n",
        encoding="utf-8",
    )
    key_fields = {
        "flightDate",
        "flightNo",
        "aircraftNo",
        "gate",
        "baggageCount",
    }

    def field_name(line: str) -> str:
        image_name = line.split("\t", 1)[0]
        return image_name.rsplit("__", 1)[-1].removesuffix(".jpg")

    real_key = [line for line in real_train if field_name(line) in key_fields]
    real_other = [line for line in real_train if field_name(line) not in key_fields]
    key_focused = (
        real_key * 12
        + real_other * 2
        + synthetic_key_lines * 2
        + synthetic_other_lines
    )
    (DATASET / "train_list_keyfocus.txt").write_text(
        "\n".join(key_focused) + "\n",
        encoding="utf-8",
    )
    report = {
        "real_train_rows": len(real_train),
        "real_train_repeat": real_weight,
        "real_train_weighted_rows": len(weighted_real),
        "synthetic_rows": len(synthetic_lines),
        "combined_train_rows": len(combined),
        "keyfocus_train_rows": len(key_focused),
        "keyfocus_real_key_rows": len(real_key) * 12,
        "keyfocus_real_other_rows": len(real_other) * 2,
        "keyfocus_synthetic_key_rows": len(synthetic_key_lines) * 2,
        "keyfocus_synthetic_other_rows": len(synthetic_other_lines),
        "source_ledgers": len(records),
        "excluded_held_out_ledgers": len(test_identities),
        "synthetic_fields": field_counts,
    }
    (DATASET / "synthetic_report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(json.dumps(report, ensure_ascii=False))


if __name__ == "__main__":
    main()
