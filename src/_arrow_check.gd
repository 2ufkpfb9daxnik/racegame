extends SceneTree

func _init() -> void:
	var data := load("res://courses/test1.tres") as CourseData
	var root := Node3D.new()
	CourseBuilder.build(root, data)
	var walls := root.get_node_or_null("TrackWalls")
	var arrows := 0
	var y_off := 0.0
	if walls != null:
		for child in walls.get_children():
			if child is MeshInstance3D:
				arrows += 1
				if y_off == 0.0:
					y_off = (child as MeshInstance3D).position.y
	print("arrows=%d sample_y=%s" % [arrows, y_off])
	root.free()
	quit()
