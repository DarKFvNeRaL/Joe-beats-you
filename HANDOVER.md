# HANDOVER — Joe Beats You

> **For the next builder/agent:** everything you need to continue this project is in
> this file. Read it before touching the code. Last updated: 2026-12-08.
>
> **Standing user instruction:** Before every change to code, art, configuration,
> exports or Git, read this handover and its relevant bug/decision notes first
> to avoid repeating mistakes, bugs and errors. After the work, update this file
> with the change and validation results before committing or pushing.

---

## 1. What this is

A **2.5D side-scrolling beat 'em up** ("Joe Beats You") built from scratch with
**Godot 4.3 / GDScript**, in the style of *Streets of Rage* / *Final Fight*:

- Depth-lane movement (up/down = depth, y-sorted, depth-scaled sprites)
- **Uninterruptible armored jab** (0.3467 s on hit; a whiff ends at 0.15 s if
  no enemy is hit by then; body frozen — no mash-restart, no walk/jump/special,
  incoming hits deal 0 —2026-12-07),
  air kick, HP-cost special with super armor (the old 3-hit chain was
  removed on request and must not be restored without asking)
- Enemy AI (thug / bruiser) with approach / spacing / cooldown behaviour
- One continuous **21600 px** stage: 9 invisible enemy groups stream in
  from the right (no camera locks, no wave banners); HUD, title / pause /
  game-over / win flow
- Hybrid art: Joe sprite art (idle + 29-frame walk + 4-frame jab + three-pose
  jump using raw frames 1, 2, and 4 + one held fly-kick pose) + user parallax/road
  art; enemies and combat FX
  remain procedural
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
godot --headless --path . --script res://tools/verify_joe_spriteframes.gd
godot --headless --path . --quit-after 120  # boots main scene 120 frames
```

### Web export
The export preset file is ignored by `.gitignore` and is **not present in a fresh clone**;
create/configure the local `export_presets.cfg` before exporting. The previous workspace
had templates at `~/.local/share/godot/export_templates/4.3.stable/`
(needs `version.txt`, `web_nothreads_release.zip`, and `web_nothreads_debug.zip`
from `Godot_v4.3-stable_export_templates.tpz`).

```bash
mkdir -p dist
godot --headless --path . --export-release "Web" dist/index.html
```

Serve `dist/` from a static server **with `application/wasm` MIME** for `.wasm`
and `Cache-Control: no-store` (example used: a ~20-line Python
`http.server` on `0.0.0.0:8093`). The browser preview loads ~35 MB of engine.

`dist/` is gitignored by default. If the user asks to push the browser build,
force-add the complete `dist/browser-preview/` export (`git add -f
dist/browser-preview/`). Do not force-add/rebuild the APK unless requested.

---

## 3. Project layout

```
project.godot            # 1920×1080 viewport, autoloads, gl_compatibility
export_presets.cfg       # local/ignored; absent from fresh repo clone
autoload/
  input_setup.gd         # input actions registered IN CODE (see §6.1)
  game_state.gd          # phase enum, score, lives, trauma, pause toggle
  hitstop.gd             # freeze-frames via Engine.time_scale=0 (§6.4)
scenes/
  main.tscn  player.tscn  enemy.tscn  hud.tscn
assets/characters/joe_307x539/
  joe_frames.tres        # current runtime SpriteFrames library
  walk/ jab/ fly_kick/ jump/ source/
assets/fix_png_import.gd # 512px lossless/no-mipmap import preset
scripts/
  main.gd                # enemy groups (right-side stream), stage content
                         # pattern ×3, respawn, title/game-over/win flow
  fighter.gd             # ALL shared movement/combat logic (base class)
  player.gd              # armored jab, air kick, special + input handling
  enemy.gd               # AI + enemy attack table (class_name Enemy)
  camera_rig.gd          # follow + limits + trauma shake
  art/fighter_art.gd     # SpriteFrames-based Joe + procedural enemy drawing (§7)
  art/joe_frames.gd      # legacy generated path list; no longer runtime source
  art/stage_art.gd       # procedural night street + parallax 1+2+3 (1080p coords)
  ui/hud.gd              # health/score/lives/banners/overlays (Control._draw)
tools/
  prep_sprites.cjs       # entry point for fixed-size source-animation processing
  prep_sprites.py        # uses legacy cleaner in temp; preserves raw/runtime art
  build_joe_spriteframes.gd  verify_joe_spriteframes.gd
```

### Key architectural rules — do not break these

1. **Depth vs jump:** `position.y` is *logical depth only* (lane). Jumping is a
   **visual offset** (`jump_height` applied to `art.position.y`). Never move
   `position.y` for jumps — it would corrupt y-sorting and lane clamping.
2. **Coordinate system:** the game is authored natively in **1920×1080 units**.
   The old 640×360 design values were multiplied ×3. Timings (seconds) and
   damage were deliberately **not** scaled. Procedural enemy art is drawn in
   640×360 design units and scaled by `Fighter.DESIGN_SCALE = 3.0`; Joe's
   sprite uses the fixed 307×539 source canvas, imported at 291×512 and
   uniformly rendered at 0.75 scale (`base_scale = 1.0`).
3. **Fighter ↔ art contract:** `fighter_art.gd` owns presentation, not combat
   decisions. Fighter pushes pose fields every frame (`facing, moving, hurt,
   attacking, attack_active, attack_hit, attack_progress, attack_name, anim_time, flash,
   airborne, jump_h, jump_v, land_t, size_mult`). Keep this interface when
   changing sprite presentation so combat rules remain independent.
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
| Player ground/air movement speed | `player.gd` → `_ready()` (`move_speed=319.68`, `depth_speed=241.92`; 28% below original values) |
| Player avatar | `assets/ui/joe_avatar.png`, drawn at the top-left by `scripts/ui/hud.gd` |
| HP frame/gauge | `assets/ui/hp_frame.png` and all ten segment layers retain the full **2172×724** source canvas, including transparent margins. Original art bounds: `Rect2(14, 17, 2143, 659)`; sloped black opening is the convex hull of the supplied segment alpha, with bbox `Rect2(181, 258, 1795, 181)`; gauge-alpha union: `Rect2(182, 259, 1793, 179)`. Ten full-canvas layers in `assets/ui/hp_segments/01.png`–`10.png` align without cropping; show `ceil(current_hp / max_hp × 10)` from left to right. Damage removes green/right segments first, leaving red/left last; zero HP uses the existing life-loss/respawn flow. Visual checks passed at 46/46, 23/46, 1/46, and 0 HP; zero HP consumed a life and respawn restored all 10. HUD artwork is now about 369 px wide (25% smaller; avatar unchanged); opening about 309×31 px at x=209, y=75. |
| Character shadows | `fighter_art.gd` → pose-matched silhouettes; cast south, jump offset canceled |
| Missed air-kick pose hold | `fighter_art.gd` → `AIR_KICK_POSE_DURATION` (0.50s total on a miss; hit keeps original pose duration) |
| Jab timing/animation | `player.gd` → `COMBO["jab"]` (0.3467 s on hit; `whiff_duration=0.15` s if no hit); `fighter_art.gd` → `JAB_ANIMATION_SPEED_MULTIPLIER` (1.15× visual playback) |
| Attack damage/reach/knockback/timings | `player.gd` → `COMBO` attack table (kick still 0.34s, active 0.07–0.18s) |
| Enemy stats & attacks | `enemy.gd` → `configure()` + `ATTACKS` dict |
| Enemy AI feel (range, cooldown, alignment) | `enemy.gd` → `aggro_range`, `preferred_range`, thresholds |
| Enemy groups: triggers, composition, right-side spawn | `main.gd` → `GROUPS` |
| Stage length / lane bounds | `main.gd` → `STAGE_WIDTH`, `LANE_TOP/BOTTOM` |
| Jump height / airtime | `fighter.gd` → `JUMP_GRAVITY` (2646; 10% lower) + `player.gd` → `jump_velocity` (999.97; apex ≈189 px, +10%; airtime ≈0.756s) |
| Depth scaling range | `fighter.gd` → `lerpf(0.90, 1.15, depth_n)` |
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
  without asking). The prior Pass 5 character textures were mipmapped +
  `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS` (never trade blur for shimmer; the
  current clip inventory is listed in Pass 6 / §7).
- **Idle rebuilt from jab frame 1** (`idle_from_jab`): byte-identical to
  `jab/000.png`, so idle→jab has zero pop and the old illustration's
  palette/shadow mismatch is gone (old `animations/joe/idle.png` is now
  the fallback path only).
- **Idle breathing is upper-body only:** shader uniforms `idle_bob`
  (±2 px, pushed only in the idle branch) + `idle_hip = 0.575` (the
  belt) displace fragments ABOVE the hip; legs, feet and the shadow
  stay planted. The old whole-sprite bob moved the baked shadow too —
  user: "he is levitating".
- **Pass 5 walk sizing (historical; superseded by Pass 6):** the then-current
  57-frame source used `WALK_GROW`/`WALK_FAT = 1.0` and a 169×230 output
  canvas, with its mean body height about 219 px. The current 29-frame walk
  uses the 221×224 shared canvas and sizing documented in §7.
- **Walk skin tone matched** to idle/jab (`match_skin_frame`): one gain
  per frame from the head zone, applied to skin-mask pixels only —
  alpha byte-identical, 0 changed px outside the mask.
- **Contact shadow in Pass 5 (superseded by Pass 6):** loaded the static
  `shadow.png` idle silhouette, Gaussian-blurred and squashed 0.18 under the
  stance at alpha 0.8; it mirrored with facing and canceled `position.y` on
  jumps. An earlier south-cast experiment was reverted at the time; the user's
  latest direction reintroduces a pose-matched, south-pointing silhouette in
  Pass 6.
- **Jump animation (Pass5 version; superseded by Pass6 below):** the
  then-current 5-frame set from `animations/joe/up jump no attack`
  (delivered 2026-12-08, later replaced by the current 4-frame set;
  old set remains in git history at `10f15be`). Renumbered subset of
  the same art: **1≡5** (extend, md5), 2 (apex), 3 (tuck), 4 (crouch).
  Frames 2 and 3 are drawn ~10 % small (raw heads 141/134 vs 148–150);
  the 1.15× patch that compensated is **reverted** (`JUMP_SCALE_UP = {}`
  — all size patches gone, user delivers pre-sized frames).
  `JUMP := [IDLE, jump/000…004, IDLE]` — literal `idle.png` at BOTH
  ends (user rule, byte-identical by construction). Frames cropped
  union-X + own-bottom-Y: frames 2/3 bake height into the raws (feet
  216/242 px above the ground line) — stripping it makes the physics
  node provide ALL the lift. Pass 5 playback rose through frames 0→3
  (takeoff = idle), then held source 3 during descent per the request at
  that time; this hold pose was later corrected to source 2 (Pass 6 below).
  on touchdown the **landing absorb** plays source 4 (0.10 s) →
  source 5 (0.10 s) → idle, driven by **`art.land_t`** (physics-synced
  from `anim_time` in `fighter.gd` — a render-side timer lagged and
  could skip source 5). Branch ranks jab → jump (`airborne &&
  !attacking`) → landing absorb → walk → idle. **Landing freeze:**
  `_on_land` sets `land_lock = 0.15` (`player.gd`) — walk/lane and
  jump locked 0.15 s (jab allowed); direction held at unlock → walk
  takes over at once (leftover absorb skipped, no pose-slide; source
  5 shows [0.10, 0.15] on a moving unlock). Canvas 169×230 (bodies
  still 220 / feet 229).
- **Jab uninterruptible + frozen + armored (user choice "full armor"):**
  the `f999d47` mash-restart block is gone — while `State.ATTACK`
  input just returns (no walk/jump/special; position/lane frozen
  because only `_tick_attack` runs), and `"armor": true` makes
  `take_hit` deal 0 and never break the animation. Mash output is now
  capped at one hit per 0.3467 s → smoke WIN moved ~14500 → 20239.

**Pass 6 — latest animation drop integrated (2026-12-08):**
- Processed `walking/1..29`, `Jab/1..4`, `fly kick/1..3`, and
  `up jump no attack/1..4`. The pipeline now sorts unpadded numbers
  numerically and finds `Jab` case-insensitively on Linux as well as Windows.
- Regenerated the shared **221×224** sprite set and `joe_frames.gd`:
  29 walk + 4 jab + 3 fly-kick + 3 runtime jump poses (raw frames 1, 2, 4;
  source frame 3 is omitted). Idle remains byte-identical to `jab/000.png`;
  the generated jump list wraps the selected poses in literal IDLE textures.
- `fighter_art.gd` shows jump source frame 1 for one rendered frame, then
  holds source frame 2 unchanged until landing; source frame 4 plays as the
  0.10s landing absorb. During airborne `kick`, it holds the extended middle
  pose (`fly_kick/001.png`) instead of cycling the three images.
- **Jab leg stabilization:** `process_character.py` replaces the pixels from
  y=104 to the bottom in jab frames 001-003 with the guard/idle lower body.
  Punching arm and upper-body poses remain animated, while the feet and legs
  stay planted across the jab.
- **Pose-matched south-cast shadows:** Joe's shadow uses the currently displayed
  sprite texture; procedural enemies redraw their current limb/body pose. Both
  use 50%-opaque black silhouettes, flipped/compressed south from the feet,
  with jump lift canceled so the shadow remains on the ground. `shadow.png` is
  now legacy-only.
- **Air-kick movement:** directional input continues controlling horizontal
  and lane movement during the attack; the kick has no forced lunge, and jump
  gravity continues. A same-frame Jump+Attack still prioritizes jump, so the
  kick starts only on a later Attack press while airborne.
- **Air-kick pose timing:** the middle pose extends to 0.50s total only when
  the kick misses; if it hits, the original 0.34s pose duration remains.
  Combat duration, active window (0.07–0.18s), damage, and hitboxes are unchanged.
- **Jab animation playback:** visual progress runs at 1.15×. A confirmed hit
  keeps the 0.3467s duration and 0.08–0.20s active window. If no enemy is hit
  by 0.15s, the whiff ends then so another jab can be pressed sooner; damage
  and hitbox values are unchanged.
- **Combat values unchanged; jump-height adjustment history:** velocity
  increased 990→1005 with gravity unchanged, raising the apex by ≈5 px.
  Jab armor remains; hit jabs keep their existing timing, while whiffs end at
  0.15s. Kick damage, hit timing, hitboxes, and other cooldowns stay unchanged.
  Gravity was lowered 10% (2940→2646) and launch velocity set to
  953.43 to preserve the ≈172 px apex. The latest height adjustment raises
  launch velocity to 999.97 for a 10% higher ≈189 px apex; airtime is ≈0.756s.
- Kept mipmaps enabled for all Joe sprite clips (the contact-shadow texture
  remains un-mipmapped). Godot 4.3 import + boot, the animation-selection
  check, and the full smoke run all passed; latest smoke WIN = frame 18902,
  score 3600, 0 script errors. A focused jump check confirms source 1
  (`jump/000.png`) for one rendered frame, source 2 (`jump/001.png`) held
  throughout airtime, then source 4 (`jump/002.png`) on landing; source 3
  is absent from the generated/runtime jump clip.

**Pass 7 — PNG consistency & source-animation frames (2026-12-08, current):**
- User chose to process the **raw source animations** and explicitly accepted
  **307×539** as intentional, despite the earlier 221×224 runtime output.
  `tools/prep_sprites.cjs` delegates to `tools/prep_sprites.py`, which stages
  the existing tested alpha-cleanup/pose-normalization pipeline in a temp
  directory, then places the results on fixed 307×539 transparent canvases.
  `animations/joe/`, `assets/characters/joe/`, and `scripts/art/joe_frames.gd`
  are untouched. The staging `TARGET_H=300` is a processing reference, not
  the on-screen sprite scale.
- Current output: `assets/characters/joe_307x539/` contains 42 PNGs, all
  exactly 307×539: runtime idle 1, walk 29, jab 4, fly-kick 3, jump 3, plus
  raw-source reference idle and omitted jump frame 3. Runtime jump is wrapped
  by idle at both ends (5 SpriteFrames entries); `source_reference` keeps the
  two source-only poses out of gameplay. Atlas packing was optional and not
  used.
- **Walk size + skin correction (current):** the established width fixes
  remain (`1.10` width-only plus `1.03` thickness), with prior overall
  `WALK_OVERALL_SCALE=1.039682` and `WALK_WIDTH_MULTIPLIER=1.133` retained.
  The latest request applies `WALK_HEIGHT_ONLY_SCALE=0.98` to the visible walk
  body only: 2% shorter, no intentional width scaling; feet stay bottom-anchored
  and center-X placement is unchanged. Idle, Jab and other non-walk art remain
  unchanged. Median walk alpha bbox is now 181×313 px (before height-only
  change 181×320; idle 182×306); all frames fit the 307×539 canvas. Walk skin
  is corrected per frame against the idle/Jab guard head-zone median RGB
  `[235,139,77]`; only skin RGB is adjusted, alpha is preserved by the color
  correction, and all 29 frame medians finish within 1 RGB level of reference.
- `assets/characters/joe_307x539/joe_frames.tres` is the runtime `SpriteFrames`
  library; `tools/build_joe_spriteframes.gd` builds it from the normalized
  PNGs. It stores idle 1, walk 29 at 27.54 FPS (15% slower animation-only),
  jab 4, fly-kick 3, jump 5 and source_reference 2. `fighter_art.gd` now reads its textures from this
  resource while retaining its existing custom pose timing and 2.5D shader.
- `assets/fix_png_import.gd` overwrites all 42 import sidecars: max size 512,
  no mipmaps, `compress/mode=0` (lossless/no lossy compression),
  `compress/high_quality=false`. The renderer sets `Sprite2D.texture_filter`
  to NEAREST. Godot imports the 307×539 source canvases as uniform 291×512
  textures under that cap. `SPRITE_FRAME_SCALE=0.75` and one feet-anchored,
  center-X offset preserve Joe's prior ~220 px visible height across clips.
  `main.tscn` includes an identity-white `CanvasModulate(1,1,1,1)`; the
  existing Joe lighting shader is retained.
- **Character smoothness/matte look (latest):** after another 20% reduction,
  pre-downscale `UnsharpMask` is now 24% of original (76% less overall):
  `140→33` for idle-from-Jab, walk, Jab, fly-kick and jump (previous 42);
  raw-idle fallback `220→52` (previous 66). The shared 2.5D shader intensity
  controls were also reduced 20% again: specular `0.04→0.032`, rim
  `0.05→0.04`, normal strength `1.15→0.92`, contrast `1.015→1.012`, diffuse
  `0.35→0.28` and sky tint `0.18→0.144`. NEAREST sampling and lossless/no-
  mipmap imports remain; all 42 frames were regenerated, raw source untouched.
- **Walk animation rate:** `SpriteFrames` walk rate is now 27.54 FPS, 15% below
  32.4. This only changes frame cycling; player movement speed and combat timing
  are unchanged.
- Rebuild sequence: `node tools/prep_sprites.cjs` →
  `godot --headless --editor --path . --import` →
  `godot --headless --path . --script res://assets/fix_png_import.gd` →
  re-run editor `--import` →
  `godot --headless --path . --script res://tools/build_joe_spriteframes.gd` →
  editor `--import` again. `prep_sprites.py` preserves the existing
  `joe_frames.tres` when replacing its marked output folder.
- Latest validation passed after the walk-only 2% height reduction: all 42
  source PNGs remain 307×539; Godot imports them as 291×512;
  `verify_joe_spriteframes.gd` checks animation counts, the 27.54 FPS walk
  rate, nearest filtering, scale and white CanvasModulate; the main scene
  booted for 120 frames without script errors. The Web release was rebuilt
  into `dist/browser-preview/`; the live server's HTML, JS, WASM and PCK all
  returned HTTP 200 with bytes matching disk. Raw source PNGs and `project.godot`
  remain untouched; player movement and combat logic were unchanged. The APK
  was not rebuilt.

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
| 7 | Bot appeared "stuck" barely moving | Most attacks root the player; the bot spammed grounded jab every 12 frames → attack-locked ~100% of the time. Air kick is the exception: held directional air control remains active. | Harness only attacks while `enemies_alive > 0` | When writing test bots, mirror real player behaviour; the grounded jab remains rooted by design. |
| 8 | (design near-miss) Enter both *starts* the game and *pauses* it | Same key bound to `pause` + `ui_accept`; same-frame double fire | `GameState._pause_armed` latch: pause only fires after the key was **released once** while phase == PLAYING | When one key has two roles gated by phase, add a release-latch so the first press can't leak into the second role |
| 9 | Walk skin-tone match silently changed 0 px (three debug rounds) | gains measured in RAW coordinate spaces: 1920×1080 walk rows 0–60 = only the bright crown highlight (<50 px → `continue`), raw idle rows 0–60 = empty space above the head (content starts y=65 → target `None`) | measure target AND frame in the SAME space — the shipped idle canvas, rows 0–60 = head+chest; apply gains after `paste` | Any per-image statistic: first confirm both sides are in identical coordinates/crops. Wrong-space code fails *silently* (guard `continue`/`None` return, no error) |
| 10 | Current 1..29 walk set appeared scrambled | `sorted(filename)` orders `1, 10, 11, ..., 2` | `_png_frames()` sorts numbered filenames by integer | For unpadded animation filenames, always use numeric sorting. |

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
`SMOKE_RESULT: WIN` (latest run: frame 18902, score 3600; enemy AI uses
`randf`, so the exact frame/score varies) and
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
- Joe's source frame is **307×539 px**, imported as **291×512 px** and
  rendered with one **0.75** Sprite2D scale; visible standing body remains
  ≈220 px before camera/depth scaling. Procedural enemies remain ≈132 px
  (44 design units ×3, `base_scale = 3`). The old 221×224 output is legacy-only.
- Depth scale 0.90 (far) → 1.15 (near); bruiser `size_mult = 1.28`

---

## 7. Joe sprite pipeline — current Pass 7 (updated 2026-12-08)

Current runtime uses Pass 7's 307×539 source-animation outputs and
`assets/characters/joe_307x539/joe_frames.tres` (details in §4). The
`process_character.py` notes below document the legacy 221×224 pipeline and
its cleanup/pose rules; Pass 7 reuses that cleaner in a temporary directory,
but supersedes its old output size and import/filter settings. The current
runtime still integrates idle, 29-frame walk, 4-frame Jab, three-pose
non-attacking jump (raw sources 1, 2, and 4; source 3 omitted), and one held
fly-kick pose. Player hit/death/special poses still use the existing fallback
presentation; enemies, stage and FX remain procedural.

**Legacy normalization helper — `tools/process_character.py`** (Python/Pillow/scipy):
- Current raw sources are versioned in-repo: `animations/joe/idle.png`
  (native-alpha fallback), `walking/1..29.png`, `Jab/1..4.png`,
  `fly kick/1..3.png`, and `up jump no attack/1..4.png` (the animation
  frames are transparent 1920×1080). The jump runtime clip uses source frames
  1, 2, and 4; source frame 3 remains in raw art but is omitted from outputs.
  Directory lookup is case-insensitive and numbered files must be sorted
  numerically (not lexicographically). Jab frame 1 == 4; jump frame 1 == 4.
  `IDLE_MIRROR = False`; the art faces
  RIGHT and `flip_h` handles left-facing. The active idle is rebuilt from
  Jab frame 1 (`idle_from_jab`), byte-identical to `jab/000.png`; raw
  `idle.png` remains the fallback if Jab sources are absent.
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
- **Legacy direct-run scale** targets `TARGET_H = 220`: walk maps its
  **mean solid body height** (`solid_hs`, alpha>200, ≥6 px/row) to target
  height; `WALK_GROW`/`WALK_FAT` remain 1.0. Direct `process_character.py`
  runs emit the old 221×224 canvas. Pass 7 instead overrides `TARGET_H=300`
  only in a temp run, then fits those cleaned poses onto 307×539 output frames
  and applies the uniform 0.75 renderer scale.
- **Skin-tone match** (`match_skin_frame`): walk skin read lighter
  than idle/jab (+6 green) — one gain per canvas-space frame from the
  head zone (rows 0–60), applied to skin-mask pixels ONLY (warm hue
  10–55°, excludes the red stripe/khaki/chrome). Verification standard:
  alpha byte-identical + 0 changed px outside the mask.
- Shared trimmed box + bottom-anchored paste → feet planted, no jitter.
- Legacy direct-run outputs are `idle.png`, `walk/000-028.png`,
  `jab/000-003.png`, `fly_kick/000-002.png`, `jump/000-002.png`, and
  **`shadow.png`**, all on 221×224. The generated `joe_frames.gd` exposes
  `WALK`, `JAB`, `FLY_KICK`, and `JUMP`; `JUMP` wraps selected poses with IDLE.
  Legacy sidecars historically used mipmaps; the current Pass 7 frames instead
  use `assets/fix_png_import.gd` (512 cap, no mipmaps, lossless) and explicit
  NEAREST filtering on Joe's Sprite2D.
- **Walk cycle:** use every source frame 1..29, in numeric order. The unpadded
  filenames mean lexical sorting would scramble the sequence. The current walk
  SpriteFrames speed is 27.54 FPS, a 15% animation-only reduction from 32.4;
  player movement speed is unchanged and remains separate in `player.gd`.
- **After regenerating art, re-run the Pass 7 import-fixer/build sequence in
  §4** before running or exporting. New PNGs need sidecars and the final
  `joe_frames.tres` must be rebuilt from the imported textures.
- Current renderer preloads the `SpriteFrames` resource; do not replace it with
  the legacy `joe_frames.gd` path arrays unless intentionally reverting to the
  221×224 legacy asset set.

**Renderer — `scripts/art/fighter_art.gd` dual mode** (§3.3 pose
interface unchanged):
- `kind == "player"` → Sprite2D child built lazily in the `kind` setter;
  source frames come from preloaded `joe_frames.tres`; child scale is 0.75,
  filtering is NEAREST, and `_set_sprite_pose` applies one center-X/feet-bottom
  offset from the imported frame size (feet at fighter origin). `base_scale=1.0`.
  `_update_sprite` picks idle/walk/jab/jump/fly-kick from pose fields
  (jab by `attack_progress`; air kick holds `fly_kick/001.png`; jump shows
  raw 1 once, then holds raw 2; landing raw 4 is timed by `land_t`),
  `flip_h = facing == -1`,
  pushes shader params
  (`facing`, `idle_bob`), hit flash via `self_modulate = Color(3,3,3)`
  (overbright; parent `modulate` keeps alpha for spawn/invuln effects).
  `_draw` (parent CanvasItem, under the sprite) derives Joe's shadow from the
  current `_sprite.texture`, black-tints it at `SHADOW_ALPHA = 0.5`, and
  flips/compresses it toward screen-south. It cancels `position.y` so jump
  shadows stay on the ground; procedural enemies redraw their current pose
  using the same 50% opacity.
- Air-kick movement exception: while `attack_name == "kick"` and airborne,
  `player.gd` keeps reading directional input and Fighter applies it to x/lane
  without leaving `State.ATTACK`. No kick lunge; grounded jab/special remain
  rooted and their input lockout is unchanged.
- All other kinds → procedural draw as before **plus `queue_redraw()`
  each frame** (latent bug fixed: the original `_draw` never re-ran, so
  procedural walk legs/hurt lean/flash were frozen after frame 1).
- `scripts/fighter.gd`: `DESIGN_SCALE` const → `art.base_scale`
  (procedural 3.0, sprites 1.0) in the depth-scale line.
- `project.godot` keeps the global default texture filter at **1 (linear)**
  for other canvas art; Pass 7 explicitly overrides Joe's Sprite2D to NEAREST.
  Procedural paths are unaffected.

**Art notes:** idle is near-frontal (user's pose), walk frames face RIGHT —
`flip_h` handles `facing == -1`. Breathing = shader upper-body bob on
`anim_time` (idle only; feet planted — see §4 Pass 5).
**Screen shake on hit removed by request** (2026-12-05): the
`GameState.add_trauma(...)` call at the end of Fighter's hit-confirm was
deleted; `camera_rig.gd`'s trauma shake code still exists but nothing
feeds it (re-add by calling `GameState.add_trauma()`).

**Pass 6 validation (historical, 2026-12-08):** Godot 4.3 `--import`, a
120-frame headless boot, the §6.5 smoke run, and a temporary animation check
passed on the legacy 221×224 set. Pass 7 validation and the retained
`tools/verify_joe_spriteframes.gd` check are recorded in §4. No export was
rebuilt. All raw art inputs remain in `animations/joe/`, so processing is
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

- [x] §7 Joe sprite pipeline (updated 2026-12-08: idle/walk/Jab/jump/fly-kick integrated)
- [ ] SFX + music (hit confirm, whiff, stage theme) — none exist yet
- [ ] Real attack/hit/death sprite frames; downed/enemy grab states
- [ ] More enemy archetypes (knife, charger) + boss
- [ ] Stage 2, continue screen, 2-player co-op
- [ ] Balance pass (HP/damage currently tuned only by bot play)

## 9. Known limitations / tech debt

- Player art is real sprites (idle + walk + jab + jump + fly-kick; §7);
  **all enemy/stage art is still procedural placeholder**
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
  panorama textures and the legacy Joe output still use mipmaps with
  `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS`. **Pass 7's active Joe set is the
  deliberate exception** per the latest pixel-art request: max size 512,
  no mipmaps, lossless import, and NEAREST filtering (see §4); do not copy
  the legacy setting back onto `joe_307x539`. (3)
  `fighter._update_visual` rounds `position`/jump, and `camera_rig`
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
