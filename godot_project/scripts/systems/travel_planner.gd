extends RefCounted
## 旅行规划器（路径与日程估算）
class_name TravelPlanner

const TRAVEL_ROUTE_NEIGHBOR_LIMIT := 8
const REGION_CONNECTIONS_PATH := "res://data/region_connections.json"
const BLOCKED_WATER_MESSAGE := "此处无桥可渡"
const CROSSING_POINT_KINDS := {
	"bridge": true,
	"ferry": true,
	"ford": true,
	"dock": true
}
const CROSSING_OVERRIDE_KINDS := {
	"bridge": true,
	"ferry": true,
	"ford": true
}
const WATER_TERRAIN_TOKENS := [
	"river", "lake", "water", "waterway", "canal", "ford", "tide", "weir", "marsh", "spring"
]

static var _connections_cache: Dictionary = {}
static var _connections_loaded := false

static func _load_connections() -> void:
	if _connections_loaded:
		return
	_connections_loaded = true
	var file := FileAccess.open(REGION_CONNECTIONS_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		_connections_cache = parsed

static func get_region_connections(region_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if region_id.is_empty():
		return result
	_load_connections()
	var raw: Variant = _connections_cache.get(region_id, [])
	if typeof(raw) != TYPE_ARRAY:
		return result
	for entry in raw:
		if typeof(entry) == TYPE_DICTIONARY:
			result.append(entry)
	return result

static func get_connection(source_id: String, target_id: String) -> Dictionary:
	if source_id.is_empty() or target_id.is_empty():
		return {}
	var secret_conn := {}
	for conn in get_region_connections(source_id):
		if str(conn.get("target", "")) != target_id:
			continue
		if str(conn.get("type", "")) == "secret":
			if secret_conn.is_empty():
				secret_conn = conn
			continue
		return conn
	return secret_conn

static func _terrain_has_water(terrain: String) -> bool:
	var lowered := terrain.to_lower()
	for token in WATER_TERRAIN_TOKENS:
		if lowered.contains(str(token)):
			return true
	return false

static func region_has_crossing(region_id: String) -> bool:
	if region_id.is_empty():
		return false
	for section in ["landmarks", "resources"]:
		for point in GameData.get_region_points(region_id, str(section)):
			if CROSSING_POINT_KINDS.has(str(point.get("kind", ""))):
				return true
	var region := GameData.get_region(region_id)
	if region.is_empty():
		return false
	var terrain := str(region.get("terrain", "")).to_lower()
	var region_type := str(region.get("type", "wild"))
	if _terrain_has_water(terrain):
		if region_type == "city":
			return terrain.contains("water") or terrain.contains("river")
		return true
	return false

static func connection_passability(source_id: String, target_id: String) -> Dictionary:
	var conn := get_connection(source_id, target_id)
	var conn_type := str(conn.get("type", "road")) if not conn.is_empty() else "road"
	if conn_type != "water":
		return {
			"type": conn_type,
			"passable": true,
			"crossing_kind": "",
			"blocked_reason": ""
		}
	var override_kind := str(conn.get("crossing", ""))
	if CROSSING_OVERRIDE_KINDS.has(override_kind):
		return {
			"type": conn_type,
			"passable": true,
			"crossing_kind": override_kind,
			"blocked_reason": ""
		}
	if override_kind == "none" or bool(conn.get("blocked", false)):
		return {
			"type": conn_type,
			"passable": false,
			"crossing_kind": "",
			"blocked_reason": str(conn.get("blocked_note", BLOCKED_WATER_MESSAGE))
		}
	if region_has_crossing(source_id):
		return {
			"type": conn_type,
			"passable": true,
			"crossing_kind": "bridge",
			"blocked_reason": ""
		}
	if region_has_crossing(target_id):
		return {
			"type": conn_type,
			"passable": true,
			"crossing_kind": "ferry",
			"blocked_reason": ""
		}
	return {
		"type": conn_type,
		"passable": false,
		"crossing_kind": "",
		"blocked_reason": BLOCKED_WATER_MESSAGE
	}

static func is_connection_passable(source_id: String, target_id: String) -> bool:
	return bool(connection_passability(source_id, target_id).get("passable", true))

static func route_blocked_water_reason(route: Array[String]) -> String:
	if route.size() < 2:
		return ""
	for index in range(route.size() - 1):
		var passability := connection_passability(route[index], route[index + 1])
		if not bool(passability.get("passable", true)):
			var reason := str(passability.get("blocked_reason", ""))
			return reason if not reason.is_empty() else BLOCKED_WATER_MESSAGE
	return ""

static func region_center_tile(region: Dictionary, fallback_tile: Vector2i) -> Vector2i:
	var center_data: Array = region.get("center", [])
	if center_data.size() >= 2:
		return Vector2i(int(center_data[0]), int(center_data[1]))
	var rect: Array = region.get("rect", [])
	if rect.size() >= 4:
		return Vector2i(int(rect[0]) + int(rect[2]) / 2, int(rect[1]) + int(rect[3]) / 2)
	return fallback_tile

static func region_center_distance(source: Dictionary, target: Dictionary, fallback_tile: Vector2i) -> float:
	var source_tile := region_center_tile(source, fallback_tile)
	var target_tile := region_center_tile(target, fallback_tile)
	return Vector2(float(source_tile.x), float(source_tile.y)).distance_to(Vector2(float(target_tile.x), float(target_tile.y)))

static func region_travel_edge_cost(source: Dictionary, target: Dictionary, fallback_tile: Vector2i) -> float:
	var source_id := str(source.get("id", ""))
	var target_id := str(target.get("id", ""))
	if not is_connection_passable(source_id, target_id):
		return INF
	var distance := region_center_distance(source, target, fallback_tile)
	var target_type := str(target.get("type", "wild"))
	var danger := float(target.get("danger", 1))
	var type_cost := 0.0
	match target_type:
		"city":
			type_cost = 0.0
		"town":
			type_cost = 0.7
		"sect":
			type_cost = 1.0
		_:
			type_cost = 1.8
	var connection_penalty := _connection_type_penalty(source_id, target_id)
	return distance + danger * 1.35 + type_cost + connection_penalty

static func _connection_type_penalty(source_id: String, target_id: String) -> float:
	if source_id.is_empty() or target_id.is_empty():
		return 0.0
	var conn := get_connection(source_id, target_id)
	if conn.is_empty():
		return 0.0
	match str(conn.get("type", "road")):
		"water":
			return 0.6
		"mountain":
			return 1.8
		"forest":
			return 0.9
		"secret":
			return 3.0
	return 0.0

static func find_region_route(source_id: String, target_id: String, fallback_tile: Vector2i) -> Array[String]:
	var route: Array[String] = []
	if source_id.is_empty() or target_id.is_empty():
		if not source_id.is_empty():
			route.append(source_id)
		if not target_id.is_empty() and target_id != source_id:
			route.append(target_id)
		return route
	if source_id == target_id:
		return [source_id]
	var open: Array[String] = [source_id]
	var costs: Dictionary = {}
	costs[source_id] = 0.0
	var came_from: Dictionary = {}
	var visited: Dictionary = {}
	while not open.is_empty():
		open.sort_custom(func(a: String, b: String) -> bool:
			return float(costs.get(a, INF)) < float(costs.get(b, INF))
		)
		var current_id := str(open.pop_front())
		if bool(visited.get(current_id, false)):
			continue
		visited[current_id] = true
		if current_id == target_id:
			break
		var current_region := GameData.get_region(current_id)
		for neighbor in GameData.get_neighbor_regions(current_id, TRAVEL_ROUTE_NEIGHBOR_LIMIT):
			if typeof(neighbor) != TYPE_DICTIONARY:
				continue
			var next_region: Dictionary = neighbor
			var next_id := str(next_region.get("id", ""))
			if next_id.is_empty() or bool(visited.get(next_id, false)):
				continue
			var edge_cost := region_travel_edge_cost(current_region, next_region, fallback_tile)
			if is_nan(edge_cost) or edge_cost == INF:
				continue
			var next_cost := float(costs.get(current_id, 0.0)) + edge_cost
			if not costs.has(next_id) or next_cost < float(costs.get(next_id, INF)):
				costs[next_id] = next_cost
				came_from[next_id] = current_id
				if not open.has(next_id):
					open.append(next_id)
	if not costs.has(target_id):
		return [source_id, target_id]
	var reversed: Array[String] = []
	var cursor := target_id
	var guard := 0
	while guard < 128:
		reversed.append(cursor)
		if cursor == source_id:
			break
		if not came_from.has(cursor):
			break
		cursor = str(came_from[cursor])
		guard += 1
	for index in range(reversed.size() - 1, -1, -1):
		route.append(reversed[index])
	return route

static func route_distance(route: Array[String], fallback_tile: Vector2i) -> float:
	if route.size() <= 1:
		return 0.0
	var distance := 0.0
	for index in range(route.size() - 1):
		distance += region_center_distance(GameData.get_region(route[index]), GameData.get_region(route[index + 1]), fallback_tile)
	return roundf(distance * 10.0) / 10.0

static func route_region_names(route: Array[String]) -> Array[String]:
	var names: Array[String] = []
	for region_id in route:
		var region := GameData.get_region(region_id)
		if region.is_empty():
			continue
		names.append(str(region.get("name", region_id)))
	return names

static func route_risk_label(risk_level: int) -> String:
	if risk_level >= 5:
		return "极险"
	if risk_level >= 4:
		return "险路"
	if risk_level >= 3:
		return "危险"
	if risk_level >= 2:
		return "谨慎"
	return "平稳"

static func route_risk_note(risk_level: int) -> String:
	if risk_level >= 5:
		return "天气和地势都不利，路上很可能遭遇伏击。"
	if risk_level >= 4:
		return "路段险峻，最好备足伤药。"
	if risk_level >= 3:
		return "沿途有盗匪和暗哨传闻。"
	if risk_level >= 2:
		return "官道可行，但仍需留心。"
	return "多为熟路，适合赶路。"
