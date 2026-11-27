class_name CourseBranchData
extends Resource

## ショートカットなど本線外の枝。表示・当たり用（周回判定は本線基準）。
@export var control_points: PackedVector3Array = PackedVector3Array()
@export var widths: PackedFloat32Array = PackedFloat32Array()
@export var is_shortcut: bool = true