class_name CourseSurfacePad
extends CourseMarker

## 0 = 加速床, 1 = ジャンプ台
@export var kind: int = 0
## ローカル X（横）と Z（進行方向）の半径（m）
@export var half_extents: Vector2 = Vector2(4, 4)


func contains_xz(world: Vector2, margin: float = 0.0) -> bool:
	return covers_xz(center, angle, half_extents, world, margin)
