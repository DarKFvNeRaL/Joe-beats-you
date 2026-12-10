#!/usr/bin/env python3
"""Apply the height cap to enemy-punk PNGs only; leave Joe's supplied sizing intact.

This runs after the character asset pipelines. It measures the longer side of
visible alpha bounds (so horizontal poses are compared as if upright) in
1920x1080 game units, including Godot's 512px import limit, Sprite2D scale, and
the fixed character-size multiplier. Only enemy-punk PNGs are scaled about the
feet anchor. Joe's generated PNGs retain their source-pipeline sizes.
"""
from __future__ import annotations

from argparse import ArgumentParser
import json
import os
import tempfile
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
JOE_SOURCE_DIR = ROOT / "assets" / "characters" / "joe_307x539"
JOE_RUNTIME_DIR = ROOT / "assets" / "characters" / "joe_palette"
PUNK_RUNTIME_DIR = ROOT / "assets" / "characters" / "enemy_punk"
MANIFEST_FILE = ROOT / "assets" / "characters" / "shared_sprite_scale.json"

TARGET_HEIGHT_PX = 223.0  # maximum oriented extent in native 1920x1080 game units
ALPHA_THRESHOLD = 1
GODOT_TEXTURE_SIZE_LIMIT = 512
JOE_SPRITE_SCALE = 0.75
PUNK_SPRITE_SCALE = 1.0
CHARACTER_SIZE_MULTIPLIER = 1.10  # fixed; depth-lane zoom is disabled in fighter.gd
JOE_CANVAS_SIZE = (307, 539)
PUNK_CANVAS_SIZE = (372, 241)
# These anchors are in each PNG's own pixel coordinates. Joe's 539px source
# canvas imports to 512px, where fighter_art.gd anchors at y=512. The punk
# canvas is not downsampled and is anchored at y=235.
JOE_FOOT_ANCHOR_Y = 539.0
PUNK_FOOT_ANCHOR_Y = 235.0


class FrameMeasure:
    def __init__(
        self,
        character: str,
        relative_path: str,
        visible_extent: int,
        runtime_height: float,
        canvas: tuple[int, int],
    ) -> None:
        self.character = character
        self.relative_path = relative_path
        self.visible_extent = visible_extent
        self.runtime_height = runtime_height
        self.canvas = canvas

    def as_dict(self) -> dict[str, Any]:
        return {
            "character": self.character,
            "frame": self.relative_path,
            "visible_extent_canvas_px": self.visible_extent,
            "visible_extent_1080p_game_units": round(self.runtime_height, 6),
            "canvas_px": [self.canvas[0], self.canvas[1]],
        }


def _png_paths(directory: Path) -> list[Path]:
    if not directory.is_dir():
        raise FileNotFoundError(f"Missing processed frame directory: {directory}")
    return sorted(path for path in directory.rglob("*.png") if path.is_file())


def _visible_bounds(image: Image.Image) -> tuple[int, int, int, int]:
    alpha = np.asarray(image.convert("RGBA"), dtype=np.uint8)[:, :, 3]
    ys, xs = np.where(alpha >= ALPHA_THRESHOLD)
    if len(xs) == 0 or len(ys) == 0:
        raise ValueError("A processed character frame contains no visible pixels")
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def _align_second_jab_reaction(root: Path, *, apply: bool) -> int:
    """Center the second light-stun pose on the first without changing feet/canvas."""
    first_path = root / "reactions" / "light_stun" / "000.png"
    second_path = root / "reactions" / "light_stun" / "001.png"
    if not first_path.is_file() or not second_path.is_file():
        raise FileNotFoundError("Both light-stun reaction frames are required for alignment")
    with Image.open(first_path) as first_opened, Image.open(second_path) as second_opened:
        first = first_opened.convert("RGBA")
        second = second_opened.convert("RGBA")
    if first.size != PUNK_CANVAS_SIZE or second.size != PUNK_CANVAS_SIZE:
        raise ValueError(
            "Light-stun frames must retain the 372x241 canvas; "
            f"got {first.size} and {second.size}"
        )
    first_bounds = _visible_bounds(first)
    second_bounds = _visible_bounds(second)
    first_center = (first_bounds[0] + first_bounds[2]) * 0.5
    second_center = (second_bounds[0] + second_bounds[2]) * 0.5
    shift_x = int(round(first_center - second_center))
    if shift_x == 0:
        return 0

    if second_bounds[0] + shift_x < 0 or second_bounds[2] + shift_x > second.width:
        raise ValueError(f"Recentered second-jab pose would clip horizontally by {shift_x}px")
    if not apply:
        return shift_x

    pixels = np.asarray(second, dtype=np.uint8)
    shifted = np.zeros_like(pixels)
    if shift_x > 0:
        shifted[:, shift_x:, :] = pixels[:, :second.width - shift_x, :]
    else:
        shifted[:, :second.width + shift_x, :] = pixels[:, -shift_x:, :]
    result = Image.fromarray(shifted, mode="RGBA")
    shifted_bounds = _visible_bounds(result)
    if (
        shifted_bounds[1] != second_bounds[1]
        or shifted_bounds[3] != second_bounds[3]
        or shifted_bounds[2] - shifted_bounds[0] != second_bounds[2] - second_bounds[0]
    ):
        raise RuntimeError("Reaction-frame alignment changed its vertical bounds or width")
    result.save(second_path, optimize=True)
    return shift_x


def _godot_import_scale(canvas: tuple[int, int]) -> float:
    return min(1.0, GODOT_TEXTURE_SIZE_LIMIT / float(max(canvas)))


def _measure_frame(
    character: str,
    relative_path: str,
    image: Image.Image,
    sprite_scale: float,
) -> FrameMeasure:
    bounds = _visible_bounds(image)
    canvas = image.size
    visible_width = bounds[2] - bounds[0]
    visible_height = bounds[3] - bounds[1]
    # Measuring the long axis is equivalent to turning a horizontal/prone pose
    # upright before comparing its character height.
    visible_extent = max(visible_width, visible_height)
    runtime_height = (
        visible_extent
        * _godot_import_scale(canvas)
        * sprite_scale
        * CHARACTER_SIZE_MULTIPLIER
    )
    return FrameMeasure(
        character, relative_path, visible_extent, runtime_height, canvas
    )


def _collect_measurements() -> tuple[list[FrameMeasure], list[Path], list[Path], list[Path]]:
    joe_source_paths = _png_paths(JOE_SOURCE_DIR)
    joe_runtime_paths = _png_paths(JOE_RUNTIME_DIR)
    punk_paths = _png_paths(PUNK_RUNTIME_DIR)
    if not joe_source_paths or not joe_runtime_paths or not punk_paths:
        raise ValueError("Joe source/runtime and enemy runtime frames are all required")

    source_by_name = {p.relative_to(JOE_SOURCE_DIR).as_posix(): p for p in joe_source_paths}
    runtime_by_name = {p.relative_to(JOE_RUNTIME_DIR).as_posix(): p for p in joe_runtime_paths}
    if source_by_name.keys() != runtime_by_name.keys():
        missing_runtime = sorted(source_by_name.keys() - runtime_by_name.keys())
        missing_source = sorted(runtime_by_name.keys() - source_by_name.keys())
        raise ValueError(
            "Joe processed and palette frame sets differ; "
            f"missing runtime={missing_runtime}, missing processed={missing_source}"
        )

    measures: list[FrameMeasure] = []
    for relative_path in sorted(source_by_name):
        source_path = source_by_name[relative_path]
        runtime_path = runtime_by_name[relative_path]
        with Image.open(source_path) as source, Image.open(runtime_path) as runtime:
            source_rgba = source.convert("RGBA")
            runtime_rgba = runtime.convert("RGBA")
            if source_rgba.size != JOE_CANVAS_SIZE or runtime_rgba.size != JOE_CANVAS_SIZE:
                raise ValueError(
                    f"Joe frame {relative_path} must keep its {JOE_CANVAS_SIZE} canvas; "
                    f"got {source_rgba.size} and {runtime_rgba.size}"
                )
            if not np.array_equal(
                np.asarray(source_rgba)[:, :, 3],
                np.asarray(runtime_rgba)[:, :, 3],
            ):
                raise ValueError(
                    f"Joe source/runtime alpha differs for {relative_path}; "
                    "refresh the Joe palette before comparing its processed/runtime geometry"
                )
            measures.append(
                _measure_frame("joe", relative_path, runtime_rgba, JOE_SPRITE_SCALE)
            )

    for path in punk_paths:
        relative_path = path.relative_to(PUNK_RUNTIME_DIR).as_posix()
        with Image.open(path) as opened:
            image = opened.convert("RGBA")
            if image.size != PUNK_CANVAS_SIZE:
                raise ValueError(
                    f"Enemy frame {relative_path} must keep its {PUNK_CANVAS_SIZE} canvas; "
                    f"got {image.size}"
                )
            measures.append(
                _measure_frame("enemy_punk", relative_path, image, PUNK_SPRITE_SCALE)
            )

    return measures, joe_source_paths, joe_runtime_paths, punk_paths


def _extreme(measures: list[FrameMeasure], *, largest: bool) -> FrameMeasure:
    key = lambda item: item.runtime_height
    return (max if largest else min)(measures, key=key)


def _summary(measures: list[FrameMeasure]) -> dict[str, Any]:
    smallest = _extreme(measures, largest=False)
    tallest = _extreme(measures, largest=True)
    return {
        "smallest_pose": smallest.as_dict(),
        "tallest_pose": tallest.as_dict(),
    }


def _scaled_about_anchor(image: Image.Image, factor: float, anchor_y: float) -> Image.Image:
    """Uniform nearest-neighbour scale around the canvas center and foot anchor."""
    rgba = image.convert("RGBA")
    inverse = 1.0 / factor
    anchor_x = rgba.width / 2.0
    transform = (
        inverse,
        0.0,
        anchor_x * (1.0 - inverse),
        0.0,
        inverse,
        anchor_y * (1.0 - inverse),
    )
    scaled = rgba.transform(
        rgba.size,
        Image.Transform.AFFINE,
        transform,
        resample=Image.Resampling.NEAREST,
        fillcolor=(0, 0, 0, 0),
    )
    if scaled.size != image.size:
        raise RuntimeError("Punk sprite scaling changed a frame canvas")
    return scaled


def _read_existing_manifest() -> dict[str, Any] | None:
    if not MANIFEST_FILE.is_file():
        return None
    try:
        data = json.loads(MANIFEST_FILE.read_text(encoding="utf-8"))
    except (json.JSONDecodeError, OSError) as error:
        raise ValueError(f"Could not read shared scale manifest: {error}") from error
    return data if isinstance(data, dict) else None


def _manifest_factor(manifest: dict[str, Any] | None) -> float | None:
    if not manifest:
        return None
    value = manifest.get("scale_factor")
    if not isinstance(value, (int, float)) or not np.isfinite(value) or value <= 0:
        return None
    return float(value)


def _current_manifest_factor(manifest: dict[str, Any] | None) -> float | None:
    if not manifest or float(manifest.get("target_height_px_1080p", -1.0)) != TARGET_HEIGHT_PX:
        return None
    return _manifest_factor(manifest)


def _manifest_output_matches_current(
    manifest: dict[str, Any] | None,
    measures: list[FrameMeasure],
) -> bool:
    """Detect whether inputs are the last scaled output, not a fresh rebuild."""
    if not manifest:
        return False
    try:
        previous = manifest["post_scale"]["tallest_pose"]
        expected = previous.get(
            "visible_extent_canvas_px",
            previous.get("visible_height_canvas_px"),
        )
        character = previous["character"]
        relative_path = previous["frame"]
    except (KeyError, TypeError):
        return False
    if not isinstance(expected, (int, float)):
        return False
    current = next(
        (
            measure for measure in measures
            if measure.character == character and measure.relative_path == relative_path
        ),
        None,
    )
    return current is not None and abs(current.visible_extent - float(expected)) <= 1.0


def _staged_path(stage_root: Path, key: str, root: Path, path: Path) -> Path:
    return stage_root / key / path.relative_to(root)


def _stage_root_measurements(
    staged_root: Path,
    original_root: Path,
    character: str,
    sprite_scale: float,
) -> list[FrameMeasure]:
    measures: list[FrameMeasure] = []
    for path in _png_paths(staged_root):
        relative = path.relative_to(staged_root).as_posix()
        with Image.open(path) as opened:
            image = opened.convert("RGBA")
            measures.append(_measure_frame(character, relative, image, sprite_scale))
    if len(measures) != len(_png_paths(original_root)):
        raise RuntimeError(f"Staging lost one or more {character} PNG frames")
    return measures


def _validate_joe_alpha_pair(source_root: Path, runtime_root: Path) -> None:
    source_by_name = {
        path.relative_to(source_root).as_posix(): path for path in _png_paths(source_root)
    }
    runtime_by_name = {
        path.relative_to(runtime_root).as_posix(): path for path in _png_paths(runtime_root)
    }
    if source_by_name.keys() != runtime_by_name.keys():
        raise RuntimeError("Joe staging and runtime frame lists changed during size scaling")
    for relative_path, source_path in source_by_name.items():
        with Image.open(source_path) as source, Image.open(runtime_by_name[relative_path]) as runtime:
            source_rgba = source.convert("RGBA")
            runtime_rgba = runtime.convert("RGBA")
            if source_rgba.size != JOE_CANVAS_SIZE or runtime_rgba.size != JOE_CANVAS_SIZE:
                raise RuntimeError(f"Joe frame canvas changed for {relative_path}")
            if not np.array_equal(
                np.asarray(source_rgba)[:, :, 3],
                np.asarray(runtime_rgba)[:, :, 3],
            ):
                raise RuntimeError(f"Joe staging/runtime alpha diverged for {relative_path}")


def _manifest(
    factor: float,
    punk_pre: list[FrameMeasure],
    punk_post: list[FrameMeasure],
    joe_reference: list[FrameMeasure],
    frame_counts: dict[str, int],
) -> dict[str, Any]:
    return {
        "target_height_px_1080p": TARGET_HEIGHT_PX,
        "target_height_game_units": TARGET_HEIGHT_PX,
        "scale_factor": factor,
        "scale_percent": factor * 100.0,
        "measurement": "longest dimension of visible alpha bounds (alpha >= 1), as if horizontal poses were rotated upright; measured in 1920x1080 logical game units",
        "scale_scope": "enemy_punk_only",
        "application": "uniform nearest-neighbour scaling for enemy-punk PNGs only, centered horizontally about the fixed feet anchor; Joe PNG sizes stay at source-pipeline geometry",
        "joe_size_policy": "source_pipeline_geometry",
        "joe_source_pipeline_reference": _summary(joe_reference),
        "character_size_multiplier": CHARACTER_SIZE_MULTIPLIER,
        "depth_lane_zoom": "disabled; lane position affects y-sorting only",
        "raw_animation_sources_modified": False,
        "runtime_sprite_scales_unchanged": {
            "joe": JOE_SPRITE_SCALE,
            "enemy_punk": PUNK_SPRITE_SCALE,
        },
        "godot_texture_size_limit_px": GODOT_TEXTURE_SIZE_LIMIT,
        "canvases_preserved": {
            "joe": [JOE_CANVAS_SIZE[0], JOE_CANVAS_SIZE[1]],
            "enemy_punk": [PUNK_CANVAS_SIZE[0], PUNK_CANVAS_SIZE[1]],
        },
        "feet_anchors_source_canvas_y": {
            "joe": JOE_FOOT_ANCHOR_Y,
            "enemy_punk": PUNK_FOOT_ANCHOR_Y,
        },
        "frame_counts": frame_counts,
        "pre_scale": _summary(punk_pre),
        "post_scale": _summary(punk_post),
    }


def _write_manifest(data: dict[str, Any]) -> None:
    MANIFEST_FILE.parent.mkdir(parents=True, exist_ok=True)
    temporary = MANIFEST_FILE.with_suffix(".json.tmp")
    temporary.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    os.replace(temporary, MANIFEST_FILE)


def _check(target_height: float) -> None:
    manifest = _read_existing_manifest()
    if manifest is None:
        raise FileNotFoundError(
            f"Missing {MANIFEST_FILE}; run tools/normalize_game_sprite_scale.py first"
        )
    if float(manifest.get("target_height_px_1080p", -1.0)) != target_height:
        raise ValueError(
            "Punk sprite-size manifest has a different target height; "
            f"expected {target_height:g} logical game units"
        )
    if manifest.get("scale_scope") != "enemy_punk_only":
        raise ValueError("Manifest must state that the scale applies to enemy-punk PNGs only")
    if manifest.get("joe_size_policy") != "source_pipeline_geometry":
        raise ValueError("Manifest must state that Joe retains source-pipeline PNG sizes")

    alignment_shift = _align_second_jab_reaction(PUNK_RUNTIME_DIR, apply=False)
    if alignment_shift != 0:
        raise ValueError(
            f"Second-jab reaction needs a {alignment_shift:+d}px horizontal correction; "
            "run tools/normalize_game_sprite_scale.py to recenter it"
        )
    measures, joe_source, joe_runtime, punk = _collect_measurements()
    punk_measures = [measure for measure in measures if measure.character == "enemy_punk"]
    joe_measures = [measure for measure in measures if measure.character == "joe"]
    current = _summary(punk_measures)
    punk_tallest = _extreme(punk_measures, largest=True)
    joe_tallest = _extreme(joe_measures, largest=True)
    if punk_tallest.runtime_height > target_height + 0.5:
        raise ValueError(
            f"Tallest punk pose is {punk_tallest.runtime_height:.3f} game units, "
            f"over the {target_height:g}-unit cap"
        )
    if punk_tallest.runtime_height < target_height - 1.5:
        raise ValueError(
            f"Tallest punk pose is only {punk_tallest.runtime_height:.3f} game units; "
            f"expected it within 1.5 units of {target_height:g}"
        )
    _validate_joe_alpha_pair(JOE_SOURCE_DIR, JOE_RUNTIME_DIR)
    expected_counts = manifest.get("frame_counts", {})
    actual_counts = {
        "joe_processed": len(joe_source),
        "joe_runtime": len(joe_runtime),
        "enemy_punk": len(punk),
    }
    if expected_counts and expected_counts != actual_counts:
        raise ValueError(
            f"Frame count changed since scaling: manifest={expected_counts}, "
            f"current={actual_counts}"
        )
    factor = _current_manifest_factor(manifest)
    if factor is None:
        raise ValueError("Punk sprite-size manifest has no valid exact scale factor")
    print(
        f"PUNK_SPRITE_SCALE_OK: target={target_height:g} game units, "
        f"factor={factor:.12f} ({factor * 100.0:.8f}%), "
        f"tallest punk={punk_tallest.runtime_height:.3f} units, "
        f"Joe retained at {joe_tallest.runtime_height:.3f} units "
        f"({joe_tallest.relative_path}); frames={actual_counts}"
    )
    print("  punk extrema:", json.dumps(current, sort_keys=True))
    print("PUNK_JAB_REACTION_ALIGNMENT_OK: light-stun frames share a visible alpha center")


def main() -> int:
    parser = ArgumentParser(description=__doc__)
    parser.add_argument(
        "--target-height",
        type=float,
        default=TARGET_HEIGHT_PX,
        help="maximum oriented punk extent in 1920x1080 logical game units (default: 223)",
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="verify punk target sizing and Joe's unchanged source-pipeline geometry",
    )
    args = parser.parse_args()
    if not np.isfinite(args.target_height) or args.target_height <= 0:
        parser.error("--target-height must be a positive finite number")
    if args.check:
        _check(args.target_height)
        return 0

    all_pre_measures, joe_source_paths, joe_runtime_paths, punk_paths = _collect_measurements()
    joe_reference = [measure for measure in all_pre_measures if measure.character == "joe"]
    punk_pre = [measure for measure in all_pre_measures if measure.character == "enemy_punk"]
    if not punk_pre:
        raise ValueError("No enemy-punk PNGs were available for size normalization")
    pre_max = _extreme(punk_pre, largest=True)
    pre_min = _extreme(punk_pre, largest=False)
    existing_manifest = _read_existing_manifest()
    existing_factor = _current_manifest_factor(existing_manifest)
    previous_factor = (
        _manifest_factor(existing_manifest)
        if _manifest_output_matches_current(existing_manifest, punk_pre)
        else None
    )
    frame_counts = {
        "joe_processed": len(joe_source_paths),
        "joe_runtime": len(joe_runtime_paths),
        "enemy_punk": len(punk_paths),
    }

    # Repeated runs leave the punk output intact and refresh the manifest policy.
    # Joe is deliberately excluded from this normalizer.
    if (
        existing_factor is not None
        and pre_max.runtime_height <= args.target_height + 0.5
        and pre_max.runtime_height >= args.target_height - 1.5
    ):
        alignment_shift = _align_second_jab_reaction(PUNK_RUNTIME_DIR, apply=True)
        if alignment_shift != 0:
            print(
                "PUNK_JAB_REACTION_RECENTERED: shifted second-jab pose "
                f"{alignment_shift:+d}px; 372x241 canvas and y=235 feet preserved"
            )
        manifest = _manifest(existing_factor, punk_pre, punk_pre, joe_reference, frame_counts)
        manifest["incremental_scale_factor"] = 1.0
        manifest["previous_factor_carried_forward"] = existing_factor
        _write_manifest(manifest)
        print(
            f"PUNK_SPRITE_SCALE_ALREADY_OK: target={args.target_height:g} game units, "
            f"factor={existing_factor:.12f}, tallest={pre_max.runtime_height:.3f}; "
            "Joe PNGs left unchanged"
        )
        return 0

    incremental_factor = args.target_height / pre_max.runtime_height
    if not np.isfinite(incremental_factor) or incremental_factor <= 0:
        raise ValueError(
            f"Invalid punk sprite-scale ratio: {args.target_height}/{pre_max.runtime_height}"
        )
    cumulative_factor = incremental_factor * (previous_factor or 1.0)

    frame_roots = [
        ("enemy_punk", PUNK_RUNTIME_DIR, punk_paths, PUNK_FOOT_ANCHOR_Y),
    ]

    # Stage the punk transformation first. Joe PNGs are never written by this pass.
    with tempfile.TemporaryDirectory(prefix=".punk-sprite-scale-", dir=ROOT) as temp_name:
        stage_root = Path(temp_name)
        staged_files: list[tuple[Path, Path]] = []
        for key, root, paths, anchor_y in frame_roots:
            for path in paths:
                relative_path = path.relative_to(root)
                staged_path = _staged_path(stage_root, key, root, path)
                staged_path.parent.mkdir(parents=True, exist_ok=True)
                with Image.open(path) as opened:
                    original = opened.convert("RGBA")
                    scaled = _scaled_about_anchor(original, incremental_factor, anchor_y)
                    if scaled.size != original.size:
                        raise RuntimeError(f"Canvas changed for {path.relative_to(ROOT)}")
                    scaled.save(staged_path, format="PNG", optimize=True)
                staged_files.append((staged_path, path))

        alignment_shift = _align_second_jab_reaction(
            stage_root / "enemy_punk", apply=True
        )
        if alignment_shift != 0:
            print(
                "PUNK_JAB_REACTION_RECENTERED: shifted second-jab pose "
                f"{alignment_shift:+d}px; 372x241 canvas and y=235 feet preserved"
            )

        staged_measures: list[FrameMeasure] = []
        for key, root, paths, _anchor_y in frame_roots:
            staged_measures.extend(
                _stage_root_measurements(
                    stage_root / key,
                    root,
                    "enemy_punk",
                    PUNK_SPRITE_SCALE,
                )
            )

        post_max = _extreme(staged_measures, largest=True)
        post_min = _extreme(staged_measures, largest=False)
        if post_max.runtime_height > args.target_height + 0.5:
            raise RuntimeError(
                f"Scaled tallest punk pose would still be {post_max.runtime_height:.3f} game units, "
                f"over the {args.target_height:g}-unit cap"
            )
        if post_max.runtime_height < args.target_height - 1.5:
            raise RuntimeError(
                f"Scaled tallest punk pose would be {post_max.runtime_height:.3f} game units; "
                "raster rounding exceeded the 1.5-unit target tolerance"
            )

        for staged_path, output_path in staged_files:
            os.replace(staged_path, output_path)

    manifest = _manifest(cumulative_factor, punk_pre, staged_measures, joe_reference, frame_counts)
    manifest["incremental_scale_factor"] = incremental_factor
    manifest["previous_factor_carried_forward"] = previous_factor or 1.0
    _write_manifest(manifest)
    print(
        f"PUNK_SPRITE_SCALE_APPLIED: target={args.target_height:g} game units; "
        f"smallest_before={pre_min.runtime_height:.3f} units "
        f"({pre_min.relative_path}); tallest_before={pre_max.runtime_height:.3f} units "
        f"({pre_max.relative_path}); incremental_factor={incremental_factor:.12f}; "
        f"cumulative_factor={cumulative_factor:.12f} "
        f"({cumulative_factor * 100.0:.8f}%); "
        f"tallest_after={post_max.runtime_height:.3f} units; "
        f"smallest_after={post_min.runtime_height:.3f} units; frames={frame_counts}"
    )
    print(
        f"Canvas sizes unchanged: Joe={JOE_CANVAS_SIZE}, enemy punk={PUNK_CANVAS_SIZE}; "
        "Joe source-pipeline geometry, runtime scales, and animation timing untouched."
    )
    print(f"Wrote {MANIFEST_FILE.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
