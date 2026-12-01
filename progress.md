# Racing Kathmandu — Progress & Architecture Notes

A 3D open-world driving and walking experience of the **Kathmandu Valley** in **Godot 4.7**, built from OpenStreetMap + SRTM elevation data with five detailed heritage precincts.

## How to run

```bash
/Users/leanqdigital/Downloads/Godot.app/Contents/MacOS/Godot --path "/Users/leanqdigital/Desktop/godot-4-ktm-free-world"
```

- Headless sanity check: `godot --headless --quit-after 120 --path . scenes/kathmandu.tscn`
- Reimport assets: `godot --headless --editor --quit-after 300 --path .`

## What works today

- **Car & On-Foot Exploration** — Godot `VehicleBody3D` car (`car.gd`) + jointed on-foot `CharacterBody3D` (`player.gd`), toggleable with `E`, with dynamic engine RPM & footstep audio.
- **Chunked Kathmandu Valley** (`kathmandu_map.gd`, streamed from `data/chunks/*.json`, `data/terrain.json`, `data/manifest.json`):
  - SRTM terrain + ocean skirt, Poly Haven CC0 PBR brick/plaster/stone-paving textures, ground-floor shop shutters, ambient NPCs (`npc.gd`) and obstacle-aware traffic (`traffic_car.gd`).
  - Mapped rivers, streams, canals, parks, woods and farmland come from the nexperience valley snapshot. Regenerate the waterway chunks and land-cover texture with `python3 tools/import_valley_surfaces.py /path/to/nexperience/public/data/valley-osm.json`. [© OpenStreetMap contributors, ODbL](https://www.openstreetmap.org/copyright).
- **5 Heritage Hubs** (`scripts/heritage/`):
  - **Basantapur Durbar Square & Central Kathmandu** (`basantapur_builder.gd`, `central_landmarks_builder.gd`): Gaddi Baithak, Taleju, Kal Bhairav, Pratap Malla Pillar, Kumari Ghar & Hanuman Dhoka courtyards, Maju Dega, Kasthamandap, Trailokya Mohan, Shiva Parvati, Kageshwor, Akash Bhairav, 82 m Dharahara + glass skylight + Sundhara *hiti*, Ranipokhari, Ghantaghar, Tundikhel, People's Plaza, Bhugol Park, Juddha Shamsher, Shree Gha, skybridges, market stalls, interactive `PigeonFlock`, and square ambient audio.
  - **Boudhanath**, **Swayambhunath (+ Buddha Park)**, **Pashupatinath (+ Bagmati River & Arya Ghat)**, and **Patan (+ Krishna Mandir, Pimbahal Pokhari, Ashok Stupas)** (`heritage_hubs_builder.gd`).
- **A\* Street Routing & Heritage Tour** (`road_router.gd`, `navigation.gd`, `data/road_graph.json`) — native `AStar2D` road routing with 3D route ribbon, place search (`Tab`/`/`), Heritage Tour mode, and click-to-navigate on the Pause Menu full map.
- **Fast Travel & Atmosphere** (`pause_menu.gd`, `main.gd`) — `Esc` pause overlay with Fast Travel to all 5 hubs, `F6` dusk/golden-hour + temple lights, and `F7` wet surfaces.

Last worked on: 2026-11-30.
