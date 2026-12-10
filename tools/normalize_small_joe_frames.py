#!/usr/bin/env python3
"""Safety check for Joe's source-pipeline sizes; this script never resizes PNGs.

Joe's supplied animation sources are processed by tools/prep_sprites.py into
307x539 game canvases. The previous shared/per-frame size passes were reverted;
this compatibility script now checks that Joe's processed and runtime copies
match and that no per-frame normalization record remains in the manifest.
"""
from __future__ import annotations

from argparse import ArgumentParser
import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
JOE_SOURCE_DIR = ROOT / "assets" / "characters" / "joe_307x539"
JOE_RUNTIME_DIR = ROOT / "assets" / "characters" / "joe_palette"
SCALE_MANIFEST_FILE = ROOT / "assets" / "characters" / "shared_sprite_scale.json"
JOE_CANVAS_SIZE = (307, 539)
ALPHA_THRESHOLD = 1
GODOT_TEXTURE_SIZE_LIMIT = 512
JOE_SPRITE_SCALE = 0.75
CHARACTER_SIZE_MULTIPLIER = 1.10


def _png_map(root: Path) -> dict[str, Path]:
    if not root.is_dir():
        raise FileNotFoundError(f"Missing Joe frame directory: {root}")
    return {
        path.relative_to(root).as_posix(): path
        for path in sorted(root.rglob("*.png"))
        if path.is_file()
    }


def _alpha_bounds(image: Image.Image) -> tuple[int, int, int, int]:
    alpha = np.asarray(image.convert("RGBA"), dtype=np.uint8)[:, :, 3]
    ys, xs = np.where(alpha >= ALPHA_THRESHOLD)
    if len(xs) == 0:
        raise ValueError("Joe frame has no visible pixels")
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def _check() -> None:
    if not SCALE_MANIFEST_FILE.is_file():
        raise FileNotFoundError(f"Missing Joe size-policy manifest: {SCALE_MANIFEST_FILE}")
    manifest = json.loads(SCALE_MANIFEST_FILE.read_text(encoding="utf-8"))
    if manifest.get("joe_size_policy") != "source_pipeline_geometry":
        raise ValueError("Manifest does not specify source-pipeline Joe PNG sizes")
    if "joe_min_pose_normalization" in manifest:
        raise ValueError("Stale per-frame Joe size-normalization record remains in the manifest")

    source = _png_map(JOE_SOURCE_DIR)
    runtime = _png_map(JOE_RUNTIME_DIR)
    if not source or source.keys() != runtime.keys():
        raise ValueError("Joe processed and runtime frame sets must match exactly")

    import_scale = min(1.0, GODOT_TEXTURE_SIZE_LIMIT / float(max(JOE_CANVAS_SIZE)))
    game_unit_scale = import_scale * JOE_SPRITE_SCALE * CHARACTER_SIZE_MULTIPLIER
    sizes: dict[str, float] = {}
    for relative, source_path in source.items():
        with Image.open(source_path) as source_image, Image.open(runtime[relative]) as runtime_image:
            source_rgba = source_image.convert("RGBA")
            runtime_rgba = runtime_image.convert("RGBA")
            if source_rgba.size != JOE_CANVAS_SIZE or runtime_rgba.size != JOE_CANVAS_SIZE:
                raise ValueError(f"Joe canvas changed for {relative}")
            source_alpha = np.asarray(source_rgba, dtype=np.uint8)[:, :, 3]
            runtime_alpha = np.asarray(runtime_rgba, dtype=np.uint8)[:, :, 3]
            if not np.array_equal(source_alpha, runtime_alpha):
                raise ValueError(f"Joe processed/runtime alpha differs for {relative}")
            left, top, right, bottom = _alpha_bounds(source_rgba)
            sizes[relative] = max(right - left, bottom - top) * game_unit_scale

    shortest_name, shortest = min(sizes.items(), key=lambda item: item[1])
    tallest_name, tallest = max(sizes.items(), key=lambda item: item[1])
    print(
        f"JOE_SOURCE_SIZE_POLICY_OK: {len(source)} frames, no size scaling; "
        f"source-pipeline visible extents {shortest:.3f}-{tallest:.3f} tall units "
        f"({shortest_name} to {tallest_name}); canvases and processed/runtime alpha match"
    )


def main() -> int:
    parser = ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check",
        action="store_true",
        help="verify Joe keeps source-pipeline PNG sizes without modifying files",
    )
    parser.parse_args()
    _check()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
