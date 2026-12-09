# Joe Beats You

A **2.5D side-scrolling beat 'em up** built from scratch with **Godot 4** (GDScript).
Classic depth-lane gameplay in the spirit of *Streets of Rage* / *Final Fight*: move
left/right and up/down a walk lane, use Joe's armored jab, jump kick and special,
and push down one long street while enemy groups stream in from the right.
Renders **natively at 1920×1080**.

## Requirements

- [Godot 4.2+](https://godotengine.org/download) (tested against 4.3)

## Run

```bash
# open the project in the Godot editor, then press F5 — or:
godot --path .
```

## Controls

| Action | Keys |
| --- | --- |
| Move (X / depth lane) | `WASD` or Arrow keys |
| Attack (ground jab; air kick while airborne) | `Z` or `J` |
| Jump | `X` or `K` |
| Special (costs 5 HP, hits all around, has armor) | `C` or `L` |
| Pause | `Enter` or `Esc` |
| Start / restart | `Enter` |

## What's in the box

- **Depth-lane movement** — `position.y` is logical depth: y-sorted, depth-scaled
  (far = smaller), with a *visual-only* jump offset so jumping never fights the lane axis.
  Joe's horizontal/lane movement and walk-cycle playback are 28% below their original rates
  (an additional 10% reduction from the previous settings); air control uses the same reduced
  movement speeds. Jump gravity is 10% lower, and launch speed is tuned for a 10% higher
  apex (about 189 px), with slightly longer airtime. Pose-matched character shadows cast
  south from the feet at 50% opacity and stay planted while jumping.
- **Combat** — startup/active/damage frames per attack, manual hitboxes, juggle
  immunity while airborne, i-frames, knockback and **hit-stop** (screen shake
  removed by request).
- **Player moveset** — an uninterruptible, fully armored jab with 15% faster
  upper-body pose playback and planted legs; an air kick that holds the extended
  fly-kick pose while directional movement remains active (0.50s total on a miss,
  original duration on a hit); and a super-armored 360° special that costs 5 HP.
- **Enemy AI** — approach, lane alignment, spacing/back-off, attack cooldowns,
  crowd separation. Two archetypes: `thug` and `bruiser`.
- **Enemy streaming** — one continuous 21600 px stage; invisible groups
  (3 per 7200 px segment, ×3) spawn just off the right edge and walk in —
  no camera locks, no wave banners.
- **Hybrid art** — real sprite art for Joe (idle, 29-frame walk, four-frame
  jab, three-pose jump from raw frames 1, 2, and 4 (frame 3 skipped), and one
  held fly-kick pose from the three-frame source), processed by
  `tools/process_character.py`; user
  panoramas/road art build the stage, while enemies and combat FX remain
  procedural.
- **HUD** — Joe's portrait beside the trimmed sci-fi HP frame; ten color
  segments show health from red (last) through green (first to disappear), plus
  score, lives, foe counter, banners, title / pause / game-over / stage-clear screens.

## Project layout

```
joe-beats-you/
├── project.godot            # window, autoloads, renderer
├── autoload/
│   ├── input_setup.gd       # input actions registered in code
│   ├── game_state.gd        # phase, score, lives, pause, trauma
│   └── hitstop.gd           # freeze-frames on hit
├── scenes/
│   ├── main.tscn            # entry scene
│   ├── player.tscn  enemy.tscn  hud.tscn
├── scripts/
│   ├── main.gd              # enemy groups, stage pattern, game flow
│   ├── fighter.gd           # shared movement/combat base class
│   ├── player.gd  enemy.gd
│   ├── camera_rig.gd        # follow + limits (+ unused trauma shake)
│   ├── art/fighter_art.gd   # Joe sprites + procedural enemy art
│   ├── art/joe_frames.gd    # generated sprite-path lists
│   ├── art/stage_art.gd     # procedural street + parallax
│   └── ui/hud.gd
```

## Roadmap

- [ ] Add player hit/death poses and replace procedural enemy fighters with sprite sheets
- [ ] SFX + music (hit confirm, whiff, stage theme)
- [ ] Grabs, throws, run attacks, downed attacks
- [ ] More enemy archetypes (knife, projectiles, charger) + a boss
- [ ] Stage 2, lives/continue screen, 2-player co-op
