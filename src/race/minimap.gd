class_name RaceMinimap
extends Control

const PAD := 10.0
const MAP_SIZE := Vector2(200, 200)

var _player: Node3D
var _others: Array[Node3D] = []
var _track_points: PackedVector3Array = PackedVector3Array()
var _branch_paths: Array[PackedVector3Array] = []
var _start_line_pos := Vector3.ZERO
var _start_line_forward := Vector3(0, 0, 1)
var _track_half_width := 6.5
var _map_min := Vector2.ZERO
var _map_max := Vector2.ONE
var _configured := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = MAP_SIZE
	size = MAP_SIZE


func configure_track(
	points: PackedVector3Array,
	start_pos: Vector3,
	start_fwd: Vector3,
	track_width: float,
	branch_paths: Array[PackedVector3Array] = [],
) -> void:
	_track_points = points
	_branch_paths = branch_paths
	_start_line_pos = start_pos
	_start_line_forward = start_fwd.normalized() if start_fwd.length_squared() > 0.0001 else Vector3.FORWARD
	_track_half_width = track_width * 0.5
	_recalc_bounds()
	_configured = not _track_points.is_empty()
	queue_redraw()


func set_player(player: Node3D) -> void:
	_player = player
	queue_redraw()


func set_others(others: Array[Node3D]) -> void:
	_others = others
	queue_redraw()


func _process(_delta: float) -> void:
	if _configured:
		queue_redraw()


func _recalc_bounds() -> void:
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for p in _track_points:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)
	for branch in _branch_paths:
		for p in branch:
			min_x = minf(min_x, p.x)
			max_x = maxf(max_x, p.x)
			min_z = minf(min_z, p.z)
			max_z = maxf(max_z, p.z)
	var margin := _track_half_width + 5.0
	_map_min = Vector2(min_x - margin, min_z - margin)
	_map_max = Vector2(max_x + margin, max_z + margin)


func _world_xz_to_local(world: Vector3) -> Vector2:
	var xz := Vector2(world.x, world.z)
	var span := _map_max - _map_min
	if span.x <= 0.001 or span.y <= 0.001:
		return size * 0.5
	var norm := (xz - _map_min) / span
	var inner := size - Vector2(PAD, PAD) * 2.0
	return Vector2(PAD, PAD) + Vector2(norm.x, norm.y) * inner


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.14, 0.2, 0.92), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.7, 0.78, 0.88, 0.85), false, 2.0)

	if not _configured or _track_points.is_empty():
		return

	var inner := size - Vector2(PAD, PAD) * 2.0
	if inner.x <= 4.0 or inner.y <= 4.0:
		return

	var map_pts := PackedVector2Array()
	for p in _track_points:
		map_pts.append(_world_xz_to_local(p))
	if map_pts.size() >= 2:
		draw_polyline(map_pts, Color(0.72, 0.62, 0.45, 0.65), 11.0, false)
		draw_polyline(map_pts, Color(0.45, 0.38, 0.3, 1.0), 4.0, true)

	for branch in _branch_paths:
		if branch.size() < 2:
			continue
		var branch_pts := PackedVector2Array()
		for p in branch:
			branch_pts.append(_world_xz_to_local(p))
		draw_polyline(branch_pts, Color(0.35, 0.55, 0.95, 0.55), 7.0, false)
		draw_polyline(branch_pts, Color(0.25, 0.4, 0.8, 0.95), 2.0, true)

	_draw_start_finish_lines()

	for other in _others:
		if other == null or not is_instance_valid(other):
			continue
		var col := Color(0.65, 0.82, 1.0, 0.95)
		if other.has_meta("minimap_color"):
			var stored: Variant = other.get_meta("minimap_color")
			if stored is Color:
				col = stored as Color
		_draw_boat_icon(other, col, 8.0)

	if _player != null and is_instance_valid(_player):
		_draw_boat_icon(_player, Color(1.0, 0.35, 0.28, 0.95), 11.0)


func _draw_start_finish_lines() -> void:
	var side := Vector3(-_start_line_forward.z, 0.0, _start_line_forward.x)
	if side.length_squared() > 0.0001:
		side = side.normalized()
	else:
		side = Vector3.RIGHT

	var left := _start_line_pos + side * _track_half_width
	var right := _start_line_pos - side * _track_half_width
	var p0 := _world_xz_to_local(left)
	var p1 := _world_xz_to_local(right)
	var mid := _world_xz_to_local(_start_line_pos)

	draw_line(p0, mid, Color(0.25, 0.9, 0.4, 1.0), 4.0)
	draw_line(mid, p1, Color(0.95, 0.82, 0.15, 1.0), 4.0)


func _draw_boat_icon(boat: Node3D, color: Color, length: float) -> void:
	var center := _world_xz_to_local(boat.global_position)
	var forward := -boat.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var angle := atan2(forward.x, forward.z)
	var tip := Vector2(0, -length).rotated(angle) + center
	var left := Vector2(-length * 0.72, length * 0.82).rotated(angle) + center
	var right := Vector2(length * 0.72, length * 0.82).rotated(angle) + center
	var tri := PackedVector2Array([tip, left, right])
	draw_colored_polygon(tri, color)
	draw_polyline(tri, Color(1.0, 1.0, 1.0, 0.9), 1.5, true)
	if length >= 10.0:
		draw_circle(center, 4.0, Color(1.0, 1.0, 1.0, 0.95))