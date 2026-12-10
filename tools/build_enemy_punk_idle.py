#!/usr/bin/env python3
"""Crop the uploaded 1920x1080 punk idle poses into a shared feet-anchored frame."""

from pathlib import Path
from PIL import Image

from enemy_punk_runtime_canvas import BUILD_CANVAS_SIZE, save_build_frame

ROOT = Path(__file__).resolve().parents[1]
SOURCE_DIR = ROOT / "animations" / "enemy_punk" / "idle"
OUTPUT_DIR = ROOT / "assets" / "characters" / "enemy_punk" / "idle"
FRAME_CROP = (724, 120, 1156, 944)  # common crop preserves the idle poses' foot line
EXPECTED_SIZE = (1920, 1080)


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    for frame_number in range(1, 6):
        source = SOURCE_DIR / f"{frame_number}.png"
        if not source.exists():
            raise FileNotFoundError(f"Missing idle source frame: {source}")
        with Image.open(source) as image:
            if image.size != EXPECTED_SIZE:
                raise ValueError(
                    f"{source.name} is {image.size}, expected {EXPECTED_SIZE}; "
                    "update the common crop before rebuilding."
                )
            runtime_frame = image.convert("RGBA").crop(FRAME_CROP)
            output = OUTPUT_DIR / f"{frame_number - 1:03}.png"
            save_build_frame(runtime_frame, output)
            print(
                f"{source.name} -> {output.relative_to(ROOT)} "
                f"({BUILD_CANVAS_SIZE} build canvas)"
            )


if __name__ == "__main__":
    main()
