class_name CourseCanvas
extends Control

signal point_selected(index: int)
signal point_moved(index: int, position: Vector3)
signal surface_pad_created(kind: int, center: Vector2, half_extents: Vector2)
signal surface_pad_selected(index: int)
signal surface_pad_move_started
signal checkpoint_created(center: Vector2, half_width: float, angle: float, deck_y: float)
signal checkpoint_selected(index: int)
signal checkpoint_move_started
signal checkpoint_delete_requested

const GRID_STEP := 2.0
const POINT_RADIUS := 7.0
## player_boat.gd の floor_max_angle と同じ。これを超える上りは床として登れない。
const MAX_CLIMB_ANGLE := deg_to_rad(66.0)

var main_points: PackedVector3Array = PackedVector3Array()
var main_widths: PackedFloat32Array = PackedFloat32Array()
var branch_points: Array[PackedVector3Array] = []
var branch_widths: Array[PackedFloat32Array] = []
var default_track_width: float = 32.0
var closed_loop: bool = true
var lap_count: int = 3
var edit_branch: int = -1
var show_road_width: bool = true
var jump_after_vertex: PackedInt32Array = PackedInt32Array()
var boost_after_vertex: PackedInt32Array = PackedInt32Array()
## -1 = 頂点編集, 0 = 加速床, 1 = ジャンプ台
var place_kind: int = -1
var surface_pads: Array[CourseSurfacePad] = []
var selected_pad: int = -1
var checkpoints: Array[CourseCheckpoint] = []
var selected_checkpoint: int = -1
var placing_checkpoint: bool = false
var checkpoint_order: int = 1

var _selected: int = -1
var _dragging: bool = false
var _pad_dragging: bool = false
var _moving_pad: bool = false
var _rotating_pad: bool = false
var _pad_move_undo: bool = false
var _pad_grab := Vector2.ZERO
var _pad_anchor := Vector2.ZERO
var _pad_cursor := Vector2.ZERO
var _cp_dragging: bool = false
var _moving_checkpoint: bool = false
var _rotating_checkpoint: bool = false
var _cp_end_sign: int = 0
var _cp_move_undo: bool = false
var _cp_grab := Vector2.ZERO
var _view_min := Vector2(-60, -70)
var _view_max := Vector2(60, 30)
var _pan := Vector2.ZERO
var _panning: bool = false
var _zoom := 1.0
var _focus_tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	resized.connect(func() -> void: queue_redraw())


func set_edit_target(branch_index: int) -> void:
	edit_branch = branch_index
	clear_interaction_state()


func clear_interaction_state() -> void:
	_selected = -1
	_dragging = false


func set_view_from_points(points: PackedVector3Array) -> void:
	if points.is_empty():
		return
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for p in points:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)
	var margin := 18.0
	_view_min = Vector2(min_x - margin, min_z - margin)
	_view_max = Vector2(max_x + margin, max_z + margin)
	_pan = Vector2.ZERO
	queue_redraw()


func active_points() -> PackedVector3Array:
	if edit_branch < 0 or edit_branch >= branch_points.size():
		return main_points
	return branch_points[edit_branch]


func active_widths() -> PackedFloat32Array:
	if edit_branch < 0 or edit_branch >= branch_widths.size():
		return main_widths
	return branch_widths[edit_branch]


func _active_mutable() -> PackedVector3Array:
	return active_points()


func _set_active_points(pts: PackedVector3Array) -> void:
	if edit_branch < 0:
		main_points = pts
	else:
		branch_points[edit_branch] = pts


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = false
			_moving_pad = false
			_rotating_pad = false
			_end_checkpoint_gesture()
		if not mb.pressed and mb.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = minf(_zoom * 1.1, 4.0)
			queue_redraw()
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = maxf(_zoom / 1.1, 0.35)
			queue_redraw()
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = mb.pressed
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _pick_checkpoint_handle(mb.position):
					_rotating_checkpoint = true
					_moving_checkpoint = false
					_cp_end_sign = 0
					_cp_move_undo = false
					queue_redraw()
					accept_event()
					return
				var picked_end := _pick_checkpoint_end(mb.position)
				if picked_end.x >= 0:
					_select_checkpoint(picked_end.x)
					_cp_end_sign = picked_end.y
					_rotating_checkpoint = false
					_moving_checkpoint = false
					_cp_move_undo = false
					queue_redraw()
					accept_event()
					return
				if placing_checkpoint:
					_cp_dragging = true
					_pad_anchor = _screen_to_world(mb.position)
					_pad_cursor = _pad_anchor
					queue_redraw()
					accept_event()
					return
				if _pick_rotate_handle(mb.position):
					_rotating_pad = true
					_moving_pad = false
					_pad_move_undo = false
					queue_redraw()
					accept_event()
					return
				var picked_cp := _pick_checkpoint(mb.position)
				if picked_cp >= 0:
					_select_checkpoint(picked_cp)
					_moving_checkpoint = true
					_rotating_checkpoint = false
					_cp_end_sign = 0
					_cp_move_undo = false
					_cp_grab = _screen_to_world(mb.position) - checkpoints[picked_cp].center
					queue_redraw()
					accept_event()
					return
				var picked_pad := _pick_pad(mb.position)
				if picked_pad >= 0:
					selected_pad = picked_pad
					selected_checkpoint = -1
					checkpoint_selected.emit(-1)
					surface_pad_selected.emit(picked_pad)
					_selected = -1
					point_selected.emit(-1)
					_moving_pad = true
					_pad_move_undo = false
					var grabbed := surface_pads[picked_pad]
					_pad_grab = _screen_to_world(mb.position) - grabbed.center
					queue_redraw()
					accept_event()
					return
				if place_kind >= 0:
					_pad_dragging = true
					_pad_anchor = _screen_to_world(mb.position)
					_pad_cursor = _pad_anchor
					queue_redraw()
					accept_event()
					return
				var idx := _pick_point(mb.position)
				_selected = idx
				selected_pad = -1
				selected_checkpoint = -1
				point_selected.emit(_selected)
				checkpoint_selected.emit(-1)
				surface_pad_selected.emit(-1)
				_dragging = idx >= 0
				queue_redraw()
				accept_event()
			elif _cp_dragging:
				_cp_dragging = false
				_finish_checkpoint_drag()
				accept_event()
			elif _moving_checkpoint or _rotating_checkpoint or _cp_end_sign != 0:
				_end_checkpoint_gesture()
				accept_event()
			elif _rotating_pad or _moving_pad:
				var moved_pad := selected_pad
				_rotating_pad = false
				_moving_pad = false
				_pad_move_undo = false
				if moved_pad >= 0:
					surface_pad_selected.emit(moved_pad)
				accept_event()
			elif _pad_dragging:
				_pad_dragging = false
				_finish_pad_drag()
				accept_event()
			elif _dragging and _selected >= 0:
				_dragging = false
				accept_event()
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_DELETE and selected_checkpoint >= 0:
			checkpoint_delete_requested.emit()
			accept_event()
			return
	if event is InputEventMouseMotion and _panning:
		_pan += event.relative
		queue_redraw()
		accept_event()
		return
	if event is InputEventMouseMotion and _cp_dragging:
		_pad_cursor = _screen_to_world(event.position)
		queue_redraw()
		accept_event()
		return
	if event is InputEventMouseMotion and _rotating_checkpoint and selected_checkpoint >= 0 and selected_checkpoint < checkpoints.size():
		var turning := checkpoints[selected_checkpoint]
		if turning != null:
			_mark_checkpoint_edit()
			var to := _screen_to_world(event.position) - turning.center
			if to.length_squared() > 0.05:
				turning.angle = atan2(to.x, to.y)
			queue_redraw()
			accept_event()
			return
	if event is InputEventMouseMotion and _cp_end_sign != 0 and selected_checkpoint >= 0 and selected_checkpoint < checkpoints.size():
		var resized := checkpoints[selected_checkpoint]
		if resized != null:
			_mark_checkpoint_edit()
			_drag_checkpoint_end(resized, _cp_end_sign, _screen_to_world(event.position))
			queue_redraw()
			accept_event()
			return
	if event is InputEventMouseMotion and _moving_checkpoint and selected_checkpoint >= 0 and selected_checkpoint < checkpoints.size():
		var gate := checkpoints[selected_checkpoint]
		if gate != null:
			_mark_checkpoint_edit()
			gate.center = _screen_to_world(event.position) - _cp_grab
			var road := nearest_road(gate.center)
			if bool(road["ok"]) and not is_inf(float(road["y"])):
				var decks := decks_at(gate.center)
				var kept := false
				for y in decks:
					if absf(float(y) - gate.deck_y) <= CourseBuilder.DECK_GAP:
						gate.deck_y = float(y)
						kept = true
						break
				if not kept and not decks.is_empty():
					gate.deck_y = float(decks[0])
			queue_redraw()
			accept_event()
			return
	if event is InputEventMouseMotion and _rotating_pad and selected_pad >= 0 and selected_pad < surface_pads.size():
		var spinning := surface_pads[selected_pad]
		if spinning != null:
			if not _pad_move_undo:
				surface_pad_move_started.emit()
				_pad_move_undo = true
			var to := _screen_to_world(event.position) - spinning.center
			if to.length_squared() > 0.05:
				spinning.angle = atan2(to.x, to.y)
			queue_redraw()
			accept_event()
	if event is InputEventMouseMotion and _moving_pad and selected_pad >= 0 and selected_pad < surface_pads.size():
		var pad := surface_pads[selected_pad]
		if pad != null:
			if not _pad_move_undo:
				surface_pad_move_started.emit()
				_pad_move_undo = true
			pad.center = _screen_to_world(event.position) - _pad_grab
			bind_pad_deck(pad, true)
			queue_redraw()
			accept_event()
	if event is InputEventMouseMotion and _pad_dragging:
		_pad_cursor = _screen_to_world(event.position)
		queue_redraw()
		accept_event()
	if event is InputEventMouseMotion and _dragging and _selected >= 0:
		var world := _screen_to_world(event.position)
		var pts := _active_mutable()
		if _selected < pts.size():
			var p := pts[_selected]
			p.x = world.x
			p.z = world.y
			pts[_selected] = p
			_set_active_points(pts)
			point_moved.emit(_selected, p)
			queue_redraw()
			accept_event()


func _world_to_screen(world_xz: Vector2) -> Vector2:
	var span := _view_max - _view_min
	if span.x <= 0.001 or span.y <= 0.001:
		return size * 0.5
	var norm := (world_xz - _view_min) / span
	var inner := size - Vector2(24, 24)
	var base := Vector2(12, 12) + Vector2(norm.x, norm.y) * inner
	var center := size * 0.5
	return (base - center) * _zoom + center + _pan


func select_and_focus(index: int) -> void:
	var pts := active_points()
	if index < 0 or index >= pts.size():
		return
	_selected = index
	selected_pad = -1
	_dragging = false
	point_selected.emit(index)
	var p := pts[index]
	focus_world_xz(Vector2(p.x, p.z))
	queue_redraw()


func focus_world_xz(world_xz: Vector2) -> void:
	if size.x < 8.0 or size.y < 8.0:
		call_deferred("focus_world_xz", world_xz)
		return
	var target := _pan_to_center(world_xz)
	if _focus_tween != null and _focus_tween.is_valid():
		_focus_tween.kill()
	_focus_tween = create_tween()
	_focus_tween.tween_method(_apply_pan, _pan, target, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _apply_pan(value: Vector2) -> void:
	_pan = value
	queue_redraw()


func _pan_to_center(world_xz: Vector2) -> Vector2:
	var span := _view_max - _view_min
	if span.x <= 0.001 or span.y <= 0.001:
		return _pan
	var norm := (world_xz - _view_min) / span
	var inner := size - Vector2(24, 24)
	var base := Vector2(12, 12) + Vector2(norm.x, norm.y) * inner
	var center := size * 0.5
	return (center - base) * _zoom


func _screen_to_world(screen: Vector2) -> Vector2:
	var center := size * 0.5
	var base := (screen - center - _pan) / _zoom + center
	var inner := size - Vector2(24, 24)
	var norm := (base - Vector2(12, 12)) / inner
	var span := _view_max - _view_min
	return _view_min + Vector2(norm.x, norm.y) * span


func _pick_point(screen: Vector2) -> int:
	var pts := active_points()
	var best := -1
	var best_d := POINT_RADIUS * POINT_RADIUS * 2.5
	for i in pts.size():
		var p := pts[i]
		var s := _world_to_screen(Vector2(p.x, p.z))
		var d := s.distance_squared_to(screen)
		if d < best_d:
			best_d = d
			best = i
	return best


func _finish_pad_drag() -> void:
	if place_kind < 0:
		return
	var half := (_pad_cursor - _pad_anchor).abs() * 0.5
	if half.x < 1.0 or half.y < 1.0:
		queue_redraw()
		return
	var center := (_pad_anchor + _pad_cursor) * 0.5
	surface_pad_created.emit(place_kind, center, half)


func nearest_road(world: Vector2) -> Dictionary:
	var best := {"dist": INF, "ok": false, "fx": 0.0, "fz": 1.0, "y": 0.0}
	_scan_nearest_road(main_points, main_widths, closed_loop, world, best)
	for bi in branch_points.size():
		var widths: PackedFloat32Array = (
			branch_widths[bi] if bi < branch_widths.size() else PackedFloat32Array()
		)
		_scan_nearest_road(branch_points[bi], widths, false, world, best)
	return best


func _scan_nearest_road(
	points: PackedVector3Array,
	widths: PackedFloat32Array,
	closed: bool,
	world: Vector2,
	best: Dictionary,
) -> void:
	var count := points.size()
	if count < 2:
		return
	var seg_count := count if closed else count - 1
	for i in seg_count:
		var a := points[i]
		var b := points[(i + 1) % count]
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)
		var ab := b2 - a2
		var len2 := ab.length_squared()
		if len2 <= 0.0001:
			continue
		var t := clampf((world - a2).dot(ab) / len2, 0.0, 1.0)
		var dist := a2.lerp(b2, t).distance_to(world)
		var half := lerpf(_width_at(i, widths), _width_at((i + 1) % count, widths), t) * 0.5
		if dist > half + 1.5 or dist >= float(best["dist"]):
			continue
		best["dist"] = dist
		best["ok"] = true
		var dir := ab.normalized()
		best["fx"] = dir.x
		best["fz"] = dir.y
		best["y"] = lerpf(a.y, b.y, t)


func _finish_checkpoint_drag() -> void:
	var preview := _checkpoint_drag_preview()
	if preview.is_empty():
		queue_redraw()
		return
	checkpoint_created.emit(
		Vector2(float(preview["cx"]), float(preview["cz"])),
		float(preview["half"]),
		float(preview["angle"]),
		float(preview["deck_y"]),
	)


func _checkpoint_drag_preview() -> Dictionary:
	var drag := _pad_cursor - _pad_anchor
	if drag.length() < 2.0:
		return {}
	var center := (_pad_anchor + _pad_cursor) * 0.5
	var road := nearest_road(center)
	var fwd := Vector2(-drag.y, drag.x)
	var deck_y := 0.0
	if bool(road["ok"]):
		fwd = Vector2(float(road["fx"]), float(road["fz"]))
		deck_y = float(road["y"])
	if fwd.length_squared() < 0.0001:
		fwd = Vector2(0, 1)
	fwd = fwd.normalized()
	var side := Vector2(fwd.y, -fwd.x)
	var half := absf(drag.dot(side)) * 0.5
	if half < 1.0:
		half = maxf(drag.length() * 0.5, 2.0)
	if not bool(road["ok"]):
		var decks := decks_at(center)
		if not decks.is_empty():
			deck_y = decks[0]
	return {
		"cx": center.x,
		"cz": center.y,
		"half": half,
		"angle": atan2(fwd.x, fwd.y),
		"deck_y": deck_y,
	}


func _select_checkpoint(index: int) -> void:
	selected_checkpoint = index
	selected_pad = -1
	_selected = -1
	point_selected.emit(-1)
	surface_pad_selected.emit(-1)
	checkpoint_selected.emit(index)


func _mark_checkpoint_edit() -> void:
	if _cp_move_undo:
		return
	checkpoint_move_started.emit()
	_cp_move_undo = true


func _end_checkpoint_gesture() -> void:
	var changed := _moving_checkpoint or _rotating_checkpoint or _cp_end_sign != 0
	var index := selected_checkpoint
	_moving_checkpoint = false
	_rotating_checkpoint = false
	_cp_end_sign = 0
	_cp_move_undo = false
	if changed and index >= 0:
		checkpoint_selected.emit(index)


func _checkpoint_handle_world(gate: CourseCheckpoint) -> Vector2:
	return gate.center + gate.forward() * 6.0


func _pick_checkpoint_handle(screen: Vector2) -> bool:
	if selected_checkpoint < 0 or selected_checkpoint >= checkpoints.size():
		return false
	var gate := checkpoints[selected_checkpoint]
	if gate == null:
		return false
	var handle := _world_to_screen(_checkpoint_handle_world(gate))
	return handle.distance_squared_to(screen) <= 14.0 * 14.0


func _pick_checkpoint_end(screen: Vector2) -> Vector2i:
	for i in range(checkpoints.size() - 1, -1, -1):
		var gate := checkpoints[i]
		if gate == null:
			continue
		var signs: Array[int] = [1, -1]
		for sign in signs:
			var end := _world_to_screen(gate.center + gate.side() * gate.half_width * float(sign))
			if end.distance_squared_to(screen) <= 14.0 * 14.0:
				return Vector2i(i, sign)
	return Vector2i(-1, 0)


func _drag_checkpoint_end(gate: CourseCheckpoint, sign: int, world: Vector2) -> void:
	var pivot := gate.center - gate.side() * gate.half_width * float(sign)
	var delta := world - pivot
	if delta.length() < 1.0:
		return
	var new_side := delta.normalized() * float(sign)
	var old_fwd := gate.forward()
	var fwd_a := Vector2(-new_side.y, new_side.x)
	var fwd := fwd_a if fwd_a.dot(old_fwd) >= (-fwd_a).dot(old_fwd) else -fwd_a
	gate.angle = atan2(fwd.x, fwd.y)
	gate.half_width = maxf(delta.length() * 0.5, 1.0)
	gate.center = (pivot + world) * 0.5


func _pick_checkpoint(screen: Vector2) -> int:
	var world := _screen_to_world(screen)
	for i in range(checkpoints.size() - 1, -1, -1):
		var gate := checkpoints[i]
		if gate == null:
			continue
		var delta := world - gate.center
		if absf(delta.dot(gate.side())) <= gate.half_width + 2.0 and absf(delta.dot(gate.forward())) <= 2.4:
			return i
	return -1


func _draw_checkpoints() -> void:
	for i in checkpoints.size():
		var gate := checkpoints[i]
		if gate == null:
			continue
		_draw_gate_line(gate.center, gate.half_width, gate.angle, gate.order, i == selected_checkpoint)
	if _cp_dragging and placing_checkpoint:
		var preview := _checkpoint_drag_preview()
		if not preview.is_empty():
			_draw_gate_line(
				Vector2(float(preview["cx"]), float(preview["cz"])),
				float(preview["half"]),
				float(preview["angle"]),
				checkpoint_order,
				true,
			)


func _draw_gate_line(center: Vector2, half: float, angle: float, order: int, selected: bool) -> void:
	var fwd := Vector2(sin(angle), cos(angle))
	var side := Vector2(fwd.y, -fwd.x)
	var col := Color(0.45, 1.0, 0.62) if selected else Color(0.95, 0.86, 0.25)
	var a := _world_to_screen(center - side * half)
	var b := _world_to_screen(center + side * half)
	draw_line(a, b, col, 4.0 if selected else 3.0)
	var mid := _world_to_screen(center)
	var tip := _world_to_screen(center + fwd * 6.0)
	draw_line(mid, tip, col, 2.0)
	draw_string(ThemeDB.fallback_font, mid + Vector2(8, -6), str(order), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
	if not selected:
		return
	draw_circle(_world_to_screen(center - side * half), 6.0, Color(0.55, 0.9, 1.0, 1.0))
	draw_circle(_world_to_screen(center + side * half), 6.0, Color(0.55, 0.9, 1.0, 1.0))
	var handle := _world_to_screen(center + fwd * 6.0)
	draw_circle(handle, 7.0, Color(0.55, 0.9, 1.0, 1.0))


func _pick_pad(screen: Vector2) -> int:
	for i in range(surface_pads.size() - 1, -1, -1):
		var pad := surface_pads[i]
		if pad == null:
			continue
		var world := _screen_to_world(screen)
		if pad.contains_xz(world):
			return i
	return -1


func _rotate_handle_world(pad: CourseSurfacePad) -> Vector2:
	return pad.world_on_plane(Vector2(0.0, pad.half_extents.y + 3.0))


func _pick_rotate_handle(screen: Vector2) -> bool:
	if selected_pad < 0 or selected_pad >= surface_pads.size():
		return false
	var pad := surface_pads[selected_pad]
	if pad == null:
		return false
	var handle := _world_to_screen(_rotate_handle_world(pad))
	return handle.distance_squared_to(screen) <= 14.0 * 14.0


func _draw_surface_pads() -> void:
	for i in surface_pads.size():
		var pad := surface_pads[i]
		if pad == null:
			continue
		var state := _deck_draw_state(pad.center, pad.deck_y)
		_draw_pad_rect(
			pad.center,
			pad.half_extents,
			pad.angle,
			pad.kind,
			i == selected_pad,
			i == selected_pad,
			state["y"],
			state["crossing"],
		)
	if _pad_dragging and place_kind >= 0:
		var center := (_pad_anchor + _pad_cursor) * 0.5
		var half := (_pad_cursor - _pad_anchor).abs() * 0.5
		var state := _deck_draw_state(center, INF)
		_draw_pad_rect(center, half, 0.0, place_kind, true, false, state["y"], state["crossing"])


func _draw_pad_rect(
	center: Vector2,
	half: Vector2,
	angle: float,
	kind: int,
	selected: bool,
	show_handle: bool,
	deck_y: float,
	crossing: bool,
) -> void:
	var fwd := Vector2(sin(angle), cos(angle))
	var side := Vector2(fwd.y, -fwd.x)
	var corner := func(sx: float, sz: float) -> Vector2:
		return _world_to_screen(center + side * half.x * sx + fwd * half.y * sz)
	var back_left: Vector2 = corner.call(-1.0, -1.0)
	var back_right: Vector2 = corner.call(1.0, -1.0)
	var front_right: Vector2 = corner.call(1.0, 1.0)
	var front_left: Vector2 = corner.call(-1.0, 1.0)
	var fill := Color(1.0, 0.45, 0.08, 0.38) if kind == 0 else Color(0.95, 0.16, 0.22, 0.48)
	if selected:
		fill.a = minf(fill.a + 0.2, 0.75)
	draw_colored_polygon(PackedVector2Array([back_left, back_right, front_right, front_left]), fill)
	var col := Color(1.0, 0.72, 0.2, 0.95) if kind == 0 else Color(1.0, 0.35, 0.32, 0.98)
	if selected:
		col = col.lightened(0.2)
	draw_line(back_left, back_right, col, 3.0)
	draw_line(back_right, front_right, col, 3.0)
	draw_line(front_right, front_left, col, 3.0)
	draw_line(front_left, back_left, col, 3.0)
	var front_mid := front_left.lerp(front_right, 0.5)
	draw_line(back_left.lerp(back_right, 0.5), front_mid, Color(1.0, 0.92, 0.35, 0.95), 2.0)
	if kind == 1:
		draw_line(back_left.lerp(front_left, 0.33), back_right.lerp(front_right, 0.33), Color(1.0, 0.9, 0.25, 0.9), 2.0)
		draw_line(back_left.lerp(front_left, 0.66), back_right.lerp(front_right, 0.66), Color(1.0, 0.9, 0.25, 0.9), 2.0)
	if show_handle:
		var handle := _world_to_screen(center + fwd * (half.y + 3.0))
		draw_line(front_mid, handle, Color(0.7, 0.95, 1.0, 0.95), 2.0)
		draw_circle(handle, 7.0, Color(0.55, 0.9, 1.0, 1.0))
	var font := ThemeDB.fallback_font
	var label := "加速" if kind == 0 else "ジャンプ"
	if not is_inf(deck_y):
		label += "  Y%.0f" % deck_y
	var mid := (back_left + front_right) * 0.5
	draw_string(font, mid + Vector2(-36, -6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.96, 0.78))
	if crossing:
		draw_string(
			font,
			mid + Vector2(-36, 12),
			"交差：もう一方の道あり",
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			13,
			Color(1.0, 0.72, 0.42),
		)


func _width_at(index: int, widths: PackedFloat32Array) -> float:
	if index >= 0 and index < widths.size():
		return widths[index]
	return default_track_width


func decks_at(world: Vector2) -> Array[float]:
	var hits: Array[Dictionary] = []
	_collect_road_hits(main_points, main_widths, closed_loop, world, hits)
	for bi in branch_points.size():
		var widths: PackedFloat32Array = (
			branch_widths[bi] if bi < branch_widths.size() else PackedFloat32Array()
		)
		_collect_road_hits(branch_points[bi], widths, false, world, hits)
	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist"]) < float(b["dist"]))
	var decks: Array[float] = []
	for hit in hits:
		var y := float(hit["y"])
		var merged := false
		for existing in decks:
			if absf(existing - y) <= CourseBuilder.DECK_GAP:
				merged = true
				break
		if not merged:
			decks.append(y)
	return decks


func bind_pad_deck(pad: CourseSurfacePad, keep_current: bool) -> void:
	if pad == null:
		return
	var decks := decks_at(pad.center)
	if decks.is_empty():
		return
	if keep_current and not is_inf(pad.deck_y):
		for y in decks:
			if absf(y - pad.deck_y) <= CourseBuilder.DECK_GAP:
				pad.deck_y = y
				return
	pad.deck_y = decks[0]


func alternate_deck_y(pad: CourseSurfacePad) -> float:
	if pad == null:
		return INF
	var decks := decks_at(pad.center)
	var shown := pad.deck_y
	if is_inf(shown):
		if decks.is_empty():
			return INF
		shown = decks[0]
	for y in decks:
		if absf(y - shown) > CourseBuilder.DECK_GAP:
			return y
	return INF


func _deck_draw_state(center: Vector2, deck_y: float) -> Dictionary:
	var decks := decks_at(center)
	var shown := deck_y
	if is_inf(shown):
		shown = decks[0] if not decks.is_empty() else INF
	var crossing := false
	if not is_inf(shown):
		for y in decks:
			if absf(y - shown) > CourseBuilder.DECK_GAP:
				crossing = true
				break
	return {"y": shown, "crossing": crossing}


func _collect_road_hits(
	points: PackedVector3Array,
	widths: PackedFloat32Array,
	closed: bool,
	world: Vector2,
	hits: Array[Dictionary],
) -> void:
	var count := points.size()
	if count < 2:
		return
	var seg_count := count if closed else count - 1
	for i in seg_count:
		var a := points[i]
		var b := points[(i + 1) % count]
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)
		var ab := b2 - a2
		var len2 := ab.length_squared()
		var t := 0.0
		if len2 > 0.0001:
			t = clampf((world - a2).dot(ab) / len2, 0.0, 1.0)
		var dist := a2.lerp(b2, t).distance_to(world)
		var half := lerpf(_width_at(i, widths), _width_at((i + 1) % count, widths), t) * 0.5
		if dist > half + 1.5:
			continue
		hits.append({"y": lerpf(a.y, b.y, t), "dist": dist})


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.09, 0.11, 0.14))
	_draw_grid()
	if show_road_width:
		_draw_corridor(main_points, main_widths, Color(0.85, 0.72, 0.42, 0.35))
		for bi in branch_points.size():
			var widths: PackedFloat32Array = (
				branch_widths[bi] if bi < branch_widths.size() else PackedFloat32Array()
			)
			var col := Color(0.35, 0.55, 0.92, 0.35) if bi % 2 == 0 else Color(0.55, 0.4, 0.9, 0.35)
			_draw_corridor(branch_points[bi], widths, col)
	_draw_polyline(main_points, closed_loop, Color(0.85, 0.72, 0.42))
	_draw_steep_spans(main_points, closed_loop)
	_draw_start_finish()
	_draw_main_gimmicks()
	_draw_surface_pads()
	_draw_checkpoints()
	for bi in branch_points.size():
		var col := Color(0.35, 0.55, 0.92) if bi % 2 == 0 else Color(0.55, 0.4, 0.9)
		_draw_polyline(branch_points[bi], false, col)
		_draw_steep_spans(branch_points[bi], false)
	var active := active_points()
	_draw_handles(active, _selected, edit_branch < 0)
	_draw_height_labels(main_points)
	for bi in branch_points.size():
		_draw_height_labels(branch_points[bi])
	if edit_branch >= 0:
		_draw_inactive_main_handles()


func _draw_start_finish() -> void:
	var font := ThemeDB.fallback_font
	draw_string(
		font,
		Vector2(12, 22),
		"周回 %d" % lap_count,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		16,
		Color(0.92, 0.94, 0.96),
	)
	if main_points.is_empty():
		draw_string(
			font,
			Vector2(12, 44),
			"本線の先頭の頂点がスタート／ゴールです",
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			14,
			Color(0.75, 0.8, 0.85),
		)
		return
	var p0 := main_points[0]
	var origin := Vector2(p0.x, p0.z)
	var fwd := Vector2(0, -1)
	if main_points.size() >= 2:
		var delta := Vector2(main_points[1].x - p0.x, main_points[1].z - p0.z)
		if delta.length_squared() > 0.01:
			fwd = delta.normalized()
	var side := Vector2(-fwd.y, fwd.x)
	var half := _width_at(0, main_widths) * 0.5
	var left := _world_to_screen(origin + side * half)
	var right := _world_to_screen(origin - side * half)
	draw_line(left, right, Color(0.12, 0.85, 0.32), 6.0)
	for i in 8:
		if i % 2 != 0:
			continue
		var a := left.lerp(right, float(i) / 8.0)
		var b := left.lerp(right, float(i + 1) / 8.0)
		draw_line(a, b, Color(0.96, 0.96, 0.96), 6.0)
	var center := _world_to_screen(origin)
	var tip := _world_to_screen(origin + fwd * 8.0)
	draw_line(center, tip, Color(1.0, 0.92, 0.25), 3.0)
	var back := center - tip
	if back.length_squared() > 1.0:
		back = back.normalized()
		var normal := Vector2(-back.y, back.x)
		draw_line(tip, tip + back * 14.0 + normal * 7.0, Color(1.0, 0.92, 0.25), 3.0)
		draw_line(tip, tip + back * 14.0 - normal * 7.0, Color(1.0, 0.92, 0.25), 3.0)
	draw_string(
		font,
		center + Vector2(12, -16),
		"スタート／ゴール",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		16,
		Color(0.65, 1.0, 0.72),
	)
	draw_string(
		font,
		center + Vector2(12, 4),
		"矢印の向きに走り出します",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		13,
		Color(1.0, 0.92, 0.5),
	)


func _draw_steep_spans(points: PackedVector3Array, closed: bool) -> void:
	var count := points.size()
	if count < 2:
		return
	var segment_count := count if closed else count - 1
	var font := ThemeDB.fallback_font
	for seg in segment_count:
		var angle := _span_climb_angle(points, seg, closed)
		if angle <= MAX_CLIMB_ANGLE:
			continue
		var i0 := seg
		var i1 := (seg + 1) % count
		var a := _world_to_screen(Vector2(points[i0].x, points[i0].z))
		var b := _world_to_screen(Vector2(points[i1].x, points[i1].z))
		draw_line(a, b, Color(1.0, 0.22, 0.24), 6.0)
		var deg := int(round(rad_to_deg(angle)))
		draw_string(
			font,
			(a + b) * 0.5 + Vector2(8, -8),
			"登れない %d°" % deg,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			14,
			Color(1.0, 0.62, 0.58),
		)


func _span_climb_angle(points: PackedVector3Array, seg: int, closed: bool) -> float:
	var count := points.size()
	var i0 := seg
	var i1 := (seg + 1) % count
	var i_prev := (seg - 1 + count) % count if closed else maxi(seg - 1, 0)
	var i_next := (seg + 2) % count if closed else mini(seg + 2, count - 1)
	var p0 := points[i_prev]
	var p1 := points[i0]
	var p2 := points[i1]
	var p3 := points[i_next]
	if not closed and i_next == i1:
		p3 = p2 + (p2 - p1)
	var worst := 0.0
	var prev := p1
	var steps := 8
	for step in range(1, steps + 1):
		var t := float(step) / float(steps)
		var cur := _catmull(p0, p1, p2, p3, t)
		var rise := cur.y - prev.y
		var horiz := Vector2(cur.x - prev.x, cur.z - prev.z).length()
		if rise > 0.2:
			var ang := PI * 0.5 if horiz < 0.05 else atan2(rise, horiz)
			worst = maxf(worst, ang)
		prev = cur
	return worst


func _catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return (
		0.5
		* (
			(2.0 * p1)
			+ (-p0 + p2) * t
			+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
			+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
		)
	)


func _draw_corridor(points: PackedVector3Array, widths: PackedFloat32Array, color: Color) -> void:
	if points.size() < 2:
		return
	for i in points.size() - 1:
		var p0 := points[i]
		var p1 := points[i + 1]
		var delta := Vector2(p1.x - p0.x, p1.z - p0.z)
		if delta.length_squared() < 0.001:
			continue
		var side := Vector2(-delta.y, delta.x).normalized()
		var half := _width_at(i, widths) * 0.5
		var a0 := _world_to_screen(Vector2(p0.x, p0.z) + side * half)
		var a1 := _world_to_screen(Vector2(p1.x, p1.z) + side * half)
		var b0 := _world_to_screen(Vector2(p0.x, p0.z) - side * half)
		var b1 := _world_to_screen(Vector2(p1.x, p1.z) - side * half)
		draw_line(a0, a1, color, 2.0)
		draw_line(b0, b1, color, 2.0)


func _draw_height_labels(points: PackedVector3Array) -> void:
	var font := ThemeDB.fallback_font
	var fs := 12
	for i in points.size():
		var p := points[i]
		var s := _world_to_screen(Vector2(p.x, p.z))
		var text := "Y%.1f" % p.y
		var col := Color(0.85, 0.92, 1.0) if i != _selected else Color(1.0, 0.9, 0.45)
		draw_string(font, s + Vector2(9, -6), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw_grid() -> void:
	var span := _view_max - _view_min
	var x0 := int(floor(_view_min.x / GRID_STEP)) * int(GRID_STEP)
	var z0 := int(floor(_view_min.y / GRID_STEP)) * int(GRID_STEP)
	var x1 := int(ceil(_view_max.x / GRID_STEP)) * int(GRID_STEP)
	var z1 := int(ceil(_view_max.y / GRID_STEP)) * int(GRID_STEP)
	var col := Color(0.22, 0.26, 0.32)
	for x in range(x0, x1 + 1, int(GRID_STEP)):
		var a := _world_to_screen(Vector2(float(x), _view_min.y))
		var b := _world_to_screen(Vector2(float(x), _view_max.y))
		draw_line(a, b, col, 1.0)
	for z in range(z0, z1 + 1, int(GRID_STEP)):
		var a := _world_to_screen(Vector2(_view_min.x, float(z)))
		var b := _world_to_screen(Vector2(_view_max.x, float(z)))
		draw_line(a, b, col, 1.0)


func _draw_polyline(points: PackedVector3Array, closed: bool, color: Color) -> void:
	if points.size() < 2:
		return
	var screen_pts := PackedVector2Array()
	for p in points:
		screen_pts.append(_world_to_screen(Vector2(p.x, p.z)))
	draw_polyline(screen_pts, color, 3.0, false)
	if closed and screen_pts.size() >= 2:
		draw_line(screen_pts[0], screen_pts[screen_pts.size() - 1], color * 0.6, 2.0)


func _has_vertex_index(arr: PackedInt32Array, index: int) -> bool:
	for v in arr:
		if v == index:
			return true
	return false


func _draw_main_gimmicks() -> void:
	if main_points.size() < 2 or edit_branch >= 0:
		return
	var seg_count := main_points.size() - 1
	for i in seg_count:
		_draw_segment_gimmick(i, i + 1)
	if closed_loop and main_points.size() >= 3:
		_draw_segment_gimmick(main_points.size() - 1, 0)


func _draw_segment_gimmick(i0: int, i1: int) -> void:
	var p0 := main_points[i0]
	var p1 := main_points[i1]
	var a := _world_to_screen(Vector2(p0.x, p0.z))
	var b := _world_to_screen(Vector2(p1.x, p1.z))
	if _has_vertex_index(boost_after_vertex, i0):
		draw_line(a, b, Color(1.0, 0.55, 0.12, 0.95), 5.0)
	if _has_vertex_index(jump_after_vertex, i0):
		var mid := (a + b) * 0.5
		draw_arc(mid, 9.0, 0, TAU, 16, Color(0.95, 0.35, 0.4), 2.5)
		var font := ThemeDB.fallback_font
		draw_string(font, mid + Vector2(-6, 4), "J", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.85, 0.7))


func _draw_inactive_main_handles() -> void:
	for p in main_points:
		var s := _world_to_screen(Vector2(p.x, p.z))
		draw_circle(s, POINT_RADIUS * 0.55, Color(0.85, 0.72, 0.42, 0.35))


func _draw_handles(points: PackedVector3Array, selected: int, main_line: bool) -> void:
	for i in points.size():
		var s := _world_to_screen(Vector2(points[i].x, points[i].z))
		var col := Color(0.3, 0.85, 0.45) if main_line else Color(0.45, 0.65, 1.0)
		if i == selected:
			col = Color(1.0, 0.85, 0.2)
		draw_circle(s, POINT_RADIUS, col)
		draw_circle(s, POINT_RADIUS, Color(0, 0, 0, 0.35), false, 2.0)