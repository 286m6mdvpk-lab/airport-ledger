"""Evaluate history-ledger vocabulary correction without pairing test images."""

from __future__ import annotations

import argparse
import json
import re
from collections import Counter
from pathlib import Path


ROOT = Path(r"D:\ppt\airport_ledger")
RAW = ROOT / "dataset" / "form_ocr" / "wechat_raw"
TEST_LABELS = ROOT / "dataset" / "form_ocr" / "test" / "labels.jsonl"

AIRLINE_PREFIXES = (
    "CA|CZ|MU|FM|KN|HU|ZH|MF|SC|3U|9C|HO|BK|JD|PN|EU|G5|KY|AQ|TV|A6"
)
FLIGHT_RE = re.compile(rf"(?:{AIRLINE_PREFIXES})\d{{3,4}}")
AIRCRAFT_RE = re.compile(r"B-[A-Z0-9]{4}")
DATE_RE = re.compile(r"20\d{2}\.\d{1,2}\.\d{1,2}")
GATE_RE = re.compile(r"5\d{2}[AB]?")


def edit_distance(left: str, right: str) -> int:
    previous = list(range(len(right) + 1))
    for i, left_char in enumerate(left, 1):
        current = [i]
        for j, right_char in enumerate(right, 1):
            current.append(
                min(
                    current[-1] + 1,
                    previous[j] + 1,
                    previous[j - 1] + (left_char != right_char),
                )
            )
        previous = current
    return previous[-1]


def normalize_date_text(text: str) -> str:
    text = text.strip().replace("。", ".")
    match = re.search(r"(20\d{2})\.(\d{1,3})\.(\d{1,2})", text)
    if not match:
        return ""
    year, month_text, day_text = match.groups()
    if len(month_text) == 3 and month_text.startswith("1"):
        month_text = month_text[1:]
    month, day = int(month_text), int(day_text)
    if not (1 <= month <= 12 and 1 <= day <= 31):
        return ""
    return f"{year}.{month}.{day}"


def load_test_pairs() -> set[tuple[str, str]]:
    pairs: set[tuple[str, str]] = set()
    for line in TEST_LABELS.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        fields = json.loads(line)["fields"]
        pairs.add((fields.get("flightNo", ""), fields.get("aircraftNo", "")))
    return pairs


def load_history_rows(test_pairs: set[tuple[str, str]]) -> list[dict[str, str]]:
    seen: set[str] = set()
    rows: list[dict[str, str]] = []
    for path in sorted(RAW.glob("*.jsonl")):
        for line in path.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            data = json.loads(line)
            flight_no = str(data.get("flightNo") or "").upper()
            aircraft_no = str(data.get("aircraftNo") or "").upper()
            if not FLIGHT_RE.fullmatch(flight_no):
                continue
            if (flight_no, aircraft_no) in test_pairs:
                continue
            ledger = str(data.get("ledgerText") or data.get("rawText") or "")
            key = re.sub(r"\s+", "", ledger or f"{flight_no}|{aircraft_no}")
            if key in seen:
                continue
            seen.add(key)
            date_match = DATE_RE.search(ledger)
            gate_match = GATE_RE.search(ledger)
            rows.append(
                {
                    "flightNo": flight_no,
                    "aircraftNo": aircraft_no if AIRCRAFT_RE.fullmatch(aircraft_no) else "",
                    "flightDate": normalize_date_text(date_match.group(0)) if date_match else "",
                    "gate": gate_match.group(0) if gate_match else "",
                }
            )
    return rows


def load_predictions(path: Path) -> list[tuple[str, str]]:
    predictions: list[tuple[str, str]] = []
    for line in path.read_text(encoding="gb18030").splitlines():
        if "\t" not in line:
            continue
        parts = line.split("\t")
        predictions.append((Path(parts[0]).name, parts[1].strip()))
    return predictions


def nearest_candidate(
    predicted: str,
    candidates: Counter[str],
    max_distance: int,
    prefix_guard: bool = False,
) -> str | None:
    if not predicted:
        return None
    if predicted in candidates:
        return predicted
    ranked: list[tuple[int, int, str]] = []
    for candidate, frequency in candidates.items():
        if prefix_guard and candidate[:2] != predicted[:2]:
            continue
        distance = edit_distance(predicted, candidate)
        if distance <= max_distance:
            ranked.append((distance, -frequency, candidate))
    if not ranked:
        return None
    ranked.sort()
    return ranked[0][2]


def load_test_truth() -> dict[str, list[tuple[str, str]]]:
    truth: dict[str, str] = {}
    test_dir = ROOT / "dataset" / "form_ocr" / "ppocr_rec"
    for line in (test_dir / "test_list.txt").read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        name, label = line.split("\t", 1)
        truth[Path(name).name] = label
    markers = {
        "flightNo": "__flightNo.",
        "aircraftNo": "__aircraftNo.",
        "flightDate": "__flightDate.",
        "gate": "__gate.",
    }
    return {
        field: sorted(
            (name, label)
            for name, label in truth.items()
            if marker in name
        )
        for field, marker in markers.items()
    }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--predictions", required=True)
    args = parser.parse_args()

    history = load_history_rows(load_test_pairs())
    vocab = {
        field: Counter(row[field] for row in history if row.get(field))
        for field in ("flightNo", "aircraftNo", "flightDate", "gate")
    }
    predictions = dict(load_predictions(Path(args.predictions)))
    truth_by_field = load_test_truth()

    config = {
        "flightNo": (2, True),
        "aircraftNo": (2, False),
        "flightDate": (2, False),
        "gate": (1, False),
    }
    results: dict[str, dict[str, object]] = {}
    for field, (max_distance, prefix_guard) in config.items():
        rows: list[dict[str, object]] = []
        for name, expected in truth_by_field[field]:
            predicted = predictions.get(name, "")
            if field == "flightDate":
                predicted = normalize_date_text(predicted)
            corrected = nearest_candidate(
                predicted,
                vocab[field],
                max_distance,
                prefix_guard=prefix_guard,
            )
            rows.append(
                {
                    "image": name,
                    "expected": expected,
                    "predicted": predicted,
                    "suggestion": corrected,
                    "auto_overridden": False,
                    "exact": predicted == expected,
                }
            )
        results[field] = {
            "vocabulary_size": len(vocab[field]),
            "exact_rate": sum(bool(row["exact"]) for row in rows) / len(rows),
            "rows": rows,
        }

    output = {
        "history_rows_without_test_pairs": len(history),
        "results": results,
    }
    output_path = Path(args.predictions).with_name("lexicon_correction_eval.json")
    output_path.write_text(
        json.dumps(output, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(json.dumps(output, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
