# Two Mice Climbing

A 2D physics climbing game built with Godot 4 (GDScript) where the character's left and right hands are controlled independently using two physical mice — either solo or in local two-player co-op.

## Overview

Operating systems normally merge multiple pointing devices into a single cursor. To allow independent control of each hand, this project pairs a Godot 4 physics game with a lightweight raw-input bridge that reads relative motion and button events directly from each physical mouse and streams them to the game over local UDP (`127.0.0.1:4242`).

A single-mouse + keyboard mode and twin-stick gamepad support are included so the game can be played and tested without a second mouse.

## Screenshots

| | |
| :---: | :---: |
| ![Climbing with both mice](docs/screenshots/climb_strain.jpg)<br>*Dual-mouse climbing with on-screen input overlay* | ![Mid-air panic fall](docs/screenshots/panic_fall.jpg)<br>*Honeycomb Hive – losing grip mid-air* |
| ![One-hand clutch save](docs/screenshots/clutch_save.jpg)<br>*Glacier Overhang – one-hand clutch save* | ![Base Camp splat](docs/screenshots/splat.jpg)<br>*Back to Base Camp* |

## Technical Highlights

- **Cross-platform Dual-Mouse Raw Input Bridge** ([`tools/native_bridge/dual_mouse_bridge.c`](tools/native_bridge/dual_mouse_bridge.c), [`tools/dual_mouse_bridge.py`](tools/dual_mouse_bridge.py)):
  - Zero-dependency native C implementation using Linux `evdev` (X11 & Wayland) and Windows `WM_INPUT`, with a Python fallback implementing the same UDP JSON protocol.
  - Auto-launched by the `DualMouseInput` autoload ([`scripts/dual_mouse_input.gd`](scripts/dual_mouse_input.gd)) when present.
  - Interactive start-screen calibration ("shake both mice"), per-device DPI normalization, an in-game DPI measurement wizard, and persistent device profiles.
- **2D Physics & Modular Level Architecture** ([`scripts/climber.gd`](scripts/climber.gd), [`scripts/climbing_world.gd`](scripts/climbing_world.gd), [`scripts/level_sections.gd`](scripts/level_sections.gd)):
  - Hand-anchored climbing physics with momentum-based dyno launches, fall recovery detection, and multiple movement states (climbing, underwater swimming, wing gliding, and low-gravity zones).
  - 18 stacked stages spanning ~466 m, defined declaratively with relative coordinates in `LevelSections.build_tower_sections()`.
  - 12 hold types (`NORMAL`, `CRUMBLE`, `ICE`, `MOVING`, `STICKY`, `ORBIT`, `HOT`, `SLINGSHOT`, `PHASE`, `LEFT_ONLY`, `RIGHT_ONLY`, `COUNTERWEIGHT`) plus interactive hazards and traversal elements (spring pads, bumper pads, wind zones, water zones, thermals, gravity zones, swing ropes, laser gates, patrolling birds, and checkpoint/summit bells).
- **Run Tracking & Overlays:**
  - Purist mode (no checkpoints) and optional checkpoint mode, stage practice selector, personal-best ghost recording/playback, split timer (`F3`), live input visualizer (`F2`), and local two-player co-op tracking.
  - Procedurally synthesized sound effects ([`scripts/procedural_sfx.gd`](scripts/procedural_sfx.gd)).
- **Automated Headless Verification** ([`tests/verify_project.gd`](tests/verify_project.gd)):
  - Headless Godot verification script testing physics mechanics, all hold types and hazards, DPI/calibration logic, save persistence, drop-in sprite hooks, and a BFS reachability check confirming a continuous climbable path across all 18 stages from 0 m to the 466 m summit.

## Project Structure

```text
.
├── assets/                  # AI-generated sprites and multi-layer environment art
├── docs/screenshots/        # Gameplay screenshots for the README
├── scenes/                  # Godot scene definitions (.tscn)
├── scripts/                 # Core gameplay, physics, input, UI, and audio scripts (.gd)
├── tests/
│   └── verify_project.gd    # Headless automated verification suite
├── tools/
│   ├── dual_mouse_bridge.py # Python UDP raw-input bridge (fallback)
│   └── native_bridge/
│       ├── dual_mouse_bridge.c # Native C raw-input bridge (Linux evdev / Win32 WM_INPUT)
│       └── build.sh            # Linux build script
├── ART_GUIDE.md             # Drop-in sprite hooks and level authoring guide
├── AGENTS.md                # Repository conventions for contributors and AI agents
└── project.godot            # Godot 4 project configuration
```

## Getting Started

### Prerequisites

- **Godot 4.7+** (GL Compatibility renderer)
- For dual-mouse input (optional — 1-mouse/keyboard and gamepad work out of the box):
  - **Linux:** `gcc` to build the native C bridge (recommended), or `python3` with `evdev` (`pip install evdev` / system `python-evdev` package). Your user also needs read access to `/dev/input/event*`.
  - **Windows:** MinGW-w64 `gcc` to build the native C bridge, or `python` (standard library `ctypes` only).

### 1. Build the Native Dual-Mouse Bridge (Optional)

**Linux (`evdev`):**
```bash
bash tools/native_bridge/build.sh
./tools/bin/dual_mouse_bridge_linux --list
```

If no mice are readable under Linux, add your user to the `input` group and log out/in:
```bash
sudo usermod -aG input "$USER"
```

**Windows (MinGW-w64):**
```powershell
gcc -O2 tools\native_bridge\dual_mouse_bridge.c -o tools\bin\dual_mouse_bridge_win64.exe -lws2_32 -luser32
```

If no compiled binary is present in `tools/bin/`, the game automatically falls back to launching `tools/dual_mouse_bridge.py` (or to 1-mouse/gamepad input if no bridge is running).

### 2. Run the Game

```bash
godot --path .
```

Or open `project.godot` in the Godot editor and run the main scene (`res://scenes/main.tscn`).

## Controls

### Dual-Mouse Mode (Solo or 2-Player Co-op)

| Action | Input |
| :--- | :--- |
| Move left / right hand | Move the assigned left / right physical mouse |
| Grab a hold | Press and hold a mouse button while over a hold |
| Pull body | Drag while holding |
| Dyno launch | Pull rapidly downward/sideways and release at peak speed |
| Ring bells / swat birds | Move a free hand across them |

### Single-Mouse / Keyboard & Gamepad Fallbacks

- **1-Mouse:** `LMB` / `RMB` to grab left / right hand; `Tab` or scroll wheel to switch active free hand.
- **Keyboard:** `WASD` + `Shift`/`Q` (left hand), Arrow keys + `Space`/`E` (right hand).
- **Twin-Stick Gamepad:** Left/Right sticks move hands; `L1`/`L2` and `R1`/`R2` grab.

### Shortcuts

| Key | Action |
| :--- | :--- |
| `ESC` | Pause menu (per-mouse sensitivity, DPI sync, co-op, checkpoints, stage practice) |
| `F1` | Toggle between Dual-Mouse Bridge and 1-Mouse / Gamepad mode |
| `F2` | Toggle on-screen dual-mouse input visualizer |
| `F3` | Toggle stage splits overlay |
| `R` | Restart from ground (or respawn at last checkpoint in checkpoint mode) |

## Verification

On a fresh clone, run Godot's asset/class import pass once before executing the headless test suite:

```bash
godot --headless --path . --import
godot --headless --path . --script res://tests/verify_project.gd
```

Expected output ends with `ALL VERIFICATION CHECKS PASSED.`

## Assets & Attribution

- All PNG textures in `assets/` (character sprites, holds, hazards, and parallax environment layers) are AI-generated.
- All sound effects are generated procedurally in GDScript ([`scripts/procedural_sfx.gd`](scripts/procedural_sfx.gd)).
- Visual elements are decoupled from hitboxes and physics so custom sprites can be swapped in without code changes (see [ART_GUIDE.md](ART_GUIDE.md)).

## License

This project is licensed under the [MIT License](LICENSE).
