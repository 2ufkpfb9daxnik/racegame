class_name CourseCheckpoint
extends Resource

## 周回で待つ番号。同じ番号の線は、どれか1本を横切ればその番号を通過したことになる。
@export var order: int = 1
@export var center: Vector2 = Vector2.ZERO
## 線の片側の長さ（m）。線は進行方向と直角。
@export var half_width: float = 8.0
## 進行方向。0 は +Z。この向きに横切ったときだけ数える。
@export var angle: float = 0.0
## 見た目を置く高さ。通過判定には使わない。上下に別の道が無い場所に置く。
@export var deck_y: float = 0.0


func forward() -> Vector2:
	return Vector2(sin(angle), cos(angle))


func side() -> Vector2:
	var fwd := forward()
	return Vector2(fwd.y, -fwd.x)
