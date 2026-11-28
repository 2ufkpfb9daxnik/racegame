extends Node3D

var _player: CharacterBody3D
var _hud_speed: Label
var _hud_status: Label
var _hud_lap: Label
var _brake_charge_hud: Control
var _goal_panel: PanelContainer
var _countdown_label: Label
var _goal_label: Label
var _minimap: RaceMinimap
var _finished: bool = false
var _laps_completed: int = 0
var _lap_ready: bool = false
var _lap_inside: bool = false
var _lap_travel: float = 0.0
var _lap_gate: Area3D
var _lap_target: int = 3
var _start_line_pos: Vector3 = Vector3.ZERO
var _start_line_forward: Vector3 = Vector3(0, 0, -1)
var _track_points: PackedVector3Array = PackedVector3Array()
var _minimap_branches: Array[PackedVector3Array] = []
var _start_gate_width: float = 12.0
var _course_min_y: float = -4.0
const LAP_GATE_DEPTH := 12.0
const LAP_ARM_TRAVEL := 40.0
const LAP_GATE_BELOW := 6.0
const LAP_GATE_ABOVE := 12.0


func _ready() -> void:
	_build_world()
	_build_track()
	_build_hud()
	await _spawn_player()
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
	var shortcut: Resource = load("res://race/course_branch_data.gd").new()
	shortcut.set("is_shortcut", true)
	shortcut.set(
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
	shortcut.set("widths", PackedFloat32Array([6, 5, 6, 8]))
	data.set("branches", [shortcut])
	return data


func _build_track() -> void:
	var course := _load_course_data()
	_lap_target = course.lap_count
	var built := CourseBuilder.build(self, course)
	_track_points = built.main_path
	_start_line_pos = built.start_line_pos
	_start_line_forward = built.start_line_forward
	if built.main_widths.size() > 0:
		_start_gate_width = built.main_widths[0]
	_course_min_y = built.course_min_y
	_add_start_finish()
	_minimap_branches = built.branch_paths


func _add_start_finish() -> void:
	_add_marker(_start_line_pos + Vector3(0, 0.05, 0), Color(0.2, 0.75, 0.35), "スタート")
	_add_marker(
		_start_line_pos + _start_line_forward * 2.5 + Vector3(0, 0.05, 0),
		Color(0.85, 0.85, 0.2),
		"ゴール線",
	)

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


func _spawn_player() -> void:
	var script := load("res://race/player_boat.gd")
	_player = CharacterBody3D.new()
	_player.set_script(script)
	var spawn := _start_line_pos - _start_line_forward * 5.0
	spawn.y = _start_line_pos.y + 0.65
	_player.position = spawn
	# 移動方向は -basis.z。atan2(x, z) のままだと矢印と 180 度逆を向く。
	var travel := _start_line_forward
	travel.y = 0.0
	if travel.length_squared() < 0.0001:
		travel = Vector3(0, 0, -1)
	_player.rotation.y = atan2(-travel.x, -travel.z)
	add_child(_player)
	await _player.setup(GameState.selected_character_id, GameState.selected_machine_id)
	if _player.has_method("configure_respawn_bounds"):
		_player.configure_respawn_bounds(_course_min_y, _player.global_position, _player.rotation.y)
	if _player.has_method("register_boost_zones"):
		_player.register_boost_zones(get_node_or_null("BoostZones"))
	if _player.has_method("add_boost_zones"):
		_player.add_boost_zones(get_node_or_null("SurfaceBoosts"))
	if _player.has_method("register_jump_pads"):
		_player.register_jump_pads(get_node_or_null("JumpPads"))
	_player.set_can_drive(false)
	_update_status_hud()
	if _minimap != null:
		_minimap.set_player(_player)


func _update_status_hud() -> void:
	_hud_status.text = "%s / %s / %s" % [
		Catalog.find_character(GameState.selected_character_id).name,
		Catalog.find_machine(GameState.selected_machine_id).name,
		Catalog.find_course(GameState.selected_course_id).name,
	]
	_update_lap_hud()


func _update_lap_hud() -> void:
	if _hud_lap == null:
		return
	_hud_lap.text = "周回: %d / %d" % [_laps_completed, _lap_target]


func _run_countdown() -> void:
	var center_cursor := GameState.race_quit_scene == "res://ui/course_editor.tscn"
	if center_cursor:
		await _center_steer_cursor()
	var steps: Array[String] = ["3", "2", "1", "GO!"]
	var hold: Array[float] = [1.0, 1.0, 1.0, 0.65]
	for i in range(steps.size()):
		var is_go: bool = steps[i] == "GO!"
		if is_go and center_cursor:
			await _center_steer_cursor()
		_countdown_label.text = steps[i]
		_countdown_label.visible = true
		var font_size := 108 if steps[i] != "GO!" else 92
		_countdown_label.add_theme_font_size_override("font_size", font_size)
		_countdown_label.modulate = Color(1.0, 1.0, 1.0, 1.0)
		if is_go and _player:
			_player.set_can_drive(true)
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
	vbox.add_child(_hud_status)

	_hud_lap = Label.new()
	_hud_lap.add_theme_font_size_override("font_size", 22)
	vbox.add_child(_hud_lap)

	var help := Label.new()
	help.text = "常時アクセル / A・D:ハンドル / 左クリックかJとハンドルが同時ならチャージ / 青線:ショートカット"
	help.add_theme_font_size_override("font_size", 18)
	vbox.add_child(help)

	var debug_hit := CheckBox.new()
	debug_hit.text = "当たり判定を表示"
	debug_hit.button_pressed = GameState.debug_show_collision
	debug_hit.toggled.connect(_on_collision_debug_toggled)
	vbox.add_child(debug_hit)

	var quit_btn := Button.new()
	quit_btn.custom_minimum_size = Vector2(160, 38)
	if GameState.race_quit_scene != "":
		quit_btn.text = "エディタへ戻る"
	else:
		quit_btn.text = "レースをやめる"
	quit_btn.pressed.connect(_on_quit_race_pressed)
	vbox.add_child(quit_btn)

	if GameState.race_quit_scene != "":
		var title_btn := Button.new()
		title_btn.text = "タイトルへ"
		title_btn.custom_minimum_size = Vector2(160, 38)
		title_btn.pressed.connect(_on_quit_to_title_pressed)
		vbox.add_child(title_btn)

	var minimap_panel := PanelContainer.new()
	minimap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap_panel.offset_left = -226
	minimap_panel.offset_top = 12
	minimap_panel.offset_right = -12
	minimap_panel.offset_bottom = 226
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
		_player.set_can_drive(false)
	get_tree().change_scene_to_file(path)


func _on_quit_to_title_pressed() -> void:
	GameState.race_quit_scene = ""
	if _player:
		_player.set_can_drive(false)
	get_tree().change_scene_to_file("res://ui/title.tscn")


func _physics_process(delta: float) -> void:
	if _player == null or _finished or _lap_gate == null:
		return
	if _player.can_drive:
		_lap_travel += _player.velocity.length() * delta
		if _lap_travel >= LAP_ARM_TRAVEL:
			_lap_ready = true
	var inside := _lap_gate.overlaps_body(_player)
	if inside and not _lap_inside and _lap_ready and _player.can_drive:
		_register_lap()
	_lap_inside = inside


func _register_lap() -> void:
	_lap_ready = false
	_lap_travel = 0.0
	_laps_completed += 1
	_update_lap_hud()
	if _laps_completed >= _lap_target:
		_finished = true
		_player.finished = true
		if _goal_label:
			_goal_label.text = "%d周 ゴール！" % _lap_target
		_goal_panel.visible = true


func _on_collision_debug_toggled(enabled: bool) -> void:
	GameState.debug_show_collision = enabled
	_apply_collision_debug()


func _apply_collision_debug() -> void:
	CollisionDebug.set_enabled(self, GameState.debug_show_collision)
