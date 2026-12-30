<p align="center">
  <img src="branding/minimap-blips-icon.png" width="128" alt="Minimap Blips Icon" />
</p>

# Minimap Blips - Restore Blips to GTA 6 Minimap

**Minimap Blips v1.6.0** renders crisp, real-time category dots onto **GTA VI**'s radar and Pause Map with **zero 3D in-world markers** — powered natively by **VISE v1.2.0+ (ABI 1.11)** (`GameUI.map.style`, `GameUI.map.sprite`, and `GameUI.map.row`) and configured right inside **Pause → VISE PLUGINS → Minimap Blips**.

---

## What's New in v1.6.0

- **100% Zero-3D Native Blips (`Cop Exact 0xA0ED772A` Default):** Radar & Pause Map dots never draw floating 3D markers/chevrons over pedestrians in the game world, fade/hide automatically with the minimap, and rotate cleanly at exact radar scale.
- **5 Categories + Normal Pedestrians:** Added subtle white **Normal Pedestrians** dots alongside **Police & Patrols**, **Hostile Enemies**, **Armed Civilians**, and **Story NPCs**.
- **Native `Pause → VISE PLUGINS → Minimap Blips` Page (`minimap-blips.asi`):** Live toggles, 10 color presets (red, cobalt blue, cyan, gold, pink, pure white, etc.), visual dot sizes (**Compact** default), native parent style selector, and persistent settings (`mods\minimap_blips.cfg`).
- **Native Pause Map Filter Group (`GameUI.map.row`):** Filter each category directly inside GTA VI's Pause Map legend.
- **Smooth Tracking & Preserved Elevation Arrows:** Every-frame `SET_BLIP_COORDS` tracking with gentle fade-in/fade-out and native minimap up/down height chevrons preserved.

### Live Footage Showcase

| Police Flashing & Search Cones | Hostile Combat Threats |
| :---: | :---: |
| ![Police Cones & Dots](docs/media/minimap-blips-police-cone.gif) | ![Hostile Night Combat](docs/media/minimap-blips-hostile-night.gif) |

| Armed Civilians (`F6` Quick-Toggle) | Normal Pedestrians (Clean Minimap Only) |
| :---: | :---: |
| ![Armed Civilians](docs/media/minimap-blips-armed-peds.gif) | ![Normal Pedestrians](docs/media/minimap-blips-neutral-peds.gif) |

---

## Features

- **5 Live Blip Categories:**
  - **Hostile Enemies (Crimson Red):** NPCs in combat with you, hostile toward you, or actively shooting.
  - **Police & Patrols (Flashing Cobalt Blue / Crimson Red):** Law enforcement patrols (automatically excludes EMS, paramedics, and firefighters).
  - **Armed Civilians (Amber Gold):** Pedestrians carrying firearms (`WEAPON::IS_PED_ARMED`). Quick-toggle anytime with **`F6`**.
  - **Story NPCs (Neon Pink):** Highlights main story characters.
  - **Normal Pedestrians (Pure White):** Subtle, smaller neutral dots (`Compact` default) for ambient pedestrians on foot.
- **Full Native Customization (`Pause → VISE PLUGINS → Minimap Blips`):** Customize category visibility, dot color presets, **Enemy/Cop/Armed** & **Normal Ped** radii, and whether minimap elevation chevrons show.
- **Mission & Contract Safe:** Automatically skips NPCs that already carry a native story, law, or **vcOS ZeroDay Contract** blip.

---

## Requirements

- **VISE v1.2.0+ (ABI 1.11)** (`vise_core.dll`, `vise-luau.asi`, `scripts/lib/game_ui.luau`, `scripts/lib/world_helpers.luau`)

---

## Quick Install (Multi-Runner / PortWatch)

1. Download **`MinimapBlips-v1.6.0-PortWatch.zip`** from [Releases](https://github.com/lethaltoast/MinimapBlips/releases) and extract it.
2. Run the 1-click multi-runner installer (deploys `plugins\minimap-blips.asi`, `scripts\minimap_blips.luau`, and `scripts\minimap_blips_icons\icon.png`):
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install-minimap-blips.ps1
   ```
   Supported runners: **larp-more-better (LMB)**, **Vodka**, **VIctory-Bogdy**, **PengVIn** (or pass `-VodkaDir <path>` / `-TargetDirs <path1>,<path2>`).
3. To uninstall cleanly:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\uninstall-minimap-blips.ps1
   ```

---

## Controls & Integrations

| Input / Surface | Action |
| :--- | :--- |
| **Pause → `VISE PLUGINS` → Minimap Blips** | Live settings for categories, colors, dot sizes & parent mode |
| **`F6`** | Quick-toggle **Armed Civilians** dots in-game |
| **Pause Map Legend** | Native nested **`Minimap Blips`** category filters |
| **[vcOS](https://github.com/lethaltoast/vcOS)** | Pairs seamlessly with WAiNK Scanner & ZeroDay Contract targets |
| **[FruitBowl](https://github.com/lethaltoast/FruitBowl)** | Control categories via Pause → **FruitBowl & Companion** |
