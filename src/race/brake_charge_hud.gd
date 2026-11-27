extends Control

var _bar: ProgressBar
var _pct: Label
var _release: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)
	var title := Label.new()
	title.text = "チャージ"
	title.add_theme_font_size_override("font_size", 16)
	col.add_child(title)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(168, 18)
	_bar.max_value = 100.0
	_bar.value = 0.0
	_bar.show_percentage = false
	col.add_child(_bar)
	_pct = Label.new()
	_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pct.add_theme_font_size_override("font_size", 22)
	col.add_child(_pct)
	_release = Label.new()
	_release.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_release.add_theme_font_size_override("font_size", 15)
	_release.modulate = Color(0.85, 0.9, 0.95)
	col.add_child(_release)
	set_idle()


func set_idle() -> void:
	_bar.value = 0.0
	_pct.text = "— %"
	_release.text = "解放 0 km/h"
	_bar.modulate = Color(0.75, 0.78, 0.82)


func set_charge(ratio: float, release_kmh: float) -> void:
	var pct := clampf(ratio, 0.0, 1.0) * 100.0
	_bar.value = pct
	_pct.text = "%d %%" % int(round(pct))
	_release.text = "解放 %d km/h" % int(round(release_kmh))
	_bar.modulate = Color(0.45, 0.78, 1.0).lerp(Color(1.0, 0.82, 0.22), ratio)