#!/usr/bin/env python3
"""Build consistent 307x539 frames from animations/joe without clipping art.

The tested existing character processor handles background cleanup, alpha
hardening, per-clip scale normalization, and pose stabilization. Its outputs
are staged outside the project, then used to regenerate a shared 307x539
runtime set. Raw source art remains untouched; the active SpriteFrames resource
and import settings are carried forward while obsolete reference poses are removed.
"""
from __future__ import annotations

import importlib.util
import json
import os
import shutil
import sys
import tempfile
from pathlib import Path

from PIL import Image
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
TOOLS = ROOT / "tools"
OUT = ROOT / "assets" / "characters" / "joe_307x539"
FRAME_SIZE = (307, 539)
PROCESS_TARGET_H = 300
WALK_OVERALL_SCALE = 1.03 * 1.03 * 0.98  # prior uniform walk-size adjustments
WALK_WIDTH_MULTIPLIER = 1.10 * 1.03  # preserve earlier +10% width fix and +3% thickness
WALK_HEIGHT_ONLY_SCALE = 0.98  # existing 2% height correction, no width change
WALK_THICKNESS_SCALE = 0.90  # new: 10% thinner horizontally, height and feet unchanged
SKIN_HEAD_BAND_HEIGHT = 64  # scaled equivalent of the legacy 60px head zone
MARKER = ".generated_by_prep_sprites"


def drop_source_reference_animation(resource_text: str) -> str:
    """Remove generated review-only poses from an existing SpriteFrames file."""
    source_prefix = "res://" + OUT.relative_to(ROOT).as_posix() + "/source/"
    resource_text = "".join(
        line for line in resource_text.splitlines(keepends=True)
        if not (line.startswith("[ext_resource") and source_prefix in line)
    )

    animation_key = "animations = ["
    animation_pos = resource_text.find(animation_key)
    if animation_pos < 0:
        raise ValueError("SpriteFrames resource has no animations array")
    array_start = resource_text.find("[", animation_pos)
    square_depth = 1
    curly_depth = 0
    item_start = None
    items: list[str] = []
    array_end = None
    in_string = False
    escaped = False

    for index in range(array_start + 1, len(resource_text)):
        char = resource_text[index]
        if in_string:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
            continue
        if char == '"':
            in_string = True
        elif char == "[":
            square_depth += 1
        elif char == "]":
            if square_depth == 1 and curly_depth == 0:
                array_end = index
                break
            square_depth -= 1
        elif char == "{":
            if square_depth == 1 and curly_depth == 0:
                item_start = index
            curly_depth += 1
        elif char == "}":
            curly_depth -= 1
            if square_depth == 1 and curly_depth == 0 and item_start is not None:
                items.append(resource_text[item_start:index + 1])
                item_start = None

    if array_end is None or square_depth != 1 or curly_depth != 0:
        raise ValueError("Could not parse SpriteFrames animations array")
    kept_items = [
        item for item in items
        if '"name": &"source_reference"' not in item
    ]
    if len(kept_items) != len(items):
        replacement = "["
        if kept_items:
            replacement += "\n" + ",\n".join(kept_items) + "\n"
        replacement += "]"
        resource_text = (
            resource_text[:array_start] + replacement + resource_text[array_end + 1:]
        )

    ext_resource_count = sum(
        line.startswith("[ext_resource") for line in resource_text.splitlines()
    )
    header_end = resource_text.find("\n")
    if header_end < 0:
        raise ValueError("SpriteFrames resource has no header line")
    header = resource_text[:header_end]
    load_steps_key = "load_steps="
    load_steps_start = header.find(load_steps_key)
    if load_steps_start < 0:
        raise ValueError("SpriteFrames resource header has no load_steps")
    digits_start = load_steps_start + len(load_steps_key)
    digits_end = digits_start
    while digits_end < len(header) and header[digits_end].isdigit():
        digits_end += 1
    if digits_end == digits_start:
        raise ValueError("SpriteFrames resource header has invalid load_steps")
    header = header[:digits_start] + str(ext_resource_count + 1) + header[digits_end:]
    return header + resource_text[header_end:]


def load_processor():
    spec = importlib.util.spec_from_file_location("joe_character_processor", TOOLS / "process_character.py")
    if spec is None or spec.loader is None:
        raise RuntimeError("Could not load tools/process_character.py")
    module = importlib.util.module_from_spec(spec)
    write_bytecode = sys.dont_write_bytecode
    sys.dont_write_bytecode = True
    try:
        spec.loader.exec_module(module)
    finally:
        sys.dont_write_bytecode = write_bytecode
    return module


def fit_to_canvas(image: Image.Image, *, fill_height: bool = False) -> Image.Image:
    """Uniformly fit a cleaned crop in 307x539 and anchor it bottom-center."""
    image = image.convert("RGBA")
    max_w, max_h = FRAME_SIZE
    if fill_height:
        scale = max_h / max(image.height, 1)
        if image.width * scale > max_w:
            scale = max_w / max(image.width, 1)
    else:
        scale = min(max_w / max(image.width, 1), max_h / max(image.height, 1))
    w = max(1, round(image.width * scale))
    h = max(1, round(image.height * scale))
    if (w, h) != image.size:
        image = image.resize((w, h), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", FRAME_SIZE, (0, 0, 0, 0))
    canvas.alpha_composite(image, ((max_w - w) // 2, max_h - h))
    return canvas


def scale_walk_body_height_only(image: Image.Image, factor: float) -> Image.Image:
    """Scale visible walk art vertically only; preserve x bounds and feet."""
    image = image.convert("RGBA")
    alpha = np.asarray(image)[..., 3]
    ys, xs = np.nonzero(alpha > 0)
    if len(xs) == 0 or len(ys) == 0:
        return image
    left, right = int(xs.min()), int(xs.max()) + 1
    top, bottom = int(ys.min()), int(ys.max()) + 1
    body = image.crop((left, top, right, bottom))
    height = max(1, round(body.height * factor))
    if height == body.height:
        return image
    resized = body.resize((body.width, height), Image.Resampling.LANCZOS)
    out = Image.new("RGBA", image.size, (0, 0, 0, 0))
    out.alpha_composite(resized, (left, bottom - height))
    return out


def scale_walk_body_thickness(image: Image.Image, factor: float) -> Image.Image:
    """Compress Joe's walk art horizontally around a fixed canvas-center pivot."""
    if not 0.0 < factor <= 1.0:
        raise ValueError(f"Walk thickness scale must be in (0, 1], got {factor}")
    rgba = image.convert("RGBA")
    pixels = np.asarray(rgba, dtype=np.uint8)
    _, width = pixels.shape[:2]
    anchor_x = (width - 1) / 2.0
    source_x = np.arange(width, dtype=np.float32)
    destination_x = np.floor(anchor_x + (source_x - anchor_x) * factor + 0.5).astype(np.int32)
    narrowed = np.zeros_like(pixels)
    for x, target_x in enumerate(destination_x):
        visible_rows = pixels[:, x, 3] > 0
        narrowed[visible_rows, target_x, :] = pixels[visible_rows, x, :]
    result = Image.fromarray(narrowed, mode="RGBA")
    if result.size != image.size:
        raise RuntimeError("Walk thickness adjustment changed the PNG canvas")
    return result


def build_combo_head_kick(processor, output_dir: Path) -> dict[str, object]:
    """Normalize the six-frame grounded combo kick to Joe's shared canvas.

    Source frame 6 has a different canvas and scale from frames 1–5. Align it
    to the other poses' median body height, horizontal center, and foot line
    before applying one shared pose crop and the normal 300px target height.
    """
    source_dir = ROOT / "animations" / "joe" / "head kick"
    frame_paths = sorted(
        source_dir.glob("*.png"), key=lambda path: int(path.stem)
    )
    expected_names = [str(index) for index in range(1, 7)]
    if [path.stem for path in frame_paths] != expected_names:
        raise RuntimeError(
            "Ground combo head kick requires source frames 1–6 in "
            f"{source_dir}; found {[path.name for path in frame_paths]}"
        )

    cleaned_frames: list[Image.Image] = []
    boxes: list[tuple[int, int, int, int]] = []
    for path in frame_paths:
        with Image.open(path) as source:
            frame = processor.keep_largest_component(
                processor.harden_alpha(source.convert("RGBA"))
            )
        box = processor.content_bbox(frame, alpha_min=64, min_count=6)
        cleaned_frames.append(frame)
        boxes.append(box)

    source_sizes = [frame.size for frame in cleaned_frames]
    common_size = max(set(source_sizes), key=source_sizes.count)
    reference_frames = [
        (box, frame.size) for box, frame in zip(boxes, cleaned_frames)
        if frame.size == common_size
    ]
    if len(reference_frames) < 2:
        raise RuntimeError("At least two combo-kick frames must share a source canvas")
    reference_height = float(np.median([
        box[3] - box[1] for box, _size in reference_frames
    ]))
    reference_center_x = float(np.median([
        (box[0] + box[2]) * 0.5 for box, _size in reference_frames
    ]))
    reference_foot_y = float(np.median([
        box[3] for box, _size in reference_frames
    ]))

    aligned_frames: list[Image.Image] = []
    common_width, common_height = common_size
    for frame, box in zip(cleaned_frames, boxes):
        if frame.size != common_size:
            crop = frame.crop(box)
            scale = reference_height / float(max(crop.height, 1))
            resized = crop.resize((
                max(1, round(crop.width * scale)),
                max(1, round(crop.height * scale)),
            ), Image.Resampling.LANCZOS)
            x = round(reference_center_x - resized.width * 0.5)
            y = round(reference_foot_y - resized.height)
            if x < 0 or y < 0 or x + resized.width > common_width or y + resized.height > common_height:
                raise RuntimeError("Rescaled combo-kick frame would clip on the shared source canvas")
            aligned = Image.new("RGBA", common_size, (0, 0, 0, 0))
            aligned.alpha_composite(resized, (x, y))
            frame = aligned
        aligned_frames.append(frame)

    aligned_boxes = [
        processor.content_bbox(frame, alpha_min=64, min_count=6)
        for frame in aligned_frames
    ]
    union = (
        min(box[0] for box in aligned_boxes),
        min(box[1] for box in aligned_boxes),
        max(box[2] for box in aligned_boxes),
        max(box[3] for box in aligned_boxes),
    )
    crop_width = union[2] - union[0]
    crop_height = union[3] - union[1]
    scale = PROCESS_TARGET_H / float(max(crop_height, 1))
    scaled_width = int(np.ceil(crop_width * scale))
    if scaled_width > FRAME_SIZE[0]:
        raise RuntimeError(
            f"Ground combo head-kick crop requires {scaled_width}px width, "
            f"exceeding Joe's {FRAME_SIZE[0]}px canvas"
        )

    output_dir.mkdir(parents=True, exist_ok=True)
    for index, frame in enumerate(aligned_frames):
        canvas = Image.new("RGBA", FRAME_SIZE, (0, 0, 0, 0))
        processor.paste(
            canvas, frame.crop(union), scale, FRAME_SIZE[0] // 2,
            sharpen_pct=processor.ANIMATION_SHARPEN_PCT,
        )
        canvas.save(output_dir / f"{index:03d}.png", optimize=True)
    print(
        "COMBO_HEAD_KICK_PROCESSED: 6 frames, frame 4 peak, "
        f"source union={union}, aligned source canvas={common_size}"
    )
    return {
        "source_folder": "animations/joe/head kick",
        "source_frames": [1, 2, 3, 4, 5, 6],
        "peak_source_frame": 4,
        "peak_hold_seconds": 0.25,
        "move_duration_seconds": 0.52,
        "active_window_seconds": [0.16, 0.31],
    }


def match_skin_to_walk_reference(processor) -> dict[str, object]:
    """Use the processed walk cycle as the skin-tone reference for every clip.

    Joe's walk frames are left untouched here. Other generated poses receive a
    per-channel gain on the existing skin mask, preserving local shading,
    clothing, alpha, and pose geometry while matching the walk's head-zone
    median RGB.
    """
    walk_paths = sorted((OUT / "walk").glob("*.png"))
    if not walk_paths:
        raise RuntimeError("Joe's walking frames are required as the palette reference")

    reference_samples = []
    for path in walk_paths:
        original = np.asarray(Image.open(path).convert("RGBA"))
        rgba = original.astype(float)
        skin_mask = processor._skin_mask(rgba)
        box = processor.content_bbox(Image.fromarray(original), alpha_min=40, min_count=4)
        head_mask = skin_mask.copy()
        head_mask[:box[1], :] = False
        head_mask[box[1] + SKIN_HEAD_BAND_HEIGHT:, :] = False
        head_pixels = rgba[..., :3][head_mask]
        if len(head_pixels) < 50:
            raise RuntimeError(f"Not enough walking head-skin pixels in {path.name}")
        reference_samples.append(head_pixels)
    target_median = np.median(np.concatenate(reference_samples, axis=0), axis=0)

    frames_matched = 0
    largest_delta = 0.0
    for path in sorted(OUT.rglob("*.png")):
        relative = path.relative_to(OUT)
        if relative.parts[0] in ("walk", "source") or path.name == "shadow.png":
            continue
        original = np.asarray(Image.open(path).convert("RGBA")).copy()
        rgba = original.astype(float)
        skin_mask = processor._skin_mask(rgba)
        if int(skin_mask.sum()) < 50:
            continue
        box = processor.content_bbox(Image.fromarray(original), alpha_min=40, min_count=4)
        head_mask = skin_mask.copy()
        head_mask[:box[1], :] = False
        head_mask[box[1] + SKIN_HEAD_BAND_HEIGHT:, :] = False
        head_pixels = rgba[..., :3][head_mask]
        measure_mask = head_mask if len(head_pixels) >= 50 else skin_mask
        current_pixels = rgba[..., :3][measure_mask]
        if len(current_pixels) < 50:
            continue
        current_median = np.median(current_pixels, axis=0)
        gain = target_median / np.maximum(current_median, 1.0)
        rgba[..., :3][skin_mask] = np.clip(rgba[..., :3][skin_mask] * gain, 0.0, 255.0)
        corrected = np.clip(rgba, 0.0, 255.0).astype(np.uint8)
        if not np.array_equal(corrected[..., 3], original[..., 3]):
            raise RuntimeError(f"Skin correction changed alpha in {relative.as_posix()}")
        Image.fromarray(corrected, "RGBA").save(path, optimize=True)
        corrected_median = np.median(corrected[..., :3][measure_mask], axis=0)
        largest_delta = max(largest_delta, float(np.abs(corrected_median - target_median).max()))
        frames_matched += 1

    if frames_matched == 0:
        raise RuntimeError("No Joe frames could be matched to the walking skin reference")
    if largest_delta > 2.0:
        raise RuntimeError(
            f"Joe skin median did not converge to walking reference "
            f"(max delta {largest_delta:.2f})"
        )
    print(
        "WALK_REFERENCE_SKIN_MATCH: ", frames_matched,
        " non-walk frames; reference median RGB ",
        np.round(target_median, 1).tolist(),
        "; max post-match delta ", round(largest_delta, 2),
    )
    return {
        "frames": float(frames_matched),
        "max_median_rgb_delta": round(largest_delta, 2),
        "reference_median_rgb": np.round(target_median, 1).tolist(),
    }
def main() -> int:
    if OUT.exists() and not (OUT / MARKER).is_file():
        raise RuntimeError(f"Refusing to replace unmarked output directory: {OUT}")
    saved_frames_resource = None
    saved_import_sidecars: dict[Path, bytes] = {}
    if OUT.exists():
        for sidecar in OUT.rglob("*.png.import"):
            relative = sidecar.relative_to(OUT)
            image_relative = relative.with_suffix("")
            if "source" not in relative.parts and (OUT / image_relative).is_file():
                saved_import_sidecars[relative] = sidecar.read_bytes()
        frames_path = OUT / "joe_frames.tres"
        if frames_path.is_file():
            clean_resource = drop_source_reference_animation(
                frames_path.read_text(encoding="utf-8")
            )
            saved_frames_resource = clean_resource.encode("utf-8")

    processor = load_processor()
    with tempfile.TemporaryDirectory(prefix="joe-prep-sprites-") as temp_name:
        stage = Path(temp_name)
        processor.OUT_ROOT = str(stage / "processed")
        processor.TARGET_H = PROCESS_TARGET_H
        if processor.main(
            walk_grow=WALK_OVERALL_SCALE,
            walk_fat=WALK_WIDTH_MULTIPLIER,
        ) != 0:
            raise RuntimeError("Existing character processing pipeline failed")

        staged = Path(processor.OUT_ROOT)
        combo_head_kick_manifest = build_combo_head_kick(
            processor, staged / "combo_head_kick"
        )
        if OUT.exists():
            shutil.rmtree(OUT)
        OUT.mkdir(parents=True)
        frames_path = OUT / "joe_frames.tres"
        if saved_frames_resource is not None:
            frames_path.write_bytes(saved_frames_resource)
        else:
            # Keep the project preloadable on a first build; the Godot
            # SpriteFrames builder replaces this empty resource after import.
            frames_path.write_text(
                '''[gd_resource type="SpriteFrames" load_steps=1 format=3]

[resource]
animations = [{
"frames": [],
"loop": true,
"name": &"default",
"speed": 5.0
}]
''',
                encoding="utf-8",
            )
        counts: dict[str, int] = {}
        for src in sorted(staged.rglob("*.png")):
            # The old static shadow is not an animation frame; runtime shadows
            # continue to come from the active pose texture.
            if src.name == "shadow.png":
                continue
            rel = src.relative_to(staged)
            dst = OUT / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            image = Image.open(src).convert("RGBA")
            canvas = fit_to_canvas(image)
            if rel.parts[0] == "walk":
                canvas = scale_walk_body_height_only(canvas, WALK_HEIGHT_ONLY_SCALE)
            canvas.save(dst, optimize=True)
            counts[str(rel.parent)] = counts.get(str(rel.parent), 0) + 1

        for relative, content in saved_import_sidecars.items():
            image_relative = relative.with_suffix("")
            if (OUT / image_relative).is_file():
                sidecar = OUT / relative
                sidecar.parent.mkdir(parents=True, exist_ok=True)
                sidecar.write_bytes(content)

        skin_match_metrics = match_skin_to_walk_reference(processor)

        # Narrow only the 29 Joe walk frames after palette-reference matching, so
        # the other animation frames and their colors remain unchanged.
        walk_paths = sorted((OUT / "walk").glob("*.png"))
        if len(walk_paths) != 29:
            raise RuntimeError(f"Expected 29 Joe walk frames, found {len(walk_paths)}")
        for path in walk_paths:
            with Image.open(path) as image:
                narrowed = scale_walk_body_thickness(image, WALK_THICKNESS_SCALE)
            narrowed.save(path, optimize=True)

        (OUT / MARKER).write_text(
            "Generated by tools/prep_sprites.py from animations/joe; "
            "fixed canvas 307x539; raw sources are untouched.\n",
            encoding="utf-8",
        )
        manifest = {
            "source": "animations/joe",
            "canvas": {"width": FRAME_SIZE[0], "height": FRAME_SIZE[1]},
            "processor_target_height": PROCESS_TARGET_H,
            "walk_overall_scale": WALK_OVERALL_SCALE,
            "walk_width_multiplier": WALK_WIDTH_MULTIPLIER,
            "walk_height_only_scale": WALK_HEIGHT_ONLY_SCALE,
            "walk_thickness_scale": WALK_THICKNESS_SCALE,
            "unsharp_strength_factor": processor.SHARPEN_STRENGTH_FACTOR,
            "idle_animation": {
                "source_frames": 23,
                "fps": 23.0,
                "ping_pong_order": "1..23..2",
                "cycle_seconds": 44.0 / 23.0,
                "height_scale_to_guard_reference": processor.IDLE_LOOP_HEIGHT_SCALE,
                "extra_shader_bob": False,
            },
            "walk_reference_skin_match": {
                "reference": "walking-frame head-zone median RGB before walk-only thickness adjustment",
                "metrics": skin_match_metrics,
            },
            "airborne_head_kick_animation": {
                "source_folder": "animations/joe/New head kick",
                "source_frames": [1, 2, 3, 4, 5, 7, 8],
                "peak_source_frame": 8,
                "rise_units": 6,
                "peak_hold_units": 11,
                "recovery_units": 6,
                "duration_seconds": 0.52,
                "active_window_seconds": [0.16, 0.31],
            },
            "combo_head_kick_animation": combo_head_kick_manifest,
            "frames_by_folder": counts,
            "art_policy": "uniform contain, horizontal center, feet/bottom anchored; new idle loop uses a 1% height fit to match the legacy guard body scale; skin tone and clothing swatches use the walking reference; new jump-up frames use the established standing scale and canvas; walk art keeps its height-only correction and receives a 10% horizontal thickness reduction about the fixed canvas center; runtime clips use 24% of original pre-downscale unsharp strength; 2.5D specular, rim and contrast are subdued; no content clipping",
            "runtime_policy": "idle uses idle_loop frames 1..23..2 at 23 fps (44-step ping-pong, no additive shader bob); no-attack jump uses jump-up frames 1..7..1 by jump height, with frame 7 at apex and frame 1 held on landing (legacy landing pose unused); fourth-combo ground head kick uses animations/joe/head kick frames 1..6 and holds source frame 4 at full extension for exactly 0.25s within the unchanged 0.52s move and 0.16..0.31s active window; airborne kick remains on the separate New head kick sequence 1,2,3,4,5,7,8 by jump height; also walk, jab, strong_punch and fly_kick; raw source poses remain under animations/joe",
        }
        (OUT / "prep_manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")

    pngs = sorted(OUT.rglob("*.png"))
    bad = [str(p) for p in pngs if Image.open(p).size != FRAME_SIZE]
    if bad:
        raise RuntimeError("Output frame dimensions are inconsistent: " + ", ".join(bad))
    print(f"Wrote {len(pngs)} PNGs at {FRAME_SIZE[0]}x{FRAME_SIZE[1]} to {OUT}")
    print(
        f"Joe walk art is {WALK_THICKNESS_SCALE:.0%} of its previous horizontal thickness; "
        "height, canvas, and foot baseline are unchanged."
    )
    print("Raw animations/joe sources were not modified; output is the 307x539 runtime set.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
