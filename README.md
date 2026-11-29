# MARBLE MAZE 3D

A complete, playable 3D Android labyrinth game built with **Godot 4.3 / GDScript**.
Tilt a real phone to roll a steel marble through a wooden labyrinth. The signature
**Dual Maze** mode runs two independent boards at once, both driven by the same
device tilt, separated by a solid physical partition.

> No web wrapper, no mockup: all movement is RigidBody3D physics driven by the
> Android sensor-fused gravity/gyroscope APIs exposed by Godot.

---

## 1. Quick start

### Play in the Godot editor
1. Install **Godot 4.3-stable** (standard, non-mono).
2. Open this folder as a project (`project.godot`).
3. Press **F5**. On desktop, arrow keys / WASD act as the sensor fallback.

### Build the Android APK locally
1. Install Godot export templates for 4.3-stable via **Editor → Manage Export Templates**.
2. Configure **Editor → Export → Android** with your Android SDK path and Java JDK 17.
3. Ensure `~/.local/share/godot/keystores/debug.keystore` exists (Godot can create one,
   or use `keytool`, see the CI workflow for an example).
4. Run:

```bash
godot --headless --path . --editor --quit
godot --headless --path . --export-debug "Android" build/marble_maze_3d.apk
```

5. Install on a phone:

```bash
adb install -r build/marble_maze_3d.apk
```

### Automatic APK build
The included workflow `.github/workflows/android-apk.yml` sets up Java 17, the Android
SDK, Godot 4.3-stable, export templates and a debug keystore, exports the APK and
uploads it as a GitHub Actions artifact. Push to `main`/`master` or trigger it manually.

---

## 2. Controls

| Action | Input |
|---|---|
| Roll marble | Tilt the phone in landscape (real gyroscope + accelerometer sensor fusion) |
| Fine control | Low sensitivity preset or custom sensitivity slider |
| Recalibrate | HUD **CALIBRATE** button (hold phone in your neutral grip) |
| Reset orientation | Settings → **RESET ORIENTATION** |
| No motion sensor | On-screen D-pad (auto-enabled) or arrow keys |
| Pause | HUD pause button or `Esc` |
| Restart | HUD restart button or `R` |

Settings: sensitivity (Low / Medium / High / Custom), dead zone, smoothing, invert axes,
sound/music volume, graphics quality, vibration, language, progress reset and control mode.
All settings, calibration and progress are saved to `user://marble_maze_save.json`.

---

## 3. Game modes

* **Single Maze** — one marble, one handcrafted board, one glowing target hole,
  penalty holes and sliding wooden blocks on harder levels.
* **Dual Maze** — two boards (A left, B right), two marbles, one shared tilt.
  A full-depth solid partition and the outer walls keep each marble strictly inside
  its own board. The first marble that reaches its goal is frozen in place; the
  player keeps controlling the other until both are home.

Six difficulty tiers (Beginner → Extreme) with separate progression for each mode.
Stars are awarded from completion time; the next level unlocks after a win.

---

## 4. Architecture

```
scenes/
  main_menu/       main menu
  game/            marble + moving obstacle prefabs
  single_maze/     single-mode scene
  dual_maze/       dual-mode scene
  levels/          (level resources live in resources/levels)
  ui/              HUD, pause, victory, settings, level select, how-to-play, backdrop
scripts/
  game_manager.gd       global state machine and scene flow
  gyro_controller.gd    sensor filtering, calibration, sensitivity, fallback
  marble.gd             steel marble rigid body, roll force, holes, locking
  maze_builder.gd       ASCII map -> physical boards, walls, holes, colliders
  moving_obstacle.gd    kinematic sliding blocks
  single_maze.gd / dual_maze.gd
  level_manager.gd      discovers authored .tres levels
  save_manager.gd       local JSON persistence
  audio_manager.gd      SFX/music/rolling loop
  localization.gd       EN/ES/FR/DE UI strings
  ui_theme.gd, visual.gd
resources/levels/       12 authored LevelData resources (6 per mode)
assets/                 procedural PNG textures and WAV audio
tools/                  deterministic asset/level generators (Python)
tests/                  headless integration test scene
.github/workflows/      Android APK build workflow
```

Physics notes:
* Floor, walls and the partition are `StaticBody3D` / `AnimatableBody3D` colliders.
* Holes are real gaps in the floor geometry with `Area3D` fall detectors.
* The marble is a `RigidBody3D` sphere with mass, friction, bounce, angular damping
  and a `SphereShape3D`; tilt is applied as `apply_central_force()` so it rolls,
  not slides. Speed is capped to avoid tunnelling.
* The sensor controller low-pass filters Android's sensor-fused gravity vector and
  adds a small gyroscopic-rate lead.

All art/audio is generated deterministically by `tools/generate_assets.py` and
`tools/generate_levels.py`, so the project has no external asset dependencies.

---

## 5. Testing

### Automated headless QA (31 checks)
The test scene drives physics with simulated `Input.set_gravity()` values, i.e. the
same code path used by real device tilt:

```bash
godot --headless --path . res://tests/test_scene.tscn
```

It verifies:
* levels load, single/dual marbles spawn, tilt moves both simultaneously;
* the center partition blocks both marbles and neither can escape its board;
* target holes trigger victory, a secured marble stays locked, and dual mode waits
  for the second marble;
* penalty holes respawn the marble;
* moving obstacles actually move;
* progression unlocks and save/load round-trip (best time and stars).

Exit code `0` means all checks passed. Headless mode skips draw calls only
(`scripts/visual.gd`); collision and physics are identical to a device build.

### Manual device QA checklist
1. Install the debug APK and launch in landscape.
2. Main Menu → Single Maze: tilt left/right/forward/back; the marble rolls accordingly.
3. Press **CALIBRATE** in a neutral grip; re-check that small tilts do nothing (dead zone).
4. Drop the marble in a dark hole: fall sound, brief animation, respawn at start.
5. Reach the green hole: victory screen, stars, best time, next level.
6. Dual Maze: verify both marbles react at the same time and that neither crosses
   the center partition even under maximum tilt.
7. Secure marble A first: it must stay in its hole while B remains controllable.
8. Pause/resume/restart, settings changes, level select locks, app relaunch (save persists).
9. Verify offline play (no network permission is requested).

---

## 6. Regenerating procedural content

```bash
python3 tools/generate_assets.py     # wood textures, normal map, WAV SFX and music
python3 tools/generate_levels.py     # 12 validated ASCII maze layouts -> .tres
```

The level generator checks that every start can reach its goal after holes are placed.

---

## 7. Requirements

* Godot 4.3-stable (export templates for Android)
* Android SDK platform 34 + build tools 34, JDK 17 for APK builds
* Android device with accelerometer/gravity sensor (touch fallback otherwise)
* No runtime network access or permissions beyond basic app installation
