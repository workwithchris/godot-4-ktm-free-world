# Working style

## Before changing code
- Read the relevant files first. Never guess what code does.
- Search the project for existing functions and patterns before writing new ones.
- For tasks with more than 2 steps, show a short plan and wait for my approval.
- If the request is unclear and a wrong guess would be costly, ask one question.

## While working
- Keep a todo list and update it as you finish each step.
- Make small, focused changes. Do not refactor unrelated code.
- Follow the existing code style, naming and folder structure.
- When debugging, find the root cause. Never hide errors or weaken tests to pass.
- If the same fix fails twice, stop, explain what you learned, and suggest another approach.

## Before saying "done"
- Run the project's tests, lint and build if they exist.
- Review your own diff.
- Say clearly if something could not be run or checked.

## Safety
- Ask before deleting files, installing packages, or changing databases.
- Ask before running git commit, push, reset, rebase, or any command that discards work.
- Never print, edit or commit secrets, API keys or .env values.

## Replies
- Keep them short: what changed, what was checked, what is left.

# Project
- Tech stack: Godot 4.3+ (GDScript, Forward Plus), Python 3 (`tools/` data generation scripts)
- Install: none found (requires Godot 4.3+ standard non-.NET build)
- Run: `godot --path .` (or `godot --headless --quit-after 120 --path .` for headless sanity; `godot --headless --editor --quit-after 300 --path .` to reimport assets)
- Test: none found (manual verification in-engine; headless sanity via `godot --headless --quit-after 120 --path .`)
- Lint / build: none found
- Important folders: `scenes/`, `scripts/`, `shaders/`, `assets/`, `data/`, `tools/`

# Racing — Godot 4 agent guide

## Run

```bash
godot --path "/Users/apple/Desktop/untitled folder/racing"
godot --headless --quit-after 120 --path .          # headless sanity
godot --headless --editor --quit-after 300 --path . # reimport assets
```

macOS: no `timeout` command — use `--quit-after <frames>`.

## Scenes

| Scene | What | Entry |
|---|---|---|
| `scenes/main_menu.tscn` | Title screen → loading screen | `project.godot` sets this as main |
| `scenes/loading_screen.tscn` | Threaded loader for `kathmandu.tscn` | Launched by `main_menu.tscn` |
| `scenes/kathmandu.tscn` | Real Kathmandu Valley (streamed chunks) | Main gameplay scene |
| `scenes/main.tscn` | Procedural curved test track via `track_builder.gd` | Separate, not the default |
| `scenes/car.tscn` | Shared `VehicleBody3D` car | Used by both |
| `scenes/player.tscn` | On-foot `CharacterBody3D` player | Spawned in `kathmandu.tscn` |
| `scenes/npc.tscn` | Pedestrian used by `kathmandu_map.gd` | Spawned along sidewalks/curbs |
| `scenes/traffic_car.tscn` | Ambient traffic vehicle | Spawned along road lanes |
| `scenes/pause_menu.tscn` | Pause overlay + full-screen ortho map | Instanced in `kathmandu.tscn` |

README is stale — it says `main.tscn` is the main scene. It's not. Trust `project.godot`.

## Gotchas

1. **engine_force sign inverted**: `VehicleBody3D` positive `engine_force` pushes +Z (backward). `car.gd` uses **negative** values to accelerate nose-first (−Z). All spawn code orients car's −Z along travel direction.

2. **Road ribbons vanish**: flat ground quads face down in top-down view. Road/curb/marking materials must set `cull_mode = CULL_DISABLED` (already done — don't remove).

3. **Terrain height sampling**: road/building draping uses `_height_at()` which matches the terrain mesh triangle split exactly. If you change the terrain mesh, update `_height_at` too.

## Data generation (tools/)

Run in order from `tools/` dir. Bounding box must match across all 3:

```bash
python3 tools/fetch_map.py     # roads + buildings + SRTM elevation → data/kathmandu.json
python3 tools/fetch_trees.py   # trees + parks → merged into kathmandu.json
python3 tools/fetch_places.py  # named POIs → data/places.json
```

Current box: `SOUTH,WEST,NORTH,EAST = 27.6940, 85.2980, 27.7260, 85.3340`

Overpass mirrors + retries built in; the map fetch is slow (elevation API calls).

## What exists

- Real Kathmandu Valley from OSM + SRTM, streamed per ~1 km chunk (`data/chunks/*.json`, `data/terrain.json`, `data/manifest.json`)
- On-foot player (`player.gd`) + `VehicleBody3D` car (`car.gd`), toggleable with `E`
- Place search (`navigation.gd`) — 5000 POIs (`data/places.json`), `Tab`/`/` to focus search, straight-line HUD arrow + beacon + clear button
- Minimap (`minimap.gd`) — SubViewport orthographic, north-up, tracks active player/car
- Pause menu (`pause_menu.gd`) — `Esc` to pause, full-screen ortho map, Main Menu, Quit
- Ambient pedestrian NPCs (`npc.gd`) and lane-following traffic (`traffic_car.gd`)
- Atmosphere toggles: `F6` dusk/day lighting + lit windows, `F7` wet/dry roads

## Limitations (don't expect working)

- No turn-by-turn routing (just as-the-crow-flies)
- No landmark models (Dharahara, Durbar Square, Boudhanath)
- No brick/photo textures on buildings
- No timed challenges or game-like structure beyond free drive

## Debugging trick

Add a temp Node script that calls `Input.action_press("accelerate")` and saves a PNG: `get_viewport().get_texture().get_image().save_png("debug.png")`. Run headless once, inspect PNG.

## Key files

- `progress.md` — authoritative handoff doc (more current than README)
- `data/kathmandu.json` (~12 MB) — do not hand-edit (machine-generated)
- `data/places.json` — 5000 searchable POIs
- `scripts/kathmandu_map.gd` — builds terrain, roads, buildings, trees from JSON; also spawns NPCs
- `scripts/car.gd` — input → engine_force (note sign!), brake, steering
- `scripts/npc.gd` — pedestrian back-and-forth sidewalk walker
- `scripts/navigation.gd` — place search + HUD direction arrow (straight-line, not routed)
- `scripts/minimap.gd` — top-down ortho SubViewport, north-up

## No tests / no lint / no CI

This is a game project. No test framework, no linter, no typechecker, no CI config. Verification is manual (run the scene and look).

## Style

- GDScript, `snake_case` for functions/vars, `PascalCase` for classes
- `@export var` for inspector-tweakable values
- `_ready()` / `_process(delta)` / `_physics_process(delta)` lifecycle
- SurfaceTool + StandardMaterial3D for procedural meshes
