#!/usr/bin/env python3
"""Process Joe's raw art into game-ready sprites.

Input  (in the repo):       animations/joe/
  - idle.png                 solid dark background (keyed out here)
  - walking/0021..0077.png   transparent 1920x1080 frames (one 25-frame cycle = 0021..0045)
  (falls back to /home/user/assets-src/joe/ if the repo copy is missing)

Output (in the repo):       assets/characters/joe/
  - idle.png                 trimmed, bg-keyed, denoised, scaled to game height
  - walk/000..024.png        one full cycle, shared box, feet-anchored
  - (also regenerates) scripts/art/joe_frames.gd

Design notes:
  * Shared bounding box + bottom-anchoring keeps feet planted (no jitter).
  * Idle and walk are different renders at different resolutions, so each
    source gets its OWN scale to reach TARGET_H (same on-screen height
    in every state).
  * Largest-connected-component cleanup removes render/encode noise specks.
  * Cycle detection said period=25 starting at frame 21; adjust CYCLE_START/
    CYCLE_LEN if new walks are uploaded.
"""
import os
import sys

from PIL import Image
import numpy as np
from scipy import ndimage

PROJ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(PROJ, "animations", "joe")
if not os.path.exists(os.path.join(SRC, "idle.png")):
    SRC = "/home/user/assets-src/joe"
OUT_ROOT = os.path.join(PROJ, "assets", "characters", "joe")
FRAMES_GD = os.path.join(PROJ, "scripts", "art", "joe_frames.gd")

CYCLE_START = 21
CYCLE_LEN = 25          # detected period of the walk clip
WALK_FPS = 30.0         # source fps assumption -> 0.83 s loop
TARGET_H = 220          # on-screen height in game px (1080p)

BG = np.array([41, 40, 53], dtype=float)   # idle background colour
KEY_LO, KEY_HI = 22.0, 48.0                # colour-distance alpha ramp


def keep_largest_component(im: Image.Image, alpha_min: int = 64) -> Image.Image:
    """Zero-out everything except the largest connected opaque blob."""
    rgba = np.asarray(im.convert("RGBA")).copy()
    mask = rgba[..., 3] > alpha_min
    if not mask.any():
        return im
    labels, n = ndimage.label(mask)
    if n > 1:
        sizes = ndimage.sum(mask, labels, range(1, n + 1))
        biggest = int(np.argmax(sizes)) + 1
        keep = labels == biggest
        rgba[..., 3] = np.where(keep, rgba[..., 3], 0)
    return Image.fromarray(rgba, "RGBA")


def key_background(im: Image.Image) -> Image.Image:
    """Ramp alpha to 0 for pixels near the background colour."""
    rgba = np.asarray(im.convert("RGBA")).astype(float)
    dist = np.sqrt(((rgba[..., :3] - BG) ** 2).sum(axis=-1))
    alpha = np.clip((dist - KEY_LO) / (KEY_HI - KEY_LO), 0.0, 1.0) * 255.0
    alpha[alpha < 30] = 0.0                # despeckle
    out = rgba.copy()
    out[..., 3] = alpha
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def content_bbox(im: Image.Image, alpha_min: int = 40, min_count: int = 4):
    a = np.asarray(im)[..., 3]
    rows = (a > alpha_min).sum(axis=1)
    cols = (a > alpha_min).sum(axis=0)
    ys = np.where(rows >= min_count)[0]
    xs = np.where(cols >= min_count)[0]
    if len(ys) == 0 or len(xs) == 0:
        raise RuntimeError("empty image after keying")
    return int(xs[0]), int(ys[0]), int(xs[-1]) + 1, int(ys[-1]) + 1


def paste(canvas: Image.Image, crop: Image.Image, scale: float, cx: int) -> None:
    r = crop.resize((max(1, round(crop.width * scale)),
                     max(1, round(crop.height * scale))), Image.LANCZOS)
    x = cx - r.width // 2
    y = canvas.height - r.height            # feet on the canvas bottom
    canvas.alpha_composite(r, (x, y))


def main() -> int:
    idle_path = os.path.join(SRC, "idle.png")
    if not os.path.exists(idle_path):
        print("missing", idle_path)
        return 1

    walk_src = [os.path.join(SRC, "walking", f"{i:04d}.png")
                for i in range(CYCLE_START, CYCLE_START + CYCLE_LEN)]
    for p in walk_src:
        if not os.path.exists(p):
            print("missing", p)
            return 1

    # --- idle: key background, denoise, trim ---
    idle = keep_largest_component(key_background(Image.open(idle_path)))
    ib = content_bbox(idle)
    idle_crop = idle.crop(ib)
    print(f"idle bbox={ib} crop={idle_crop.size}")

    # --- walk: one cycle, denoise, trim (shared frame coords) ---
    walks = [keep_largest_component(Image.open(p).convert("RGBA"), alpha_min=128)
             for p in walk_src]
    union = None
    for w in walks:
        b = content_bbox(w, alpha_min=64, min_count=6)
        union = b if union is None else (
            min(union[0], b[0]), min(union[1], b[1]),
            max(union[2], b[2]), max(union[3], b[3]))
    print(f"walk union bbox={union}")
    walk_crops = [w.crop(union) for w in walks]

    # --- per-source scale: both sources render the same character at
    #     different resolutions, so each maps to TARGET_H independently ---
    s_idle = TARGET_H / idle_crop.height
    s_walk = TARGET_H / (union[3] - union[1])
    cw = max(round(idle_crop.width * s_idle),
             round((union[2] - union[0]) * s_walk))
    ch = TARGET_H
    print(f"s_idle={s_idle:.3f} s_walk={s_walk:.3f} canvas={cw}x{ch}")

    os.makedirs(os.path.join(OUT_ROOT, "walk"), exist_ok=True)

    idle_canvas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    paste(idle_canvas, idle_crop, s_idle, cw // 2)
    idle_canvas.save(os.path.join(OUT_ROOT, "idle.png"), optimize=True)

    for i, crop in enumerate(walk_crops):
        c = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        paste(c, crop, s_walk, cw // 2)
        c.save(os.path.join(OUT_ROOT, "walk", f"{i:03d}.png"), optimize=True)

    # --- generate the frame-path holder script ---
    lines = [
        "extends RefCounted",
        "## Generated by tools/process_character.py — do not edit by hand.",
        'const IDLE := "res://assets/characters/joe/idle.png"',
        "const WALK := [",
    ]
    for i in range(CYCLE_LEN):
        lines.append(f'\t"res://assets/characters/joe/walk/{i:03d}.png",')
    lines.append("]")
    lines.append(f"const WALK_FPS := {WALK_FPS}")
    with open(FRAMES_GD, "w") as f:
        f.write("\n".join(lines) + "\n")

    total = sum(os.path.getsize(os.path.join(OUT_ROOT, "walk", f))
                for f in os.listdir(os.path.join(OUT_ROOT, "walk")))
    print(f"wrote {CYCLE_LEN} walk frames + idle ({total // 1024} KB) + joe_frames.gd")
    return 0


if __name__ == "__main__":
    sys.exit(main())
