class_name CoursePath
extends RefCounted

var points: PackedVector3Array = PackedVector3Array()
var widths: PackedFloat32Array = PackedFloat32Array()
var cum: PackedFloat32Array = PackedFloat32Array()
var length: float = 0.0


func setup(path_points: PackedVector3Array, path_widths: PackedFloat32Array) -> void:
	points = path_points
	widths = path_widths
	cum = PackedFloat32Array()
	length = 0.0
	if points.size() < 2:
		return
	cum.resize(points.size())
	cum[0] = 0.0
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i].distance_to(points[i - 1])
		cum[i] = total
	length = total


func progress_of(pos: Vector3) -> float:
	if points.size() < 2 or length <= 0.001:
		return 0.0
	var best_d := 0.0
	var best_dist := INF
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var ab := b - a
		var ab_len2 := ab.length_squared()
		var t := 0.0
		if ab_len2 > 0.0001:
			t = clampf((pos - a).dot(ab) / ab_len2, 0.0, 1.0)
		var closest := a.lerp(b, t)
		var dist2 := closest.distance_squared_to(pos)
		if dist2 < best_dist:
			best_dist = dist2
			best_d = cum[i] + a.distance_to(b) * t
	return best_d


func follow(prev: float, pos: Vector3) -> float:
	if length <= 0.001:
		return 0.0
	var raw := progress_of(pos)
	var best := raw
	var best_delta := absf(raw - prev)
	var behind := raw - length
	var behind_delta := absf(behind - prev)
	if behind_delta < best_delta:
		best = behind
		best_delta = behind_delta
	var ahead := raw + length
	var ahead_delta := absf(ahead - prev)
	if ahead_delta < best_delta:
		best = ahead
	return best


func sample(dist: float) -> Dictionary:
	if points.is_empty() or length <= 0.001:
		return {"x": 0.0, "y": 0.0, "z": 0.0, "tx": 0.0, "tz": -1.0, "width": 12.0}
	var d := fposmod(dist, length)
	var index := 0
	for i in range(points.size() - 1):
		if cum[i + 1] >= d:
			index = i
			break
		index = i
	var a := points[index]
	var b := points[mini(index + 1, points.size() - 1)]
	var span := maxf(cum[mini(index + 1, cum.size() - 1)] - cum[index], 0.001)
	var t := clampf((d - cum[index]) / span, 0.0, 1.0)
	var pos := a.lerp(b, t)
	var tangent := Vector2(b.x - a.x, b.z - a.z)
	if tangent.length_squared() < 0.0001:
		tangent = Vector2(0.0, -1.0)
	else:
		tangent = tangent.normalized()
	var width_a := _width_at(index)
	var width_b := _width_at(mini(index + 1, widths.size() - 1))
	return {
		"x": pos.x,
		"y": pos.y,
		"z": pos.z,
		"tx": tangent.x,
		"tz": tangent.y,
		"width": lerpf(width_a, width_b, t),
	}


func _width_at(index: int) -> float:
	if widths.is_empty():
		return 12.0
	var i := clampi(index, 0, widths.size() - 1)
	return maxf(widths[i], 4.0)
