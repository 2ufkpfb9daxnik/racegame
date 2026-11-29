class_name CourseMarkerEdit
extends RefCounted

## 1種類の CourseMarker に対する、配置ドラッグ・移動・回転。
signal edit_started

var selected: int = -1
var moving: bool = false
var rotating: bool = false
var dragging: bool = false
var anchor := Vector2.ZERO
var cursor := Vector2.ZERO
var grab := Vector2.ZERO
var _undo_sent: bool = false


func begin_move(index: int, marker: CourseMarker, world: Vector2) -> void:
	selected = index
	moving = true
	rotating = false
	_undo_sent = false
	grab = world - marker.center


func begin_rotate(index: int) -> void:
	selected = index
	rotating = true
	moving = false
	_undo_sent = false


func begin_drag(world: Vector2) -> void:
	dragging = true
	anchor = world
	cursor = world


func arm() -> void:
	_undo_sent = false


func mark_edit() -> void:
	if _undo_sent:
		return
	edit_started.emit()
	_undo_sent = true


func move_marker(marker: CourseMarker, world: Vector2) -> void:
	if marker == null:
		return
	mark_edit()
	marker.move_by(world, grab)


func rotate_marker(marker: CourseMarker, world: Vector2) -> void:
	if marker == null:
		return
	mark_edit()
	marker.aim_toward(world)


func drag_to(world: Vector2) -> void:
	cursor = world


func end_drag() -> bool:
	var was := dragging
	dragging = false
	return was


func clear_motion() -> void:
	moving = false
	rotating = false
	_undo_sent = false

