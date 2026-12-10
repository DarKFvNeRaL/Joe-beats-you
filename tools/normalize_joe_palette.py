#!/usr/bin/env python3
"""Harmonize Joe's skin tones and map frames to a fixed, Joe-specific palette.

The source-pipeline frames under assets/characters/joe_307x539 are never
modified. Color-normalized copies are written to assets/characters/joe_palette
with the same 307x539 canvas, alpha channel, pose and pixel geometry.

The walking animation is the color reference: its skin tone and clothing
swatches define a fixed 256-color palette stored in tools/joe_palette.json.
Every Joe animation is mapped to that same walk-derived palette. Later runs
reuse the snapshot; use --refresh-palette when walking source colors change.
Geometry-only adjustments such as walk thickness preserve the approved palette.
"""

from argparse import ArgumentParser
import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE_DIR = ROOT / "assets" / "characters" / "joe_307x539"
RUNTIME_DIR = ROOT / "assets" / "characters" / "joe_palette"
PALETTE_FILE = Path(__file__).with_name("joe_palette.json")
EXPECTED_NON_HEAD_KICK_FRAME_COUNT = 82
EXPECTED_COMBO_HEAD_KICK_FRAME_COUNT = 6
VALID_HEAD_KICK_FRAME_COUNTS = (3, 7)
SOURCE_CANVAS_SIZE = (307, 539)
PREP_MANIFEST_FILE = SOURCE_DIR / "prep_manifest.json"
PALETTE_SIZE = 256
ALPHA_THRESHOLD = 1
SKIN_ALPHA_THRESHOLD = 32
SKIN_HUE_RANGE = (6.0, 35.0)
SKIN_SATURATION_RANGE = (65.0, 255.0)
SKIN_MIN_VALUE = 60.0
SKIN_MASK_HEIGHT_FRACTION = 0.82
REFERENCE_ANIMATION = "walk"
SKIN_CONTRAST = np.array([0.80, 0.90, 0.90], dtype=np.float32)
MAX_SKIN_DRIFT = 12.0


def source_paths() -> list[Path]:
    return sorted(SOURCE_DIR.rglob("*.png"))


def rgba_array(image: Image.Image) -> np.ndarray:
    return np.asarray(image.convert("RGBA"), dtype=np.uint8)


def hsv_array(rgb: np.ndarray) -> np.ndarray:
    return np.asarray(
        Image.fromarray(np.ascontiguousarray(rgb), mode="RGB").convert("HSV"),
        dtype=np.uint8,
    )


def visible_mask(rgba: np.ndarray) -> np.ndarray:
    return rgba[:, :, 3] >= ALPHA_THRESHOLD


def skin_mask(rgba: np.ndarray, hsv: np.ndarray) -> np.ndarray:
    """Select Joe's warm skin, excluding red accents and low-frame boot colors."""
    alpha = rgba[:, :, 3] >= SKIN_ALPHA_THRESHOLD
    hue, saturation, value = (hsv[:, :, index] for index in range(3))
    rows = np.arange(rgba.shape[0], dtype=np.float32)[:, None]
    return (
        alpha
        & (hue >= SKIN_HUE_RANGE[0])
        & (hue <= SKIN_HUE_RANGE[1])
        & (saturation >= SKIN_SATURATION_RANGE[0])
        & (value >= SKIN_MIN_VALUE)
        & (rows < rgba.shape[0] * SKIN_MASK_HEIGHT_FRACTION)
    )


def walk_skin_reference_hsv(
    source_images: list[tuple[Path, Image.Image]],
) -> np.ndarray:
    """Return the rounded median HSV skin tone from Joe's walking frames."""
    samples: list[np.ndarray] = []
    frame_count = 0
    for path, image in source_images:
        relative = path.relative_to(SOURCE_DIR)
        if not relative.parts or relative.parts[0] != REFERENCE_ANIMATION:
            continue
        rgba = rgba_array(image)
        hsv = hsv_array(rgba[:, :, :3])
        mask = skin_mask(rgba, hsv) & visible_mask(rgba)
        if int(mask.sum()) < 128:
            raise ValueError(f"Not enough walking-reference skin pixels in {relative}")
        samples.append(hsv[mask].astype(np.float32))
        frame_count += 1
    if frame_count == 0 or not samples:
        raise ValueError("Joe's walking animation is required as the color reference")
    return np.rint(np.median(np.concatenate(samples, axis=0), axis=0)).astype(np.float32)


def load_source_images(paths: list[Path]) -> list[tuple[Path, Image.Image]]:
    head_kick_count = sum(path.parent.name == "head_kick" for path in paths)
    combo_head_kick_count = sum(path.parent.name == "combo_head_kick" for path in paths)
    if head_kick_count not in VALID_HEAD_KICK_FRAME_COUNTS:
        raise ValueError(
            "Expected either 3 legacy or 7 jumping head-kick PNGs; "
            f"found {head_kick_count}."
        )
    if combo_head_kick_count != EXPECTED_COMBO_HEAD_KICK_FRAME_COUNT:
        raise ValueError(
            "Expected six grounded combo head-kick PNGs; "
            f"found {combo_head_kick_count}."
        )
    expected_count = (
        EXPECTED_NON_HEAD_KICK_FRAME_COUNT + head_kick_count + combo_head_kick_count
    )
    if len(paths) != expected_count:
        raise ValueError(
            f"Found {len(paths)} Joe source PNGs; expected {expected_count} "
            f"({EXPECTED_NON_HEAD_KICK_FRAME_COUNT} other frames, "
            f"{head_kick_count} jumping head-kick frames, and "
            f"{combo_head_kick_count} combo head-kick frames)."
        )
    loaded: list[tuple[Path, Image.Image]] = []
    for path in paths:
        with Image.open(path) as source:
            image = source.convert("RGBA")
        if image.size != SOURCE_CANVAS_SIZE:
            raise ValueError(
                f"{path.relative_to(SOURCE_DIR)} is {image.size}; "
                f"expected {SOURCE_CANVAS_SIZE}."
            )
        loaded.append((path, image))
    return loaded


def walk_thickness_scale() -> float:
    """Read the geometry-only walk compression recorded by the prep pipeline."""
    if not PREP_MANIFEST_FILE.is_file():
        return 1.0
    data = json.loads(PREP_MANIFEST_FILE.read_text(encoding="utf-8"))
    factor = float(data.get("walk_thickness_scale", 1.0))
    if not np.isfinite(factor) or not 0.0 < factor <= 1.0:
        raise ValueError(f"Invalid Joe walk thickness scale in {PREP_MANIFEST_FILE}")
    return factor


def harmonize_skin(
    image: Image.Image, relative_path: Path, target_hsv: np.ndarray
) -> Image.Image:
    """Match skin shading to the walking reference while preserving contrast."""
    rgba = rgba_array(image)
    hsv = hsv_array(rgba[:, :, :3]).copy()
    mask = skin_mask(rgba, hsv)
    if int(mask.sum()) < 128:
        raise ValueError(f"Could not find enough Joe skin pixels in {relative_path}")

    values = hsv[mask].astype(np.float32)
    frame_median = np.median(values, axis=0)
    corrected = target_hsv + (values - frame_median) * SKIN_CONTRAST
    corrected[:, 0] = np.clip(corrected[:, 0], *SKIN_HUE_RANGE)
    corrected[:, 1:] = np.clip(corrected[:, 1:], 0.0, 255.0)
    hsv[mask] = np.rint(corrected).astype(np.uint8)

    rgb = np.asarray(Image.fromarray(hsv, mode="HSV").convert("RGB"), dtype=np.uint8)
    result = np.dstack((rgb, rgba[:, :, 3]))
    return Image.fromarray(result, mode="RGBA")

def palette_colors_from_snapshot() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    if not PALETTE_FILE.exists():
        raise FileNotFoundError(
            f"Missing Joe palette snapshot: {PALETTE_FILE}; run the normalizer once first."
        )
    snapshot = json.loads(PALETTE_FILE.read_text(encoding="utf-8"))
    required = {"colors", "skin_colors", "reference_animation", "skin_reference_hsv"}
    if not isinstance(snapshot, dict) or not required.issubset(snapshot):
        raise ValueError(
            f"Joe palette snapshot must include {sorted(required)}; "
            f"run python tools/normalize_joe_palette.py --refresh-palette"
        )
    if snapshot["reference_animation"] != REFERENCE_ANIMATION:
        raise ValueError(
            f"Joe palette reference must be {REFERENCE_ANIMATION!r}; "
            "refresh the walk-based palette."
        )
    colors = np.asarray(snapshot["colors"], dtype=np.uint8)
    skin_colors = np.asarray(snapshot["skin_colors"], dtype=np.uint8)
    target_hsv = np.asarray(snapshot["skin_reference_hsv"], dtype=np.float32)
    for name, palette in (("RGB", colors), ("skin RGB", skin_colors)):
        if palette.ndim != 2 or palette.shape[1] != 3 or not 1 <= len(palette) <= PALETTE_SIZE:
            raise ValueError(f"Invalid Joe {name} palette in {PALETTE_FILE}")
        if len(np.unique(palette, axis=0)) != len(palette):
            raise ValueError(f"Joe {name} palette contains duplicates: {PALETTE_FILE}")
    if target_hsv.shape != (3,) or not np.isfinite(target_hsv).all():
        raise ValueError(f"Invalid walk skin reference HSV in {PALETTE_FILE}")
    if not set(map(tuple, skin_colors.tolist())).issubset(set(map(tuple, colors.tolist()))):
        raise ValueError(f"Joe skin colors are not a subset of the global palette: {PALETTE_FILE}")
    return colors, skin_colors, target_hsv

def quantize_colors(pixels: np.ndarray, count: int) -> np.ndarray:
    if len(pixels) == 0:
        return np.empty((0, 3), dtype=np.uint8)
    sample_image = Image.fromarray(pixels.reshape(1, -1, 3), mode="RGB")
    indexed = sample_image.quantize(
        colors=min(count, PALETTE_SIZE),
        method=Image.Quantize.MEDIANCUT,
        dither=Image.Dither.NONE,
    )
    full_palette = np.asarray(indexed.getpalette(), dtype=np.uint8).reshape(-1, 3)
    used_indices = np.unique(np.asarray(indexed, dtype=np.uint8))
    return np.unique(full_palette[used_indices], axis=0)


def derive_palette(
    walk_images: list[Image.Image], target_hsv: np.ndarray
) -> tuple[np.ndarray, np.ndarray]:
    """Build both skin and clothing swatches only from harmonized walk frames."""
    non_skin_samples: list[np.ndarray] = []
    skin_samples: list[np.ndarray] = []
    for image in walk_images:
        rgba = rgba_array(image)
        visible = visible_mask(rgba)
        hsv = hsv_array(rgba[:, :, :3])
        skin = skin_mask(rgba, hsv) & visible
        skin_samples.append(rgba[skin, :3])
        non_skin_samples.append(rgba[visible & ~skin, :3])
    if not skin_samples or not non_skin_samples:
        raise ValueError("Joe's walking animation has no usable color samples")

    # Reserve swatches for the walk-matched skin, then derive the rest of the
    # palette from walk clothing, gear, line work, and shading only.
    skin_palette = quantize_colors(np.concatenate(skin_samples), 32)
    target_rgb = np.asarray(
        Image.fromarray(target_hsv.astype(np.uint8).reshape(1, 1, 3), mode="HSV")
        .convert("RGB"),
        dtype=np.uint8,
    ).reshape(1, 3)
    skin_palette = np.unique(np.vstack((skin_palette, target_rgb)), axis=0)
    other_palette = quantize_colors(np.concatenate(non_skin_samples), PALETTE_SIZE)

    colors: list[tuple[int, int, int]] = []
    seen: set[tuple[int, int, int]] = set()
    for color in np.vstack((skin_palette, other_palette)):
        key = tuple(int(channel) for channel in color)
        if key in seen:
            continue
        seen.add(key)
        colors.append(key)
        if len(colors) == PALETTE_SIZE:
            break
    palette = np.asarray(colors, dtype=np.uint8)
    if not 1 <= len(palette) <= PALETTE_SIZE:
        raise ValueError(f"Could not derive a valid Joe palette ({len(palette)} colors)")
    return palette, skin_palette

def make_palette_image(colors: np.ndarray) -> Image.Image:
    # Pillow requires 256 entries for a P-mode mapping palette. Repeating the
    # last Joe color pads short palettes without introducing a new RGB value.
    padded = np.empty((PALETTE_SIZE, 3), dtype=np.uint8)
    padded[:] = colors[-1]
    padded[: len(colors)] = colors
    palette_image = Image.new("P", (1, 1))
    palette_image.putpalette(padded.reshape(-1).tolist())
    return palette_image


def map_to_palette(
    image: Image.Image, palette_image: Image.Image, skin_palette_image: Image.Image
) -> tuple[Image.Image, float]:
    rgba = rgba_array(image)
    alpha = rgba[:, :, 3].copy()
    visible = alpha > 0
    mapped_rgb = np.zeros_like(rgba[:, :, :3])
    all_pixels = rgba[:, :, :3][visible]
    all_indexed = Image.fromarray(all_pixels.reshape(1, -1, 3), mode="RGB").quantize(
        palette=palette_image,
        dither=Image.Dither.NONE,
    )
    mapped_rgb[visible] = np.asarray(all_indexed.convert("RGB"), dtype=np.uint8).reshape(-1, 3)

    # Skin uses its reserved Joe-specific swatches rather than nearby outfit
    # colors, matching the semantic palette mapping used for the punk.
    source_hsv = hsv_array(rgba[:, :, :3])
    skin = skin_mask(rgba, source_hsv)
    skin_pixels = rgba[:, :, :3][skin]
    skin_indexed = Image.fromarray(skin_pixels.reshape(1, -1, 3), mode="RGB").quantize(
        palette=skin_palette_image,
        dither=Image.Dither.NONE,
    )
    mapped_rgb[skin] = np.asarray(skin_indexed.convert("RGB"), dtype=np.uint8).reshape(-1, 3)

    error = np.abs(
        rgba[:, :, :3][visible].astype(np.int16) - mapped_rgb[visible].astype(np.int16)
    )
    mean_channel_error = float(error.mean()) if error.size else 0.0
    return Image.fromarray(np.dstack((mapped_rgb, alpha)), mode="RGBA"), mean_channel_error


def verify_outputs(
    paths: list[Path],
    colors: np.ndarray,
    skin_colors: np.ndarray,
    target_hsv: np.ndarray,
) -> tuple[float, int, int]:
    expected = {path.relative_to(SOURCE_DIR).as_posix() for path in paths}
    outputs = sorted(RUNTIME_DIR.rglob("*.png"))
    actual = {path.relative_to(RUNTIME_DIR).as_posix() for path in outputs}
    if actual != expected:
        missing = sorted(expected - actual)
        extra = sorted(actual - expected)
        raise ValueError(f"Joe runtime frame set mismatch; missing={missing}, extra={extra}")

    approved = {tuple(int(channel) for channel in color) for color in colors}
    approved_skin = {tuple(int(channel) for channel in color) for color in skin_colors}
    geometry_scaled_walk = walk_thickness_scale() < 1.0 - 1e-9
    common_colors: set[tuple[int, int, int]] = set()
    skin_medians: list[np.ndarray] = []
    for source_path in paths:
        relative = source_path.relative_to(SOURCE_DIR)
        output_path = RUNTIME_DIR / relative
        with Image.open(source_path) as source:
            source_rgba = rgba_array(source)
        with Image.open(output_path) as output:
            output_rgba = rgba_array(output)
        if output_rgba.shape != source_rgba.shape:
            raise ValueError(
                f"{relative.as_posix()} changed canvas shape from "
                f"{source_rgba.shape[:2][::-1]} to {output_rgba.shape[:2][::-1]}"
            )
        if not np.array_equal(output_rgba[:, :, 3], source_rgba[:, :, 3]):
            raise ValueError(f"{relative.as_posix()} alpha silhouette was changed")

        visible = output_rgba[:, :, 3] > 0
        visible_rgb = output_rgba[visible, :3]
        common_colors.update(map(tuple, np.unique(visible_rgb, axis=0)))
        unexpected = common_colors - approved
        if unexpected:
            raise ValueError(
                f"Joe runtime frames introduced colors outside the fixed walk palette: "
                f"{len(unexpected)} unexpected RGB values"
            )

        if geometry_scaled_walk and relative.parts[0] == REFERENCE_ANIMATION:
            # Nearest-neighbor compression changes per-frame skin-mask statistics.
            # The fixed walk source tone is checked separately in main(), while
            # the general palette check above confirms no new RGB values appear.
            continue

        harmonized = harmonize_skin(
            Image.fromarray(source_rgba, mode="RGBA"), relative, target_hsv
        )
        harmonized_rgba = rgba_array(harmonized)
        source_hsv = hsv_array(harmonized_rgba[:, :, :3])
        mask = skin_mask(harmonized_rgba, source_hsv)
        if int(mask.sum()) < 128:
            raise ValueError(f"{relative.as_posix()} lost its skin-color region")
        output_skin_colors = output_rgba[mask, :3]
        if not set(map(tuple, np.unique(output_skin_colors, axis=0))).issubset(approved_skin):
            raise ValueError(
                f"{relative.as_posix()} skin pixels escaped the walk-derived skin palette"
            )
        output_hsv = hsv_array(output_rgba[:, :, :3])
        skin_medians.append(np.median(output_hsv[mask], axis=0))

    medians = np.asarray(skin_medians, dtype=np.float32)
    drift = float(np.max(np.abs(medians - target_hsv)))
    if drift > MAX_SKIN_DRIFT:
        raise ValueError(f"Joe skin color drift from walk reference is too high: {drift:.1f} HSV levels")
    return drift, len(common_colors), len(outputs)

def main() -> None:
    parser = ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check", action="store_true",
        help="verify the walk-derived palette, unchanged alpha/canvas, and skin consistency",
    )
    parser.add_argument(
        "--refresh-palette", action="store_true",
        help="rebuild the Joe palette snapshot from the current walking frames",
    )
    args = parser.parse_args()
    if args.check and args.refresh_palette:
        parser.error("--check and --refresh-palette cannot be used together")

    paths = source_paths()
    source_images = load_source_images(paths)
    is_reference = [
        path.relative_to(SOURCE_DIR).parts[0] == REFERENCE_ANIMATION
        for path, _ in source_images
    ]

    if args.check:
        palette, skin_palette, target_hsv = palette_colors_from_snapshot()
        current_walk_hsv = walk_skin_reference_hsv(source_images)
        reference_drift = float(np.max(np.abs(current_walk_hsv - target_hsv)))
        if reference_drift > 3.0:
            raise ValueError(
                f"Joe walking skin reference drifted by {reference_drift:.1f} HSV levels; "
                "refresh the palette only if the source colors changed"
            )

        # A geometry-only walk width change affects pixel frequencies, so a
        # median-cut palette regenerated from the compressed frames is expected
        # to differ. Keep the existing approved palette unless source colors
        # themselves have changed.
        if walk_thickness_scale() >= 1.0 - 1e-9:
            harmonized = [
                harmonize_skin(image, path.relative_to(SOURCE_DIR), target_hsv)
                for path, image in source_images
            ]
            current_walk_palette, current_walk_skin = derive_palette(
                [image for image, reference in zip(harmonized, is_reference) if reference],
                target_hsv,
            )
            if not np.array_equal(current_walk_palette, palette) or not np.array_equal(
                current_walk_skin, skin_palette
            ):
                raise ValueError(
                    "Joe palette snapshot no longer matches the current walking reference; "
                    "refresh it only if the source colors changed"
                )
        drift, visible_color_count, frame_count = verify_outputs(
            paths, palette, skin_palette, target_hsv
        )
        print(
            f"JOE_PALETTE_OK: {frame_count} PNGs, unchanged 307x539 canvas/alpha, "
            f"{visible_color_count}/{len(palette)} walk-derived RGB swatches, "
            f"skin drift {drift:.1f} HSV from walk"
        )
        return

    if args.refresh_palette or not PALETTE_FILE.exists():
        target_hsv = walk_skin_reference_hsv(source_images)
        harmonized = [
            harmonize_skin(image, path.relative_to(SOURCE_DIR), target_hsv)
            for path, image in source_images
        ]
        walk_images = [
            image for image, reference in zip(harmonized, is_reference) if reference
        ]
        palette, skin_palette = derive_palette(walk_images, target_hsv)
        snapshot = {
            "reference_animation": REFERENCE_ANIMATION,
            "skin_reference_hsv": np.rint(target_hsv).astype(int).tolist(),
            "colors": palette.astype(int).tolist(),
            "skin_colors": skin_palette.astype(int).tolist(),
        }
        PALETTE_FILE.write_text(
            json.dumps(snapshot, separators=(",", ":")) + "\n",
            encoding="utf-8",
        )
    else:
        palette, skin_palette, target_hsv = palette_colors_from_snapshot()
        harmonized = [
            harmonize_skin(image, path.relative_to(SOURCE_DIR), target_hsv)
            for path, image in source_images
        ]

    palette_image = make_palette_image(palette)
    skin_palette_image = make_palette_image(skin_palette)
    total_error = 0.0
    for (source_path, _), image in zip(source_images, harmonized):
        mapped, error = map_to_palette(image, palette_image, skin_palette_image)
        relative = source_path.relative_to(SOURCE_DIR)
        output_path = RUNTIME_DIR / relative
        output_path.parent.mkdir(parents=True, exist_ok=True)
        mapped.save(output_path, optimize=True)
        total_error += error

    drift, visible_color_count, frame_count = verify_outputs(
        paths, palette, skin_palette, target_hsv
    )
    print(
        f"JOE_PALETTE_NORMALIZED: {frame_count} PNGs, unchanged 307x539 canvas/alpha, "
        f"{visible_color_count}/{len(palette)} walk-derived RGB swatches, "
        f"skin drift {drift:.1f} HSV, "
        f"walk-palette mean channel change {total_error / frame_count:.2f}/255"
    )

if __name__ == "__main__":
    main()
