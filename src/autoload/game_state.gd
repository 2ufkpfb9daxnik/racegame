extends Node

var selected_character_id: String = "fox"
var selected_machine_id: String = "boat"
var selected_course_id: String = "sample"
var debug_show_collision: bool = false
## レース中「やめる」で戻るシーン。空ならタイトルへ。
var race_quit_scene: String = ""
## 試走からエディタへ戻る直後に true（タイトルから入ったときは false）
var editor_restore_from_test: bool = false
## 試走していたコースの res:// パス
var editor_restore_course_path: String = ""
## 試走直前のコース（型は CourseData だが Autoload 読み込み順のため Resource で保持）
var editor_course_backup: Resource = null

func reset_selections() -> void:
	selected_character_id = "fox"
	selected_machine_id = "boat"
	selected_course_id = "sample"


func clear_editor_test_session() -> void:
	editor_restore_from_test = false
	editor_restore_course_path = ""
	editor_course_backup = null