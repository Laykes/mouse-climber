# AGENTS.md

@[projects](/home/lukas/Projects/AGENTS.md)

---

This is a Godot 4.7 (GDScript) 2D physics climbing game controlled independently with two physical mice via `tools/dual_mouse_bridge.py` (`127.0.0.1:4242`) into the `DualMouseInput` autoload, with a built-in 1-mouse fallback mode.

- Preserve the optional `CustomSprite` / `CustomVisuals/BodySprite` nodes in scenes so custom PNG art can be dropped in without touching physics or hitboxes.
- Add or adjust parkour stages in `scripts/level_sections.gd` (`build_tower_sections()`), keeping coordinates relative to each stage's base (`y = 0`, negative = up).
- After edits, verify with `godot --headless --path . --script res://tests/verify_project.gd`.
