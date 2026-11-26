extends Control

enum Mode { CHARACTER, MACHINE, COURSE }

@export var mode: Mode = Mode.CHARACTER

var _preview: TextureRect
var _name_label: Label
var _confirm: Button
var _grid_node: GridContainer
var _selected_id: String = ""
var _buttons: Dictionary = {}


func _ready() -> void:
	_build_ui()
	match mode:
		Mode.CHARACTER:
			_selected_id = GameState.selected_character_id
			_populate_characters()
		Mode.MACHINE:
			_selected_id = GameState.selected_machine_id
			_populate_machines()
		Mode.COURSE:
			_selected_id = GameState.selected_course_id
			_populate_courses()
	_refresh_preview()
	_update_confirm()


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 16)
	margin.add_child(root)

	var header := HBoxContainer.new()
	root.add_child(header)

	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 32)
	match mode:
		Mode.CHARACTER:
			title.text = "キャラクター選択"
		Mode.MACHINE:
			title.text = "マシン選択"
		Mode.COURSE:
			title.text = "コース選択"
	header.add_child(title)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	root.add_child(body)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.35
	left.add_theme_constant_override("separation", 12)
	body.add_child(left)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)

	_grid_node = GridContainer.new()
	_grid_node.name = "Grid"
	_grid_node.columns = 6
	_grid_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_node.add_theme_constant_override("h_separation", 10)
	_grid_node.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_grid_node)

	var right := PanelContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	body.add_child(right)

	var right_margin := MarginContainer.new()
	right_margin.add_theme_constant_override("margin_left", 16)
	right_margin.add_theme_constant_override("margin_right", 16)
	right_margin.add_theme_constant_override("margin_top", 16)
	right_margin.add_theme_constant_override("margin_bottom", 16)
	right.add_child(right_margin)

	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 12)
	right_margin.add_child(right_col)

	var preview_label := Label.new()
	preview_label.text = "プレビュー"
	preview_label.add_theme_font_size_override("font_size", 20)
	right_col.add_child(preview_label)

	_preview = TextureRect.new()
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.custom_minimum_size = Vector2(360, 360)
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_child(_preview)

	_name_label = Label.new()
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", 28)
	right_col.add_child(_name_label)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	root.add_child(footer)

	var back := Button.new()
	back.text = "もどる"
	back.custom_minimum_size = Vector2(140, 48)
	back.pressed.connect(_on_back_pressed)
	footer.add_child(back)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	_confirm = Button.new()
	_confirm.custom_minimum_size = Vector2(180, 48)
	_confirm.add_theme_font_size_override("font_size", 22)
	match mode:
		Mode.CHARACTER:
			_confirm.text = "つぎへ（マシン）"
		Mode.MACHINE:
			_confirm.text = "つぎへ（コース）"
		Mode.COURSE:
			_confirm.text = "レース開始"
	_confirm.pressed.connect(_on_confirm_pressed)
	footer.add_child(_confirm)


func _populate_characters() -> void:
	for item in Catalog.CHARACTERS:
		var path := Catalog.character_image_path(item.id)
		var button := _make_tile(item.id, item.name, path, true)
		_grid_node.add_child(button)
		_buttons[item.id] = button


func _populate_machines() -> void:
	for item in Catalog.MACHINES:
		var path := Catalog.machine_image_path(item.id)
		var selectable: bool = item.selectable
		var button := _make_tile(item.id, item.name, path, selectable)
		_grid_node.add_child(button)
		_buttons[item.id] = button


func _populate_courses() -> void:
	_grid_node.columns = 2
	for item in Catalog.COURSES:
		var button := Button.new()
		button.text = item.name
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(220, 120)
		button.add_theme_font_size_override("font_size", 24)
		button.button_pressed = item.id == _selected_id
		button.pressed.connect(_on_tile_pressed.bind(item.id, true))
		_grid_node.add_child(button)
		_buttons[item.id] = button

	for _i in 3:
		var locked := Button.new()
		locked.text = "準備中"
		locked.disabled = true
		locked.custom_minimum_size = Vector2(220, 120)
		locked.modulate = Color(0.55, 0.55, 0.55, 1.0)
		_grid_node.add_child(locked)


func _make_tile(id: String, display_name: String, image_path: String, selectable: bool) -> Button:
	var button := Button.new()
	button.toggle_mode = true
	button.custom_minimum_size = Vector2(110, 110)
	button.clip_contents = true
	button.tooltip_text = display_name
	button.button_pressed = selectable and id == _selected_id

	if image_path != "" and ResourceLoader.exists(image_path):
		var tex := load(image_path)
		button.icon = tex
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	else:
		button.text = display_name

	if selectable:
		button.pressed.connect(_on_tile_pressed.bind(id, true))
	else:
		button.disabled = true
		button.modulate = Color(0.45, 0.45, 0.45, 1.0)

	return button


func _on_tile_pressed(id: String, selectable: bool) -> void:
	if not selectable:
		return
	_selected_id = id
	for key in _buttons.keys():
		var button: Button = _buttons[key]
		button.set_pressed_no_signal(key == id)
	# Keep the current choice selected even if the same tile is clicked again.
	if _buttons.has(id):
		(_buttons[id] as Button).set_pressed_no_signal(true)
	_refresh_preview()
	_update_confirm()


func _refresh_preview() -> void:
	var image_path := ""
	var display_name := ""
	match mode:
		Mode.CHARACTER:
			var item := Catalog.find_character(_selected_id)
			display_name = item.name
			image_path = Catalog.character_image_path(item.id)
		Mode.MACHINE:
			var machine := Catalog.find_machine(_selected_id)
			display_name = machine.name
			image_path = Catalog.machine_image_path(machine.id)
		Mode.COURSE:
			var course := Catalog.find_course(_selected_id)
			display_name = course.name
			_preview.texture = null
			_name_label.text = display_name
			return

	_name_label.text = display_name
	if image_path != "" and ResourceLoader.exists(image_path):
		_preview.texture = load(image_path)
	else:
		_preview.texture = null


func _update_confirm() -> void:
	_confirm.disabled = _selected_id == ""


func _on_back_pressed() -> void:
	match mode:
		Mode.CHARACTER:
			get_tree().change_scene_to_file("res://ui/title.tscn")
		Mode.MACHINE:
			get_tree().change_scene_to_file("res://ui/select_character.tscn")
		Mode.COURSE:
			get_tree().change_scene_to_file("res://ui/select_machine.tscn")


func _on_confirm_pressed() -> void:
	match mode:
		Mode.CHARACTER:
			GameState.selected_character_id = _selected_id
			get_tree().change_scene_to_file("res://ui/select_machine.tscn")
		Mode.MACHINE:
			GameState.selected_machine_id = _selected_id
			get_tree().change_scene_to_file("res://ui/select_course.tscn")
		Mode.COURSE:
			GameState.selected_course_id = _selected_id
			get_tree().change_scene_to_file("res://race/race.tscn")
