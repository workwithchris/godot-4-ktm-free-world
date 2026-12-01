#!/usr/bin/env python3
"""Builds a compact A* road routing graph (data/road_graph.json) from
data/chunks/*.json, contracting degree-2 mid-street vertices so the graph
only stores intersections/endpoints (~10x smaller & faster A*).
"""
import glob
import json
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHUNKS_DIR = os.path.join(ROOT, "data", "chunks")
OUT_PATH = os.path.join(ROOT, "data", "road_graph.json")
SNAP = 6.0


def main():
    node_map = {}
    nodes = []
    adj = {}

    def get_node(x, z):
        key = (round(x / SNAP), round(z / SNAP))
        idx = node_map.get(key)
        if idx is None:
            idx = len(nodes)
            node_map[key] = idx
            nodes.append([round(x, 1), round(z, 1)])
            adj[idx] = {}
        return idx

    for path in sorted(glob.glob(os.path.join(CHUNKS_DIR, "*.json"))):
        with open(path) as f:
            d = json.load(f)
        for item in d.get("roads", []):
            pts = item.get("p", [])
            for i in range(len(pts) - 1):
                ax, az = float(pts[i][0]), float(pts[i][1])
                bx, bz = float(pts[i + 1][0]), float(pts[i + 1][1])
                dist = math.hypot(bx - ax, bz - az)
                if dist < 0.5:
                    continue
                u = get_node(ax, az)
                v = get_node(bx, bz)
                if u == v:
                    continue
                w = round(dist, 1)
                if v not in adj[u] or w < adj[u][v]:
                    adj[u][v] = w
                if u not in adj[v] or w < adj[v][u]:
                    adj[v][u] = w

    # Contract degree-2 vertices into weighted intersection edges.
    removed = set()
    for u in range(len(nodes)):
        if u in removed or len(adj[u]) != 2:
            continue
        nbrs = list(adj[u].items())
        (a, wa), (b, wb) = nbrs[0], nbrs[1]
        if a == b:
            continue
        w = round(wa + wb, 1)
        del adj[a][u]
        del adj[b][u]
        if b not in adj[a] or w < adj[a][b]:
            adj[a][b] = w
        if a not in adj[b] or w < adj[b][a]:
            adj[b][a] = w
        del adj[u]
        removed.add(u)

    # Re-index surviving nodes densely.
    remap = {}
    compact_nodes = []
    for u in range(len(nodes)):
        if u not in removed and adj.get(u):
            remap[u] = len(compact_nodes)
            compact_nodes.append(nodes[u])

    compact_edges = [[] for _ in range(len(compact_nodes))]
    for u, new_u in remap.items():
        compact_edges[new_u] = [[remap[v], w] for v, w in adj[u].items() if v in remap]

    out = {"nodes": compact_nodes, "edges": compact_edges}
    with open(OUT_PATH, "w") as f:
        json.dump(out, f, separators=(",", ":"))
    size_mb = os.path.getsize(OUT_PATH) / 1e6
    print(f"Wrote {OUT_PATH}: {len(compact_nodes)} nodes ({size_mb:.2f} MB)")


if __name__ == "__main__":
    main()
