extends Control


func _ready() -> void:
	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 48)
	root.add_theme_constant_override("margin_right", 48)
	root.add_theme_constant_override("margin_top", 48)
	root.add_theme_constant_override("margin_bottom", 48)
	add_child(root)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 28)
	center.add_child(column)

	var title := Label.new()
	title.text = "race_fever"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	column.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "サンプルレース"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 22)
	column.add_child(subtitle)

	var start_button := Button.new()
	start_button.text = "はじめる"
	start_button.custom_minimum_size = Vector2(240, 56)
	start_button.add_theme_font_size_override("font_size", 28)
	start_button.pressed.connect(_on_start_pressed)
	column.add_child(start_button)

	var editor_button := Button.new()
	editor_button.text = "コース編集"
	editor_button.custom_minimum_size = Vector2(240, 44)
	editor_button.add_theme_font_size_override("font_size", 20)
	editor_button.pressed.connect(_on_editor_pressed)
	column.add_child(editor_button)


func _on_editor_pressed() -> void:
	GameState.clear_editor_test_session()
	get_tree().change_scene_to_file("res://ui/course_editor.tscn")


func _on_start_pressed() -> void:
	GameState.reset_selections()
	get_tree().change_scene_to_file("res://ui/select_character.tscn")
