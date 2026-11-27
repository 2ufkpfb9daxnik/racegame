class_name ModelUtil
extends RefCounted


static func local_aabb(node: Node3D, root: Node3D) -> AABB:
	var points: Array[Vector3] = []
	_gather_points(node, root.global_transform.affine_inverse(), points)
	if points.is_empty():
		return AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE)
	var aabb := AABB(points[0], Vector3.ZERO)
	for i in range(1, points.size()):
		aabb = aabb.expand(points[i])
	return aabb


static func _gather_points(node: Node, to_root: Transform3D, points: Array[Vector3]) -> void:
	if node is VisualInstance3D:
		var visual := node as VisualInstance3D
		var local_aabb: AABB = visual.get_aabb()
		# Skip empty / not-yet-ready meshes so framing does not collapse.
		if local_aabb.size.length_squared() > 0.000001:
			var xf: Transform3D = to_root * visual.global_transform
			for i in 8:
				points.append(xf * local_aabb.get_endpoint(i))
	for child in node.get_children():
		_gather_points(child, to_root, points)


static func place_rider_on_vehicle(vehicle: Node3D, rider: Node3D, parent: Node3D) -> void:
	var vehicle_aabb := local_aabb(vehicle, parent)
	var rider_aabb := local_aabb(rider, parent)

	var target_height := clampf(vehicle_aabb.size.y * 0.85, 0.7, 2.0)
	if rider_aabb.size.y > 0.001:
		rider.scale *= target_height / rider_aabb.size.y

	rider_aabb = local_aabb(rider, parent)
	var seat := Vector3(
		vehicle_aabb.get_center().x,
		vehicle_aabb.position.y + vehicle_aabb.size.y,
		vehicle_aabb.get_center().z
	)
	var feet_center := Vector3(rider_aabb.get_center().x, rider_aabb.position.y, rider_aabb.get_center().z)
	rider.position += seat - feet_center
