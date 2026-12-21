"""Collect distinct image messages from the visible WeChat group chat.

The collector scrolls the already opened group chat, detects large image
thumbnails, opens each thumbnail, and saves it through WeChat's native Save
dialog. It never accesses or decrypts WeChat databases.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import time
from pathlib import Path

import cv2
import numpy as np
import win32con
import win32gui
from PIL import ImageGrab
from pywinauto import keyboard, mouse


ROOT = Path(r"D:\ppt\airport_ledger")
WECHAT_RAW = ROOT / "dataset" / "form_ocr" / "wechat_raw"


def visible_windows() -> list[int]:
    handles: list[int] = []

    def callback(handle: int, _: object) -> None:
        if win32gui.IsWindowVisible(handle):
            handles.append(handle)

    win32gui.EnumWindows(callback, None)
    return handles


def find_main_window() -> int:
    candidates: list[int] = []
    for handle in visible_windows():
        if win32gui.GetWindowText(handle) != "微信":
            continue
        left, top, right, bottom = win32gui.GetWindowRect(handle)
        if right - left >= 900 and bottom - top >= 600:
            candidates.append(handle)
    if not candidates:
        raise RuntimeError("未找到已打开的微信主窗口")
    return candidates[0]


def viewer_windows() -> list[int]:
    found: list[int] = []
    for handle in visible_windows():
        if "图片和视频" not in win32gui.GetWindowText(handle):
            continue
        left, top, right, bottom = win32gui.GetWindowRect(handle)
        if right - left >= 500 and bottom - top >= 500:
            found.append(handle)
    return found


def focus_window(handle: int) -> None:
    win32gui.ShowWindow(handle, 9)
    try:
        win32gui.SetForegroundWindow(handle)
    except Exception:
        pass
    time.sleep(0.3)


def close_viewers() -> None:
    for handle in viewer_windows():
        win32gui.PostMessage(handle, win32con.WM_CLOSE, 0, 0)
    deadline = time.monotonic() + 3
    while viewer_windows() and time.monotonic() < deadline:
        time.sleep(0.1)


def wait_for_viewer(timeout: float = 4.0) -> int:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        viewers = viewer_windows()
        if viewers:
            return viewers[0]
        time.sleep(0.1)
    raise TimeoutError("点击图片后未打开微信图片窗口")


def wait_for_save_dialog(timeout: float = 5.0) -> int:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        for handle in visible_windows():
            if win32gui.GetClassName(handle) != "#32770":
                continue
            title = win32gui.GetWindowText(handle)
            if "保存" in title or "另存" in title:
                return handle
        time.sleep(0.1)
    raise TimeoutError("微信图片下载未打开系统保存窗口")


def child_controls(handle: int) -> list[tuple[int, int, str, str]]:
    rows: list[tuple[int, int, str, str]] = []

    def callback(child: int, _: object) -> None:
        rows.append(
            (
                child,
                win32gui.GetDlgCtrlID(child),
                win32gui.GetClassName(child),
                win32gui.GetWindowText(child),
            )
        )

    win32gui.EnumChildWindows(handle, callback, None)
    return rows


def save_dialog_to(dialog: int, target: Path) -> None:
    controls = child_controls(dialog)
    edits = [
        handle
        for handle, control_id, class_name, _text in controls
        if class_name == "Edit" and control_id == 1001
    ]
    buttons = [
        handle
        for handle, control_id, class_name, _text in controls
        if class_name == "Button" and control_id == 1
    ]
    if not edits or not buttons:
        raise RuntimeError("系统保存窗口缺少文件名输入框或保存按钮")

    win32gui.SendMessage(edits[0], win32con.WM_SETTEXT, 0, str(target))
    time.sleep(0.12)
    win32gui.SendMessage(buttons[0], win32con.BM_CLICK, 0, 0)

    deadline = time.monotonic() + 8.0
    while time.monotonic() < deadline:
        if target.exists() and target.stat().st_size > 0:
            return
        time.sleep(0.1)
    raise TimeoutError(f"图片下载超时：{target}")


def chat_crop(handle: int) -> tuple[int, int, int, int]:
    left, top, right, _bottom = win32gui.GetWindowRect(handle)
    # Exclude the left navigation/session list. Images sent by the current
    # account sit on the right side of the chat and must be included too.
    return left + 310, top + 40, right - 12, top + 770


def chat_screenshot(handle: int) -> np.ndarray:
    image = ImageGrab.grab(bbox=chat_crop(handle)).convert("RGB")
    return np.asarray(image)


def rectangles_inside(
    rectangle: tuple[int, int, int, int],
    parent: tuple[int, int, int, int],
) -> bool:
    left, top, right, bottom = rectangle
    parent_left, parent_top, parent_right, parent_bottom = parent
    return (
        parent_left - 2 <= left
        and parent_top - 2 <= top
        and right <= parent_right + 2
        and bottom <= parent_bottom + 2
    )


def detect_image_boxes(
    screenshot: np.ndarray,
    excluded: list[tuple[int, int, int, int]],
) -> list[tuple[int, int, int, int]]:
    gray = cv2.cvtColor(screenshot, cv2.COLOR_RGB2GRAY)
    # Image thumbnails are large bright regions. Text bubbles remain thin,
    # while avatars are filtered by the minimum rectangle size.
    bright = (gray > 58).astype(np.uint8) * 255
    kernel = cv2.getStructuringElement(cv2.MORPH_RECT, (11, 11))
    merged = cv2.morphologyEx(bright, cv2.MORPH_CLOSE, kernel)
    merged = cv2.morphologyEx(
        merged,
        cv2.MORPH_OPEN,
        cv2.getStructuringElement(cv2.MORPH_RECT, (5, 5)),
    )
    contours, _ = cv2.findContours(merged, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    boxes: list[tuple[int, int, int, int]] = []
    height, width = screenshot.shape[:2]
    for contour in contours:
        x, y, box_width, box_height = cv2.boundingRect(contour)
        area = box_width * box_height
        if box_width < 95 or box_height < 75 or area < 9000:
            continue
        if box_width > width * 0.92 or box_height > height * 0.9:
            continue
        ratio = box_width / max(box_height, 1)
        if ratio < 0.35 or ratio > 2.8:
            continue
        rectangle = (x, y, x + box_width, y + box_height)
        if any(rectangles_inside(rectangle, item) for item in excluded):
            continue
        boxes.append(rectangle)
    boxes.sort(key=lambda item: (item[1], item[0]))
    return boxes


def visual_fingerprint(
    screenshot: np.ndarray,
    box: tuple[int, int, int, int],
) -> np.ndarray:
    left, top, right, bottom = box
    crop = screenshot[top:bottom, left:right]
    gray = cv2.cvtColor(crop, cv2.COLOR_RGB2GRAY)
    resized = cv2.resize(gray, (32, 32), interpolation=cv2.INTER_AREA)
    return resized.astype(np.float32)


def is_visual_duplicate(
    fingerprint: np.ndarray,
    seen: list[np.ndarray],
) -> bool:
    # A thumbnail remains almost unchanged while it scrolls a few pixels.
    # Distinct photos keep a larger mean difference even with the same table.
    return any(
        float(np.mean(np.abs(fingerprint - previous))) < 2.0
        for previous in seen
    )


def file_hash(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--source-group",
        choices=("低调人群", "不吵不闹不炫耀"),
        required=True,
    )
    parser.add_argument("--output", type=Path)
    parser.add_argument("--max-images", type=int, default=200)
    parser.add_argument("--max-scrolls", type=int, default=240)
    parser.add_argument("--scroll-step", type=int, default=-10)
    parser.add_argument(
        "--page-keys",
        action="store_true",
        help="使用 PageUp/PageDown 翻页；适合快速浏览很长的群聊时间线。",
    )
    parser.add_argument(
        "--home-keys",
        action="store_true",
        help="用 Ctrl+Home 跳到当前已加载历史的上端，并触发微信加载更早消息。",
    )
    args = parser.parse_args()
    output = args.output or (
        WECHAT_RAW
        / (
            "gaodiao_group_images"
            if args.source_group == "低调人群"
            else "second_group_images"
        )
    )
    output.mkdir(parents=True, exist_ok=True)
    duplicate_dir = output / "duplicate_messages"
    duplicate_dir.mkdir(exist_ok=True)

    close_viewers()
    main_window = find_main_window()
    focus_window(main_window)

    existing_hashes = {
        file_hash(path): path
        for path in output.glob("*.jpg")
        if path.is_file()
    }
    sequence = len(list(output.glob("chat_*.jpg"))) + 1
    manifest = output / "manifest.jsonl"
    seen_visual_fingerprints: list[np.ndarray] = []
    scraped = 0
    unchanged_scrolls = 0
    previous_scroll_hash = ""

    for cycle in range(args.max_scrolls):
        focus_window(main_window)
        crop_rect = chat_crop(main_window)
        screenshot = chat_screenshot(main_window)
        boxes = detect_image_boxes(screenshot, excluded=[])
        print(f"cycle {cycle:03d}: detected={len(boxes)}", flush=True)

        for box in boxes:
            if scraped >= args.max_images:
                break
            fingerprint = visual_fingerprint(screenshot, box)
            if is_visual_duplicate(fingerprint, seen_visual_fingerprints):
                continue
            seen_visual_fingerprints.append(fingerprint)
            left, top, right, bottom = crop_rect
            click_x = left + (box[0] + box[2]) // 2
            click_y = top + (box[1] + box[3]) // 2
            mouse.click(coords=(click_x, click_y))
            try:
                viewer = wait_for_viewer()
            except TimeoutError:
                continue
            time.sleep(0.35)
            viewer_left, viewer_top, _viewer_right, _viewer_bottom = (
                win32gui.GetWindowRect(viewer)
            )
            temporary = output / f"download_{sequence:03d}.tmp.jpg"
            try:
                # The centered viewer toolbar keeps the download icon at the
                # same screen X even when the viewer width follows portrait
                # or landscape images.
                mouse.click(coords=(1066, viewer_top + 18))
                dialog = wait_for_save_dialog()
                save_dialog_to(dialog, temporary)
                digest = file_hash(temporary)
                if digest in existing_hashes:
                    duplicate_name = f"duplicate_{int(time.time() * 1000)}_{sequence:03d}.jpg"
                    temporary.replace(duplicate_dir / duplicate_name)
                    print(
                        f"{sequence:03d} duplicate of {existing_hashes[digest].name}",
                        flush=True,
                    )
                else:
                    target = output / f"chat_{sequence:03d}.jpg"
                    temporary.replace(target)
                    existing_hashes[digest] = target
                    with manifest.open("a", encoding="utf-8") as handle:
                        handle.write(
                            json.dumps(
                                {
                                    "image": target.name,
                                    "sha256": digest,
                                    "sourceGroup": args.source_group,
                                    "cycle": cycle,
                                    "box": list(box),
                                },
                                ensure_ascii=False,
                            )
                            + "\n"
                        )
                    sequence += 1
                    scraped += 1
                    print(
                        f"{target.name} captured; unique={len(existing_hashes)}",
                        flush=True,
                    )
            except (TimeoutError, RuntimeError) as error:
                print(
                    f"{sequence:03d} skipped ({type(error).__name__}: {error})",
                    flush=True,
                )
            finally:
                close_viewers()
                focus_window(main_window)

        if scraped >= args.max_images:
            break

        scroll_left, scroll_top, scroll_right, scroll_bottom = chat_crop(main_window)
        if args.home_keys:
            main_left, main_top, _main_right, _main_bottom = win32gui.GetWindowRect(
                main_window
            )
            # Hovering/scroll gives the message list keyboard focus without
            # clicking a message bubble, which may be a document or mini app.
            mouse.scroll(
                coords=(main_left + 650, main_top + 630),
                wheel_dist=1,
            )
            time.sleep(0.15)
            keyboard.send_keys("^{HOME}")
        elif args.page_keys:
            keyboard.send_keys("{PGUP}" if args.scroll_step > 0 else "{PGDN}")
        else:
            mouse.scroll(
                coords=(
                    (scroll_left + scroll_right) // 2,
                    (scroll_top + scroll_bottom) // 2,
                ),
                wheel_dist=args.scroll_step,
            )
        time.sleep(1.0)
        next_image = chat_screenshot(main_window)
        next_hash = hashlib.sha256(next_image.tobytes()).hexdigest()
        if next_hash == previous_scroll_hash:
            unchanged_scrolls += 1
        else:
            unchanged_scrolls = 0
        previous_scroll_hash = next_hash
        if unchanged_scrolls >= 4:
            print("群聊已连续多屏无变化，停止。", flush=True)
            break


if __name__ == "__main__":
    main()
