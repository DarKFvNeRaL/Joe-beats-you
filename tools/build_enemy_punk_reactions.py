#!/usr/bin/env python3
"""Build the punk's jab-stun, hard-stun, and knockdown reaction art.

Frames 1-4 come from the supplied GitHub set; frame 5 is the user's uploaded
prone pose. The GitHub set's own frame 5 is archived separately and unused.
"""

from math import ceil
from pathlib import Path
from statistics import mean
from PIL import Image

from enemy_punk_runtime_canvas import BUILD_CANVAS_SIZE, standardize_build_frame

ROOT = Path(__file__).resolve().parents[1]
SOURCE_DIR = ROOT / "animations" / "enemy_punk" / "knocks_stuns_v2"
OUTPUT_DIR = ROOT / "assets" / "characters" / "enemy_punk" / "reactions"
TARGET_STANDING_ALPHA_HEIGHT = 800
CANVAS_HEIGHT = BUILD_CANVAS_SIZE[1]
BOTTOM_PADDING = 5
SIDE_PADDING = 24
ALPHA_THRESHOLD = 16

# Explicit routing: jab 1 uses new frame 2, jab 2 uses new frame 1, strong
# punch stun uses frame 3, and knockdown uses frame 4 in the air followed by
# the user's prone frame 5. Flip the prone image so its head faces the same
# direction as the airborne pose. All timing and combat logic stays in Godot.
REACTION_SEQUENCES = {
    "light_stun": (
        ("2.png", "first-jab reaction (source frame 2)", False, "standing"),
        ("1.png", "second-jab reaction (source frame 1)", False, "standing"),
    ),
    "hard_stun": (
        ("3.png", "strong-punch hard stun (source frame 3)", False, "standing"),
    ),
    "knockdown": (
        ("4.png", "airborne knockdown (source frame 4)", False, "airborne"),
        ("5.png", "user-supplied prone landing pose (flipped)", True, "grounded"),
    ),
}


def alpha_bounds(image: Image.Image) -> tuple[int, int, int, int]:
    mask = image.getchannel("A").point(
        lambda value: 255 if value >= ALPHA_THRESHOLD else 0
    )
    bounds = mask.getbbox()
    if bounds is None:
        raise ValueError("Reaction source frame contains no visible pixels")
    return bounds


def load_source(name: str) -> tuple[Image.Image, tuple[int, int, int, int]]:
    source = SOURCE_DIR / name
    if not source.exists():
        raise FileNotFoundError(f"Missing punk reaction source frame: {source}")
    with Image.open(source) as image:
        rgba = image.convert("RGBA")
    return rgba, alpha_bounds(rgba)


def normalized_frame(
    image: Image.Image,
    bounds: tuple[int, int, int, int],
    scale: float,
    output: Path,
) -> None:
    left, top, right, bottom = bounds
    crop = image.crop(bounds)
    new_width = max(1, round(crop.width * scale))
    new_height = max(1, round(crop.height * scale))
    resized = crop.resize(
        (new_width, new_height), Image.Resampling.LANCZOS
    )

    # Preserve each source's canvas-center pivot while placing the cropped art
    # on the common staging canvas. The final palette pass creates the shared
    # 372x241 runtime canvas and y=235 baseline.
    canvas_width, canvas_height = BUILD_CANVAS_SIZE
    source_center_x = image.width * 0.5
    alpha_center_x = (left + right) * 0.5
    pivot_offset_x = (alpha_center_x - source_center_x) * scale
    paste_x = round(canvas_width * 0.5 + pivot_offset_x - new_width * 0.5)
    paste_y = canvas_height - BOTTOM_PADDING - new_height
    if (
        paste_x < SIDE_PADDING
        or paste_x + new_width > canvas_width - SIDE_PADDING
        or paste_y < 0
    ):
        raise ValueError(
            f"Normalized pose would be clipped: {output.name}, "
            f"canvas={BUILD_CANVAS_SIZE}, "
            f"paste={(paste_x, paste_y, new_width, new_height)}"
        )

    canvas = Image.new("RGBA", BUILD_CANVAS_SIZE, (0, 0, 0, 0))
    canvas.alpha_composite(resized, (paste_x, paste_y))
    runtime_canvas = standardize_build_frame(canvas)
    output.parent.mkdir(parents=True, exist_ok=True)
    runtime_canvas.save(output, optimize=True)
    print(
        f"{output.relative_to(ROOT)} <- {output.stem} "
        f"({new_width}x{new_height} visible, build canvas {BUILD_CANVAS_SIZE})"
    )


def main() -> None:
    sources: dict[str, tuple[Image.Image, tuple[int, int, int, int]]] = {}
    for frame_name in ("1.png", "2.png", "3.png", "4.png", "5.png"):
        sources[frame_name] = load_source(frame_name)

    # Frames 1-3 are upright reaction poses. Use their mean scale as the
    # reference for the airborne pose; the final normalizer applies 201px to
    # stuns/airborne and 221px to the final grounded pose.
    standing_scale = TARGET_STANDING_ALPHA_HEIGHT / mean(
        sources[name][1][3] - sources[name][1][1]
        for name in ("1.png", "2.png", "3.png")
    )

    for reaction_name, sequence in REACTION_SEQUENCES.items():
        for frame_index, (source_name, role, flip_horizontal, pose_type) in enumerate(sequence):
            image, bounds = sources[source_name]
            if flip_horizontal:
                image = image.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
                bounds = alpha_bounds(image)

            if pose_type == "standing":
                scale = TARGET_STANDING_ALPHA_HEIGHT / (bounds[3] - bounds[1])
            elif pose_type == "airborne":
                scale = standing_scale
            else:
                # The supplied prone image already fits the staging canvas;
                # only shrink it if a future revision exceeds that canvas.
                crop_width = bounds[2] - bounds[0]
                crop_height = bounds[3] - bounds[1]
                max_width = BUILD_CANVAS_SIZE[0] - SIDE_PADDING * 2
                max_height = BUILD_CANVAS_SIZE[1] - BOTTOM_PADDING
                scale = min(1.0, max_width / crop_width, max_height / crop_height)

            output = OUTPUT_DIR / reaction_name / f"{frame_index:03}.png"
            normalized_frame(image, bounds, scale, output)
            print(
                f"  source frame {source_name}: {role}; "
                f"pose={pose_type}; scale={scale:.4f}"
            )


if __name__ == "__main__":
    main()
