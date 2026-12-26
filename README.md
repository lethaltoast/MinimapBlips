# Minimap Blips — Tactical Minimap Blips for GTA VI

Adds tactical live-tracking minimap blips to **GTA VI (VISE v1.0.1)**:
- **Hostile Enemies (Red):** Anyone in combat with you, hostile, or actively shooting.
- **Police / Law Enforcement (Flashing Red/Blue):** Excludes EMS/paramedics/firefighters.
- **Armed Peds (Gold):** Pedestrians carrying firearms (`WEAPON::IS_PED_ARMED`).
- **Story Characters (Pink/Purple):** Main story & mission characters.

Skips entities that already have a native or **ZeroDay Contract** blip so core game & mission markers are untouched.

## Integration
- Works standalone (**press `F7`** in-game to toggle Armed Peds).
- **FruitBowl** ([lethaltoast/FruitBowl](https://github.com/lethaltoast/FruitBowl)): Toggle each category live from the built-in **Blips** app on your phone.
- **vcOS** ([lethaltoast/vcOS](https://github.com/lethaltoast/vcOS)): Pairs with **ZeroDay Contracts** to distinguish contract targets (pink dot) from street threats.

## Quick Install
Requires **VISE v1.0.1**.

1. Download the release ZIP and extract it.
2. Run the installer and pick your runner:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install-blips.ps1
   ```
   Supported runners: **Vodka**, **larp-more-better (LMB)**, **VIctory-Bogdy**, **PengVIn**.
3. To uninstall cleanly:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\uninstall-blips.ps1
   ```
