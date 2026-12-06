# Two Mice Climbing (Godot 4 Parkour Prototype)

A physics-based, streamer-friendly 2D climbing parkour game in Godot 4 (GDScript) where **the left and right hands are controlled independently with two physical mice**.  
All graphics and sound effects are generated procedurally and can be swapped out at any time using drop-in sprites (see [ART_GUIDE.md](ART_GUIDE.md)).

## Features & Parkour Mechanics

- **Dyno Jumps (Momentum & Launch):** Pull a hold quickly downward/sideways and release with momentum to launch the climber across wide gaps.
- **4 Hold Types:**
  - **Normal (`JUG`, `EDGE`, `CRIMP`)** – reliable grip in three sizes.
  - **Crumble Holds (`CRUMBLE`)** – shake, crack, and break after ~1.25 s (respawn after ~3.2 s).
  - **Ice Holds (`ICE`)** – cause your hand to slip downward continuously until you lose your grip.
  - **Moving Rails (`MOVING`)** – motorized holds on rails that carry you along and transfer momentum on release.
- **Spring Pads (`SpringPad`):** Launch the climber upward with a "BOING!" toward the next stage on contact.
- **Solid Overhangs & Slopes:** Block direct routes or deflect falls.
- **6 Skill-Check Stages (~76 m tower, no checkpoints):**
  1. `Base Camp` (0–11 m) – Warm-up
  2. `Momentum & Dyno` (11–23 m) – Dyno gaps & first spring pad
  3. `Crumble Wall` (23–35 m) – Speed test on breaking holds
  4. `Ice & Overhang` (35–49 m) – Slippery ice around a massive overhang
  5. `Rail Parkour` (49–63 m) – Timing on moving holds
  6. `Summit Gauntlet` (63–76 m) – Final combination climb to the summit
- **Streamer HUD & Practice Mode:** Stage banners, fall counter, peak height reached, camera shake on dynos/falls, plus an optional **"Practice Stage"** selector directly in the pause menu (`ESC`).

## Project Structure

- `project.godot` – Godot 4 project configuration & `DualMouseInput` autoload
- `scenes/main.tscn` – Main scene with world, climber, camera, and UI overlays
- `scenes/climber.tscn` – Climber (`CharacterBody2D`) with `Line2D` arms & `CustomVisuals/BodySprite`
- `scenes/hold.tscn` – Climbing hold (`Area2D`) with `CustomSprite`
- `scenes/spring_pad.tscn` – Spring pad (`Area2D`) with `CustomSprite`
- `scripts/dual_mouse_input.gd` – Autoload singleton for UDP raw input & 1-mouse fallback
- `scripts/climber.gd` – Hand control, dyno physics, ice slipping, moving-hold carry & tension limits
- `scripts/hold.gd` – Hold types (`NORMAL`, `CRUMBLE`, `ICE`, `MOVING`) and visual feedback
- `scripts/spring_pad.gd` – Spring pad logic & squash/stretch animation
- `scripts/level_sections.gd` – Modular definitions of all 6 skill-check stages
- `scripts/climbing_world.gd` – Tower assembly, platforms, rails, and summit zone
- `scripts/procedural_sfx.gd` – Procedural sound generation (`AudioStreamWAV`)
- `scripts/main.gd` – Game states, calibration, HUD, camera shake, practice teleport & victory overlay
- `tools/dual_mouse_bridge.py` – Cross-platform raw input UDP bridge (Linux `evdev` / Windows `WM_INPUT`)
- `tests/verify_project.gd` – Automated headless test for input, route, dyno & mechanics
- `ART_GUIDE.md` – Guide for replacing sprites and adding new stages

---

## Getting Started

### 1. Launch the Game
Run from the project folder via the command line or the Godot editor:

```bash
godot --path .
```

### 2. Start the Dual-Mouse Bridge (for true 2-mouse raw input)
Standard Godot merges all mice into a single OS-level cursor. The Python bridge reads each mouse separately and streams relative movement + clicks locally over UDP (`127.0.0.1:4242`) to Godot.

#### Linux (`evdev` – X11 & Wayland)
Requirements: Python 3 and `python-evdev`.

To allow read access to `/dev/input/event*`, your user must belong to the `input` group:

```bash
sudo usermod -aG input $USER
```
Log out and log back in once so the group membership takes effect. Then run:

```bash
python3 tools/dual_mouse_bridge.py --list
python3 tools/dual_mouse_bridge.py
```

For a quick test without changing groups:

```bash
sudo python3 tools/dual_mouse_bridge.py
```

#### Windows (Win32 `WM_INPUT`)
```powershell
python tools\dual_mouse_bridge.py
```

---

## Controls & Shortcuts

### 2-Mouse Mode (Bridge Active)
- **Move mouse:** Moves the corresponding free hand within arm reach.
- **Hold mouse button** (over a hold): Latches the hand onto the hold.
- **Pull:** Pulls the body upward or sideways from the anchored hold.
- **Dyno Jump:** While gripping, pull quickly downward/sideways and **release** mid-swing.

### 1-Mouse Test Mode (Fallback)
- **LMB / RMB:** Grab & pull with left / right hand
- **Tab / Mouse Wheel:** Switch the active free hand
- **Keyboard alternative:** `WASD` + `Shift`/`Q` (left) and `Arrow keys` + `Space`/`E` (right)

### General Keys
- `ESC`: Pause menu (per-mouse sensitivity + **"Practice Stage"** selector)
- `F1`: Toggle between `2-Mouse Bridge` and `1-Mouse Test Mode`
- `R`: Instant restart at the ground (`0 m`)

---

## Key Tuning Parameters (`scripts/climber.gd`)

- **Arm & Grip:** `max_arm_reach` (`175.0`), `max_arm_tension_break` (`240.0`), `hand_grab_radius` (`22.0`)
- **Pull & Gravity:** `pull_impulse_gain` (`4.5`), `direct_pull_assist` (`0.45`), `gravity` (`980.0`), `hang_gravity_scale` (`0.34`)
- **Dyno Jumps:** `dyno_min_pull_distance` (`36.0`), `dyno_launch_gain` (`9.2`), `max_dyno_speed` (`760.0`), `dyno_window_frames` (`7`)
- **Per-Mouse Sensitivity:** Adjustable separately in the pause menu (`ESC`) from `0.10x` to `3.00x`.
