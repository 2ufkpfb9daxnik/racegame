extends CharacterBody3D

const MAX_SPEED := 18.0
const ACCEL := 22.0
const BRAKE := 28.0
const TURN_SPEED := 2.4
const DRAG := 4.0

var finished: bool = false
var _visual_root: Node3D
var _camera: Camera3D


func setup(character_id: String, machine_id: String) -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "Visual"
	add_child(_visual_root)

	var machine_path := Catalog.machine_scene_path(machine_id)
	var character_path := Catalog.character_scene_path(character_id)
	var machine := _instantiate_scene(machine_path)
	var rider := _instantiate_scene(character_path)
	if machine:
		_visual_root.add_child(machine)
	if rider:
		_visual_root.add_child(rider)

	# Wait one frame so imported meshes have valid transforms/AABBs.
	await get_tree().process_frame
	if machine and rider:
		ModelUtil.place_rider_on_vehicle(machine, rider, _visual_root)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	if machine:
		var aabb := ModelUtil.local_aabb(machine, _visual_root)
		shape.size = Vector3(maxf(aabb.size.x, 1.0), maxf(aabb.size.y, 0.6), maxf(aabb.size.z, 1.5))
		collision.position = aabb.get_center()
	else:
		shape.size = Vector3(1.5, 0.8, 3.0)
		collision.position = Vector3(0, 0.4, 0)
	collision.shape = shape
	add_child(collision)

	_camera = Camera3D.new()
	_camera.current = true
	add_child(_camera)
	_camera.position = Vector3(0.0, 4.5, 8.5)
	_camera.look_at(global_position + Vector3(0, 1.2, -4.0))


func _instantiate_scene(path: String) -> Node3D:
	if path == "" or not ResourceLoader.exists(path):
		push_warning("Missing scene: %s" % path)
		return null
	var packed: PackedScene = load(path)
	var node := packed.instantiate()
	if node is Node3D:
		return node as Node3D
	var wrapper := Node3D.new()
	wrapper.add_child(node)
	return wrapper


func _physics_process(delta: float) -> void:
	if finished:
		velocity = velocity.move_toward(Vector3.ZERO, BRAKE * delta)
		move_and_slide()
		_update_camera()
		return

	var throttle := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		throttle += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		throttle -= 0.55

	var turn := 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		turn += 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		turn -= 1.0

	if absf(velocity.length()) > 0.4 or throttle > 0.0:
		rotate_y(turn * TURN_SPEED * delta)

	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()

	if throttle > 0.0:
		velocity += forward * ACCEL * throttle * delta
	elif throttle < 0.0:
		velocity += forward * BRAKE * throttle * delta
	else:
		velocity = velocity.move_toward(Vector3.ZERO, DRAG * delta)

	if velocity.length() > MAX_SPEED:
		velocity = velocity.normalized() * MAX_SPEED

	velocity.y = 0.0
	move_and_slide()
	_update_camera()


func _update_camera() -> void:
	if _camera == null:
		return
	var target := global_position + Vector3(0, 1.4, 0)
	var desired := global_position + global_transform.basis * Vector3(0.0, 4.2, 8.0)
	_camera.global_position = _camera.global_position.lerp(desired, 0.12)
	_camera.look_at(target)
