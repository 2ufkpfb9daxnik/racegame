extends Node

const CHARACTERS: Array[Dictionary] = [
	{"id": "acorn", "name": "ドングリ"},
	{"id": "armadillo", "name": "アルマジロ"},
	{"id": "biscuit", "name": "ビスケット"},
	{"id": "bucket", "name": "バケツ"},
	{"id": "cactus", "name": "サボテン"},
	{"id": "cube", "name": "キューブ"},
	{"id": "diver", "name": "ダイバー"},
	{"id": "egg", "name": "タマゴ"},
	{"id": "eraser", "name": "ケシゴム"},
	{"id": "fox", "name": "キツネ"},
	{"id": "golem", "name": "ゴーレム"},
	{"id": "jackal", "name": "ジャッカル"},
	{"id": "jiangshi", "name": "キョンシー"},
	{"id": "knight", "name": "ナイト"},
	{"id": "moon", "name": "ツキ"},
	{"id": "nekomimi", "name": "ネコミミ"},
	{"id": "origami", "name": "オリガミ"},
	{"id": "owl", "name": "フクロウ"},
	{"id": "parrot", "name": "オウム"},
	{"id": "penguin", "name": "ペンギン"},
	{"id": "postal", "name": "ユウビン"},
	{"id": "robot", "name": "ロボット"},
	{"id": "skeleton", "name": "ガイコツ"},
	{"id": "spacesuit", "name": "ウチュウフク"},
	{"id": "television", "name": "テレビ"},
	{"id": "teruteru", "name": "テルテル"},
	{"id": "triceratops", "name": "トリケラトプス"},
	{"id": "witch", "name": "ウィッチ"},
	{"id": "wolf", "name": "オオカミ"},
	{"id": "yeti", "name": "イェティ"},
]

const MACHINES: Array[Dictionary] = [
	{"id": "balloon", "name": "バルーン", "selectable": false},
	{"id": "bee", "name": "ミツバチ", "selectable": false},
	{"id": "beetle", "name": "ビートル", "selectable": false},
	{"id": "boat", "name": "ボート", "selectable": true},
	{"id": "buggy", "name": "バギー", "selectable": false},
	{"id": "clockwork", "name": "トケイジカケ", "selectable": false},
	{"id": "cookie", "name": "クッキー", "selectable": false},
	{"id": "helicopter", "name": "ヘリコプター", "selectable": false},
	{"id": "hovercraft", "name": "ホバークラフト", "selectable": false},
	{"id": "kart", "name": "カート", "selectable": false},
	{"id": "ladybug", "name": "テントウムシ", "selectable": false},
	{"id": "manta", "name": "エイ", "selectable": false},
	{"id": "origami", "name": "オリガミ", "selectable": false},
	{"id": "pirate", "name": "カイゾク", "selectable": false},
	{"id": "primitive", "name": "プリミティブ", "selectable": false},
	{"id": "propeller", "name": "プロペラ", "selectable": false},
	{"id": "sf", "name": "キンミライ", "selectable": false},
	{"id": "shark", "name": "サメ", "selectable": false},
	{"id": "sl", "name": "キシャ", "selectable": false},
	{"id": "swordfish", "name": "カジキ", "selectable": false},
	{"id": "tram", "name": "トラム", "selectable": false},
	{"id": "truck", "name": "トラック", "selectable": false},
	{"id": "watercraft", "name": "ミズ", "selectable": false},
	{"id": "whale", "name": "クジラ", "selectable": false},
]

const COURSES: Array[Dictionary] = [
	{"id": "sample", "name": "サンプルコース", "selectable": true},
]


func find_character(id: String) -> Dictionary:
	for item in CHARACTERS:
		if item.id == id:
			return item
	return CHARACTERS[0]


func find_machine(id: String) -> Dictionary:
	for item in MACHINES:
		if item.id == id:
			return item
	return MACHINES[3]


func find_course(id: String) -> Dictionary:
	for item in COURSES:
		if item.id == id:
			return item
	return COURSES[0]


func character_image_path(id: String) -> String:
	return _first_image("res://characters/%s" % id)


func machine_image_path(id: String) -> String:
	return _first_image("res://machines/%s" % id)


func character_scene_path(id: String) -> String:
	return "res://characters/%s/%s.glb" % [id, id]


func machine_scene_path(id: String) -> String:
	return "res://machines/%s/%s.glb" % [id, id]


func _first_image(dir_path: String) -> String:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return ""
	var names: Array[String] = []
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			var lower := file_name.to_lower()
			if lower.begins_with("image") and (lower.ends_with(".png") or lower.ends_with(".jpg") or lower.ends_with(".jpeg") or lower.ends_with(".webp")):
				names.append(file_name)
		file_name = dir.get_next()
	dir.list_dir_end()
	names.sort()
	if names.is_empty():
		return ""
	return "%s/%s" % [dir_path, names[0]]
