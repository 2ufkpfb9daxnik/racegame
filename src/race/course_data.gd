class_name CourseData
extends Resource

@export var course_id: String = ""
@export var display_name: String = ""
@export var lap_count: int = 3
@export var closed_loop: bool = true
@export var samples_per_span: int = 8
## 頂点に幅が無いときの道の横幅
@export var default_track_width: float = 32.0
@export var main_control_points: PackedVector3Array = PackedVector3Array()
@export var main_widths: PackedFloat32Array = PackedFloat32Array()
## 主経路の制御点インデックス。この頂点から次の頂点までをジャンプ（床すきま＋ランプ）。
@export var jump_after_control_indices: PackedInt32Array = PackedInt32Array()
## 制御点インデックス。次の頂点までの区間を加速床にする。
@export var boost_after_control_indices: PackedInt32Array = PackedInt32Array()
## 床の上に自由配置する加速床・ジャンプ台
@export var surface_pads: Array[CourseSurfacePad] = []
## 順方向に、番号の小さい順で横切る。同じ番号は複数置ける。ループでは、全部通過したあとのゴール線で周回が増える。
@export var checkpoints: Array[CourseCheckpoint] = []
@export var branches: Array[CourseBranchData] = []