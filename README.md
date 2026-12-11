# SKY STACKERS

**BUILD HIGH. RISK EVERYTHING. DON'T LET IT FALL.**

A one-button precision stacking arcade game for the Cloud9 x JetBrains
Hackathon 2026, Category 3 (Event Mini Game). Built with Godot 4.7.2 and
GDScript, exported as a single-threaded HTML5 web build. All art is drawn
in code and all music and sound effects are synthesised in code at
runtime — there are no external assets and no licensed material.

**Play it in your browser, no download:**
https://sky-stackers.netlify.app

## Why it fits an event booth

- **One button.** Click, tap, Space or Enter drops the moving platform.
  Anyone can understand it in seconds.
- **Instant restart.** A run ends on a complete miss; PLAY AGAIN starts a
  new run immediately.
- **Local Top 10 leaderboard** on the device, so a queue of players can
  chase each other's scores. No accounts, nothing online.
- **Runs anywhere.** The HTML5 build plays in desktop and mobile
  browsers with mouse, touch or keyboard.

## How to play

A platform slides back and forth above your tower. Drop it so it lands
on the platform below:

- **Perfect** (near-exact alignment): full width kept, 250 points, and
  your combo streak grows.
- **Good / Normal** (partial overlap): 150 / 100 points, the overhang is
  cut away and falls, and your tower gets narrower. Good and Normal
  placements reset the combo.
- **Complete miss:** the run ends.

Combo multipliers apply to Perfect points only: streak 1–2 ×1, 3–4
×1.5, 5–7 ×2, 8–11 ×3, 12+ ×4. Placement tolerances scale with tower
width, so a narrow tower stays challenging, and platform speed rises
gently with height (220 px/s + 12 per level, capped at 520 px/s).

### Special platforms and power-ups

- **Golden Bonus platform** (gold, white star): +500 flat bonus.
- **Speed platform** (orange-red, white chevrons): moves 1.6× faster,
  +200 flat bonus.
- **Slow Motion** (Q or HUD button): platform speed halved for 6
  seconds.
- **Width Boost** (E or HUD button): tower widened by 40 px (cap
  280 px).

Power-up charges come from height milestones (every 10) and
perfect-streak rewards (5, 8 and 12). Bonuses are added after the combo
multiplier.

### The Sky World

The higher you build, the further the sky travels: day → sunset →
twilight → night, with drifting clouds, floating islands, birds, and a
sun that gives way to a cratered moon and stars. The sky is driven
purely by tower height.

### Menus and progression

Main menu, an interactive first-time tutorial (skippable, replayable
via HOW TO PLAY), pause menu (HUD button or Esc), abandon-run
confirmation, settings with separate music/SFX volume sliders and
mutes, a results screen (score, height, best combo, Perfect count,
personal-best celebration, leaderboard rank) and a persistent local
Top 10 leaderboard. Personal best, leaderboard, settings and tutorial
progress all survive a page refresh.

### Audio

An original 8-bar cheerful arcade loop (C major, 132 BPM) plus
placement, Perfect, combo, Golden, Speed, Slow Motion, Width Boost,
falling-overhang, tower-collapse and personal-best fanfare sounds —
every waveform generated sample by sample in
`scripts/audio_manager.gd` as 16-bit mono PCM. Music starts only after
your first interaction (browser autoplay rules), pauses with the game,
and follows the settings sliders live.

## Controls

| Action | Desktop | Mobile |
| --- | --- | --- |
| Drop platform | Click, Space or Enter | Tap |
| Slow Motion | Q or HUD button | HUD button |
| Width Boost | E or HUD button | HUD button |
| Pause / resume | Esc or HUD button | HUD button |
| Restart | R (asks first during a live run) | HUD button |

## Run it locally

You need Godot 4.7.2 (standard build, not the .NET/mono build) with the
4.7.2 export templates installed.

```bash
# Import the project once
godot --headless --path . --import

# Run the headless test suite (817 checks)
godot --headless --path . --script res://tests/test_sky_stackers.gd

# Export the web build (single-threaded, preset "Web")
mkdir -p ../sky-stackers-web
godot --headless --path . --export-release "Web" ../sky-stackers-web/index.html

# Serve it locally and open http://localhost:8125
python3 -m http.server 8125 --directory ../sky-stackers-web
```

You can also open `project.godot` in the Godot editor and press Play.

## Project layout

- `main.tscn` — root scene (Main + World/StackController + Camera2D +
  HUD + Menus).
- `scripts/game_config.gd` — every tuning number in one place.
- `scripts/stack_math.gd` — pure overlap/grading math (unit-tested).
- `scripts/stack_controller.gd` — tower, spawning, drops, scoring.
- `scripts/platform.gd` — platform drawing, movement, falling
  fragments.
- `scripts/powerup_manager.gd` — Slow Motion / Width Boost inventory
  and effects.
- `scripts/sky_world.gd`, `sky_background.gd`, `sky_cloud.gd`,
  `sky_island.gd`, `sky_bird.gd` — the living sky (view-only).
- `scripts/menus.gd` — main menu, tutorial, pause, settings, results,
  leaderboard screens.
- `scripts/hud.gd`, `scripts/float_text.gd` — in-game HUD and score
  popups.
- `scripts/audio_manager.gd` — procedural music and SFX synthesis.
- `scripts/save_manager.gd`, `leaderboard.gd`, `settings_manager.gd` —
  local persistence (personal best, Top 10, settings, tutorial flag).
- `scripts/camera_controller.gd` — smooth upward camera tracking.
- `scripts/main.gd` — game state machine and input wiring.
- `tests/test_sky_stackers.gd` — headless test suite.
- `.idea/` — JetBrains IDE project files (see below).

## Development and JetBrains tools

Sky Stackers was built in seven approval-gated stages between 7 and 11
December 2026, during the hackathon period: core stacking, combo
scoring, special platforms/power-ups, Sky World visuals, menus and
progression, procedural audio, and final deployment/submission
preparation. Each stage was playtested and approved before the next
began, and the headless test suite grew with the game (79 checks at
Stage 1, 817 at Stage 6), alongside real-browser regression runs on
desktop (1280×720) and mobile (390×844 touch).

JetBrains tools used: **Rider 2026.3.1** (with its bundled Godot
plugin, giving real GDScript highlighting) and **IntelliJ IDEA Ultimate
2026.3.1**, both under the hackathon All Products Pack. The committed
`.idea/` directory is the genuine project configuration generated by
those IDEs. Honest note: IDEA has no Godot/GDScript plugin, so `.gd`
files are plain text there; Rider is the Godot-capable IDE. See
`AI_SHOWCASE.md` for how the AI-assisted workflow was run.

## Licence

MIT — see `LICENSE`. Godot Engine itself is MIT-licensed by its
authors; this repository contains only the game's own code and
configuration.
