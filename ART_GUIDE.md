# Art- & Level-Guide – Two Mice Climbing

Dieses Projekt trennt **Grafik/Sprites** sauber von der **Physik und Spielmechanik**, damit du eigene Zeichnungen jederzeit ohne Code-Änderungen einhängen kannst.

## 1. Eigene Sprites einbinden (Drop-in Hooks)

Solange die eingebauten `Sprite2D`-Knoten **keine** Textur haben, zeichnet das Spiel automatisch saubere prozedurale Platzhalter. Sobald du im Godot-Editor ein PNG zuweist, wird der jeweilige Platzhalter automatisch ausgeblendet – **alle interaktiven Overlays** (Greif-Ringe, Hover-Leuchten, Bröckel-Risse, Eiszapfen-Timer, IK-Arme) bleiben automatisch erhalten!

| Element | Szene / Node-Pfad | Empfohlene PNG-Größe | Hinweise |
| :--- | :--- | :--- | :--- |
| **Kletterer-Körper** | [climber.tscn](file:///home/lukas/Projects/godot/two-mice/scenes/climber.tscn) → `CustomVisuals/BodySprite` | `96 × 128 px` (zentriert) | Füße liegen ca. `+36 px` unter dem Mittelpunkt. Die `Line2D`-Arme und Handkreise zeichnen weiter darüber. |
| **Klettergriffe** | [hold.tscn](file:///home/lukas/Projects/godot/two-mice/scenes/hold.tscn) → `CustomSprite` | `64 × 64 px` | Gilt global als Basis-Sprite für Griffe, oder du weist einzelnen Griffen/Varianten in `scripts/hold.gd` eigene Texturen pro `HoldType` zu. |
| **Sprungpolster** | [spring_pad.tscn](file:///home/lukas/Projects/godot/two-mice/scenes/spring_pad.tscn) → `CustomSprite` | `128 × 48 px` | Skaliert automatisch beim Absprung (Squash & Stretch). |
| **Hintergrund & Fels** | [climbing_world.gd](file:///home/lukas/Projects/godot/two-mice/scripts/climbing_world.gd) | Kachelbar (`1024 px` breit) | Du kannst `Parallax2D` / `Sprite2D`-Layer in `ClimbingWorld` ergänzen und deren `z_index` unter `-10` lassen. |

## 2. Lesbarkeit für Streamer & Zuschauer

Bei *Getting Over It*-artigen Spielen müssen Zuschauer **sofort** erkennen, warum der Streamer gerade abgerutscht ist:
- **Normal (`NORMAL`):** Ruhige, matte Natur-/Steinfarben (`Grün` = großer Jug, `Ocker` = mittel, `Terrakotta` = kleiner Crimp).
- **Bröckelwand (`CRUMBLE`):** Warme Rost-/Ziegeltöne (`#c2594a`) + sichtbare Risse.
- **Eis (`ICE`):** Helles, spiegelndes Eisblau (`#7dd3fc`) mit weißen Glanzkanten.
- **Gleitschiene (`MOVING`):** Technischer Kontrast (Violett/Metall `#8b7cf6` auf dunkler Schiene).
- **Hände:** Immer starker Kontrast zwischen Links (**Cyan `#2dd4bf`**) und Rechts (**Orange `#fb923c`**), damit Zuschauer beide Mäuse auseinanderhalten können.

## 3. Neue Skill-Check Ebenen hinzufügen

Alle Abschnitte liegen modular in [level_sections.gd](file:///home/lukas/Projects/godot/two-mice/scripts/level_sections.gd) in `build_tower_sections()`.

Um eine neue Ebene einzufügen:
1. Erstelle eine neue Methode `static func _ebene_7_...() -> Dictionary` nach dem Vorbild der bestehenden Ebenen.
2. Alle Koordinaten innerhalb einer Ebene sind **relativ zur Basis der Ebene (`y = 0`, negativ = nach oben)**.
3. Achte auf erreichbare Abstände:
   - **Normaler Zug:** `≤ 155 px` zwischen benachbarten Griffen.
   - **Dyno-Sprung / SpringPad:** `200 – 280 px` Abstand mit freiem Kopfbereich.
4. Hänge deine Ebene einfach in `build_tower_sections()` an – die Turmhöhe, Höhenmeter-Marken, der Gipfel und das Pause-Menü („Ebene üben“) passen sich automatisch an.
5. Starte danach den automatisierten Check, um die Erreichbarkeit direkt zu verifizieren:
   ```bash
   godot --headless --path /home/lukas/Projects/godot/two-mice --script res://tests/verify_project.gd
   ```
