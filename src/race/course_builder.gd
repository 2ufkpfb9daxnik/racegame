class_name CourseBuilder
extends RefCounted

const WALL_HEIGHT := 4.6
const WALL_THICK := 0.95
const WALL_VIS_COLOR := Color(0.58, 0.54, 0.5)
const TRAVEL_ARROW_SCALE := 9.0
## スケール 3 のときの三角の高さ。見た目の中心を、その分だけ上げる。
const TRAVEL_ARROW_LIFT := 3.0
## この角度だけ進行方向が変わったら、頂点として矢印を1組置く。
const TRAVEL_ARROW_CORNER := 0.35
## 矢印同士が重ならないよう空ける間隔。
const TRAVEL_ARROW_MIN_GAP := 28.0
const TRAVEL_ARROW_INSET := 0.85
const TRACK_THICK := 1.35
const SURFACE_LIP := 0.06
const JUMP_GAP_LENGTH := 7.5
const CELL_SIZE := 2.0
const BRANCH_WALL_GAP := 16.0
## 同じ平面にこの値より高い差で重なった道は混ぜず、上下の層として残す。
## 連続した坂で隣マスの高さ差がこの値以内なら、これまで通り一面につなぐ。
const DECK_GAP := 16.0
const TILE_KIND_NORMAL := 0
const TILE_KIND_BRANCH := 1
const TILE_KIND_BOOST := 2
const TILE_KIND_RAMP := 3
const TILE_KIND_SHORTCUT := 4
const COLOR_TRACK := Color(0.72, 0.62, 0.45)
const COLOR_BRANCH := Color(0.68, 0.58, 0.42)
const COLOR_BOOST := Color(1.0, 0.42, 0.05)
const COLOR_JUMP := Color(0.95, 0.16, 0.2)
const COLOR_RAMP := Color(0.76, 0.55, 0.35)
const COLOR_SHORTCUT := Color(0.52, 0.58, 0.72)


class TileCell:
	var height: float = 0.0
	var kind: int = 0
	var color: Color = Color(0.72, 0.62, 0.45)


class BuildResult:
	var main_path: PackedVector3Array = PackedVector3Array()
	var main_widths: PackedFloat32Array = PackedFloat32Array()
	var branch_paths: Array[PackedVector3Array] = []
	var start_line_pos: Vector3 = Vector3.ZERO
	var start_line_forward: Vector3 = Vector3(0, 0, -1)
	var lap_count: int = 3
	var course_min_y: float = -2.0
	var course_max_y: float = 2.0


static func build(parent: Node3D, data: CourseData) -> BuildResult:
	var result := BuildResult.new()
	if data == null or data.main_control_points.size() < 2:
		return result
	result.lap_count = data.lap_count

	var jump_set: Dictionary = {}
	for idx in data.jump_after_control_indices:
		jump_set[idx] = true
	var boost_set: Dictionary = {}
	for idx in data.boost_after_control_indices:
		boost_set[idx] = true

	var default_w := data.default_track_width if data.default_track_width > 1.0 else 32.0
	var main_samples := _sample_path(
		data.main_control_points,
		data.main_widths,
		data.closed_loop,
		data.samples_per_span,
		default_w,
	)
	result.main_path = main_samples.points
	result.main_widths = main_samples.widths
	if data.closed_loop and result.main_path.size() > 1:
		result.main_path.append(result.main_path[0])
		if result.main_widths.size() > 0:
			result.main_widths.append(result.main_widths[0])

	_set_start_line(result, data)
	_apply_height_bounds(result, data, result.main_path)

	var surface := Node3D.new()
	surface.name = "TrackSurface"
	parent.add_child(surface)

	var jump_spans := _compute_jump_spans(result.main_path, data, jump_set)
	var boost_spans := _compute_boost_spans(result.main_path, data, boost_set)
	var cells: Dictionary = {}
	_rasterize_path(result.main_path, result.main_widths, cells, TILE_KIND_NORMAL, jump_spans, default_w)
	_rasterize_boost_path(
		result.main_path,
		result.main_widths,
		cells,
		boost_spans,
		jump_spans,
		default_w,
	)

	var walls_root := _ensure_walls_root(parent)
	var junctions := _collect_branch_junctions(data)
	var arrow_mesh := _make_travel_arrow_mesh()
	var arrow_mat := _make_travel_arrow_material()

	for span in jump_spans:
		var a := result.main_path[span.x]
		var b := result.main_path[mini(span.y + 1, result.main_path.size() - 1)]
		_add_jump_ramps_tiled(a, b, result.main_widths, span.x, result.main_path.size(), cells)

	for branch in data.branches:
		if branch == null or branch.control_points.size() < 2:
			continue
		var branch_samples := _sample_path(
			branch.control_points,
			branch.widths,
			false,
			maxi(data.samples_per_span - 1, 4),
			default_w,
		)
		result.branch_paths.append(branch_samples.points)
		var branch_kind := TILE_KIND_SHORTCUT if branch.is_shortcut else TILE_KIND_BRANCH
		_rasterize_path(branch_samples.points, branch_samples.widths, cells, branch_kind, [], default_w)
		_add_travel_arrows(
			walls_root,
			branch_samples.points,
			branch_samples.widths,
			[],
			default_w,
			arrow_mesh,
			arrow_mat,
		)

	_paint_surface_pads(cells, data.surface_pads)
	_build_tile_mesh(surface, cells)
	_add_boost_zones(parent, result.main_path, result.main_widths, boost_spans, jump_spans, default_w)
	_add_surface_pad_areas(parent, cells, data.surface_pads)
	_build_walls_from_cells(walls_root, cells, junctions)
	_add_travel_arrows(
		walls_root, result.main_path, result.main_widths, jump_spans, default_w, arrow_mesh, arrow_mat
	)

	return result


static func _paint_surface_pads(cells: Dictionary, pads: Array[CourseSurfacePad]) -> void:
	for pad in pads:
		if pad == null:
			continue
		var half := Vector2(maxf(pad.half_extents.x, 1.0), maxf(pad.half_extents.y, 1.0))
		for key: Vector2i in cells.keys():
			var cx := float(key.x) * CELL_SIZE + CELL_SIZE * 0.5
			var cz := float(key.y) * CELL_SIZE + CELL_SIZE * 0.5
			if not _pad_covers(pad.center, pad.angle, half, Vector2(cx, cz)):
				continue
			var cell := _layer_for_pad(cells[key], pad)
			if cell == null:
				continue
			if pad.kind == 1:
				cell.kind = TILE_KIND_RAMP
				cell.color = COLOR_JUMP
			else:
				cell.kind = TILE_KIND_BOOST
				cell.color = COLOR_BOOST


static func _add_surface_pad_areas(
	parent: Node3D,
	cells: Dictionary,
	pads: Array[CourseSurfacePad],
) -> void:
	_free_named(parent, "JumpPads")
	_free_named(parent, "SurfaceBoosts")
	_free_named(parent, "PadVisuals")
	if pads.is_empty():
		return
	var jump_root := Node3D.new()
	jump_root.name = "JumpPads"
	parent.add_child(jump_root)
	var boost_root := Node3D.new()
	boost_root.name = "SurfaceBoosts"
	parent.add_child(boost_root)
	var visual_root := Node3D.new()
	visual_root.name = "PadVisuals"
	parent.add_child(visual_root)
	for pad in pads:
		if pad == null:
			continue
		var half := Vector2(maxf(pad.half_extents.x, 1.0), maxf(pad.half_extents.y, 1.0))
		var hits := 0
		var height_sum := 0.0
		for key: Vector2i in cells.keys():
			var cx := float(key.x) * CELL_SIZE + CELL_SIZE * 0.5
			var cz := float(key.y) * CELL_SIZE + CELL_SIZE * 0.5
			if not _pad_covers(pad.center, pad.angle, half, Vector2(cx, cz)):
				continue
			var cell := _layer_for_pad(cells[key], pad)
			if cell == null:
				continue
			hits += 1
			height_sum += cell.height
		if hits == 0:
			continue
		var surface_y := height_sum / float(hits)
		var fwd := pad.forward()
		var area := Area3D.new()
		area.monitoring = true
		area.monitorable = false
		area.collision_layer = 0
		area.collision_mask = 1
		area.position = Vector3(pad.center.x, surface_y + 1.2, pad.center.y)
		area.set_meta("pad_center", pad.center)
		area.set_meta("pad_half", half)
		area.set_meta("pad_angle", pad.angle)
		area.set_meta("pad_y", surface_y + SURFACE_LIP)
		if pad.kind == 1:
			var ramp_h := _jump_ramp_height(half.y * 2.0)
			area.set_meta("pad_launch", true)
			area.set_meta("pad_ramp_h", ramp_h)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(half.x * 2.0, 3.2, half.y * 2.0)
		col.shape = box
		area.add_child(col)
		if pad.kind == 1:
			jump_root.add_child(area)
			_add_jump_pad_visual(visual_root, pad.center, half, fwd, surface_y + SURFACE_LIP)
		else:
			boost_root.add_child(area)
			_add_boost_pad_visual(visual_root, pad.center, half, fwd, surface_y)


static func _pad_covers(center: Vector2, angle: float, half: Vector2, world: Vector2) -> bool:
	var fwd := Vector2(sin(angle), cos(angle))
	var side := Vector2(fwd.y, -fwd.x)
	var delta := world - center
	return absf(delta.dot(side)) <= half.x and absf(delta.dot(fwd)) <= half.y


static func _free_named(parent: Node, node_name: String) -> void:
	var existing := parent.get_node_or_null(node_name)
	if existing != null:
		existing.free()


static func _pad_basis(fwd: Vector2) -> Basis:
	return Basis().looking_at(Vector3(fwd.x, 0.0, fwd.y), Vector3.UP)


static func _marker_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func _jump_ramp_height(length: float) -> float:
	return clampf(length * 0.36, 1.35, 5.5)


static func _add_jump_pad_visual(
	parent: Node3D,
	center: Vector2,
	half: Vector2,
	fwd: Vector2,
	surface_y: float,
) -> void:
	var length := maxf(half.y, 1.0) * 2.0
	var width := maxf(half.x, 1.0) * 2.0
	var ramp_h := _jump_ramp_height(length)
	# looking_at の -Z がジャンプ方向。手前は +Z、奥の飛び出し側は -Z。
	var z_near := length * 0.5
	var z_far := -length * 0.5
	var y0 := 0.05
	var x := width * 0.5
	var slope := Color(0.98, 0.86, 0.16)
	var side_col := Color(0.82, 0.16, 0.14)
	var lip := Color(0.98, 0.95, 0.85)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var back_l := Vector3(-x, y0, z_near)
	var back_r := Vector3(x, y0, z_near)
	var nose_r := Vector3(x, ramp_h, z_far)
	var nose_l := Vector3(-x, ramp_h, z_far)
	var foot_r := Vector3(x, y0, z_far)
	var foot_l := Vector3(-x, y0, z_far)
	_add_quad(st, back_l, back_r, nose_r, nose_l, Vector3.UP, slope)
	_add_quad(st, nose_r, foot_r, foot_l, nose_l, Vector3(0, 0, -1), lip)
	_add_tri(st, back_l, nose_l, foot_l, Vector3(-1, 0, 0), side_col)
	_add_tri(st, back_r, foot_r, nose_r, Vector3(1, 0, 0), side_col)
	st.generate_normals()

	var root := Node3D.new()
	root.position = Vector3(center.x, surface_y, center.y)
	root.basis = _pad_basis(fwd)
	parent.add_child(root)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = st.commit()
	mesh_inst.material_override = _marker_material()
	root.add_child(mesh_inst)

	var label := Label3D.new()
	label.text = "JUMP"
	label.font_size = 42
	label.modulate = Color(1.0, 0.95, 0.7)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, ramp_h + 1.15, z_far + length * 0.15)
	label.outline_modulate = Color(0.15, 0.02, 0.03)
	label.outline_size = 12
	root.add_child(label)


static func _add_boost_pad_visual(
	parent: Node3D,
	center: Vector2,
	half: Vector2,
	fwd: Vector2,
	surface_y: float,
) -> void:
	var length := maxf(half.y, 1.0) * 2.0
	var width := maxf(half.x, 1.0) * 2.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := clampi(int(length / 2.4), 3, 12)
	var y := 0.14
	var x := width * 0.48
	for i in count:
		var z_back := length * 0.5 - length * float(i) / float(count)
		var z_tip := z_back - length / float(count) * 0.82
		var col := Color(1.0, 0.82, 0.12) if i % 2 == 0 else Color(1.0, 0.38, 0.02)
		_add_quad(
			st,
			Vector3(-x, y, z_back),
			Vector3(-x * 0.12, y, z_back),
			Vector3(0.0, y, z_tip),
			Vector3(-x, y, z_tip + (z_back - z_tip) * 0.35),
			Vector3.UP,
			col,
		)
		_add_quad(
			st,
			Vector3(x * 0.12, y, z_back),
			Vector3(x, y, z_back),
			Vector3(x, y, z_tip + (z_back - z_tip) * 0.35),
			Vector3(0.0, y, z_tip),
			Vector3.UP,
			col,
		)
	st.generate_normals()
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = st.commit()
	mesh_inst.material_override = _marker_material()
	mesh_inst.position = Vector3(center.x, surface_y, center.y)
	mesh_inst.basis = _pad_basis(fwd)
	parent.add_child(mesh_inst)


static func _ensure_walls_root(parent: Node3D) -> Node3D:
	var existing := parent.get_node_or_null("TrackWalls")
	if existing is Node3D:
		return existing as Node3D
	var walls_root := Node3D.new()
	walls_root.name = "TrackWalls"
	parent.add_child(walls_root)
	return walls_root


static func _collect_branch_junctions(data: CourseData) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for branch in data.branches:
		if branch == null or branch.control_points.is_empty():
			continue
		pts.append(branch.control_points[0])
		pts.append(branch.control_points[branch.control_points.size() - 1])
	return pts


static func _apply_height_bounds(result: BuildResult, data: CourseData, sampled_main: PackedVector3Array) -> void:
	var min_y := INF
	var max_y := -INF
	for p in data.main_control_points:
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	for branch in data.branches:
		if branch == null:
			continue
		for p in branch.control_points:
			min_y = minf(min_y, p.y)
			max_y = maxf(max_y, p.y)
	for p in sampled_main:
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	if min_y == INF:
		min_y = -2.0
	if max_y == -INF:
		max_y = 4.0
	result.course_min_y = min_y
	result.course_max_y = max_y


static func _set_start_line(result: BuildResult, data: CourseData) -> void:
	if data.main_control_points.is_empty():
		return
	result.start_line_pos = data.main_control_points[0]
	if data.main_control_points.size() >= 2:
		var next := data.main_control_points[1]
		var fwd := next - result.start_line_pos
		fwd.y = 0.0
		if fwd.length_squared() > 0.0001:
			result.start_line_forward = fwd.normalized()


static func _sample_path(
	points: PackedVector3Array,
	widths: PackedFloat32Array,
	closed: bool,
	samples_per_span: int,
	default_width: float = 32.0,
) -> Dictionary:
	var out_pts: PackedVector3Array = PackedVector3Array()
	var out_w: PackedFloat32Array = PackedFloat32Array()
	var count := points.size()
	if count < 2:
		return {"points": out_pts, "widths": out_w}

	var segment_count := count if closed else count - 1
	for seg in segment_count:
		var i0 := seg
		var i1 := (seg + 1) % count
		var i_prev := (seg - 1 + count) % count if closed else maxi(seg - 1, 0)
		var i_next: int = (seg + 2) % count if closed else mini(seg + 2, count - 1)

		var p0 := points[i_prev]
		var p1 := points[i0]
		var p2 := points[i1]
		var p3 := points[i_next] if closed or i_next != i1 else points[i1] + (points[i1] - points[i0])

		var w0 := _width_at(widths, i0, default_width)
		var w1 := _width_at(widths, i1, default_width)

		for step in samples_per_span:
			if step == samples_per_span and not closed and seg == segment_count - 1:
				break
			var t := float(step) / float(samples_per_span)
			out_pts.append(_catmull_rom(p0, p1, p2, p3, t))
			out_w.append(lerpf(w0, w1, t))

	if not closed:
		out_pts.append(points[count - 1])
		out_w.append(_width_at(widths, count - 1, default_width))

	return {"points": out_pts, "widths": out_w}


static func _width_at(widths: PackedFloat32Array, index: int, default: float) -> float:
	if index >= 0 and index < widths.size():
		return widths[index]
	return default


static func _catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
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


static func _compute_boost_spans(
	points: PackedVector3Array,
	data: CourseData,
	boost_control: Dictionary,
) -> Array[Vector2i]:
	var spans: Array[Vector2i] = []
	if boost_control.is_empty() or points.size() < 2:
		return spans
	var spp := maxi(data.samples_per_span, 1)
	var ctrl_n := data.main_control_points.size()
	if ctrl_n < 2:
		return spans
	for ctrl_idx in boost_control.keys():
		var ci := int(ctrl_idx)
		if ci < 0 or ci >= ctrl_n:
			continue
		if not data.closed_loop and ci >= ctrl_n - 1:
			continue
		var start_sample := ci * spp
		var end_sample := points.size() - 1
		if ci < ctrl_n - 1:
			end_sample = mini((ci + 1) * spp, points.size() - 1)
		if end_sample > start_sample:
			spans.append(Vector2i(start_sample, end_sample))
	return spans


static func _compute_jump_spans(
	points: PackedVector3Array,
	data: CourseData,
	jump_control: Dictionary,
) -> Array[Vector2i]:
	var spans: Array[Vector2i] = []
	if jump_control.is_empty():
		return spans
	var samples_per := data.samples_per_span
	for ctrl_idx in jump_control.keys():
		var start_sample := int(ctrl_idx) * samples_per
		var gap_samples := int(ceili(JUMP_GAP_LENGTH / maxf(_avg_segment_length(points), 0.8)))
		var end_sample := clampi(start_sample + gap_samples, 0, points.size() - 2)
		spans.append(Vector2i(start_sample, end_sample))
	return spans


static func _avg_segment_length(points: PackedVector3Array) -> float:
	var total := 0.0
	for i in points.size() - 1:
		total += points[i].distance_to(points[i + 1])
	if points.size() <= 1:
		return 4.0
	return total / float(points.size() - 1)


static func _segment_in_jump(spans: Array[Vector2i], index: int) -> bool:
	for span in spans:
		if index >= span.x and index < span.y:
			return true
	return false


static func _rasterize_boost_path(
	points: PackedVector3Array,
	widths: PackedFloat32Array,
	cells: Dictionary,
	boost_spans: Array[Vector2i],
	jump_spans: Array[Vector2i],
	default_width: float,
) -> void:
	for span in boost_spans:
		for i in range(span.x, span.y):
			if _segment_in_jump(jump_spans, i):
				continue
			if i >= points.size() - 1:
				break
			var p0 := points[i]
			var p1 := points[i + 1]
			var w0 := widths[i] if i < widths.size() else default_width
			var w1 := widths[i + 1] if i + 1 < widths.size() else w0
			var seg_len := p0.distance_to(p1)
			var steps := maxi(int(seg_len / (CELL_SIZE * 0.45)), 1)
			for s in range(steps + 1):
				var t := float(s) / float(steps)
				var p := p0.lerp(p1, t)
				var w := lerpf(w0, w1, t)
				_stamp_disc(cells, p, w, TILE_KIND_BOOST)


static func _add_boost_zones(
	parent: Node3D,
	points: PackedVector3Array,
	widths: PackedFloat32Array,
	boost_spans: Array[Vector2i],
	jump_spans: Array[Vector2i],
	default_width: float,
) -> void:
	var old := parent.get_node_or_null("BoostZones")
	if old != null:
		old.queue_free()
	if boost_spans.is_empty():
		return
	var root := Node3D.new()
	root.name = "BoostZones"
	parent.add_child(root)
	for span in boost_spans:
		for i in range(span.x, span.y):
			if _segment_in_jump(jump_spans, i) or i >= points.size() - 1:
				continue
			var p0 := points[i]
			var p1 := points[i + 1]
			var w0 := _width_at(widths, i, default_width)
			var w1 := _width_at(widths, i + 1, default_width)
			var seg_w := (w0 + w1) * 0.5
			var delta := p1 - p0
			delta.y = 0.0
			var seg_len := delta.length()
			if seg_len < 0.2:
				continue
			var fwd := delta / seg_len
			var mid := (p0 + p1) * 0.5 + Vector3(0, 1.25, 0)
			var area := Area3D.new()
			area.monitoring = true
			area.monitorable = false
			area.collision_layer = 0
			area.collision_mask = 1
			area.position = mid
			area.basis = Basis().looking_at(Vector3(fwd.x, 0.0, fwd.z), Vector3.UP)
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(seg_w * 0.92, 2.4, seg_len + 1.0)
			col.shape = box
			area.add_child(col)
			root.add_child(area)


static func _rasterize_path(
	points: PackedVector3Array,
	widths: PackedFloat32Array,
	cells: Dictionary,
	kind: int,
	jump_spans: Array[Vector2i],
	default_width: float = 32.0,
) -> void:
	var n := points.size()
	if n < 2:
		return
	for i in n - 1:
		if _segment_in_jump(jump_spans, i):
			continue
		var p0 := points[i]
		var p1 := points[i + 1]
		var w0 := widths[i] if i < widths.size() else default_width
		var w1 := widths[i + 1] if i + 1 < widths.size() else w0
		var seg_len := p0.distance_to(p1)
		var steps := maxi(int(seg_len / (CELL_SIZE * 0.45)), 1)
		for s in range(steps + 1):
			var t := float(s) / float(steps)
			var p := p0.lerp(p1, t)
			var w := lerpf(w0, w1, t)
			_stamp_disc(cells, p, w, kind)


static func _layers_at(cells: Dictionary, key: Vector2i) -> Array:
	if cells.has(key):
		return cells[key]
	var layers: Array = []
	cells[key] = layers
	return layers


static func _nearest_layer(layers: Array, height: float) -> TileCell:
	var best: TileCell = null
	var best_d := DECK_GAP
	for layer in layers:
		var cell := layer as TileCell
		var d := absf(cell.height - height)
		if d <= best_d:
			best_d = d
			best = cell
	return best


static func _layer_near(cells: Dictionary, key: Vector2i, height: float) -> TileCell:
	if not cells.has(key):
		return null
	return _nearest_layer(cells[key], height)


static func _layer_for_pad(layers: Array, pad: CourseSurfacePad) -> TileCell:
	if layers.is_empty():
		return null
	if is_inf(pad.deck_y):
		return _top_layer(layers)
	return _nearest_layer(layers, pad.deck_y)


static func _top_layer(layers: Array) -> TileCell:
	var best := layers[0] as TileCell
	for i in range(1, layers.size()):
		var cell := layers[i] as TileCell
		if cell.height > best.height:
			best = cell
	return best


static func _stamp_disc(cells: Dictionary, center: Vector3, width: float, kind: int) -> void:
	var half := width * 0.5 + CELL_SIZE * 0.15
	var min_ix := int(floor((center.x - half) / CELL_SIZE))
	var max_ix := int(floor((center.x + half) / CELL_SIZE))
	var min_iz := int(floor((center.z - half) / CELL_SIZE))
	var max_iz := int(floor((center.z + half) / CELL_SIZE))
	var r2 := half * half
	for ix in range(min_ix, max_ix + 1):
		for iz in range(min_iz, max_iz + 1):
			var cx := float(ix) * CELL_SIZE + CELL_SIZE * 0.5
			var cz := float(iz) * CELL_SIZE + CELL_SIZE * 0.5
			var dx := cx - center.x
			var dz := cz - center.z
			if dx * dx + dz * dz > r2:
				continue
			var layers := _layers_at(cells, Vector2i(ix, iz))
			var existing := _nearest_layer(layers, center.y)
			if existing == null:
				var cell := TileCell.new()
				cell.height = center.y
				cell.kind = kind
				cell.color = _color_for_kind(kind)
				layers.append(cell)
			elif kind == TILE_KIND_NORMAL:
				existing.height = lerpf(existing.height, center.y, 0.65)
			else:
				existing.height = maxf(existing.height, center.y)
				existing.kind = kind
				existing.color = _color_for_kind(kind)


static func _corner_height(cells: Dictionary, ix: int, iz: int, ref_height: float) -> float:
	var sum := 0.0
	var n := 0
	for dx in range(2):
		for dz in range(2):
			var layer := _layer_near(cells, Vector2i(ix - 1 + dx, iz - 1 + dz), ref_height)
			if layer == null:
				continue
			sum += layer.height
			n += 1
	if n == 0:
		return ref_height
	return sum / float(n)


static func _color_for_kind(kind: int) -> Color:
	match kind:
		TILE_KIND_BOOST:
			return COLOR_BOOST
		TILE_KIND_SHORTCUT:
			return COLOR_SHORTCUT
		TILE_KIND_BRANCH:
			return COLOR_BRANCH
		TILE_KIND_RAMP:
			return COLOR_RAMP
		_:
			return COLOR_TRACK


static func _build_tile_mesh(parent: Node3D, cells: Dictionary) -> void:
	if cells.is_empty():
		return

	var st_vis := SurfaceTool.new()
	var st_top := SurfaceTool.new()
	st_vis.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_top.begin(Mesh.PRIMITIVE_TRIANGLES)

	for key: Vector2i in cells.keys():
		var ix: int = key.x
		var iz: int = key.y
		var layers: Array = cells[key]
		for layer in layers:
			var cell := layer as TileCell
			var h00: float = _corner_height(cells, ix, iz, cell.height)
			var h10: float = _corner_height(cells, ix + 1, iz, cell.height)
			var h11: float = _corner_height(cells, ix + 1, iz + 1, cell.height)
			var h01: float = _corner_height(cells, ix, iz + 1, cell.height)
			var x0 := float(ix) * CELL_SIZE
			var z0 := float(iz) * CELL_SIZE
			var x1 := x0 + CELL_SIZE
			var z1 := z0 + CELL_SIZE
			_add_cell_slab(st_vis, st_top, x0, z0, x1, z1, h00, h10, h11, h01, cell.color)
	_add_diagonal_fillers(st_vis, st_top, cells)

	st_vis.generate_normals()
	st_top.generate_normals()
	var mesh_vis: ArrayMesh = st_vis.commit()
	var mesh_top: ArrayMesh = st_top.commit()

	var body := StaticBody3D.new()
	parent.add_child(body)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = mesh_vis
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mesh_inst.material_override = mat
	body.add_child(mesh_inst)

	var collision := CollisionShape3D.new()
	collision.shape = mesh_top.create_trimesh_shape()
	body.add_child(collision)


static func _add_cell_slab(
	st_vis: SurfaceTool,
	st_top: SurfaceTool,
	x0: float,
	z0: float,
	x1: float,
	z1: float,
	h00: float,
	h10: float,
	h11: float,
	h01: float,
	color: Color,
) -> void:
	var slab := TRACK_THICK - SURFACE_LIP
	var t00 := h00 + SURFACE_LIP
	var t10 := h10 + SURFACE_LIP
	var t11 := h11 + SURFACE_LIP
	var t01 := h01 + SURFACE_LIP
	var b00 := h00 - slab
	var b10 := h10 - slab
	var b11 := h11 - slab
	var b01 := h01 - slab

	var v00t := Vector3(x0, t00, z0)
	var v10t := Vector3(x1, t10, z0)
	var v11t := Vector3(x1, t11, z1)
	var v01t := Vector3(x0, t01, z1)
	_add_quad(st_vis, v00t, v10t, v11t, v01t, Vector3.UP, color)
	_add_quad(st_top, v00t, v10t, v11t, v01t, Vector3.UP)

	var v00b := Vector3(x0, b00, z0)
	var v10b := Vector3(x1, b10, z0)
	var v11b := Vector3(x1, b11, z1)
	var v01b := Vector3(x0, b01, z1)
	_add_quad(st_vis, v01b, v11b, v10b, v00b, Vector3.DOWN, color)

	_add_quad(st_vis, v00t, v00b, v10b, v10t, Vector3(-1, 0, 0).normalized(), color)
	_add_quad(st_vis, v11t, v11b, v01b, v01t, Vector3(1, 0, 0).normalized(), color)
	_add_quad(st_vis, v01t, v01b, v00b, v00t, Vector3(0, 0, -1).normalized(), color)
	_add_quad(st_vis, v10t, v10b, v11b, v11t, Vector3(0, 0, 1).normalized(), color)


static func _add_quad(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	normal: Vector3,
	color: Color = Color.WHITE,
) -> void:
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(b)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(c)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(c)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(d)


static func _add_tri(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	normal: Vector3,
	color: Color = Color.WHITE,
) -> void:
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(b)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(c)


static func _add_diagonal_fillers(st_vis: SurfaceTool, st_top: SurfaceTool, cells: Dictionary) -> void:
	## 斜めだけつながったマス目を、同じ高さの層だけ三角2枚で埋める
	for key: Vector2i in cells.keys():
		var ix: int = key.x
		var iz: int = key.y
		var layers: Array = cells[key]
		for layer in layers:
			var cell := layer as TileCell
			if _layer_near(cells, Vector2i(ix + 1, iz + 1), cell.height) == null:
				continue
			var has_horiz := (
				_layer_near(cells, Vector2i(ix + 1, iz), cell.height) != null
				and _layer_near(cells, Vector2i(ix, iz + 1), cell.height) != null
			)
			if has_horiz:
				continue
			var h00: float = _corner_height(cells, ix, iz, cell.height)
			var h11: float = _corner_height(cells, ix + 2, iz + 2, cell.height)
			var h10: float = _corner_height(cells, ix + 2, iz + 1, cell.height)
			var h01: float = _corner_height(cells, ix + 1, iz + 2, cell.height)
			var x0 := float(ix) * CELL_SIZE + CELL_SIZE
			var z0 := float(iz) * CELL_SIZE + CELL_SIZE
			var x1 := x0 + CELL_SIZE
			var z1 := z0 + CELL_SIZE
			var t00 := h00 + SURFACE_LIP
			var t11 := h11 + SURFACE_LIP
			var t10 := h10 + SURFACE_LIP
			var t01 := h01 + SURFACE_LIP
			var a := Vector3(x0, t00, z0)
			var c := Vector3(x1, t11, z1)
			var b := Vector3(x1, t10, z0)
			var d := Vector3(x0, t01, z1)
			_add_quad(st_vis, a, b, c, d, Vector3.UP, cell.color)
			_add_quad(st_top, a, b, c, d, Vector3.UP)


static func _duplicate_cells(src: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Vector2i in src.keys():
		var copies: Array = []
		for layer in src[key]:
			var c := layer as TileCell
			var copy := TileCell.new()
			copy.height = c.height
			copy.kind = c.kind
			copy.color = c.color
			copies.append(copy)
		out[key] = copies
	return out


static func _merge_cells(dst: Dictionary, src: Dictionary) -> void:
	for key: Vector2i in src.keys():
		var dst_layers := _layers_at(dst, key)
		for layer in src[key]:
			var incoming := layer as TileCell
			var existing := _nearest_layer(dst_layers, incoming.height)
			if existing == null:
				var copy := TileCell.new()
				copy.height = incoming.height
				copy.kind = incoming.kind
				copy.color = incoming.color
				dst_layers.append(copy)
			else:
				existing.height = maxf(existing.height, incoming.height)


static func _add_jump_ramps_tiled(
	takeoff: Vector3,
	landing: Vector3,
	widths: PackedFloat32Array,
	i0: int,
	n: int,
	track_cells: Dictionary,
) -> void:
	var fwd := landing - takeoff
	var total := fwd.length()
	if total < 2.0:
		return
	fwd = fwd / total
	var w_take := widths[i0] if i0 < widths.size() else 10.0
	var w_land := widths[mini(i0 + 1, n - 1)] if widths.size() > 0 else 10.0
	var ramp_w := maxf(w_take, w_land)
	var lip0 := takeoff - fwd * 0.5
	var lip1 := takeoff + fwd * 2.8
	var land0 := landing - fwd * 2.6
	var land1 := landing + fwd * 0.6

	_stamp_segment_line(track_cells, lip0, lip1, ramp_w, TILE_KIND_RAMP)
	_stamp_segment_line(track_cells, land0, land1, ramp_w, TILE_KIND_RAMP)


static func _stamp_segment_line(cells: Dictionary, p0: Vector3, p1: Vector3, width: float, kind: int) -> void:
	var steps := maxi(int(p0.distance_to(p1) / (CELL_SIZE * 0.45)), 1)
	for s in range(steps + 1):
		var t := float(s) / float(steps)
		_stamp_disc(cells, p0.lerp(p1, t), width, kind)


static func _build_walls_from_cells(
	parent: Node3D,
	cells: Dictionary,
	gap_points: PackedVector3Array,
) -> void:
	if cells.is_empty():
		return
	for key: Vector2i in cells.keys():
		var ix := key.x
		var iz := key.y
		var layers: Array = cells[key]
		for layer in layers:
			var cell := layer as TileCell
			if _layer_near(cells, Vector2i(ix + 1, iz), cell.height) == null:
				_try_add_edge_wall_px(parent, cells, ix, iz, gap_points, cell.height)
			if _layer_near(cells, Vector2i(ix - 1, iz), cell.height) == null:
				_try_add_edge_wall_nx(parent, cells, ix, iz, gap_points, cell.height)
			if _layer_near(cells, Vector2i(ix, iz + 1), cell.height) == null:
				_try_add_edge_wall_pz(parent, cells, ix, iz, gap_points, cell.height)
			if _layer_near(cells, Vector2i(ix, iz - 1), cell.height) == null:
				_try_add_edge_wall_nz(parent, cells, ix, iz, gap_points, cell.height)


static func _wall_edge_open(mid_xz: Vector2, outward: Vector2, gap_points: PackedVector3Array) -> bool:
	if gap_points.is_empty():
		return false
	for jp in gap_points:
		var jp_xz := Vector2(jp.x, jp.z)
		if mid_xz.distance_to(jp_xz) > BRANCH_WALL_GAP:
			continue
		var to_j := jp_xz - mid_xz
		if to_j.length_squared() < 0.01:
			return true
		if outward.dot(to_j.normalized()) > 0.25:
			return true
	return false


static func _try_add_edge_wall_px(
	parent: Node3D,
	cells: Dictionary,
	ix: int,
	iz: int,
	gap_points: PackedVector3Array,
	ref_height: float,
) -> void:
	var x := float(ix + 1) * CELL_SIZE
	var z0 := float(iz) * CELL_SIZE
	var z1 := float(iz + 1) * CELL_SIZE
	var mid := Vector2(x, (z0 + z1) * 0.5)
	if _wall_edge_open(mid, Vector2(1, 0), gap_points):
		return
	var h0 := _corner_height(cells, ix + 1, iz, ref_height) + SURFACE_LIP
	var h1 := _corner_height(cells, ix + 1, iz + 1, ref_height) + SURFACE_LIP
	var p0 := Vector3(x, h0, z0)
	var p1 := Vector3(x, h1, z1)
	_add_wall(parent, p0, p1, Vector3(0, 0, 1), h0, h1)


static func _try_add_edge_wall_nx(
	parent: Node3D,
	cells: Dictionary,
	ix: int,
	iz: int,
	gap_points: PackedVector3Array,
	ref_height: float,
) -> void:
	var x := float(ix) * CELL_SIZE
	var z0 := float(iz) * CELL_SIZE
	var z1 := float(iz + 1) * CELL_SIZE
	var mid := Vector2(x, (z0 + z1) * 0.5)
	if _wall_edge_open(mid, Vector2(-1, 0), gap_points):
		return
	var h0 := _corner_height(cells, ix, iz, ref_height) + SURFACE_LIP
	var h1 := _corner_height(cells, ix, iz + 1, ref_height) + SURFACE_LIP
	var p0 := Vector3(x, h0, z0)
	var p1 := Vector3(x, h1, z1)
	_add_wall(parent, p0, p1, Vector3(0, 0, 1), h0, h1)


static func _try_add_edge_wall_pz(
	parent: Node3D,
	cells: Dictionary,
	ix: int,
	iz: int,
	gap_points: PackedVector3Array,
	ref_height: float,
) -> void:
	var z := float(iz + 1) * CELL_SIZE
	var x0 := float(ix) * CELL_SIZE
	var x1 := float(ix + 1) * CELL_SIZE
	var mid := Vector2((x0 + x1) * 0.5, z)
	if _wall_edge_open(mid, Vector2(0, 1), gap_points):
		return
	var h0 := _corner_height(cells, ix, iz + 1, ref_height) + SURFACE_LIP
	var h1 := _corner_height(cells, ix + 1, iz + 1, ref_height) + SURFACE_LIP
	var p0 := Vector3(x0, h0, z)
	var p1 := Vector3(x1, h1, z)
	_add_wall(parent, p0, p1, Vector3(1, 0, 0), h0, h1)


static func _try_add_edge_wall_nz(
	parent: Node3D,
	cells: Dictionary,
	ix: int,
	iz: int,
	gap_points: PackedVector3Array,
	ref_height: float,
) -> void:
	var z := float(iz) * CELL_SIZE
	var x0 := float(ix) * CELL_SIZE
	var x1 := float(ix + 1) * CELL_SIZE
	var mid := Vector2((x0 + x1) * 0.5, z)
	if _wall_edge_open(mid, Vector2(0, -1), gap_points):
		return
	var h0 := _corner_height(cells, ix, iz, ref_height) + SURFACE_LIP
	var h1 := _corner_height(cells, ix + 1, iz, ref_height) + SURFACE_LIP
	var p0 := Vector3(x0, h0, z)
	var p1 := Vector3(x1, h1, z)
	_add_wall(parent, p0, p1, Vector3(1, 0, 0), h0, h1)


static func _make_travel_arrow_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.84, 0.16)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	return mat


static func _add_arrow_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var col := Color(1.0, 0.84, 0.16)
	_add_arrow_face(st, a, b, c, Vector3(1, 0, 0), col)
	_add_arrow_face(st, a, c, b, Vector3(-1, 0, 0), col)


static func _add_arrow_face(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	normal: Vector3,
	col: Color,
) -> void:
	st.set_normal(normal)
	st.set_color(col)
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_color(col)
	st.add_vertex(b)
	st.set_normal(normal)
	st.set_color(col)
	st.add_vertex(c)


static func _make_travel_arrow_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# ローカル +Z が進行方向、+X が走路側。シェブロンを2つ並べる。
	for shift in [0.0, -1.15]:
		var tip := Vector3(0.0, 0.12, 0.78 + shift) * TRAVEL_ARROW_SCALE
		var top := Vector3(0.0, 0.62, -0.42 + shift) * TRAVEL_ARROW_SCALE
		var bot := Vector3(0.0, -0.38, -0.42 + shift) * TRAVEL_ARROW_SCALE
		_add_arrow_tri(st, tip, bot, top)
	st.generate_normals()
	return st.commit()


static func _add_travel_arrows(
	parent: Node3D,
	points: PackedVector3Array,
	widths: PackedFloat32Array,
	jump_spans: Array[Vector2i],
	default_width: float,
	mesh: ArrayMesh,
	mat: Material,
) -> void:
	if points.size() < 2 or mesh == null:
		return
	var since_place := TRAVEL_ARROW_MIN_GAP
	var turn_acc := 0.0
	var prev_dir := Vector2.ZERO
	var have_prev := false
	for i in points.size() - 1:
		var p0 := points[i]
		var p1 := points[i + 1]
		var seg := p1 - p0
		var seg_len := seg.length()
		if seg_len < 0.05:
			continue
		var dir := Vector2(seg.x, seg.z)
		if dir.length_squared() < 0.0001:
			since_place += seg_len
			continue
		dir = dir.normalized()
		if have_prev:
			var ang := absf(prev_dir.angle_to(dir))
			if ang >= deg_to_rad(1.0):
				turn_acc += ang
		have_prev = true
		prev_dir = dir
		since_place += seg_len
		var in_jump := _segment_in_jump(jump_spans, i)
		if turn_acc < TRAVEL_ARROW_CORNER or since_place < TRAVEL_ARROW_MIN_GAP or in_jump:
			continue
		var fwd := Vector3(dir.x, 0.0, dir.y)
		var w := _width_at(widths, i, default_width)
		_place_travel_arrow_pair(parent, mesh, mat, p0, fwd, w)
		turn_acc = 0.0
		since_place = 0.0


static func _place_travel_arrow_pair(
	parent: Node3D,
	mesh: ArrayMesh,
	mat: Material,
	point: Vector3,
	forward: Vector3,
	width: float,
) -> void:
	var right := forward.cross(Vector3.UP)
	if right.length_squared() < 0.0001:
		return
	right = right.normalized()
	var lateral := maxf(width * 0.5 - TRAVEL_ARROW_INSET, 1.2)
	# 以前の中心（路面から 1.91m）を、倍率 3 の三角 1 つ分（3m）上げた位置。
	var y := point.y + 1.91 + TRAVEL_ARROW_LIFT - 0.12 * TRAVEL_ARROW_SCALE
	for sign_value in [-1.0, 1.0]:
		var sign := float(sign_value)
		var inward: Vector3 = -right * sign
		var inst := MeshInstance3D.new()
		inst.mesh = mesh
		inst.material_override = mat
		inst.position = Vector3(point.x, y, point.z) + right * sign * lateral
		inst.basis = Basis(inward, Vector3.UP, forward).orthonormalized()
		parent.add_child(inst)


static func _add_wall(
	parent: Node3D,
	p0: Vector3,
	p1: Vector3,
	forward: Vector3,
	y0: float,
	y1: float,
) -> void:
	var delta := p1 - p0
	var length := delta.length()
	if length < 0.05:
		return
	var center := (p0 + p1) * 0.5
	var avg_y: float = (y0 + y1) * 0.5
	center.y = avg_y + WALL_HEIGHT * 0.5 - 0.1

	var body := StaticBody3D.new()
	body.position = center
	body.rotation.y = atan2(forward.x, forward.z)
	parent.add_child(body)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(WALL_THICK, WALL_HEIGHT, length + 0.06)
	collision.shape = shape
	body.add_child(collision)

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = shape.size
	mesh_inst.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = WALL_VIS_COLOR
	mat.roughness = 0.88
	mesh_inst.material_override = mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body.add_child(mesh_inst)
