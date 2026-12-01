class_name RoadRouter
## Fast valley-wide A* road router backed by Godot's native AStar2D and
## data/road_graph.json (contracted OSM intersection graph).

const GRAPH_PATH := "res://data/road_graph.json"

var _astar: AStar2D
var _loaded := false

func ensure_loaded() -> bool:
	if _loaded:
		return _astar != null
	_loaded = true
	var f := FileAccess.open(GRAPH_PATH, FileAccess.READ)
	if f == null:
		return false
	var d = JSON.parse_string(f.get_as_text())
	f.close()
	if not (d is Dictionary):
		return false
	var nodes: Array = d.get("nodes", [])
	var edges: Array = d.get("edges", [])
	_astar = AStar2D.new()
	_astar.reserve_space(nodes.size())
	for i in range(nodes.size()):
		var p: Array = nodes[i]
		_astar.add_point(i, Vector2(float(p[0]), float(p[1])))
	for u in range(edges.size()):
		for e in edges[u]:
			var v := int(e[0])
			if u < v:
				_astar.connect_points(u, v, true)
	return true

## Returns a PackedVector2Array of (x, z) waypoints along real OSM roads
## from `start` to `goal`, or an empty array if disconnected.
func find_route(start: Vector2, goal: Vector2) -> PackedVector2Array:
	if not ensure_loaded():
		return PackedVector2Array()
	var u := _astar.get_closest_point(start)
	var v := _astar.get_closest_point(goal)
	if u < 0 or v < 0:
		return PackedVector2Array()
	return _astar.get_point_path(u, v)
