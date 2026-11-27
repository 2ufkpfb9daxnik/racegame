class_name CollisionDebug
extends RefCounted

const VIZ_NAME := "__CollisionDebugViz"


static func set_enabled(root: Node, enabled: bool) -> void:
	_clear(root)
	if not enabled:
		return
	_walk(root)


static func _clear(root: Node) -> void:
	for n in root.find_children(VIZ_NAME, "", true, false):
		if is_instance_valid(n):
			n.queue_free()


static func _walk(node: Node) -> void:
	if node is CollisionShape3D:
		_viz_shape(node as CollisionShape3D)
	for child in node.get_children():
		if child.name == VIZ_NAME:
			continue
		_walk(child)


static func _viz_shape(cs: CollisionShape3D) -> void:
	if cs.shape == null:
		return
	var inst := MeshInstance3D.new()
	inst.name = VIZ_NAME
	var mesh: Mesh = _mesh_for_shape(cs)
	if mesh == null:
		return
	inst.mesh = mesh
	inst.transform = cs.transform
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.2, 0.18, 0.18)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.material_override = mat
	cs.add_child(inst)


static func _mesh_for_shape(cs: CollisionShape3D) -> Mesh:
	var shape := cs.shape
	if shape is BoxShape3D:
		var box := BoxMesh.new()
		box.size = (shape as BoxShape3D).size
		return box
	if shape is SphereShape3D:
		var sphere := SphereMesh.new()
		var s := shape as SphereShape3D
		sphere.radius = s.radius
		sphere.height = s.radius * 2.0
		return sphere
	if shape is CapsuleShape3D:
		var cap := CapsuleMesh.new()
		var c := shape as CapsuleShape3D
		cap.radius = c.radius
		cap.height = c.height
		return cap
	if shape is ConcavePolygonShape3D:
		var parent := cs.get_parent()
		if parent != null:
			for child in parent.get_children():
				if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
					return (child as MeshInstance3D).mesh
	return null