"""Prepare reviewable PaddleOCR fine-tuning data from local sign photos.

No label is marked verified automatically. WeChat ledger texts and OCR fields
are used only as candidates; train/val/test lists include verified rows only.
"""

from __future__ import annotations

import argparse
import json
import logging
import re
import shutil
from datetime import datetime
from pathlib import Path

from rapidocr import RapidOCR


ROOT = Path(__file__).resolve().parents[1]
DATASET = ROOT / "dataset" / "form_ocr"
IMAGES = DATASET / "images"
PRELIMINARY = DATASET / "preliminary"
LABELS = DATASET / "labels"
TRAIN = DATASET / "train"
VAL = DATASET / "val"
TEST = DATASET / "test"

for directory in (IMAGES, PRELIMINARY, LABELS, TRAIN, VAL, TEST):
    directory.mkdir(parents=True, exist_ok=True)

logging.getLogger("RapidOCR").setLevel(logging.ERROR)

AIRLINES = {
    "CA": "中国国际航空",
    "CZ": "中国南方航空",
    "MU": "中国东方航空",
    "FM": "上海航空",
    "KN": "中国联合航空",
    "HU": "海南航空",
    "ZH": "深圳航空",
    "MF": "厦门航空",
    "SC": "山东航空",
    "3U": "四川航空",
    "9C": "春秋航空",
    "HO": "吉祥航空",
    "BK": "奥凯航空",
    "JD": "首都航空",
    "PN": "西部航空",
    "EU": "成都航空",
    "G5": "华夏航空",
    "KY": "昆明航空",
    "AQ": "九元航空",
    "TV": "西藏航空",
    "A6": "湖南航空",
}


def read_image_name_time(name: str) -> int | None:
    match = re.search(r"(20\d{6})(\d{6})", name)
    if not match:
        return None
    try:
        return int(datetime.strptime(match.group(1) + match.group(2), "%Y%m%d%H%M%S").timestamp() * 1000)
    except ValueError:
        return None


def parse_ledger_time(text: str) -> int | None:
    match = re.search(r"(?:(\d{4})年)?(\d{1,2})月(\d{1,2})日(\d{2})(\d{2})时", text)
    if not match:
        return None
    year = int(match.group(1) or 2026)
    try:
        value = datetime(
            year,
            int(match.group(2)),
            int(match.group(3)),
            int(match.group(4)),
            int(match.group(5)),
        )
        return int(value.timestamp() * 1000)
    except ValueError:
        return None


def parse_fields(text: str) -> dict[str, object]:
    compact = re.sub(r"\s+", "", text)
    upper = compact.upper()
    prefix_pattern = "|".join(sorted(AIRLINES, key=len, reverse=True))
    flight_match = re.search(rf"({prefix_pattern})(\d{{3,4}})(?!\d)", upper)
    flight_no = "".join(flight_match.groups()) if flight_match else ""
    # Chinese civil registrations in these forms use four characters after
    # "B-". OCR concatenates the next table cell, so a greedy 4-6 character
    # match would absorb fields such as staff count or gate suffix.
    aircraft_match = re.search(r"B[—一\-]?([A-Z0-9]{4})", upper)
    aircraft_no = f"B-{aircraft_match.group(1)}" if aircraft_match else ""
    gate_match = re.search(r"(?<!\d)(5\d{2})([AB]?)(?!\d)", upper)
    gate = "".join(gate_match.groups()) if gate_match else ""
    date_match = re.search(r"(20\d{2})\D{0,2}(\d{1,2})\D{0,2}(\d{1,2})", compact)
    flight_date = (
        f"{date_match.group(1)}.{int(date_match.group(2)):02d}.{int(date_match.group(3)):02d}"
        if date_match
        else ""
    )
    zero_explicit = bool(re.search(r"服务行李件数.{0,12}(?:零|0)(?!\d)", compact))
    return {
        "airline": AIRLINES.get(flight_no[:2], ""),
        "flightDate": flight_date,
        "flightNo": flight_no,
        "aircraftNo": aircraft_no,
        "gate": gate,
        "baggageCount": 0 if zero_explicit else None,
        "staffCount": None,
        "securityStaff": [],
        "groundStaff": "",
        "carrierRep": "",
        "remark": "",
        "baggageCountNeedsConfirmation": not zero_explicit,
    }


def load_wechat_messages() -> list[dict[str, object]]:
    candidates: list[dict[str, object]] = []
    for name in (
        "gaodiao_group_relaxed.jsonl",
        "gaodiao_group_messages.jsonl",
        "gaodiao_group_messages_from_pages.jsonl",
        "second_group_messages.jsonl",
    ):
        path = DATASET / "wechat_raw" / name
        if not path.exists():
            continue
        for line in path.read_text(encoding="utf-8").splitlines():
            try:
                item = json.loads(line)
            except json.JSONDecodeError:
                continue
            timestamp = parse_ledger_time(str(item.get("ledgerText", "")))
            if timestamp is not None:
                item["_time"] = timestamp
                candidates.append(item)
    unique: dict[tuple[object, object, object, object], dict[str, object]] = {}
    for item in candidates:
        key = (
            item.get("sourceGroup", ""),
            item.get("flightNo"),
            item.get("aircraftNo"),
            str(item.get("ledgerText", ""))[:80],
        )
        unique[key] = item
    return list(unique.values())


def rebuild_verified_splits(verified: list[dict[str, object]]) -> tuple[int, int, int]:
    for directory in (TRAIN, VAL, TEST):
        for child in directory.glob("*"):
            if child.is_file():
                child.unlink()
    total = len(verified)
    test_count = min(max(round(total * 0.15), 0), total)
    val_count = min(max(round(total * 0.15), 0), total - test_count)
    train_count = total - test_count - val_count
    for index, item in enumerate(verified):
        split = (
            TEST
            if index < test_count
            else VAL
            if index < test_count + val_count
            else TRAIN
        )
        (split / "labels.jsonl").open("a", encoding="utf-8").write(
            json.dumps(item, ensure_ascii=False) + "\n"
        )
    return train_count, val_count, test_count


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("source", type=Path, nargs="?", default=Path(r"D:\单子"))
    parser.add_argument("--limit", type=int, default=0)
    parser.add_argument(
        "--candidate-manifest",
        type=Path,
        help="wechat_image_triage.jsonl；只处理 isSignFormCandidate=true 的图片。",
    )
    parser.add_argument(
        "--preannotation-output",
        type=Path,
        default=PRELIMINARY / "preannotations.jsonl",
    )
    args = parser.parse_args()

    items: list[tuple[Path, str, str]] = []
    if args.candidate_manifest:
        for line in args.candidate_manifest.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            item = json.loads(line)
            if item.get("isSignFormCandidate") is not True:
                continue
            source = Path(str(item["image"]))
            group = str(item.get("sourceGroup", ""))
            group_prefix = "gaodiao__" if group == "低调人群" else "second__"
            items.append((source, f"{group_prefix}{source.name}", group))
    else:
        items = [
            (source, source.name, "")
            for source in sorted(args.source.glob("*.jpg"))
        ]
    if args.limit:
        items = items[: args.limit]
    engine = RapidOCR()
    messages = load_wechat_messages()
    rows: list[dict[str, object]] = []
    for index, (source, dataset_name, source_group) in enumerate(items, 1):
        target = IMAGES / dataset_name
        if not target.exists():
            shutil.copy2(source, target)
        result = engine(str(target))
        texts = list(getattr(result, "txts", []) or [])
        fields = parse_fields("".join(texts))
        image_time = read_image_name_time(source.name)
        candidates: list[dict[str, object]] = []
        for message in messages:
            message_group = str(message.get("sourceGroup", ""))
            if source_group and message_group and source_group != message_group:
                continue
            score = 0
            if fields["flightNo"] and fields["flightNo"] == message.get("flightNo"):
                score += 4
            if fields["aircraftNo"] and fields["aircraftNo"] == message.get("aircraftNo"):
                score += 3
            if fields["gate"] and f"前往{fields['gate']}" in str(message.get("ledgerText", "")):
                score += 2
            distance: int | None = None
            if image_time is not None:
                distance = abs(int(message["_time"]) - image_time)
                if distance <= 10 * 60 * 1000:
                    score += 3
            if score >= 5:
                candidates.append(
                    {
                        "score": score,
                        "timeDifferenceMinutes": (
                            round(distance / 60000, 1)
                            if distance is not None
                            else None
                        ),
                        "ledgerText": message.get("ledgerText"),
                        "flightNo": message.get("flightNo"),
                        "sourceGroup": message_group or None,
                    }
                )
        candidates.sort(key=lambda item: item["score"], reverse=True)
        row = {
            "image": f"images/{dataset_name}",
            "sourceGroup": source_group,
            "sourceFile": str(source),
            "imageTimestamp": image_time,
            "ocrLines": texts,
            "fields": fields,
            "verified": False,
            "pairingStatus": "candidate" if candidates else "unpaired",
            "messageCandidates": candidates[:5],
        }
        rows.append(row)
        print(
            f"{index:02d}/{len(items)} {dataset_name}: "
            f"flight={fields['flightNo'] or '?'} "
            f"aircraft={fields['aircraftNo'] or '?'} "
            f"candidates={len(candidates)}",
            flush=True,
        )

    output = args.preannotation_output
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open("w", encoding="utf-8") as handle:
        for row in rows:
            handle.write(json.dumps(row, ensure_ascii=False) + "\n")
    labels_file = LABELS / "labels.jsonl"
    if not labels_file.exists():
        labels_file.write_text("", encoding="utf-8")
    verified = []
    if labels_file.exists():
        for line in labels_file.read_text(encoding="utf-8").splitlines():
            try:
                item = json.loads(line)
            except json.JSONDecodeError:
                continue
            if item.get("verified") is True:
                verified.append(item)
    total = len(verified)
    train_count, val_count, test_count = rebuild_verified_splits(verified)
    print(
        f"wrote {len(rows)} preannotations to {output}; "
        f"verified labels={total}, train={train_count}, "
        f"val={val_count}, test={test_count}"
    )


if __name__ == "__main__":
    main()
