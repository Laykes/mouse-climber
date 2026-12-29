# AGENTS.md

Guidelines for contributors and AI coding agents working in this repository.

## Project Overview

Godot 4.7+ (GDScript) 2D physics climbing game controlled independently with two physical mice via a local UDP raw-input bridge (`127.0.0.1:4242`) into the `DualMouseInput` autoload (`scripts/dual_mouse_input.gd`), with built-in 1-mouse/keyboard and twin-stick gamepad fallbacks.

- Native C bridge: `tools/native_bridge/dual_mouse_bridge.c` (built via `tools/native_bridge/build.sh` on Linux or MinGW-w64 `gcc` on Windows).
- Python fallback bridge: `tools/dual_mouse_bridge.py` (must stay protocol-compatible with the C bridge).

## Conventions

- Keep `CustomSprite` / `CustomVisuals/BodySprite` drop-in hooks intact in scenes so custom PNG art can be swapped in without modifying physics or hitboxes.
- Define or adjust tower stages in `scripts/level_sections.gd` (`build_tower_sections()`), keeping coordinates relative to each section's base (`y = 0`, negative = up).
- Do not commit compiled binaries (e.g. `tools/bin/`) or `.godot/` cache files.
- Keep user-facing strings, CLI output, and documentation in English.

## Verification

Run the headless verification suite after changes (run `--import` first on a fresh checkout):

```bash
godot --headless --path . --import
godot --headless --path . --script res://tests/verify_project.gd
```
