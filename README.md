<p align="center">
  <img src="branding/minimap-blips-icon.png" width="128" alt="Minimap Blips Icon" />
</p>

# Minimap Blips - Restore Blips to GTA 6 Minimap

**Minimap Blips v1.6.0** renders crisp, real-time category dots onto **GTA VI**'s radar and Pause Map with **zero 3D in-world markers** — powered natively by **VISE v1.2.0+ (ABI 1.11)** (`GameUI.map.style`, `GameUI.map.sprite`, and `GameUI.map.row`) and configured right inside **Pause → VISE PLUGINS → Minimap Blips**.

<p align="center">
  <img src="https://raw.githubusercontent.com/lethaltoast/MinimapBlips/main/docs/media/police-blips.gif" width="100%" alt="Minimap Blips Banner" />
</p>

---

## What's New in v1.6.0

- **100% Zero-3D Native Blips (`Cop Exact 0xA0ED772A` Default):** Radar & Pause Map dots never draw floating 3D markers/chevrons over pedestrians in the game world, fade/hide automatically with the minimap, and rotate cleanly at exact radar scale.
- **5 Categories + Normal Pedestrians:** Added subtle white **Normal Pedestrians** dots alongside **Police & Patrols**, **Hostile Enemies**, **Armed Civilians**, and **Story NPCs**.
- **Native `Pause → VISE PLUGINS → Minimap Blips` Page (`minimap-blips.asi`):** Live toggles, 10 color presets (red, cobalt blue, cyan, gold, pink, pure white, etc.), visual dot sizes (**Compact** default), native parent style selector, and persistent settings (`mods\minimap_blips.cfg`).
- **Native Pause Map Filter Group (`GameUI.map.row`):** Filter each category directly inside GTA VI's Pause Map legend.
- **Smooth Tracking & Preserved Elevation Arrows:** Every-frame `SET_BLIP_COORDS` tracking with gentle fade-in/fade-out and native minimap up/down height chevrons preserved.

---

## Features Showcase

### Police & Patrols (Flashing Cobalt Blue / Crimson Red)
Tracks law enforcement patrols with alternating flashing police colors while automatically excluding EMS, paramedics, and firefighters.

<p align="center">
  <img src="docs/media/minimap-blips-police-cone-zoom.gif" width="568" alt="Police Minimap Zoomed" />
</p>
<p align="center">
  <img src="docs/media/minimap-blips-police-cone.gif" width="100%" alt="Police Flashing Blips & Search Cones" />
</p>

### Hostile Enemies (Crimson Red)
Highlights NPCs in active combat with you, hostile toward you, or firing weapons — zero 3D markers in the game world.

<p align="center">
  <img src="docs/media/minimap-blips-hostile-night-zoom.gif" width="568" alt="Hostile Minimap Zoomed" />
</p>
<p align="center">
  <img src="docs/media/minimap-blips-hostile-night.gif" width="100%" alt="Hostile Night Combat Minimap Blips" />
</p>

### Armed Civilians (Amber Gold — `F6` Quick-Toggle)
Spots civilians carrying concealed or drawn firearms (`WEAPON::IS_PED_ARMED`). Press **`F6`** anytime to quick-toggle.

<p align="center">
  <img src="docs/media/minimap-blips-armed-peds-zoom.gif" width="568" alt="Armed Civilians Minimap Zoomed" />
</p>
<p align="center">
  <img src="docs/media/minimap-blips-armed-peds.gif" width="100%" alt="Armed Civilians Minimap Blips" />
</p>

### Normal Pedestrians (Pure White)
Subtle, smaller neutral dots (`Compact` default) for ambient pedestrians on foot, hiding cleanly whenever the minimap hides.

<p align="center">
  <img src="docs/media/minimap-blips-neutral-peds-zoom.gif" width="568" alt="Normal Pedestrians Minimap Zoomed" />
</p>
<p align="center">
  <img src="docs/media/minimap-blips-neutral-peds.gif" width="100%" alt="Normal Pedestrians Minimap Blips" />
</p>

### Additional Features
- **Story NPCs (Neon Pink):** Highlights main story characters across the city.
- **Full Native Customization (`Pause → VISE PLUGINS → Minimap Blips`):** Customize category visibility, dot color presets, **Enemy/Cop/Armed** & **Normal Ped** radii, native parent style, and elevation chevrons.
- **Native Pause Map Filter Group:** Registers a nested **`Minimap Blips`** category group right inside GTA VI's Pause Map legend.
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

<!-- portwatch-verify-1xjuaxyjxvzs -->
