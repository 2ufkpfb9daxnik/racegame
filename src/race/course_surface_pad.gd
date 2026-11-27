class_name CourseSurfacePad
extends Resource

## 0 = 加速床, 1 = ジャンプ台
@export var kind: int = 0
@export var center: Vector2 = Vector2.ZERO
## XZ それぞれの半径（m）
@export var half_extents: Vector2 = Vector2(4, 4)
