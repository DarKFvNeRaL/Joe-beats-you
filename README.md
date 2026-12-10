# Joe Beats You

A **2.5D side-scrolling beat 'em up** built from scratch with **Godot 4** (GDScript).
Classic depth-lane gameplay in the spirit of *Streets of Rage* / *Final Fight*: move
left/right and up/down a walk lane, use Joe's four-hit combo, jump kick and special,
and push down one long street while enemy groups stream in from the right.
Renders **natively at 1920×1080**.

## Requirements

- [Godot 4.2+](https://godotengine.org/download) (tested against 4.3)
- Python 3 with Pillow, NumPy and SciPy (only for rebuilding character assets)

## Run

```bash
# open the project in the Godot editor, then press F5 — or:
godot --path .
```

## Validate

```bash
godot --headless --path . res://tools/combo_test.tscn
godot --headless --path . res://tools/spawn_pacing_test.tscn
python tools/normalize_joe_palette.py --check
python tools/normalize_enemy_punk_palette.py --check
python tools/normalize_game_sprite_scale.py --check
python tools/normalize_small_joe_frames.py --check
godot --headless --path . --script res://tools/verify_joe_spriteframes.gd
```

## Rebuild character assets

```bash
python tools/prep_sprites.py
python tools/normalize_joe_palette.py
python tools/build_enemy_punk_idle.py
python tools/build_enemy_punk_walk.py
python tools/build_enemy_punk_jab.py
python tools/build_enemy_punk_punch_1.py
python tools/build_enemy_punk_reactions.py
python tools/normalize_enemy_punk_palette.py
python tools/normalize_game_sprite_scale.py
godot --headless --editor --path . --import
godot --headless --path . --script res://assets/fix_png_import.gd
godot --headless --editor --path . --import
godot --headless --path . --script res://tools/build_joe_spriteframes.gd
godot --headless --editor --path . --import
```

Joe's power-punch runtime art uses source frames 1–9 from
`animations/joe/New power punch/`; source frames 10–11 remain archived and are
not played. Joe's new idle art is in `animations/joe/New idle/1.png`–`23.png`;
it plays 1→2→…→23→22→…→2 at 23 fps (44 frame steps, about 1.91 s per
ping-pong cycle). The authored frames provide all idle motion; no extra shader
bob is layered over them. The older guard pose remains only as a processing,
palette, and reference asset. Joe's no-attack jump-up source is in
`animations/joe/New jump up/1.png`–`7.png`; frame 7 is shown at the apex, and
frames reverse with jump height on descent. Frame 1 finishes the descent and
is held on landing; the old landing pose is no longer used. Jump physics/timing
remain unchanged. The legacy three-pose fallback is in
`animations/joe/strong punch/1.png`–`3.png`, and enemy hard-stun art still uses
its source frame 3. The jumping head-kick source remains in
`animations/joe/New head kick/`; numeric order is 1, 2, 3, 4, 5, 7, 8 (source
frame 6 is absent), with source frame 8 as the peak. The grounded fourth-combo
kick has a separate six-frame sequence in `animations/joe/head kick/1.png`–`6.png`;
source frame 4 is full extension and is held for 0.25s in the 0.52s move. The
no-attack jump-up and airborne kick use the same 0.75 runtime scale as idle,
with the authored silhouettes and extended head-kick pose preserved; no
airborne zoom or gameplay timing change is added. The processed walk animation
is the canonical source for Joe's skin tone and clothing swatches. All 29 Joe
walk PNGs are 10% narrower horizontally, about the fixed canvas center; their
height, 307×539 canvas, and foot baseline are unchanged.

The punk's replacement reaction frames 1–4 are in
`animations/enemy_punk/knocks_stuns_v2/`; frame 5 there is the user-supplied prone
pose. The original GitHub frame 5 is retained as `github_5_unused.png`. Jab 1 uses
source frame 2, jab 2 uses source frame 1, and strong-punch hard stun uses frame 3.
Head/flying knockdowns use frame 4 in the air, then the horizontally flipped
prone frame 5 on the ground. Enemy KOs use the same poses and full ~400px-wide,
~180px-high kick arc, then fade on the prone frame. Joe keeps its 307×539 canvas (Godot imports it to 291×512 with the existing
512px limit); the punk keeps its 372×241 canvas and y=235 feet anchor. Joe's
walk-derived palette maps every runtime frame to the same approved color set.
After both art pipelines finish, `tools/normalize_game_sprite_scale.py` measures
the longer side of each visible alpha bound (so a horizontal pose is compared
as if turned upright), including Godot's 512px import limit, each Sprite2D scale,
and the fixed 1.10 character-size multiplier. The Joe 0.75 Sprite2D scale,
source animation files, and timing are unchanged. Joe's generated PNGs have been
restored to the sizes produced from the supplied `animations/joe/` sources;
neither the shared factor nor the former per-frame 205/215-unit pass is applied
to Joe. The 223-unit size cap now applies to enemy-punk PNGs only, with the
existing factor `0.862669245648` (86.26692456%). Depth-lane zoom remains
disabled. The manifest records the punk-only factor and the Joe source-pipeline
size policy in `assets/characters/shared_sprite_scale.json`.

The Joe palette mapper preserves canvas and alpha and writes copies under
`assets/characters/joe_palette/`. Run `python tools/normalize_joe_palette.py`
after geometry-only rebuilds to keep the approved palette stable; use
`--refresh-palette` only when the walking source colors intentionally change.
`tools/normalize_small_joe_frames.py` is a non-mutating compatibility check.
The punk's per-pose normalizer sets its relative standing, stun, and prone sizes
before the punk-only height cap is applied. Punk skin/hair colors use the
approved palette in `tools/enemy_punk_palette.json`; the
1327×826 punk builder canvas is staging only. `assets/fix_png_import.gd` applies
lossless, no-mipmap import settings with a 512px limit; nearest sampling is set
on the runtime CanvasItems.

## Controls

| Action | Keys |
| --- | --- |
| Move (X / depth lane) | `WASD` or Arrow keys |
| Attack / queue the ground combo | `Z` or `J` |
| Jump | `X` or `K` |
| Air head kick | Jump, then tap attack while airborne |
| Special (costs 5 HP, hits all around, has armor) | `C` or `L` |
| Pause | `Enter` or `Esc` |
| Start / restart | `Enter` |

## What's in the box

- **Depth-lane movement** — `position.y` is logical depth and drives y-sorting;
  moving vertically does not zoom characters. Jumping uses a *visual-only* offset,
  so it never fights the lane axis.
  Joe's horizontal/lane movement and walk-cycle playback are 28% below their original rates
  (an additional 10% reduction from the previous settings); air control uses the same reduced
  movement speeds. Jump gravity is 10% lower, and launch speed is tuned for a 10% higher
  apex (about 189 px), with slightly longer airtime. Pose-matched character shadows cast
  south from the feet at 50% opacity and stay planted while jumping.
- **Combat** — startup/active/damage frames per attack, manual hitboxes, juggle
  immunity while airborne, i-frames, knockback, graded hitstun, knockdown and
  **hit-stop**. No screen shake.
- **Player moveset** — tap attack during each move to queue the four-hit sequence:
  jab (0.52s soft hitstun) → jab (0.52s soft hitstun) → strong punch (0.70s
  hitstun) → head kick (1.05s knockdown). Most non-walk animation playback is
  reduced by 20%; walking stays at its existing rate. Joe's seven-frame jab
  plays 1→2→3→4→5→6→7, holds frame 7 for seven units (~0.128s), then retracts
  6→5→4→3→2→1 within the unchanged 0.3467s move. Its active hit window is
  0.11–0.23s, centered on the held pose; misses use the same duration so the
  full return animation can finish. Both combo jabs use this animation and
  apply no directional knockback, while their hit shake lasts through the full
  0.52s soft stun; the strong punch supplies the ground combo's pushback. The new power punch
  keeps its 0.575s duration and exact
  1→2→3→4→5→6→7→8→9→8→7→6→5→4→3→2→1 order, but redistributes its 23
  units to 6 up / 11 held / 6 back (~0.150s / 0.275s / 0.150s). Its
  0.10–0.24s active window and all other move/gameplay timings are unchanged.
  The fourth-combo head kick uses the linked six-frame grounded sequence in
  `animations/joe/head kick/1.png`–`6.png`: frames 1→2→3 rise, source frame 4 is
  the full-extension peak held for exactly 0.25s (0.14–0.39s), then frames 5→6
  recover. The move remains 0.52s with its 0.16–0.31s active hit window
  unchanged; the peak spans that entire window. Separately, the airborne jump
  kick uses `animations/joe/New head kick/` source frames 1→2→3→4→5→7→8
  (source frame 6 is absent), follows jump height up to peak frame 8 (held
  across the upper 30% of the arc), then reverses on descent and holds source
  frame 1 at landing. Its existing 0.34s move and 0.07–0.18s active window are
  unchanged; fly-kick poses remain the fallback when the seven-frame jump
  sequence is unavailable. Head-kick and flying-kick knockdowns share a continuous arc of about
  400px horizontally and 180px high, holding source frame 4 in flight and the prone
  frame 5 on landing. Enemy KOs use the same arc and art pair, then settle on frame 5.
  Surviving enemies begin a 1.5s grounded recovery hold only after the knockdown
  rebound finishes; the original hit-to-rebound behavior is unchanged. The strong
  punch holds its extended pose while
  directional movement remains active (0.625s on a miss, original 0.34s move on
  a hit) and pushes the enemy back farther than either jab; the following head
  kick is the 1.05s knockdown finisher. The super-armored 360° special costs 5 HP.
- **Enemy AI** — approach, lane alignment, spacing/back-off, attack cooldowns,
  crowd separation. Two archetypes: `thug` (40 HP) and `bruiser` (48 HP). Both
  survive the 28-damage ground combo plus one 8-damage flying kick (36 total).
- **Enemy streaming** — one continuous 21600 px stage; invisible groups
  (3 per 7200 px segment, ×3) queue their members just off the right edge.
  Only one enemy is active at a time; after a KO, the next enters once the
  previous fighter has faded. No camera locks or wave banners.
- **Hybrid art** — real sprite art for Joe (23-frame idle ping-pong at 23 fps,
  29-frame walk, seven-frame jab from `animations/joe/New Jab/1.png`–`7.png`,
  nine-frame power punch from `animations/joe/New power punch/1.png`–`9.png`,
  seven-frame jumping head kick from `animations/joe/New head kick/` (source
  order 1→2→3→4→5→7→8, peak 8 held, then 7→5→4→3→2→1), seven-frame
  no-attack jump-up from `animations/joe/New jump up/1.png`–`7.png` (1→7→1;
  frame 7 at apex; source frame 1 lands; old landing pose unused). The ground
  combo has a separate six-frame kick from `animations/joe/head kick/1.png`–`6.png`,
  with source frame 4 held for 0.25s. The airborne kick reuses the jumping
  head-kick frames by jump height, holds peak 8 through the upper arc, reverses
  on descent, and holds source 1 at landing (legacy fly-kick fallback), built by
  `python tools/prep_sprites.py`. The regular thug
  now uses the uploaded punk art with a five-frame idle ping-pong at 3 fps
  (half the former speed: 1–2–3–4–5–4–3–2), and a 23-frame walk cycle.
  Its nine-frame jab from `animations/enemy_punk/jab_v2/1.png`–`9.png` plays
  1→2→3→4→5→6→7→8→9, holds peak frame 9, then returns 8→1 within the
  existing 0.44s move; the 0.15–0.26s active window is unchanged. Its 12-frame
  Punch 1 plays frames 1→12, holds peak frame 12 four times longer than a regular frame,
  then reverses 11→1. Source frames are under
  `animations/enemy_punk/punch_1_v2/`. The strong punch lasts 0.90s, with
  its 0.40–0.50s hit window centered on the held peak. A thug may throw
  Punch 1 only after landing two jabs; misses and blocked hits do not count.
  Reaction art uses new source frame 2 for jab 1 and frame 1 for jab 2,
  strong-punch hard stun uses frame 3, and head/flying knockdowns use new frame 4
  airborne then the horizontally flipped user-supplied prone frame 5 on the ground.
  Head- and flying-kick knockdowns use the same ~400px-by-180px ballistic arc;
  enemy KOs reuse that arc and settle on the prone pose.
  Surviving knockdowns get one subtle ~10px rebound on first ground impact. Every KO rebounds once by ~20px for either team; Joe's rebound follows his existing fall/tilt. Other attacks retain their prior timing and damage.
  The punk uses its PNG scaling pass; the procedural bruiser remains a separate vector-drawn
  style. Bruiser details and combat effects remain procedural, while user panoramas/road art build
  the stage.
  Non-hit sprite changes use a subtle 55ms alpha blend and faint afterimage;
  landed enemy hits shake for their move-specific stun duration (0.52s jabs,
  0.70s strong punch); knockdown finishers do not shake. Shake uses ~14Hz
  horizontal / ~18Hz vertical motion (capped at ~10px / ~4px), with no blinking
  or hit afterimage.
  Characters stay fully visible during invulnerability. Nearest-neighbor filtering keeps the pixel art crisp.
- **HUD** — Joe's portrait beside the trimmed sci-fi HP frame; ten color
  segments show health from red (last) through green (first to disappear), plus
  score, lives, foe counter, banners, title / pause / game-over / stage-clear screens.

## Project layout

```
joe-beats-you/
├── project.godot            # window, autoloads, renderer
├── animations/enemy_punk/      # original punk source animation frames (.gdignore)
├── assets/characters/joe_307x539/ # Joe source-pipeline frames
├── assets/characters/joe_palette/ # color-harmonized Joe frames + SpriteFrames
├── assets/characters/enemy_punk/{idle,jab,punch_1,reactions,walk}/ # normalized punk frames
├── autoload/
│   ├── input_setup.gd       # input actions registered in code
│   ├── game_state.gd        # phase, score, lives, pause
│   └── hitstop.gd           # freeze-frames on hit
├── scenes/
│   ├── main.tscn            # entry scene
│   ├── player.tscn  enemy.tscn  hud.tscn
├── scripts/
│   ├── main.gd              # enemy groups, stage pattern, game flow
│   ├── fighter.gd           # shared movement/combat base class
│   ├── player.gd  enemy.gd
│   ├── camera_rig.gd        # exact follow + limits
│   ├── art/fighter_art.gd   # Joe/punk sprites + procedural bruiser art
│   ├── art/stage_art.gd     # parallax textures + runtime FX
│   └── ui/hud.gd
├── tools/
│   ├── prep_sprites.py      # Python character-asset entry point
│   ├── normalize_joe_palette.py # walk-reference skin/clothing palette
│   ├── joe_palette.json     # walk-derived Joe palette snapshot
│   ├── enemy_punk_palette.json # approved fixed punk palette
│   ├── build_joe_spriteframes.gd
│   ├── build_enemy_punk_idle.py
│   ├── build_enemy_punk_walk.py
│   ├── build_enemy_punk_jab.py
│   ├── build_enemy_punk_punch_1.py
│   ├── build_enemy_punk_reactions.py
│   ├── enemy_punk_runtime_canvas.py
│   ├── normalize_enemy_punk_palette.py
│   ├── normalize_game_sprite_scale.py
│   ├── normalize_small_joe_frames.py
│   └── verify_joe_spriteframes.gd
```

## Roadmap

- [ ] Add player hit/death poses; create a unique punk death pose (KOs currently reuse the knockdown flight frames) and replace remaining procedural enemy poses
- [ ] SFX + music (hit confirm, whiff, stage theme)
- [ ] Grabs, throws, run attacks, downed attacks
- [ ] More enemy archetypes (knife, projectiles, charger) + a boss
- [ ] Stage 2, lives/continue screen, 2-player co-op
