# City Generation Reference Kit — THE JOY OF RACING

This folder preserves reusable procedural city-building methodology and asset-baking references extracted from **THE LAST MOVE**, isolated from runtime gameplay and stripped of Detective / National Reserve / crime-scene logic.

## Contents

### 1. Live Reusable Prop Baker (Valid GDScript)
- `prop_baker_env_kit.gd` (`class_name CityGenPropBakerRef`): Pre-bakes multi-part static urban props (barriers, bollards, traffic cones, CCTV masts, 3D street signs, directory totems, utility cabinets, planters, bus bay markings, civilian cars, transit vans) into shared multi-surface `ArrayMesh`es with shadow casting disabled.
  - **Runtime isolation:** Not loaded at runtime by `NayagarhCityStreamer`.
  - **Material dependency:** Currently loads shared `.tres` materials from `res://scene/nexus_street/materials/` (until A4 shared asset consolidation).

### 2. Archived Reference Scripts (`.gd.ref` / `.py` — Non-Compiled Reference)
Stored with `.gd.ref` so they do not pollute Godot's global `class_name` table or runtime resource scanning.

- **`legacy_builders/`** (Headless offline PBR & 64m×64m template generators that originally built `scene/nexus_street/`):
  - `build_nexus_street_assets.gd.ref`: Builds shared PBR materials (`mat_*`), Hero Street buildings (`building_01_verma`..`04_nagrik`), and `urban_tree` / `park_bench`.
  - `build_nexus_city_assets.gd.ref`: Builds commercial/corporate district templates (`building_comm_*`, `building_corp_*`) and modular 64m road slabs.
  - `generate_street_textures.py` / `generate_city_textures.py`: Procedural PIL texture generators for plaster, brick, shutter, bark, foliage, awnings, and shopfront signs.
- **`legacy_addon_nexus_city/`** (Clean procedural `80m×80m` block architecture from `addons/nexus_city/`, excluding Detective `city_config.gd`, `building_generator.gd`, `hero_street_block.gd`, `modular_building_kit.gd`, and `test_nexus_city_suite.gd`):
  - `city_coords.gd.ref`: Integer chunk/cell spatial coordinate math.
  - `city_hasher.gd.ref`: Deterministic platform-independent integer hashing for procedural city layout.
  - `city_materials.gd.ref`: Centralized procedural PBR material library.
  - `city_day_night.gd.ref`: Dynamic Day/Sunset/Night sun, sky, fog, and window emissive transitions.
  - `road_network.gd.ref`: Procedural 80m road network, striped curbs, crosswalks, and drainage grates.
