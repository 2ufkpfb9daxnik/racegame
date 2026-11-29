extends Node3D

const PlayerBoat = preload("res://race/player_boat.gd")

var _player: PlayerBoat
var _hud_speed: Label
var _hud_status: Label
var _hud_lap: Label
var _hud_passed: Label
var _hud_place: Label
var _hud_order: Label
var _brake_charge_hud: Control
var _goal_panel: PanelContainer
var _countdown_label: Label
var _goal_label: Label
var _minimap: RaceMinimap
var _finished: bool = false
var _laps_completed: int = 0
var _entries: Array[RaceEntry] = []
var _course_path := CoursePath.new()
var _next_place: int = 1
var _lap_gate: Area3D
var _checkpoints: Array[CourseCheckpoint] = []
var _cp_orders: Array[int] = []
var _lap_target: int = 3
var _start_line_pos: Vector3 = Vector3.ZERO
var _start_line_forward: Vector3 = Vector3(0, 0, -1)
var _track_points: PackedVector3Array = PackedVector3Array()
var _minimap_branches: Array[PackedVector3Array] = []
var _start_gate_width: float = 12.0
var _course_min_y: float = -4.0
var _course_closed: bool = true
const LAP_GATE_DEPTH := 12.0
const LAP_ARM_TRAVEL := 40.0
const LAP_GATE_BELOW := 6.0
const LAP_GATE_ABOVE := 12.0
const CPU_COUNT := 5
const CPU_CRUISE: Array[float] = [1.0, 1.0, 0.98, 0.97, 0.96]
const CPU_CHARGE: Array[float] = [1.0, 0.85, 0.7, 0.55, 0.4]
const CPU_OFFSET: Array[float] = [2.0, -2.0, 3.1, -3.1, 0.6]
const CPU_DASH: Array[float] = [0.72, 0.55, 0.0, 0.86, 0.48]


func _ready() -> void:
	_build_world()
	_build_track()
	_build_hud()
	await _spawn_field()
	_apply_collision_debug()
	await _run_countdown()


func _build_world() -> void:
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.55, 0.78, 0.92)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.85, 0.9, 0.95)
	environment.ambient_light_energy = 0.7
	env.environment = environment
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)


func _load_course_data() -> Resource:
	var path := Catalog.course_resource_path(GameState.selected_course_id)
	if ResourceLoader.exists(path):
		var loaded := load(path)
		if loaded != null and loaded.get_script() != null:
			return loaded
	push_warning("Course missing, using inline fallback: %s" % path)
	return _fallback_course()


func _fallback_course() -> Resource:
	var data: Resource = load("res://race/course_data.gd").new()
	data.set("course_id", "sample")
	data.set("display_name", "フィーバーリッジ")
	data.set("lap_count", 3)
	data.set("closed_loop", true)
	data.set(
		"main_control_points",
		PackedVector3Array(
			[
				Vector3(42, 0, -22),
				Vector3(52, 0, -6),
				Vector3(48, 5.5, 10),
				Vector3(34, 9, 20),
				Vector3(16, 4, 24),
				Vector3(0, 2.5, 14),
				Vector3(-10, 1.5, 2),
				Vector3(-20, 0.5, -10),
				Vector3(-28, 4, -22),
				Vector3(-36, 0.8, -34),
				Vector3(-24, 0, -50),
				Vector3(-4, 0, -54),
				Vector3(22, 0, -44),
				Vector3(38, 0, -28),
			]
		),
	)
	data.set("main_widths", PackedFloat32Array([14, 13, 11, 9, 10, 8, 7, 8, 9, 12, 14, 13, 12, 13]))
	data.set("jump_after_control_indices", PackedInt32Array([8]))
	var branch: Resource = load("res://race/course_branch_data.gd").new()
	branch.set(
		"control_points",
		PackedVector3Array(
			[
				Vector3(2, 1, 8),
				Vector3(-6, -0.5, -12),
				Vector3(-14, 0, -28),
				Vector3(-20, 0, -44),
			]
		),
	)
	branch.set("widths", PackedFloat32Array([6, 5, 6, 8]))
	data.set("branches", [branch])
	return data


func _build_track() -> void:
	var course := _load_course_data()
	_lap_target = course.lap_count
	_course_closed = course.closed_loop
	var built := CourseBuilder.build(self, course)
	_track_points = built.main_path
	_start_line_pos = built.start_line_pos
	_start_line_forward = built.start_line_forward
	if built.main_widths.size() > 0:
		_start_gate_width = built.main_widths[0]
	_course_min_y = built.course_min_y
	_course_path.setup(built.main_path, built.main_widths)
	_setup_checkpoints(course)
	_add_start_finish()
	_minimap_branches = built.branch_paths


func _add_start_finish() -> void:
	_add_marker(_start_line_pos + Vector3(0, 0.05, 0), Color(0.2, 0.75, 0.35), "スタート")
	_add_marker(
		_start_line_pos + _start_line_forward * 2.5 + Vector3(0, 0.05, 0),
		Color(0.85, 0.85, 0.2),
		"ゴール線",
	)
	if not _cp_orders.is_empty():
		_add_checkpoint_visuals()
		return

	var fwd := _start_line_forward
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		fwd = Vector3(0, 0, -1)
	fwd = fwd.normalized()
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var gate := Area3D.new()
	gate.name = "LapGate"
	gate.monitoring = true
	gate.monitorable = false
	var gate_w: float = maxf(_start_gate_width - 1.0, 6.0)
	var gate_h: float = LAP_GATE_BELOW + LAP_GATE_ABOVE
	gate.basis = Basis(side, Vector3.UP, fwd)
	gate.position = _start_line_pos + fwd * (LAP_GATE_DEPTH * 0.5 + 3.0)
	gate.position.y = _start_line_pos.y - LAP_GATE_BELOW + gate_h * 0.5
	var gate_shape := CollisionShape3D.new()
	var gate_box := BoxShape3D.new()
	gate_box.size = Vector3(gate_w, gate_h, LAP_GATE_DEPTH)
	gate_shape.shape = gate_box
	gate.add_child(gate_shape)

	var gate_vis := MeshInstance3D.new()
	var vis_box := BoxMesh.new()
	vis_box.size = gate_box.size
	gate_vis.mesh = vis_box
	var gate_mat := StandardMaterial3D.new()
	gate_mat.albedo_color = Color(0.25, 0.88, 0.42, 0.2)
	gate_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gate_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	gate_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gate_vis.material_override = gate_mat
	gate.add_child(gate_vis)
	_lap_gate = gate
	add_child(gate)


func _add_marker(pos: Vector3, color: Color, label_text: String) -> void:
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(_start_gate_width - 1.5, 0.08, 2.0)
	mesh_inst.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	add_child(mesh_inst)

	var label := Label3D.new()
	label.text = label_text
	label.font_size = 48
	label.position = pos + Vector3(0, 1.4, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)


func _spawn_field() -> void:
	var travel := _flat_forward()
	var side := Vector3(travel.z, 0.0, -travel.x)
	var yaw := atan2(-travel.x, -travel.z)
	var player_name := str(Catalog.find_character(GameState.selected_character_id).get("name", "プレイヤー"))
	var player_pos := _grid_position(0, travel, side)
	_player = await _make_boat(
		GameState.selected_character_id,
		GameState.selected_machine_id,
		player_pos,
		yaw,
		true,
	)
	_add_entry(_player, player_name, true, 0.0)
	var cpu_ids := _cpu_character_ids()
	var others: Array[Node3D] = []
	for i in cpu_ids.size():
		var color := _cpu_color(i)
		var boat := await _make_boat(cpu_ids[i], "boat", _grid_position(i + 1, travel, side), yaw, false)
		boat.configure_as_cpu(CPU_CRUISE[i % CPU_CRUISE.size()])
		var driver := CpuDriver.new()
		driver.setup(_course_path, CPU_OFFSET[i % CPU_OFFSET.size()], CPU_CHARGE[i % CPU_CHARGE.size()])
		boat.cpu_driver = driver
		var cpu_name := str(Catalog.find_character(cpu_ids[i]).get("name", "CPU"))
		boat.add_name_label(cpu_name, color)
		boat.set_meta("minimap_color", color)
		var entry := _add_entry(boat, cpu_name, false, CPU_DASH[i % CPU_DASH.size()])
		entry.start_dash = CPU_DASH[i % CPU_DASH.size()]
		others.append(boat)
	_update_status_hud()
	if _minimap != null:
		_minimap.set_player(_player)
		_minimap.set_others(others)


func _make_boat(
	character_id: String,
	machine_id: String,
	pos: Vector3,
	yaw: float,
	with_camera: bool,
) -> PlayerBoat:
	var boat := PlayerBoat.new()
	boat.position = pos
	boat.rotation.y = yaw
	add_child(boat)
	await boat.setup(character_id, machine_id, with_camera)
	boat.configure_respawn_bounds(_course_min_y, boat.global_position, boat.rotation.y)
	boat.register_boost_zones(get_node_or_null("BoostZones"))
	boat.add_boost_zones(get_node_or_null("SurfaceBoosts"))
	boat.register_jump_pads(get_node_or_null("JumpPads"))
	boat.set_can_drive(false)
	return boat


func _add_entry(body: PlayerBoat, racer_name: String, is_player: bool, start_dash: float) -> RaceEntry:
	var entry := RaceEntry.new()
	entry.body = body
	entry.racer_name = racer_name
	entry.is_player = is_player
	entry.start_dash = start_dash
	_entries.append(entry)
	return entry


func _cpu_color(index: int) -> Color:
	match posmod(index, 5):
		0:
			return Color(0.35, 0.78, 1.0)
		1:
			return Color(0.45, 0.95, 0.5)
		2:
			return Color(0.98, 0.78, 0.28)
		3:
			return Color(0.72, 0.48, 0.98)
		_:
			return Color(0.98, 0.55, 0.78)


func _cpu_character_ids() -> Array[String]:
	var ids: Array[String] = []
	var player_id := GameState.selected_character_id
	for item in Catalog.CHARACTERS:
		var id := str(item.get("id", ""))
		if id == "" or id == player_id:
			continue
		ids.append(id)
		if ids.size() >= CPU_COUNT:
			break
	return ids


func _flat_forward() -> Vector3:
	var travel := _start_line_forward
	travel.y = 0.0
	if travel.length_squared() < 0.0001:
		return Vector3(0, 0, -1)
	return travel.normalized()


func _grid_position(index: int, travel: Vector3, side: Vector3) -> Vector3:
	var row := index / 2
	var col := index % 2
	var lateral := -2.2 if col == 0 else 2.2
	var back := 5.0 + float(row) * 4.6
	var pos := _start_line_pos - travel * back + side * lateral
	pos.y = _start_line_pos.y + 0.65
	return pos


func _start_field() -> void:
	for entry in _entries:
		if entry.finished or entry.body == null:
			continue
		if not entry.is_player:
			entry.body.arm_start_dash(entry.start_dash)
		entry.body.set_can_drive(true)


func _update_status_hud() -> void:
	_hud_status.text = "%s / %s / %s" % [
		Catalog.find_character(GameState.selected_character_id).name,
		Catalog.find_machine(GameState.selected_machine_id).name,
		Catalog.find_course(GameState.selected_course_id).name,
	]
	_update_lap_hud()
	_update_place_hud()


func _update_lap_hud() -> void:
	if _hud_lap == null:
		return
	_hud_lap.text = "周回: %d / %d" % [_laps_completed, _lap_target]
	_update_passed_hud()


func _update_passed_hud() -> void:
	if _hud_passed == null:
		return
	if _cp_orders.is_empty():
		_hud_passed.text = "通過した判定: なし"
		return
	var entry := _player_entry()
	var count := 0
	if entry != null:
		count = clampi(entry.cp_step, 0, _cp_orders.size())
	if count == 0:
		_hud_passed.text = "通過した判定:"
		return
	var numbers: PackedStringArray = PackedStringArray()
	for i in count:
		numbers.append(str(_cp_orders[i]))
	_hud_passed.text = "通過した判定: %s" % "  ".join(numbers)


func _update_place_hud() -> void:
	if _hud_place == null or _entries.is_empty():
		return
	var player_entry := _player_entry()
	if player_entry == null:
		return
	_hud_place.text = "順位: %d / %d" % [_place_of(player_entry), _entries.size()]
	if _hud_order == null:
		return
	var lines: PackedStringArray = PackedStringArray()
	var ranked := _ranked_entries()
	for i in ranked.size():
		var entry := ranked[i]
		var mark := "  自分" if entry.is_player else ""
		lines.append("%d  %s%s" % [i + 1, entry.racer_name, mark])
	_hud_order.text = "\n".join(lines)


func _run_countdown() -> void:
	var center_cursor := GameState.race_quit_scene == "res://ui/course_editor.tscn"
	if center_cursor:
		await _center_steer_cursor()
	var steps: Array[String] = ["3", "2", "1", "GO!"]
	var hold: Array[float] = [1.0, 1.0, 1.0, 0.65]
	for i in range(steps.size()):
		var is_go: bool = steps[i] == "GO!"
		var count_label: String = steps[i]
		if _player:
			_player.set_countdown_charge(count_label == "2" or count_label == "1")
		if is_go and center_cursor:
			await _center_steer_cursor()
		_countdown_label.text = count_label
		_countdown_label.visible = true
		var font_size := 108 if count_label != "GO!" else 92
		_countdown_label.add_theme_font_size_override("font_size", font_size)
		_countdown_label.modulate = Color(1.0, 1.0, 1.0, 1.0)
		if is_go and _player:
			_player.set_countdown_charge(false)
			_start_field()
		await get_tree().create_timer(hold[i]).timeout
	_countdown_label.visible = false


func _center_steer_cursor() -> void:
	var viewport := get_viewport()
	if viewport == null:
		return
	viewport.warp_mouse(SteerTuning.viewport_center(viewport))
	await get_tree().process_frame
	viewport = get_viewport()
	if viewport == null:
		return
	viewport.warp_mouse(SteerTuning.viewport_center(viewport))


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 20)
	root.add_theme_constant_override("margin_right", 20)
	root.add_theme_constant_override("margin_top", 16)
	root.add_theme_constant_override("margin_bottom", 16)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vbox)

	_hud_status = Label.new()
	_hud_status.add_theme_font_size_override("font_size", 22)
	_hud_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_hud_status)

	_hud_lap = Label.new()
	_hud_lap.add_theme_font_size_override("font_size", 22)
	_hud_lap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_hud_lap)

	_hud_passed = Label.new()
	_hud_passed.add_theme_font_size_override("font_size", 22)
	_hud_passed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud_passed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_passed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_hud_passed)

	_hud_place = Label.new()
	_hud_place.add_theme_font_size_override("font_size", 22)
	_hud_place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_hud_place)

	_hud_order = Label.new()
	_hud_order.add_theme_font_size_override("font_size", 18)
	_hud_order.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_hud_order)

	var debug_hit := CheckBox.new()
	debug_hit.text = "当たり判定を表示"
	debug_hit.button_pressed = GameState.debug_show_collision
	debug_hit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	debug_hit.toggled.connect(_on_collision_debug_toggled)
	vbox.add_child(debug_hit)

	var corner := HBoxContainer.new()
	corner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	corner.offset_left = -280.0
	corner.offset_top = 8.0
	corner.offset_right = -12.0
	corner.offset_bottom = 36.0
	corner.alignment = BoxContainer.ALIGNMENT_END
	corner.add_theme_constant_override("separation", 8)
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(corner)

	var quit_btn := Button.new()
	quit_btn.add_theme_font_size_override("font_size", 14)
	quit_btn.custom_minimum_size = Vector2(132, 28)
	quit_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	if GameState.race_quit_scene != "":
		quit_btn.text = "エディタへ戻る"
	else:
		quit_btn.text = "レースをやめる"
	quit_btn.pressed.connect(_on_quit_race_pressed)
	corner.add_child(quit_btn)

	if GameState.race_quit_scene != "":
		var title_btn := Button.new()
		title_btn.text = "タイトルへ"
		title_btn.add_theme_font_size_override("font_size", 14)
		title_btn.custom_minimum_size = Vector2(96, 28)
		title_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		title_btn.pressed.connect(_on_quit_to_title_pressed)
		corner.add_child(title_btn)

	var minimap_top := 44.0

	var minimap_panel := PanelContainer.new()
	minimap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap_panel.offset_left = -226
	minimap_panel.offset_top = minimap_top
	minimap_panel.offset_right = -12
	minimap_panel.offset_bottom = minimap_top + 214.0
	layer.add_child(minimap_panel)

	var minimap_margin := MarginContainer.new()
	minimap_margin.add_theme_constant_override("margin_left", 6)
	minimap_margin.add_theme_constant_override("margin_right", 6)
	minimap_margin.add_theme_constant_override("margin_top", 6)
	minimap_margin.add_theme_constant_override("margin_bottom", 6)
	minimap_panel.add_child(minimap_margin)

	_minimap = RaceMinimap.new()
	_minimap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_minimap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	minimap_margin.add_child(_minimap)
	_minimap.configure_track(
		_track_points,
		_start_line_pos,
		_start_line_forward,
		_start_gate_width,
		_minimap_branches,
	)
	layer.move_child(minimap_panel, -1)

	var steer_hud := Control.new()
	steer_hud.set_script(load("res://race/steer_hud.gd"))
	steer_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	steer_hud.offset_right = 0
	steer_hud.offset_bottom = 0
	layer.add_child(steer_hud)

	var speed_box := MarginContainer.new()
	speed_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	speed_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	speed_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	speed_box.add_theme_constant_override("margin_right", 24)
	speed_box.add_theme_constant_override("margin_bottom", 20)
	speed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(speed_box)

	var speed_panel := PanelContainer.new()
	speed_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_box.add_child(speed_panel)

	var speed_margin := MarginContainer.new()
	speed_margin.add_theme_constant_override("margin_left", 16)
	speed_margin.add_theme_constant_override("margin_right", 16)
	speed_margin.add_theme_constant_override("margin_top", 10)
	speed_margin.add_theme_constant_override("margin_bottom", 10)
	speed_panel.add_child(speed_margin)

	var speed_col := VBoxContainer.new()
	speed_col.add_theme_constant_override("separation", 8)
	speed_margin.add_child(speed_col)

	_brake_charge_hud = Control.new()
	_brake_charge_hud.set_script(load("res://race/brake_charge_hud.gd"))
	_brake_charge_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brake_charge_hud.custom_minimum_size = Vector2(196, 92)
	speed_col.add_child(_brake_charge_hud)

	_hud_speed = Label.new()
	_hud_speed.text = "0 km/h"
	_hud_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud_speed.add_theme_font_size_override("font_size", 32)
	speed_col.add_child(_hud_speed)

	var countdown_center := CenterContainer.new()
	countdown_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	countdown_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(countdown_center)

	_countdown_label = Label.new()
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_label.add_theme_font_size_override("font_size", 108)
	_countdown_label.visible = false
	countdown_center.add_child(_countdown_label)

	_goal_panel = PanelContainer.new()
	_goal_panel.visible = false
	_goal_panel.set_anchors_preset(Control.PRESET_CENTER)
	_goal_panel.custom_minimum_size = Vector2(360, 180)
	layer.add_child(_goal_panel)

	var goal_margin := MarginContainer.new()
	goal_margin.add_theme_constant_override("margin_left", 24)
	goal_margin.add_theme_constant_override("margin_right", 24)
	goal_margin.add_theme_constant_override("margin_top", 24)
	goal_margin.add_theme_constant_override("margin_bottom", 24)
	_goal_panel.add_child(goal_margin)

	var goal_col := VBoxContainer.new()
	goal_col.add_theme_constant_override("separation", 16)
	goal_margin.add_child(goal_col)

	_goal_label = Label.new()
	_goal_label.text = "ゴール！"
	_goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_goal_label.add_theme_font_size_override("font_size", 40)
	goal_col.add_child(_goal_label)

	var again := Button.new()
	again.text = "タイトルにもどる"
	again.custom_minimum_size = Vector2(0, 48)
	again.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://ui/title.tscn")
	)
	goal_col.add_child(again)

	_update_lap_hud()


func _process(_delta: float) -> void:
	if _player == null:
		return
	if _player.has_method("display_speed"):
		_hud_speed.text = "%d km/h" % int(round(_player.display_speed()))
	else:
		_hud_speed.text = "%d km/h" % int(round(_player.velocity.length() * 4.2))
	_update_place_hud()
	_update_passed_hud()
	if _brake_charge_hud != null and _player.has_method("brake_charge_ratio"):
		var ch := float(_player.brake_charge_ratio())
		var kmh := 0.0
		if _player.has_method("brake_release_kmh"):
			kmh = float(_player.brake_release_kmh())
		if _brake_charge_hud.has_method("set_charge"):
			if ch < 0.02:
				_brake_charge_hud.call("set_idle")
			else:
				_brake_charge_hud.call("set_charge", ch, kmh)


func _on_quit_race_pressed() -> void:
	var path := GameState.race_quit_scene
	if path == "":
		path = "res://ui/title.tscn"
	GameState.race_quit_scene = ""
	if _player:
		_stop_field()
	get_tree().change_scene_to_file(path)


func _on_quit_to_title_pressed() -> void:
	GameState.race_quit_scene = ""
	if _player:
		_stop_field()
	get_tree().change_scene_to_file("res://ui/title.tscn")


func _setup_checkpoints(course: CourseData) -> void:
	_checkpoints.clear()
	_cp_orders.clear()
	if course == null:
		return
	var seen := {}
	for gate in course.checkpoints:
		if gate == null or gate.half_width <= 0.2:
			continue
		_checkpoints.append(gate)
		seen[gate.order] = true
	var orders: Array[int] = []
	for key in seen.keys():
		orders.append(int(key))
	orders.sort()
	_cp_orders = orders


func _add_checkpoint_visuals() -> void:
	for gate in _checkpoints:
		var fwd_xz := gate.forward()
		var side_xz := gate.right()
		var fwd := Vector3(fwd_xz.x, 0.0, fwd_xz.y)
		var side := Vector3(side_xz.x, 0.0, side_xz.y)
		var body := MeshInstance3D.new()
		var box := BoxMesh.new()
		var gate_height := 20.0
		box.size = Vector3(gate.half_width * 2.0, gate_height, 0.35)
		body.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.95, 0.86, 0.2, 0.45)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		body.material_override = mat
		body.position = Vector3(gate.center.x, gate.deck_y, gate.center.y)
		body.basis = Basis(side, Vector3.UP, fwd)
		add_child(body)
		var label := Label3D.new()
		label.text = str(gate.order)
		label.font_size = 48
		label.modulate = Color(1.0, 0.95, 0.7)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = Vector3(gate.center.x, gate.deck_y + 3.8, gate.center.y)
		label.outline_size = 10
		add_child(label)


func _stop_field() -> void:
	for entry in _entries:
		if entry.body != null:
			entry.body.set_can_drive(false)


func _physics_process(delta: float) -> void:
	if _entries.is_empty():
		return
	for entry in _entries:
		if entry.finished or entry.body == null:
			continue
		entry.path_along = _course_path.follow(entry.path_along, entry.body.global_position)
		if not _cp_orders.is_empty():
			_update_checkpoint_lap(entry, delta)
		elif _lap_gate != null:
			_update_gate_lap(entry, delta)


func _update_gate_lap(entry: RaceEntry, delta: float) -> void:
	var body := entry.body
	if body.can_drive:
		entry.lap_travel += body.velocity.length() * delta
		if entry.lap_travel >= LAP_ARM_TRAVEL:
			entry.lap_ready = true
	var inside := _lap_gate.overlaps_body(body)
	if inside and not entry.was_inside and entry.lap_ready and body.can_drive:
		_complete_lap(entry)
	entry.was_inside = inside


func _update_checkpoint_lap(entry: RaceEntry, delta: float) -> void:
	var body := entry.body
	var curr := Vector2(body.global_position.x, body.global_position.z)
	if not body.can_drive:
		entry.prev = curr
		entry.have_prev = true
		return
	if entry.have_prev:
		var prev := entry.prev
		if not (_course_closed and entry.lap_ready):
			_try_cross_checkpoint(entry, prev, curr)
		if _course_closed and entry.lap_ready and _crossed_goal_line(prev, curr, body.global_position.y):
			entry.cp_step = 0
			_complete_lap(entry)
	entry.prev = curr
	entry.have_prev = true
	if not _course_closed and _cp_orders.size() == 1:
		entry.lap_travel += body.velocity.length() * delta
		if entry.lap_travel >= LAP_ARM_TRAVEL:
			entry.lap_ready = true


func _try_cross_checkpoint(entry: RaceEntry, prev: Vector2, curr: Vector2) -> void:
	if _course_closed and entry.lap_ready:
		return
	if entry.cp_step < 0 or entry.cp_step >= _cp_orders.size():
		entry.cp_step = 0
	var needed := _cp_orders[entry.cp_step]
	if not _course_closed and _cp_orders.size() == 1 and not entry.lap_ready:
		return
	for gate in _checkpoints:
		if gate == null or gate.order != needed:
			continue
		var fwd := gate.forward()
		var prev_f := (prev - gate.center).dot(fwd)
		var curr_f := (curr - gate.center).dot(fwd)
		if prev_f >= 0.0 or curr_f < 0.0:
			continue
		var denom := prev_f - curr_f
		if absf(denom) < 0.0001:
			continue
		var hit := prev.lerp(curr, prev_f / denom)
		if absf((hit - gate.center).dot(gate.side())) > gate.half_width + 1.5:
			continue
		entry.cp_step += 1
		if entry.cp_step >= _cp_orders.size():
			if _course_closed:
				entry.lap_ready = true
			else:
				entry.cp_step = 0
				_complete_lap(entry)
		return


func _crossed_goal_line(prev: Vector2, curr: Vector2, body_y: float) -> bool:
	var travel := _start_line_forward
	travel.y = 0.0
	if travel.length_squared() < 0.0001:
		travel = Vector3(0, 0, -1)
	travel = travel.normalized()
	var line_pos := _start_line_pos + travel * 2.5
	if absf(body_y - line_pos.y) > CourseBuilder.DECK_GAP:
		return false
	var fwd := Vector2(travel.x, travel.z)
	var side := Vector2(fwd.y, -fwd.x)
	var origin := Vector2(line_pos.x, line_pos.z)
	var prev_f := (prev - origin).dot(fwd)
	var curr_f := (curr - origin).dot(fwd)
	if prev_f >= 0.0 or curr_f < 0.0:
		return false
	var denom := prev_f - curr_f
	if absf(denom) < 0.0001:
		return false
	var hit := prev.lerp(curr, prev_f / denom)
	var half := maxf(_start_gate_width * 0.5, 3.0)
	return absf((hit - origin).dot(side)) <= half + 1.5


func _complete_lap(entry: RaceEntry) -> void:
	if entry.finished:
		return
	entry.lap_ready = false
	entry.lap_travel = 0.0
	entry.laps += 1
	if entry.is_player:
		_laps_completed = entry.laps
		_update_lap_hud()
	if entry.laps < _lap_target:
		return
	entry.finished = true
	entry.place = _next_place
	_next_place += 1
	entry.body.finished = true
	if entry.is_player:
		_finished = true
		if _goal_label:
			_goal_label.text = "%d位でゴール！" % entry.place
		if _goal_panel:
			_goal_panel.visible = true


func _player_entry() -> RaceEntry:
	for entry in _entries:
		if entry.is_player:
			return entry
	return null


func _place_of(entry: RaceEntry) -> int:
	var better := 0
	for other in _entries:
		if other == entry:
			continue
		if _is_ahead(other, entry):
			better += 1
	return better + 1


func _ranked_entries() -> Array[RaceEntry]:
	var ranked: Array[RaceEntry] = []
	for entry in _entries:
		ranked.append(entry)
	ranked.sort_custom(func(a: RaceEntry, b: RaceEntry) -> bool:
		return _is_ahead(a, b)
	)
	return ranked


func _is_ahead(a: RaceEntry, b: RaceEntry) -> bool:
	if a.finished and b.finished:
		return a.place < b.place
	if a.finished != b.finished:
		return a.finished
	return _score(a) > _score(b)


func _score(entry: RaceEntry) -> float:
	var along := entry.path_along
	var gate_span := _course_path.length + 50.0
	return float(entry.laps) * 1000000.0 + float(entry.cp_step) * gate_span + along


func _on_collision_debug_toggled(enabled: bool) -> void:
	GameState.debug_show_collision = enabled
	_apply_collision_debug()


func _apply_collision_debug() -> void:
	CollisionDebug.set_enabled(self, GameState.debug_show_collision)
