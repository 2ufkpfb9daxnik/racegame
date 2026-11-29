class_name CourseMarker
extends Resource

## キャンバスに置いて、移動と角度変更ができる床上の印。
@export var center: Vector2 = Vector2.ZERO
## 進行方向。0 は +Z。
@export var angle: float = 0.0
## 載せる路面の高さ。INF は未指定。
@export var deck_y: float = INF


static func forward_of(facing: float) -> Vector2:
	return Vector2(sin(facing), cos(facing))


static func right_of(facing: float) -> Vector2:
	var fwd := forward_of(facing)
	return Vector2(fwd.y, -fwd.x)


static func covers_xz(origin: Vector2, facing: float, half: Vector2, world: Vector2, margin: float = 0.0) -> bool:
	var delta := world - origin
	return (
		absf(delta.dot(right_of(facing))) <= half.x + margin
		and absf(delta.dot(forward_of(facing))) <= half.y + margin
	)


func forward() -> Vector2:
	return forward_of(angle)


func right() -> Vector2:
	return right_of(angle)


func side() -> Vector2:
	return right()


func world_on_plane(local: Vector2) -> Vector2:
	return center + right() * local.x + forward() * local.y


func aim_toward(world: Vector2) -> void:
	var to := world - center
	if to.length_squared() > 0.05:
		angle = atan2(to.x, to.y)


func move_by(world: Vector2, grab: Vector2) -> void:
	center = world - grab


func duplicate_marker() -> CourseMarker:
	return duplicate(true) as CourseMarker
