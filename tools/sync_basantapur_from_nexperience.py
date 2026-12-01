#!/usr/bin/env python3
"""Sync exact OpenStreetMap footprints & heritage metadata from the nexperience
repo into Godot's data/landmarks/basantapur.json without shifting the existing
Kathmandu terrain coordinate frame (center 27.71, 85.316)."""
import json, math, os

GODOT_CENTER_LAT = 27.71
GODOT_CENTER_LON = 85.316
COS_LAT = math.cos(math.radians(GODOT_CENTER_LAT))

NEX_DIR = "/Users/leanqdigital/Desktop/projects/personal/nexperience/public/data"
OUT_PATH = "/Users/leanqdigital/Desktop/godot-4-ktm-free-world/data/landmarks/basantapur.json"

def proj(lat: float, lon: float) -> list[float]:
    x = (lon - GODOT_CENTER_LON) * 111320.0 * COS_LAT
    z = -(lat - GODOT_CENTER_LAT) * 111320.0
    return [round(x, 3), round(z, 3)]

def poly_from_geom(geom: list[dict]) -> list[list[float]]:
    pts = [proj(p["lat"], p["lon"]) for p in geom]
    if len(pts) > 1 and pts[0] == pts[-1]:
        pts = pts[:-1]
    return pts

def load_elements(path: str) -> dict[str, dict]:
    with open(path) as f:
        data = json.load(f)
    out = {}
    for e in data.get("elements", []):
        out[str(e.get("id"))] = e
    return out

def sync_central_landmarks(out):
    references = load_elements(os.path.join(NEX_DIR, "basantapur-reference.json"))
    with open(os.path.join(NEX_DIR, "basantapur-surroundings.json")) as f:
        surroundings = json.load(f)

    def from_web(point):
        """Reproject the Basantapur web scene's local metres to the Godot origin."""
        x, z = point
        source_lat = 27.70455
        return proj(
            source_lat - z / 111320.0,
            85.30735 + x / (111320.0 * math.cos(math.radians(source_lat))),
        )

    excludes = out.setdefault("exclude_polys", [])

    def exclude(poly):
        if poly not in excludes:
            excludes.append(poly)

    # The city layer also contains a low, generic extrusion on the clock tower.
    central = load_elements(os.path.join(NEX_DIR, "central-vibe.json"))
    exclude(poly_from_geom(central["194744621"]["geometry"]))

    for key, eid in {
        "ratnapark": "28523872",
        "ratnapark_memorial": "199973031",
        "dharahara_park": "1363556903",
        "dharahara_skylight": "1413193275",
        "old_dharahara": "257438046",
        "rani_island": "112448570",
        "rani_causeway": "169116990",
    }.items():
        poly = poly_from_geom(references[eid]["geometry"])
        out[key] = poly
        if key in {"dharahara_skylight", "old_dharahara", "rani_island"}:
            exclude(poly)

    out["ratnapark_pavilions"] = [from_web(p) for p in [(752, -285), (739, -283)]]
    out["ratnapark_garden"] = from_web((764, -201))
    out["ratnapark_walks"] = [
        [width, [from_web(p) for p in points]]
        for width, points in [
            (2.4, [(699, -244), (711, -222), (736, -217), (757, -205)]),
            (2.2, [(699, -190), (721, -192), (746, -198), (757, -201)]),
            (2.3, [(764, -194), (754, -177), (747, -158), (736, -143)]),
            (2.8, [(771, -200), (796, -204), (815, -185), (845.7, -173)]),
            (2.4, [(769, -195), (783, -183), (797, -178), (819, -164), (854, -151)]),
            (2.1, [(784, -182), (779, -159), (784, -127), (795, -109)]),
            (2.0, [(707, -150), (735, -157), (760, -146), (784, -127)]),
        ]
    ]
    out["ratnapark_beds"] = [
        [from_web(p) for p in bed] for bed in [
            [(775, -203), (796, -204), (808, -187), (782, -186)],
            [(777, -189), (796, -181), (785, -172), (769, -182)],
        ]
    ]
    out["ratnapark_benches"] = [
        [*from_web((x, z)), angle] for x, z, angle in [
            (811, -185, 0.25), (804, -169, 0.5), (734, -176, 0.2),
            (710, -211, 1.4), (758, -147, 0.4), (794, -139, 0.0),
        ]
    ]
    out.setdefault("ratnapark_ganesh", [-118.0, 345.0])
    ganesh = references.get("2088657256")
    if ganesh and "lat" in ganesh:
        out["ratnapark_ganesh"] = proj(ganesh["lat"], ganesh["lon"])

    khula = {"184887428", "195516754", "906096225", "906096226", "906097835"}
    open_stands = {"194732121", "194732122", "906091979", "906091980"}
    stands = []
    for eid, _, points in surroundings["buildings"]:
        eid = str(eid)
        if eid in {"1413193271", "1414854505"}:
            exclude([from_web(p) for p in points])
            continue
        if eid not in khula | open_stands | {"194732123"}:
            continue
        poly = [from_web(p) for p in points]
        if poly[0] == poly[-1]:
            poly.pop()
        kind = "khula" if eid in khula else "sainik" if eid == "194732123" else "stand"
        stands.append({"kind": kind, "poly": poly})
        exclude(poly)
    out["tundikhel_stands"] = stands
    out["tundikhel_parade"] = [
        [8.0, [from_web(p) for p in [(677, 48), (873, 54)]]],
        [12.0, [from_web(p) for p in [(677, 68), (874, 74)]]],
    ]
    out["tundikhel_track"] = from_web((706, 124))
    out["tundikhel_dirt_path"] = [
        from_web(p) for p in [(688, 82), (685, 104), (676, 130), (669, 160), (663, 195), (655, 230), (648, 258)]
    ]
    out["dharahara_gardens"] = [
        [from_web((x, z)), rx, rz] for x, z, rx, rz in [
            (437, 423, 7, 3), (443, 466, 10, 4), (466, 379, 7, 3),
            (533, 382, 8, 4), (526, 433, 5, 5),
        ]
    ]


def main() -> None:
    els = load_elements(os.path.join(NEX_DIR, "basantapur.json"))
    cv_els = load_elements(os.path.join(NEX_DIR, "central-vibe.json"))
    surr_els = load_elements(os.path.join(NEX_DIR, "basantapur-surroundings.json"))
    all_els = {**surr_els, **cv_els, **els}

    with open(OUT_PATH) as f:
        out = json.load(f)

    def way_poly(eid: str):
        e = all_els.get(eid)
        if not e or not e.get("geometry"):
            return None
        return poly_from_geom(e["geometry"])

    def node_pt(eid: str):
        e = all_els.get(eid)
        if not e or "lat" not in e:
            return None
        return proj(e["lat"], e["lon"])

    # Exact anchored points from basantapur-landmarks.js & basantapur-shrines.js
    out["kal_bhairav"] = proj(27.704736, 85.307096)
    out["pratap_malla_pillar"] = proj(27.7046, 85.3071)
    out["hanuman_dhoka_gate"] = proj(27.70455, 85.3074)
    out["hanuman_statue"] = proj(27.70464, 85.3074)
    out["swet_bhairav"] = proj(27.7044, 85.30757)

    # Exact polygon footprints from OSM
    for key, eid in [
        ("nau_talle", "906935471"),
        ("indrapur", "907080039"),
        ("jagannath", "169429518"),
        ("gopinath", "169429514"),
        ("kageshwar", "169429525"),
        ("taleju", "1414600808"),
        ("taleju_forecourt", "196261746"),
        ("taleju_bell", "183563646"),
        ("maju_dega", "183562980"),
        ("trailokya_mohan", "1414593331"),
        ("shiva_parvati", "185882281"),
        ("kasthamandap", "183558418"),
        ("octagonal_pavilion", "907080047"),
        ("laxmi_narayan_sattal", "183559497"),
        ("simha_sattal", "183559499"),
        ("narayan_mandir", "111984927"),
        ("ashoka_ganesh", "196809461"),
        ("maru_ganesh_bld", "906733248"),
        ("saraswati_bld", "907080044"),
        ("yetkha_bahal", "1415374115"),
        ("annapurna_bld", "905867632"),
        ("kal_bhairav_backdrop", "908861416"),
    ]:
        p = way_poly(eid)
        if p:
            out[key] = p

    # Node shrines / statues
    for key, eid, fallback in [
        ("garuda", "2084347899", proj(27.704015, 85.30623)),
        ("maru_ganesh_pt", "2084347901", None),
        ("saraswati_pt", "2083751556", None),
        ("krishna_pt", "2083743575", None),
        ("banjahity", "1415873578", None),
        ("annapurna_pt", "3569849497", None),
    ]:
        pt = node_pt(eid) or fallback
        if pt:
            out[key] = pt

    # Green-roofed NW police / palace perimeter wings (heritage.js:988)
    green_wings = []
    for eid in ["196112325", "907080032", "1029960701", "1029960702", "1029960703"]:
        p = way_poly(eid)
        if p:
            green_wings.append({"id": eid, "poly": p})
    out["police_wings"] = green_wings

    # Remaining square pagodas/shrines (clean list without stale bloated shikhara placeholder)
    pagodas = []
    pagoda_specs = [
        ("196809346", "Shiva Temple (West)", 2, 10.5, 1.0),
        ("196809462", "Shiva Temple (Kasthamandap)", 2, 10.5, 1.0),
        ("199296907", "Panch Mukti Hanuman", 2, 9.5, 0.8),
        ("199296908", "Tarani Devi Temple", 2, 9.5, 0.8),
        ("907048005", "Palace Shrine", 1, 6.2, 0.6),
        ("907048006", "Palace Shrine East", 2, 9.0, 0.8),
        ("420286759", "Santaneshwara Shrine", 1, 4.8, 0.4),
    ]
    for eid, name, tiers, h, plat in pagoda_specs:
        p = way_poly(eid)
        if p:
            pagodas.append({"id": eid, "name": name, "tiers": tiers, "height": h, "platform": plat, "poly": p})
    out["pagodas"] = pagodas

    # All 14 mature Basantapur / Durbar Square trees from basantapur-trees.json
    trees_path = os.path.join(NEX_DIR, "basantapur-trees.json")
    if os.path.exists(trees_path):
        with open(trees_path) as tf:
            tdata = json.load(tf)
        trees_out = []
        for t in tdata:
            px, pz = proj(t["lat"], t["lon"])
            trees_out.append({
                "x": px,
                "z": pz,
                "r": float(t.get("crownRadius", 6.2)),
                "h": float(t.get("height", 10.0)),
            })
        out["square_trees"] = trees_out

    # Market Shrine (253013368) and all 5 photographed Basantapur Dabali / Freak St corner buildings
    ms_poly = way_poly("253013368")
    if ms_poly:
        out["market_shrine"] = ms_poly

    mb_specs = [
        ("169429517", "festive", 17.4),
        ("906701780", "cream", 17.0),
        ("169429526", "heritage", 12.8),
        ("643300467", "cafe", 17.2),
        ("906699494", "hotel", 14.2),
    ]
    mbs = []
    for eid, style, mh in mb_specs:
        mp = way_poly(eid)
        if mp:
            mbs.append({"id": eid, "style": style, "festive": style == "festive", "h": mh, "poly": mp})
    if mbs:
        out["market_buildings"] = mbs

    # Walkable/drivable building passages (basantapur-passages.js)
    passages_out = []
    for bld_id, path_id in [("906595971", "1190298816"), ("906626835", "1190298829")]:
        b_poly = way_poly(bld_id)
        p_el = all_els.get(path_id)
        if not b_poly or not p_el or len(p_el.get("geometry", [])) < 2:
            continue
        a = proj(p_el["geometry"][0]["lat"], p_el["geometry"][0]["lon"])
        b = proj(p_el["geometry"][-1]["lat"], p_el["geometry"][-1]["lon"])
        dx, dz = b[0] - a[0], b[1] - a[1]
        L = math.hypot(dx, dz)
        if L <= 0.1:
            continue
        nx, nz = -dz / L, dx / L
        hw = 0.85
        sides = []
        for side in (-1.0, 1.0):
            clipped = []
            for i in range(len(b_poly)):
                p = b_poly[i]
                q = b_poly[(i + 1) % len(b_poly)]
                dp = side * ((p[0] - a[0]) * nx + (p[1] - a[1]) * nz) - hw
                dq = side * ((q[0] - a[0]) * nx + (q[1] - a[1]) * nz) - hw
                if dp >= 0.0:
                    clipped.append(p)
                if (dp >= 0.0) != (dq >= 0.0):
                    t = dp / (dp - dq)
                    clipped.append([round(p[0] + (q[0] - p[0]) * t, 3), round(p[1] + (q[1] - p[1]) * t, 3)])
            if len(clipped) >= 3:
                sides.append(clipped)
        b_el = all_els.get(bld_id, {})
        bh = float(b_el.get("tags", {}).get("height", 10.5) or 10.5)
        passages_out.append({
            "id": bld_id,
            "poly": b_poly,
            "sides": sides,
            "a": a,
            "b": b,
            "height": bh,
            "clearance": 2.6,
        })
    if passages_out:
        out["passages"] = passages_out

    # Central Kathmandu landmarks from nexperience (New Road Gate, Ratnapark, Sankata, Mahankal, Dharahara Park)
    out["new_road_gate"] = {"pos": [-287.79, 754.94], "angle": 0.108}
    out["sankata_court"] = [[-411.64, 837.69], [-343.64, 839.69], [-344.64, 884.69], [-365.64, 887.69], [-390.64, 895.69], [-411.64, 889.69]]
    out["sankata_temple"] = [-400.3, 885.7]
    out["mahankal_pt"] = [-196.0, 682.0]

    # Append newly extracted footprints to exclude_polys so chunk boxes don't overlap them
    existing_excl = list(out.get("exclude_polys", []))
    seen = {tuple(pt) for poly in existing_excl for pt in [poly[0]] if poly}
    add_keys = [
        "nau_talle", "indrapur", "jagannath", "gopinath", "kageshwar", "taleju",
        "maju_dega", "trailokya_mohan", "shiva_parvati", "kasthamandap",
        "octagonal_pavilion", "laxmi_narayan_sattal", "simha_sattal",
        "narayan_mandir", "ashoka_ganesh", "maru_ganesh_bld", "saraswati_bld",
        "taleju_bell", "yetkha_bahal", "kal_bhairav_backdrop", "market_shrine",
    ]
    for k in add_keys:
        poly = out.get(k)
        if isinstance(poly, list) and len(poly) >= 3 and isinstance(poly[0], list):
            if tuple(poly[0]) not in seen:
                existing_excl.append(poly)
                seen.add(tuple(poly[0]))
    for mb in mbs:
        poly = mb["poly"]
        if len(poly) >= 3 and tuple(poly[0]) not in seen:
            existing_excl.append(poly)
            seen.add(tuple(poly[0]))
    for gw in green_wings:
        poly = gw["poly"]
        if len(poly) >= 3 and tuple(poly[0]) not in seen:
            existing_excl.append(poly)
            seen.add(tuple(poly[0]))
    for pg in pagodas:
        poly = pg["poly"]
        if len(poly) >= 3 and tuple(poly[0]) not in seen:
            existing_excl.append(poly)
            seen.add(tuple(poly[0]))
    for ps in passages_out:
        poly = ps["poly"]
        if len(poly) >= 3 and tuple(poly[0]) not in seen:
            existing_excl.append(poly)
            seen.add(tuple(poly[0]))
    out["exclude_polys"] = existing_excl
    sync_central_landmarks(out)

    with open(OUT_PATH, "w") as f:
        json.dump(out, f, separators=(",", ":"))
    print("Synced basantapur.json successfully. New exclude_polys:", len(existing_excl))

if __name__ == "__main__":
    main()
