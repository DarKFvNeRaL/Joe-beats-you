#!/usr/bin/env python3
"""Normalize enemy-punk scale, color, pixel resolution, and shared palette.

Builders write aligned 1327x826 staging PNGs. This step applies the per-punk
pose sizing targets (235px standing/attacks, 201px airborne/reactions, 221px
final prone), harmonizes skin and hair, and maps every frame to the approved
palette on a 372x241 canvas. The later
`tools/normalize_game_sprite_scale.py` pass applies the height cap to enemy-punk
frames only. Joe's generated PNG sizes are left as produced by its own source
pipeline. Original inputs under animations/ are never modified.
"""

from argparse import ArgumentParser
import json
from pathlib import Path
import re

import numpy as np
from PIL import Image

from enemy_punk_runtime_canvas import BUILD_CANVAS_SIZE

ROOT = Path(__file__).resolve().parents[1]
RUNTIME_DIR = ROOT / "assets" / "characters" / "enemy_punk"
JOE_RUNTIME_DIR = ROOT / "assets" / "characters" / "joe_palette"
SCALE_MANIFEST_FILE = ROOT / "assets" / "characters" / "shared_sprite_scale.json"
PALETTE_FILE = Path(__file__).with_name("enemy_punk_palette.json")
RUNTIME_CANVAS_SIZE = (372, 241)
PALETTE_SIZE = 256
EXPECTED_FRAME_COUNT = 54
ALPHA_THRESHOLD = 1
COLOR_ALPHA_THRESHOLD = 32
TARGET_CHARACTER_SIZE = 225
ENLARGED_CHARACTER_SIZE = TARGET_CHARACTER_SIZE + 10
REACTION_REDUCTION_FACTOR = 0.85
REACTION_SIZE_INCREASE = 1.05
REACTION_SCALE_FACTOR = REACTION_REDUCTION_FACTOR * REACTION_SIZE_INCREASE
REACTION_TARGET_SIZE = round(TARGET_CHARACTER_SIZE * REACTION_SCALE_FACTOR)
GROUNDED_REACTION_TARGET_BEFORE_EXTRA_INCREASE = round(
    ENLARGED_CHARACTER_SIZE * REACTION_SCALE_FACTOR
)
GROUNDED_EXTRA_SIZE_INCREASE = 1.05
GROUNDED_REACTION_TARGET_SIZE = int(
    GROUNDED_REACTION_TARGET_BEFORE_EXTRA_INCREASE
    * GROUNDED_EXTRA_SIZE_INCREASE + 0.5
)
GROUND_BASELINE_Y = 235

# Chosen from the uploaded idle art, with hair shifted slightly brighter so the
# common magenta reads consistently in the idle, walk, attack, and reaction art.
COLOR_TARGETS_HSV = {
    "skin": np.array([7.0, 108.0, 205.0], dtype=np.float32),
    "hair": np.array([245.0, 200.0, 178.0], dtype=np.float32),
}
COLOR_CONTRAST = {
    "skin": np.array([0.80, 0.90, 0.90], dtype=np.float32),
    "hair": np.array([0.75, 0.78, 0.72], dtype=np.float32),
}


def runtime_paths() -> list[Path]:
    return sorted(RUNTIME_DIR.rglob("*.png"))


def punk_sprite_scale() -> float:
    """Read the baked punk-only factor; absent means pre-scale punk assets."""
    if not SCALE_MANIFEST_FILE.is_file():
        return 1.0
    data = json.loads(SCALE_MANIFEST_FILE.read_text(encoding="utf-8"))
    target = float(data.get("target_height_px_1080p", -1.0))
    factor = float(data.get("scale_factor", 0.0))
    if target <= 0.0 or not 0.0 < factor <= 2.0:
        raise ValueError(f"Invalid shared sprite-scale manifest: {SCALE_MANIFEST_FILE}")
    return factor


def target_character_size(relative_path: Path) -> int:
    if relative_path.parts[0] in ("idle", "walk", "jab", "punch_1"):
        return ENLARGED_CHARACTER_SIZE
    if (
        relative_path.parts[:2] == ("reactions", "knockdown")
        and relative_path.name == "001.png"
    ):
        return GROUNDED_REACTION_TARGET_SIZE
    if relative_path.parts[0] == "reactions":
        return REACTION_TARGET_SIZE
    return TARGET_CHARACTER_SIZE


def rgba_array(image: Image.Image) -> np.ndarray:
    return np.asarray(image.convert("RGBA"), dtype=np.uint8)


def hsv_array(rgb: np.ndarray) -> np.ndarray:
    rgb_image = Image.fromarray(np.ascontiguousarray(rgb), mode="RGB")
    return np.asarray(rgb_image.convert("HSV"), dtype=np.uint8)


def visible_bounds(rgba: np.ndarray, threshold: int = ALPHA_THRESHOLD) -> tuple[int, int, int, int]:
    ys, xs = np.where(rgba[:, :, 3] >= threshold)
    if len(xs) == 0:
        raise ValueError("An enemy runtime frame contains no visible pixels")
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def semantic_color_masks(
    rgba: np.ndarray, hsv: np.ndarray, relative_path: Path | None = None
) -> dict[str, np.ndarray]:
    alpha = rgba[:, :, 3] >= COLOR_ALPHA_THRESHOLD
    hue, saturation, value = (hsv[:, :, index] for index in range(3))
    left, top, right, bottom = visible_bounds(rgba, COLOR_ALPHA_THRESHOLD)
    rows = np.arange(rgba.shape[0], dtype=np.int16)[:, None]
    figure_height = max(1, bottom - top)

    # Skin is the low-saturation warm range; the bounds exclude the pink denim
    # and most dark tattoo/outline pixels while retaining highlights and shade.
    skin = (
        alpha
        & (hue <= 40)
        & (saturation >= 30)
        & (saturation <= 230)
        & (value >= 50)
    )
    # The mohawk is the saturated magenta region in the upper head band. A
    # narrow hue cap avoids wraparound to red at HSV hue 255.
    if (
        relative_path is not None
        and relative_path.parts[:2] == ("reactions", "knockdown")
        and relative_path.name == "001.png"
    ):
        # The grounded pose is horizontal: the mohawk is at the head/left end.
        columns = np.arange(rgba.shape[1], dtype=np.int16)[None, :]
        hair = (
            alpha
            & (columns < left + max(1, int(round((right - left) * 0.18))))
            & (hue >= 220)
            & (saturation >= 80)
            & (value >= 35)
        )
    else:
        hair = (
            alpha
            & (rows < top + max(1, int(round(figure_height * 0.34))))
            & (hue >= 220)
            & (saturation >= 80)
            & (value >= 35)
        )
    return {"skin": skin, "hair": hair}


def harmonize_semantic_colors(image: Image.Image, relative_path: Path) -> Image.Image:
    rgba = rgba_array(image)
    hsv = hsv_array(rgba[:, :, :3]).copy()
    masks = semantic_color_masks(rgba, hsv, relative_path)

    for region, mask in masks.items():
        if int(mask.sum()) < 128:
            raise ValueError(
                f"Could not find enough {region} pixels in {relative_path.as_posix()}"
            )
        values = hsv[mask].astype(np.float32)
        medians = np.median(values, axis=0)
        target = COLOR_TARGETS_HSV[region]
        contrast = COLOR_CONTRAST[region]
        corrected = target + (values - medians) * contrast

        # Hue is bounded instead of wrapped: skin stays warm and magenta hair
        # never flips across HSV's 255-to-0 red seam.
        hue_limits = (0.0, 40.0) if region == "skin" else (220.0, 254.0)
        corrected[:, 0] = np.clip(corrected[:, 0], *hue_limits)
        corrected[:, 1:] = np.clip(corrected[:, 1:], 0.0, 255.0)
        hsv[mask] = np.rint(corrected).astype(np.uint8)

    corrected_rgb = Image.fromarray(hsv, mode="HSV").convert("RGB")
    corrected = np.dstack((np.asarray(corrected_rgb, dtype=np.uint8), rgba[:, :, 3]))
    return Image.fromarray(corrected, mode="RGBA")


def normalize_draw_frame(image: Image.Image, relative_path: Path) -> Image.Image:
    rgba = image.convert("RGBA")
    allowed_sizes = (BUILD_CANVAS_SIZE, RUNTIME_CANVAS_SIZE)
    if rgba.size not in allowed_sizes:
        raise ValueError(
            f"{relative_path.as_posix()} is {rgba.size}; expected builder staging "
            f"{BUILD_CANVAS_SIZE} or runtime canvas {RUNTIME_CANVAS_SIZE}."
        )

    source_rgba = rgba_array(rgba)
    left, top, right, bottom = visible_bounds(source_rgba)
    crop = rgba.crop((left, top, right, bottom))
    crop_width, crop_height = crop.size
    is_knockdown = relative_path.parts[:2] == ("reactions", "knockdown")

    target_size = target_character_size(relative_path)
    if is_knockdown:
        scale = target_size / max(crop_width, crop_height)
    else:
        scale = target_size / crop_height
    new_width = max(1, round(crop_width * scale))
    new_height = max(1, round(crop_height * scale))

    # Nearest-neighbor keeps the pixel-art edges crisp during offline resizing.
    resized = crop.resize((new_width, new_height), resample=Image.Resampling.NEAREST)

    source_width = rgba.width
    source_center_x = source_width * 0.5
    bounds_center_x = (left + right) * 0.5
    canvas_center_x = RUNTIME_CANVAS_SIZE[0] * 0.5
    scaled_center_x = canvas_center_x + (bounds_center_x - source_center_x) * scale
    paste_x = round(scaled_center_x - new_width * 0.5)
    paste_y = GROUND_BASELINE_Y - new_height
    if (
        paste_x < 0
        or paste_x + new_width > RUNTIME_CANVAS_SIZE[0]
        or paste_y < 0
        or paste_y + new_height > RUNTIME_CANVAS_SIZE[1]
    ):
        raise ValueError(
            f"Normalized pose would be clipped: {relative_path.as_posix()}, "
            f"canvas={RUNTIME_CANVAS_SIZE}, paste={(paste_x, paste_y, new_width, new_height)}"
        )

    canvas = Image.new("RGBA", RUNTIME_CANVAS_SIZE, (0, 0, 0, 0))
    canvas.alpha_composite(resized, (paste_x, paste_y))
    return canvas


def load_approved_palette() -> np.ndarray:
    """Load the existing punk palette so scale normalization cannot recolor it."""
    import json

    if not PALETTE_FILE.exists():
        raise FileNotFoundError(f"Missing approved palette file: {PALETTE_FILE}")
    palette = np.asarray(json.loads(PALETTE_FILE.read_text(encoding="utf-8")), dtype=np.uint8)
    if palette.ndim != 2 or palette.shape[1] != 3 or not 1 <= len(palette) <= PALETTE_SIZE:
        raise ValueError(f"Invalid approved RGB palette in {PALETTE_FILE}")
    if len(np.unique(palette, axis=0)) != len(palette):
        raise ValueError(f"Approved RGB palette contains duplicates: {PALETTE_FILE}")
    return palette


def map_to_approved_palette(
    image: Image.Image, palette_rgb: np.ndarray, relative_path: Path
) -> tuple[Image.Image, float]:
    """Map to the exact approved colors, biasing skin/hair to their own swatches."""
    rgba = rgba_array(image)
    alpha = rgba[:, :, 3].copy()
    palette_i32 = palette_rgb.astype(np.int32)
    palette_hsv = hsv_array(palette_rgb.reshape(1, -1, 3)).reshape(-1, 3).astype(np.int32)

    visible = alpha > 0
    pixels = rgba[visible, :3].astype(np.int32)
    rgb_distance = ((pixels[:, None, :] - palette_i32[None, :, :]) ** 2).sum(axis=2)
    mapped_rgb = np.zeros_like(rgba[:, :, :3])
    mapped_rgb[visible] = palette_i32[rgb_distance.argmin(axis=1)].astype(np.uint8)

    source_hsv = hsv_array(rgba[:, :, :3])
    masks = semantic_color_masks(rgba, source_hsv, relative_path)
    palette_masks = {
        "skin": (
            (palette_hsv[:, 0] <= 40)
            & (palette_hsv[:, 1] >= 30)
            & (palette_hsv[:, 1] <= 230)
            & (palette_hsv[:, 2] >= 50)
        ),
        "hair": (
            (palette_hsv[:, 0] >= 220)
            & (palette_hsv[:, 1] >= 80)
            & (palette_hsv[:, 2] >= 35)
        ),
    }
    for region, palette_mask in palette_masks.items():
        frame_mask = masks[region]
        palette_indices = np.where(palette_mask)[0]
        if not len(palette_indices):
            raise ValueError(f"Approved palette has no {region} colors")
        candidates = palette_hsv[palette_indices]
        values = source_hsv[frame_mask].astype(np.int32)
        hue_delta = values[:, None, 0] - candidates[None, :, 0]
        if region == "hair":
            hue_delta = np.minimum(np.abs(hue_delta), 255 - np.abs(hue_delta))
        else:
            hue_delta = np.abs(hue_delta)
        sat_delta = values[:, None, 1] - candidates[None, :, 1]
        val_delta = values[:, None, 2] - candidates[None, :, 2]
        nearest = (hue_delta**2 + sat_delta**2 + val_delta**2).argmin(axis=1)
        mapped_rgb[frame_mask] = palette_rgb[palette_indices[nearest]]

    mapped = np.dstack((mapped_rgb, alpha))
    mapped_image = Image.fromarray(mapped, mode="RGBA")
    opaque = alpha >= 128
    error = np.abs(
        rgba[:, :, :3][opaque].astype(np.int16)
        - mapped_rgb[opaque].astype(np.int16)
    )
    mean_channel_error = float(error.mean()) if error.size else 0.0
    return mapped_image, mean_channel_error


def appearance_metrics(
    path: Path,
    rgba: np.ndarray,
    size_scale: float = 1.0,
) -> tuple[tuple[int, int], tuple[int, int, int], tuple[int, int, int]]:
    relative_path = path.relative_to(RUNTIME_DIR)
    left, top, right, bottom = visible_bounds(rgba)
    width, height = right - left, bottom - top
    is_knockdown = relative_path.parts[:2] == ("reactions", "knockdown")
    target_size = round(target_character_size(relative_path) * size_scale)
    measured_scale = max(width, height) if is_knockdown else height
    if abs(measured_scale - target_size) > 2:
        raise ValueError(
            f"{relative_path.as_posix()} visible size is {width}x{height}; "
            f"expected {'long axis' if is_knockdown else 'height'} "
            f"{target_size}±2 px after punk-only factor {size_scale:.8f}."
        )
    if abs(bottom - GROUND_BASELINE_Y) > 1:
        raise ValueError(
            f"{relative_path.as_posix()} baseline is y={bottom}; "
            f"expected y={GROUND_BASELINE_Y}±1."
        )

    hsv = hsv_array(rgba[:, :, :3])
    masks = semantic_color_masks(rgba, hsv, relative_path)
    medians: dict[str, tuple[int, int, int]] = {}
    for region, mask in masks.items():
        if int(mask.sum()) < 32:
            raise ValueError(f"{relative_path.as_posix()} lost its {region} color region")
        medians[region] = tuple(
            int(value) for value in np.rint(np.median(hsv[mask], axis=0))
        )
    return (width, height), medians["skin"], medians["hair"]


def verify_character_import_settings() -> int:
    """Confirm Joe and punk sidecars share the lossless no-mipmap profile."""
    character_dirs = [
        JOE_RUNTIME_DIR,
        RUNTIME_DIR,
    ]
    expected = {
        "compress/mode": "0",
        "mipmaps/generate": "false",
        "process/size_limit": "512",
    }
    sidecars = [
        sidecar
        for directory in character_dirs
        for sidecar in sorted(directory.rglob("*.png.import"))
    ]
    if not sidecars:
        raise ValueError("No character PNG import sidecars found; run the Godot import fixer")

    for sidecar in sidecars:
        text = sidecar.read_text(encoding="utf-8")
        for key, value in expected.items():
            if not re.search(rf"(?m)^{re.escape(key)}={re.escape(value)}$", text):
                raise ValueError(
                    f"{sidecar.relative_to(ROOT)} has inconsistent import setting "
                    f"{key}; run res://assets/fix_png_import.gd and reimport."
                )
    return len(sidecars)


def measure_color_drift(
    paths: list[Path], images: list[Image.Image], size_scale: float = 1.0
) -> tuple[float, float]:
    skin_medians: list[tuple[int, int, int]] = []
    hair_medians: list[tuple[int, int, int]] = []
    for path, image in zip(paths, images):
        _, skin, hair = appearance_metrics(path, rgba_array(image), size_scale)
        skin_medians.append(skin)
        hair_medians.append(hair)
    skin = np.asarray(skin_medians, dtype=np.float32)
    hair = np.asarray(hair_medians, dtype=np.float32)
    skin_drift = float(np.max(np.abs(skin - COLOR_TARGETS_HSV["skin"])))
    hair_drift = float(np.max(np.abs(hair - COLOR_TARGETS_HSV["hair"])))
    return skin_drift, hair_drift


def verify_assets(paths: list[Path], size_scale: float = 1.0) -> tuple[int, float, float]:
    if len(paths) != EXPECTED_FRAME_COUNT:
        raise ValueError(
            f"Found {len(paths)} runtime enemy PNGs; expected {EXPECTED_FRAME_COUNT}."
        )

    common_colors: set[tuple[int, int, int]] = set()
    approved_colors = {
        tuple(int(channel) for channel in color)
        for color in load_approved_palette()
    }
    skin_medians: list[np.ndarray] = []
    hair_medians: list[np.ndarray] = []
    for path in paths:
        with Image.open(path) as source:
            if source.size != RUNTIME_CANVAS_SIZE:
                raise ValueError(
                    f"{path.relative_to(ROOT)} is {source.size}; "
                    f"expected final runtime size {RUNTIME_CANVAS_SIZE}."
                )
            rgba = np.asarray(source.convert("RGBA"), dtype=np.uint8)
        appearance_metrics(path, rgba, size_scale)
        visible_rgb = rgba[rgba[:, :, 3] > 0, :3]
        if len(visible_rgb):
            common_colors.update(map(tuple, np.unique(visible_rgb, axis=0)))
        hsv = hsv_array(rgba[:, :, :3])
        masks = semantic_color_masks(rgba, hsv, path.relative_to(RUNTIME_DIR))
        skin_medians.append(np.median(hsv[masks["skin"]], axis=0))
        hair_medians.append(np.median(hsv[masks["hair"]], axis=0))

    if len(common_colors) > PALETTE_SIZE:
        raise ValueError(
            f"Runtime frames use {len(common_colors)} visible RGB colors; "
            f"the common palette limit is {PALETTE_SIZE}."
        )
    unexpected_colors = common_colors - approved_colors
    if unexpected_colors:
        raise ValueError(
            f"Runtime frames introduced {len(unexpected_colors)} colors outside "
            f"the approved {len(approved_colors)}-color palette."
        )

    skin = np.asarray(skin_medians, dtype=np.float32)
    hair = np.asarray(hair_medians, dtype=np.float32)
    skin_drift = float(np.max(np.abs(skin - COLOR_TARGETS_HSV["skin"])))
    hair_drift = float(np.max(np.abs(hair - COLOR_TARGETS_HSV["hair"])))
    if skin_drift > 15.0:
        raise ValueError(f"Skin color drift is too high: {skin_drift:.1f} HSV levels")
    if hair_drift > 18.0:
        raise ValueError(f"Hair color drift is too high: {hair_drift:.1f} HSV levels")
    return len(common_colors), skin_drift, hair_drift


def main() -> None:
    parser = ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check",
        action="store_true",
        help="verify final draw size, visible character scale, shared colors, and palette",
    )
    args = parser.parse_args()

    paths = runtime_paths()
    if not paths:
        raise FileNotFoundError(f"No runtime enemy PNGs found under {RUNTIME_DIR}")

    if args.check:
        size_scale = punk_sprite_scale()
        color_count, skin_drift, hair_drift = verify_assets(paths, size_scale)
        import_count = verify_character_import_settings()
        print(
            f"ENEMY_PUNK_ASSETS_OK: {len(paths)} PNGs, "
            f"{RUNTIME_CANVAS_SIZE[0]}x{RUNTIME_CANVAS_SIZE[1]}, "
            f"{round(ENLARGED_CHARACTER_SIZE * size_scale)}px idle/walk/jab/punch; "
            f"{round(REACTION_TARGET_SIZE * size_scale)}px stuns/airborne; "
            f"{round(GROUNDED_REACTION_TARGET_SIZE * size_scale)}px grounded, "
            f"feet y={GROUND_BASELINE_Y}, punk-only factor={size_scale:.8f}; "
            f"{color_count}/{len(load_approved_palette())} approved RGB colors, "
            f"skin/hair drift {skin_drift:.1f}/{hair_drift:.1f} HSV"
        )
        print(
            f"CHARACTER_IMPORTS_OK: {import_count} Joe/punk sidecars, "
            "lossless, mipmaps off, 512px limit; runtime filter is nearest"
        )
        return

    staged: list[Image.Image] = []
    for path in paths:
        relative_path = path.relative_to(RUNTIME_DIR)
        with Image.open(path) as source:
            image = source.convert("RGBA")
        if image.size not in (BUILD_CANVAS_SIZE, RUNTIME_CANVAS_SIZE):
            raise ValueError(
                f"{relative_path.as_posix()} is {image.size}; expected staging "
                f"{BUILD_CANVAS_SIZE} or normalized runtime {RUNTIME_CANVAS_SIZE}."
            )
        draw_frame = normalize_draw_frame(image, relative_path)
        # Correct color statistics after resampling so every pose, including
        # the tiny visible mohawk on grounded frames, uses the same final-space
        # hair/skin masks and targets.
        staged.append(harmonize_semantic_colors(draw_frame, relative_path))

    approved_palette = load_approved_palette()
    mapped_frames: list[Image.Image] = []
    total_error = 0.0
    for path, image in zip(paths, staged):
        mapped, frame_error = map_to_approved_palette(
            image, approved_palette, path.relative_to(RUNTIME_DIR)
        )
        mapped_frames.append(mapped)
        total_error += frame_error
    staged = mapped_frames
    mean_error = total_error / len(paths)

    for path, image in zip(paths, staged):
        image.save(path, optimize=True)
    color_count, skin_drift, hair_drift = verify_assets(paths)
    print(
        f"ENEMY_PUNK_RUNTIME_NORMALIZED: {len(paths)} PNGs, "
        f"staging {BUILD_CANVAS_SIZE[0]}x{BUILD_CANVAS_SIZE[1]} -> "
        f"runtime {RUNTIME_CANVAS_SIZE[0]}x{RUNTIME_CANVAS_SIZE[1]}, "
        f"{ENLARGED_CHARACTER_SIZE}px idle/walk/jab/punch; "
        f"{REACTION_TARGET_SIZE}px stuns/airborne; "
        f"{GROUNDED_REACTION_TARGET_SIZE}px grounded, feet y={GROUND_BASELINE_Y}, "
        f"{color_count}/{len(approved_palette)} approved colors, "
        f"skin/hair drift {skin_drift:.1f}/{hair_drift:.1f} HSV, "
        f"fixed-palette mean channel change {mean_error:.2f}/255"
    )


if __name__ == "__main__":
    main()
