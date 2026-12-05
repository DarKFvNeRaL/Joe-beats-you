# HANDOVER — Joe Beats You

> **For the next builder/agent:** everything you need to continue this project is in
> this file. Read it before touching the code. Last updated: 2026-12-05.

---

## 1. What this is

A **2.5D side-scrolling beat 'em up** ("Joe Beats You") built from scratch with
**Godot 4.3 / GDScript**, in the style of *Streets of Rage* / *Final Fight*:

- Depth-lane movement (up/down = depth, y-sorted, depth-scaled sprites)
- 3-hit punch combo, air kick, HP-cost special with super armor
- Enemy AI (thug / bruiser) with approach / spacing / cooldown behaviour
- 3 waves with camera lock zones, HUD, title / pause / game-over / win flow
- Procedural placeholder art (zero binary assets in git — everything drawn in code)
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
  main.gd                # waves, camera locks, respawn, game flow
  fighter.gd             # ALL shared movement/combat logic (base class)
  player.gd              # combo table + input handling
  enemy.gd               # AI + enemy attack table (class_name Enemy)
  camera_rig.gd          # follow + limits + trauma shake
  art/fighter_art.gd     # PROCEDURAL character drawing (to be replaced — §7)
  art/stage_art.gd       # procedural night street + parallax (1080p coords)
  props/crate.gd         # y-sorted crate prop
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
5. **Y-sort:** fighters/crates are direct children of `world`
   (`y_sort_enabled`). Props must be **direct children** to sort individually.

### Data to tweak (balance / content)

| What | Where |
| --- | --- |
| Combo damage/reach/knockback/timings | `player.gd` → `COMBO` dict |
| Enemy stats & attacks | `enemy.gd` → `configure()` + `ATTACKS` dict |
| Enemy AI feel (range, cooldown, alignment) | `enemy.gd` → `aggro_range`, `preferred_range`, thresholds |
| Waves: triggers, camera locks, spawns | `main.gd` → `WAVES` |
| Stage length / lane bounds | `main.gd` → `STAGE_WIDTH`, `LANE_TOP/BOTTOM` |
| Jump height / airtime | `fighter.gd` → `JUMP_GRAVITY` (2940) + `player.gd` → `jump_velocity` (990) |
| Depth scaling range | `fighter.gd` → `lerpf(0.90, 1.10, depth_n)` |
| Camera shake strength | `camera_rig.gd` (27/21 px at full trauma) |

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
hit-stop + screen shake · wave director with camera lock zones · HUD + full
screen-flow (title/pause/game-over/win) · procedural stage (parallax skylines,
neon shops, wet asphalt) & procedural fighters · crate props · README.

**Pass 2 — validation:**
Headless Godot 4.3 import + boot checks, plus a temporary **bot harness**
(`tools/smoke_test.gd`, autoloaded only during tests) that plays the game via
`Input.action_press/release`: full playthrough → WIN, score 1200, including a
death→respawn cycle, **0 script errors**. (Harness was removed after each
validation; see §6.5 to recreate.)

**Pass 3 — native 1080p refactor:**
All spatial constants ×3 (lanes, stage 7200 px, waves, hitbox reaches,
knockback velocities, jump physics 2940/990, HUD layout + font sizes, stage
art, camera limits/shake/smoothing, crate). Timings & damage untouched.
Verified by re-running the bot playthrough → WIN, 0 errors.

**Pass 4 — web export:**
`export_presets.cfg` (Web), templates installed, `dist/` build, static preview
server with correct wasm MIME. `dist/` is **gitignored** (35 MB wasm).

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
To re-validate after changes, temporarily add `tools/smoke_test.gd` (see git
history `0987b2e..6f6d4d1` era or rewrite: holds `move_right`, taps `attack`
only while foes exist, taps pause at frame 5) as autoload
`SmokeTest="*res://tools/smoke_test.gd"`, run headless, expect
`SMOKE_RESULT: WIN` and 0 `SCRIPT ERROR` lines, then **remove the autoload**
before committing. Success criteria: waves spawn at triggers (x = 1260 / 3600 /
5700), lock/unlock camera limits, death→respawn at `camera center` with 1.8 s
i-frames, WIN at phase 3.

### 6.6 Depth-lane numbers (1080p)
- Lane: `y 645 (far) … 966 (near)`; camera fixed at `y 540`
- Stage: 7200 px wide; camera limits 0…7200; wave locks [0,3000] [3000,5250] [5250,7200]
- Fighter body height ≈ 132 px on screen (44 design units × 3)
- Depth scale 0.90 (far) → 1.10 (near); bruiser `size_mult = 1.28`

---

## 7. NEXT BUILD — Asset integration (agreed plan, not yet started)

User assets: **front-facing idle** (transparent PNG) + **walk animation PNGs**.
Files had **not been uploaded** at handover time — the first task is getting
them into `/home/user/assets-src/` (or chat upload).

Agreed pipeline (mirrors the SORproject asset tooling):

1. **`tools/process_character.py`** (Python/Pillow):
   - trim transparent margins per frame
   - compute **one shared bounding box** across idle+all walk frames so feet
     stay planted (no inter-frame jitter)
   - scale to ~132 px in-game height
   - write to `assets/characters/joe/`
2. **Godot import:** build `SpriteFrames` (walk loop ≈ 8 fps) + idle texture.
3. **Renderer swap:** replace the *drawing* inside `fighter_art.gd` (or
   supersede it with an `AnimatedSprite2D`-based node) **while keeping the pose
   interface from §3.3** — facing flip (flip_h), WALK→anim, IDLE/ATTACK/HURT→
   idle frame + existing effects (hit-flash, lean, spawn fade, corpse fall,
   invuln blink, depth scale).
4. **New idle requested:** user dislikes their current idle — bake a refreshed
   idle from their static image (reference-guided generation, same character)
   **plus** procedural breathing in-engine (existing `anim_time` sway hook).
5. Validate with the §6.5 harness, re-export web, commit.

Attack/jump/hit frames don't exist yet — states fall back to idle frame +
effects (already coded, works with any renderer).

---

## 8. Roadmap (from README, prioritised)

- [ ] §7 asset pipeline (immediate)
- [ ] SFX + music (hit confirm, whiff, stage theme) — none exist yet
- [ ] Real attack/hit/death sprite frames; downed/enemy grab states
- [ ] More enemy archetypes (knife, charger) + boss
- [ ] Stage 2, continue screen, 2-player co-op
- [ ] Balance pass (HP/damage currently tuned only by bot play)

## 9. Known limitations / tech debt

- All art is procedural placeholder (except incoming player assets)
- No sound at all
- Balance untested against human players
- `stage_art.gd` redraws the whole screen every frame (fine at this scale;
  batch into textures if the stage grows)
- Hit detection ignores `facing` for the omni special only — fine, but attack
  rects are simple AABBs (no per-limb hitboxes)
- No CI; validation is the manual headless procedure in §2/§6.5
- `Engine.time_scale` hitstop freezes *everything* including HUD banner timers
  (acceptable: freezes are 50–90 ms)

## 10. Git history (local at handover)

```
6f6d4d1 Native 1920x1080 refactor + Web export preset
0987b2e Initial commit: 2.5D beat 'em up vertical slice (Godot 4)
```

Remote target: `origin = https://github.com/DarKFvNeRaL/Joe-beats-you.git`
(`dist/`, `.godot/` are gitignored; `.svg.import` files are committed.)
