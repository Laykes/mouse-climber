# Art & Level Authoring Guide

Visual assets in this project are decoupled from physics and hitboxes. Procedural fallback drawing is used whenever a sprite texture is omitted, and custom PNGs can be swapped in without modifying gameplay code.

> Note: The default textures bundled under `assets/` are AI-generated.

## 1. Drop-in Sprite Hooks

When a scene's `CustomSprite` (or `CustomVisuals/BodySprite`) `Sprite2D` node has no texture assigned, the script draws procedural geometry. Assigning a texture automatically hides the procedural base while preserving interactive overlays (grab rings, hover highlights, crumble cracks, timers, IK limbs, and checkpoint halos).

| Element | Scene / Node Path | Recommended Size | Notes |
| :--- | :--- | :--- | :--- |
| **Climber body** | [`scenes/climber.tscn`](scenes/climber.tscn) -> `CustomVisuals/BodySprite` | `96 x 128 px` (centered) | Feet sit roughly `+36 px` below center. Arms, hands, scarf, and co-op indicators render over the body. |
| **Climbing holds** | [`scenes/hold.tscn`](scenes/hold.tscn) -> `CustomSprite` | `64 x 64 px` | Per-type textures in `assets/sprites/hires/hold_*.png` are loaded automatically when present (`NORMAL`, `CRUMBLE`, `ICE`, `MOVING`, `STICKY`, `ORBIT`, `HOT`, `SLINGSHOT`, `PHASE`, `LEFT_ONLY`, `RIGHT_ONLY`, `COUNTERWEIGHT`). |
| **Spring pad** | [`scenes/spring_pad.tscn`](scenes/spring_pad.tscn) -> `CustomSprite` | `128 x 48 px` | Applies squash-and-stretch scaling on launch. |
| **Bumper pad** | [`scenes/bumper_pad.tscn`](scenes/bumper_pad.tscn) -> `CustomSprite` | `80 x 80 px` | Pulses on impact (`_pulse_anim`) while keeping the outer glow ring active. |
| **Hazard bird** | [`scenes/hazard_bird.tscn`](scenes/hazard_bird.tscn) -> `CustomSprite` | `72 x 56 px` | Flips horizontally with flight direction (`flip_h`) and fades when swatted. |
| **Climb bell** | [`scenes/climb_bell.tscn`](scenes/climb_bell.tscn) -> `CustomSprite` | `64 x 64 px` | Rotates/swings when struck; checkpoint halo stays visible. |
| **Swing rope / Laser / Wing** | [`scenes/swing_rope.tscn`](scenes/swing_rope.tscn), [`scenes/laser_gate.tscn`](scenes/laser_gate.tscn), [`scenes/wing_pickup.tscn`](scenes/wing_pickup.tscn) -> `CustomSprite` | `64 x 64 px` | Interactive ropes, emitter sprites, and wing pickups. |
| **Biomes & background** | [`scripts/biome_renderer.gd`](scripts/biome_renderer.gd) & [`scripts/climbing_world.gd`](scripts/climbing_world.gd) | Tileable (`1024 px` wide) | `BiomeRenderer` draws the multi-layer backdrops at `z_index = -12` and foreground weather / PB / RIP markers at `z_index = 20`. |

## 2. Visual Readability Conventions

Color-coding makes hold behavior readable at a glance during fast climbs:

- **Left vs. Right Hand:** High-contrast split between Left (**Cyan `#2dd4bf`**) and Right (**Orange `#fb923c`**), also used for `LEFT_ONLY` and `RIGHT_ONLY` holds and the on-screen input widget (`F2`).
- **Normal (`NORMAL`):** Earthy stone tones (green = jug, ochre = edge, terracotta = crimp).
- **Crumble (`CRUMBLE`):** Warm rust/brick (`#c2594a`) with crack overlays and a break countdown ring.
- **Ice (`ICE`):** Pale reflective blue (`#7dd3fc`) with bright highlights.
- **Moving (`MOVING`):** Metallic violet (`#8b7cf6`) mounted on a visible rail.
- **Sticky (`STICKY`):** Honey amber (`#f59e0b`) with stretch strands on release.
- **Orbit (`ORBIT`):** Coral red (`#f43f5e`) gear holds on a circular track.
- **Hot (`HOT`), Slingshot (`SLINGSHOT`), Phase (`PHASE`), Counterweight (`COUNTERWEIGHT`):** Distinct icons, charge/burn indicators, and connecting cables so mechanics remain readable before grabbing.

## 3. Adding New Stages

All 18 tower stages (~466 m total height) are defined modularly in [`scripts/level_sections.gd`](scripts/level_sections.gd) inside `build_tower_sections()`.

To add or modify a stage:

1. Add a static builder method returning a stage dictionary (including `"name"`, `"biome"`, `"height"`, `"holds"`, and optional arrays such as `"platforms"`, `"spring_pads"`, `"wind_zones"`, `"bumper_pads"`, `"birds"`, `"bells"`, `"water_zones"`, `"wing_pickups"`, `"thermal_zones"`, `"gravity_zones"`, `"swing_ropes"`, and `"laser_gates"`).
2. Keep all coordinates inside a section **relative to the section's base (`y = 0`, negative = upward)**.
3. Keep hold spacing reachable:
   - **Standard reach:** `<= 155 px` between adjacent holds.
   - **Dyno launch / SpringPad:** `200 - 280 px` with clear headroom.
4. Register the section in `build_tower_sections()`. Tower height, biome transitions, altitude markers, summit position, and the stage practice menu update automatically.
5. Run the headless verification suite to confirm BFS reachability and mechanics:
   ```bash
   godot --headless --path . --import
   godot --headless --path . --script res://tests/verify_project.gd
   ```
