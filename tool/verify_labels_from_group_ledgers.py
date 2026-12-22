"""Promote sign-form preannotations to verified labels using group ledgers.

Only fields explicitly written in the complete WeChat ledger are copied.
Fields absent from the ledger, including staffCount, remain null.
"""

from __future__ import annotations

import json
import re
from pathlib import Path

from prepare_form_dataset import AIRLINES, rebuild_verified_splits


ROOT = Path(r"D:\ppt\airport_ledger")
FORM_DATASET = ROOT / "dataset" / "form_ocr"
RAW = FORM_DATASET / "wechat_raw"
LABELS = FORM_DATASET / "labels" / "labels.jsonl"
PREANNOTATIONS = FORM_DATASET / "preliminary" / "preannotations.jsonl"
PERSONAL_PREANNOTATIONS = FORM_DATASET / "preliminary" / "preannotations-personal.jsonl"
STAFF_ROSTER = (
    "姚代霞",
    "黄剑彬",
    "楚浩天",
    "黄冠智",
    "肖亚飞",
    "易晶晶",
    "李波",
    "王旭",
    "冯坤",
)
MESSAGE_FILES = (
    "gaodiao_group_relaxed.jsonl",
    "gaodiao_group_messages.jsonl",
    "gaodiao_group_messages_from_pages.jsonl",
    "gaodiao_flight_queries.jsonl",
    "second_group_messages.jsonl",
    "second_flight_queries.jsonl",
)

# These are image-only anchors read from the sign photo. Every output field is
# still copied from the matched group ledger, never from these anchor notes.
ANCHORS: dict[str, dict[str, object]] = {
    "微信图片_20261218195719_151_2.jpg": {
        "flightNo": "ZH8925",
        "aircraftNo": "B-32QY",
        "date": "2026.12.17",
        "gate": "562",
        "baggageCount": 1,
    },
    "微信图片_20261218195755_190_2.jpg": {
        "flightNo": "ZH9305",
        "aircraftNo": "B-5775",
        "date": "2026.11.29",
        "gate": "510A",
        "baggageCount": 5,
    },
    "微信图片_20261218195756_191_2.jpg": {
        "flightNo": "CZ3191",
        "aircraftNo": "B-32M6",
        "date": "2026.11.29",
        "gate": "507B",
        "baggageCount": 10,
    },
    "微信图片_20261218195757_192_2.jpg": {
        "flightNo": "CZ6561",
        "aircraftNo": "B-1880",
        "date": "2026.11.29",
        "gate": "564",
        "baggageCount": 2,
    },
    "微信图片_20261218195759_194_2.jpg": {
        "flightNo": "ZH9113",
        "aircraftNo": "B-5778",
        "date": "2026.11.29",
        "gate": "510B",
        "baggageCount": 7,
    },
    "gaodiao__chat_003.jpg": {
        "flightNo": "ZH9329",
        "aircraftNo": "B-5775",
        "date": "2026.12.21",
        "gate": "567",
        "baggageCount": 1,
    },
    "gaodiao__chat_041.jpg": {
        "flightNo": "ZH9947",
        "aircraftNo": "B-307M",
        "date": "2026.12.03",
        "gate": "569A",
        "baggageCount": 3,
    },
    "gaodiao__chat_052.jpg": {
        "flightNo": "CZ3451",
        "aircraftNo": "B-6658",
        "date": "2026.11.29",
        "gate": "525",
        "baggageCount": 3,
    },
    "gaodiao__chat_056.jpg": {
        "flightNo": "ZH8927",
        "aircraftNo": "B-326T",
        "date": "2026.11.25",
        "gate": "503",
        "baggageCount": 2,
    },
    "second__chat_001.jpg": {
        "flightNo": "ZH8931",
        "aircraftNo": "B-9939",
        "date": "2026.11.07",
        "gate": "562",
        "baggageCount": 2,
    },
    "second__chat_005.jpg": {
        "flightNo": "ZH9211",
        "aircraftNo": "B-6722",
        "date": "2026.10.29",
        "gate": "502",
        "baggageCount": 0,
    },
    "second__chat_008.jpg": {
        "flightNo": "CZ8205",
        "aircraftNo": "B-6397",
        "date": "2026.10.28",
        "gate": "565",
        "baggageCount": 4,
    },
    "second__chat_009.jpg": {
        "flightNo": "ZH9507",
        "aircraftNo": "B-32CF",
        "date": "2026.10.28",
        "gate": "541",
        "baggageCount": 1,
    },
    "second__chat_010.jpg": {
        "flightNo": "ZH9203",
        "aircraftNo": "B-6807",
        "date": "2026.10.28",
        "gate": "566A",
        "baggageCount": 2,
    },
    "second__chat_050.jpg": {
        "flightNo": "ZH9231",
        "aircraftNo": "B-32LZ",
        "date": "2026.09.24",
        "gate": "568A",
        "baggageCount": 1,
    },
}


def clean_text(value: str) -> str:
    return re.sub(r"\s+", "", value)


def split_staff(value: str) -> list[str]:
    compact = clean_text(value)
    if not compact:
        return []
    for separator in ("、", "；", ";", "，", ","):
        compact = compact.replace(separator, "|")
    if "|" in compact:
        return [part for part in compact.split("|") if part]
    remaining = compact
    found: list[str] = []
    while remaining:
        matched = next((name for name in STAFF_ROSTER if remaining.startswith(name)), None)
        if matched:
            found.append(matched)
            remaining = remaining[len(matched) :]
        else:
            # Unknown joined handwriting/name: keep the exact text as one item
            # instead of guessing a split.
            found.append(remaining)
            break
    return found


def between(text: str, start: str, stops: tuple[str, ...]) -> str:
    match = re.search(rf"{start}[:：](.*)", text)
    if not match:
        return ""
    value = match.group(1)
    cuts = [value.find(stop) for stop in stops if value.find(stop) >= 0]
    if cuts:
        value = value[: min(cuts)]
    return value


def parse_record(record: dict[str, object]) -> dict[str, object] | None:
    raw = clean_text(str(record.get("rawText", "")))
    if not raw:
        raw = clean_text(str(record.get("ledgerText", "")))
    flight_match = re.search(r"航班号[:：]([A-Z0-9]{4,8})", raw.upper())
    aircraft_match = re.search(r"机号[:：](B[-—]?[A-Z0-9]{4})", raw.upper())
    if not flight_match or not aircraft_match:
        return None
    date_match = re.search(
        r"(?:(\d{4})年)?(\d{1,2})月(\d{1,2})日\d{4}时",
        raw,
    )
    gate_match = re.search(r"前往(.*?)(?:登机口)?进行", raw)
    if not date_match or not gate_match:
        return None
    flight_no = flight_match.group(1)
    aircraft_no = aircraft_match.group(1).replace("—", "-")
    year = int(date_match.group(1) or 2026)
    month = int(date_match.group(2))
    day = int(date_match.group(3))
    baggage_match = re.search(r"共检查开箱(\d+)件", raw)
    if baggage_match:
        baggage_count: int | None = int(baggage_match.group(1))
    elif "未开包检查" in raw or "未检查行李" in raw:
        baggage_count = 0
    else:
        baggage_count = None
    inspector = between(raw, "检查人", ("航班号",))
    carrier = between(raw, "承运方", ("服务方", "@"))
    carrier = re.sub(r"(?:服务方|星期[一二三四五六日天])$", "", carrier)
    service = between(raw, "服务方", ("@",))
    body_match = re.search(r"((?:20\d{2}年)?\d{1,2}月\d{1,2}日\d{4}时接调度通知.*?撤岗[。.]?)(.*)", raw)
    ledger_text = body_match.group(1) if body_match else str(record.get("ledgerText", ""))
    return {
        "sourceGroup": str(record.get("sourceGroup", "")),
        "flightNo": flight_no,
        "aircraftNo": aircraft_no,
        "flightDate": f"{year}.{month:02d}.{day:02d}",
        "gate": gate_match.group(1),
        "baggageCount": baggage_count,
        "airline": AIRLINES.get(flight_no[:2], ""),
        "securityStaff": split_staff(inspector),
        "carrierRep": carrier,
        "groundStaff": service,
        "staffCount": None,
        "remark": "",
        "ledgerText": ledger_text,
        "rawText": raw,
        "_queryVerified": bool(record.get("verificationQuery")),
    }


def load_group_records() -> list[dict[str, object]]:
    rows: list[dict[str, object]] = []
    for name in MESSAGE_FILES:
        path = RAW / name
        if not path.exists():
            continue
        for line in path.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            try:
                item = json.loads(line)
            except json.JSONDecodeError:
                continue
            parsed = parse_record(item)
            if parsed is not None:
                rows.append(parsed)
    unique: dict[tuple[object, ...], dict[str, object]] = {}
    for row in rows:
        key = (
            row["flightNo"],
            row["aircraftNo"],
            row["flightDate"],
            row["gate"],
            row["baggageCount"],
            tuple(row["securityStaff"]),
        )
        previous = unique.get(key)
        if previous is None or (
            row.get("_queryVerified") and not previous.get("_queryVerified")
        ):
            unique[key] = row
    return list(unique.values())


def matches_anchor(record: dict[str, object], anchor: dict[str, object]) -> bool:
    for field in ("flightNo", "aircraftNo", "flightDate", "gate", "baggageCount"):
        expected = anchor.get("date" if field == "flightDate" else field)
        if expected is not None and record.get(field) != expected:
            return False
    return True


def main() -> None:
    group_records = load_group_records()
    existing: dict[str, dict[str, object]] = {}
    if LABELS.exists():
        for line in LABELS.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            item = json.loads(line)
            existing[Path(str(item["image"])).name] = item

    preannotations: list[dict[str, object]] = []
    for path in (PREANNOTATIONS, PERSONAL_PREANNOTATIONS):
        if not path.exists():
            continue
        preannotations.extend(
            json.loads(line)
            for line in path.read_text(encoding="utf-8").splitlines()
            if line.strip()
        )
    added = 0
    for row in preannotations:
        image_name = Path(str(row["image"])).name
        anchor = ANCHORS.get(image_name)
        if anchor is None:
            fields = row.get("fields", {})
            anchor = {
                "flightNo": fields.get("flightNo"),
                "aircraftNo": fields.get("aircraftNo"),
                "date": fields.get("flightDate"),
                "gate": fields.get("gate"),
            }
            if not anchor["flightNo"] or not anchor["aircraftNo"] or not anchor["date"]:
                continue
        matched = [
            record
            for record in group_records
            if matches_anchor(record, anchor)
        ]
        if len(matched) != 1:
            print(
                f"{image_name}: expected one ledger, found {len(matched)}; skipped",
                flush=True,
            )
            continue
        record = matched[0]
        fields = {
            "airline": record["airline"],
            "flightDate": record["flightDate"],
            "flightNo": record["flightNo"],
            "aircraftNo": record["aircraftNo"],
            "gate": record["gate"],
            "baggageCount": record["baggageCount"],
            "staffCount": None,
            "securityStaff": record["securityStaff"],
            "groundStaff": record["groundStaff"],
            "carrierRep": record["carrierRep"],
            "remark": "",
        }
        existing[image_name] = {
            "image": f"images/{image_name}",
            "fields": fields,
            "verified": True,
            "source": "微信群完整台账核对",
            "sourceGroup": record["sourceGroup"],
            "ledgerText": record["ledgerText"],
            "rawLedgerMessage": record["rawText"],
            "imageAnchor": anchor,
            "messageTime": None,
        }
        added += 1

    LABELS.parent.mkdir(parents=True, exist_ok=True)
    with LABELS.open("w", encoding="utf-8") as handle:
        for item in existing.values():
            handle.write(json.dumps(item, ensure_ascii=False) + "\n")
    verified = [item for item in existing.values() if item.get("verified") is True]
    train_count, val_count, test_count = rebuild_verified_splits(verified)
    print(
        f"verified labels={len(existing)}; newly group-verified={added}; "
        f"ledger records available={len(group_records)}; "
        f"train={train_count}, val={val_count}, test={test_count}"
    )


if __name__ == "__main__":
    main()
