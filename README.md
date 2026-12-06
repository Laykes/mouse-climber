# Two Mice Climbing (Godot 4 Streamer Edition)

Ein physikbasierter, streamer-tauglicher 2D-Kletter-Parcours in Godot 4 (GDScript), bei dem **linke und rechte Hand getrennt mit zwei physischen Mäusen** gesteuert werden – solo oder im **2-Spieler-Koop („2 Leute, 1 Körper“)**.  
Alle Grafiken und Soundeffekte werden prozedural erzeugt und lassen sich über Drop-in-Sprites jederzeit austauschen (siehe [ART_GUIDE.md](ART_GUIDE.md)).

## Features & Parkour-Mechaniken

- **Zero-Friction Dual-Mouse Bridge (`tools/native_bridge/`):**
  - Beim Spielstart startet Godot automatisch die native C-Raw-Input-Bridge (`tools/bin/dual_mouse_bridge_linux` unter Linux bzw. `tools/bin/dual_mouse_bridge_win64.exe` unter Windows) – Fallback auf `tools/dual_mouse_bridge.py` bleibt erhalten.
  - **3-Sekunden „Shake Both Mice“-Kalibrierung** direkt im Startbildschirm, inkl. On-Screen-**Dual-Mouse-Visualizer** (`F2`), damit Zuschauer beide Hände jederzeit sehen.
- **4 Eingabe- & Spielmodi:**
  - **Solo (2 Mäuse)**, **2-Spieler-Koop (2 Mäuse, 1 Körper)** mit Live-**Blame-Tracker**, **1-Maus + Tastatur** sowie **Twin-Stick Gamepad** (Left/Right Stick + L1/L2 & R1/R2).
  - **Purist (No Checkpoints)** als Standard mit `★ PURIST`-Badge oder optionaler **Checkpoint-Modus** (Glocken & Stages als Respawn-Punkt).
- **Dyno-Sprünge & 6 Griff-Typen (`scripts/hold.gd`):**
  - **Normal (`JUG`, `EDGE`, `CRIMP`)** – stabiler Halt in drei Größen.
  - **Bröckel-Griffe (`CRUMBLE`)** – zittern, reißen ein und zerbrechen nach ~1,25 s (respawnen nach ~3,2 s).
  - **Eis-Griffe (`ICE`)** – du rutschst kontinuierlich nach unten ab und verlierst nach kurzer Zeit den Halt.
  - **Gleitschienen (`MOVING`)** – motorisierte Griffe auf Schienen, die Schwung beim Loslassen mitgeben.
  - **Klebrige Griffe (`STICKY`)** – Honig-Griffe kleben nach dem Loslassen ~0,42 s fest und schlucken Dyno-Schwung.
  - **Drehrad-Griffe (`ORBIT`)** – rotierende Zahnrad-Griffe, die den Kletterer im Kreis mitführen und wegschleudern.
- **Hazards & Interaktive Elemente:**
  - **Sprungpolster (`SpringPad`)** – katapultieren den Kletterer mit „BOING!“ nach oben.
  - **Pinball-Bumper (`BumperPad`)** – schleudern den Kletterer bei Berührung radial ab.
  - **Windböen (`WindZone`)** – angekündigte Böen mit sichtbaren Windstreifen und dynamischem Wind-Audio.
  - **Patrouillierende Vögel (`HazardBird`)** – stoßen dich bei Kontakt ab, lassen sich aber mit einer freien Hand wegklatschen (`SWATTED!`).
  - **Gipfel- & Checkpoint-Glocken (`ClimbBell`)** – mit freier Hand anschlagen für `DING!` / Checkpoint-Speicherung.
- **10 Biome & ~227 m Rage-Turm (`scripts/level_sections.gd`):**
  1. `Base Camp` (0–12 m) – Aufwärmen & erste Glocke
  2. `Canyon Dynos` (12–33 m) – Dyno-Lücken & Sprungpolster
  3. `Crumble Ruins` (33–55 m) – Bröckel-Ketten & offener Fall-Schacht
  4. `Gale Ridge` (55–78 m) – Windböen & Schrägen
  5. `Glacier Overhang` (78–103 m) – Eiswand um massiven Überhang
  6. `Honeycomb Hive` (103–126 m) – Klebrige Honig-Griffe & Bumper
  7. `Clockwork Foundry` (126–150 m) – Rotierende `ORBIT`-Zahnräder
  8. `Sky Rails` (150–175 m) – Gegenläufige Gleitschienen & Sprungpolster
  9. `Storm Spire` (175–201 m) – Sturmwind, Vögel, Eis & Bumper
  10. `Summit Gauntlet` (201–227 m) – Finaler Mix bis zur Gipfel-Plattform
- **Streamer-Juice, PB-Geist & Meta-Progression:**
  - **Clutch-Save-Erkennung:** Millisekunden-Rettungen aus dem freien Fall mit Hit-Stop, Funken, Sound & Zoom-Punch.
  - **Ausdrucksstarker Kletterer:** Dynamische Gesichter (`CALM`, `STRAIN`, `PANIC`, `SPLAT`, `CLUTCH`), Physik-Schal und freischaltbare Hüte (*Hard Hat, Ninja Headband, Clown Nose & Wig, Viking Helmet, Summit Crown*).
  - **Live-Fall-Drama & Wand-Marker:** Live-Fallzähler, verlorene Zeit beim Splat, **PB-Höhenlinie** & **RIP-Sturzmarker** direkt an der Felswand, **PB-Ghost-Racing**, **LiveSplit Stage Splits** (`F3`) und eine **Run Summary Card** mit Rang (`S+`–`C`) inkl. PNG-Export am Gipfel.

---

## Starten

### 1. Spiel starten
Im Projektordner über die Kommandozeile oder den Godot-Editor:

```bash
godot --path .
```

Godot startet die native Dual-Mouse-Bridge beim Start automatisch (sofern vorhanden). Falls unter Linux noch keine Mäuse gelesen werden dürfen, Benutzer einmalig der Gruppe `input` hinzufügen und neu anmelden:

```bash
sudo usermod -aG input $USER
```

### 2. Native Dual-Mouse-Bridge manuell bauen / testen
Der C-Quellcode liegt in `tools/native_bridge/dual_mouse_bridge.c`:

#### Linux (`evdev` – X11 & Wayland)
```bash
bash tools/native_bridge/build.sh
./tools/bin/dual_mouse_bridge_linux --list
```

#### Windows (`Win32 WM_INPUT`)
```powershell
gcc -O2 tools\native_bridge\dual_mouse_bridge.c -o tools\bin\dual_mouse_bridge_win64.exe -lws2_32 -luser32
```

*(Alternativ bleibt weiterhin `python3 tools/dual_mouse_bridge.py` verfügbar.)*

---

## Steuerung & Shortcuts

### Im 2-Mäuse-Modus (Solo oder Koop)
- **Maus bewegen:** Bewegt die jeweilige freie Hand innerhalb der Armreichweite (und schlägt Glocken / verscheucht Vögel).
- **Maustaste gedrückt halten** (über einem Griff): Hand rastet ein.
- **Ziehen:** Zieht den Körper am Griff hoch bzw. seitlich.
- **Dyno-Sprung:** Mit gedrückter Taste schnell nach unten/zur Seite ziehen und im Schwung **loslassen**.

### Im 1-Maus- & Tastatur-Modus / Twin-Stick Gamepad
- **1-Maus:** `LMB / RMB` greifen, `Tab / Mausrad` freie Hand wechseln; alternativ `WASD + Shift/Q` (links) und `Pfeiltasten + Space/E` (rechts).
- **Twin-Stick Gamepad:** Linker/Rechter Stick bewegen die Hände, `L1/L2` & `R1/R2` greifen.

### Allgemeine Shortcuts
- `ESC`: Pause-Menü (Sensitivität pro Maus, Koop, Checkpoint-Modus, Hüte, PB-Geist, **„Ebene üben“**-Auswahl)
- `F1`: Zwischen `Dual-Mouse` und `1-Maus / Gamepad` umschalten
- `F2`: On-Screen `DualMouseWidget` ein-/ausblenden
- `F3`: LiveSplit-Stage-Splits ein-/ausblenden
- `R`: Sofortiger Neustart am Boden (oder Respawn am letzten Checkpoint im Checkpoint-Modus)

---

## Verifikation

```bash
godot --headless --path . --script res://tests/verify_project.gd
```
