extends Control

enum Mode { CHARACTER, MACHINE, COURSE }

@export var mode: Mode = Mode.CHARACTER

const MODEL_PREVIEW_SCRIPT := preload("res://ui/model_preview.gd")

var _preview: SubViewportContainer
var _name_label: Label
var _confirm: Button
var _left_panel: Control
var _grid_wrap: CenterContainer
var _grid_node: GridContainer
var _selected_id: String = ""
var _buttons: Dictionary = {}
var _tile_selectable: Dictionary = {}
var _shown_id: String = ""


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
	_refresh_selection_visuals()
	_update_confirm()
	call_deferred("_relayout_image_tiles")


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		call_deferred("_relayout_image_tiles")


func _process(_delta: float) -> void:
	var target := _preview_target_id()
	if target == "" or target == _shown_id:
		return
	_shown_id = target
	_apply_preview(target)


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 28)
	match mode:
		Mode.CHARACTER:
			title.text = "キャラクター選択"
		Mode.MACHINE:
			title.text = "マシン選択"
		Mode.COURSE:
			title.text = "コース選択"
	root.add_child(title)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	root.add_child(body)

	_left_panel = VBoxContainer.new()
	_left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_panel.size_flags_stretch_ratio = 1.35
	_left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_left_panel)

	_grid_wrap = CenterContainer.new()
	_grid_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_panel.add_child(_grid_wrap)

	_grid_node = GridContainer.new()
	_grid_node.columns = 6
	_grid_node.add_theme_constant_override("h_separation", 4)
	_grid_node.add_theme_constant_override("v_separation", 4)
	_grid_wrap.add_child(_grid_node)

	var right := PanelContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.15 if mode == Mode.CHARACTER else 1.0
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(right)

	var right_margin := MarginContainer.new()
	right_margin.add_theme_constant_override("margin_left", 14)
	right_margin.add_theme_constant_override("margin_right", 14)
	right_margin.add_theme_constant_override("margin_top", 14)
	right_margin.add_theme_constant_override("margin_bottom", 14)
	right.add_child(right_margin)

	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 10)
	right_margin.add_child(right_col)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 16)
	right_col.add_child(header_row)

	var preview_label := Label.new()
	preview_label.text = "プレビュー"
	preview_label.add_theme_font_size_override("font_size", 20)
	header_row.add_child(preview_label)

	_name_label = Label.new()
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", 26)
	header_row.add_child(_name_label)

	_preview = SubViewportContainer.new()
	_preview.set_script(MODEL_PREVIEW_SCRIPT)
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.custom_minimum_size = Vector2(360, 360) if mode == Mode.CHARACTER else Vector2(320, 320)
	right_col.add_child(_preview)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	root.add_child(footer)

	var back := Button.new()
	back.text = "もどる"
	back.custom_minimum_size = Vector2(140, 44)
	back.pressed.connect(_on_back_pressed)
	footer.add_child(back)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	_confirm = Button.new()
	_confirm.custom_minimum_size = Vector2(180, 44)
	_confirm.add_theme_font_size_override("font_size", 20)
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
		var button := _make_image_tile(item.id, item.name, Catalog.character_image_path(item.id), true)
		_grid_node.add_child(button)
		_buttons[item.id] = button


func _populate_machines() -> void:
	for item in Catalog.MACHINES:
		var selectable: bool = item.selectable
		var button := _make_image_tile(item.id, item.name, Catalog.machine_image_path(item.id), selectable)
		_grid_node.add_child(button)
		_buttons[item.id] = button


func _populate_courses() -> void:
	_grid_node.columns = 2
	for item in Catalog.list_courses():
		var button := _make_text_tile(item.id, item.name, true)
		_grid_node.add_child(button)
		_buttons[item.id] = button
	for i in 3:
		_grid_node.add_child(_make_text_tile("locked_%d" % i, "準備中", false))


func _empty_style() -> StyleBoxEmpty:
	return StyleBoxEmpty.new()


func _image_tile_count() -> int:
	var n := 0
	for key in _buttons.keys():
		if _buttons[key] is TextureButton:
			n += 1
	return n


func _relayout_image_tiles() -> void:
	if mode == Mode.COURSE:
		return
	if _left_panel == null or _grid_node == null:
		return
	var count := _image_tile_count()
	if count == 0:
		return

	var cols := _grid_node.columns
	var rows := int(ceil(count / float(cols)))
	var area := _left_panel.size
	if area.x < cols * 8 or area.y < rows * 8:
		return

	const GAP := 4
	var max_w := (area.x - (cols - 1) * GAP) / float(cols)
	var max_h := (area.y - (rows - 1) * GAP) / float(rows)
	var tile := int(floor(min(max_w, max_h)))
	tile = clampi(tile, 48, 256)

	_grid_node.add_theme_constant_override("h_separation", GAP)
	_grid_node.add_theme_constant_override("v_separation", GAP)
	for key in _buttons.keys():
		var button: Control = _buttons[key]
		if button is TextureButton:
			button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			button.custom_minimum_size = Vector2(tile, tile)


func _make_image_tile(id: String, display_name: String, image_path: String, selectable: bool) -> TextureButton:
	var button := TextureButton.new()
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size = Vector2(84, 84)
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.tooltip_text = display_name
	_tile_selectable[id] = selectable
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, _empty_style())
	var tex := Catalog.load_texture(image_path)
	if tex:
		button.texture_normal = tex
		button.texture_pressed = tex
		button.texture_hover = tex
		button.texture_disabled = tex
	if selectable:
		button.pressed.connect(_on_tile_pressed.bind(id))
	else:
		button.modulate = Color(0.5, 0.5, 0.5, 1.0)
	return button


func _make_text_tile(id: String, display_name: String, selectable: bool) -> Button:
	var button := Button.new()
	button.toggle_mode = selectable
	button.focus_mode = Control.FOCUS_NONE
	button.text = display_name
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(180, 100)
	button.add_theme_font_size_override("font_size", 22)
	button.button_pressed = selectable and id == _selected_id
	_tile_selectable[id] = selectable
	if selectable:
		button.pressed.connect(_on_tile_pressed.bind(id))
	else:
		button.disabled = true
		button.modulate = Color(0.55, 0.55, 0.55, 1.0)
	return button


func _id_under_mouse() -> String:
	var hovered := get_viewport().gui_get_hovered_control()
	while hovered != null:
		for key in _buttons.keys():
			if _buttons[key] == hovered:
				return str(key)
		hovered = hovered.get_parent() as Control
	return ""


func _preview_target_id() -> String:
	var under := _id_under_mouse()
	if under != "" and not str(under).begins_with("locked_"):
		return under
	return _selected_id


func _on_tile_pressed(id: String) -> void:
	_selected_id = id
	_refresh_selection_visuals()
	_update_confirm()
	if _shown_id != id:
		_shown_id = id
		_apply_preview(id)


func _refresh_selection_visuals() -> void:
	for key in _buttons.keys():
		var button: Control = _buttons[key]
		var selectable: bool = _tile_selectable.get(key, true)
		if button is TextureButton:
			if not selectable:
				button.modulate = Color(0.5, 0.5, 0.5, 1.0)
			elif key == _selected_id:
				button.modulate = Color.WHITE
			else:
				button.modulate = Color(0.88, 0.88, 0.88, 1.0)
		elif button is Button and (button as Button).toggle_mode:
			(button as Button).set_pressed_no_signal(key == _selected_id)


func _apply_preview(id: String) -> void:
	match mode:
		Mode.CHARACTER:
			var item := Catalog.find_character(id)
			_name_label.text = item.name
			_preview.request_scene(Catalog.character_scene_path(item.id), MODEL_PREVIEW_SCRIPT.CHARACTER_MODEL_OFFSET)
		Mode.MACHINE:
			var machine := Catalog.find_machine(id)
			_name_label.text = machine.name
			_preview.request_machine_with_rider(
				Catalog.machine_scene_path(machine.id),
				Catalog.character_scene_path(GameState.selected_character_id),
			)
		Mode.COURSE:
			if str(id).begins_with("locked_"):
				return
			var course := Catalog.find_course(id)
			_name_label.text = course.name
			_preview.request_course()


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
			GameState.race_quit_scene = ""
			get_tree().change_scene_to_file("res://race/race.tscn")
