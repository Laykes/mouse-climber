# Art- & Level-Guide – Two Mice Climbing

Dieses Projekt trennt **Grafik/Sprites** sauber von der **Physik und Spielmechanik**, damit du eigene Zeichnungen jederzeit ohne Code-Änderungen einhängen kannst.

## 1. Eigene Sprites einbinden (Drop-in Hooks)

Solange die eingebauten `Sprite2D`-Knoten **keine** Textur haben, zeichnet das Spiel automatisch prozedurale Platzhalter. Sobald du im Godot-Editor ein PNG zuweist, wird der jeweilige Platzhalter automatisch ausgeblendet – **alle interaktiven Overlays** (Greif-Ringe, Hover-Leuchten, Bröckel-Risse, Eiszapfen-Timer, IK-Arme, Checkpoint-Ringe) bleiben automatisch erhalten!

| Element | Szene / Node-Pfad | Empfohlene PNG-Größe | Hinweise |
| :--- | :--- | :--- | :--- |
| **Kletterer-Körper** | [climber.tscn](file:///home/lukas/Projects/godot/two-mice/scenes/climber.tscn) → `CustomVisuals/BodySprite` | `96 × 128 px` (zentriert) | Füße liegen ca. `+36 px` unter dem Mittelpunkt. Die `Line2D`-Arme, Handkreise, Schal & Co-op-Pills zeichnen weiter darüber. |
| **Klettergriffe** | [hold.tscn](file:///home/lukas/Projects/godot/two-mice/scenes/hold.tscn) → `CustomSprite` | `64 × 64 px` | Gilt als Basis-Sprite für Griffe (`NORMAL`, `CRUMBLE`, `ICE`, `MOVING`, `STICKY`, `ORBIT`). |
| **Sprungpolster** | [spring_pad.tscn](file:///home/lukas/Projects/godot/two-mice/scenes/spring_pad.tscn) → `CustomSprite` | `128 × 48 px` | Skaliert automatisch beim Absprung (Squash & Stretch). |
| **Pinball-Bumper** | [bumper_pad.tscn](file:///home/lukas/Projects/godot/two-mice/scenes/bumper_pad.tscn) → `CustomSprite` | `80 × 80 px` | Pulsiert automatisch beim Treffer (`_pulse_anim`), äußerer Leuchtring bleibt aktiv. |
| **Hazard-Vogel** | [hazard_bird.tscn](file:///home/lukas/Projects/godot/two-mice/scenes/hazard_bird.tscn) → `CustomSprite` | `72 × 56 px` | Spiegelt horizontal nach Flugrichtung (`flip_h`) und blendet beim Verscheuchen halbtransparent aus. |
| **Gipfel-/Checkpoint-Glocke** | [climb_bell.tscn](file:///home/lukas/Projects/godot/two-mice/scenes/climb_bell.tscn) → `CustomSprite` | `64 × 64 px` | Schwingt automatisch (`rotation`) beim Anschlagen; Checkpoint-Halo bleibt sichtbar. |
| **Biome, Hintergrund & Wetter** | [biome_renderer.gd](file:///home/lukas/Projects/godot/two-mice/scripts/biome_renderer.gd) & [climbing_world.gd](file:///home/lukas/Projects/godot/two-mice/scripts/climbing_world.gd) | Kachelbar (`1024 px` breit) | `BiomeRenderer` rendert die 10 Biome bei `z_index = -12` und Vordergrund-Wetter/PB-/RIP-Marker bei `z_index = 20`. |

## 2. Lesbarkeit für Streamer & Zuschauer

Bei *Getting Over It*-artigen Spielen müssen Zuschauer **sofort** erkennen, warum der Streamer gerade abgerutscht ist:
- **Normal (`NORMAL`):** Ruhige Natur-/Steinfarben (`Grün` = großer Jug, `Ocker` = mittel, `Terrakotta` = kleiner Crimp).
- **Bröckelwand (`CRUMBLE`):** Warme Rost-/Ziegeltöne (`#c2594a`) + Risse & Countdown-Ring.
- **Eis (`ICE`):** Helles, spiegelndes Eisblau (`#7dd3fc`) mit weißen Glanzkanten.
- **Gleitschiene (`MOVING`):** Technischer Kontrast (Violett/Metall `#8b7cf6` auf dunkler Schiene).
- **Klebrig (`STICKY`):** Leuchtendes Honig-Amber (`#f59e0b`) mit tropfendem Honig und gezogenen Fäden beim Loslassen.
- **Drehrad (`ORBIT`):** Korallrot/Metall (`#f43f5e`) mit Zahnrädern auf kreisförmiger Umlaufbahn.
- **Hände:** Immer starker Kontrast zwischen Links (**Cyan `#2dd4bf`**) und Rechts (**Orange `#fb923c`**), unterstützt durch das On-Screen-`DualMouseWidget` (`F2`).

## 3. Neue Skill-Check Ebenen hinzufügen

Alle 10 Biome/Ebenen liegen modular in [level_sections.gd](file:///home/lukas/Projects/godot/two-mice/scripts/level_sections.gd) in `build_tower_sections()`.

Um eine neue Ebene einzufügen:
1. Erstelle eine neue Methode `static func _ebene_11_...() -> Dictionary` nach dem Vorbild der bestehenden Ebenen (inkl. `"biome"`, `"wind_zones"`, `"bumper_pads"`, `"birds"`, `"bells"`).
2. Alle Koordinaten innerhalb einer Ebene sind **relativ zur Basis der Ebene (`y = 0`, negativ = nach oben)**.
3. Achte auf erreichbare Abstände:
   - **Normaler Zug:** `≤ 155 px` zwischen benachbarten Griffen.
   - **Dyno-Sprung / SpringPad:** `200 – 280 px` Abstand mit freiem Kopfbereich.
4. Hänge deine Ebene einfach in `build_tower_sections()` an – Turmhöhe, Biome, Höhenmeter-Marken, Gipfel und Pause-Menü („Ebene üben“) passen sich automatisch an.
5. Starte danach den automatisierten Check, um Erreichbarkeit und Mechaniken direkt zu verifizieren:
   ```bash
   godot --headless --path /home/lukas/Projects/godot/two-mice --script res://tests/verify_project.gd
   ```
