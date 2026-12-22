"""Perspective-correct a fixed-layout boarding-gate form and crop field cells."""

from __future__ import annotations

import json
from pathlib import Path

import cv2
import numpy as np


ROOT = Path(__file__).resolve().parents[1]
DATASET = ROOT / "dataset" / "form_ocr"
IMAGES = DATASET / "images"
CELLS = DATASET / "cells"
LABELS = DATASET / "labels" / "labels.jsonl"
CELLS.mkdir(parents=True, exist_ok=True)


def imread_unicode(path: Path) -> np.ndarray | None:
    data = np.fromfile(str(path), dtype=np.uint8)
    if data.size == 0:
        return None
    return cv2.imdecode(data, cv2.IMREAD_COLOR)


def imwrite_unicode(path: Path, image: np.ndarray) -> None:
    success, encoded = cv2.imencode(".jpg", image)
    if success:
        encoded.tofile(str(path))


def four_point_transform(image: np.ndarray, points: np.ndarray) -> np.ndarray:
    rect = np.zeros((4, 2), dtype="float32")
    sums = points.sum(axis=1)
    diffs = np.diff(points, axis=1)
    rect[0] = points[np.argmin(sums)]
    rect[2] = points[np.argmax(sums)]
    rect[1] = points[np.argmin(diffs)]
    rect[3] = points[np.argmax(diffs)]
    width = int(max(np.linalg.norm(rect[1] - rect[0]), np.linalg.norm(rect[2] - rect[3])))
    height = int(max(np.linalg.norm(rect[3] - rect[0]), np.linalg.norm(rect[2] - rect[1])))
    width = max(width, 300)
    height = max(height, 200)
    target = np.array(
        [[0, 0], [width - 1, 0], [width - 1, height - 1], [0, height - 1]],
        dtype="float32",
    )
    matrix = cv2.getPerspectiveTransform(rect, target)
    return cv2.warpPerspective(image, matrix, (width, height))


def locate_table(image: np.ndarray) -> np.ndarray | None:
    gray = cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
    blurred = cv2.GaussianBlur(gray, (5, 5), 0)
    edges = cv2.Canny(blurred, 45, 130)
    edges = cv2.morphologyEx(
        edges,
        cv2.MORPH_CLOSE,
        np.ones((5, 5), np.uint8),
        iterations=2,
    )
    contours, _ = cv2.findContours(edges, cv2.RETR_LIST, cv2.CHAIN_APPROX_SIMPLE)
    image_area = image.shape[0] * image.shape[1]
    best: np.ndarray | None = None
    best_area = 0.0
    for contour in contours:
        perimeter = cv2.arcLength(contour, True)
        approx = cv2.approxPolyDP(contour, 0.025 * perimeter, True)
        if len(approx) != 4:
            continue
        area = cv2.contourArea(approx)
        if area < image_area * 0.18 or area > image_area * 0.9:
            continue
        if area > best_area:
            best = approx.reshape(4, 2)
            best_area = area
    return best


FIELDS = {
    # The handwritten top-row cells end well above the first signature row.
    # Tight boxes prevent adjacent cells and signature strokes from becoming
    # recognition-label noise.
    "flightNo": (0.35, 0.185, 0.515, 0.315),
    "aircraftNo": (0.505, 0.185, 0.665, 0.315),
    "gate": (0.655, 0.185, 0.785, 0.315),
    "baggageCount": (0.775, 0.185, 0.895, 0.315),
    "staffCount": (0.885, 0.185, 1.00, 0.315),
    "flightDate": (0.225, 0.185, 0.365, 0.315),
    "airline": (0.00, 0.185, 0.235, 0.315),
    "securityStaff": (0.22, 0.42, 0.47, 0.78),
    "groundStaff": (0.47, 0.42, 0.70, 0.78),
    "carrierRep": (0.22, 0.78, 0.62, 1.00),
    "remark": (0.75, 0.78, 1.00, 1.00),
}


def main() -> None:
    verified: dict[str, dict[str, object]] = {}
    if LABELS.exists():
        for line in LABELS.read_text(encoding="utf-8").splitlines():
            try:
                item = json.loads(line)
            except json.JSONDecodeError:
                continue
            if item.get("verified") is True:
                verified[Path(item["image"]).name] = item["fields"]

    total = 0
    for image_path in sorted(IMAGES.glob("*.jpg")):
        image = imread_unicode(image_path)
        if image is None:
            continue
        corners = locate_table(image)
        if corners is None:
            height, width = image.shape[:2]
            corners = np.array(
                [[0, 0], [width - 1, 0], [width - 1, height - 1], [0, height - 1]],
                dtype="float32",
            )
        table = four_point_transform(image, corners)
        table = cv2.resize(table, (1200, 800), interpolation=cv2.INTER_CUBIC)
        destination = CELLS / image_path.stem
        destination.mkdir(parents=True, exist_ok=True)
        imwrite_unicode(destination / "table.jpg", table)
        label_fields = verified.get(image_path.name)
        for field, (x1, y1, x2, y2) in FIELDS.items():
            crop = table[
                int(y1 * 800) : int(y2 * 800),
                int(x1 * 1200) : int(x2 * 1200),
            ]
            imwrite_unicode(destination / f"{field}.jpg", crop)
            if label_fields is not None:
                value = label_fields.get(field, "")
                if isinstance(value, list):
                    value = "、".join(str(v) for v in value)
                (destination / f"{field}.txt").write_text(
                    "" if value is None else str(value),
                    encoding="utf-8",
                )
        total += 1
        print(f"cropped {total:02d}: {image_path.name}", flush=True)
    print(f"processed {total} images into {CELLS}")


if __name__ == "__main__":
    main()
