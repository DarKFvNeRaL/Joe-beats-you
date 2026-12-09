#!/usr/bin/env python3
"""Build consistent 307x539 frames from animations/joe without clipping art.

The tested existing character processor handles background cleanup, alpha
hardening, per-clip scale normalization, and pose stabilization. Its outputs
are staged outside the project, then placed bottom-center on a shared
307x539 transparent canvas. The raw source images and current runtime assets
are left untouched.
"""
from __future__ import annotations

import importlib.util
import json
import os
import shutil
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
WALK_HEIGHT_ONLY_SCALE = 0.98  # latest change: 2% shorter, no width change
SKIN_HEAD_BAND_HEIGHT = 64  # scaled equivalent of the legacy 60px head zone
MARKER = ".generated_by_prep_sprites_cjs"


def load_processor():
    spec = importlib.util.spec_from_file_location("joe_character_processor", TOOLS / "process_character.py")
    if spec is None or spec.loader is None:
        raise RuntimeError("Could not load tools/process_character.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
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


def clean_source_idle(processor) -> Image.Image:
    source = Image.open(processor.os.path.join(processor.SRC, "idle.png")).convert("RGBA")
    native_alpha = (np.asarray(source)[..., 3] == 0).mean() > 0.1
    if native_alpha:
        cleaned = processor.keep_largest_component(source)
    else:
        cleaned = processor.keep_largest_component(processor.harden_alpha(processor.key_background(source)))
    return cleaned.crop(processor.content_bbox(cleaned))


def clean_jump_source_three(processor) -> Image.Image:
    path = processor.os.path.join(processor.SRC, "up jump no attack", "3.png")
    source = Image.open(path).convert("RGBA")
    cleaned = processor.keep_largest_component(processor.harden_alpha(source))
    return cleaned.crop(processor.content_bbox(cleaned, alpha_min=64, min_count=6))


def match_walk_skin_to_idle(processor) -> dict[str, float]:
    """Match the walk skin mask's head-zone median to idle/Jab guard skin.

    The per-channel gain is applied only to the existing skin mask, preserving
    alpha, clothing, red details, shadows, and the relative local shading.
    Measuring the head band from each actual alpha bbox avoids assuming a
    fixed y-origin on the taller output canvas.
    """
    idle_path = OUT / "idle.png"
    idle_rgba = np.asarray(Image.open(idle_path).convert("RGBA")).astype(float)
    idle_mask = processor._skin_mask(idle_rgba)
    idle_box = processor.content_bbox(Image.fromarray(idle_rgba.astype(np.uint8)),
                                      alpha_min=40, min_count=4)
    idle_head = idle_mask.copy()
    idle_head[:idle_box[1], :] = False
    idle_head[idle_box[1] + SKIN_HEAD_BAND_HEIGHT:, :] = False
    reference_pixels = idle_rgba[..., :3][idle_head]
    if len(reference_pixels) < 50:
        raise RuntimeError("Not enough reference skin pixels in idle/Jab guard")
    target_median = np.median(reference_pixels, axis=0)

    largest_delta = 0.0
    frames_matched = 0
    walk_dir = OUT / "walk"
    for path in sorted(walk_dir.glob("*.png")):
        original = np.asarray(Image.open(path).convert("RGBA")).copy()
        rgba = original.astype(float)
        skin_mask = processor._skin_mask(rgba)
        box = processor.content_bbox(Image.fromarray(original), alpha_min=40, min_count=4)
        head_mask = skin_mask.copy()
        head_mask[:box[1], :] = False
        head_mask[box[1] + SKIN_HEAD_BAND_HEIGHT:, :] = False
        head_pixels = rgba[..., :3][head_mask]
        if len(head_pixels) < 50:
            raise RuntimeError(f"Not enough head-skin pixels in {path.name}")
        current_median = np.median(head_pixels, axis=0)
        gain = target_median / np.maximum(current_median, 1.0)
        rgba[..., :3][skin_mask] = np.clip(rgba[..., :3][skin_mask] * gain, 0.0, 255.0)
        corrected = np.clip(rgba, 0.0, 255.0).astype(np.uint8)
        if not np.array_equal(corrected[..., 3], original[..., 3]):
            raise RuntimeError(f"Skin correction changed alpha in {path.name}")
        path_image = Image.fromarray(corrected, "RGBA")
        path_image.save(path, optimize=True)
        corrected_head = corrected[..., :3][head_mask]
        corrected_median = np.median(corrected_head, axis=0)
        largest_delta = max(largest_delta, float(np.abs(corrected_median - target_median).max()))
        frames_matched += 1

    if largest_delta > 2.0:
        raise RuntimeError(f"Walk skin median did not converge to idle (max delta {largest_delta:.2f})")
    print("WALK_SKIN_MATCH: ", frames_matched, "frames; reference median RGB ",
          np.round(target_median, 1).tolist(), "; max post-match delta ", round(largest_delta, 2))
    return {
        "frames": float(frames_matched),
        "max_median_rgb_delta": round(largest_delta, 2),
    }


def main() -> int:
    if OUT.exists() and not (OUT / MARKER).is_file():
        raise RuntimeError(f"Refusing to replace unmarked output directory: {OUT}")
    saved_frames_resource = None
    if OUT.exists():
        frames_path = OUT / "joe_frames.tres"
        if frames_path.is_file():
            saved_frames_resource = frames_path.read_bytes()

    processor = load_processor()
    with tempfile.TemporaryDirectory(prefix="joe-prep-sprites-") as temp_name:
        stage = Path(temp_name)
        processor.OUT_ROOT = str(stage / "processed")
        processor.FRAMES_GD = str(stage / "joe_frames.gd")
        processor.TARGET_H = PROCESS_TARGET_H
        processor.WALK_GROW = WALK_OVERALL_SCALE
        processor.WALK_FAT = WALK_WIDTH_MULTIPLIER
        if processor.main() != 0:
            raise RuntimeError("Existing character processing pipeline failed")

        staged = Path(processor.OUT_ROOT)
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

        # Preserve every supplied source pose in the SpriteFrames library,
        # including the old idle illustration and jump source frame 3. These
        # reference-only frames do not change the established runtime pose
        # selection (which still uses jab frame 1 as idle and omits jump 3).
        for rel, crop in (
            (Path("source/idle.png"), clean_source_idle(processor)),
            (Path("source/jump_003.png"), clean_jump_source_three(processor)),
        ):
            dst = OUT / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            fit_to_canvas(crop, fill_height=True).save(dst, optimize=True)
            counts[str(rel.parent)] = counts.get(str(rel.parent), 0) + 1

        skin_match_metrics = match_walk_skin_to_idle(processor)

        (OUT / MARKER).write_text(
            "Generated by tools/prep_sprites.cjs from animations/joe; "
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
            "unsharp_strength_factor": processor.SHARPEN_STRENGTH_FACTOR,
            "walk_skin_match": {
                "reference": "idle/Jab guard head-zone median RGB",
                "metrics": skin_match_metrics,
            },
            "frames_by_folder": counts,
            "art_policy": "uniform contain, horizontal center, feet/bottom anchored; latest walk-only change reduces visible height by 2% with width unchanged; previous uniform size and width/thickness corrections remain; runtime animation clips use 24% of original pre-downscale unsharp strength; 2.5D specular, rim and contrast are subdued; no content clipping",
            "runtime_policy": "existing normalized clips; source idle and jump 3 retained as reference-only SpriteFrames animations",
        }
        (OUT / "prep_manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")

    pngs = sorted(OUT.rglob("*.png"))
    bad = [str(p) for p in pngs if Image.open(p).size != FRAME_SIZE]
    if bad:
        raise RuntimeError("Output frame dimensions are inconsistent: " + ", ".join(bad))
    print(f"Wrote {len(pngs)} PNGs at {FRAME_SIZE[0]}x{FRAME_SIZE[1]} to {OUT}")
    print("Raw animations/joe and existing assets/characters/joe were not modified.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
