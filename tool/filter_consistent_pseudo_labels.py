"""Keep pseudo labels whose crop is reasonably consistent with the current model."""

from __future__ import annotations

import json
from difflib import SequenceMatcher
from pathlib import Path


ROOT = Path(r"D:\ppt\airport_ledger")
REC = ROOT / "dataset" / "form_ocr" / "ppocr_rec"
PREDICTIONS = ROOT / "training" / "output" / "pseudo_train_e_predictions.txt"
OUTPUT = REC / "train_list_pseudo_consistent.txt"
REPORT = REC / "pseudo_consistency_report.json"
REPEAT = 8
MIN_SIMILARITY = 0.75


def normalize(text: str) -> str:
    return "".join(text.upper().split()).replace("。", ".")


def load_predictions() -> dict[str, str]:
    predictions: dict[str, str] = {}
    for line in PREDICTIONS.read_text(encoding="gb18030").splitlines():
        if not line.strip():
            continue
        parts = line.split("\t")
        predictions[Path(parts[0]).name] = parts[1] if len(parts) > 1 else ""
    return predictions


def main() -> None:
    predictions = load_predictions()
    base = (REC / "train_list_combined.txt").read_text(encoding="utf-8").splitlines()
    pseudo_unique: dict[str, str] = {}
    for line in (REC / "train_list_pseudo_combined.txt").read_text(
        encoding="utf-8"
    ).splitlines():
        if line.startswith("pseudo_train/"):
            path, label = line.split("\t", 1)
            pseudo_unique[Path(path).name] = label

    accepted: list[str] = []
    rejected: list[dict[str, object]] = []
    for name, label in sorted(pseudo_unique.items()):
        predicted = predictions.get(name, "")
        similarity = SequenceMatcher(
            None, normalize(label), normalize(predicted)
        ).ratio()
        if similarity >= MIN_SIMILARITY:
            accepted.append(f"pseudo_train/{name}\t{label}")
        else:
            rejected.append(
                {
                    "image": name,
                    "label": label,
                    "predicted": predicted,
                    "similarity": round(similarity, 4),
                }
            )

    combined = [line for line in base if line.strip()] + accepted * REPEAT
    OUTPUT.write_text("\n".join(combined) + "\n", encoding="utf-8")
    report = {
        "pseudo_unique_rows": len(pseudo_unique),
        "accepted_unique_rows": len(accepted),
        "rejected_unique_rows": len(rejected),
        "repeat": REPEAT,
        "combined_train_rows": len(combined),
        "minimum_similarity": MIN_SIMILARITY,
        "rejected": rejected,
    }
    REPORT.write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(json.dumps({k: v for k, v in report.items() if k != "rejected"}, ensure_ascii=False))


if __name__ == "__main__":
    main()
