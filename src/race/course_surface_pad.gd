class_name CourseSurfacePad
extends Resource

## 0 = 加速床, 1 = ジャンプ台
@export var kind: int = 0
@export var center: Vector2 = Vector2.ZERO
## ローカル X（横）と Z（進行方向）の半径（m）
@export var half_extents: Vector2 = Vector2(4, 4)
## 進行方向の角度。0 は +Z。
@export var angle: float = 0.0
## この床を載せる路面の高さ。INF は未指定で、重なった道のうち一番上に付く。
@export var deck_y: float = INF


func forward() -> Vector2:
	return Vector2(sin(angle), cos(angle))


func right() -> Vector2:
	var fwd := forward()
	return Vector2(fwd.y, -fwd.x)


func contains_xz(world: Vector2, margin: float = 0.0) -> bool:
	var delta := world - center
	return (
		absf(delta.dot(right())) <= half_extents.x + margin
		and absf(delta.dot(forward())) <= half_extents.y + margin
	)


func world_on_plane(local: Vector2) -> Vector2:
	return center + right() * local.x + forward() * local.y
