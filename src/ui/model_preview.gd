extends SubViewportContainer

const ROTATE_SPEED := 1.1
const COURSE_KEY := ":course"

# 中央に置いたあと、モデルだけをこの分だけ動かします。カメラは動きません。
# Y を大きくすると画面内で上にずれます。20 のように大きい値だと画面の外に出ます。
const CHARACTER_MODEL_OFFSET := Vector3(0.0, -0.5, 0.0)
const MACHINE_PREVIEW_SCALE := 3.6

var _viewport: SubViewport
var _world_root: Node3D
var _pivot: Node3D
var _camera: Camera3D
var _model: Node3D
var _placeholder: MeshInstance3D
var _wanted_path: String = ""
var _wanted_offset: Vector3 = Vector3.ZERO
var _wanted_rider_path: String = ""
var _shown_path: String = ""
var _shown_offset: Vector3 = Vector3.ZERO
var _shown_rider_path: String = ""
var _busy: bool = false
var _leaving_tree: bool = false


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.handle_input_locally = false
	_viewport.gui_disable_input = true
	_viewport.size = Vector2i(640, 640)
	add_child(_viewport)

	_world_root = Node3D.new()
	_viewport.add_child(_world_root)

	var world_env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.78, 0.84, 0.90)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.92, 0.94, 0.97)
	environment.ambient_light_energy = 0.95
	world_env.environment = environment
	_world_root.add_child(world_env)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 35, 0)
	light.light_energy = 1.35
	_world_root.add_child(light)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, -130, 0)
	fill.light_energy = 0.55
	_world_root.add_child(fill)

	_pivot = Node3D.new()
	_world_root.add_child(_pivot)

	_camera = Camera3D.new()
	_camera.current = true
	_camera.fov = 35.0
	_world_root.add_child(_camera)
	_place_camera(1.2)

	_placeholder = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(4, 0.2, 8)
	_placeholder.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.72, 0.62, 0.45)
	_placeholder.material_override = mat
	_placeholder.visible = false
	_pivot.add_child(_placeholder)
	tree_exiting.connect(func() -> void: _leaving_tree = true)


func _process(delta: float) -> void:
	if _pivot:
		_pivot.rotate_y(delta * ROTATE_SPEED)


func request_scene(path: String, model_offset: Vector3) -> void:
	_wanted_path = path
	_wanted_offset = model_offset
	_wanted_rider_path = ""
	_ensure_drain()


func request_machine_with_rider(machine_path: String, character_path: String) -> void:
	_wanted_path = machine_path
	_wanted_offset = Vector3.ZERO
	_wanted_rider_path = character_path
	_ensure_drain()


func request_course() -> void:
	_wanted_path = COURSE_KEY
	_wanted_offset = Vector3.ZERO
	_wanted_rider_path = ""
	_ensure_drain()


func _ensure_drain() -> void:
	if _busy or _leaving_tree or not is_inside_tree():
		return
	_busy = true
	_drain()


func _drain() -> void:
	while (
		_wanted_path != _shown_path
		or _wanted_offset != _shown_offset
		or _wanted_rider_path != _shown_rider_path
	):
		if _leaving_tree or not is_inside_tree():
			break
		var path := _wanted_path
		var offset := _wanted_offset
		var rider_path := _wanted_rider_path
		if path == COURSE_KEY:
			_show_course_now()
			_shown_path = COURSE_KEY
			_shown_offset = Vector3.ZERO
			_shown_rider_path = ""
			continue
		var built: Node3D
		if rider_path != "":
			built = await _build_machine_with_rider(path, rider_path)
		else:
			built = await _build_model(path, offset)
		# A newer request arrived while this one was loading. Drop it and continue.
		if (
			path != _wanted_path
			or offset != _wanted_offset
			or rider_path != _wanted_rider_path
		):
			_free_node(built)
			continue
		if built == null:
			_shown_path = path
			_shown_offset = offset
			_shown_rider_path = rider_path
			continue
		_swap_model(built)
		_shown_path = path
		_shown_offset = offset
		_shown_rider_path = rider_path
	_busy = false


func _await_preview_frames(count: int) -> bool:
	for _i in count:
		if _leaving_tree or not is_inside_tree():
			return false
		var tree := get_tree()
		if tree == null:
			return false
		await tree.process_frame
	return not _leaving_tree and is_inside_tree()


func _instantiate_scene_root(path: String) -> Node3D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = load(path)
	if packed == null:
		return null
	var node := packed.instantiate()
	if node is Node3D:
		return node as Node3D
	var wrapper := Node3D.new()
	wrapper.add_child(node)
	return wrapper


func _build_model(path: String, offset: Vector3) -> Node3D:
	var model := _instantiate_scene_root(path)
	if model == null:
		push_warning("Preview missing scene: %s" % path)
		return null
	# Keep the previous model on screen. This one stays hidden until it is framed.
	model.visible = false
	_pivot.add_child(model)
	if not await _await_preview_frames(2):
		_free_node(model)
		return null
	if not is_instance_valid(model):
		return null
	var aabb := ModelUtil.local_aabb(model, _pivot)
	# Put the mesh center on the origin, then move ONLY the mesh by the offset.
	# The camera stays aimed at the origin, so the offset is visible.
	model.position = -aabb.get_center() + offset
	var radius := maxf(aabb.size.length() * 0.5, 0.4)
	_place_camera(radius)
	model.visible = true
	return model


func _build_machine_with_rider(machine_path: String, character_path: String) -> Node3D:
	var assembly := Node3D.new()
	assembly.visible = false
	_pivot.add_child(assembly)

	var machine := _instantiate_scene_root(machine_path)
	if machine == null:
		push_warning("Preview missing machine: %s" % machine_path)
		_free_node(assembly)
		return null

	assembly.add_child(machine)
	machine.scale = Vector3.ONE * MACHINE_PREVIEW_SCALE

	var rider := _instantiate_scene_root(character_path)
	if rider:
		assembly.add_child(rider)

	if not await _await_preview_frames(2):
		_free_node(assembly)
		return null
	if not is_instance_valid(assembly):
		return null

	if rider:
		ModelUtil.place_rider_on_vehicle(machine, rider, assembly)

	var aabb := ModelUtil.local_aabb(assembly, _pivot)
	assembly.position = -aabb.get_center()
	var radius := maxf(aabb.size.length() * 0.5, 0.5)
	_place_camera(radius)
	assembly.visible = true
	return assembly


func _swap_model(next_model: Node3D) -> void:
	var previous := _model
	_model = next_model
	_placeholder.visible = false
	_free_node(previous)


func _show_course_now() -> void:
	_free_node(_model)
	_model = null
	_placeholder.visible = true
	_place_camera(2.0)


func _place_camera(radius: float) -> void:
	var distance := clampf(radius / tan(deg_to_rad(_camera.fov * 0.5)) * 1.25, 1.5, 40.0)
	_camera.position = Vector3(distance * 0.45, radius * 0.35, distance)
	_camera.look_at(Vector3.ZERO)


func _free_node(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()
