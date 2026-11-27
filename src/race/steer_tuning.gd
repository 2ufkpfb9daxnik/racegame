class_name SteerTuning
extends RefCounted

## 画面中心からの距離で曲がり量が決まる円の半径（大きいほど円・遊びが広い）
const LIMIT_SCALE := 0.56
const MAX := 1.0
## 1より小さいほど、円の内側でも早めに曲がり始める（0.5=平方根カーブ）
const RESPONSE_POWER := 0.5


static func viewport_center(viewport: Viewport) -> Vector2:
	var rect := viewport.get_visible_rect()
	return rect.position + rect.size * 0.5


static func limit_radius(rect: Rect2) -> float:
	return minf(rect.size.x, rect.size.y) * 0.5 * LIMIT_SCALE


## 円の外は上限、円の内は中心からの距離に比例。左右はマウスの X で決める。
static func steer_from_viewport(viewport: Viewport) -> float:
	if viewport == null:
		return 0.0
	var rect := viewport.get_visible_rect()
	if rect.size.x <= 1.0:
		return 0.0
	var center := viewport_center(viewport)
	var mouse := viewport.get_mouse_position()
	var offset := mouse - center
	var limit := limit_radius(rect)
	if limit < 8.0:
		return 0.0
	if absf(offset.x) < 1.0:
		return 0.0
	var dist := offset.length()
	var t := clampf(dist / limit, 0.0, 1.0)
	if RESPONSE_POWER > 0.001:
		t = pow(t, RESPONSE_POWER)
	var mag := t * MAX
	var sign := signf(center.x - mouse.x)
	return sign * mag


static func steer_line_end(viewport: Viewport, hud_center: Vector2) -> Variant:
	if viewport == null:
		return null
	var rect := viewport.get_visible_rect()
	var limit := limit_radius(rect)
	var mouse := viewport.get_mouse_position()
	var dir := mouse - hud_center
	if dir.length_squared() < 4.0:
		return null
	if dir.length() <= limit:
		return mouse
	return hud_center + dir.normalized() * limit
