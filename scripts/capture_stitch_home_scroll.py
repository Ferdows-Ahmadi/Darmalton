"""Capture and stitch overlapping physical Android homepage frames for review."""

import argparse
import json
import os
import subprocess
import time
from io import BytesIO
from pathlib import Path

from PIL import Image, ImageChops, ImageStat


def scroll_offset(previous, current):
    width, height = previous.size
    size = (width // 8, height)
    previous = previous.resize(size, Image.Resampling.BOX)
    current = current.resize(size, Image.Resampling.BOX)
    max_shift = height - 320

    def error(shift):
        overlap = height - shift
        first = previous.crop((0, shift, size[0], height))
        second = current.crop((0, 0, size[0], overlap))
        return ImageStat.Stat(ImageChops.difference(first, second)).mean[0]

    step = 4
    coarse = min(range(0, max_shift + 1, step), key=error)
    exact = min(
        range(max(0, coarse - step), min(max_shift, coarse + step) + 1), key=error
    )
    return exact, error(exact)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--top", type=int, required=True, help="First scrollable pixel")
    parser.add_argument(
        "--bottom", type=int, required=True, help="First fixed navigation pixel"
    )
    args = parser.parse_args()
    adb = Path(os.environ["LOCALAPPDATA"]) / "Android/Sdk/platform-tools/adb.exe"
    base = [str(adb), "-s", args.serial]
    args.output.mkdir(parents=True, exist_ok=True)

    def capture(number):
        raw = subprocess.check_output([*base, "exec-out", "screencap", "-p"])
        (args.output / f"frame-{number:02d}.png").write_bytes(raw)
        return Image.open(BytesIO(raw)).convert("RGB")

    def swipe(start, end):
        subprocess.run(
            [
                *base,
                "shell",
                "input",
                "swipe",
                str(x),
                str(start),
                str(x),
                str(end),
                "850",
            ],
            check=True,
        )
        time.sleep(1.5)

    first = capture(0)
    x = first.width // 2
    box = (0, args.top, first.width, args.bottom)
    last = first
    body = [first.crop(box)]
    offsets = []
    for index in range(1, 12):
        swipe(args.bottom - 170, args.top + 470)
        frame = capture(index)
        crop = frame.crop(box)
        offset, error = scroll_offset(last.crop(box).convert("L"), crop.convert("L"))
        offsets.append(
            {"frame": index, "shift_px": offset, "overlap_mean_error": round(error, 3)}
        )
        if error > 7:
            raise RuntimeError(
                f"Could not align frame {index} (mean pixel error {error:.2f})"
            )
        if offset <= 2:
            break
        body.append(crop.crop((0, crop.height - offset, crop.width, crop.height)))
        last = frame
    else:
        raise RuntimeError("The end of the homepage was not detected")

    parts = [
        first.crop((0, 0, first.width, args.top)),
        *body,
        last.crop((0, args.bottom, last.width, last.height)),
    ]
    result = Image.new("RGB", (first.width, sum(part.height for part in parts)))
    y = 0
    for part in parts:
        result.paste(part, (0, y))
        y += part.height
    result.save(args.output / "full-home.png")
    (args.output / "alignment.json").write_text(
        json.dumps(offsets, indent=2) + "\n", encoding="utf8"
    )
    for _ in range(len(offsets)):
        swipe(args.top + 410, args.bottom - 130)


if __name__ == "__main__":
    main()
