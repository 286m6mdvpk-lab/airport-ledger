"""Capture the Windows default speaker through WASAPI loopback.

Used by voice_game_recorder.ps1 while FFmpeg records the game video.
The script stops cleanly when the stop-file is created.
"""

from __future__ import annotations

import argparse
import sys
import time
from pathlib import Path


LOCAL_TOOLS = Path(r"D:\ppt\out\py-tools")
if LOCAL_TOOLS.exists():
    sys.path.insert(0, str(LOCAL_TOOLS))

import soundcard as sc  # noqa: E402
import soundfile as sf  # noqa: E402


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path)
    parser.add_argument("--stop-file", required=True, type=Path)
    parser.add_argument("--sample-rate", type=int, default=48000)
    args = parser.parse_args()

    args.output.parent.mkdir(parents=True, exist_ok=True)
    speaker = sc.default_speaker()
    loopback = sc.get_microphone(id=str(speaker.id), include_loopback=True)
    chunk_frames = 4800

    with loopback.recorder(
        samplerate=args.sample_rate,
        channels=2,
        blocksize=chunk_frames,
    ) as recorder:
        with sf.SoundFile(
            str(args.output),
            mode="w",
            samplerate=args.sample_rate,
            channels=2,
            subtype="PCM_16",
        ) as target:
            while not args.stop_file.exists():
                try:
                    data = recorder.record(numframes=chunk_frames)
                    target.write(data)
                except RuntimeError as error:
                    # A device change can invalidate a recorder briefly.
                    print(f"audio capture warning: {error}", flush=True)
                    time.sleep(0.05)


if __name__ == "__main__":
    main()
