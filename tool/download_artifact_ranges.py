"""Download a GitHub Actions artifact using parallel HTTP range requests."""

from __future__ import annotations

import argparse
import os
import threading
from pathlib import Path

import requests


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("url")
    parser.add_argument("output", type=Path)
    parser.add_argument("--size", type=int, required=True)
    parser.add_argument("--workers", type=int, default=6)
    args = parser.parse_args()

    token = os.environ.get("GH_TOKEN", "")
    if not token:
        raise SystemExit("GH_TOKEN is required")

    args.output.parent.mkdir(parents=True, exist_ok=True)
    part_dir = args.output.parent / f"{args.output.name}.parts"
    part_dir.mkdir(parents=True, exist_ok=True)
    ranges: list[tuple[int, int, Path]] = []
    chunk = (args.size + args.workers - 1) // args.workers
    for index in range(args.workers):
        start = index * chunk
        if start >= args.size:
            break
        end = min(args.size - 1, start + chunk - 1)
        ranges.append((start, end, part_dir / f"part-{index:02d}"))

    errors: list[str] = []
    completed: dict[int, int] = {}

    def download(index: int, start: int, end: int, target: Path) -> None:
        headers = {
            "Authorization": f"Bearer {token}",
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "airport-ledger-artifact-downloader",
            "Range": f"bytes={start}-{end}",
        }
        try:
            with requests.get(
                args.url,
                headers=headers,
                stream=True,
                timeout=(20, 180),
                allow_redirects=True,
            ) as response:
                if response.status_code != 206:
                    errors.append(f"part {index}: HTTP {response.status_code}")
                    return
                written = 0
                with target.open("wb") as handle:
                    for block in response.iter_content(256 * 1024):
                        if block:
                            handle.write(block)
                            written += len(block)
                            completed[index] = written
                expected = end - start + 1
                if written != expected:
                    errors.append(f"part {index}: {written}/{expected} bytes")
        except Exception as error:  # noqa: BLE001
            errors.append(f"part {index}: {error}")

    threads: list[threading.Thread] = []
    for index, (start, end, target) in enumerate(ranges):
        thread = threading.Thread(
            target=download,
            args=(index, start, end, target),
            daemon=True,
        )
        thread.start()
        threads.append(thread)

    last_report = -1
    while any(thread.is_alive() for thread in threads):
        total = sum(completed.values())
        percent = int(total * 100 / args.size)
        if percent >= last_report + 5:
            print(f"download {percent}% ({total}/{args.size})", flush=True)
            last_report = percent
        for thread in threads:
            thread.join(timeout=1)
    for thread in threads:
        thread.join()

    if errors:
        raise SystemExit("\n".join(errors))

    with args.output.open("wb") as destination:
        for _, _, target in ranges:
            with target.open("rb") as source:
                while block := source.read(1024 * 1024):
                    destination.write(block)
    actual = args.output.stat().st_size
    if actual != args.size:
        raise SystemExit(f"size mismatch: {actual} != {args.size}")
    for _, _, target in ranges:
        target.unlink(missing_ok=True)
    part_dir.rmdir()
    print(f"downloaded {args.output} ({actual} bytes)")


if __name__ == "__main__":
    main()
