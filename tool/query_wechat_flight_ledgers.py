"""Query an already opened WeChat chat-history window by flight number.

This is the fast path for verification: instead of traversing every arrival
notice, search a known flight number and copy only the complete ledger.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import time
from pathlib import Path

import numpy as np
import win32clipboard
import win32gui
from PIL import ImageGrab
from pywinauto import keyboard, mouse
from rapidocr import RapidOCR

import collect_wechat_ledger as collector


def set_clipboard(text: str) -> None:
    win32clipboard.OpenClipboard()
    try:
        win32clipboard.EmptyClipboard()
        win32clipboard.SetClipboardText(text, win32clipboard.CF_UNICODETEXT)
    finally:
        win32clipboard.CloseClipboard()


def collect_query_results(
    engine: RapidOCR,
    handle: int,
    group: str,
    query: str,
) -> list[dict[str, object]]:
    left, top, right, bottom = win32gui.GetWindowRect(handle)
    # The search box is at the top of the compact history window.
    mouse.click(coords=(left + 250, top + 68))
    keyboard.send_keys("^a")
    set_clipboard(query)
    keyboard.send_keys("^v")
    time.sleep(1.5)

    # Move the result pane to the beginning of the query results.
    for _ in range(14):
        mouse.scroll(
            coords=(left + (right - left) // 2, top + 360),
            wheel_dist=30,
        )
        time.sleep(0.08)
    time.sleep(0.6)

    records: dict[str, dict[str, object]] = {}
    pages_without_new_records = 0
    for _page in range(12):
        collector.focus_window(handle)
        image = ImageGrab.grab(bbox=(left, top, right, bottom)).convert("RGB")
        crop = np.asarray(image.crop((10, 135, image.width, image.height)))
        before_count = len(records)
        result = engine(crop)
        items = collector.ordered_items(result)
        begin_pattern = re.compile(r"(?:20\d{2}年)?\d{1,2}月\d{1,2}日\d{4}时")
        starts = [
            index
            for index, (text, _x, _y) in enumerate(items)
            if begin_pattern.search(re.sub(r"\s+", "", text))
        ]
        for position, item_index in enumerate(starts):
            next_index = starts[position + 1] if position + 1 < len(starts) else len(items)
            nearby = re.sub(
                r"\s+",
                "",
                "".join(entry[0] for entry in items[item_index:next_index]),
            )
            if "撤岗" not in nearby or "航班号" not in nearby or "机号" not in nearby:
                continue
            text, x, y = items[item_index]
            if not begin_pattern.search(re.sub(r"\s+", "", text)):
                continue
            click_x = int(
                left
                + 10
                + min(max(x + 40, 40), image.width - 35)
            )
            click_y = int(top + 135 + y)
            collector.clear_clipboard()
            mouse.click(coords=(click_x, click_y))
            time.sleep(0.12)
            keyboard.send_keys("^a")
            time.sleep(0.05)
            keyboard.send_keys("^c")
            time.sleep(0.18)
            copied = collector.read_clipboard()
            if "接调度通知" not in copied:
                continue
            for record in collector.parse_page([copied]):
                record["sourceGroup"] = group
                record["verificationQuery"] = query
                records[collector.message_key(record)] = record

        if len(records) == before_count:
            pages_without_new_records += 1
        else:
            pages_without_new_records = 0
        if pages_without_new_records >= 3:
            break
        mouse.scroll(
            coords=(left + (right - left) // 2, top + 420),
            wheel_dist=-88,
        )
        time.sleep(0.7)
    return list(records.values())


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--group",
        choices=("低调人群", "不吵不闹不炫耀"),
        required=True,
    )
    parser.add_argument("--queries", required=True, help="逗号分隔的航班号")
    args = parser.parse_args()
    queries = [value.strip().upper() for value in args.queries.split(",") if value.strip()]
    handle = collector.find_search_window(args.group)
    collector.focus_window(handle)
    engine = RapidOCR()
    output = (
        Path(r"D:\ppt\airport_ledger\dataset\form_ocr\wechat_raw")
        / f"{'gaodiao' if args.group == '低调人群' else 'second'}_flight_queries.jsonl"
    )
    all_records: dict[str, dict[str, object]] = {}
    if output.exists():
        for line in output.read_text(encoding="utf-8").splitlines():
            try:
                item = json.loads(line)
            except json.JSONDecodeError:
                continue
            all_records[collector.message_key(item)] = item

    for query in queries:
        found = collect_query_results(engine, handle, args.group, query)
        for record in found:
            all_records[collector.message_key(record)] = record
        print(f"{query}: {len(found)} complete ledger message(s)", flush=True)

    with output.open("w", encoding="utf-8") as handle_out:
        for record in all_records.values():
            handle_out.write(json.dumps(record, ensure_ascii=False) + "\n")
    print(f"wrote {len(all_records)} records to {output}")


if __name__ == "__main__":
    main()
