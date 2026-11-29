extends CharacterBody3D

const SPEED_TO_KMH := 4.2
## 直線の巡航速度。
const CRUISE_KMH := 150.0
const MAX_SPEED := CRUISE_KMH / SPEED_TO_KMH
const ACCEL := 40.0
const BOOST_ACCEL_MUL := 3.0
## 加速床。巡航より速く、チャージ解放（300 km/h）より遅い。
const BOOST_KMH := 250.0
const BOOST_MAX_SPEED := BOOST_KMH / SPEED_TO_KMH
## 加速床を出たあと、巡航まで戻す速さ（内部速度/秒）
const BOOST_COAST_DECEL := 5.0
const JUMP_PAD_VY := 14.0
const JUMP_PAD_LOCK := 0.45
## 左クリック中、毎秒この分だけ一定で減速する（秒速度）
const BRAKE_DECEL := 22.0
## ブレーキ中に溜まるチャージ（0〜1）。離すと速度に換算して解放する。
const BRAKE_CHARGE_MAX := 1.0
## ボタンと操舵角が同時にあるとき、操舵角いっぱいなら毎秒この割合で溜まる。
const BRAKE_CHARGE_FILL := 0.9
## 1 より大きいほど、浅い操舵ではほとんど溜まらない。いっぱいまで切ったときだけ満タンに近づく。
const CHARGE_TILT_CURVE := 1.65
## この割合より少ないチャージの解放は巡航のままで、直進より速くならない。
const CHARGE_USEFUL_RATIO := 0.4
## ブレーキしてもこれ以下には落ちない
const BRAKE_MIN_KMH := 20.0
const BRAKE_MIN_SPEED := BRAKE_MIN_KMH / SPEED_TO_KMH
## 十分曲がったあとの解放。閾値を超えた瞬間に巡航より速くなり、100% で 300 km/h。
const CHARGE_RELEASE_KMH_TURN := 180.0
const CHARGE_RELEASE_KMH_FULL := 300.0
const CHARGE_RELEASE_CURVE := 0.7
## 巡航を超える解放だけ、この時間だけ速度を維持する。その後は BRAKE_DECEL と同じ割合で巡航まで落とす。
const CHARGE_BURST_HOLD := 1.0
const MAX_WHEEL_ANGLE := deg_to_rad(32.0)
const WHEEL_RESPONSE := 6.5
const MIN_TURN_RADIUS := 26.0
const MIN_DRIVE_FOR_STEER := 0.8
const MAX_YAW_RATE := deg_to_rad(100.0)
const CRUISE_STEER_MUL := 1.2
const MAX_YAW_RATE_BRAKE := deg_to_rad(108.0)
const STEER_LOW_SPEED_SCALE := 0.55
## ブレーキ中はこの割合以上の速度があるときと同等の旋回力を確保する（減速しながら曲がる）
const BRAKE_STEER_SPEED_FLOOR := 0.6
## ブレーキ＋低速ほど旋回半径を小さく（MIN_TURN_RADIUS に掛ける）
const BRAKE_TURN_RADIUS_SCALE := 0.34
const BRAKE_STEER_HIGH := 1.22
const BRAKE_STEER_LOW := 1.85
const VISUAL_BANK := 0.22
const VISUAL_RIDER_LEAN := 0.38
const GRAVITY := 26.0
const GROUND_SNAP := 1.15
## これ以下の段差なら押し上げて乗り越える
const MAX_AUTO_STEP := 1.45
## 前方にこれくらいまでは床がなくても飛び出しを手伝う
const MAX_AUTO_GAP := 7.5
const MAX_BRIDGE_DROP := 4.2
const FLOOR_PROBE_FORWARD := 3.2
const FLOOR_PROBE_UP := 3.0
const FLOOR_PROBE_DOWN := 8.0
const GAP_FALL_SOFTEN := 0.28
const SIDE_COLLISION_RELIEF := 0.82
const RESPAWN_BELOW_COURSE := 7.0
const RESPAWN_BELOW_LOCAL := 5.5
const RESPAWN_AIR_TIME := 1.35
const RESPAWN_COOLDOWN := 0.75
const RESPAWN_BACK_DISTANCE := 12.0
const SAFE_HISTORY_SIZE := 14
const SAFE_RECORD_STEP := 3.0
const RESPAWN_RECOVERY_TIME := 1.25
const RESPAWN_HISTORY_BACK := 5

var finished: bool = false
var can_drive: bool = false
var use_driver_input: bool = false
var cruise_scale: float = 1.0
var driver_steer: float = 0.0
var driver_brake: bool = false
var owns_camera: bool = true
var cpu_driver: RefCounted = null
var _visual_root: Node3D
var _rider: Node3D
var _camera: Camera3D
var _last_steer: float = 0.0
var _wheel_angle: float = 0.0
var _engine_thrust: float = 0.0
var _visual_base_y := PI
var _course_min_y: float = -4.0
var _last_safe_pos := Vector3.ZERO
var _last_safe_yaw: float = 0.0
var _off_track_time: float = 0.0
var _respawn_cooldown: float = 0.0
var _respawn_recovery: float = 0.0
var _safe_history: Array[Vector3] = []
var _safe_yaw_history: Array[float] = []
var _last_record_pos := Vector3.ZERO
var _boost_areas: Array[Area3D] = []
var _jump_areas: Array[Area3D] = []
var _jump_pad_lock: float = 0.0
var _hull_bottom: float = 0.0
var _brake_charge: float = 0.0
var _was_braking: bool = false
var _countdown_charge: bool = false
var _start_dash_speed: float = 0.0
var _start_dash_ratio: float = 0.0
var _charge_burst_time: float = 0.0
var _charge_burst_speed: float = 0.0


func setup(character_id: String, machine_id: String, with_camera: bool = true) -> void:
	owns_camera = with_camera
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
		_rider = rider

	# GLB assets face +Z; movement uses -Z (Godot forward).
	_visual_root.rotation.y = PI

	# Wait one frame so imported meshes have valid transforms/AABBs.
	# Rider is simply stood upright on top of the machine (no seat matching).
	if is_inside_tree():
		var tree := get_tree()
		if tree != null:
			await tree.process_frame
	if machine and rider:
		ModelUtil.place_rider_on_vehicle(machine, rider, _visual_root)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	if machine:
		var aabb := ModelUtil.local_aabb(machine, _visual_root)
		shape.size = (
			Vector3(maxf(aabb.size.x, 1.0), maxf(aabb.size.y, 0.6), maxf(aabb.size.z, 1.5))
			* Vector3(SIDE_COLLISION_RELIEF, 1.0, SIDE_COLLISION_RELIEF)
		)
		collision.position = aabb.get_center()
	else:
		shape.size = Vector3(1.5, 0.8, 3.0)
		collision.position = Vector3(0, 0.4, 0)
	collision.shape = shape
	add_child(collision)
	_hull_bottom = collision.position.y - shape.size.y * 0.5

	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	floor_stop_on_slope = false
	floor_snap_length = GROUND_SNAP
	floor_max_angle = deg_to_rad(66.0)
	floor_block_on_wall = false
	wall_min_slide_angle = deg_to_rad(8.0)
	max_slides = 12
	safe_margin = 0.14
	up_direction = Vector3.UP

	if not owns_camera:
		return
	_camera = Camera3D.new()
	_camera.current = true
	add_child(_camera)
	_camera.position = Vector3(0.0, 3.0, 5.8)
	_camera.look_at(global_position + Vector3(0, 1.2, -4.0))


func register_boost_zones(root: Node) -> void:
	_boost_areas.clear()
	_collect_areas(root, _boost_areas)


func add_boost_zones(root: Node) -> void:
	_collect_areas(root, _boost_areas)


func register_jump_pads(root: Node) -> void:
	_jump_areas.clear()
	_collect_areas(root, _jump_areas)


func _collect_areas(root: Node, into: Array[Area3D]) -> void:
	if root == null:
		return
	for child in root.get_children():
		if child is Area3D:
			into.append(child as Area3D)


func configure_respawn_bounds(min_y: float, spawn_pos: Vector3, yaw: float) -> void:
	_course_min_y = min_y
	_last_safe_pos = spawn_pos
	_last_safe_yaw = yaw
	_off_track_time = 0.0
	_respawn_cooldown = 0.0
	_respawn_recovery = 0.0
	_safe_history.clear()
	_safe_yaw_history.clear()
	_safe_history.append(spawn_pos)
	_safe_yaw_history.append(yaw)
	_last_record_pos = spawn_pos


func configure_as_cpu(scale: float) -> void:
	use_driver_input = true
	owns_camera = false
	cruise_scale = clampf(scale, 0.5, 1.0)
	if _camera != null:
		_camera.current = false
		_camera.queue_free()
		_camera = null


func set_driver_input(steer: float, brake: bool) -> void:
	driver_steer = clampf(steer, -1.0, 1.0)
	driver_brake = brake


func arm_start_dash(ratio: float) -> void:
	var clamped := clampf(ratio, 0.0, 1.0)
	if clamped <= 0.01:
		return
	_start_dash_ratio = clamped
	_start_dash_speed = _charge_release_speed(clamped * BRAKE_CHARGE_MAX)
	_brake_charge = 0.0
	_was_braking = false


func recover_drive() -> void:
	velocity = Vector3.ZERO
	_engine_thrust = 0.0
	_brake_charge = 0.0
	_was_braking = false
	_charge_burst_time = 0.0
	_charge_burst_speed = 0.0
	_wheel_angle = 0.0
	_off_track_time = 0.0


func add_name_label(text: String, color: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 32
	label.modulate = color
	label.outline_size = 8
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, 2.55, 0.0)
	label.no_depth_test = true
	add_child(label)


func set_can_drive(enabled: bool) -> void:
	can_drive = enabled
	if not enabled:
		velocity = Vector3.ZERO
		_engine_thrust = 0.0
		return
	_countdown_charge = false
	if _start_dash_speed > 0.01:
		if _start_dash_speed > MAX_SPEED:
			_charge_burst_speed = _start_dash_speed
			_charge_burst_time = CHARGE_BURST_HOLD
			_engine_thrust = _start_dash_speed
		else:
			_engine_thrust = maxf(_engine_thrust, _start_dash_speed)
		_start_dash_speed = 0.0
		_start_dash_ratio = 0.0
		_brake_charge = 0.0
		_was_braking = false
	elif _brake_charge > 0.01:
		_was_braking = true


func set_countdown_charge(enabled: bool) -> void:
	_countdown_charge = enabled and not can_drive


func brake_charge_ratio() -> float:
	if _start_dash_speed > 0.01:
		return _start_dash_ratio
	return clampf(_brake_charge / BRAKE_CHARGE_MAX, 0.0, 1.0)


func brake_release_kmh() -> float:
	if _start_dash_speed > 0.01:
		return _start_dash_speed * SPEED_TO_KMH
	return _charge_release_kmh(_brake_charge)


func _charge_release_kmh(charge: float) -> float:
	var ratio := clampf(charge / BRAKE_CHARGE_MAX, 0.0, 1.0)
	if ratio <= CHARGE_USEFUL_RATIO:
		return CRUISE_KMH
	var span := 1.0 - CHARGE_USEFUL_RATIO
	var t := pow((ratio - CHARGE_USEFUL_RATIO) / span, CHARGE_RELEASE_CURVE)
	return lerpf(CHARGE_RELEASE_KMH_TURN, CHARGE_RELEASE_KMH_FULL, t)


func _charge_release_speed(charge: float) -> float:
	return _charge_release_kmh(charge) / SPEED_TO_KMH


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
	if cpu_driver != null and can_drive and not finished:
		cpu_driver.call("drive", self, delta)
	if finished:
		velocity = velocity.move_toward(Vector3.ZERO, BRAKE_DECEL * delta)
		_engine_thrust = maxf(_engine_thrust - BRAKE_DECEL * delta, 0.0)
		move_and_slide()
		_update_camera()
		return

	if not can_drive:
		velocity = Vector3.ZERO
		_engine_thrust = 0.0
		if _countdown_charge:
			if _charge_held():
				_start_dash_speed = 0.0
				_start_dash_ratio = 0.0
				_brake_charge = minf(_brake_charge + BRAKE_CHARGE_FILL * delta, BRAKE_CHARGE_MAX)
				_was_braking = true
			elif _was_braking and _brake_charge > 0.01:
				_start_dash_ratio = clampf(_brake_charge / BRAKE_CHARGE_MAX, 0.0, 1.0)
				_start_dash_speed = _charge_release_speed(_brake_charge)
				_brake_charge = 0.0
				_was_braking = false
		else:
			_last_steer = 0.0
			_wheel_angle = move_toward(_wheel_angle, 0.0, WHEEL_RESPONSE * delta)
		_update_visual_steer(0.0, delta)
		move_and_slide()
		_update_camera()
		return

	var steer := _steer_amount()
	_last_steer = steer
	var target_wheel := steer * MAX_WHEEL_ANGLE
	_wheel_angle = move_toward(_wheel_angle, target_wheel, WHEEL_RESPONSE * delta)

	var forward := -global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() > 0.0001:
		forward = forward.normalized()

	var braking := _charge_held()
	var boosting := _is_on_boost()
	var accel := ACCEL * (BOOST_ACCEL_MUL if boosting else 1.0)
	var speed_cap := BOOST_MAX_SPEED if boosting else MAX_SPEED
	if use_driver_input and not boosting:
		speed_cap *= cruise_scale
	if _respawn_recovery > 0.0:
		_respawn_recovery = maxf(_respawn_recovery - delta, 0.0)
		_engine_thrust = 0.0
		_brake_charge = 0.0
		_charge_burst_time = 0.0
		_charge_burst_speed = 0.0
	elif braking:
		_charge_burst_time = 0.0
		_charge_burst_speed = 0.0
		_brake_charge = minf(
			_brake_charge + BRAKE_CHARGE_FILL * pow(_charge_tilt(), CHARGE_TILT_CURVE) * delta,
			BRAKE_CHARGE_MAX
		)
		_engine_thrust = maxf(_engine_thrust - BRAKE_DECEL * delta, BRAKE_MIN_SPEED)
		var brake_floor := forward * BRAKE_MIN_SPEED
		var planar_brake := Vector3(velocity.x, 0.0, velocity.z)
		planar_brake = planar_brake.move_toward(brake_floor, BRAKE_DECEL * delta)
		velocity.x = planar_brake.x
		velocity.z = planar_brake.z
	elif _was_braking and _brake_charge > 0.01:
		var release_speed := _charge_release_speed(_brake_charge)
		_brake_charge = 0.0
		if release_speed > MAX_SPEED:
			_charge_burst_speed = release_speed
			_charge_burst_time = CHARGE_BURST_HOLD
			_engine_thrust = release_speed
		else:
			_charge_burst_speed = 0.0
			_charge_burst_time = 0.0
			_engine_thrust = maxf(_engine_thrust, release_speed)
	elif _charge_burst_time > 0.0:
		_charge_burst_time = maxf(_charge_burst_time - delta, 0.0)
		_engine_thrust = _charge_burst_speed
	elif _charge_burst_speed > MAX_SPEED:
		_engine_thrust = move_toward(_engine_thrust, MAX_SPEED, BRAKE_DECEL * delta)
		if _engine_thrust <= MAX_SPEED + 0.05:
			_engine_thrust = MAX_SPEED
			_charge_burst_speed = 0.0
	else:
		if not boosting and _engine_thrust > speed_cap:
			_engine_thrust = move_toward(_engine_thrust, speed_cap, BOOST_COAST_DECEL * delta)
		else:
			_engine_thrust = minf(_engine_thrust + accel * delta, speed_cap)
	_was_braking = braking

	var drive_speed := maxf(velocity.length(), _engine_thrust)
	var can_steer := absf(_wheel_angle) > 0.001
	if can_steer and (drive_speed >= MIN_DRIVE_FOR_STEER or braking):
		var wheel_ratio := _wheel_angle / MAX_WHEEL_ANGLE
		var steer_speed := drive_speed
		var turn_radius := MIN_TURN_RADIUS
		var max_yaw := MAX_YAW_RATE
		var speed_factor := clampf(steer_speed / MAX_SPEED, STEER_LOW_SPEED_SCALE, 1.0)
		var brake_slow := 0.0
		if braking:
			steer_speed = maxf(drive_speed, MAX_SPEED * BRAKE_STEER_SPEED_FLOOR)
			brake_slow = 1.0 - clampf(drive_speed / MAX_SPEED, 0.0, 1.0)
			turn_radius = lerpf(
				MIN_TURN_RADIUS * BRAKE_TURN_RADIUS_SCALE,
				MIN_TURN_RADIUS * 0.9,
				brake_slow,
			)
			max_yaw = MAX_YAW_RATE_BRAKE
			speed_factor = maxf(clampf(steer_speed / MAX_SPEED, STEER_LOW_SPEED_SCALE, 1.0), BRAKE_STEER_SPEED_FLOOR)
		var yaw_rate := wheel_ratio * (steer_speed / turn_radius) * speed_factor
		if braking:
			yaw_rate *= lerpf(BRAKE_STEER_HIGH, BRAKE_STEER_LOW, brake_slow)
		else:
			yaw_rate *= CRUISE_STEER_MUL
		yaw_rate = clampf(yaw_rate, -max_yaw, max_yaw)
		rotate_y(yaw_rate * delta)

	_update_visual_steer(_wheel_angle, delta)

	if _respawn_recovery > 0.0 and is_on_floor():
		velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
	else:
		var planar := forward * _engine_thrust
		velocity.x = planar.x
		velocity.z = planar.z
	if not is_on_floor():
		velocity.y -= _gravity_for_gap(delta, forward)
	elif velocity.y < 0.0:
		velocity.y = 0.0
	if _jump_pad_lock > 0.0:
		_jump_pad_lock = maxf(_jump_pad_lock - delta, 0.0)
	elif is_on_floor() and _is_on_jump_pad():
		velocity.y = JUMP_PAD_VY
		_jump_pad_lock = JUMP_PAD_LOCK
	move_and_slide()
	_assist_small_steps(forward)
	_assist_stuck_on_lip(forward)
	_ride_jump_ramp()

	var actual_speed := velocity.length()
	var burst_active := _charge_burst_time > 0.0 or _charge_burst_speed > MAX_SPEED
	if not burst_active and actual_speed > _engine_thrust * 0.65:
		_engine_thrust = lerpf(_engine_thrust, actual_speed, clampf(6.0 * delta, 0.0, 1.0))
	elif not burst_active and get_slide_collision_count() > 0:
		_apply_wall_slide_velocity(delta)
	_update_respawn_state(delta)
	if _needs_respawn():
		_do_respawn()
	_update_camera()


func display_speed() -> float:
	return maxf(velocity.length(), _engine_thrust) * 4.2


func _is_on_boost() -> bool:
	return _is_over_marked_area(_boost_areas)


func _is_on_jump_pad() -> bool:
	return _is_over_marked_area(_jump_areas, true)


func _charge_tilt() -> float:
	var from_wheel := 0.0
	if not is_zero_approx(MAX_WHEEL_ANGLE):
		from_wheel = absf(_wheel_angle) / MAX_WHEEL_ANGLE
	return clampf(maxf(absf(_last_steer), from_wheel), 0.0, 1.0)


func _ride_jump_ramp() -> void:
	if _jump_pad_lock > 0.0 or _jump_areas.is_empty():
		return
	var pos := Vector2(global_position.x, global_position.z)
	for area in _jump_areas:
		if area == null or not is_instance_valid(area) or not area.has_meta("pad_half"):
			continue
		if not bool(area.get_meta("pad_launch", false)):
			continue
		var center: Vector2 = area.get_meta("pad_center")
		var half: Vector2 = area.get_meta("pad_half")
		var pad_angle := float(area.get_meta("pad_angle", 0.0))
		var pad_y := float(area.get_meta("pad_y"))
		var ramp_h := float(area.get_meta("pad_ramp_h", 1.35))
		var fwd := CourseMarker.forward_of(pad_angle)
		var side := CourseMarker.right_of(pad_angle)
		var delta := pos - center
		var along := delta.dot(fwd)
		if absf(delta.dot(side)) > half.x + 0.6:
			continue
		var length := maxf(half.y * 2.0, 0.5)
		if along < -half.y - 0.35 or along > half.y + 0.45:
			continue
		var t := clampf((along + half.y) / length, 0.0, 1.0)
		var ride_y := pad_y + lerpf(0.05, ramp_h, t) - _hull_bottom
		if global_position.y > ride_y + 1.6:
			continue
		var climb := ramp_h / length
		var planar := Vector2(velocity.x, velocity.z)
		var along_speed := planar.dot(fwd)
		if along_speed < 1.0:
			along_speed = maxf(along_speed, _engine_thrust * 0.35)
		_off_track_time = 0.0
		if t >= 0.9 and along_speed > 1.5:
			global_position.y = maxf(global_position.y, ride_y)
			velocity.y = maxf(along_speed * climb, JUMP_PAD_VY)
			_jump_pad_lock = JUMP_PAD_LOCK
			return
		global_position.y = ride_y
		velocity.y = maxf(along_speed * climb, 0.0)
		return


func _is_over_marked_area(areas: Array[Area3D], skip_launch_pads: bool = false) -> bool:
	if areas.is_empty():
		return false
	var pos := Vector2(global_position.x, global_position.z)
	for area in areas:
		if area == null or not is_instance_valid(area):
			continue
		if area.has_meta("pad_half"):
			if skip_launch_pads and bool(area.get_meta("pad_launch", false)):
				continue
			var center: Vector2 = area.get_meta("pad_center")
			var half: Vector2 = area.get_meta("pad_half")
			var pad_angle := float(area.get_meta("pad_angle", 0.0))
			var pad_y: float = float(area.get_meta("pad_y"))
			var fwd := CourseMarker.forward_of(pad_angle)
			var side := CourseMarker.right_of(pad_angle)
			var delta := pos - center
			if absf(delta.dot(side)) > half.x + 0.8:
				continue
			if absf(delta.dot(fwd)) > half.y + 0.8:
				continue
			var ramp_h := float(area.get_meta("pad_ramp_h", 0.0))
			if area.get_meta("pad_launch", false):
				if delta.dot(fwd) < half.y * 0.45:
					continue
				if global_position.y < pad_y - 1.2 or global_position.y > pad_y + ramp_h + 3.5:
					continue
			elif absf(global_position.y - pad_y) > 4.0:
				continue
			return true
		if area.overlaps_body(self):
			return true
	return false


func _steer_amount() -> float:
	if use_driver_input:
		return driver_steer
	var left := Input.is_physical_key_pressed(KEY_A)
	var right := Input.is_physical_key_pressed(KEY_D)
	if left or right:
		return float(left) - float(right)
	return SteerTuning.steer_from_viewport(get_viewport())


func _charge_held() -> bool:
	if use_driver_input:
		return driver_brake
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_physical_key_pressed(KEY_J)


func _update_visual_steer(wheel_angle: float, delta: float) -> void:
	if _visual_root == null:
		return
	var ratio := 0.0 if is_zero_approx(MAX_WHEEL_ANGLE) else clampf(wheel_angle / MAX_WHEEL_ANGLE, -1.0, 1.0)
	var bank := -ratio * VISUAL_BANK
	var blend := clampf(10.0 * delta, 0.0, 1.0)
	# ボディの向きにモデルが二重で回らないよう、GLB 向き補正だけ固定する。
	_visual_root.rotation.y = _visual_base_y
	_visual_root.rotation.z = lerpf(_visual_root.rotation.z, bank, blend)
	if _rider:
		# 操舵角の範囲だけ左右を向く（累積ヨーは加えない）。
		_rider.rotation.y = wheel_angle * VISUAL_RIDER_LEAN


func _touching_vertical_wall() -> bool:
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		if col == null:
			continue
		var n := col.get_normal()
		if absf(n.y) < 0.42:
			return true
	return false


func _update_respawn_state(delta: float) -> void:
	if _respawn_cooldown > 0.0:
		_respawn_cooldown = maxf(_respawn_cooldown - delta, 0.0)
	if is_on_floor():
		var floor_y: float = _ray_floor_at(global_position)
		if not is_nan(floor_y) and global_position.y <= floor_y + 4.0:
			_last_safe_pos = global_position
			_last_safe_yaw = rotation.y
			_off_track_time = 0.0
			if _last_record_pos.distance_squared_to(global_position) >= SAFE_RECORD_STEP * SAFE_RECORD_STEP:
				_safe_history.append(global_position)
				_safe_yaw_history.append(rotation.y)
				if _safe_history.size() > SAFE_HISTORY_SIZE:
					_safe_history.remove_at(0)
					_safe_yaw_history.remove_at(0)
				_last_record_pos = global_position
	else:
		_off_track_time += delta


func _needs_respawn() -> bool:
	if not can_drive or finished or _respawn_cooldown > 0.0:
		return false
	if global_position.y < _course_min_y - RESPAWN_BELOW_COURSE:
		return true
	var floor_y: float = _ray_floor_at(global_position)
	if not is_nan(floor_y):
		if global_position.y < floor_y - RESPAWN_BELOW_LOCAL:
			return true
	elif _off_track_time >= RESPAWN_AIR_TIME:
		if global_position.y < _last_safe_pos.y - 3.5:
			return true
	return false


func _do_respawn() -> void:
	var spot := _find_respawn_spot()
	if spot.is_empty():
		_respawn_cooldown = RESPAWN_COOLDOWN
		return
	var respawn_pos := Vector3(float(spot["x"]), float(spot["y"]), float(spot["z"]))
	var respawn_yaw := float(spot["yaw"])

	global_position = respawn_pos
	rotation.y = respawn_yaw
	velocity = Vector3.ZERO
	_engine_thrust = 0.0
	_brake_charge = 0.0
	_was_braking = false
	_countdown_charge = false
	_start_dash_speed = 0.0
	_start_dash_ratio = 0.0
	_charge_burst_time = 0.0
	_charge_burst_speed = 0.0
	_wheel_angle = 0.0
	_respawn_cooldown = RESPAWN_COOLDOWN
	_respawn_recovery = RESPAWN_RECOVERY_TIME
	_off_track_time = 0.0


func _respawn_index_order() -> Array[int]:
	var order: Array[int] = []
	var count := _safe_history.size()
	if count == 0:
		return order
	var start := count - 1
	if count >= 2:
		start = maxi(count - RESPAWN_HISTORY_BACK, 0)
	for i in range(start, -1, -1):
		order.append(i)
	return order


func _find_respawn_spot() -> Dictionary:
	for idx in _respawn_index_order():
		var spot := _respawn_on_floor(_safe_history[idx], _safe_yaw_history[idx])
		if not spot.is_empty():
			return spot
	return _respawn_on_floor(_last_safe_pos, _last_safe_yaw)


func _respawn_on_floor(base: Vector3, yaw: float) -> Dictionary:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var side := Vector3(fwd.z, 0.0, -fwd.x)
	var distances: Array[float] = [RESPAWN_BACK_DISTANCE, 8.0, 4.0, 0.0]
	for dist in distances:
		var at := base - fwd * float(dist)
		at.y = base.y
		var pos := _place_on_floor(at, side)
		if not pos.is_empty():
			return {"x": float(pos["x"]), "y": float(pos["y"]), "z": float(pos["z"]), "yaw": yaw}
	return {}


func _place_on_floor(at: Vector3, side: Vector3) -> Dictionary:
	var floor_y := _respawn_floor_y(at)
	if not is_nan(floor_y):
		return {"x": at.x, "y": floor_y + 0.65, "z": at.z}
	var laterals: Array[float] = [3.0, -3.0, 6.0, -6.0]
	for lateral in laterals:
		var side_at := at + side * float(lateral)
		side_at.y = at.y
		floor_y = _respawn_floor_y(side_at)
		if is_nan(floor_y):
			continue
		return {"x": side_at.x, "y": floor_y + 0.65, "z": side_at.z}
	return {}


func _respawn_floor_y(at: Vector3) -> float:
	return _ray_floor_between(at.x, at.z, at.y + 3.0, at.y - FLOOR_PROBE_DOWN)


func _gravity_for_gap(delta: float, forward: Vector3) -> float:
	var fall := GRAVITY * delta
	if forward.length_squared() < 0.0001:
		return fall
	if not is_nan(_landing_ahead(forward, MAX_AUTO_GAP)):
		return fall * GAP_FALL_SOFTEN
	return fall


func _ray_floor_at(xz: Vector3) -> float:
	return _ray_floor_between(xz.x, xz.z, xz.y + FLOOR_PROBE_UP, xz.y - FLOOR_PROBE_DOWN)


func _ray_floor_between(x: float, z: float, from_y: float, to_y: float) -> float:
	var world := get_world_3d()
	if world == null:
		return NAN
	var space := world.direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, to_y, z))
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return NAN
	if hit.normal.dot(Vector3.UP) < 0.35:
		return NAN
	return float(hit.position.y)


func _landing_ahead(forward: Vector3, max_distance: float) -> float:
	var steps := 5
	for i in range(1, steps + 1):
		var dist := lerpf(FLOOR_PROBE_FORWARD * 0.5, max_distance, float(i) / float(steps))
		var probe := global_position + forward * dist
		var y: float = _ray_floor_at(probe)
		if is_nan(y):
			continue
		var dy: float = y - global_position.y
		if dy < -0.4 or dy > MAX_BRIDGE_DROP + MAX_AUTO_STEP:
			continue
		return y
	return NAN


func _assist_small_steps(forward: Vector3) -> void:
	if forward.length_squared() < 0.0001:
		return
	if _touching_vertical_wall():
		return
	var now_y: float = global_position.y
	var sampled: float = _ray_floor_at(global_position)
	if not is_nan(sampled):
		now_y = sampled
	var ahead := global_position + forward * FLOOR_PROBE_FORWARD
	var ahead_y: float = _ray_floor_at(ahead)
	if is_nan(ahead_y):
		return
	var rise: float = ahead_y - now_y
	if rise <= 0.06 or rise > MAX_AUTO_STEP:
		return
	if is_on_floor() or get_slide_collision_count() > 0:
		global_position.y = lerpf(global_position.y, ahead_y + 0.62, 0.72)
		if velocity.y < 0.0:
			velocity.y = 0.0


func _assist_stuck_on_lip(forward: Vector3) -> void:
	if forward.length_squared() < 0.0001:
		return
	if _touching_vertical_wall():
		return
	var planar_speed := Vector2(velocity.x, velocity.z).length()
	if _engine_thrust < 4.0 or planar_speed > _engine_thrust * 0.45:
		return
	var hop := global_position + forward * 0.55 + Vector3(0.0, MAX_AUTO_STEP, 0.0)
	var land_y: float = _ray_floor_at(hop)
	if is_nan(land_y):
		return
	var rise: float = land_y - global_position.y
	if rise <= 0.05 or rise > MAX_AUTO_STEP + 0.25:
		return
	global_position.y = land_y + 0.62
	velocity.y = maxf(velocity.y, 0.0)


func _apply_wall_slide_velocity(_delta: float) -> void:
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if collision == null:
			continue
		var normal := collision.get_normal()
		normal.y = 0.0
		if normal.length_squared() < 0.0001:
			continue
		normal = normal.normalized()
		var forward := -global_transform.basis.z
		forward.y = 0.0
		if forward.length_squared() < 0.0001:
			continue
		forward = forward.normalized()
		var slid := (forward * _engine_thrust).slide(normal)
		if slid.length_squared() > 0.05:
			velocity.x = slid.x
			velocity.z = slid.z
			move_and_slide()
			return


func _update_camera() -> void:
	if not owns_camera or _camera == null:
		return
	var target := global_position + Vector3(0, 1.4, 0)
	var desired := global_position + global_transform.basis * Vector3(0.0, 3.0, 5.5)
	_camera.global_position = _camera.global_position.lerp(desired, 0.14)
	_camera.look_at(target)
