# Basantapur & Central Kathmandu — Coordinate & Reconstruction Assumptions

## Coordinate Frame
- Existing terrain, roads, and 723 streamed chunks in this repository are projected around `center = (27.71, 85.316)` (Godot world metres: `+X = East`, `+Z = South`, `-Z = North`, `Y = SRTM elevation`).
- `nexperience` origin `(27.70455, 85.30735)` maps cleanly to `(-852.5, +606.7)` inside our Godot world frame.
- `tools/sync_basantapur_from_nexperience.py` transforms every `nexperience` OpenStreetMap `(lat, lon)` footprint into our Godot world frame with `< 0.1 m` alignment error against the OSM source data while preserving terrain alignment.

## Footprint Sources (Authoritative OSM)
Extracted directly from `nexperience/public/data/basantapur.json`, `basantapur-compounds.json`, and `central-vibe.json`:
- **Nau Talle (Basantapur Tower)**: OSM `906935471`
- **Taleju Temple & Forecourt**: OSM `1414600808`, `196261746`, **Taleju Bell** `183563646`
- **Maju Dega**: OSM `183562980`
- **Trailokya Mohan & Garuda**: OSM `1414593331`, `2084347899`
- **Kasthamandap**: OSM `183558418`
- **Shiva-Parvati Temple**: OSM `185882281`
- **Jagannath Temple**: OSM `169429518`
- **Gopinath Temple**: OSM `169429514`
- **Indrapur Temple**: OSM `907080039`
- **Kageshwar Temple**: OSM `169429525`
- **Kal Bhairav**: Anchored at `27.704736, 85.307096` beside OSM `908861416`
- **Gaddi Baithak & Compounds**: OSM `12339739`, `12339740`, `12314010`, `12314011`, `12314015`, **Kumari Ghar** `2688997`, **NW Police Wings** `196112325` / `907080032` / `1029960701–1029960703`
- **Core Shrines & Sattals**: **Maru Ganesh / Ashok Binayak** (`2084347901` / `906733248`), **Ashoka Ganesha** (`196809461`), **Laxmi Narayan Sattal** (`183559497`), **Simha Sattal** (`183559499`), **Narayan Mandir** (`111984927`), **Saraswati** (`2083751556` / `907080044`), **Krishna** (`2083743575`), **Chasin Dega** (`907080047`), **Yetkha Bahal** (`1415374115`), **Banjahity** (`1415873578`), **Annapurna Ajima** (`905867632`), **Dharahara / Sundhara / Ranipokhari / Ghantaghar / Akash Bhairav / Juddha Shamsher / Bhugol Park**

## Vertical Dimensions & Material Estimates (Where OSM Tags Are Absent)
Where OSM omits exact roof/tier heights, dimensions follow `nexperience/src/client/scenes/heritage.js` (`templeSpecs`) and KVPT / heritage reference photos:
1. **Nau Talle (`906935471`)**: 30.0 m overall height (11.0 m three-storey brick palace base + 4 diminishing curved clay-tile roofs).
2. **Taleju (`1414600808`)**: 9.6 m plinth over 12 brick/terracotta terraces (`0.80 m` rise each) with a 24-step south ceremonial stair and 3-tier sanctuary featuring a gilt-copper lowest roof.
3. **Maju Dega (`183562980`)**: 21.0 m overall height over a 5.0 m 9-stepped plinth.
4. **Trailokya Mohan (`1414593331`)**: 16.0 m overall height over a 2.0 m stepped plinth.
5. **Gopinath (`169429514`)**: 14.0 m overall height with 3 tiers over a 3.0 m 6-step plinth and open ground arcade.
6. **Jagannath (`169429518`)**: 13.0 m overall height with 2 tiers, open ground arcade, and carved struts.
7. **Indrapur (`907080039`)**: 11.4 m overall height with 2 roofs, ground arcade, and open timber upper gallery.
8. **Kageshwar (`169429525`)**: 1 Newari clay-tile roof over open brick arcade, topped by a white terrace parapet and tapered 1934 white Shikhara tower (~13.5 m overall).
9. **Shiva-Parvati (`185882281`)**: `#fc8c64` orange-red plaster facade (`shiva_parvati_peach`), white upper window frame with Shiva & Parvati figures facing Basantapur Square.
10. **Kasthamandap (`183558418`)**: Open walk-through timber colonnade on ground floor, ~15.0 m two-roof pavilion.
11. **Simha Sattal (`183559499`)**: 7.5 m colonnaded timber rest house + hipped tiled roof; **Laxmi Narayan Sattal (`183559497`)**: estimated at 8.5 m matching adjacent square cornice.
12. **Pratap Malla Pillar**: Anchored at `lat 27.7046, lon 85.3071`; 7.2 m shaft + stacked lotus capital + gilt king statue + cobra-hood canopy (~11.1 m).
13. **Surface Wear & Tints**: Plaster calibrated to `Color(1.45, 1.38, 1.26)` in linear PBR (`plaster-diff.jpg`), paving to weathered brick/stone, timber to dark sal wood, and generic residential blocks restricted to earth/brick/lime/ochre/cement hues.
