extends Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return

	var viewport := get_viewport()
	if viewport == null:
		return

	var rect := viewport.get_visible_rect()
	var center := SteerTuning.viewport_center(viewport)
	var limit_radius := SteerTuning.limit_radius(rect)

	draw_arc(center, limit_radius, 0.0, TAU, 80, Color(1.0, 1.0, 1.0, 0.32), 2.5, true)
	draw_circle(center, 4.0, Color(1.0, 1.0, 1.0, 0.5))

	var end: Variant = SteerTuning.steer_line_end(viewport, center)
	if end == null:
		return

	draw_line(center, end, Color(1.0, 0.88, 0.32, 0.92), 3.0)
	draw_circle(end, 6.0, Color(1.0, 0.88, 0.32, 1.0))