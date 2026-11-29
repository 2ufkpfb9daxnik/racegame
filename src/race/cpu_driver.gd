class_name CpuDriver
extends RefCounted

const PlayerBoat = preload("res://race/player_boat.gd")

var path: CoursePath
var lateral: float = 0.0
var charge_skill: float = 0.75
var _along: float = 0.0
var _braking: bool = false
var _brake_time: float = 0.0
var _release_lock: float = 0.0
var _stuck_time: float = 0.0
var _unstick_time: float = 0.0
var _recover_lock: float = 0.0

const LOOK_MIN := 9.0
const LOOK_MAX := 22.0
const CORNER_BRAKE := 0.32
const RELEASE_LOCK := 0.65
const MAX_BRAKE_HOLD := 1.7


func setup(course_path: CoursePath, lateral_offset: float, skill: float) -> void:
	path = course_path
	lateral = lateral_offset
	charge_skill = clampf(skill, 0.35, 1.0)


func drive(boat: PlayerBoat, delta: float) -> void:
	if path == null or path.length < 1.0:
		boat.set_driver_input(0.0, false)
		return
	var pos := boat.global_position
	_along = path.follow(_along, pos)
	var along := _along
	var planar_speed := Vector2(boat.velocity.x, boat.velocity.z).length()
	var look := clampf(LOOK_MIN + planar_speed * 0.32, LOOK_MIN, LOOK_MAX)
	var aim := _aim_point(along, look)
	var steer := _steer_toward(boat, aim)
	var turn := _corner_ahead(along)
	var braking := _update_brake(boat, delta, steer, turn, along, planar_speed)
	if braking:
		var mag := 0.82
		var corner_steer := clampf(signf(turn) * mag, -1.0, 1.0)
		if absf(turn) < 0.05:
			corner_steer = clampf(signf(steer) * mag, -1.0, 1.0)
		steer = clampf(steer * 0.45 + corner_steer * 0.55, -1.0, 1.0)
	if _unstick_time > 0.0:
		_unstick_time = maxf(_unstick_time - delta, 0.0)
		steer = signf(steer) if absf(steer) > 0.2 else 1.0
		braking = false
	_watch_stuck(boat, delta, planar_speed, along)
	boat.set_driver_input(steer, braking)


func _aim_point(along: float, look: float) -> Vector3:
	var here: Dictionary = path.sample(along)
	var ahead: Dictionary = path.sample(along + look)
	var tx := float(ahead["tx"])
	var tz := float(ahead["tz"])
	var side := Vector2(tz, -tx)
	var width := float(ahead["width"])
	var lat := clampf(lateral, -width * 0.28, width * 0.28)
	return Vector3(float(ahead["x"]) + side.x * lat, float(here["y"]), float(ahead["z"]) + side.y * lat)


func _steer_toward(boat: PlayerBoat, aim: Vector3) -> float:
	var forward := -boat.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		return 0.0
	forward = forward.normalized()
	var desired := aim - boat.global_position
	desired.y = 0.0
	if desired.length_squared() < 0.25:
		return 0.0
	desired = desired.normalized()
	var angle := atan2(forward.cross(desired).y, forward.dot(desired))
	return clampf(angle / deg_to_rad(24.0), -1.0, 1.0)


func _corner_ahead(along: float) -> float:
	var origin: Dictionary = path.sample(along)
	var base := Vector2(float(origin["tx"]), float(origin["tz"]))
	if base.length_squared() < 0.0001:
		return 0.0
	var worst := 0.0
	var distances: Array[float] = [10.0, 18.0, 28.0, 40.0]
	for dist in distances:
		var ahead: Dictionary = path.sample(along + dist)
		var dir := Vector2(float(ahead["tx"]), float(ahead["tz"]))
		if dir.length_squared() < 0.0001:
			continue
		var turn := atan2(base.cross(dir), base.dot(dir))
		if absf(turn) > absf(worst):
			worst = turn
	return worst


func _height_change(along: float, ahead: float) -> float:
	var a: Dictionary = path.sample(along)
	var b: Dictionary = path.sample(along + ahead)
	return float(b["y"]) - float(a["y"])


func _jump_gap_ahead(along: float) -> bool:
	return _height_change(along, 12.0) < -6.0


func _update_brake(
	boat: PlayerBoat,
	delta: float,
	steer: float,
	turn: float,
	along: float,
	planar_speed: float,
) -> bool:
	if _release_lock > 0.0:
		_release_lock = maxf(_release_lock - delta, 0.0)
	var need := lerpf(0.55, 0.92, charge_skill)
	if absf(turn) > 0.9:
		need = minf(need + 0.1, 0.95)
	var block_start := (
		_unstick_time > 0.0
		or planar_speed < 8.0
		or not boat.is_on_floor()
		or _jump_gap_ahead(along)
	)
	var want := false
	if _braking:
		_brake_time += delta
		want = boat.brake_charge_ratio() < need and _brake_time < MAX_BRAKE_HOLD
	elif block_start or _release_lock > 0.0:
		want = false
	elif absf(turn) >= CORNER_BRAKE or absf(steer) >= 0.72:
		want = true
		_brake_time = 0.0
	if _braking and not want:
		_release_lock = RELEASE_LOCK
		_brake_time = 0.0
	_braking = want
	return want


func _watch_stuck(boat: PlayerBoat, delta: float, planar_speed: float, along: float) -> void:
	if _recover_lock > 0.0:
		_recover_lock = maxf(_recover_lock - delta, 0.0)
		_stuck_time = 0.0
		return
	if planar_speed < 2.4 and boat.is_on_floor():
		_stuck_time += delta
	else:
		_stuck_time = 0.0
		return
	if _stuck_time >= 1.2 and _unstick_time <= 0.0:
		_unstick_time = 0.45
	if _stuck_time < 2.8:
		return
	var back: Dictionary = path.sample(along - 6.0)
	var yaw := atan2(-float(back["tx"]), -float(back["tz"]))
	boat.global_position = Vector3(float(back["x"]), float(back["y"]) + 0.65, float(back["z"]))
	boat.rotation.y = yaw
	boat.recover_drive()
	_stuck_time = 0.0
	_braking = false
	_brake_time = 0.0
	_recover_lock = 1.5
