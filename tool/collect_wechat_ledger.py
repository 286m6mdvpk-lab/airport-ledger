"""Read the visible WeChat chat-record search window in read-only mode.

The script uses the already logged-in WeChat UI, captures the visible result pane,
runs local OCR, scrolls the native search results and writes a reviewable JSONL
dataset. It never opens or decrypts WeChat databases.
"""

from __future__ import annotations

import json
import logging
import re
import time
import hashlib
import argparse
from pathlib import Path

import numpy as np
import win32clipboard
import win32con
import win32gui
from PIL import ImageGrab
from pywinauto import keyboard, mouse
from rapidocr import RapidOCR


logging.getLogger("RapidOCR").setLevel(logging.ERROR)


def find_search_window(group: str) -> int:
    found: list[int] = []

    def callback(handle: int, _: object) -> None:
        if not win32gui.IsWindowVisible(handle):
            return
        title = win32gui.GetWindowText(handle)
        if (
            title == "搜索聊天记录"
            or (group in title and "聊天记录" in title)
        ):
            found.append(handle)

    win32gui.EnumWindows(callback, None)
    if not found:
        raise RuntimeError("未找到“搜索聊天记录”窗口")
    return found[0]


def focus_window(handle: int) -> None:
    # Keep the narrow search pane above browser/editor windows so screenshots
    # always capture the requested result list rather than an occluding app.
    win32gui.SetWindowPos(
        handle,
        win32con.HWND_TOPMOST,
        0,
        0,
        0,
        0,
        win32con.SWP_NOMOVE | win32con.SWP_NOSIZE,
    )
    win32gui.ShowWindow(handle, 9)
    try:
        win32gui.SetForegroundWindow(handle)
    except Exception:
        pass
    time.sleep(0.3)


def ordered_items(result: object) -> list[tuple[str, float, float]]:
    boxes = getattr(result, "boxes", None)
    texts = getattr(result, "txts", None)
    scores = getattr(result, "scores", None)
    if boxes is None or texts is None:
        return []
    rows: list[tuple[float, float, str, float]] = []
    for index, text in enumerate(texts):
        if scores is not None and float(scores[index]) < 0.32:
            continue
        box = boxes[index]
        ys = [float(point[1]) for point in box]
        xs = [float(point[0]) for point in box]
        rows.append((sum(ys) / len(ys), min(xs), str(text), sum(xs) / len(xs)))
    rows.sort(key=lambda row: (round(row[0] / 7), row[1]))
    return [(row[2], row[3], row[0]) for row in rows]


def read_clipboard() -> str:
    try:
        win32clipboard.OpenClipboard()
        try:
            return win32clipboard.GetClipboardData(win32clipboard.CF_UNICODETEXT)
        finally:
            win32clipboard.CloseClipboard()
    except Exception:
        return ""


def clear_clipboard() -> None:
    try:
        win32clipboard.OpenClipboard()
        try:
            win32clipboard.EmptyClipboard()
        finally:
            win32clipboard.CloseClipboard()
    except Exception:
        pass


def parse_page(lines: list[str]) -> list[dict[str, object]]:
    starts: list[int] = []
    begin_pattern = re.compile(r"(?:20\d{2}年)?\d{1,2}月\d{1,2}日\d{4}时")
    for index, line in enumerate(lines):
        compact = re.sub(r"\s+", "", line)
        if begin_pattern.search(compact) and "接调度通知" in "".join(lines[index : index + 2]):
            starts.append(index)

    records: list[dict[str, object]] = []
    for position, start in enumerate(starts):
        end = starts[position + 1] if position + 1 < len(starts) else len(lines)
        compact = re.sub(r"\s+", "", "".join(lines[start:end]))
        body_match = re.search(
            r"((?:20\d{2}年)?\d{1,2}月\d{1,2}日\d{4}时接调度通知.*?撤岗。?)(.*)",
            compact,
        )
        if not body_match:
            continue
        body = body_match.group(1).replace("定位到聊天位置", "").replace("预览", "")
        if not re.match(r"20\d{2}年", body):
            body = f"2026年{body}"
        tail = body_match.group(2)
        inspector = re.search(r"检查人[:：]([\u4e00-\u9fff、·]{2,20}?)(?=航班号)", tail)
        flight = re.search(r"航班号[:：]([A-Z0-9]{4,8})", tail.upper())
        aircraft = re.search(r"机号[:：](B[-—]?[A-Z0-9]{4,6})", tail.upper())
        carrier = re.search(r"承运方[:：]([\u4e00-\u9fff·]{2,8})", tail)
        service = re.search(r"服务方[:：]([\u4e00-\u9fff·]{2,10})", tail)
        if not flight or not aircraft:
            continue
        records.append(
            {
                "ledgerText": body,
                "inspector": inspector.group(1) if inspector else "",
                "flightNo": flight.group(1),
                "aircraftNo": aircraft.group(1).replace("—", "-"),
                "carrierRep": carrier.group(1) if carrier else "",
                "groundStaff": service.group(1) if service else "",
                "rawText": compact,
            }
        )
    return records


def message_key(record: dict[str, object]) -> str:
    text = re.sub(r"\W+", "", str(record["ledgerText"]))
    return f"{record['flightNo']}|{record['aircraftNo']}|{text[:90]}"


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--group",
        choices=("低调人群", "不吵不闹不炫耀"),
        default="低调人群",
    )
    parser.add_argument(
        "--keep-position",
        action="store_true",
        help="从当前界面位置继续，并合并该群上次保存的记录。",
    )
    parser.add_argument("--max-pages", type=int, default=220)
    parser.add_argument(
        "--wheel-step",
        type=int,
        default=-88,
        help="每次向下滚动使用的滚轮步数；默认保留重叠地快速浏览结果。",
    )
    args = parser.parse_args()
    output = Path(
        r"D:\ppt\airport_ledger\dataset\form_ocr\wechat_raw"
    )
    pages = output / ("pages" if args.group == "低调人群" else "pages-second-group")
    pages.mkdir(parents=True, exist_ok=True)
    handle = find_search_window(args.group)
    left, top, right, bottom = win32gui.GetWindowRect(handle)
    # Current WeChat builds use the same compact result pane for both groups;
    # the title contains the group name instead of changing pane geometry.
    content_left = 10
    content_top = 135
    click_center_x = (right - left) // 2
    focus_window(handle)
    if not args.keep_position:
        # Force the native result list to the top before collecting pages.
        for _ in range(28):
            mouse.scroll(coords=(left + click_center_x, top + 410), wheel_dist=30)
            time.sleep(0.1)
        time.sleep(1.5)

    engine = RapidOCR()
    output_file = output / (
        "gaodiao_group_messages.jsonl"
        if args.group == "低调人群"
        else "second_group_messages.jsonl"
    )
    records: dict[str, dict[str, object]] = {}
    if args.keep_position and output_file.exists():
        for line in output_file.read_text(encoding="utf-8").splitlines():
            try:
                item = json.loads(line)
            except json.JSONDecodeError:
                continue
            records[message_key(item)] = item
    if args.keep_position:
        # Recover any complete messages captured just before an interrupted
        # run. Clipboard copies remain the preferred source; this is a safe
        # page-OCR fallback and never changes train/test verification flags.
        for page_json in sorted(pages.glob("page-*.json")):
            try:
                page_data = json.loads(page_json.read_text(encoding="utf-8"))
            except json.JSONDecodeError:
                continue
            for item in parse_page(list(page_data.get("lines", []))):
                item["sourceGroup"] = args.group
                records.setdefault(message_key(item), item)
    existing_numbers = [
        int(match.group(1))
        for path in pages.glob("page-*.png")
        if (match := re.fullmatch(r"page-(\d+)\.png", path.name))
    ]
    start_page = (max(existing_numbers) + 1) if args.keep_position and existing_numbers else 0
    unchanged_images = 0
    previous_image_hash = ""
    for loop_index in range(args.max_pages):
        page_index = start_page + loop_index
        focus_window(handle)
        image = ImageGrab.grab(bbox=(left, top, right, bottom)).convert("RGB")
        image.save(pages / f"page-{page_index:03d}.png")
        crop_box = (content_left, content_top, image.width, image.height)
        crop = np.asarray(image.crop(crop_box))
        image_hash = hashlib.md5(crop.tobytes()).hexdigest()
        result = engine(crop)
        items = ordered_items(result)
        lines = [item[0] for item in items]
        (pages / f"page-{page_index:03d}.json").write_text(
            json.dumps({"lines": lines}, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        # Click each visible message start and copy the complete native message.
        page_records: list[dict[str, object]] = []
        begin_pattern = re.compile(r"(?:20\d{2}年)?\d{1,2}月\d{1,2}日\d{4}时")
        message_starts = [
            index
            for index, (text, _x, _y) in enumerate(items)
            if begin_pattern.search(re.sub(r"\s+", "", text))
        ]
        for position, item_index in enumerate(message_starts):
            next_index = (
                message_starts[position + 1]
                if position + 1 < len(message_starts)
                else len(items)
            )
            nearby = re.sub(
                r"\s+",
                "",
                "".join(entry[0] for entry in items[item_index:next_index]),
            )
            # Arrival-only notices cannot become form labels. Skipping their
            # clicks avoids repeatedly moving the native result list.
            if "撤岗" not in nearby or "航班号" not in nearby or "机号" not in nearby:
                continue
            text, x, y = items[item_index]
            compact = re.sub(r"\s+", "", text)
            if not begin_pattern.search(compact):
                continue
            click_x = int(
                left
                + content_left
                + min(max(x + 40, 40), image.width - content_left - 25)
            )
            click_y = int(top + content_top + y)
            clear_clipboard()
            mouse.click(coords=(click_x, click_y))
            time.sleep(0.12)
            keyboard.send_keys("^a")
            time.sleep(0.05)
            keyboard.send_keys("^c")
            time.sleep(0.18)
            copied = read_clipboard()
            if "接调度通知" not in copied:
                continue
            page_records.extend(parse_page([copied]))
        for record in page_records:
            key = message_key(record)
            if key not in records:
                record["sourceHandle"] = str(handle)
                record["sourceGroup"] = args.group
                records[key] = record
        if image_hash == previous_image_hash:
            unchanged_images += 1
        else:
            unchanged_images = 0
        previous_image_hash = image_hash
        print(
            f"page {page_index:02d}: visible={len(page_records)} total={len(records)}",
            flush=True,
        )
        if unchanged_images >= 3:
            break
        mouse.scroll(
            coords=(left + click_center_x, top + 430),
            wheel_dist=args.wheel_step,
        )
        time.sleep(0.8)

    with output_file.open("w", encoding="utf-8") as handle_out:
        for record in records.values():
            handle_out.write(json.dumps(record, ensure_ascii=False) + "\n")
    print(f"wrote {len(records)} unique records to {output_file}")


if __name__ == "__main__":
    main()
