#!/usr/bin/env python3
"""Build the 12 ordered Street Punk Punch 1 poses with a shared pivot."""

from pathlib import Path
from PIL import Image

from enemy_punk_runtime_canvas import BUILD_CANVAS_SIZE, save_build_frame

ROOT = Path(__file__).resolve().parents[1]
SOURCE_DIR = ROOT / "animations" / "enemy_punk" / "punch_1_v2"
OUTPUT_DIR = ROOT / "assets" / "characters" / "enemy_punk" / "punch_1"
EXPECTED_SIZE = (1920, 1080)
CROP_LEFT = 630
CROP_RIGHT = 1340  # shared center x=985, matching the jab pivot
FRAME_HEIGHT = BUILD_CANVAS_SIZE[1]
ALPHA_THRESHOLD = 16

# Source order is the attack order, 1 through 12. Runtime playback returns
# through 11 to 1 and weights frame 12's peak hold four times longer.
FRAME_SEQUENCE = tuple(
    (f"{index}.png", f"ordered frame {index}") for index in range(1, 13)
)


def alpha_bounds(image: Image.Image) -> tuple[int, int, int, int]:
    alpha = image.getchannel("A")
    mask = alpha.point(lambda value: 255 if value >= ALPHA_THRESHOLD else 0)
    bounds = mask.getbbox()
    if bounds is None:
        raise ValueError("Punch 1 source frame contains no visible pixels")
    return bounds


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    for frame_index, (source_name, pose_role) in enumerate(FRAME_SEQUENCE):
        source = SOURCE_DIR / source_name
        if not source.exists():
            raise FileNotFoundError(f"Missing Punch 1 source frame: {source}")

        with Image.open(source) as image:
            if image.size != EXPECTED_SIZE:
                raise ValueError(
                    f"{source.name} is {image.size}, expected {EXPECTED_SIZE}."
                )
            image = image.convert("RGBA")
            # These images carry faint alpha noise over the full canvas. Drop
            # sub-threshold pixels so they don't distort the visible-size fit.
            alpha = image.getchannel("A")
            image.putalpha(
                alpha.point(
                    lambda value: value if value >= ALPHA_THRESHOLD else 0
                )
            )
            left, top, right, foot_bottom = alpha_bounds(image)
            crop_top = foot_bottom - FRAME_HEIGHT
            crop = (CROP_LEFT, crop_top, CROP_RIGHT, foot_bottom)
            if left < CROP_LEFT or right > CROP_RIGHT or top < crop_top:
                raise ValueError(
                    f"{source.name} silhouette {left, top, right, foot_bottom} "
                    f"falls outside crop {crop}."
                )
            runtime_frame = image.crop(crop)
            output = OUTPUT_DIR / f"{frame_index:03}.png"
            save_build_frame(runtime_frame, output)
            print(
                f"{frame_index + 1}: {source.name} ({pose_role}) -> "
                f"{output.relative_to(ROOT)} {BUILD_CANVAS_SIZE}; "
                f"feet anchored at source y={foot_bottom}"
            )


if __name__ == "__main__":
    main()
