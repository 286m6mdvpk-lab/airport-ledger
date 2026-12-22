"""Compare PP-OCR prototype predictions with the held-out label list."""

from __future__ import annotations

import argparse
import csv
import json
from difflib import SequenceMatcher
from pathlib import Path


ROOT = Path(r"D:\ppt\airport_ledger")
TEST_LIST = ROOT / "dataset" / "form_ocr" / "ppocr_rec" / "test_list.txt"
PREDICTIONS = ROOT / "training" / "output" / "prototype_test_predictions.txt"
OUTPUT_DIR = ROOT / "training" / "output"


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--predictions", type=Path, default=PREDICTIONS)
    parser.add_argument("--prefix", default="prototype")
    args = parser.parse_args()
    expected: dict[str, str] = {}
    for line in TEST_LIST.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        path, text = line.split("\t", 1)
        expected[Path(path).name] = text

    predicted: dict[str, tuple[str, float]] = {}
    for line in args.predictions.read_text(encoding="gb18030").splitlines():
        if not line.strip():
            continue
        parts = line.split("\t")
        name = Path(parts[0]).name
        text = parts[1] if len(parts) > 1 else ""
        score = float(parts[2]) if len(parts) > 2 else 0.0
        predicted[name] = (text, score)

    rows: list[dict[str, object]] = []
    for name, target in expected.items():
        actual, score = predicted.get(name, ("", 0.0))
        similarity = SequenceMatcher(None, target, actual).ratio()
        field = name.rsplit("__", 1)[-1].removesuffix(".jpg")
        rows.append(
            {
                "image": name,
                "field": field,
                "expected": target,
                "predicted": actual,
                "exact": target == actual,
                "similarity": similarity,
                "confidence": score,
            }
        )

    field_summary: dict[str, dict[str, float]] = {}
    for field in sorted({str(row["field"]) for row in rows}):
        field_rows = [row for row in rows if row["field"] == field]
        field_summary[field] = {
            "count": float(len(field_rows)),
            "exact_rate": sum(bool(row["exact"]) for row in field_rows)
            / len(field_rows),
            "similarity": sum(float(row["similarity"]) for row in field_rows)
            / len(field_rows),
        }

    summary = {
        "rows": len(rows),
        "exact_rate": sum(bool(row["exact"]) for row in rows) / len(rows),
        "similarity": sum(float(row["similarity"]) for row in rows) / len(rows),
        "fields": field_summary,
        "deployable": False,
        "reason": "held-out exact accuracy is below the required threshold",
    }
    (OUTPUT_DIR / f"{args.prefix}_test_summary.json").write_text(
        json.dumps(summary, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    with (OUTPUT_DIR / f"{args.prefix}_test_comparison.csv").open(
        "w", encoding="utf-8-sig", newline=""
    ) as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    print(json.dumps(summary, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
