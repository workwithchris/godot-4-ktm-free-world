#!/usr/bin/env python3
"""Import mapped waterways and land cover from nexperience's valley-osm.json."""
import argparse
import json
import math
from pathlib import Path
import struct
import zlib

ROOT = Path(__file__).resolve().parents[1]
SOURCE_LAT, SOURCE_LON = 27.70455, 85.30735
METRES_PER_DEGREE = 111320.0
MASK_SIZE = 2048
COVER = {
    "farmland": (240, 0, 0), "orchard": (180, 50, 0),
    "forest": (0, 255, 0), "scrub": (0, 155, 40),
    "grass": (0, 0, 185), "grassland": (0, 0, 210),
    "meadow": (0, 0, 210), "garden": (0, 0, 185),
    "park": (0, 0, 230), "pitch": (0, 0, 225),
    "recreation_ground": (0, 0, 215), "golf_course": (0, 0, 215),
    "village_green": (0, 0, 215), "water": (0, 0, 0),
}
WATER_WIDTH = {"river": 22.0, "stream": 5.0, "canal": 5.0}


def paint_polygon(rows, points, color, water=False):
    spans = {}
    for (ax, ay), (bx, by) in zip(points, points[1:] + points[:1]):
        if ay > by:
            ax, ay, bx, by = bx, by, ax, ay
        for y in range(max(0, math.ceil(ay - 0.5)), min(MASK_SIZE, math.ceil(by - 0.5))):
            x = ax + (bx - ax) * (y + 0.5 - ay) / (by - ay)
            spans.setdefault(y, []).append(x)
    for y, intersections in spans.items():
        edges = sorted(intersections)
        for left, right in zip(edges[::2], edges[1::2]):
            start = max(0, min(MASK_SIZE, math.ceil(left - 0.5)))
            end = max(0, min(MASK_SIZE, math.ceil(right - 0.5)))
            if water:
                rows[y][4 * start + 3:4 * end:4] = color * (end - start)
            else:
                rows[y][4 * start:4 * end] = (color + b"\0") * (end - start)


def png_chunk(kind, payload):
    return struct.pack(">I", len(payload)) + kind + payload + struct.pack(">I", zlib.crc32(kind + payload))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="nexperience public/data/valley-osm.json")
    args = parser.parse_args()
    source = json.loads(args.source.read_text())
    manifest = json.loads((ROOT / "data/manifest.json").read_text())
    terrain = json.loads((ROOT / "data/terrain.json").read_text())
    origin = manifest["center"]
    chunk_size = manifest["chunk_size"]
    lon_scale = METRES_PER_DEGREE * math.cos(math.radians(origin["lat"]))
    source_lon_scale = METRES_PER_DEGREE * math.cos(math.radians(SOURCE_LAT))

    def project(flat):
        return [
            (x * lon_scale / source_lon_scale + (SOURCE_LON - origin["lon"]) * lon_scale,
             z + (origin["lat"] - SOURCE_LAT) * METRES_PER_DEGREE)
            for x, z in zip(flat[::2], flat[1::2])
        ]

    def pixel(point):
        x, z = point
        return (
            (x - terrain["minx"]) * MASK_SIZE / (terrain["maxx"] - terrain["minx"]),
            (z - terrain["minz"]) * MASK_SIZE / (terrain["maxz"] - terrain["minz"]),
        )

    rows = [bytearray(MASK_SIZE * 4) for _ in range(MASK_SIZE)]
    # Paint broad coverage first and mapped water last so small parks survive.
    areas = sorted(source["areas"], key=lambda area: (area["kind"] == "water", -len(area["pts"])))
    for area in areas:
        color = COVER.get(area["kind"])
        if color is not None:
            paint_polygon(rows, [pixel(p) for p in project(area["pts"])], bytes(color))

    available_chunks = {path.stem for path in (ROOT / "data/chunks").glob("*.json")}
    chunks = {}
    for river in source["rivers"]:
        width = WATER_WIDTH.get(river["kind"])
        if width is None:
            continue
        points = project(river["pts"])
        for a, b in zip(points, points[1:]):
            if math.dist(a, b) < 0.1:
                continue
            x, z = ((a[i] + b[i]) * 0.5 for i in range(2))
            # Leave the authored Arya Ghat and its Bagmati embankments visible.
            if width == WATER_WIDTH["river"] and 3180 < x < 3480 and -200 < z < 350:
                continue
            cx, cz = math.floor(x / chunk_size), math.floor(z / chunk_size)
            key = f"{cx}_{cz}"
            if key not in available_chunks:
                continue
            length = math.dist(a, b)
            half = width * 0.5
            ux, uz = ((b[i] - a[i]) / length for i in range(2))
            # Match the terrain-following strip, including the overlap at joins.
            quad = [
                (px + ux * cap - uz * side, pz + uz * cap + ux * side)
                for (px, pz), cap, side in (
                    (a, -half, -half), (a, -half, half), (b, half, half), (b, half, -half)
                )
            ]
            paint_polygon(rows, [pixel(p) for p in quad], b"\xff", water=True)
            chunks.setdefault(key, []).append(
                [width, [[round(x, 2), round(z, 2)] for x, z in (a, b)]]
            )
    header = struct.pack(">IIBBBBB", MASK_SIZE, MASK_SIZE, 8, 6, 0, 0, 0)
    pixels = zlib.compress(b"".join(b"\0" + row for row in rows))
    (ROOT / "assets/textures/valley-land-cover.png").write_bytes(
        b"\x89PNG\r\n\x1a\n" + png_chunk(b"IHDR", header) + png_chunk(b"IDAT", pixels) + png_chunk(b"IEND", b"")
    )
    output = {"source": source["source"], "chunks": chunks}
    (ROOT / "data/valley-waterways.json").write_text(json.dumps(output, separators=(",", ":"), sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
