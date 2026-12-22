"""Build PP-OCRv5 recognition data from verified form-field crops."""

from __future__ import annotations

import json
import re
import shutil
from pathlib import Path


ROOT = Path(r"D:\ppt\airport_ledger")
FORM = ROOT / "dataset" / "form_ocr"
CELLS = FORM / "cells"
OUTPUT = FORM / "ppocr_rec"
SPLITS = ("train", "val", "test")


def form_date(value: object) -> str:
    text = str(value or "").strip()
    match = re.fullmatch(r"(\d{4})\.(\d{1,2})\.(\d{1,2})", text)
    if not match:
        return text
    return f"{match.group(1)}.{int(match.group(2))}.{int(match.group(3))}"


def captions(fields: dict[str, object]) -> dict[str, str]:
    result: dict[str, str] = {}
    direct_fields = (
        "flightNo",
        "aircraftNo",
        "gate",
        "baggageCount",
        "staffCount",
        "carrierRep",
        "groundStaff",
        "remark",
    )
    date = form_date(fields.get("flightDate"))
    if date:
        result["flightDate"] = date
    for field in direct_fields:
        value = fields.get(field)
        if value is None:
            continue
        text = str(value).strip()
        if text:
            result[field] = text
    staff = fields.get("securityStaff") or []
    if isinstance(staff, list):
        text = " ".join(str(name).strip() for name in staff if str(name).strip())
    else:
        text = str(staff).strip()
    if text:
        result["securityStaff"] = text
    return result


def load_split_images(split: str) -> list[dict[str, object]]:
    path = FORM / split / "labels.jsonl"
    if not path.exists():
        return []
    return [
        json.loads(line)
        for line in path.read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]


def main() -> None:
    for split in SPLITS:
        split_dir = OUTPUT / split
        split_dir.mkdir(parents=True, exist_ok=True)
        for old in split_dir.glob("*.jpg"):
            old.unlink()

    counts: dict[str, int] = {}
    field_counts: dict[str, int] = {}
    for split in SPLITS:
        label_lines: list[str] = []
        for item in load_split_images(split):
            image_path = Path(str(item["image"]))
            stem = image_path.stem
            fields = item.get("fields", {})
            for field, caption in captions(fields).items():
                source = CELLS / stem / f"{field}.jpg"
                if not source.exists() or source.stat().st_size == 0:
                    continue
                caption = re.sub(r"[\t\r\n]+", " ", caption).strip()
                if not caption:
                    continue
                target_name = f"{stem}__{field}.jpg"
                target = OUTPUT / split / target_name
                shutil.copy2(source, target)
                label_lines.append(f"{split}/{target_name}\t{caption}")
                counts[split] = counts.get(split, 0) + 1
                field_counts[field] = field_counts.get(field, 0) + 1

        label_file = OUTPUT / f"{split}_list.txt"
        label_file.write_text(
            "\n".join(label_lines) + ("\n" if label_lines else ""),
            encoding="utf-8",
        )

    report = {
        "splits": counts,
        "fields": field_counts,
        "total": sum(counts.values()),
        "notes": (
            "Only verified image-level labels are used. staffCount remains "
            "absent when the group ledger did not contain it."
        ),
    }
    (OUTPUT / "dataset_report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(json.dumps(report, ensure_ascii=False))


if __name__ == "__main__":
    main()
