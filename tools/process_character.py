#!/usr/bin/env python3
"""Process Joe's raw art into game-ready sprites.

Input (in the repo):        animations/joe/
  - idle.png                 legacy transparent guard/reference pose
  - New idle/1..23.png       transparent idle-loop frames when present
  - walking/1..29.png        transparent 1920x1080 frames, numeric order
  - Jab/1..4.png             transparent guard/reference frames (directory
                             match is case-insensitive; frame 1 == frame 4)
  - New Jab/1..7.png         transparent active-jab poses (when present, they
                             replace Jab as the runtime jab; frame order is numeric)
  - New power punch/1..11.png
                             transparent power-punch poses; the runtime uses
                             source frames 1..9 and retains 10..11 unused
  - strong punch/1..3.png    legacy strong-punch fallback poses; frame 2 is
                             the held full extension
  - New head kick/1,2,3,4,5,7,8.png
                             jumping head-kick poses; source 8 is peak (6 is absent)
  - head kick/1..6.png       grounded fourth-combo kick; source frame 4 is peak
                             and prep_sprites.py builds its separate runtime clip
  - head kick/1..3.png       optional legacy head-kick fallback if restored
  - fly kick/1..3.png        transparent airborne-kick frames
  - New jump up/1..7.png  transparent upward jump poses; frame 7 is the peak
  - up jump no attack/1..4.png
                             legacy jump/landing poses; source 3 is omitted

This module is the internal normalizer used by `tools/prep_sprites.py`.
That entry point stages these outputs outside the repository before writing
307x539 runtime frames. This helper does not generate frame-list scripts.

Design notes:
  * Background removal: colour-distance ramp ALONE ate the character's dark
    clothing (its distance from bg overlaps the ramp). Instead: distance
    seeds a flood fill from the FRAME BORDER — only background connected to
    the edge is removed; interior pixels survive regardless of colour.
  * Walk frames carry soft body alpha (render noise) — harden to binary
    before downscaling or the character looks ghostly.
  * Shared bounding box + bottom-anchoring keeps feet planted (no jitter).
  * New head kick/ is numerically ordered as source 1,2,3,4,5,7,8; the
    supplied source frame 8 is the jumping-kick peak, and source 6 is skipped.
    The six images in head kick/ are a separate grounded combo clip; the
    prep_sprites.py wrapper aligns their canvas/scale and holds source frame 4.
  * idle.png remains the legacy Jab guard/reference pose for scale setup;
    New idle/ supplies the runtime loop. New jump up/ supplies the seven
    ascending poses; the legacy jump set remains as fallback/reference, but
    the active jump lands on New jump up frame 1. Walk has its own source
    scale based on mean solid-body height; all clips share one canvas. The
    final prep_sprites pass treats the processed walk colors as canonical.
  * The current walk drop is 29 numbered frames (1..29) and is sorted
    numerically; lexicographic order would scramble 1, 10, 11, ..., 2.
  * If new walks are uploaded, re-run `tools/prep_sprites.py`.
"""
import os
import sys

from PIL import Image, ImageFilter
import numpy as np
from scipy import ndimage

PROJ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(PROJ, "animations", "joe")
if not os.path.exists(os.path.join(SRC, "idle.png")):
    SRC = "/home/user/assets-src/joe"
OUT_ROOT: str | None = None

JAB_LOWER_BODY_LOCK_RATIO = 0.465  # pin legs to the guard pose from the belt down
TARGET_H = 220          # on-screen height in game px (1080p)
IDLE_LOOP_HEIGHT_SCALE = 1.01  # match the new loop's visible height to Joe's legacy guard reference
BG = np.array([41, 40, 53], dtype=float)   # legacy idle background colour
BG_DIST = 15.0          # |px - bg| below this seeds the background flood
HOLE_FILL = 400         # enclosed transparent islands smaller than this -> opaque


def _frame_sort_key(path: str):
    """Sort numbered frames numerically (1, 2, ... 10), then other files."""
    stem = os.path.splitext(os.path.basename(path))[0]
    return (0, int(stem)) if stem.isdigit() else (1, stem.casefold())


def _png_frames(directory: str) -> list[str]:
    if not directory or not os.path.isdir(directory):
        return []
    paths = [os.path.join(directory, name) for name in os.listdir(directory)
             if name.lower().endswith(".png")]
    return sorted(paths, key=_frame_sort_key)


def _find_named_dir(parent: str, name: str) -> str | None:
    """Find an animation directory case-insensitively for Windows/Linux parity."""
    if not os.path.isdir(parent):
        return None
    wanted = name.casefold()
    for entry in os.scandir(parent):
        if entry.is_dir() and entry.name.casefold() == wanted:
            return entry.path
    return None


def _prepare_output_dir(directory: str, frame_count: int) -> None:
    """Create the clip folder and prune obsolete frames/sidecars only.

    Godot's .import sidecars carry the mipmap setting that prevents shimmer.
    Keep sidecars for frame paths that still exist; remove them only when a
    clip shrinks and its stale PNG is removed.
    """
    os.makedirs(directory, exist_ok=True)
    expected = {f"{index:03d}.png" for index in range(frame_count)}
    for name in os.listdir(directory):
        if name.lower().endswith(".png"):
            keep = name in expected
        elif name.lower().endswith(".png.import"):
            keep = name[:-len(".import")] in expected
        else:
            continue
        if not keep:
            os.remove(os.path.join(directory, name))


def _border_labels(labels: np.ndarray) -> np.ndarray:
    border = np.unique(np.concatenate([
        labels[0, :], labels[-1, :], labels[:, 0], labels[:, -1]]))
    return border[border != 0]


def fill_small_holes(alpha: np.ndarray) -> np.ndarray:
    """Make small enclosed transparent islands opaque (keeps big gaps open)."""
    holes, hn = ndimage.label(alpha == 0)
    if hn == 0:
        return alpha
    hole_border = set(_border_labels(holes).tolist())
    out = alpha.copy()
    for i in range(1, hn + 1):
        if i in hole_border:
            continue  # this 'hole' is the outside world
        if int((holes == i).sum()) < HOLE_FILL:
            out[holes == i] = 255
    return out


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


def harden_alpha(im: Image.Image, thresh: int = 96) -> Image.Image:
    """Binary-solid alpha: kills the soft render noise that makes Joe ghostly."""
    rgba = np.asarray(im.convert("RGBA")).copy()
    a = np.where(rgba[..., 3] >= thresh, 255, 0).astype(np.uint8)
    rgba[..., 3] = fill_small_holes(a)
    return Image.fromarray(rgba, "RGBA")


def key_background(im: Image.Image) -> Image.Image:
    """Flood-remove only background connected to the frame border.

    Two hazards, both learned the hard way:
    - A global colour ramp transparency-eats the dark clothing (its distance
      from bg overlaps the ramp) — so distance only SEEDS the flood here.
    - The floor shadow is bg-coloured but darker (dist 15-45) and survives a
      tight threshold — a dark blob behind the legs. Shadow pixels lie ON the
      bg colour line (pixel ≈ t·bg, small residual); clothing deviates from
      that line even when similarly dark, so residual separates them.
    """
    rgba = np.asarray(im.convert("RGBA")).astype(float)
    px = rgba[..., :3]
    dist = np.sqrt(((px - BG) ** 2).sum(axis=-1))
    t = (px @ BG) / float((BG * BG).sum())
    residual = np.sqrt(((px - t[..., None] * BG) ** 2).sum(axis=-1))
    near = (dist < BG_DIST) | ((dist < 45.0) & (residual < 12.0))
    labels, n = ndimage.label(near)
    if n == 0:
        return im.convert("RGBA")
    bg = np.isin(labels, _border_labels(labels))
    alpha = np.where(bg, 0, 255).astype(np.uint8)
    alpha = fill_small_holes(alpha)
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


# Original pre-downscale unsharp amounts were 140% for normal clips and
# 220% for the tall raw-idle fallback. Current output keeps 24% of those
# amounts (another 20% below the prior 30% setting; 76% less than original).
# Keep unsharp before BOX downscaling; post-downscale sharpening creates halos.
SHARPEN_STRENGTH_FACTOR = 0.24
ANIMATION_SHARPEN_PCT = 140.0 * SHARPEN_STRENGTH_FACTOR
IDLE_SHARPEN_PCT = 220.0 * SHARPEN_STRENGTH_FACTOR
IDLE_SHARPEN_RADIUS = 3.5


def _skin_mask(a: np.ndarray) -> np.ndarray:
    """Bare-skin pixels (head/forearms): warm hue band that excludes the
    red costume stripe (hue < 10), khaki cloth, chrome and shadows."""
    rgb = a[..., :3].astype(float)
    al = a[..., 3]
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx = rgb.max(-1)
    diff = mx - rgb.min(-1)
    hue = np.zeros_like(mx)
    m = diff > 0
    rm = m & (mx == r)
    gm = m & (mx == g) & ~rm
    bm = m & (mx == b) & ~rm & ~gm
    hue[rm] = ((g[rm] - b[rm]) / diff[rm]) % 6
    hue[gm] = ((b[gm] - r[gm]) / diff[gm]) + 2
    hue[bm] = ((r[bm] - g[bm]) / diff[bm]) + 4
    hue *= 60.0
    sat = np.where(mx > 0, diff / np.maximum(mx, 1.0), 0.0)
    return ((al > 128) & (hue >= 10) & (hue <= 55) & (sat >= 0.15) &
            (sat <= 0.75) & (mx >= 70) & (r > g) & (g > b))


def _head_skin_mean(a: np.ndarray, rows: int = 60):
    m = _skin_mask(a).copy()
    m[rows:, :] = False
    px = a[..., :3][m]
    if len(px) < 50:
        return None
    return px.mean(0)


def match_skin_frame(img: Image.Image, target) -> Image.Image:
    """Match one canvas-space walk frame's skin to `target` (idle head).

    Gain measured on this frame's head zone (rows 0-60 — same region the
    target was measured in), applied to skin pixels ONLY; clothing, gear,
    chrome and the red stripe are untouched. A uniform per-frame
    multiply keeps the frame's own shading intact. Returns the input
    unchanged when the head zone has too little skin to trust.
    """
    if target is None:
        return img
    a = np.array(img).astype(float)
    mask = _skin_mask(a)
    head = mask.copy()
    head[60:, :] = False
    if head.sum() < 50:
        return img
    cur = a[..., :3][head].mean(0)
    gain = target / np.maximum(cur, 1.0)
    a[..., :3][mask] = np.clip(a[..., :3][mask] * gain, 0.0, 255.0)
    return Image.fromarray(a.astype(np.uint8))


def paste(canvas: Image.Image, crop: Image.Image, scale: float, cx: int,
          sharpen_pct: float = 0.0, sharpen_radius: float = 2.0,
          x_mult: float = 1.0) -> None:
    # BOX (area average) for the big minification: LANCZOS rings on the
    # art's bold outlines and a POST-downscale unsharp both bake visible
    # ghost halos into the texture. Keep any unsharp before the BOX resize;
    # its amount is now 76% below the original across all runtime clips. The
    # tall raw-idle fallback uses a larger source-space radius/amount because
    # it is crushed ~7.4:1 (walk/jab are ~4.3:1).
    src = crop
    if sharpen_pct > 0.0:
        src = crop.filter(ImageFilter.UnsharpMask(
            radius=sharpen_radius, percent=int(sharpen_pct), threshold=2))
    if x_mult != 1.0:
        # Widen at full source resolution, then BOX-downscale as usual
        # (the walk-only "fatter" pass; keeps the downscale quality).
        src = src.resize((max(1, round(src.width * x_mult)), src.height),
                         Image.LANCZOS)
    r = src.resize((max(1, round(src.width * scale)),
                    max(1, round(src.height * scale))), Image.BOX)
    x = cx - r.width // 2
    y = canvas.height - r.height            # feet on the canvas bottom
    canvas.alpha_composite(r, (x, y))


def main(*, walk_grow: float, walk_fat: float) -> int:
    if OUT_ROOT is None:
        raise RuntimeError("Run tools/prep_sprites.py; this module is an internal helper.")
    idle_path = os.path.join(SRC, "idle.png")
    if not os.path.exists(idle_path):
        print("missing", idle_path)
        return 1

    walk_dir = os.path.join(SRC, "walking")
    walk_src = _png_frames(walk_dir)
    if not walk_src:
        print("no walk frames in", walk_dir)
        return 1
    print(f"walk cycle: {len(walk_src)} numerically sorted frames "
          f"({os.path.basename(walk_src[0])}..{os.path.basename(walk_src[-1])})")

    # --- idle: native-alpha art passes through; dark-bg shots get keyed ---
    idle_src = Image.open(idle_path).convert("RGBA")
    native_alpha = (np.asarray(idle_src)[..., 3] == 0).mean() > 0.1
    if native_alpha:
        idle = keep_largest_component(idle_src)
    else:
        idle = keep_largest_component(harden_alpha(key_background(idle_src)))
    ib = content_bbox(idle)
    idle_crop = idle.crop(ib)
    print(f"idle native_alpha={native_alpha} bbox={ib} crop={idle_crop.size}")

    # --- walk: harden alpha (solid body), trim (shared frame coords) ---
    walks = [keep_largest_component(harden_alpha(Image.open(p))) for p in walk_src]
    # (skin_target is measured on idle_canvas below — the SHIPPED idle
    # pixels, the same coordinate space the walk gains apply in. Raw
    # sources put the head far below row 60 in their own dimensions.)
    skin_target = None
    union = None
    solid_hs = []
    for w in walks:
        b = content_bbox(w, alpha_min=64, min_count=6)
        union = b if union is None else (
            min(union[0], b[0]), min(union[1], b[1]),
            max(union[2], b[2]), max(union[3], b[3]))
        # Solid body height (excludes AA fringe + floor-shadow sliver):
        # this is what the eye compares against the standing poses.
        a = np.asarray(w)[..., 3]
        rs = np.where((a > 200).sum(axis=1) >= 6)[0]
        if len(rs) >= 2:
            solid_hs.append(int(rs[-1]) - int(rs[0]) + 1)
    print(f"walk union bbox={union} solid_h "
          f"min={min(solid_hs)} max={max(solid_hs)} "
          f"mean={sum(solid_hs) / len(solid_hs):.1f}")
    walk_crops = [w.crop(union) for w in walks]

    # --- jab: retain the established Jab/ guard set as the idle/reference
    #     pose. When New Jab/ exists, its seven numbered frames drive gameplay;
    #     otherwise the legacy Jab/ frames remain the fallback. Each clip gets
    #     a shared crop and its own standing-height scale so introducing the
    #     new arm poses does not resize idle, walk, fly-kick, or finishers. ---
    legacy_jab_dir = _find_named_dir(SRC, "jab")
    legacy_jab_src = _png_frames(legacy_jab_dir)
    legacy_jabs = []
    legacy_jab_crops = []
    legacy_junion = None
    if legacy_jab_src:
        legacy_jabs = [
            keep_largest_component(harden_alpha(Image.open(path).convert("RGBA")))
            for path in legacy_jab_src
        ]
        for frame in legacy_jabs:
            box = content_bbox(frame, alpha_min=64, min_count=6)
            legacy_junion = box if legacy_junion is None else (
                min(legacy_junion[0], box[0]), min(legacy_junion[1], box[1]),
                max(legacy_junion[2], box[2]), max(legacy_junion[3], box[3]))
        legacy_jab_crops = [frame.crop(legacy_junion) for frame in legacy_jabs]

    # --- new idle: keep the established static idle.png as the scale
    #     reference, but generate a separate runtime loop from all 23 supplied
    #     poses. A shared crop/scale and bottom anchor prevent frame jitter. ---
    new_idle_dir = _find_named_dir(SRC, "new idle")
    new_idle_src = _png_frames(new_idle_dir)
    idle_animation_frames = []
    idle_animation_crops = []
    idle_animation_union = None
    if new_idle_src:
        if len(new_idle_src) != 23:
            raise RuntimeError(f"Expected 23 New idle frames, found {len(new_idle_src)}")
        idle_animation_frames = [
            keep_largest_component(harden_alpha(Image.open(path).convert("RGBA")))
            for path in new_idle_src
        ]
        for frame in idle_animation_frames:
            box = content_bbox(frame, alpha_min=64, min_count=6)
            idle_animation_union = box if idle_animation_union is None else (
                min(idle_animation_union[0], box[0]),
                min(idle_animation_union[1], box[1]),
                max(idle_animation_union[2], box[2]),
                max(idle_animation_union[3], box[3]),
            )
        idle_animation_crops = [
            frame.crop(idle_animation_union) for frame in idle_animation_frames
        ]
        print(
            f"idle loop: {len(idle_animation_crops)} frames, "
            f"New idle union bbox={idle_animation_union}"
        )

    new_jab_dir = _find_named_dir(SRC, "new jab")
    new_jab_src = _png_frames(new_jab_dir)
    use_new_jab = bool(new_jab_src)
    if use_new_jab and len(new_jab_src) != 7:
        raise RuntimeError(f"Expected 7 New Jab frames, found {len(new_jab_src)}")

    jab_src = new_jab_src if use_new_jab else legacy_jab_src
    jab_crops = []
    junion = None
    if use_new_jab:
        jabs = [
            keep_largest_component(harden_alpha(Image.open(path).convert("RGBA")))
            for path in jab_src
        ]
        for frame in jabs:
            box = content_bbox(frame, alpha_min=64, min_count=6)
            junion = box if junion is None else (
                min(junion[0], box[0]), min(junion[1], box[1]),
                max(junion[2], box[2]), max(junion[3], box[3]))
        jab_crops = [frame.crop(junion) for frame in jabs]
    else:
        jab_crops = legacy_jab_crops
        junion = legacy_junion
    if jab_crops:
        source_label = "New Jab" if use_new_jab else "Jab"
        print(f"jab: {len(jab_crops)} frames from {source_label} union bbox={junion}")

    # --- power punch: prefer New power punch/ when present. The source drop
    #     contains 11 images, but the requested runtime cycle uses only 1..9;
    #     keep source 10..11 archived and unplayed. The legacy strong punch
    #     remains the fallback when the new folder is absent. ---
    legacy_strong_punch_dir = _find_named_dir(SRC, "strong punch")
    legacy_strong_punch_src = _png_frames(legacy_strong_punch_dir)
    new_power_punch_dir = _find_named_dir(SRC, "new power punch")
    new_power_punch_all_src = _png_frames(new_power_punch_dir)
    use_new_power_punch = bool(new_power_punch_all_src)
    if use_new_power_punch:
        numbered_power_frames = {
            int(os.path.splitext(os.path.basename(path))[0]): path
            for path in new_power_punch_all_src
            if os.path.splitext(os.path.basename(path))[0].isdigit()
        }
        missing_power_frames = [
            index for index in range(1, 10) if index not in numbered_power_frames
        ]
        if missing_power_frames:
            raise RuntimeError(
                "New power punch is missing requested source frames: "
                + ", ".join(str(index) for index in missing_power_frames)
            )
        strong_punch_src = [numbered_power_frames[index] for index in range(1, 10)]
    else:
        strong_punch_src = legacy_strong_punch_src

    strong_punch_crops = []
    strong_union = None
    if strong_punch_src:
        strong_frames = [
            keep_largest_component(harden_alpha(Image.open(path).convert("RGBA")))
            for path in strong_punch_src
        ]
        for frame in strong_frames:
            box = content_bbox(frame, alpha_min=64, min_count=6)
            strong_union = box if strong_union is None else (
                min(strong_union[0], box[0]), min(strong_union[1], box[1]),
                max(strong_union[2], box[2]), max(strong_union[3], box[3]))
        strong_punch_crops = [frame.crop(strong_union) for frame in strong_frames]
        source_label = "New power punch 1..9" if use_new_power_punch else "strong punch"
        print(
            f"strong punch: {len(strong_punch_crops)} frames from {source_label} "
            f"union bbox={strong_union}"
        )

    # --- airborne head kick: prefer New head kick source frames 1,2,3,4,5,7,8;
    #     source 8 is the jump peak. A restored legacy three-pose clip remains a
    #     fallback. The six linked ground-combo poses in head kick/ are processed
    #     separately by prep_sprites.build_combo_head_kick(). ---
    new_head_kick_src = _png_frames(_find_named_dir(SRC, "new head kick"))
    legacy_head_kick_src = _png_frames(_find_named_dir(SRC, "head kick"))
    head_kick_src = new_head_kick_src if new_head_kick_src else legacy_head_kick_src
    head_kick_source_label = "New head kick" if new_head_kick_src else "legacy head kick"
    head_kick_source_numbers = [os.path.splitext(os.path.basename(path))[0]
                                for path in head_kick_src]
    head_kick_crops = []
    head_kick_union = None
    if head_kick_src:
        if new_head_kick_src:
            expected_head_kick_numbers = ["1", "2", "3", "4", "5", "7", "8"]
            if head_kick_source_numbers != expected_head_kick_numbers:
                raise RuntimeError(
                    "Expected New head kick source frames "
                    f"{','.join(expected_head_kick_numbers)}, found "
                    f"{','.join(head_kick_source_numbers)}"
                )
        elif len(head_kick_src) != 3:
            raise RuntimeError(
                f"Expected 3 legacy head-kick frames, found {len(head_kick_src)}"
            )
        head_kick_frames = [
            keep_largest_component(harden_alpha(Image.open(path).convert("RGBA")))
            for path in head_kick_src
        ]
        for frame in head_kick_frames:
            b = content_bbox(frame, alpha_min=64, min_count=6)
            head_kick_union = b if head_kick_union is None else (
                min(head_kick_union[0], b[0]), min(head_kick_union[1], b[1]),
                max(head_kick_union[2], b[2]), max(head_kick_union[3], b[3]))
        head_kick_crops = [frame.crop(head_kick_union) for frame in head_kick_frames]
        print(
            f"head kick: {len(head_kick_crops)} frames from {head_kick_source_label} "
            f"({','.join(head_kick_source_numbers)}); union bbox={head_kick_union}"
        )

    # --- fly kick: same source scale as the jab, but use a shared X crop
    #     and each frame's own bottom edge. This strips any baked-in lift so
    #     the fighter's jump physics remains the single source of height. ---
    fly_kick_dir = _find_named_dir(SRC, "fly kick")
    fly_kick_src = _png_frames(fly_kick_dir)
    fly_kick_crops = []
    fly_union = None
    fly_boxes = []
    if fly_kick_src:
        fly_frames = [keep_largest_component(harden_alpha(Image.open(p).convert("RGBA")))
                      for p in fly_kick_src]
        for frame in fly_frames:
            b = content_bbox(frame, alpha_min=64, min_count=6)
            fly_boxes.append(b)
            fly_union = b if fly_union is None else (
                min(fly_union[0], b[0]), min(fly_union[1], b[1]),
                max(fly_union[2], b[2]), max(fly_union[3], b[3]))
        fly_kick_crops = [
            frame.crop((fly_union[0], box[1], fly_union[2], box[3]))
            for frame, box in zip(fly_frames, fly_boxes)
        ]
        print(f"fly kick: {len(fly_kick_crops)} frames union bbox={fly_union}")

    # --- Legacy jump fallback ("up jump no attack"): keep source 1 for
    #     takeoff, source 2 held in air, and source 4 for landing. Source frame
    #     3 is omitted. The active New jump up path replaces these poses and
    #     lands on its own source frame 1. ---
    jump_dir = _find_named_dir(SRC, "up jump no attack")
    jump_src = [
        path for path in _png_frames(jump_dir)
        if os.path.splitext(os.path.basename(path))[0] != "3"
    ]
    jump_crops = []
    jmp_union = None
    if jump_src:
        jumps = [keep_largest_component(harden_alpha(Image.open(p).convert("RGBA")))
                 for p in jump_src]
        jboxes = []
        for j in jumps:
            b = content_bbox(j, alpha_min=64, min_count=6)
            jboxes.append(b)
            jmp_union = b if jmp_union is None else (
                min(jmp_union[0], b[0]), min(jmp_union[1], b[1]),
                max(jmp_union[2], b[2]), max(jmp_union[3], b[3]))
        jump_crops = [j.crop((jmp_union[0], b[1], jmp_union[2], b[3]))
                      for j, b in zip(jumps, jboxes)]
        selected = ",".join(os.path.splitext(os.path.basename(p))[0]
                            for p in jump_src)
        print(f"jump: {len(jump_crops)} runtime poses (source {selected}; "
              f"source 3 omitted) union bbox={jmp_union}")

    # --- New jump-up art: preserve all seven authored upward poses. The old
    #     jump output remains intact for legacy fallback/reference use. ---
    new_jump_up_dir = _find_named_dir(SRC, "new jump up")
    new_jump_up_src = _png_frames(new_jump_up_dir)
    new_jump_up_crops = []
    new_jump_up_union = None
    new_jump_up_boxes = []
    if new_jump_up_src:
        if len(new_jump_up_src) != 7:
            raise RuntimeError(
                f"Expected 7 New jump up frames, found {len(new_jump_up_src)}"
            )
        new_jump_frames = [
            keep_largest_component(harden_alpha(Image.open(path).convert("RGBA")))
            for path in new_jump_up_src
        ]
        for frame in new_jump_frames:
            box = content_bbox(frame, alpha_min=64, min_count=6)
            new_jump_up_boxes.append(box)
            new_jump_up_union = box if new_jump_up_union is None else (
                min(new_jump_up_union[0], box[0]),
                min(new_jump_up_union[1], box[1]),
                max(new_jump_up_union[2], box[2]),
                max(new_jump_up_union[3], box[3]),
            )
        new_jump_up_crops = [
            frame.crop((new_jump_up_union[0], box[1],
                        new_jump_up_union[2], box[3]))
            for frame, box in zip(new_jump_frames, new_jump_up_boxes)
        ]
        print(
            f"new jump up: {len(new_jump_up_crops)} poses, peak source frame 7; "
            f"union bbox={new_jump_up_union}"
        )

    # --- Keep the established idle pose = legacy Jab frame 1. The new jab's
    #     frame 1 is an attack pose, so it must not replace the idle/reference
    #     artwork. Fall back to animations/joe/idle.png if Jab/ is missing. ---
    idle_from_jab = bool(legacy_jab_crops)
    if idle_from_jab:
        idle_crop = legacy_jab_crops[0]
        print("idle: preserving legacy Jab frame 1 as the guard/reference pose")

    # --- per-source scale: each render maps its own reference pose to
    #     TARGET_H, then EVERY set shares ONE canvas so anchors stay fixed
    #     across idle/walk/jab/jump/fly-kick (no size pop at state changes). ---
    s_idle = TARGET_H / idle_crop.height
    s_idle_animation = (
        TARGET_H * IDLE_LOOP_HEIGHT_SCALE
        / (idle_animation_union[3] - idle_animation_union[1])
        if idle_animation_union else s_idle
    )
    s_jump_up = s_idle
    # Walk maps its MEAN solid body height to TARGET_H (stride bob
    # averages out). The old union->TARGET_H mapping counted the AA
    # fringe above the head and the shadow sliver below the feet, so
    # every mid-stride frame rendered 2-6px shorter than idle/jab —
    # "the walk looks smaller".
    mean_solid = sum(solid_hs) / len(solid_hs) if solid_hs else float(TARGET_H)
    s_walk = TARGET_H * walk_grow / mean_solid
    # Keep the legacy standing-pose scale for unrelated clips. The new jab
    # has its own source scale, normalized to the same target body height.
    s_reference_jab = (
        TARGET_H / (legacy_junion[3] - legacy_junion[1])
        if legacy_junion else (
            TARGET_H / (junion[3] - junion[1]) if junion else 1.0
        )
    )
    s_jab = TARGET_H / (junion[3] - junion[1]) if junion else s_reference_jab
    s_fly = s_reference_jab
    s_strong = (
        TARGET_H / (strong_union[3] - strong_union[1])
        if strong_union else s_reference_jab
    )
    s_head_kick = (
        TARGET_H / (head_kick_union[3] - head_kick_union[1])
        if head_kick_union else s_reference_jab
    )
    cw = max(round(idle_crop.width * s_idle),
             round((union[2] - union[0]) * s_walk * walk_fat),
             round((junion[2] - junion[0]) * s_jab) if junion else 0,
             round((fly_union[2] - fly_union[0]) * s_fly) if fly_union else 0,
             round((jmp_union[2] - jmp_union[0]) * s_idle) if jmp_union else 0)
    # The shared canvas must fit the established walk/action set. Keep this
    # calculation independent of New idle so adding idle art cannot resize any
    # existing runtime pose; the new loop is validated against this canvas.
    walk_canvas_h = int(np.ceil((union[3] - union[1]) * s_walk))
    jump_canvas_h = max(
        (int(np.ceil(crop.height * s_idle)) for crop in jump_crops), default=0)
    fly_canvas_h = max(
        (int(np.ceil(crop.height * s_fly)) for crop in fly_kick_crops), default=0)
    ch = max(TARGET_H, walk_canvas_h, jump_canvas_h, fly_canvas_h)
    if idle_animation_crops:
        idle_animation_canvas_w = max(
            int(np.ceil(crop.width * s_idle_animation))
            for crop in idle_animation_crops
        )
        idle_animation_canvas_h = max(
            int(np.ceil(crop.height * s_idle_animation))
            for crop in idle_animation_crops
        )
        if idle_animation_canvas_w > cw or idle_animation_canvas_h > ch:
            raise RuntimeError(
                "New idle exceeds Joe's established shared canvas "
                f"({idle_animation_canvas_w}x{idle_animation_canvas_h} > {cw}x{ch}); "
                "refusing to resize existing runtime poses"
            )
    if new_jump_up_crops:
        new_jump_up_canvas_w = max(
            int(np.ceil(crop.width * s_jump_up)) for crop in new_jump_up_crops
        )
        new_jump_up_canvas_h = max(
            int(np.ceil(crop.height * s_jump_up)) for crop in new_jump_up_crops
        )
        if new_jump_up_canvas_w > cw or new_jump_up_canvas_h > ch:
            raise RuntimeError(
                "New jump-up art exceeds Joe's established shared canvas "
                f"({new_jump_up_canvas_w}x{new_jump_up_canvas_h} > {cw}x{ch}); "
                "refusing to resize existing runtime poses"
            )
    if strong_punch_crops and strong_union is not None:
        strong_w = int(np.ceil((strong_union[2] - strong_union[0]) * s_strong))
        strong_h = int(np.ceil((strong_union[3] - strong_union[1]) * s_strong))
        if strong_w > cw or strong_h > ch:
            raise RuntimeError(
                f"Strong-punch frames require {strong_w}x{strong_h}, "
                f"exceeding the existing shared canvas {cw}x{ch}"
            )
    if head_kick_crops and head_kick_union is not None:
        head_kick_w = int(np.ceil((head_kick_union[2] - head_kick_union[0]) * s_head_kick))
        head_kick_h = int(np.ceil((head_kick_union[3] - head_kick_union[1]) * s_head_kick))
        if head_kick_w > cw or head_kick_h > ch:
            raise RuntimeError(
                f"Head-kick frames require {head_kick_w}x{head_kick_h}, "
                f"exceeding the existing shared canvas {cw}x{ch}"
            )
    print(f"s_idle={s_idle:.3f} s_idle_animation={s_idle_animation:.3f} "
          f"s_jump_up={s_jump_up:.3f} s_walk={s_walk:.3f} s_jab={s_jab:.3f} "
          f"s_fly={s_fly:.3f} s_strong={s_strong:.3f} "
          f"s_head_kick={s_head_kick:.3f} canvas={cw}x{ch}")

    idle_animation_out = os.path.join(OUT_ROOT, "idle_loop")
    walk_out = os.path.join(OUT_ROOT, "walk")
    jab_out = os.path.join(OUT_ROOT, "jab")
    strong_punch_out = os.path.join(OUT_ROOT, "strong_punch")
    head_kick_out = os.path.join(OUT_ROOT, "head_kick")
    fly_kick_out = os.path.join(OUT_ROOT, "fly_kick")
    jump_out = os.path.join(OUT_ROOT, "jump")
    jump_up_out = os.path.join(OUT_ROOT, "jump_up")
    _prepare_output_dir(idle_animation_out, len(idle_animation_crops))
    _prepare_output_dir(walk_out, len(walk_crops))
    _prepare_output_dir(jab_out, len(jab_crops))
    _prepare_output_dir(strong_punch_out, len(strong_punch_crops))
    _prepare_output_dir(head_kick_out, len(head_kick_crops))
    _prepare_output_dir(fly_kick_out, len(fly_kick_crops))
    _prepare_output_dir(jump_out, len(jump_crops))
    _prepare_output_dir(jump_up_out, len(new_jump_up_crops))

    idle_canvas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    if idle_from_jab:
        # Same params as the jab pass -> byte-identical to jab/000.png.
        paste(idle_canvas, idle_crop, s_idle, cw // 2, sharpen_pct=ANIMATION_SHARPEN_PCT)
    else:
        paste(idle_canvas, idle_crop, s_idle, cw // 2,
              sharpen_pct=IDLE_SHARPEN_PCT, sharpen_radius=IDLE_SHARPEN_RADIUS)
    idle_canvas.save(os.path.join(OUT_ROOT, "idle.png"), optimize=True)
    for i, crop in enumerate(idle_animation_crops):
        c = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        paste(c, crop, s_idle_animation, cw // 2,
              sharpen_pct=ANIMATION_SHARPEN_PCT)
        c.save(os.path.join(idle_animation_out, f"{i:03d}.png"), optimize=True)
    # Preserve the established walk skin adjustment against the legacy idle
    # reference. The final prep_sprites pass measures this resulting walk color
    # and uses it as the canonical skin reference for every other Joe clip.
    skin_target = _head_skin_mean(np.array(idle_canvas).astype(float))

    # Legacy static idle-pose shadow artifact, retained for older tools.
    # Runtime shadows now project the active pose from fighter_art.gd; this
    # generated file is no longer read by the game.
    sil = np.array(idle_canvas).copy()
    sil[..., 0:3] = 0
    Image.fromarray(sil, "RGBA").filter(
        ImageFilter.GaussianBlur(2.0)).save(
        os.path.join(OUT_ROOT, "shadow.png"), optimize=True)

    for i, crop in enumerate(walk_crops):
        c = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        paste(c, crop, s_walk, cw // 2, sharpen_pct=ANIMATION_SHARPEN_PCT, x_mult=walk_fat)
        c = match_skin_frame(c, skin_target)
        c.save(os.path.join(walk_out, f"{i:03d}.png"), optimize=True)

    # --- jab output: same shared canvas and target body height as idle/walk ---
    # The source PNGs shift Joe's legs between punch poses. Keep the jab
    # pose in the upper body, but pin everything below the belt line to the
    # guard/idle frame so the feet and legs stay planted through the jab.
    jab_lock_y = int(round(ch * JAB_LOWER_BODY_LOCK_RATIO))
    for i, crop in enumerate(jab_crops):
        c = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        paste(c, crop, s_jab, cw // 2, sharpen_pct=ANIMATION_SHARPEN_PCT)
        if idle_from_jab and (use_new_jab or i > 0):
            lower_body = idle_canvas.crop((0, jab_lock_y, cw, ch))
            c.paste(lower_body, (0, jab_lock_y))
        c.save(os.path.join(jab_out, f"{i:03d}.png"), optimize=True)

    # --- power-punch output: keep the requested 1..9 poses on the established
    #     shared 307x539 canvas and feet anchor. The legacy three-pose source is
    #     still the fallback when New power punch/ is absent. ---
    for i, crop in enumerate(strong_punch_crops):
        c = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        paste(c, crop, s_strong, cw // 2, sharpen_pct=ANIMATION_SHARPEN_PCT)
        c.save(os.path.join(strong_punch_out, f"{i:03d}.png"), optimize=True)

    # --- head-kick output: same standing scale and feet anchor, with one shared
    #     pose crop so the final full-extension peak stays inside the canvas. ---
    for i, crop in enumerate(head_kick_crops):
        c = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        paste(c, crop, s_head_kick, cw // 2, sharpen_pct=ANIMATION_SHARPEN_PCT)
        c.save(os.path.join(head_kick_out, f"{i:03d}.png"), optimize=True)

    # --- fly-kick output: keep the established Jab-reference scale so the
    #     airborne art does not change size when the new jab is added. ---
    for i, crop in enumerate(fly_kick_crops):
        c = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        paste(c, crop, s_fly, cw // 2, sharpen_pct=ANIMATION_SHARPEN_PCT)
        c.save(os.path.join(fly_kick_out, f"{i:03d}.png"), optimize=True)

    # Keep legacy jump poses in the asset set for fallback/reference use.
    for i, crop in enumerate(jump_crops):
        c = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        paste(c, crop, s_idle, cw // 2, sharpen_pct=ANIMATION_SHARPEN_PCT)
        c.save(os.path.join(jump_out, f"{i:03d}.png"), optimize=True)

    # New ascent poses use the same standing scale, canvas, and feet anchor.
    for i, crop in enumerate(new_jump_up_crops):
        c = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        paste(c, crop, s_jump_up, cw // 2, sharpen_pct=ANIMATION_SHARPEN_PCT)
        c.save(os.path.join(jump_up_out, f"{i:03d}.png"), optimize=True)

    output_dirs = (idle_animation_out, walk_out, jab_out, strong_punch_out,
                   head_kick_out, fly_kick_out, jump_out, jump_up_out)
    total = sum(os.path.getsize(os.path.join(directory, name))
                for directory in output_dirs for name in os.listdir(directory)
                if name.lower().endswith(".png"))
    total += os.path.getsize(os.path.join(OUT_ROOT, "idle.png"))
    total += os.path.getsize(os.path.join(OUT_ROOT, "shadow.png"))
    print(f"wrote {len(idle_animation_crops)} idle-loop + {len(walk_crops)} walk + "
          f"{len(jab_crops)} jab + {len(strong_punch_crops)} strong-punch + "
          f"{len(head_kick_crops)} head-kick + {len(fly_kick_crops)} fly-kick + "
          f"{len(jump_crops)} legacy jump + {len(new_jump_up_crops)} new jump-up frames "
          f"plus reference idle/shadow; total={total // 1024} KB")
    return 0


if __name__ == "__main__":
    print("Use `python tools/prep_sprites.py`; this file is the internal normalizer.")
    sys.exit(2)
