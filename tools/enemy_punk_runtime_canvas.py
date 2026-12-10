#!/usr/bin/env python3
"""Build-time transparent canvas shared by generated enemy-punk poses.

The animation builders emit large, aligned staging frames. The per-punk
normalizer bakes these to the shared 372x241 canvas and per-pose sizing targets;
the final game-wide normalizer then applies one shared scale across Joe and
enemy frames while retaining this canvas and its y=235 feet baseline.
"""

from pathlib import Path

from PIL import Image

BUILD_CANVAS_SIZE = (1327, 826)


def standardize_build_frame(frame: Image.Image) -> Image.Image:
    """Center and bottom-align a source crop without scaling its visible pixels."""
    rgba = frame.convert("RGBA")
    target_width, target_height = BUILD_CANVAS_SIZE
    if rgba.width > target_width or rgba.height > target_height:
        raise ValueError(
            f"Build frame {rgba.size} exceeds staging canvas {BUILD_CANVAS_SIZE}"
        )
    canvas = Image.new("RGBA", BUILD_CANVAS_SIZE, (0, 0, 0, 0))
    paste_x = (target_width - rgba.width) // 2
    paste_y = target_height - rgba.height
    canvas.alpha_composite(rgba, (paste_x, paste_y))
    return canvas


def save_build_frame(frame: Image.Image, output: Path) -> None:
    output.parent.mkdir(parents=True, exist_ok=True)
    standardize_build_frame(frame).save(output, optimize=True)
