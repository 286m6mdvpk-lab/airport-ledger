"""OCR-triage downloaded WeChat images for sign-form candidates.

This script only classifies images for subsequent review. It never marks a
row as a verified training label.
"""

from __future__ import annotations

import hashlib
import json
import logging
import re
from pathlib import Path

import cv2
import numpy as np
from rapidocr import RapidOCR


ROOT = Path(r"D:\ppt\airport_ledger")
RAW = ROOT / "dataset" / "form_ocr" / "wechat_raw"
OUTPUT = ROOT / "dataset" / "form_ocr" / "preliminary" / "wechat_image_triage.jsonl"
GROUPS = {
    "低调人群": RAW / "gaodiao_group_images",
    "不吵不闹不炫耀": RAW / "second_group_images",
}
KEYWORDS = (
    "登机口行李",
    "延伸服务",
    "签单",
    "航司名称",
    "航班日期",
    "航班号",
    "机号",
    "服务行李件数",
    "保障人员",
    "承运方",
    "安检",
    "地服代理",
)


logging.getLogger("RapidOCR").setLevel(logging.ERROR)


def read_image(path: Path) -> np.ndarray:
    data = np.fromfile(path, dtype=np.uint8)
    image = cv2.imdecode(data, cv2.IMREAD_COLOR)
    if image is None:
        raise RuntimeError(f"无法读取图片：{path}")
    height, width = image.shape[:2]
    scale = min(1.0, 1600.0 / max(height, width))
    if scale < 1.0:
        image = cv2.resize(
            image,
            (round(width * scale), round(height * scale)),
            interpolation=cv2.INTER_AREA,
        )
    return image


def ocr_text(engine: RapidOCR, image: np.ndarray) -> str:
    result = engine(image)
    return " ".join(str(text) for text in (getattr(result, "txts", None) or []))


def keyword_matches(text: str) -> list[str]:
    compact = re.sub(r"\s+", "", text.upper())
    return [keyword for keyword in KEYWORDS if keyword.upper() in compact]


def orientation_candidates(image: np.ndarray) -> list[tuple[str, np.ndarray]]:
    candidates = [("original", image)]
    height, width = image.shape[:2]
    if height > width:
        candidates.extend(
            [
                ("clockwise90", cv2.rotate(image, cv2.ROTATE_90_CLOCKWISE)),
                ("counterclockwise90", cv2.rotate(image, cv2.ROTATE_90_COUNTERCLOCKWISE)),
            ]
        )
    candidates.append(("rotated180", cv2.rotate(image, cv2.ROTATE_180)))
    return candidates


def main() -> None:
    engine = RapidOCR()
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    rows: list[dict[str, object]] = []
    seen_hashes: set[str] = set()

    for source_group, directory in GROUPS.items():
        for path in sorted(directory.glob("*.jpg")):
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            if digest in seen_hashes:
                rows.append(
                    {
                        "image": str(path),
                        "sourceGroup": source_group,
                        "sha256": digest,
                        "duplicate": True,
                        "isSignFormCandidate": False,
                    }
                )
                continue
            seen_hashes.add(digest)
            image = read_image(path)
            best_text = ""
            best_orientation = ""
            best_matches: list[str] = []
            for orientation, candidate in orientation_candidates(image):
                text = ocr_text(engine, candidate)
                matches = keyword_matches(text)
                if len(matches) > len(best_matches):
                    best_text = text
                    best_orientation = orientation
                    best_matches = matches
                if len(best_matches) >= 4:
                    break
            row = {
                "image": str(path),
                "sourceGroup": source_group,
                "sha256": digest,
                "duplicate": False,
                "orientation": best_orientation,
                "matchedKeywords": best_matches,
                "isSignFormCandidate": len(best_matches) >= 2,
                "ocrText": best_text,
            }
            rows.append(row)
            print(
                f"{path.name}: group={source_group} "
                f"candidate={row['isSignFormCandidate']} "
                f"matches={len(best_matches)} orientation={best_orientation}",
                flush=True,
            )

    with OUTPUT.open("w", encoding="utf-8") as handle:
        for row in rows:
            handle.write(json.dumps(row, ensure_ascii=False) + "\n")
    candidates = sum(1 for row in rows if row.get("isSignFormCandidate"))
    print(f"wrote {len(rows)} rows; sign-form candidates={candidates} to {OUTPUT}")


if __name__ == "__main__":
    main()
