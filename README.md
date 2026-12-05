# Joe Beats You

A **2.5D side-scrolling beat 'em up** built from scratch with **Godot 4** (GDScript).
Classic depth-lane gameplay in the spirit of *Streets of Rage* / *Final Fight*: move
left/right and up/down a walk lane, juggle enemies with combos, and survive three
enemy waves locked behind the camera. Renders **natively at 1920×1080**.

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
| Attack (3-hit combo) | `Z` or `J` |
| Jump / air kick | `X` or `K` |
| Special (costs 5 HP, hits all around, has armor) | `C` or `L` |
| Pause | `Enter` or `Esc` |
| Start / restart | `Enter` |

## What's in the box

- **Depth-lane movement** — `position.y` is logical depth: y-sorted, depth-scaled
  (far = smaller), with a *visual-only* jump offset so jumping never fights the lane axis.
- **Combat** — startup/active/damage frames per attack, manual hitboxes, juggle
  immunity while airborne, i-frames, knockback, **hit-stop** and screen shake.
- **Player moveset** — jab → hook → upper combo (buffered mid-attack), jump kick,
  and a double-hit special that trades 5 HP for super armor + 360° damage.
- **Enemy AI** — approach, lane alignment, spacing/back-off, attack cooldowns,
  crowd separation. Two archetypes: `thug` and `bruiser`.
- **Wave director** — three waves with camera lock zones and bounds clamping;
  unlock + "GO! >" when the wave is cleared.
- **Procedural placeholder art** — night street stage (parallax skylines, neon
  shopfronts, wet asphalt reflections) and blocky fighters are all drawn in code,
  so the repo has zero binary assets to churn on.
- **HUD** — health, score, lives, foe counter, banners, title / pause /
  game-over / stage-clear screens.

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
│   ├── main.gd              # waves, camera locks, game flow
│   ├── fighter.gd           # shared movement/combat base class
│   ├── player.gd  enemy.gd
│   ├── camera_rig.gd        # follow + limits + shake
│   ├── art/fighter_art.gd   # procedural character drawing
│   ├── art/stage_art.gd     # procedural street + parallax
│   ├── props/crate.gd
│   └── ui/hud.gd
```

## Roadmap

- [ ] Swap procedural fighters for real sprite-sheet characters (idle / walk / punch / hit / death)
- [ ] SFX + music (hit confirm, whiff, stage theme)
- [ ] Grabs, throws, run attacks, downed attacks
- [ ] More enemy archetypes (knife, projectiles, charger) + a boss
- [ ] Stage 2, lives/continue screen, 2-player co-op
