class_name CourseBranchData
extends Resource

## 本線以外の道。周回は本線と枝で共通の判定線を使う。
@export var control_points: PackedVector3Array = PackedVector3Array()
@export var widths: PackedFloat32Array = PackedFloat32Array()