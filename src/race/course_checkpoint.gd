class_name CourseCheckpoint
extends CourseMarker

## 周回で待つ番号。同じ番号の線は、どれか1本を横切ればその番号を通過したことになる。
@export var order: int = 1
## 線の片側の長さ（m）。線は進行方向と直角。
@export var half_width: float = 8.0
