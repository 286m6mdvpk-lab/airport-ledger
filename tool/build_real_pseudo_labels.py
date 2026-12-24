"""Create regex-validated pseudo labels for all remaining real form images."""

from __future__ import annotations

import json
import hashlib
import re
import shutil
from collections import Counter
from pathlib import Path

import logging
from rapidocr import RapidOCR

from prepare_form_dataset import AIRLINES


ROOT = Path(r"D:\ppt\airport_ledger")
DATASET = ROOT / "dataset" / "form_ocr"
CELLS = DATASET / "cells"
IMAGES = DATASET / "images"
REC = DATASET / "ppocr_rec"
PSEUDO_IMAGES = REC / "pseudo_train"
MANIFEST = DATASET / "preliminary" / "real_pseudo_labels.jsonl"
REPORT = REC / "pseudo_report.json"
LABELS = DATASET / "labels" / "labels.jsonl"
REAL_PSEUDO_REPEAT = 8
REAL_PSEUDO_KEY_REPEAT = 16


logging.getLogger("RapidOCR").setLevel(logging.ERROR)


def normalize_flight_no(text: str) -> str:
    value = re.sub(r"[^A-Z0-9]", "", text.upper())
    match = re.search(r"(CA|CZ|MU|FM|KN|HU|ZH|MF|SC|3U|9C|HO|BK|JD|PN|EU|G5|KY|AQ|TV|A6)\d{3,4}", value)
    return match.group(0) if match else ""


def normalize_aircraft(text: str) -> str:
    value = re.sub(r"[^A-Z0-9]", "", text.upper()).replace("8", "B", 1) if text.strip().startswith("8") else re.sub(r"[^A-Z0-9]", "", text.upper())
    match = re.search(r"B([A-Z0-9]{4})", value)
    return f"B-{match.group(1)}" if match else ""


def normalize_gate(text: str) -> str:
    value = re.sub(r"\s+", "", text.upper())
    match = re.search(r"(5\d{2}[AB]?)", value)
    return match.group(1) if match else ""


def normalize_date(text: str) -> str:
    compact = text.replace(" ", "")
    match = re.search(r"(20\d{2})[.。](\d{1,2})[.。](\d{1,2})", compact)
    if not match:
        return ""
    month, day = int(match.group(2)), int(match.group(3))
    if not (1 <= month <= 12 and 1 <= day <= 31):
        return ""
    return f"{match.group(1)}.{month}.{day}"


def normalize_count(text: str) -> str:
    compact = re.sub(r"\s+", "", text)
    if not re.fullmatch(r"\d{1,2}", compact):
        return ""
    value = int(compact)
    return str(value) if 0 <= value <= 50 else ""


NORMALIZERS = {
    "flightDate": normalize_date,
    "flightNo": normalize_flight_no,
    "aircraftNo": normalize_aircraft,
    "gate": normalize_gate,
    "baggageCount": normalize_count,
}

CRITICAL_LABEL_PATTERNS = (
    re.compile(r"^20\d{2}\.\d{1,2}\.\d{1,2}$"),
    re.compile(r"^(CA|CZ|MU|FM|KN|HU|ZH|MF|SC|3U|9C|HO|BK|JD|PN|EU|G5|KY|AQ|TV|A6)\d{3,4}$"),
    re.compile(r"^B-[A-Z0-9]{4}$"),
    re.compile(r"^5\d{2}[AB]?$"),
    re.compile(r"^\d{1,2}$"),
)

FIELD_LABEL_PATTERNS = {
    "flight_no": re.compile(
        r"^(CA|CZ|MU|FM|KN|HU|ZH|MF|SC|3U|9C|HO|BK|JD|PN|EU|G5|KY|AQ|TV|A6)\d{3,4}$"
    ),
    "aircraft_no": re.compile(r"^B-[A-Z0-9]{4}$"),
    "flight_date": re.compile(r"^20\d{2}\.\d{1,2}\.\d{1,2}$"),
    "numeric": re.compile(r"^(5\d{2}[AB]?|\d{1,2})$"),
}


def is_critical_label(line: str) -> bool:
    parts = line.split("\t", 1)
    if len(parts) != 2:
        return False
    label = parts[1].strip()
    return any(pattern.fullmatch(label) for pattern in CRITICAL_LABEL_PATTERNS)


def filter_label_lines(lines: list[str], pattern: re.Pattern[str]) -> list[str]:
    selected: list[str] = []
    for line in lines:
        parts = line.split("\t", 1)
        if len(parts) == 2 and pattern.fullmatch(parts[1].strip()):
            selected.append(line)
    return selected


def best_candidate(result: object, normalizer: object) -> tuple[str, float]:
    texts = list(getattr(result, "txts", None) or [])
    scores = list(getattr(result, "scores", None) or [0.0] * len(texts))
    candidates: list[tuple[float, str]] = []
    for index, text in enumerate(texts):
        normalized = normalizer(str(text))
        score = float(scores[index]) if index < len(scores) else 0.0
        if normalized and score >= 0.40:
            candidates.append((score, normalized))
    if not candidates:
        return "", 0.0
    score, text = max(candidates)
    return text, score


def load_verified_names() -> set[str]:
    names: set[str] = set()
    for line in LABELS.read_text(encoding="utf-8").splitlines():
        if line.strip():
            names.add(Path(str(json.loads(line)["image"])).name)
    return names


def file_sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main() -> None:
    PSEUDO_IMAGES.mkdir(parents=True, exist_ok=True)

    verified_names = load_verified_names()
    verified_hashes = {
        file_sha256(IMAGES / name)
        for name in verified_names
        if (IMAGES / name).exists()
    }
    engine = RapidOCR()
    rows: list[dict[str, object]] = []
    pseudo_lines: list[str] = []
    field_counts: Counter[str] = Counter()
    image_count = 0

    for image in sorted(IMAGES.glob("*.jpg")):
        if image.name in verified_names or file_sha256(image) in verified_hashes:
            continue
        image_count += 1
        image_rows: list[dict[str, object]] = []
        for field, normalizer in NORMALIZERS.items():
            cell = CELLS / image.stem / f"{field}.jpg"
            if not cell.exists():
                continue
            result = engine(str(cell))
            text, score = best_candidate(result, normalizer)
            if not text:
                continue
            target = PSEUDO_IMAGES / f"{image.stem}__{field}.jpg"
            if not target.exists():
                shutil.copy2(cell, target)
            line = f"pseudo_train/{target.name}\t{text}"
            pseudo_lines.append(line)
            field_counts[field] += 1
            image_rows.append(
                {
                    "field": field,
                    "text": text,
                    "confidence": round(score, 4),
                    "image": f"images/{image.name}",
                }
            )
        if image_rows:
            rows.append(
                {
                    "image": f"images/{image.name}",
                    "verified": False,
                    "source": "real-form-regex-pseudo-label",
                    "fields": image_rows,
                }
            )

    existing_targets = {
        line.split("\t", 1)[0].split("/", 1)[1]
        for line in pseudo_lines
    }
    annotation_sources = (
        DATASET / "preliminary" / "preannotations.jsonl",
        DATASET / "preliminary" / "preannotations-personal.jsonl",
    )
    for source in annotation_sources:
        if not source.exists():
            continue
        for line in source.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            record = json.loads(line)
            image_name = Path(str(record.get("image", ""))).name
            image = IMAGES / image_name
            if not image.exists():
                continue
            if image_name in verified_names or file_sha256(image) in verified_hashes:
                continue
            annotation_rows: list[dict[str, object]] = []
            for field, normalizer in NORMALIZERS.items():
                raw_value = (record.get("fields") or {}).get(field)
                if raw_value is None:
                    continue
                text = normalizer(str(raw_value))
                if not text:
                    continue
                target = PSEUDO_IMAGES / f"{image.stem}__{field}.jpg"
                if target.name in existing_targets:
                    continue
                cell = CELLS / image.stem / f"{field}.jpg"
                if not cell.exists():
                    continue
                if not target.exists():
                    shutil.copy2(cell, target)
                pseudo_lines.append(f"pseudo_train/{target.name}\t{text}")
                existing_targets.add(target.name)
                annotation_rows.append(
                    {
                        "field": field,
                        "text": text,
                        "confidence": None,
                        "image": f"images/{image.name}",
                    }
                )
            if annotation_rows:
                rows.append(
                    {
                        "image": f"images/{image.name}",
                        "verified": False,
                        "source": "full-image-ocr-regex-pseudo-label",
                        "fields": annotation_rows,
                    }
                )

    field_counts = Counter(
        line.rsplit("__", 1)[-1].split(".jpg", 1)[0]
        for line in pseudo_lines
    )

    MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    with MANIFEST.open("w", encoding="utf-8") as handle:
        for row in rows:
            handle.write(json.dumps(row, ensure_ascii=False) + "\n")

    base_lines = [
        line
        for line in (REC / "train_list_combined.txt").read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]
    combined = base_lines + pseudo_lines
    (REC / "train_list_pseudo_combined.txt").write_text(
        "\n".join(combined) + "\n",
        encoding="utf-8",
    )
    real_balanced = base_lines + pseudo_lines * REAL_PSEUDO_REPEAT
    (REC / "train_list_real_balanced.txt").write_text(
        "\n".join(real_balanced) + "\n",
        encoding="utf-8",
    )
    critical_base = [line for line in base_lines if is_critical_label(line)]
    critical_train = critical_base + pseudo_lines * REAL_PSEUDO_KEY_REPEAT
    (REC / "train_list_critical_fields.txt").write_text(
        "\n".join(critical_train) + "\n",
        encoding="utf-8",
    )
    val_lines = [
        line
        for line in (REC / "val_list.txt").read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]
    test_lines = [
        line
        for line in (REC / "test_list.txt").read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]
    field_list_counts: dict[str, dict[str, int]] = {}
    for field_name, pattern in FIELD_LABEL_PATTERNS.items():
        field_base = filter_label_lines(base_lines, pattern)
        field_pseudo = filter_label_lines(pseudo_lines, pattern)
        field_train = field_base + field_pseudo * REAL_PSEUDO_KEY_REPEAT
        field_val = filter_label_lines(val_lines, pattern)
        field_test = filter_label_lines(test_lines, pattern)
        for suffix, rows in (
            ("train", field_train),
            ("val", field_val),
            ("test", field_test),
        ):
            (REC / f"{suffix}_list_{field_name}.txt").write_text(
                "\n".join(rows) + "\n",
                encoding="utf-8",
            )
        field_list_counts[field_name] = {
            "train": len(field_train),
            "val": len(field_val),
            "test": len(field_test),
        }
    report = {
        "unverified_real_images_scanned": image_count,
        "images_with_pseudo_labels": len(rows),
        "pseudo_line_rows": len(pseudo_lines),
        "fields": dict(field_counts),
        "combined_train_rows": len(combined),
        "real_pseudo_repeat": REAL_PSEUDO_REPEAT,
        "real_balanced_train_rows": len(real_balanced),
        "real_critical_pseudo_repeat": REAL_PSEUDO_KEY_REPEAT,
        "critical_base_rows": len(critical_base),
        "critical_train_rows": len(critical_train),
        "field_specific_lists": field_list_counts,
    }
    REPORT.write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(json.dumps(report, ensure_ascii=False))


if __name__ == "__main__":
    main()
