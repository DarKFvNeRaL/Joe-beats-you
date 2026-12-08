# HANDOVER — Joe Beats You

> **For the next builder/agent:** everything you need to continue this project is in
> this file. Read it before touching the code. Last updated: 2026-12-05.

---

## 1. What this is

A **2.5D side-scrolling beat 'em up** ("Joe Beats You") built from scratch with
**Godot 4.3 / GDScript**, in the style of *Streets of Rage* / *Final Fight*:

- Depth-lane movement (up/down = depth, y-sorted, depth-scaled sprites)
- **Uninterruptible armored jab** (0.3467 s, body frozen — no mash-
  restart, no walk/jump/special, incoming hits deal 0 —2026-12-07),
  air kick, HP-cost special with super armor (the old 3-hit chain was
  removed on request and must not be restored without asking)
- Enemy AI (thug / bruiser) with approach / spacing / cooldown behaviour
- One continuous **21600 px** stage: 9 invisible enemy groups stream in
  from the right (no camera locks, no wave banners); HUD, title / pause /
  game-over / win flow
- Hybrid art: user sprite art (idle + 57-frame walk + 7 jab frames) + user parallax-1,
  -2 and -3 panoramas; enemies, stage street and FX still procedural
- **Native 1920×1080** rendering
- **Web (HTML5) export** for browser preview

**Repo:** https://github.com/DarKFvNeRaL/Joe-beats-you
**Stack:** Godot 4.3 (project tagged `config/features 4.2`, so 4.2+ opens it)

---

## 2. How to run & build

### Editor
```bash
godot --path .        # then F5, or open project.godot in the Godot 4.3+ editor
```

### Headless validation (what CI/agents should run)
```bash
godot --headless --path . --import          # must print no SCRIPT ERROR
godot --headless --path . --quit-after 120  # boots main scene 120 frames
```

### Web export
Templates are installed at:
`~/.local/share/godot/export_templates/4.3.stable/`
(needs at minimum `version.txt`, `web_nothreads_release.zip`, `web_nothreads_debug.zip`
— extracted from `Godot_v4.3-stable_export_templates.tpz`)

```bash
mkdir -p dist
godot --headless --path . --export-release "Web" dist/index.html
```

Serve `dist/` from a static server **with `application/wasm` MIME** for `.wasm`
and `Cache-Control: no-store` (example used: a ~20-line Python
`http.server` on `0.0.0.0:8093`). The browser preview loads ~35 MB of engine.

---

## 3. Project layout

```
project.godot            # 1920×1080 viewport, autoloads, gl_compatibility
export_presets.cfg       # Web preset (export_path=dist/index.html)
autoload/
  input_setup.gd         # input actions registered IN CODE (see §6.1)
  game_state.gd          # phase enum, score, lives, trauma, pause toggle
  hitstop.gd             # freeze-frames via Engine.time_scale=0 (§6.4)
scenes/
  main.tscn  player.tscn  enemy.tscn  hud.tscn
scripts/
  main.gd                # enemy groups (right-side stream), stage content
                         # pattern ×3, respawn, title/game-over/win flow
  fighter.gd             # ALL shared movement/combat logic (base class)
  player.gd              # combo table + input handling
  enemy.gd               # AI + enemy attack table (class_name Enemy)
  camera_rig.gd          # follow + limits + trauma shake
  art/fighter_art.gd     # PROCEDURAL character drawing (to be replaced — §7)
  art/stage_art.gd       # procedural night street + parallax 1+2+3 (1080p coords)
  ui/hud.gd              # health/score/lives/banners/overlays (Control._draw)
```

### Key architectural rules — do not break these

1. **Depth vs jump:** `position.y` is *logical depth only* (lane). Jumping is a
   **visual offset** (`jump_height` applied to `art.position.y`). Never move
   `position.y` for jumps — it would corrupt y-sorting and lane clamping.
2. **Coordinate system:** the game is authored natively in **1920×1080 units**.
   The old 640×360 design values were multiplied ×3. Timings (seconds) and
   damage were deliberately **not** scaled. Character *art* is still drawn in
   640×360 design units and scaled by `Fighter.DESIGN_SCALE = 3.0`.
3. **Fighter ↔ art contract:** `fighter_art.gd` has no logic — Fighter pushes
   pose fields every frame (`facing, moving, hurt, attacking, attack_active,
   attack_name, anim_time, flash, airborne, size_mult`). Any replacement
   renderer (sprite-based, §7) must keep this interface so combat code doesn't
   change.
4. **Manual hit detection:** no physics areas. `_collect_hits()` does AABB
   tests in (x, lane_y) space during each attack's active window. Fighters
   have `collision_layer = 0 / mask = 0` — body-body collision is intentionally
   disabled; arena bounds are clamps (`bounds_x`, `lane_top/lane_bottom`).
5. **Y-sort:** fighters are direct children of `world`
   (`y_sort_enabled`). Props must be **direct children** to sort individually.
   (Wooden crates were removed entirely at the user's request, 2026-12-06.)

### Data to tweak (balance / content)

| What | Where |
| --- | --- |
| Combo damage/reach/knockback/timings | `player.gd` → `COMBO` dict |
| Enemy stats & attacks | `enemy.gd` → `configure()` + `ATTACKS` dict |
| Enemy AI feel (range, cooldown, alignment) | `enemy.gd` → `aggro_range`, `preferred_range`, thresholds |
| Enemy groups: triggers, composition, right-side spawn | `main.gd` → `GROUPS` |
| Stage length / lane bounds | `main.gd` → `STAGE_WIDTH`, `LANE_TOP/BOTTOM` |
| Jump height / airtime | `fighter.gd` → `JUMP_GRAVITY` (2940) + `player.gd` → `jump_velocity` (990) |
| Depth scaling range | `fighter.gd` → `lerpf(0.90, 1.10, depth_n)` |
| Camera shake strength | `camera_rig.gd` (27/21 px at full trauma) — **feed removed**: no `add_trauma` calls remain (shake-on-hit disabled by request) |

### Controls (input actions are in `input_setup.gd`)

| Action | Keys |
| --- | --- |
| move_left/right/up/down | WASD + Arrows |
| attack | Z / J |
| jump | X / K |
| special | C / L (costs 5 HP, min 1 HP, 360°, super armor) |
| pause | Enter / Esc (only toggles in PLAYING phase) |
| start/restart | ui_accept (Enter/Space) |

---

## 4. What was implemented (chronological)

**Pass 1 — vertical slice (640×360):**
project scaffold · autoloads (input/state/hitstop) · `Fighter` base with
depth-lane movement, jump-as-visual-offset, state machine (IDLE/WALK/ATTACK/
HURT/DEAD) · player combo (jab→hook→upper buffered mid-attack), air kick,
special · enemy AI with separation · manual hitboxes + i-frames + knockback ·
hit-stop (screen shake on hit removed by request) · streamed enemy groups on one continuous stage (no locks/banners) · HUD + full
screen-flow (title/pause/game-over/win) · stage art (parallax 1 =
`assets/stage/parallax1.png` factor 0.05, zoom 0.935×, anchor 265 px
above horizon; parallax 2 = `assets/stage/parallax2.png` factor 0.10,
zoom ≈2.20×, −205 px from centre; parallax 3 = `assets/stage/parallax3.png`
street/shops layer, factor 0.50 (user), zoom ≈2.36×, ORIGINAL file byte-for-byte
(no processing/blend — standing rule), content-anchored above its transparent
tail; parallax 4 = `assets/stage/parallax4.png` road strip, factor 0.50 (same
as 3), native ×1.10 (3243×270), content-bottom on the screen edge (fills game
y 905-1080), byte-for-byte — all integer world steps; box FX on p3:
soft pulsing glow on the oni neon (fx .9505/fy .7027) + two slow drifting
shadow blobs on the marked facade column (fx .626, rows ~1650/1950),
runtime-gradient only, art untouched — all integer world steps; procedural sky/shops/street
vignette still commented out) & procedural fighters · README. (Wooden
crates removed at the user's request, 2026-12-06 —
`scripts/props/crate.gd` deleted.)

**Pass 2 — validation:**
Headless Godot 4.3 import + boot checks, plus a temporary **bot harness**
(`tools/smoke_test.gd`, autoloaded only during tests) that plays the game via
`Input.action_press/release`: full playthrough → WIN, score 1200, including a
death→respawn cycle, **0 script errors**. (Harness was removed after each
validation; see §6.5 to recreate.)

**Pass 3 — native 1080p refactor:**
All spatial constants ×3 (lanes, stage 7200 px, waves, hitbox reaches,
knockback velocities, jump physics 2940/990, HUD layout + font sizes, stage
art, camera limits/shake/smoothing). Timings & damage untouched.
Verified by re-running the bot playthrough → WIN, 0 errors.

**Pass 4 — web export:**
`export_presets.cfg` (Web), templates installed, `dist/` build, static preview
server with correct wasm MIME. `dist/` is **gitignored** (35 MB wasm).

**Pass 5 — character art, shadow & combat pass (2026-12-07, commits
`89d5c9c`…`37ede79`):**
- **2.5D shading:** `shaders/fighter_25d.gdshader` on the player —
  4-tap Sobel normals × fixed screen-space key light, diffuse/specular/
  rim/sky-tint/contrast, plus a subtle extrusion stack (`stack_layers
  3 / shade 0.12 / fade 0.15` — a 5-layer/0.18 build was rejected by the
  user as "too much… exaggerated outlines"; do not darken or widen it
  without asking). All 65 character textures mipmapped +
  `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS` (never trade blur for shimmer).
- **Idle rebuilt from jab frame 1** (`idle_from_jab`): byte-identical to
  `jab/000.png`, so idle→jab has zero pop and the old illustration's
  palette/shadow mismatch is gone (old `animations/joe/idle.png` is now
  the fallback path only).
- **Idle breathing is upper-body only:** shader uniforms `idle_bob`
  (±2 px, pushed only in the idle branch) + `idle_hip = 0.575` (the
  belt) displace fragments ABOVE the hip; legs, feet and the shadow
  stay planted. The old whole-sprite bob moved the baked shadow too —
  user: "he is levitating".
- **Walk sizing:** `WALK_GROW = 1.027425` (mean-solid body → +3 % over
  parity) and `WALK_FAT = 1.02` (walk-only width pass at source res
  before the BOX downscale — idle/jab widths untouched). Canvas
  162×230, feet row-aligned; idle/jab bodies exactly 220 tall.
- **Walk skin tone matched** to idle/jab (`match_skin_frame`): one gain
  per frame from the head zone, applied to skin-mask pixels only —
  alpha byte-identical, 0 changed px outside the mask.
- **Contact shadow (idle + walk + jab):** `shadow.png` = the idle
  silhouette, pure black, Gaussian-blurred; drawn squashed 0.18 under
  the stance (shape comes from the character, not an oval),
  `SHADOW_ALPHA = 0.8`, mirrors with facing, and offsets by
  `-position.y` so it stays planted while a jump lifts the node.
  Rejected along the way: ellipse blob "too basic", full southward
  silhouette cast (reverted), 0.494 opacity "still transparent".
- **Jump animation** (`animations/joe/up jump no attack`, user-pushed
  `10f15be`): 6 frames — sources {2,3,4,5,7,8}, **source 9 dropped**
  by user (landing plays 7, 8, then idle). Sources 4 and 5 are drawn
  ~10 % small (raw heads 134/141 vs 148–150) → painted at **1.21×**
  (`JUMP_SCALE_UP` in the pipeline — two stacked +10 % rounds; heads
  now run slightly large, dial to ~1.15 if the tuck reads bobblehead). `JUMP := [IDLE, jump/000…005,
  IDLE]` — literal `idle.png` at BOTH ends (user rule, byte-identical
  by construction). Frames cropped union-X + own-bottom-Y: the source
  bakes height into the airborne frames (feet 217/243 raw px above the
  ground line), which would double-count against the physics node —
  stripping it makes the node provide ALL the lift. Playback: the rise
  maps phase 0→0.5 onto frames 0→4 (takeoff = idle, apex = source 5)
  and then **freezes on frame 5 for the whole descent**; on touchdown a
  **landing absorb** plays source 7 (0.10 s) → source 8 (0.10 s) →
  idle — it outranks walk for those 0.20 s, and a new jump/jab cancels
  it. Branch ranks jab → jump (`airborne && !attacking`) → landing
  absorb → walk → idle. **Rise skips source 2** (the crouch) — takeoff
  goes standing → 3 → 4 → 5 (`rise_map` in `fighter_art.gd`); the file
  and list entry stay, it's simply never displayed going up.
  **Landing freeze:** `_on_land` sets `land_lock = 0.15` (`player.gd`)
  — walk/lane input and jump are locked for 0.15 s (jab stays
  allowed); if a direction is held at unlock, walk takes over
  immediately (leftover absorb skipped, no pose-slide). Canvas
  169×230 (jump union width; bodies still 220 / feet 229).
- **Jab uninterruptible + frozen + armored (user choice "full armor"):**
  the `f999d47` mash-restart block is gone — while `State.ATTACK`
  input just returns (no walk/jump/special; position/lane frozen
  because only `_tick_attack` runs), and `"armor": true` makes
  `take_hit` deal 0 and never break the animation. Mash output is now
  capped at one hit per 0.3467 s → smoke WIN moved ~14500 → 20239.

---

## 5. Bugs found & fixed (READ THIS — history repeats)

| # | Bug | Root cause | Fix | How to avoid |
| --- | --- | --- | --- | --- |
| 1 | `Parse Error: variable type inferred from Variant` at `fighter.gd` | `var x := lerp(...)` — `lerp()` returns **Variant**, and Godot 4.3 treats that inference warning as an error | used `lerpf()` | With `:=`, always use the typed variants: `lerpf/maxf/minf/absf/clampf/snaf...` — never `lerp`, `max`, `min` on floats |
| 2 | `Nonexistent function 'get_screen_center'` every frame | Godot 4.3 Camera2D method is `get_screen_center_position()` | renamed both call sites | Verify API against the *running* version: `ClassDB.class_get_method_list("Camera2D")` in a headless script — don't trust memory across versions |
| 3 | Web export failed: missing `web_nothreads_*.zip` | The default Web preset uses the **nothreads** templates; only `web_release.zip` was extracted | extracted `web_nothreads_release/debug.zip` from the tpz too | When installing templates from the tpz, extract every file matching the preset's expectation (check the exact error text — it prints the expected path) |
| 4 | Export failed: "Target folder does not exist" | Godot does not create the output directory | `mkdir -p dist` before `--export-release` | Always pre-create export paths |
| 5 | Simulated held input died after ~2 s (`move_right` silently released) | **Godot 4.3 quirk:** `Input.parse_input_event()` with `InputEventAction` releases other held action states | harness switched to `Input.action_press()/action_release()` (proven: multiple holds coexist, and `action_press` raises `is_action_just_pressed` on the same frame) | For *programmatic* input (tests/bots), never use `parse_input_event(InputEventAction)` for holds; use `action_press/release`. Real keyboard events are unaffected |
| 6 | Download died with curl exit 23, disk full | `/tmp` is a **992 MB tmpfs**; the 1.0 GB Godot tpz filled it | moved download to `/home/user/.cache/` (has 20+ GB) | Big files → `/home/user/.cache` or `/home/user`, never `/tmp` |
| 7 | Bot appeared "stuck" barely moving | Design behaviour: **attacking roots you** (no movement during ATTACK state). The bot spammed attack every 12 frames → attack-locked ~100 % of the time | harness only attacks while `enemies_alive > 0` | When writing test bots, mirror real player behaviour; rooting during attacks is intentional beat-'em-up design |
| 8 | (design near-miss) Enter both *starts* the game and *pauses* it | Same key bound to `pause` + `ui_accept`; same-frame double fire | `GameState._pause_armed` latch: pause only fires after the key was **released once** while phase == PLAYING | When one key has two roles gated by phase, add a release-latch so the first press can't leak into the second role |
| 9 | Walk skin-tone match silently changed 0 px (three debug rounds) | gains measured in RAW coordinate spaces: 1920×1080 walk rows 0–60 = only the bright crown highlight (<50 px → `continue`), raw idle rows 0–60 = empty space above the head (content starts y=65 → target `None`) | measure target AND frame in the SAME space — the shipped idle canvas, rows 0–60 = head+chest; apply gains after `paste` | Any per-image statistic: first confirm both sides are in identical coordinates/crops. Wrong-space code fails *silently* (guard `continue`/`None` return, no error) |

---

## 6. Engine/runtime gotchas specific to this project

### 6.1 Input actions live in code
`autoload/input_setup.gd` registers actions in `_enter_tree()` — `project.godot`
has **no `[input]` section** (avoids hand-writing InputEvent serializations that
break across versions). Add new actions there.

### 6.2 Autoload order matters
`InputSetup → GameState → Hitstop` (project.godot order). All three set
`PROCESS_MODE_ALWAYS` in `_enter_tree` so they run while the tree is paused.

### 6.3 Pause model
Only `GameState` toggles `get_tree().paused` (and only in PLAYING phase).
`main.gd` is pausable by default → it simply stops during pause. HUD is ALWAYS
so overlays still draw.

### 6.4 Hit-stop model
`Hitstop.freeze(sec)` sets `Engine.time_scale = 0.0` and restores it by polling
**real time** (`Time.get_ticks_msec()`) in its own `_process` (which must keep
running → PROCESS_MODE_ALWAYS; note `_process` callbacks still fire at
time_scale 0, only delta is zeroed). Overlapping freezes extend via `maxi` on
the deadline. **Never** restore via a SceneTree timer — a second freeze would
race the first timer.

### 6.5 Test harness
`tools/smoke_test.gd` is committed but **inert**. To run: temporarily add
`SmokeTest="*res://tools/smoke_test.gd"` to `[autoload]` in `project.godot`,
run `--headless --path . --quit-after 30000` (21600 px stage — a full
run needs ~17 k frames; harness timeout is frame 28000), expect
`SMOKE_RESULT: WIN` (score 1200; enemy AI uses `randf`, so the exact
frame varies) and
`grep -c "SCRIPT ERROR" log = 0`, then **remove the autoload line** before
any commit/export (it must never ship).

Bot gotchas (learned the hard way — the game was fine, the bot was wrong):
- Enemies are children of **`main.world`**, not Main; state via
  `main.enemies_alive` / `main.player`.
- Health field is **`health`** (not `hp`); lives are in `GameState.lives`.
- `dx = player.x - foe.x`: **positive means the foe is on the LEFT** —
  inverting this makes Joe walk away and punch backwards (0 score, slow deaths).
- Hold input via `Input.action_press/release` only (§2 gotcha), and log to a
  file — piping Godot through `head` SIGPIPEs the run.
Success criteria: enemy groups stream in from the right at triggers
(7200 px pattern ×3 → x = 1260 / 3600 / 5700 / 8460 / 10800 / 12900 /
15660 / 18000 / 20100) with **no camera locks or banners**, death→
respawn (full HP, i-frames), WIN at phase 3 (all groups spawned + cleared).

### 6.6 Depth-lane numbers (1080p)
- Lane: `y 828 (far) … 1080 (near)` — the red walkable zone the user
  marked on the preview (second marking, image-4: top edge measured at
  game y 828 via HUD calibration; character must never stand on
  parallax 2). Was 645…966, then 791…1080. Enemy spawn lanes were
  remapped proportionally into the band each time. Player start/revive
  y = 828 (on the line). Camera fixed at `y 540`
- Stage: **21600 px wide** (7200 × 3, tripled 2026-12-06); camera limits
  0…21600 **always** (no wave locks — single continuous stage); content
  = one 7200 px pattern (3 groups) repeated ×3
- Player sprite box: **141×220 px** (`base_scale = 1`, pre-scaled art);
  procedural enemies: body height ≈ 132 px (44 design units × 3, `base_scale = 3`)
- Depth scale 0.90 (far) → 1.10 (near); bruiser `size_mult = 1.28`

---

## 7. Asset integration — DONE (2026-12-05)

Implemented as agreed (idle + walk + jab sprites; hurt/jump fall back
to idle + existing FX; enemies stay procedural).

**Pipeline — `tools/process_character.py`** (Python/Pillow/scipy):
- Inputs are versioned in-repo: `animations/joe/idle.png` (user's 2D art,
  native transparent alpha — used as-is; legacy dark-bg shots fall back to
  the flood key; **`IDLE_MIRROR = False` — the art already faces RIGHT,
  same as the walk**; a True setting was bug report #5: the idle then
  rendered opposite to the walk every time the player stopped — now a
  FALLBACK ONLY: since 2026-12-07 the idle is rebuilt from
  `animations/joe/jab/1.png` (`idle_from_jab`, byte-identical to
  `jab/000.png`)), `animations/joe/walking/0021-0077.png` (transparent
  1920×1080) and `animations/joe/jab/{1,2,3,4,6,7,8}.png` (1080², no
  frame 5; 8 ≡ 1) and `animations/joe/up jump no attack/{2,3,4,5,7,8}.png`
  (1080², same native scale as jab → scaled with `s_idle`; source 9
  dropped by user; sources 4/5 painted 1.21× — drawn ~10 % small,
  two stacked +10 % rounds).
- **Idle keying = border-connected flood, NOT a colour ramp.** A ramp
  (22→48 vs bg rgb(41,40,53)) transparency-ate the dark clothing — its
  distance from bg overlaps the ramp (user bug report: "character is now
  transparent"). Instead distance only seeds a flood from the frame border;
  additionally the **floor shadow** (bg-coloured but darker, dist 15–45) is
  caught by testing proximity to the *bg colour line* (`pixel ≈ t·bg`,
  residual < 12) — clothing deviates from that line even when similarly
  dark. Result: solid character, no shadow blob.
- **Walk frames: harden alpha to binary** (≥96 → 255) before downscale —
  the raw renders carry soft body alpha (only ~36 % fully opaque) which made
  Joe ghostly in-game; then largest-connected-component cleanup (kills
  render specks; without it the union bbox lies).
- **Per-source scale** to `TARGET_H = 220`: idle and walk are different
  resolutions — a single shared scale makes Joe shrink when he walks.
  Walk specifically scales by the **mean solid body height**
  (`solid_hs`, alpha>200, ≥6 px/row — the union bbox counts AA fringe
  + shadow sliver and made the walk read smaller than idle), times
  `WALK_GROW = 1.027425` (+3 % height) and widened `WALK_FAT = 1.02`
  (walk only) → walk mean body ≈ 225, canvas height auto-grows
  (`ch = max(220, ceil(crop_h·s_walk))`, currently 230).
- **Skin-tone match** (`match_skin_frame`): walk skin read lighter
  than idle/jab (+6 green) — one gain per canvas-space frame from the
  head zone (rows 0–60), applied to skin-mask pixels ONLY (warm hue
  10–55°, excludes the red stripe/khaki/chrome). Verification standard:
  alpha byte-identical + 0 changed px outside the mask.
- Shared trimmed box + bottom-anchored paste → feet planted, no jitter.
- Outputs: `assets/characters/joe/idle.png` + `walk/000-056.png` +
  `jab/000-006.png` + `jump/000-005.png` + **`shadow.png`** (idle
  silhouette, pure black, blurred — the runtime contact shadow,
  §4 Pass 5), all on one shared canvas (169×230, ~2 MB) +
  regenerates `scripts/art/joe_frames.gd` (path constants + `WALK_FPS
  = 45` + `JUMP` list wrapped with IDLE at both ends).
- **Cycle = the WHOLE clip, 57 frames 0021→0077** (frame 0077 ≈ 0021, seam
  diff at the consecutive-frame level). The earlier "period 25" detection
  was wrong: one stride is ~56 frames (together → one leg leads → together
  → other leg leads), so a 25-frame cut looped only the first half — the
  user's "keeps looping the left leg" report. Tune feel via `WALK_FPS`
  (30 = source-native; 57 frames → 1.9 s full stride).
- **After regenerating art you MUST re-run `--import`** before running or
  exporting — new PNGs have no `.import` yet (runtime: "No loader found"
  → null texture → `get_height` spam).
- Textures use **`load()` at runtime**, not `preload` (import-order safety).

**Renderer — `scripts/art/fighter_art.gd` dual mode** (§3.3 pose
interface unchanged):
- `kind == "player"` → Sprite2D child built lazily in the `kind` setter;
  `base_scale = 1.0`; `position = (-w/2, -h)` (feet at fighter origin);
  `_update_sprite` picks idle/walk/jab from the pose fields (jab driven
  by `attack_progress`), `flip_h = facing == -1`, pushes shader params
  (`facing`, `idle_bob`), hit flash via `self_modulate = Color(3,3,3)`
  (overbright; parent `modulate` keeps alpha for spawn/invuln effects).
  `_draw` (parent CanvasItem, under the sprite) renders the contact
  shadow in every state — `SHADOW_SQUASH 0.18 / SHADOW_ALPHA 0.8`,
  `load()`d `shadow.png`, flip with facing, `-position.y` for jumps.
- All other kinds → procedural draw as before **plus `queue_redraw()`
  each frame** (latent bug fixed: the original `_draw` never re-ran, so
  procedural walk legs/hurt lean/flash were frozen after frame 1).
- `scripts/fighter.gd`: `DESIGN_SCALE` const → `art.base_scale`
  (procedural 3.0, sprites 1.0) in the depth-scale line.
- `project.godot`: `default_texture_filter` 0 → **1 (linear)** — pre-scaled
  art wants bilinear; procedural paths unaffected.

**Art notes:** idle is near-frontal (user's pose), walk frames face RIGHT —
`flip_h` handles `facing == -1`. Breathing = shader upper-body bob on
`anim_time` (idle only; feet planted — see §4 Pass 5).
**Screen shake on hit removed by request** (2026-12-05): the
`GameState.add_trauma(...)` call at the end of Fighter's hit-confirm was
deleted; `camera_rig.gd`'s trauma shake code still exists but nothing
feeds it (re-add by calling `GameState.add_trauma()`).

**Validation:** §6.5 harness → **WIN ~frame 5000, score 1200, 0 SCRIPT
ERROR** (4988 latest, no deaths post-difficulty-pass; procedural baseline
was 5523); death+respawn path still exercised in earlier runs; web
re-exported. All raw inputs live in `animations/joe/` so the pipeline is
reproducible from the repo alone.

**User bug reports fixed (2026-12-05):** (1) walk looped one leg → cycle
was cut at 25 of ~57 frames; (2) screen shake on hit → trauma call
removed; (3) character semi-transparent → keying ate dark clothing +
raw walk alpha was soft (both fixed as above); (4) weird shadow between
the legs → that was the old idle's floor shadow, replaced entirely by
the user's new idle art (transparent, faces right); (5) idle faced the
wrong way after stopping → `IDLE_MIRROR` had been set True on art that
already faced right — keep it False (orientation verified by pixel
comparison against the source, not by eye: near-frontal art is easy to
misread).

**Difficulty passes (2026-12-05, "game is very hard" → "even easier"):**
- Pass 1: enemy damage `thug_punch 4→3`, `bruiser_smash 9→6`; cooldowns
  initial `0.3–0.9→0.6–1.3 s`, thug `0.9–1.7→1.4–2.3 s`, bruiser
  `1.4–2.4→2.0–3.0 s`; player `max_health 30→38`.
- Pass 2 (same day): damage `3→2` / `6→4`; enemy HP `thug 22→16`,
  `bruiser 45→32`; cooldowns initial `1.0–1.6 s`, thug `1.8–2.8 s`,
  bruiser `2.5–3.5 s`; player `max_health 38→46`.
All values live in `enemy.gd` (ATTACKS + configure + cooldown lines) and
`player.gd` (`max_health`).

**Background removed (2026-12-05, "remove the entire background"), then
parallax 1 re-enabled, then parallax 2, then parallax 3 inserted
(2026-12-06):** `stage_art.gd::_draw` draws **parallax 1 + 2 + 3**
(layer 1 = user's panorama, factor 0.05, zoom 0.935×, raised 265 px;
layer 2 = user's "2nd parallax loop" neon city, transparent sky so
layer 1 shows through, factor 0.10 (user set 0.15 then asked for 2×
layer 1), zoom ≈2.20×, −205 px from centre; layer 3 = user's
"3rd parallax loop" street/shops, factor 0.50 (5× layer 2),
content-anchored above its transparent tail — asset is the user's
ORIGINAL file byte-for-byte (no blend/downscale — user rule); layer 4 =
user's road strip `parallax4.png`, factor 0.50, native ×1.10, content on
the screen bottom edge, also byte-for-byte;
all layers snap to integer world steps) — procedural sky, shops,
street and vignette stay commented out; the scene sits on the solid clear colour
`#0b0b14` (`project.godot` → `environment/defaults/
default_clear_color`). Restore = uncomment the call in `_draw`.
(Earlier that day the user had spotted an unidentified "shadowing at
stage start" and chose to drop the background rather than chase it —
it may return now that the panorama is back; the parallax-1
independence/self-drift request is still parked.)

---

## 8. Roadmap (from README, prioritised)

- [x] §7 asset pipeline (done 2026-12-05: idle + walk integrated, see §7)
- [ ] SFX + music (hit confirm, whiff, stage theme) — none exist yet
- [ ] Real attack/hit/death sprite frames; downed/enemy grab states
- [ ] More enemy archetypes (knife, charger) + boss
- [ ] Stage 2, continue screen, 2-player co-op
- [ ] Balance pass (HP/damage currently tuned only by bot play)

## 9. Known limitations / tech debt

- Player art is real sprites (idle + walk + jab; §7); **all enemy/stage art is
  still procedural placeholder**
- No sound at all
- Balance untested against human players
- `stage_art.gd` redraws the whole screen every frame (fine at this scale;
  batch into textures if the stage grows)
- Parallax 2/3 *procedural* far/mid skylines are **disabled**: the old
  `_px()` projection (`f·world + (1−f)·cam`) put them off-screen once
  `cam_x > ~1950` (they silently vanished after the first wave). Code
  kept in `stage_art.gd` (`_draw_layer_far/_draw_layer_mid`, `_px`) —
  re-enable only with corrected screen math: `screen = world − cam +
  960`. (The user's *texture* parallax 2 — `_draw_parallax2`, factor
  0.10 — and parallax 3 — `_draw_parallax3`, factor 0.50 — are
  separate and enabled; don't confuse them with the procedural pair.)
- Hit detection ignores `facing` for the omni special only — fine, but attack
  rects are simple AABBs (no per-limb hitboxes)
- No CI; validation is the manual headless procedure in §2/§6.5
- `Engine.time_scale` hitstop freezes *everything* including HUD banner timers
  (acceptable: freezes are 50–90 ms)
- **Anti-shimmer/anti-ghost recipe (2026-12-05, user bug report
  "shimmering… ghosting"):** three layers, all load-bearing —
  (1) the character pipeline's final downscale is `Image.BOX`
  (LANCZOS rings on the bold outlines = baked ghost halos), and the
  walk frames get an unsharp pass at FULL resolution *before* that
  downscale — the uploaded animation is inherently softer art than the
  idle illustration (user: "character blurs when I start walking"), and
  pre-sharpening lets BOX average the overshoot into edge contrast;
  a POST-downscale unsharp remains banned (it reintroduces halos), (2)
  character + panorama textures
  import with `mipmaps/generate=true` and draw with
  `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS` (the depth scale 0.90–1.10
  minifies below native density — plain LINEAR aliases every frame),
  (3) `fighter._update_visual` rounds `position`/jump, and `camera_rig`
  follows the player EXACTLY — no lerp: a lerped camera rounded each
  frame advances in uneven steps, wobbling the character ±1px on screen
  only while the camera scrolls (user: sharp with still background,
  blurry/ghosted as soon as the background moves); `position_smoothing_
  enabled` stays off, and the parallax scroll rounds to an integer world
  step so the panorama doesn't resample every frame.
  Also load-bearing: `GameState.set_phase` disarms the pause toggle
  (a press that changes phase must not also toggle pause — otherwise
  the game starts already-paused, which silently froze smoke runs).

## 10. Android build & touch controls

APK (user spec: full-360 digital stick bottom-left, no progressive speed;
A/B/C bottom-right = attack/jump/special, A also confirms `ui_accept`):
- Touch UI: `scripts/ui/touch_controls.gd`, spawned by the `InputSetup`
  autoload `_ready()` on EVERY platform (pad invisible until the first
  touch — desktop never produces one, so keyboard play is untouched).
  Events handled in BOTH `_input` and `_gui_input` (idempotent guards);
  menu-confirm releases are delayed 150 ms so `is_action_just_pressed`
  cannot miss a fast tap. **Tap = Enter on menu screens** (title/
  game-over/win/paused); HUD overlays show "TAP TO START…" on touch.
- Export: preset `Android` in `export_presets.cfg` (arm64-v8a, debug
  keystore `~/.godot/android_debug.keystore`); editor settings live in
  `~/.config/godot/editor_settings-4.tres` (sdk `/home/user/android-sdk`,
  jdk `/home/user/opt/jdk17`). Cmd: `--headless --export-debug "Android"
  dist/joe-beats-you.apk`.
- Load-bearing project.godot flags: `rendering/textures/
  vram_compression/import_etc2_astc=true` (without it Android export fails
  SILENTLY — empty config error), `window/handheld/orientation=0`.

## 11. Git history

Run `git log --oneline`. Remote: `origin =
https://github.com/DarKFvNeRaL/Joe-beats-you.git`, branch **`main`**
(`dist/`, `.godot/` are gitignored; `.svg.import` files are committed).
Auth for pushes: classic PAT in `~/.git-credentials` (user holds the
revocation link).
