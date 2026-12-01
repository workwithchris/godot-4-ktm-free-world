#!/usr/bin/env python3
"""Extracts Boudhanath, Swayambhunath, Pashupatinath, and Patan heritage
monuments, compounds, rivers/ponds, and exclusion polygons from nexperience's
data files into data/landmarks/hubs.json (projected to manifest.json origin).
"""
import json
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFEST_PATH = os.path.join(ROOT, "data", "manifest.json")
PLACES_PATH = os.path.join(ROOT, "data", "places.json")
OUT_PATH = os.path.join(ROOT, "data", "landmarks", "hubs.json")
NEXP_DIR = "/Users/leanqdigital/Desktop/projects/personal/nexperience/build/data"


def load_origin():
    with open(MANIFEST_PATH) as f:
        m = json.load(f)
    return float(m["center"]["lat"]), float(m["center"]["lon"])


def make_projector(origin_lat, origin_lon):
    m_per_lon = 111320.0 * math.cos(math.radians(origin_lat))

    def proj(pt):
        return [
            round((pt["lon"] - origin_lon) * m_per_lon, 3),
            round(-(pt["lat"] - origin_lat) * 111320.0, 3),
        ]

    return proj


def clean_ring(pts):
    if len(pts) > 1 and pts[0][0] == pts[-1][0] and pts[0][1] == pts[-1][1]:
        return pts[:-1]
    return pts


def centroid(pts):
    if not pts:
        return [0.0, 0.0]
    return [
        round(sum(p[0] for p in pts) / len(pts), 3),
        round(sum(p[1] for p in pts) / len(pts), 3),
    ]


def extract_compounds(path, proj, exclude_polys, excluded_ids):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        d = json.load(f)
    out = []
    elems = d if isinstance(d, list) else d.get("elements", [])
    for rec in elems:
        rec_id = str(rec["id"])
        tags = rec.get("tags", {})
        outers, inners = [], []
        for mem in rec.get("members", []):
            excluded_ids.add(str(mem.get("id", "")))
            ring = clean_ring([proj(p) for p in mem.get("geometry", [])])
            if len(ring) < 3:
                continue
            if mem.get("role") == "inner":
                inners.append(ring)
            else:
                outers.append(ring)
                exclude_polys.append(ring)
        if not outers:
            continue
        try:
            h = float(tags.get("height", 0) or 0)
        except ValueError:
            h = 0.0
        if h < 2.0:
            h = 8.5
        out.append({
            "id": rec_id,
            "name": tags.get("name", ""),
            "h": h,
            "plastered": tags.get("building:colour") == "white",
            "outers": outers,
            "inners": inners,
        })
    return out


def collect_pagodas(elems, proj, cx, cz, radius, excluded_ids, exclude_polys):
    out = []
    r2 = radius * radius
    for e in elems:
        eid = str(e.get("id", ""))
        if eid in excluded_ids:
            continue
        tags = e.get("tags", {})
        btype = tags.get("building", "")
        if btype not in ("temple", "shrine", "religious"):
            continue
        geom = e.get("geometry", [])
        if len(geom) < 3:
            continue
        ring = clean_ring([proj(p) for p in geom])
        if len(ring) < 3:
            continue
        c = centroid(ring)
        if (c[0] - cx) ** 2 + (c[1] - cz) ** 2 > r2:
            continue
        excluded_ids.add(eid)
        exclude_polys.append(ring)
        out.append({
            "id": eid,
            "name": tags.get("name", ""),
            "tiers": 1 if btype == "shrine" else 2,
            "poly": ring,
        })
    return out


def main():
    origin_lat, origin_lon = load_origin()
    proj = make_projector(origin_lat, origin_lon)
    exclude_polys = []

    # 1. Boudhanath
    with open(os.path.join(NEXP_DIR, "boudha-osm.json")) as f:
        boudha_elems = json.load(f).get("elements", [])
    b_map = {str(e["id"]): e for e in boudha_elems}
    b_excl = set()
    b_stupa = None
    if "56688295" in b_map and b_map["56688295"].get("geometry"):
        b_excl.add("56688295")
        b_stupa = clean_ring([proj(p) for p in b_map["56688295"]["geometry"]])
        exclude_polys.append(b_stupa)
    bc = centroid(b_stupa) if b_stupa else proj({"lat": 27.7215, "lon": 85.362})
    b_pagodas = collect_pagodas(boudha_elems, proj, bc[0], bc[1], 180.0, b_excl, exclude_polys)

    # 2. Swayambhunath
    with open(os.path.join(NEXP_DIR, "sway-osm.json")) as f:
        sway_elems = json.load(f).get("elements", [])
    s_map = {str(e["id"]): e for e in sway_elems}
    s_excl = set()
    s_stupa = None
    for sid in ("201223707", "115379177"):
        if sid in s_map and s_map[sid].get("geometry"):
            s_excl.add(sid)
            s_stupa = clean_ring([proj(p) for p in s_map[sid]["geometry"]])
            exclude_polys.append(s_stupa)
            break
    s_plaza = None
    if "256548640" in s_map and s_map["256548640"].get("geometry"):
        s_plaza = clean_ring([proj(p) for p in s_map["256548640"]["geometry"]])
    sc = centroid(s_stupa) if s_stupa else proj({"lat": 27.71493, "lon": 85.29039})
    s_pagodas = collect_pagodas(sway_elems, proj, sc[0], sc[1], 180.0, s_excl, exclude_polys)
    with open(os.path.join(NEXP_DIR, "buddha-park.json")) as f:
        bp = json.load(f)
    buddha_park_pos = proj(bp)

    # 3. Pashupatinath
    with open(os.path.join(NEXP_DIR, "pashupati.json")) as f:
        pash_elems = json.load(f).get("elements", [])
    p_map = {str(e["id"]): e for e in pash_elems}
    p_excl = set()
    p_compounds = extract_compounds(os.path.join(NEXP_DIR, "pashupati-compounds.json"), proj, exclude_polys, p_excl)
    p_main = None
    if "125634570" in p_map and p_map["125634570"].get("geometry"):
        p_excl.add("125634570")
        p_main = clean_ring([proj(p) for p in p_map["125634570"]["geometry"]])
        exclude_polys.append(p_main)
    pc = centroid(p_main) if p_main else proj({"lat": 27.71045, "lon": 85.34865})
    p_pagodas = collect_pagodas(pash_elems, proj, pc[0], pc[1], 240.0, p_excl, exclude_polys)

    # Clip Bagmati River polyline near Pashupati
    bagmati_pts = []
    for rid in ("751466756", "751466758"):
        re = p_map.get(rid)
        if re and re.get("geometry"):
            seg = []
            for g in re["geometry"]:
                pt = proj(g)
                if (pt[0] - pc[0]) ** 2 + (pt[1] - pc[1]) ** 2 <= 420.0 ** 2:
                    seg.append(pt)
            if len(seg) >= 2:
                bagmati_pts.append(seg)

    # 4. Patan
    with open(os.path.join(NEXP_DIR, "patan.json")) as f:
        pat_elems = json.load(f).get("elements", [])
    pt_map = {str(e["id"]): e for e in pat_elems}
    pt_excl = set()
    pt_compounds = extract_compounds(os.path.join(NEXP_DIR, "patan-compounds.json"), proj, exclude_polys, pt_excl)

    def get_pt_poly(eid):
        e = pt_map.get(str(eid))
        if not e or not e.get("geometry"):
            return None
        pt_excl.add(str(eid))
        ring = clean_ring([proj(p) for p in e["geometry"]])
        if len(ring) >= 3:
            exclude_polys.append(ring)
        return ring

    krishna_mandir = get_pt_poly("120443307") or get_pt_poly("339714941")
    pimbahal = get_pt_poly("309362746")
    golden_buddha = get_pt_poly("330027021")
    ashok_stupas = [p for p in [get_pt_poly("185748283"), get_pt_poly("185748284")] if p]
    ptc = centroid(krishna_mandir) if krishna_mandir else proj({"lat": 27.67385, "lon": 85.3252})
    pt_pagodas = collect_pagodas(pat_elems, proj, ptc[0], ptc[1], 240.0, pt_excl, exclude_polys)

    out = {
        "exclude_polys": exclude_polys,
        "boudha": {
            "center": bc,
            "stupa": b_stupa,
            "pagodas": b_pagodas,
        },
        "swayambhu": {
            "center": sc,
            "stupa": s_stupa,
            "plaza": s_plaza,
            "buddha_park": buddha_park_pos,
            "pagodas": s_pagodas,
        },
        "pashupati": {
            "center": pc,
            "main_temple": p_main,
            "compounds": p_compounds,
            "pagodas": p_pagodas,
            "bagmati": bagmati_pts,
        },
        "patan": {
            "center": ptc,
            "krishna_mandir": krishna_mandir,
            "compounds": pt_compounds,
            "pimbahal": pimbahal,
            "golden_buddha": golden_buddha,
            "ashok_stupas": ashok_stupas,
            "pagodas": pt_pagodas,
        },
    }

    with open(OUT_PATH, "w") as f:
        json.dump(out, f)

    # Add hub POIs to data/places.json
    if os.path.exists(PLACES_PATH):
        with open(PLACES_PATH) as f:
            pdata = json.load(f)
        places = pdata.get("places", [])
        existing = {p["n"].lower() for p in places}
        additions = []

        def add_poi(name, pt, cat="attraction"):
            if pt and name.lower() not in existing:
                existing.add(name.lower())
                additions.append({"n": name, "x": round(pt[0], 1), "z": round(pt[1], 1), "c": cat})

        add_poi("Boudhanath Stupa", bc, "temple")
        add_poi("Swayambhunath Stupa", sc, "temple")
        add_poi("Buddha Park Swayambhu", buddha_park_pos, "attraction")
        add_poi("Pashupatinath Temple", pc, "temple")
        add_poi("Patan Durbar Square", ptc, "attraction")
        if krishna_mandir:
            add_poi("Krishna Mandir Patan", centroid(krishna_mandir), "temple")
        if pimbahal:
            add_poi("Pimbahal Pokhari", centroid(pimbahal), "attraction")
        if additions:
            places.extend(additions)
            pdata["places"] = places
            with open(PLACES_PATH, "w") as f:
                json.dump(pdata, f)
            print(f"Added {len(additions)} hub POIs to places.json")

    print(
        f"Wrote {OUT_PATH}: boudha_pagodas={len(b_pagodas)}, sway_pagodas={len(s_pagodas)}, "
        f"pash_compounds={len(p_compounds)} pagodas={len(p_pagodas)}, "
        f"patan_compounds={len(pt_compounds)} pagodas={len(pt_pagodas)}, "
        f"excluded={len(exclude_polys)}"
    )


if __name__ == "__main__":
    main()
