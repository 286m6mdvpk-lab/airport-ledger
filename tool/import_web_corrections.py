"""Import administrator-approved web correction batches into verified OCR data.

Only corrections approved by an administrator are present in a generated
training batch. The script never writes unapproved or pending samples.
"""

from __future__ import annotations

import json
import shutil
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DATASET = ROOT / "dataset" / "form_ocr"
IMAGES = DATASET / "images"
LABELS = DATASET / "labels" / "labels.jsonl"
BATCHES = ROOT / "server" / "data" / "training_batches"
IMPORTED = DATASET / "labels" / "imported_web_corrections.json"


def load_imported() -> set[str]:
    if not IMPORTED.exists():
        return set()
    try:
        return set(json.loads(IMPORTED.read_text(encoding="utf-8")))
    except (json.JSONDecodeError, TypeError):
        return set()


def main() -> None:
    IMPORTED.parent.mkdir(parents=True, exist_ok=True)
    IMAGES.mkdir(parents=True, exist_ok=True)
    imported = load_imported()
    added = 0
    skipped = 0

    records: list[dict[str, object]] = []
    for batch in sorted(BATCHES.glob("batch_*")):
        manifest = batch / "corrections.jsonl"
        if not manifest.exists():
            continue
        for line in manifest.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            row = json.loads(line)
            sample_id = str(row.get("id") or "").strip()
            photo_path = Path(str(row.get("photoPath") or ""))
            fields = row.get("corrected")
            if not sample_id or not photo_path.exists() or not isinstance(fields, dict):
                skipped += 1
                continue
            if sample_id in imported:
                skipped += 1
                continue
            target_name = f"web_correction_{sample_id}.jpg"
            target = IMAGES / target_name
            shutil.copy2(photo_path, target)
            normalized_fields = {
                "airline": str(fields.get("airline") or "").strip(),
                "flightDate": str(fields.get("flightDate") or "").strip(),
                "flightNo": str(fields.get("flightNo") or "").strip().upper(),
                "aircraftNo": str(fields.get("aircraftNo") or "").strip().upper(),
                "gate": str(fields.get("gate") or "").strip().upper(),
                "baggageCount": fields.get("baggageCount"),
                "staffCount": fields.get("staffCount"),
                "securityStaff": list(fields.get("securityStaff") or []),
                "groundStaff": str(fields.get("groundStaff") or "").strip(),
                "carrierRep": str(fields.get("carrierRep") or "").strip(),
                "remark": str(fields.get("remark") or "").strip(),
            }
            records.append(
                {
                    "image": f"images/{target_name}",
                    "fields": normalized_fields,
                    "verified": True,
                    "source": "网页版管理员审核通过的现场修正",
                    "sourceGroup": "网页版",
                    "sampleId": sample_id,
                    "changedFields": row.get("changedFields") or [],
                    "operator": row.get("operator") or "",
                }
            )
            imported.add(sample_id)
            added += 1

    if records:
        with LABELS.open("a", encoding="utf-8") as handle:
            for record in records:
                handle.write(json.dumps(record, ensure_ascii=False) + "\n")
    IMPORTED.write_text(
        json.dumps(sorted(imported), ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(json.dumps({"added": added, "skipped": skipped}, ensure_ascii=False))


if __name__ == "__main__":
    main()
