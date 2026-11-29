# MARBLE MAZE 3D

A complete, playable 3D Android labyrinth game built with **Godot 4.7.2 / GDScript**.
Tilt a real phone to roll a steel marble through a wooden labyrinth. The signature
**Dual Maze** mode runs two independent boards at once, both driven by the same
device tilt, separated by a solid physical partition.

> No web wrapper, no mockup: all movement is RigidBody3D physics driven by the
> Android sensor-fused gravity/gyroscope APIs exposed by Godot.

---

## 1. Quick start

### Play in the Godot editor
1. Install **Godot 4.7.2-stable** (standard, non-mono).
2. Open this folder as a project (`project.godot`).
3. Press **F5**. On desktop, arrow keys / WASD act as the sensor fallback.

### Build the Android APK locally
1. Install Godot export templates for 4.7.2-stable via **Editor → Manage Export Templates**.
2. Configure **Editor → Export → Android** with your Android SDK path and Java JDK 17
   (SDK platform 36 + build tools 36 are set in `export_presets.cfg`).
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

### Signed release APK
`export_presets.cfg` contains a second preset, **Android Release**, which excludes
`tools/`, `tests/` and `.github/` from the exported pack. Godot 4.7 reads release
keystore credentials from environment variables, so no secret is stored in the repo:

```bash
keytool -genkeypair -v -keystore android/release.keystore \
  -storepass "$RELEASE_KEYSTORE_PASSWORD" -keypass "$RELEASE_KEYSTORE_PASSWORD" \
  -alias "$RELEASE_KEY_ALIAS" -dname "CN=Marble Maze 3D,O=MarbleMaze3D,C=US" \
  -validity 10000

GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$PWD/android/release.keystore" \
GODOT_ANDROID_KEYSTORE_RELEASE_USER="$RELEASE_KEY_ALIAS" \
GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$RELEASE_KEYSTORE_PASSWORD" \
godot --headless --path . --export-release "Android Release" build/marble_maze_3d-release.apk

apksigner verify --print-certs build/marble_maze_3d-release.apk
```

`android/*.keystore` is git-ignored. In CI, add repository secrets
`RELEASE_KEYSTORE_BASE64`, `RELEASE_KEYSTORE_PASSWORD` and `RELEASE_KEY_ALIAS`;
the workflow then exports and verifies a signed release APK automatically. Use the
same value for store and key passwords (Godot passes one password to `apksigner`).

### Automatic APK build
The included workflow `.github/workflows/android-apk.yml` sets up Java 17, the Android
SDK 36, Godot 4.7.2-stable, export templates and a debug keystore, runs the headless QA
suite, exports the debug APK and uploads it as a GitHub Actions artifact. Push to
`main`/`master` or trigger it manually. If the release secrets are present it also
uploads the signed release APK.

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
  and a `SphereShape3D`; tilt is applied as `apply_central_force()` and a rolling
  constraint keeps spin consistent with velocity (`ω = (vz/R, 0, -vx/R)`). Collisions
  still determine translation and rotation; speed is capped to avoid tunnelling.
* The sensor controller low-pass filters Android's sensor-fused gravity vector, uses
  raw accelerometer data when `TYPE_GRAVITY` is unavailable, adds a small
  gyroscopic-rate lead, and supports calibration, dead zone and inverted axes.
* UI anchors are relative and `UITheme.responsive_scale()` shrinks menu/result panels
  on short landscape screens (e.g. 800×480) while leaving 720p+ screens untouched.

All art/audio is generated deterministically by `tools/generate_assets.py` and
`tools/generate_levels.py`, so the project has no external asset dependencies.

---

## 5. Testing

### Automated headless QA (45 checks)
The test scene drives physics and sensors with `Input.set_gravity()`,
`Input.set_accelerometer()` and `Input.set_gyroscope()` — the same Godot APIs real
Android sensor events feed:

```bash
godot --headless --path . res://tests/test_scene.tscn
```

It verifies:
* levels load, single/dual marbles spawn, tilt moves both simultaneously;
* accelerometer fallback, sensor-fused gravity, gyroscope lead, calibration,
  dead zone and inverted axes through the real `GyroController` code path;
* angular velocity consistent with rolling, board boundaries, no floor tunnelling;
* the center partition blocks both marbles and neither can escape its board;
* target holes trigger victory, a secured marble stays locked, and dual mode waits
  for the second marble;
* penalty holes respawn the marble;
* moving obstacles actually move;
* landscape orientation, responsive-scale helper, signed release preset configuration;
* progression unlocks and save/load round-trip (best time and stars);
* clean shutdown with no ObjectDB or resource leaks.

Exit code `0` means all checks passed. Headless mode skips draw calls only
(`scripts/visual.gd`); collision and physics are identical to a device build.

### What was verified here vs. on a device
The current Termux environment exposes `android.hardware.sensor.accelerometer` and
`android.hardware.sensor.gyroscope` via `pm list features`, but it has no Android SDK,
export templates, `adb`, or a Godot Android activity. Therefore **real sensor data,
actual APK installation, touch input and GPU rendering could not be exercised here**.
The sensor code path is covered headlessly with injected sensor values, and the
following checklist is for the physical device:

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

* Godot 4.7.2-stable (export templates for Android)
* Android SDK platform 36 + build tools 36, JDK 17 for APK builds
* Android device with accelerometer/gravity sensor (touch fallback otherwise)
* No runtime network access or permissions beyond basic app installation

### Tested configuration
* Godot `4.7.2.stable.termux`: editor import clean, every scene instantiated clean,
  QA suite `45 / 45`, zero leaks over repeated runs.
* Both export presets parse successfully; local export stops only because this
  environment lacks Android SDK/templates/keystore. The GitHub Actions workflow
  provides those on Ubuntu and produces the debug APK (and signed release APK when
  secrets are configured).
