extends Control

var _course: CourseData
var _current_path: String = ""
var _canvas: CourseCanvas
var _course_pick: OptionButton
var _new_course_id: LineEdit
var _path_label: OptionButton
var _debug_hit: CheckBox
var _point_spin_x: SpinBox
var _point_spin_y: SpinBox
var _point_spin_z: SpinBox
var _point_spin_w: SpinBox
var _lap_spin: SpinBox
var _closed_check: CheckBox
var _status: Label
var _selected: int = -1
var _default_width_spin: SpinBox
var _show_width_check: CheckBox
var _pad_deck_btn: Button
var _pad_spin_w: SpinBox
var _pad_spin_d: SpinBox
var _pad_size_sync: bool = false
var _cp_order_spin: SpinBox
var _cp_width_spin: SpinBox
var _cp_angle_spin: SpinBox
var _cp_place_btn: Button
var _cp_sync: bool = false
var _boost_place_btn: Button
var _jump_place_btn: Button
var _point_dock: PanelContainer
var _point_flow: HFlowContainer
var _point_reopen: Button
var _point_buttons: Array[Button] = []
var _point_group: ButtonGroup
var _point_list_key: String = ""
var _point_list_sync: bool = false
var _point_list_open: bool = false
var _jump_after_check: CheckBox
var _boost_after_check: CheckBox
var _undo_stack: Array[Dictionary] = []
var _drag_undo_pushed: bool = false

const UNDO_MAX := 40
const DEFAULT_TRACK_WIDTH := 32.0
## OptionButton 用 ID（0=本線）。edit_branch とは別（本線=-1）。
const PATH_LIST_MAIN := 0
const EDITOR_SESSION_PATH := "user://course_editor_session.tres"


func _ready() -> void:
	_build_ui()
	_refresh_course_picker()
	if GameState.editor_restore_from_test:
		if _restore_after_test_run():
			return
	if _course_pick.item_count > 0:
		_load_course(str(_course_pick.get_item_metadata(_course_pick.selected)))


func _build_ui() -> void:
	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 12)
	root.add_theme_constant_override("margin_right", 12)
	root.add_theme_constant_override("margin_top", 10)
	root.add_theme_constant_override("margin_bottom", 10)
	add_child(root)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	root.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)

	var title := Label.new()
	title.text = "コースエディタ"
	title.add_theme_font_size_override("font_size", 26)
	header.add_child(title)

	var header_actions := HBoxContainer.new()
	header_actions.add_theme_constant_override("separation", 8)
	header.add_child(header_actions)

	var test_btn_header := Button.new()
	test_btn_header.text = "試走"
	test_btn_header.custom_minimum_size = Vector2(72, 36)
	test_btn_header.pressed.connect(_on_test_race)
	header_actions.add_child(test_btn_header)

	var save_btn_header := Button.new()
	save_btn_header.text = "保存"
	save_btn_header.custom_minimum_size = Vector2(72, 36)
	save_btn_header.pressed.connect(_on_save)
	header_actions.add_child(save_btn_header)

	var title_btn_header := Button.new()
	title_btn_header.text = "タイトルへ"
	title_btn_header.custom_minimum_size = Vector2(96, 36)
	title_btn_header.pressed.connect(_on_back_to_title)
	header_actions.add_child(title_btn_header)

	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.text = ""
	header.add_child(_status)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	column.add_child(body)

	body.add_child(_make_point_dock())

	_canvas = CourseCanvas.new()
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.custom_minimum_size = Vector2(640, 480)
	_canvas.point_selected.connect(_on_point_selected)
	_canvas.point_moved.connect(_on_point_moved)
	_canvas.surface_pad_created.connect(_on_surface_pad_created)
	_canvas.surface_pad_selected.connect(_on_surface_pad_selected)
	_canvas.surface_pad_move_started.connect(_on_surface_pad_move_started)
	_canvas.checkpoint_created.connect(_on_checkpoint_created)
	_canvas.checkpoint_selected.connect(_on_checkpoint_selected)
	_canvas.checkpoint_move_started.connect(_on_checkpoint_move_started)
	_canvas.checkpoint_delete_requested.connect(_on_delete_checkpoint)
	body.add_child(_canvas)

	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(260, 0)
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(side)

	var side_margin := MarginContainer.new()
	side_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	side_margin.add_theme_constant_override("margin_left", 10)
	side_margin.add_theme_constant_override("margin_right", 10)
	side_margin.add_theme_constant_override("margin_top", 10)
	side_margin.add_theme_constant_override("margin_bottom", 10)
	side.add_child(side_margin)

	var side_outer := VBoxContainer.new()
	side_outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_outer.add_theme_constant_override("separation", 8)
	side_margin.add_child(side_outer)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_outer.add_child(scroll)

	var side_col := VBoxContainer.new()
	side_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_col.custom_minimum_size = Vector2(228, 0)
	side_col.add_theme_constant_override("separation", 8)
	scroll.add_child(side_col)

	_path_label = OptionButton.new()
	_path_label.add_item("本線", PATH_LIST_MAIN)
	side_col.add_child(_path_label)
	_path_label.item_selected.connect(_on_path_changed)

	side_col.add_child(_section_label("編集するコース"))
	_course_pick = OptionButton.new()
	_course_pick.item_selected.connect(_on_course_pick_changed)
	side_col.add_child(_course_pick)

	var new_row := HBoxContainer.new()
	side_col.add_child(new_row)
	_new_course_id = LineEdit.new()
	_new_course_id.placeholder_text = "新規ID (例: canyon)"
	_new_course_id.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_row.add_child(_new_course_id)
	var new_btn := Button.new()
	new_btn.text = "新規"
	new_btn.pressed.connect(_on_new_course)
	new_row.add_child(new_btn)

	side_col.add_child(_section_label("レース"))
	_lap_spin = _make_spin(1, 99, 1, side_col, "周回数", true)
	_lap_spin.value_changed.connect(func(_v: float) -> void: _apply_course_meta())
	_closed_check = CheckBox.new()
	_closed_check.text = "閉じたループ"
	_closed_check.toggled.connect(func(_on: bool) -> void: _apply_course_meta())
	side_col.add_child(_closed_check)

	_debug_hit = CheckBox.new()
	_debug_hit.text = "当たり判定を表示（試走時）"
	_debug_hit.button_pressed = GameState.debug_show_collision
	_debug_hit.toggled.connect(func(on: bool) -> void: GameState.debug_show_collision = on)
	side_col.add_child(_debug_hit)

	side_col.add_child(_section_label("頂点（平面でドラッグ＝位置）"))
	_point_spin_x = _make_spin(-200, 200, 0.5, side_col, "位置 X")
	_point_spin_z = _make_spin(-200, 200, 0.5, side_col, "位置 Z")
	_point_spin_y = _make_spin(-30, 40, 0.25, side_col, "頂点の高さ")
	var climb_note := Label.new()
	climb_note.text = "赤い線の区間は傾きが急すぎて登れません。保存と試走はできます。"
	climb_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	climb_note.add_theme_font_size_override("font_size", 13)
	climb_note.modulate = Color(1.0, 0.72, 0.68)
	side_col.add_child(climb_note)

	side_col.add_child(_section_label("道の横幅"))
	_default_width_spin = _make_spin(6, 48, 0.5, side_col, "デフォルト幅")
	_default_width_spin.value_changed.connect(_on_default_width_changed)
	_point_spin_w = _make_spin(6, 48, 0.5, side_col, "区間の幅")

	for spin in [_point_spin_x, _point_spin_y, _point_spin_z, _point_spin_w]:
		spin.value_changed.connect(_on_point_field_changed)

	side_col.add_child(_section_label("床ギミック（空所をドラッグで配置、置いたものはドラッグで移動）"))
	var pad_row := HBoxContainer.new()
	side_col.add_child(pad_row)
	var boost_place := Button.new()
	var jump_place := Button.new()
	_boost_place_btn = boost_place
	_jump_place_btn = jump_place
	boost_place.text = "加速床"
	boost_place.toggle_mode = true
	boost_place.toggled.connect(func(on: bool) -> void: _on_place_toggled(0, on, boost_place, jump_place))
	pad_row.add_child(boost_place)
	jump_place.text = "ジャンプ台"
	jump_place.toggle_mode = true
	jump_place.toggled.connect(func(on: bool) -> void: _on_place_toggled(1, on, jump_place, boost_place))
	pad_row.add_child(jump_place)
	var del_pad := Button.new()
	del_pad.text = "選択した床ギミックを削除"
	del_pad.pressed.connect(_on_delete_surface_pad)
	side_col.add_child(del_pad)
	_pad_deck_btn = Button.new()
	_pad_deck_btn.text = "もう一方の道へ移す"
	_pad_deck_btn.visible = false
	_pad_deck_btn.pressed.connect(_on_switch_pad_deck)
	side_col.add_child(_pad_deck_btn)
	_pad_spin_w = _make_spin(1, 400, 0.5, side_col, "横幅")
	_pad_spin_d = _make_spin(1, 400, 0.5, side_col, "奥行き")
	_pad_spin_w.value_changed.connect(_on_pad_size_changed)
	_pad_spin_d.value_changed.connect(_on_pad_size_changed)
	_pad_spin_w.get_parent().visible = false
	_pad_spin_d.get_parent().visible = false

	side_col.add_child(_section_label("周回の判定線（ループでは番号順に通過し、周回が増えるのはゴール線だけ）"))
	_cp_order_spin = _make_spin(1, 99, 1, side_col, "番号", true)
	_cp_order_spin.value_changed.connect(_on_checkpoint_order_changed)
	_cp_width_spin = _make_spin(2, 400, 0.5, side_col, "線の長さ")
	_cp_width_spin.value_changed.connect(_on_checkpoint_width_changed)
	_cp_width_spin.get_parent().visible = false
	_cp_angle_spin = _make_spin(-180, 180, 1, side_col, "角度")
	_cp_angle_spin.value_changed.connect(_on_checkpoint_angle_changed)
	_cp_angle_spin.get_parent().visible = false
	var cp_row := HBoxContainer.new()
	side_col.add_child(cp_row)
	_cp_place_btn = Button.new()
	_cp_place_btn.text = "判定線を置く"
	_cp_place_btn.toggle_mode = true
	_cp_place_btn.toggled.connect(_on_checkpoint_place_toggled)
	cp_row.add_child(_cp_place_btn)
	var cp_flip := Button.new()
	cp_flip.text = "向きを反転"
	cp_flip.pressed.connect(_on_checkpoint_flip)
	cp_row.add_child(cp_flip)
	var cp_del := Button.new()
	cp_del.text = "選択した判定線を削除"
	cp_del.pressed.connect(_on_delete_checkpoint)
	side_col.add_child(cp_del)

	var tool_row := HBoxContainer.new()
	side_col.add_child(tool_row)
	var undo_btn := Button.new()
	undo_btn.text = "元に戻す"
	undo_btn.pressed.connect(_on_undo)
	tool_row.add_child(undo_btn)
	var clear_btn := Button.new()
	clear_btn.text = "頂点を全部消す"
	clear_btn.pressed.connect(_on_clear_all_points)
	tool_row.add_child(clear_btn)

	var view_row := HBoxContainer.new()
	side_col.add_child(view_row)
	_show_width_check = CheckBox.new()
	_show_width_check.text = "道幅を表示"
	_show_width_check.button_pressed = true
	_show_width_check.toggled.connect(_on_show_width_toggled)
	view_row.add_child(_show_width_check)

	var apply_w_btn := Button.new()
	apply_w_btn.text = "デフォルト幅を全頂点に適用"
	apply_w_btn.pressed.connect(_on_apply_default_width_all)
	side_col.add_child(apply_w_btn)

	var point_row := HBoxContainer.new()
	side_col.add_child(point_row)
	var add_pt := Button.new()
	add_pt.text = "頂点を追加"
	add_pt.pressed.connect(_on_add_point)
	point_row.add_child(add_pt)
	var del_pt := Button.new()
	del_pt.text = "頂点を削除"
	del_pt.pressed.connect(_on_delete_point)
	point_row.add_child(del_pt)

	var branch_row := HBoxContainer.new()
	side_col.add_child(branch_row)
	var add_branch := Button.new()
	add_branch.text = "枝を追加"
	add_branch.pressed.connect(_on_add_branch)
	branch_row.add_child(add_branch)
	var del_branch := Button.new()
	del_branch.text = "選択中の枝を削除"
	del_branch.pressed.connect(_on_delete_branch)
	branch_row.add_child(del_branch)

	var file_row := HBoxContainer.new()
	side_col.add_child(file_row)
	var save_btn := Button.new()
	save_btn.text = "保存"
	save_btn.pressed.connect(_on_save)
	file_row.add_child(save_btn)
	var reload_btn := Button.new()
	reload_btn.text = "再読込"
	reload_btn.pressed.connect(func() -> void: _load_course(_current_path))
	file_row.add_child(reload_btn)

	side_col.add_child(_section_label("ホイールで拡大・縮小、ホイールボタンをドラッグで移動"))


func _section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 15)
	return label


func _make_spin(min_v: float, max_v: float, step: float, parent: Control, prefix: String = "", always_on: bool = false) -> SpinBox:
	var row := HBoxContainer.new()
	parent.add_child(row)
	if prefix != "":
		var cap := Label.new()
		cap.text = prefix
		cap.custom_minimum_size = Vector2(72, 0)
		row.add_child(cap)
	var spin := SpinBox.new()
	spin.min_value = min_v
	spin.max_value = max_v
	spin.step = step
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.editable = always_on
	row.add_child(spin)
	return spin


func _refresh_course_picker() -> void:
	_course_pick.clear()
	var index := 0
	var select_index := 0
	for item in Catalog.list_courses():
		var id: String = item.id
		var path := Catalog.course_resource_path(id)
		_course_pick.add_item("%s (%s)" % [item.name, id])
		_course_pick.set_item_metadata(index, path)
		if _current_path == path:
			select_index = index
		index += 1
	if _current_path != "":
		for i in _course_pick.item_count:
			if str(_course_pick.get_item_metadata(i)) == _current_path:
				select_index = i
				break
	elif _course_pick.item_count > 0:
		select_index = 0
	_course_pick.select(select_index)


func _pick_course_in_list(path: String) -> void:
	if path == "":
		return
	for i in _course_pick.item_count:
		if str(_course_pick.get_item_metadata(i)) == path:
			_course_pick.select(i)
			return


func _on_course_pick_changed(index: int) -> void:
	var path: String = str(_course_pick.get_item_metadata(index))
	if path == "" or path == _current_path:
		return
	if _course != null:
		_on_save_silent()
	_load_course(path)


func _load_course(path: String) -> void:
	if not ResourceLoader.exists(path):
		_status.text = "見つかりません: %s" % path
		return
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if loaded == null or not (loaded is CourseData):
		_status.text = "CourseData ではありません"
		return
	_course = _clone_course(loaded as CourseData)
	_current_path = path
	_sync_ui_from_course()
	_status.text = "読込: %s（本線 %d / 枝 %d）" % [
		path,
		_course.main_control_points.size(),
		_course.branches.size(),
	]


func _build_course_snapshot() -> CourseData:
	_push_to_course()
	_apply_course_meta()
	return _clone_course(_course)


func _persist_test_session() -> void:
	var snapshot := _build_course_snapshot()
	var session_err := ResourceSaver.save(snapshot, EDITOR_SESSION_PATH)
	GameState.editor_course_backup = snapshot
	GameState.editor_restore_course_path = _current_path
	GameState.editor_restore_from_test = true
	if session_err != OK:
		push_warning("試走セッション保存失敗: %s" % str(session_err))


func _restore_after_test_run() -> bool:
	GameState.editor_restore_from_test = false
	var res_path := GameState.editor_restore_course_path
	var backup := GameState.editor_course_backup
	GameState.editor_restore_course_path = ""
	GameState.editor_course_backup = null

	var data: CourseData = null
	if backup != null and backup is CourseData:
		data = (backup as CourseData).duplicate(true)
	elif ResourceLoader.exists(EDITOR_SESSION_PATH):
		var session := ResourceLoader.load(
			EDITOR_SESSION_PATH,
			"",
			ResourceLoader.CACHE_MODE_IGNORE,
		)
		if session is CourseData:
			data = session as CourseData

	if data == null:
		_status.text = "試走の復元に失敗しました"
		return false

	_course = data
	_current_path = res_path
	if _current_path == "" and _course.course_id != "":
		_current_path = Catalog.course_resource_path(_course.course_id)
	_sync_ui_from_course()
	_pick_course_in_list(_current_path)
	_status.text = "試走前の編集内容を復元しました（頂点 %d）" % _course.main_control_points.size()
	return true


func _rebuild_path_options() -> void:
	_path_label.clear()
	_path_label.add_item("本線", PATH_LIST_MAIN)
	if _course == null:
		return
	for i in _course.branches.size():
		_path_label.add_item("枝 %d" % [i + 1], i + 1)


func _path_list_id_to_edit_branch(list_id: int) -> int:
	if list_id <= PATH_LIST_MAIN:
		return -1
	return list_id - 1


func _edit_branch_to_path_list_id(edit_branch: int) -> int:
	if edit_branch < 0:
		return PATH_LIST_MAIN
	return edit_branch + 1


func _apply_path_list_id(list_id: int, push_course: bool = true) -> void:
	if push_course:
		_push_to_course()
	var edit_branch := _path_list_id_to_edit_branch(list_id)
	_canvas.set_edit_target(edit_branch)
	_selected = -1
	_drag_undo_pushed = false
	_refresh_point_fields()
	_canvas.grab_focus()
	_canvas.queue_redraw()


func _select_path_option(edit_branch: int) -> void:
	var list_id := _edit_branch_to_path_list_id(edit_branch)
	var pick := 0
	for i in _path_label.item_count:
		if _path_label.get_item_id(i) == list_id:
			pick = i
			break
	_path_label.set_block_signals(true)
	_path_label.select(pick)
	_path_label.set_block_signals(false)
	_apply_path_list_id(_path_label.get_item_id(pick), true)


func _clone_course(src: CourseData) -> CourseData:
	var dst := CourseData.new()
	dst.course_id = src.course_id
	dst.display_name = src.display_name
	dst.lap_count = src.lap_count
	dst.closed_loop = src.closed_loop
	dst.samples_per_span = src.samples_per_span
	dst.default_track_width = src.default_track_width
	dst.main_control_points = _copy_vec3(src.main_control_points)
	dst.main_widths = _copy_f32(src.main_widths)
	dst.jump_after_control_indices = _copy_i32(src.jump_after_control_indices)
	dst.boost_after_control_indices = _copy_i32(src.boost_after_control_indices)
	dst.surface_pads = _clone_pads(src.surface_pads)
	dst.checkpoints = _clone_checkpoints(src.checkpoints)
	for b in src.branches:
		if b == null:
			continue
		var nb := CourseBranchData.new()
		nb.control_points = _copy_vec3(b.control_points)
		nb.widths = _copy_f32(b.widths)
		dst.branches.append(nb)
	return dst


func _copy_vec3(src: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(src.size())
	for i in src.size():
		out[i] = src[i]
	return out


func _copy_f32(src: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(src.size())
	for i in src.size():
		out[i] = src[i]
	return out


func _copy_i32(src: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(src.size())
	for i in src.size():
		out[i] = src[i]
	return out


func _sync_ui_from_course() -> void:
	_rebuild_path_options()

	_canvas.main_points = _copy_vec3(_course.main_control_points)
	_canvas.branch_points.clear()
	for b in _course.branches:
		if b != null:
			_canvas.branch_points.append(b.control_points.duplicate())
		else:
			_canvas.branch_points.append(PackedVector3Array())
	_canvas.closed_loop = _course.closed_loop
	_canvas.lap_count = _course.lap_count
	_canvas.main_widths = _course.main_widths.duplicate()
	_canvas.default_track_width = _default_width()
	_canvas.branch_widths.clear()
	for b in _course.branches:
		if b != null:
			_canvas.branch_widths.append(b.widths.duplicate())
		else:
			_canvas.branch_widths.append(PackedFloat32Array())
	_canvas.set_view_from_points(_course.main_control_points)
	_lap_spin.set_value_no_signal(_course.lap_count)
	_closed_check.set_pressed_no_signal(_course.closed_loop)
	_default_width_spin.set_value_no_signal(_default_width())
	if _show_width_check != null:
		_canvas.show_road_width = _show_width_check.button_pressed
	_selected = -1
	_drag_undo_pushed = false
	_undo_stack.clear()
	_refresh_point_fields()
	_sync_gimmick_canvas()
	_canvas.surface_pads = _course.surface_pads
	_canvas.selected_pad = -1
	_canvas.checkpoints = _course.checkpoints
	_canvas.selected_checkpoint = -1
	_canvas.placing_checkpoint = false
	if _cp_place_btn != null:
		_cp_place_btn.set_pressed_no_signal(false)
	_refresh_checkpoint_ui()
	_select_path_option(-1)
	_canvas.queue_redraw()


func _sync_gimmick_canvas() -> void:
	if _course == null:
		return
	_canvas.jump_after_vertex = _course.jump_after_control_indices.duplicate()
	_canvas.boost_after_vertex = _course.boost_after_control_indices.duplicate()


func _on_path_changed(_index: int) -> void:
	var sel := _path_label.selected
	if sel < 0:
		return
	_apply_path_list_id(_path_label.get_item_id(sel), true)


func _on_point_selected(index: int) -> void:
	_selected = index
	_drag_undo_pushed = false
	_refresh_point_fields()


func _on_point_moved(_index: int, _position: Vector3) -> void:
	if not _drag_undo_pushed:
		_push_undo_snapshot()
		_drag_undo_pushed = true
	_refresh_point_fields()
	_push_to_course()


func _active_points() -> PackedVector3Array:
	if _canvas.edit_branch < 0:
		return _canvas.main_points
	if _canvas.edit_branch < _canvas.branch_points.size():
		return _canvas.branch_points[_canvas.edit_branch]
	return PackedVector3Array()


func _active_widths() -> PackedFloat32Array:
	var pts := _active_points()
	var widths := PackedFloat32Array()
	widths.resize(pts.size())
	for i in pts.size():
		widths[i] = _width_for_index(i)
	return widths


func _default_width() -> float:
	if _course == null:
		return DEFAULT_TRACK_WIDTH
	return (
		_course.default_track_width
		if _course.default_track_width > 1.0
		else DEFAULT_TRACK_WIDTH
	)


func _width_for_index(index: int) -> float:
	if _canvas.edit_branch < 0:
		if index < _course.main_widths.size():
			return _course.main_widths[index]
		return _default_width()
	var b := _course.branches[_canvas.edit_branch]
	if index < b.widths.size():
		return b.widths[index]
	return _default_width()


func _segment_count_main() -> int:
	if _course == null or _canvas.main_points.size() < 2:
		return 0
	var n := _canvas.main_points.size() - 1
	if _course.closed_loop:
		n += 1
	return n


func _can_set_gimmick_on_selection() -> bool:
	return (
		_canvas.edit_branch < 0
		and _selected >= 0
		and _selected < _segment_count_main()
	)


func _refresh_gimmick_checks() -> void:
	if _jump_after_check == null or _boost_after_check == null:
		return
	var ok := _can_set_gimmick_on_selection()
	_jump_after_check.disabled = not ok
	_boost_after_check.disabled = not ok
	if not ok:
		_jump_after_check.set_pressed_no_signal(false)
		_boost_after_check.set_pressed_no_signal(false)
		return
	_jump_after_check.set_pressed_no_signal(_packed_has(_course.jump_after_control_indices, _selected))
	_boost_after_check.set_pressed_no_signal(_packed_has(_course.boost_after_control_indices, _selected))


func _packed_has(arr: PackedInt32Array, value: int) -> bool:
	for v in arr:
		if v == value:
			return true
	return false


func _packed_add(arr: PackedInt32Array, value: int) -> PackedInt32Array:
	if _packed_has(arr, value):
		return arr
	var out := arr.duplicate()
	out.append(value)
	return out


func _packed_remove(arr: PackedInt32Array, value: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for v in arr:
		if v != value:
			out.append(v)
	return out


func _shift_packed_indices(arr: PackedInt32Array, pivot: int, delta: int) -> PackedInt32Array:
	if delta == 0:
		return arr
	var out := PackedInt32Array()
	for v in arr:
		if delta > 0 and v >= pivot:
			out.append(v + delta)
		elif delta < 0 and v > pivot:
			out.append(v + delta)
		elif delta < 0 and v == pivot:
			pass
		else:
			out.append(v)
	return out


func _on_jump_after_toggled(on: bool) -> void:
	if not _can_set_gimmick_on_selection():
		return
	_push_undo_snapshot()
	if on:
		_course.jump_after_control_indices = _packed_add(_course.jump_after_control_indices, _selected)
	else:
		_course.jump_after_control_indices = _packed_remove(_course.jump_after_control_indices, _selected)
	_sync_gimmick_canvas()
	_canvas.queue_redraw()


func _on_boost_after_toggled(on: bool) -> void:
	if not _can_set_gimmick_on_selection():
		return
	_push_undo_snapshot()
	if on:
		_course.boost_after_control_indices = _packed_add(_course.boost_after_control_indices, _selected)
	else:
		_course.boost_after_control_indices = _packed_remove(_course.boost_after_control_indices, _selected)
	_sync_gimmick_canvas()
	_canvas.queue_redraw()


func _make_point_dock() -> Control:
	var column := VBoxContainer.new()
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)

	_point_reopen = Button.new()
	_point_reopen.text = "頂点"
	_point_reopen.custom_minimum_size = Vector2(52, 36)
	_point_reopen.visible = not _point_list_open
	_point_reopen.pressed.connect(func() -> void: _set_point_list_open(true))
	column.add_child(_point_reopen)

	_point_dock = PanelContainer.new()
	_point_dock.custom_minimum_size = Vector2(188, 0)
	_point_dock.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_point_dock.visible = _point_list_open
	column.add_child(_point_dock)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_point_dock.add_child(margin)

	var inner := VBoxContainer.new()
	inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 6)
	margin.add_child(inner)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	inner.add_child(header)
	var title := Label.new()
	title.text = "頂点"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "閉じる"
	close_btn.pressed.connect(func() -> void: _set_point_list_open(false))
	header.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inner.add_child(scroll)

	_point_flow = HFlowContainer.new()
	_point_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_point_flow.add_theme_constant_override("h_separation", 4)
	_point_flow.add_theme_constant_override("v_separation", 4)
	scroll.add_child(_point_flow)
	return column


func _set_point_list_open(open: bool) -> void:
	_point_list_open = open
	if _point_dock != null:
		_point_dock.visible = open
	if _point_reopen != null:
		_point_reopen.visible = not open


func _refresh_point_buttons() -> void:
	if _point_flow == null or _canvas == null:
		return
	var pts := _active_points()
	var key := "%d:%d" % [_canvas.edit_branch, pts.size()]
	if key != _point_list_key:
		_point_list_key = key
		for child in _point_flow.get_children():
			child.free()
		_point_buttons.clear()
		_point_group = ButtonGroup.new()
		_point_group.allow_unpress = true
		for i in pts.size():
			var btn := Button.new()
			btn.text = str(i)
			btn.toggle_mode = true
			btn.button_group = _point_group
			btn.custom_minimum_size = Vector2(40, 28)
			btn.focus_mode = Control.FOCUS_NONE
			var index := i
			btn.toggled.connect(func(on: bool) -> void:
				if on and not _point_list_sync:
					_canvas.select_and_focus(index)
			)
			_point_flow.add_child(btn)
			_point_buttons.append(btn)
	_point_list_sync = true
	for i in _point_buttons.size():
		var chosen := i == _selected
		_point_buttons[i].set_pressed_no_signal(chosen)
		_point_buttons[i].modulate = Color(1.0, 0.86, 0.35) if chosen else Color(1, 1, 1, 1)
	_point_list_sync = false


func _refresh_point_fields() -> void:
	_refresh_point_buttons()
	var pts := _active_points()
	var enabled := _selected >= 0 and _selected < pts.size()
	for spin in [_point_spin_x, _point_spin_y, _point_spin_z, _point_spin_w]:
		spin.editable = enabled
	_refresh_gimmick_checks()
	if not enabled:
		return
	var p := pts[_selected]
	_point_spin_x.set_value_no_signal(p.x)
	_point_spin_y.set_value_no_signal(p.y)
	_point_spin_z.set_value_no_signal(p.z)
	_point_spin_w.set_value_no_signal(_width_for_index(_selected))


func _on_point_field_changed(_v: float) -> void:
	if _selected < 0:
		return
	_push_undo_snapshot()
	var pts := _active_points()
	if _selected >= pts.size():
		return
	var p := pts[_selected]
	p.x = float(_point_spin_x.value)
	p.y = float(_point_spin_y.value)
	p.z = float(_point_spin_z.value)
	pts[_selected] = p
	if _canvas.edit_branch < 0:
		_canvas.main_points = pts
		_ensure_widths_main()
		if _selected < _course.main_widths.size():
			_course.main_widths[_selected] = float(_point_spin_w.value)
		_canvas.main_widths = _course.main_widths.duplicate()
	else:
		_canvas.branch_points[_canvas.edit_branch] = pts
		var b := _course.branches[_canvas.edit_branch]
		_ensure_widths_branch(b)
		if _selected < b.widths.size():
			b.widths[_selected] = float(_point_spin_w.value)
		_canvas.branch_widths[_canvas.edit_branch] = b.widths.duplicate()
	_canvas.queue_redraw()
	_push_to_course()


func _apply_course_meta() -> void:
	_course.lap_count = int(_lap_spin.value)
	_course.closed_loop = _closed_check.button_pressed
	_canvas.closed_loop = _course.closed_loop
	_canvas.lap_count = _course.lap_count
	_canvas.queue_redraw()


func _push_to_course() -> void:
	if _course == null:
		return
	_course.main_control_points = _canvas.main_points.duplicate()
	_course.main_widths = _canvas.main_widths.duplicate()
	for i in _canvas.branch_points.size():
		if i < _course.branches.size() and _course.branches[i] != null:
			_course.branches[i].control_points = _canvas.branch_points[i].duplicate()
			if i < _canvas.branch_widths.size():
				_course.branches[i].widths = _canvas.branch_widths[i].duplicate()


func _on_add_point() -> void:
	_push_undo_snapshot()
	var pts := _active_points()
	var insert_pos := pts.size() if _selected < 0 else _selected + 1
	var base := Vector3.ZERO
	if _selected >= 0 and _selected < pts.size():
		base = pts[_selected]
	elif pts.size() > 0:
		base = pts[pts.size() - 1]
	var p := base + Vector3(4, base.y, 0)
	var new_pts := PackedVector3Array()
	for i in pts.size():
		if i == insert_pos:
			new_pts.append(p)
		new_pts.append(pts[i])
	if insert_pos >= pts.size():
		new_pts.append(p)
	if _canvas.edit_branch < 0:
		_canvas.main_points = new_pts
		_ensure_widths_main()
		if insert_pos < _course.main_widths.size():
			_course.main_widths.insert(insert_pos, _default_width())
		else:
			_course.main_widths.append(_default_width())
		_canvas.main_widths = _course.main_widths.duplicate()
		_course.jump_after_control_indices = _shift_packed_indices(
			_course.jump_after_control_indices,
			insert_pos,
			1,
		)
		_course.boost_after_control_indices = _shift_packed_indices(
			_course.boost_after_control_indices,
			insert_pos,
			1,
		)
		_sync_gimmick_canvas()
	else:
		_canvas.branch_points[_canvas.edit_branch] = new_pts
		var b := _course.branches[_canvas.edit_branch]
		_ensure_widths_branch(b)
		b.widths.insert(mini(insert_pos, b.widths.size()), _default_width())
		_canvas.branch_widths[_canvas.edit_branch] = b.widths.duplicate()
	_selected = insert_pos
	_refresh_point_fields()
	_canvas.queue_redraw()
	_push_to_course()


func _on_delete_point() -> void:
	if _selected < 0:
		return
	_push_undo_snapshot()
	var pts := _active_points()
	if pts.size() <= 2 or _selected >= pts.size():
		return
	var new_pts := PackedVector3Array()
	for i in pts.size():
		if i != _selected:
			new_pts.append(pts[i])
	if _canvas.edit_branch < 0:
		_canvas.main_points = new_pts
		if _selected < _course.main_widths.size():
			_course.main_widths.remove_at(_selected)
		_canvas.main_widths = _course.main_widths.duplicate()
		_course.jump_after_control_indices = _shift_packed_indices(
			_course.jump_after_control_indices,
			_selected,
			-1,
		)
		_course.boost_after_control_indices = _shift_packed_indices(
			_course.boost_after_control_indices,
			_selected,
			-1,
		)
		_sync_gimmick_canvas()
	else:
		_canvas.branch_points[_canvas.edit_branch] = new_pts
		var b := _course.branches[_canvas.edit_branch]
		if _selected < b.widths.size():
			b.widths.remove_at(_selected)
		_canvas.branch_widths[_canvas.edit_branch] = b.widths.duplicate()
	_selected = mini(_selected, new_pts.size() - 1)
	_refresh_point_fields()
	_canvas.queue_redraw()
	_push_to_course()


func _on_add_branch() -> void:
	_push_undo_snapshot()
	var branch := CourseBranchData.new()
	branch.control_points = PackedVector3Array([Vector3(0, 0, 0), Vector3(-6, 0, -8), Vector3(-12, 0, -20)])
	branch.widths = PackedFloat32Array([_default_width(), _default_width(), _default_width()])
	_course.branches.append(branch)
	_canvas.branch_points.append(branch.control_points.duplicate())
	_canvas.branch_widths.append(branch.widths.duplicate())
	_rebuild_path_options()
	_select_path_option(_course.branches.size() - 1)
	_selected = -1
	_refresh_point_fields()
	_canvas.queue_redraw()


func _on_delete_branch() -> void:
	if _course == null:
		return
	var index := _canvas.edit_branch
	if index < 0 or index >= _course.branches.size():
		_status.text = "削除する枝を、上の一覧で選んでください。本線は削除できません"
		return
	_push_undo_snapshot()
	var label := index + 1
	_course.branches.remove_at(index)
	if index < _canvas.branch_points.size():
		_canvas.branch_points.remove_at(index)
	if index < _canvas.branch_widths.size():
		_canvas.branch_widths.remove_at(index)
	_canvas.set_edit_target(-1)
	_selected = -1
	_rebuild_path_options()
	_select_path_option(-1)
	_refresh_point_fields()
	_canvas.queue_redraw()
	_status.text = "枝 %d を削除しました" % label


func _ensure_widths_main() -> void:
	while _course.main_widths.size() < _course.main_control_points.size():
		_course.main_widths.append(_default_width())


func _ensure_widths_branch(b: CourseBranchData) -> void:
	while b.widths.size() < b.control_points.size():
		b.widths.append(_default_width())


func _push_undo_snapshot() -> void:
	if _course == null:
		return
	_push_to_course()
	var snap := {
		"main_pts": _canvas.main_points.duplicate(),
		"main_w": _course.main_widths.duplicate(),
		"branch_pts": [],
		"branch_w": [],
		"branches_res": _course.branches.duplicate(true),
		"lap": _course.lap_count,
		"closed": _course.closed_loop,
		"default_w": _course.default_track_width,
		"jump_ix": _course.jump_after_control_indices.duplicate(),
		"boost_ix": _course.boost_after_control_indices.duplicate(),
		"pads": _clone_pads(_course.surface_pads),
		"checkpoints": _clone_checkpoints(_course.checkpoints),
		"edit_branch": _canvas.edit_branch,
		"selected": _selected,
	}
	for i in _canvas.branch_points.size():
		snap["branch_pts"].append(_canvas.branch_points[i].duplicate())
		if i < _canvas.branch_widths.size():
			snap["branch_w"].append(_canvas.branch_widths[i].duplicate())
		else:
			snap["branch_w"].append(PackedFloat32Array())
	_undo_stack.append(snap)
	if _undo_stack.size() > UNDO_MAX:
		_undo_stack.remove_at(0)


func _on_undo() -> void:
	if _undo_stack.is_empty():
		_status.text = "戻す履歴がありません"
		return
	var snap: Dictionary = _undo_stack.pop_back()
	_canvas.main_points = snap["main_pts"]
	_course.main_control_points = _canvas.main_points.duplicate()
	_course.main_widths = snap["main_w"]
	_canvas.main_widths = _course.main_widths.duplicate()
	_course.branches = snap["branches_res"]
	_canvas.branch_points.clear()
	_canvas.branch_widths.clear()
	var branch_pts: Array = snap["branch_pts"]
	var branch_w: Array = snap["branch_w"]
	for i in branch_pts.size():
		_canvas.branch_points.append(branch_pts[i])
		if i < branch_w.size():
			_canvas.branch_widths.append(branch_w[i])
		else:
			_canvas.branch_widths.append(PackedFloat32Array())
	_course.lap_count = int(snap["lap"])
	_course.closed_loop = bool(snap["closed"])
	_course.default_track_width = float(snap["default_w"])
	if snap.has("jump_ix"):
		_course.jump_after_control_indices = snap["jump_ix"]
	if snap.has("boost_ix"):
		_course.boost_after_control_indices = snap["boost_ix"]
	if snap.has("pads"):
		_course.surface_pads = snap["pads"]
		_canvas.surface_pads = _course.surface_pads
		_canvas.selected_pad = -1
	if snap.has("checkpoints"):
		_course.checkpoints = snap["checkpoints"]
		_canvas.checkpoints = _course.checkpoints
		_canvas.selected_checkpoint = -1
		_refresh_checkpoint_ui()
	_sync_gimmick_canvas()
	_canvas.edit_branch = int(snap["edit_branch"])
	_selected = int(snap["selected"])
	_rebuild_path_options()
	_select_path_option(_canvas.edit_branch)
	_sync_canvas_meta()
	_refresh_point_fields()
	_refresh_pad_deck_ui()
	_status.text = "元に戻しました"


func _on_checkpoint_place_toggled(on: bool) -> void:
	_canvas.placing_checkpoint = on
	if on:
		_canvas.place_kind = -1
		if _boost_place_btn != null:
			_boost_place_btn.set_pressed_no_signal(false)
		if _jump_place_btn != null:
			_jump_place_btn.set_pressed_no_signal(false)
		_status.text = "道を横切るようにドラッグして判定線を置きます。番号は左の値です"
	_canvas.queue_redraw()


func _on_checkpoint_created(center: Vector2, half_width: float, angle: float, deck_y: float) -> void:
	if _course == null:
		return
	_push_undo_snapshot()
	var gate := CourseCheckpoint.new()
	gate.order = int(_cp_order_spin.value)
	gate.center = center
	gate.half_width = half_width
	gate.angle = angle
	gate.deck_y = deck_y
	_course.checkpoints.append(gate)
	_canvas.checkpoints = _course.checkpoints
	_canvas.selected_checkpoint = _course.checkpoints.size() - 1
	_canvas.checkpoint_order = gate.order
	_canvas.queue_redraw()
	_refresh_checkpoint_ui()
	_status.text = "判定線 %d を置きました。同じ番号は枝と本線の両方に置けます" % gate.order


func _on_checkpoint_selected(index: int) -> void:
	_canvas.selected_checkpoint = index
	_refresh_checkpoint_ui()
	_canvas.queue_redraw()


func _on_checkpoint_move_started() -> void:
	_push_undo_snapshot()


func _selected_checkpoint() -> CourseCheckpoint:
	if _course == null:
		return null
	var index := _canvas.selected_checkpoint
	if index < 0 or index >= _course.checkpoints.size():
		return null
	return _course.checkpoints[index]


func _refresh_checkpoint_ui() -> void:
	if _cp_order_spin == null or _cp_width_spin == null or _cp_angle_spin == null:
		return
	var gate := _selected_checkpoint()
	_cp_width_spin.get_parent().visible = gate != null
	_cp_width_spin.editable = gate != null
	_cp_angle_spin.get_parent().visible = gate != null
	_cp_angle_spin.editable = gate != null
	_cp_sync = true
	if gate == null:
		_canvas.checkpoint_order = int(_cp_order_spin.value)
	else:
		_cp_order_spin.set_value_no_signal(gate.order)
		_cp_width_spin.set_value_no_signal(gate.half_width * 2.0)
		_cp_angle_spin.set_value_no_signal(_checkpoint_degrees(gate.angle))
		_canvas.checkpoint_order = gate.order
	_cp_sync = false


func _checkpoint_degrees(angle: float) -> float:
	return fposmod(rad_to_deg(angle) + 180.0, 360.0) - 180.0


func _on_checkpoint_angle_changed(value: float) -> void:
	if _cp_sync:
		return
	var gate := _selected_checkpoint()
	if gate == null:
		return
	_push_undo_snapshot()
	gate.angle = deg_to_rad(value)
	_canvas.queue_redraw()


func _on_checkpoint_order_changed(value: float) -> void:
	if _cp_sync:
		return
	var order := int(value)
	_canvas.checkpoint_order = order
	var gate := _selected_checkpoint()
	if gate == null:
		return
	_push_undo_snapshot()
	gate.order = order
	_canvas.queue_redraw()
	_status.text = "判定線の番号を %d にしました" % order


func _on_checkpoint_width_changed(value: float) -> void:
	if _cp_sync:
		return
	var gate := _selected_checkpoint()
	if gate == null:
		return
	_push_undo_snapshot()
	gate.half_width = float(value) * 0.5
	_canvas.queue_redraw()


func _on_checkpoint_flip() -> void:
	var gate := _selected_checkpoint()
	if gate == null:
		_status.text = "向きを変える判定線を選んでください"
		return
	_push_undo_snapshot()
	gate.angle += PI
	_canvas.queue_redraw()
	_status.text = "判定線の向きを反転しました"


func _on_delete_checkpoint() -> void:
	var index := _canvas.selected_checkpoint
	if _course == null or index < 0 or index >= _course.checkpoints.size():
		return
	_push_undo_snapshot()
	_course.checkpoints.remove_at(index)
	_canvas.checkpoints = _course.checkpoints
	_canvas.selected_checkpoint = -1
	_refresh_checkpoint_ui()
	_canvas.queue_redraw()
	_status.text = "判定線を削除しました"


func _clone_checkpoints(src: Array[CourseCheckpoint]) -> Array[CourseCheckpoint]:
	var out: Array[CourseCheckpoint] = []
	for gate in src:
		if gate == null:
			continue
		var copy := CourseCheckpoint.new()
		copy.order = gate.order
		copy.center = gate.center
		copy.half_width = gate.half_width
		copy.angle = gate.angle
		copy.deck_y = gate.deck_y
		out.append(copy)
	return out


func _clone_pads(src: Array[CourseSurfacePad]) -> Array[CourseSurfacePad]:
	var out: Array[CourseSurfacePad] = []
	for pad in src:
		if pad == null:
			continue
		var copy := CourseSurfacePad.new()
		copy.kind = pad.kind
		copy.center = pad.center
		copy.half_extents = pad.half_extents
		copy.angle = pad.angle
		copy.deck_y = pad.deck_y
		out.append(copy)
	return out


func _on_place_toggled(kind: int, on: bool, self_btn: Button, other_btn: Button) -> void:
	if on:
		other_btn.set_pressed_no_signal(false)
		_canvas.place_kind = kind
		_canvas.placing_checkpoint = false
		if _cp_place_btn != null:
			_cp_place_btn.set_pressed_no_signal(false)
		_status.text = "キャンバスをドラッグして範囲を指定"
	elif _canvas.place_kind == kind:
		_canvas.place_kind = -1
	_canvas.queue_redraw()


func _on_surface_pad_created(kind: int, center: Vector2, half_extents: Vector2) -> void:
	if _course == null:
		return
	_push_undo_snapshot()
	var pad := CourseSurfacePad.new()
	pad.kind = kind
	pad.center = center
	pad.half_extents = half_extents
	_canvas.bind_pad_deck(pad, false)
	_course.surface_pads.append(pad)
	_canvas.surface_pads = _course.surface_pads
	_canvas.selected_pad = _course.surface_pads.size() - 1
	_canvas.queue_redraw()
	_refresh_pad_deck_ui()
	var label := "加速床" if kind == 0 else "ジャンプ台"
	if is_inf(pad.deck_y):
		_status.text = "%sを配置しました" % label
	elif is_inf(_canvas.alternate_deck_y(pad)):
		_status.text = "%sを Y%.0f の道に配置しました" % [label, pad.deck_y]
	else:
		_status.text = "%sを Y%.0f の道に配置しました。交差しているので、ボタンでもう一方へ移せます" % [label, pad.deck_y]


func _on_surface_pad_selected(index: int) -> void:
	_canvas.selected_pad = index
	_canvas.queue_redraw()
	_refresh_pad_deck_ui()
	if index < 0 or _course == null or index >= _course.surface_pads.size():
		return
	var pad := _course.surface_pads[index]
	var alt := _canvas.alternate_deck_y(pad)
	if is_inf(alt):
		_status.text = "Y%.0f の道。本体をドラッグで移動。先端の点で角度" % pad.deck_y
	else:
		_status.text = "Y%.0f の道。交差しているので、ボタンで Y%.0f へ移せます" % [pad.deck_y, alt]


func _on_switch_pad_deck() -> void:
	if _course == null:
		return
	var index := _canvas.selected_pad
	if index < 0 or index >= _course.surface_pads.size():
		return
	var pad := _course.surface_pads[index]
	var alt := _canvas.alternate_deck_y(pad)
	if is_inf(alt):
		_status.text = "この位置では道は重なっていません"
		_refresh_pad_deck_ui()
		return
	_push_undo_snapshot()
	pad.deck_y = alt
	_canvas.queue_redraw()
	_refresh_pad_deck_ui()
	_status.text = "床ギミックを Y%.0f の道へ移しました" % pad.deck_y


func _refresh_pad_deck_ui() -> void:
	_refresh_pad_size_ui()
	if _pad_deck_btn == null:
		return
	var index := _canvas.selected_pad
	if _course == null or index < 0 or index >= _course.surface_pads.size():
		_pad_deck_btn.visible = false
		return
	var alt := _canvas.alternate_deck_y(_course.surface_pads[index])
	if is_inf(alt):
		_pad_deck_btn.visible = false
		return
	_pad_deck_btn.visible = true
	_pad_deck_btn.text = "Y %.0f の道へ移す" % alt


func _selected_surface_pad() -> CourseSurfacePad:
	if _course == null:
		return null
	var index := _canvas.selected_pad
	if index < 0 or index >= _course.surface_pads.size():
		return null
	return _course.surface_pads[index]


func _refresh_pad_size_ui() -> void:
	if _pad_spin_w == null or _pad_spin_d == null:
		return
	var pad := _selected_surface_pad()
	var shown := pad != null
	_pad_spin_w.get_parent().visible = shown
	_pad_spin_d.get_parent().visible = shown
	_pad_spin_w.editable = shown
	_pad_spin_d.editable = shown
	if pad == null:
		return
	_pad_size_sync = true
	_pad_spin_w.set_value_no_signal(pad.half_extents.x * 2.0)
	_pad_spin_d.set_value_no_signal(pad.half_extents.y * 2.0)
	_pad_size_sync = false


func _on_pad_size_changed(_v: float) -> void:
	if _pad_size_sync:
		return
	var pad := _selected_surface_pad()
	if pad == null:
		return
	_push_undo_snapshot()
	pad.half_extents = Vector2(float(_pad_spin_w.value) * 0.5, float(_pad_spin_d.value) * 0.5)
	_canvas.queue_redraw()
	_status.text = "横幅 %.1fm、奥行き %.1fm" % [_pad_spin_w.value, _pad_spin_d.value]


func _on_surface_pad_move_started() -> void:
	_push_undo_snapshot()


func _on_delete_surface_pad() -> void:
	if _course == null:
		return
	var index := _canvas.selected_pad
	if index < 0 or index >= _course.surface_pads.size():
		_status.text = "削除する床ギミックを選んでください"
		return
	_push_undo_snapshot()
	_course.surface_pads.remove_at(index)
	_canvas.surface_pads = _course.surface_pads
	_canvas.selected_pad = -1
	_canvas.queue_redraw()
	_refresh_pad_deck_ui()
	_status.text = "床ギミックを削除しました"


func _on_clear_all_points() -> void:
	_push_undo_snapshot()
	if _canvas.edit_branch < 0:
		_canvas.main_points = PackedVector3Array()
		_course.main_control_points = PackedVector3Array()
		_course.main_widths = PackedFloat32Array()
		_canvas.main_widths = PackedFloat32Array()
	else:
		var idx := _canvas.edit_branch
		_canvas.branch_points[idx] = PackedVector3Array()
		_canvas.branch_widths[idx] = PackedFloat32Array()
		if idx < _course.branches.size() and _course.branches[idx] != null:
			_course.branches[idx].control_points = PackedVector3Array()
			_course.branches[idx].widths = PackedFloat32Array()
	_selected = -1
	_refresh_point_fields()
	_canvas.queue_redraw()
	_status.text = "頂点をすべて削除しました"


func _on_default_width_changed(_v: float) -> void:
	if _course == null:
		return
	_push_undo_snapshot()
	_course.default_track_width = float(_default_width_spin.value)
	_canvas.default_track_width = _course.default_track_width
	_canvas.queue_redraw()


func _on_apply_default_width_all() -> void:
	if _course == null:
		return
	_push_undo_snapshot()
	var w := _default_width()
	if _canvas.edit_branch < 0:
		_course.main_widths.clear()
		for i in _canvas.main_points.size():
			_course.main_widths.append(w)
		_canvas.main_widths = _course.main_widths.duplicate()
	else:
		var b := _course.branches[_canvas.edit_branch]
		b.widths.clear()
		for i in _canvas.branch_points[_canvas.edit_branch].size():
			b.widths.append(w)
		_canvas.branch_widths[_canvas.edit_branch] = b.widths.duplicate()
	_refresh_point_fields()
	_canvas.queue_redraw()
	_status.text = "道幅 %.1fm を全頂点に適用" % w


func _on_show_width_toggled(on: bool) -> void:
	_canvas.show_road_width = on
	_canvas.queue_redraw()


func _sync_canvas_meta() -> void:
	_canvas.closed_loop = _course.closed_loop
	_canvas.lap_count = _course.lap_count
	_canvas.default_track_width = _default_width()
	_lap_spin.set_value_no_signal(_course.lap_count)
	_closed_check.set_pressed_no_signal(_course.closed_loop)
	_default_width_spin.set_value_no_signal(_default_width())
	_canvas.set_view_from_points(
		_canvas.main_points if not _canvas.main_points.is_empty() else _course.main_control_points
	)
	_canvas.queue_redraw()


func _on_save() -> void:
	if _current_path == "":
		_status.text = "保存先がありません"
		return
	var err := _save_course_to_disk(_current_path)
	if err == OK:
		var n := _course.main_control_points.size() if _course != null else 0
		_status.text = "保存しました: %s（頂点 %d）" % [_current_path, n]
	else:
		_status.text = "保存失敗 (%s)" % str(err)


func _on_save_silent() -> void:
	if _course == null or _current_path == "":
		return
	_save_course_to_disk(_current_path)


func _save_course_to_disk(path: String) -> Error:
	var snapshot := _build_course_snapshot()
	return ResourceSaver.save(snapshot, path)


func _on_new_course() -> void:
	var id := _new_course_id.text.strip_edges()
	if id == "" or not id.is_valid_identifier():
		_status.text = "英字のコースIDを入力してください"
		return
	var path := Catalog.course_resource_path(id)
	if ResourceLoader.exists(path):
		_status.text = "既に存在します: %s" % id
		_load_course(path)
		_refresh_course_picker()
		return
	var data := CourseData.new()
	data.course_id = id
	data.display_name = id
	data.lap_count = 3
	data.closed_loop = true
	data.samples_per_span = 8
	data.default_track_width = DEFAULT_TRACK_WIDTH
	data.main_control_points = PackedVector3Array(
		[
			Vector3(20, 0, -20),
			Vector3(40, 0, 0),
			Vector3(10, 0, 25),
			Vector3(-20, 0, 0),
		]
	)
	data.main_widths = PackedFloat32Array([32, 32, 32, 32])
	var err := ResourceSaver.save(data, path)
	if err != OK:
		_status.text = "新規作成失敗"
		return
	_new_course_id.text = ""
	_current_path = path
	_refresh_course_picker()
	_load_course(path)
	_status.text = "作成: %s" % path


func _on_back_to_title() -> void:
	_on_save_silent()
	get_tree().change_scene_to_file("res://ui/title.tscn")


func _on_test_race() -> void:
	if _current_path == "":
		_status.text = "保存先のないコースは試走できません"
		return
	_persist_test_session()
	var err := _save_course_to_disk(_current_path)
	if err != OK:
		_status.text = "保存に失敗したため試走を中止 (%s)" % str(err)
		return
	if _course != null and _course.course_id != "":
		GameState.selected_course_id = _course.course_id
	else:
		GameState.selected_course_id = "sample"
	GameState.selected_character_id = "fox"
	GameState.selected_machine_id = "boat"
	GameState.race_quit_scene = "res://ui/course_editor.tscn"
	get_tree().change_scene_to_file("res://race/race.tscn")