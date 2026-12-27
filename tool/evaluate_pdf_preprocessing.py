"""Compare bundled PP-OCRv5 on a raw form photo and its rectified PDF page."""

from __future__ import annotations

import argparse
import json
import re
import time
from pathlib import Path

import cv2
import numpy as np
import onnxruntime as ort


ROOT = Path(__file__).resolve().parents[1]
MODELS = ROOT / "assets" / "models"


def imread_unicode(path: Path) -> np.ndarray:
    return cv2.imdecode(np.fromfile(str(path), dtype=np.uint8), cv2.IMREAD_COLOR)


class PpOcrV5:
    def __init__(self) -> None:
        options = ort.SessionOptions()
        options.intra_op_num_threads = 4
        self.det = ort.InferenceSession(
            str(MODELS / "pp_ocrv5_det_mobile.onnx"),
            sess_options=options,
            providers=["CPUExecutionProvider"],
        )
        self.rec = ort.InferenceSession(
            str(MODELS / "pp_ocrv5_rec_mobile.onnx"),
            sess_options=options,
            providers=["CPUExecutionProvider"],
        )
        self.chars = ["blank"] + (MODELS / "pp_ocrv5_dict.txt").read_text(
            encoding="utf-8"
        ).splitlines()

    @staticmethod
    def _detect_input(
        image: np.ndarray, max_side: int = 960
    ) -> tuple[np.ndarray, float, int, int]:
        height, width = image.shape[:2]
        scale = min(1.0, max_side / max(height, width))
        target_width = max(32, round(width * scale))
        target_height = max(32, round(height * scale))
        resized = cv2.resize(
            image,
            (target_width, target_height),
            interpolation=cv2.INTER_AREA if scale < 1 else cv2.INTER_CUBIC,
        )
        padded_width = ((target_width + 31) // 32) * 32
        padded_height = ((target_height + 31) // 32) * 32
        resized = cv2.copyMakeBorder(
            resized,
            0,
            padded_height - target_height,
            0,
            padded_width - target_width,
            cv2.BORDER_CONSTANT,
            value=(255, 255, 255),
        )
        rgb = cv2.cvtColor(resized, cv2.COLOR_BGR2RGB).astype(np.float32) / 255.0
        rgb -= np.array([0.485, 0.456, 0.406], dtype=np.float32)
        rgb /= np.array([0.229, 0.224, 0.225], dtype=np.float32)
        tensor = rgb.transpose(2, 0, 1)[None, ...]
        return tensor, scale, target_width, target_height

    @staticmethod
    def _boxes(probability: np.ndarray) -> list[np.ndarray]:
        mask = (probability >= 0.3).astype(np.uint8) * 255
        contours, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
        boxes: list[np.ndarray] = []
        for contour in contours:
            if cv2.contourArea(contour) < 8:
                continue
            rect = cv2.minAreaRect(contour)
            width, height = rect[1]
            if min(width, height) < 2:
                continue
            box = cv2.boxPoints(rect).astype(np.float32)
            boxes.append(box)
        boxes.sort(key=lambda box: (float(box[:, 1].min()), float(box[:, 0].min())))
        return boxes

    @staticmethod
    def _crop(image: np.ndarray, box: np.ndarray) -> np.ndarray:
        sums = box.sum(axis=1)
        diffs = np.diff(box, axis=1).reshape(-1)
        ordered = np.array(
            [
                box[np.argmin(sums)],
                box[np.argmin(diffs)],
                box[np.argmax(sums)],
                box[np.argmax(diffs)],
            ],
            dtype=np.float32,
        )
        width = int(
            max(
                np.linalg.norm(ordered[1] - ordered[0]),
                np.linalg.norm(ordered[2] - ordered[3]),
            )
        )
        height = int(
            max(
                np.linalg.norm(ordered[3] - ordered[0]),
                np.linalg.norm(ordered[2] - ordered[1]),
            )
        )
        width = max(width, 2)
        height = max(height, 2)
        target = np.array(
            [[0, 0], [width - 1, 0], [width - 1, height - 1], [0, height - 1]],
            dtype=np.float32,
        )
        transform = cv2.getPerspectiveTransform(ordered, target)
        crop = cv2.warpPerspective(image, transform, (width, height))
        if height / max(width, 1) >= 1.5:
            crop = cv2.rotate(crop, cv2.ROTATE_90_CLOCKWISE)
        return crop

    def _recognize_crop(self, crop: np.ndarray) -> tuple[str, float]:
        height = 48
        ratio = crop.shape[1] / max(crop.shape[0], 1)
        width = max(24, min(480, round(height * ratio)))
        resized = cv2.resize(crop, (width, height), interpolation=cv2.INTER_CUBIC)
        rgb = cv2.cvtColor(resized, cv2.COLOR_BGR2RGB).astype(np.float32) / 255.0
        rgb = (rgb - 0.5) / 0.5
        tensor = rgb.transpose(2, 0, 1)[None, ...]
        logits = self.rec.run(None, {self.rec.get_inputs()[0].name: tensor})[0][0]
        indexes = logits.argmax(axis=1).tolist()
        chars: list[str] = []
        confidence: list[float] = []
        previous = -1
        for step, index in enumerate(indexes):
            if index != 0 and index != previous:
                if index < len(self.chars):
                    chars.append(self.chars[index])
                row = logits[step]
                confidence.append(float(row[index] - row.max()))
            previous = index
        return "".join(chars), float(np.mean(confidence)) if confidence else 0.0

    def recognize(self, image: np.ndarray) -> dict[str, object]:
        started = time.perf_counter()
        tensor, scale, target_width, target_height = self._detect_input(image)
        output = self.det.run(None, {self.det.get_inputs()[0].name: tensor})[0]
        probability = np.asarray(output[0, 0])
        probability = cv2.resize(
            probability,
            (target_width, target_height),
            interpolation=cv2.INTER_LINEAR,
        )
        lines: list[dict[str, object]] = []
        for box in self._boxes(probability):
            original_box = box / scale
            crop = self._crop(image, original_box)
            text, confidence = self._recognize_crop(crop)
            if text.strip():
                lines.append(
                    {
                        "text": text,
                        "confidence": round(confidence, 3),
                        "x": round(float(original_box[:, 0].min()), 1),
                        "y": round(float(original_box[:, 1].min()), 1),
                    }
                )
        return {
            "durationMs": round((time.perf_counter() - started) * 1000),
            "lines": lines,
            "joined": " ".join(str(line["text"]) for line in lines),
        }


def normalize_candidates(result: dict[str, object]) -> dict[str, str]:
    text = str(result["joined"]).upper().replace(" ", "")
    flight = re.search(
        r"(CA|CZ|MU|FM|KN|HU|ZH|MF|SC|3U|9C|HO|BK|JD|PN|EU|G5|KY|AQ|TV|A6)\d{3,4}",
        text,
    )
    aircraft = re.search(r"B[—\-]?([A-Z0-9]{4})", text)
    gate = re.search(r"5\d{2}[AB]?", text)
    date = re.search(r"20\d{2}[.。](\d{1,2})[.。](\d{1,2})", text)
    return {
        "flightNo": flight.group(0) if flight else "",
        "aircraftNo": f"B-{aircraft.group(1)}" if aircraft else "",
        "gate": gate.group(0) if gate else "",
        "flightDate": (
            f"{date.group(0)[:4]}.{int(date.group(1))}.{int(date.group(2))}"
            if date
            else ""
        ),
    }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--raw", type=Path, required=True)
    parser.add_argument("--converted", type=Path, required=True)
    parser.add_argument("--rotate-raw", type=int, default=90)
    parser.add_argument("--output", type=Path, default=None)
    args = parser.parse_args()

    engine = PpOcrV5()
    raw = imread_unicode(args.raw)
    if args.rotate_raw == 90:
        raw = cv2.rotate(raw, cv2.ROTATE_90_COUNTERCLOCKWISE)
    elif args.rotate_raw == 180:
        raw = cv2.rotate(raw, cv2.ROTATE_180)
    elif args.rotate_raw == 270:
        raw = cv2.rotate(raw, cv2.ROTATE_90_CLOCKWISE)
    converted = imread_unicode(args.converted)
    raw_result = engine.recognize(raw)
    converted_result = engine.recognize(converted)
    report = {
        "raw": {
            **raw_result,
            "normalizedCandidates": normalize_candidates(raw_result),
        },
        "converted": {
            **converted_result,
            "normalizedCandidates": normalize_candidates(converted_result),
        },
    }
    rendered = json.dumps(report, ensure_ascii=False, indent=2)
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(rendered + "\n", encoding="utf-8")
    print(rendered)


if __name__ == "__main__":
    main()
