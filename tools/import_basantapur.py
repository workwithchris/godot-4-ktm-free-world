#!/usr/bin/env python3
"""Extracts Basantapur Durbar Square + Central Kathmandu heritage landmarks,
courtyard compounds, trees, and skybridges from nexperience's OSM snapshots
and projects them into this project's world coordinates (data/manifest.json).

Outputs:
  data/landmarks/basantapur.json
  Updates data/places.json with missing heritage landmark POIs.
"""
import json
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFEST_PATH = os.path.join(ROOT, "data", "manifest.json")
OUT_PATH = os.path.join(ROOT, "data", "landmarks", "basantapur.json")
PLACES_PATH = os.path.join(ROOT, "data", "places.json")

NEXP_DIR = "/Users/leanqdigital/Desktop/projects/personal/nexperience/build/data"
NEXP_MAIN = os.path.join(NEXP_DIR, "basantapur.json")
NEXP_COMPOUNDS = os.path.join(NEXP_DIR, "basantapur-compounds.json")
NEXP_SURROUNDINGS = os.path.join(NEXP_DIR, "basantapur-surroundings.json")
NEXP_TREES = os.path.join(NEXP_DIR, "basantapur-trees.json")
NEXP_REF = os.path.join(NEXP_DIR, "basantapur-reference.json")
NEXP_PLAZA = os.path.join(NEXP_DIR, "peoples-plaza.json")

NEXP_LAT, NEXP_LON = 27.70455, 85.30735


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

    # Offset from nexperience local coords (centered at NEXP_LAT, NEXP_LON) to our origin.
    dx = (NEXP_LON - origin_lon) * m_per_lon
    dz = -(NEXP_LAT - origin_lat) * 111320.0

    def shift_pt(pt):
        return [round(pt[0] + dx, 3), round(pt[1] + dz, 3)]

    return proj, shift_pt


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


def main():
    origin_lat, origin_lon = load_origin()
    proj, shift_pt = make_projector(origin_lat, origin_lon)

    with open(NEXP_MAIN) as f:
        main_data = json.load(f)
    with open(NEXP_COMPOUNDS) as f:
        comp_data = json.load(f)
    with open(NEXP_SURROUNDINGS) as f:
        surr_data = json.load(f)
    with open(NEXP_TREES) as f:
        trees_raw = json.load(f)
    with open(NEXP_REF) as f:
        ref_data = json.load(f)

    elems = {str(e["id"]): e for e in main_data.get("elements", [])}
    surr_elems = {str(e["id"]): e for e in surr_data.get("elements", [])}
    ref_elems = {str(e["id"]): e for e in ref_data.get("elements", [])}
    exclude_polys = []
    excluded_ids = set()

    # 1. Courtyard compounds (Kumari Ghar, Hanuman Dhoka wings, etc.)
    compounds = []
    for rec in comp_data.get("elements", []):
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
        is_kumari = rec_id == "2688997"
        plastered = tags.get("building:colour") == "white"
        try:
            h = float(tags.get("height", 0) or 0)
        except ValueError:
            h = 0.0
        if is_kumari:
            h = 9.5
        elif h < 2.0:
            h = 7.0 if rec_id == "12314011" else 9.0
        compounds.append({
            "id": rec_id,
            "name": tags.get("name", ""),
            "h": h,
            "plastered": plastered,
            "kumari": is_kumari,
            "outers": outers,
            "inners": inners,
        })

    if "420797415" in elems and "420797415" not in excluded_ids:
        e = elems["420797415"]
        ring = clean_ring([proj(p) for p in e.get("geometry", [])])
        if len(ring) >= 3:
            excluded_ids.add("420797415")
            exclude_polys.append(ring)
            compounds.append({
                "id": "420797415",
                "name": e.get("tags", {}).get("name", "Hanuman Dhoka Wing"),
                "h": 14.0,
                "plastered": e.get("tags", {}).get("building:colour") == "white",
                "kumari": False,
                "outers": [ring],
                "inners": [],
            })

    def get_poly(eid):
        e = elems.get(str(eid))
        if not e or not e.get("geometry"):
            return None
        excluded_ids.add(str(eid))
        ring = clean_ring([proj(p) for p in e["geometry"]])
        if len(ring) >= 3:
            exclude_polys.append(ring)
        return ring

    gaddi_poly = get_poly("247501389")
    taleju_poly = get_poly("1414600808")
    pavilion_poly = get_poly("907080047")
    kasthamandap_poly = get_poly("183558418")
    maju_dega_poly = get_poly("183562980")
    trailokya_poly = get_poly("1414593331")
    shiva_parvati_poly = get_poly("185882281")
    get_poly("196261745")

    # Market frontages (169429517, 906701780)
    market_buildings = []
    for eid, festive in [("169429517", True), ("906701780", False)]:
        poly = get_poly(eid)
        if poly:
            market_buildings.append({"id": eid, "festive": festive, "poly": poly})

    # Juddha Shamsher & Bhugol Park
    juddha_poly = get_poly("494375491")
    bhugol_e = elems.get("169429516")
    bhugol_poly = clean_ring([proj(p) for p in bhugol_e["geometry"]]) if bhugol_e and bhugol_e.get("geometry") else None

    akash_poly = get_poly("136526480")
    kageshwar_poly = get_poly("169429525")

    peoples_plaza_poly = None
    if os.path.exists(NEXP_PLAZA):
        with open(NEXP_PLAZA) as f:
            pp_e = json.load(f)
        if pp_e.get("geometry"):
            peoples_plaza_poly = clean_ring([proj(p) for p in pp_e["geometry"]])
            if len(peoples_plaza_poly) >= 3:
                exclude_polys.append(peoples_plaza_poly)

    sundhara_hiti_poly = None
    if "70954208" in ref_elems and ref_elems["70954208"].get("geometry"):
        sundhara_hiti_poly = clean_ring([proj(p) for p in ref_elems["70954208"]["geometry"]])

    kal_pos = proj({"lat": 27.704736, "lon": 85.307096})
    pratap_pos = proj({"lat": 27.7046, "lon": 85.3071})
    shree_gha_pos = shift_pt([237.14636, -555.63818])

    # Other temples/shrines in Durbar Square precinct
    pagodas = []
    for eid, e in elems.items():
        if eid in excluded_ids:
            continue
        tags = e.get("tags", {})
        btype = tags.get("building", "")
        if btype not in ("temple", "shrine", "religious"):
            continue
        geom = e.get("geometry", [])
        if not geom:
            continue
        ring = clean_ring([proj(p) for p in geom])
        if len(ring) < 3:
            continue
        c = centroid(ring)
        if not (-1050.0 <= c[0] <= -720.0 and 500.0 <= c[1] <= 740.0):
            continue
        excluded_ids.add(eid)
        exclude_polys.append(ring)
        pagodas.append({
            "id": eid,
            "name": tags.get("name", ""),
            "tiers": 1 if btype == "shrine" else 2,
            "poly": ring,
        })

    # Square mature trees
    square_trees = []
    for t in trees_raw:
        p = proj(t)
        square_trees.append({
            "x": p[0],
            "z": p[1],
            "r": float(t.get("crownRadius", 6.2)),
            "h": float(t.get("height", 10.0)),
        })

    # Outer Central Landmarks from basantapur-surroundings.json
    ranipokhari_pond = None
    rp_e = surr_elems.get("21565774")
    if rp_e and rp_e.get("points"):
        ranipokhari_pond = clean_ring([shift_pt(p) for p in rp_e["points"]])

    ghantaghar_pos = proj({"lat": 27.7074673, "lon": 85.3168427})
    gh_e = surr_elems.get("194744621")
    if gh_e and gh_e.get("points"):
        gh_pts = clean_ring([shift_pt(p) for p in gh_e["points"]])
        if gh_pts:
            ghantaghar_pos = centroid(gh_pts)
            exclude_polys.append(gh_pts)

    dharahara_pos = proj({"lat": 27.7006, "lon": 85.3118})
    if "11622074774" in ref_elems:
        dharahara_pos = proj(ref_elems["11622074774"])
    dharahara_skylight = None
    sk_e = surr_elems.get("1413193275")
    if sk_e and sk_e.get("points"):
        dharahara_skylight = clean_ring([shift_pt(p) for p in sk_e["points"]])
        exclude_polys.append(dharahara_skylight)

    tundikhel_polys = []
    for tid in ("81148059", "184884797"):
        te = ref_elems.get(tid)
        if te and te.get("geometry"):
            ring = clean_ring([proj(p) for p in te["geometry"]])
            if len(ring) >= 3:
                tundikhel_polys.append(ring)

    # Skybridges (bridge=yes, highway=footway in Jamal-Ratnapark-Sundhara)
    skybridges = []
    for eid, e in surr_elems.items():
        tags = e.get("tags", {})
        pts = e.get("points", [])
        if tags.get("bridge") == "yes" and tags.get("highway") == "footway" and len(pts) >= 2:
            xs = [p[0] for p in pts]
            zs = [p[1] for p in pts]
            if min(xs) > 500 and max(xs) < 1120 and max(abs(z) for z in zs) < 700:
                skybridges.append([shift_pt(p) for p in pts])

    out = {
        "center": proj({"lat": NEXP_LAT, "lon": NEXP_LON}),
        "exclude_polys": exclude_polys,
        "compounds": compounds,
        "gaddi_baithak": gaddi_poly,
        "taleju": taleju_poly,
        "octagonal_pavilion": pavilion_poly,
        "kal_bhairav": kal_pos,
        "pratap_malla_pillar": pratap_pos,
        "kasthamandap": kasthamandap_poly,
        "maju_dega": maju_dega_poly,
        "trailokya_mohan": trailokya_poly,
        "shiva_parvati": shiva_parvati_poly,
        "pagodas": pagodas,
        "market_buildings": market_buildings,
        "square_trees": square_trees,
        "shree_gha": shree_gha_pos,
        "juddha_shamsher": centroid(juddha_poly) if juddha_poly else None,
        "bhugol_park": centroid(bhugol_poly) if bhugol_poly else None,
        "ranipokhari": ranipokhari_pond,
        "ghantaghar": ghantaghar_pos,
        "dharahara": dharahara_pos,
        "dharahara_skylight": dharahara_skylight,
        "sundhara_hiti": sundhara_hiti_poly,
        "akash_bhairav": akash_poly,
        "kageshwar": kageshwar_poly,
        "peoples_plaza": peoples_plaza_poly,
        "tundikhel": tundikhel_polys,
        "skybridges": skybridges,
    }

    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w") as f:
        json.dump(out, f)

    # Ensure key heritage POIs are searchable in data/places.json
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
        if gaddi_poly: add_poi("Gaddi Baithak", centroid(gaddi_poly))
        if taleju_poly: add_poi("Taleju Temple", centroid(taleju_poly), "temple")
        if kasthamandap_poly: add_poi("Kasthamandap", centroid(kasthamandap_poly), "temple")
        if maju_dega_poly: add_poi("Maju Dega", centroid(maju_dega_poly), "temple")
        if trailokya_poly: add_poi("Trailokya Mohan Mandir", centroid(trailokya_poly), "temple")
        add_poi("Kal Bhairav", kal_pos, "temple")
        add_poi("Pratap Malla Pillar", pratap_pos)
        add_poi("Kumari Ghar", proj({"lat": 27.7041, "lon": 85.3069}))
        add_poi("Ghantaghar Clock Tower", ghantaghar_pos)
        add_poi("Dharahara Tower", dharahara_pos)
        add_poi("Shree Gha Vihar", shree_gha_pos, "temple")
        if akash_poly: add_poi("Akash Bhairav Temple", centroid(akash_poly), "temple")
        if kageshwar_poly: add_poi("Kageshwor Temple", centroid(kageshwar_poly), "temple")
        if peoples_plaza_poly: add_poi("People's Plaza", centroid(peoples_plaza_poly), "mall")
        if additions:
            places.extend(additions)
            pdata["places"] = places
            with open(PLACES_PATH, "w") as f:
                json.dump(pdata, f)
            print(f"Added {len(additions)} heritage POIs to places.json")

    print(
        f"Wrote {OUT_PATH}: {len(compounds)} compounds, {len(pagodas)} pagodas, "
        f"{len(market_buildings)} market fronts, {len(square_trees)} square trees, "
        f"{len(skybridges)} skybridges, {len(exclude_polys)} excluded footprints."
    )


if __name__ == "__main__":
    main()
