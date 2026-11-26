extends Node3D

const TRACK_LENGTH := 140.0
const TRACK_WIDTH := 14.0

var _player: CharacterBody3D
var _hud_speed: Label
var _hud_status: Label
var _goal_panel: PanelContainer
var _finished: bool = false


func _ready() -> void:
	_build_world()
	_build_track()
	_build_hud()
	await _spawn_player()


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


func _build_track() -> void:
	# Floor
	var floor_body := StaticBody3D.new()
	floor_body.name = "TrackFloor"
	add_child(floor_body)

	var floor_mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(TRACK_WIDTH, 0.4, TRACK_LENGTH)
	floor_mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.72, 0.62, 0.45)
	floor_mesh.material_override = mat
	floor_body.add_child(floor_mesh)

	var floor_collision := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = box.size
	floor_collision.shape = floor_shape
	floor_body.add_child(floor_collision)
	floor_body.position = Vector3(0, -0.2, -TRACK_LENGTH * 0.5)

	# Side rails
	_add_rail(Vector3(-TRACK_WIDTH * 0.5 - 0.25, 0.4, -TRACK_LENGTH * 0.5), Vector3(0.5, 1.0, TRACK_LENGTH))
	_add_rail(Vector3(TRACK_WIDTH * 0.5 + 0.25, 0.4, -TRACK_LENGTH * 0.5), Vector3(0.5, 1.0, TRACK_LENGTH))

	# Start / goal markers
	_add_marker(Vector3(0, 0.05, -4.0), Color(0.2, 0.75, 0.35), "スタート")
	_add_marker(Vector3(0, 0.05, -(TRACK_LENGTH - 6.0)), Color(0.9, 0.25, 0.2), "ゴール")

	var goal := Area3D.new()
	goal.name = "Goal"
	goal.position = Vector3(0, 1.0, -(TRACK_LENGTH - 6.0))
	var goal_shape := CollisionShape3D.new()
	var goal_box := BoxShape3D.new()
	goal_box.size = Vector3(TRACK_WIDTH - 1.0, 3.0, 4.0)
	goal_shape.shape = goal_box
	goal.add_child(goal_shape)
	goal.body_entered.connect(_on_goal_body_entered)
	add_child(goal)

	# Soft walls as static boxes
	_add_wall(Vector3(-TRACK_WIDTH * 0.5 - 0.5, 1.0, -TRACK_LENGTH * 0.5), Vector3(1.0, 2.0, TRACK_LENGTH))
	_add_wall(Vector3(TRACK_WIDTH * 0.5 + 0.5, 1.0, -TRACK_LENGTH * 0.5), Vector3(1.0, 2.0, TRACK_LENGTH))
	_add_wall(Vector3(0, 1.0, 1.0), Vector3(TRACK_WIDTH + 2.0, 2.0, 1.0))
	_add_wall(Vector3(0, 1.0, -TRACK_LENGTH - 1.0), Vector3(TRACK_WIDTH + 2.0, 2.0, 1.0))


func _add_rail(pos: Vector3, size: Vector3) -> void:
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.55, 0.75)
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	add_child(mesh_inst)


func _add_wall(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


func _add_marker(pos: Vector3, color: Color, label_text: String) -> void:
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(TRACK_WIDTH - 1.5, 0.08, 2.0)
	mesh_inst.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	add_child(mesh_inst)

	var label := Label3D.new()
	label.text = label_text
	label.font_size = 64
	label.position = pos + Vector3(0, 1.5, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)


func _spawn_player() -> void:
	var script := load("res://race/player_boat.gd")
	_player = CharacterBody3D.new()
	_player.set_script(script)
	_player.position = Vector3(0, 0.6, -3.0)
	add_child(_player)
	await _player.setup(GameState.selected_character_id, GameState.selected_machine_id)
	_hud_status.text = "%s / %s" % [
		Catalog.find_character(GameState.selected_character_id).name,
		Catalog.find_machine(GameState.selected_machine_id).name,
	]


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

	_hud_speed = Label.new()
	_hud_speed.add_theme_font_size_override("font_size", 20)
	vbox.add_child(_hud_speed)

	var help := Label.new()
	help.text = "WASD / 矢印: 操作"
	help.add_theme_font_size_override("font_size", 18)
	vbox.add_child(help)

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

	var goal_label := Label.new()
	goal_label.text = "ゴール！"
	goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal_label.add_theme_font_size_override("font_size", 40)
	goal_col.add_child(goal_label)

	var again := Button.new()
	again.text = "タイトルにもどる"
	again.custom_minimum_size = Vector2(0, 48)
	again.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://ui/title.tscn")
	)
	goal_col.add_child(again)


func _process(_delta: float) -> void:
	if _player == null:
		return
	_hud_speed.text = "速度: %.1f" % _player.velocity.length()


func _on_goal_body_entered(body: Node3D) -> void:
	if _finished:
		return
	if body != _player:
		return
	_finished = true
	_player.finished = true
	_goal_panel.visible = true
