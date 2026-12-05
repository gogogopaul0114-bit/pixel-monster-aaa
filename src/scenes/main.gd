extends Node2D
## Phase 1.5 JSON 資料載入與驗證器（DataManager）驗收測試場景
## 驗證項目：
## 1. 遊戲啟動自動載入 type_chart / skills / items / monsters / shops 並建立快取索引
## 2. 支援跨表即時查詢（星靈→技能名、商店→依旗標解鎖商品數、屬性倍率）
## 3. 修改 JSON 刻意刪掉欄位後，按 [F6] 熱重載可立刻在畫面與除錯器看到明確錯誤提示

const TILE_SIZE := 16
const MAP_TILES_W := 60
const MAP_TILES_H := 34
const WALK_SPEED := 72.0
const RUN_SPEED := 120.0

var _test_player: Sprite2D
var _player_exact_pos := Vector2(240.0, 135.0)
var _monster_ids: Array[String] = []
var _inspect_idx: int = 0
var _hud_label: Label
var _error_panel: ColorRect
var _error_label: Label
var _preview_line: String = ""


func _ready() -> void:
	_create_test_player()
	_create_debug_hud()

	var map_rect := Rect2i(0, 0, MAP_TILES_W * TILE_SIZE, MAP_TILES_H * TILE_SIZE)
	CameraManager.set_bounds(map_rect)
	CameraManager.set_target(_test_player, true)

	DataManager.data_reloaded.connect(_on_data_reloaded)
	EventBus.world_flag_changed.connect(_on_world_flag_changed)

	GameState.reset_new_game()
	_refresh_monster_list()
	_inspect_current_monster()
	_update_hud()


func _draw() -> void:
	var c_light := Color("#3a4b5c")
	var c_dark := Color("#2c3a47")
	var c_border := Color("#e85d4a")
	for y in MAP_TILES_H:
		for x in MAP_TILES_W:
			var col := c_light if (x + y) % 2 == 0 else c_dark
			draw_rect(Rect2(x * TILE_SIZE, y * TILE_SIZE, TILE_SIZE, TILE_SIZE), col)
	draw_rect(Rect2(0, 0, MAP_TILES_W * TILE_SIZE, MAP_TILES_H * TILE_SIZE), c_border, false, 2.0)


func _create_test_player() -> void:
	var img := Image.create_empty(16, 24, false, Image.FORMAT_RGBA8)
	var outline := Color("#1e1b2e")
	var cloak := Color("#4eba6f")
	var skin := Color("#f5d0a9")
	var highlight := Color("#fff2a6")
	for y in 24:
		for x in 16:
			if x == 0 or x == 15 or y == 0 or y == 23:
				img.set_pixel(x, y, outline)
			elif y >= 3 and y <= 9 and x >= 4 and x <= 11:
				img.set_pixel(x, y, skin)
			elif y == 1 and x >= 1 and x <= 7:
				img.set_pixel(x, y, highlight)
			else:
				img.set_pixel(x, y, cloak)

	_test_player = Sprite2D.new()
	_test_player.name = "TestPlayer"
	_test_player.texture = ImageTexture.create_from_image(img)
	_test_player.global_position = _player_exact_pos.round()
	add_child(_test_player)


func _create_debug_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.09, 0.16, 0.88)
	bg.position = Vector2(6, 6)
	bg.size = Vector2(468, 76)
	canvas.add_child(bg)

	_hud_label = Label.new()
	_hud_label.position = Vector2(10, 8)
	_hud_label.add_theme_font_size_override("font_size", 8)
	canvas.add_child(_hud_label)

	_error_panel = ColorRect.new()
	_error_panel.color = Color(0.48, 0.10, 0.12, 0.94)
	_error_panel.position = Vector2(6, 178)
	_error_panel.size = Vector2(468, 86)
	_error_panel.visible = false
	canvas.add_child(_error_panel)

	_error_label = Label.new()
	_error_label.position = Vector2(10, 182)
	_error_label.size = Vector2(460, 78)
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.add_theme_font_size_override("font_size", 8)
	canvas.add_child(_error_label)


func _physics_process(delta: float) -> void:
	var move_dir := InputManager.get_move_vector()
	if move_dir != Vector2.ZERO:
		var speed := RUN_SPEED if InputManager.is_running() else WALK_SPEED
		_player_exact_pos += move_dir * speed * delta
		_player_exact_pos.x = clampf(_player_exact_pos.x, 8.0, MAP_TILES_W * TILE_SIZE - 8.0)
		_player_exact_pos.y = clampf(_player_exact_pos.y, 12.0, MAP_TILES_H * TILE_SIZE - 12.0)
		_test_player.global_position = _player_exact_pos.round()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	match code:
		KEY_1:
			if not _monster_ids.is_empty():
				_inspect_idx = (_inspect_idx + 1) % _monster_ids.size()
				_inspect_current_monster()
				_update_hud()
		KEY_2:
			var mult: float = DataManager.get_type_multiplier("water", "rock")
			var boss: Dictionary = DataManager.get_monster("mon_012_auris_golem")
			var boss_name: String = str(boss.get("name_zh", "未知"))
			_preview_line = "查表實測: [水] 攻擊 [%s(岩)] 倍率 = %.1fx | 岩打火 = %.1fx" % [
				boss_name, mult, DataManager.get_type_multiplier("rock", "fire")
			]
			_update_hud()
		KEY_3:
			GameState.set_flag("flag_shop_tier2", not GameState.has_flag("flag_shop_tier2"))
		KEY_4:
			GameState.set_flag("flag_shop_tier3", not GameState.has_flag("flag_shop_tier3"))
		KEY_F6:
			DataManager.reload_all_data()


func _on_data_reloaded(_ok: bool, _err_count: int) -> void:
	_refresh_monster_list()
	_inspect_current_monster()
	_update_hud()


func _on_world_flag_changed(_flag_id: String, _val: Variant) -> void:
	var unlocked: Array[String] = DataManager.get_unlocked_shop_item_ids("shop_dawnleaf_general", GameState.world_flags)
	var sample_names: PackedStringArray = []
	for i in mini(3, unlocked.size()):
		var item_data: Dictionary = DataManager.get_item(unlocked[unlocked.size() - 1 - i])
		sample_names.append("%s(%dG)" % [str(item_data.get("name_zh", "?")), int(item_data.get("buy_price", 0))])
	_preview_line = "晨露雜貨舖已解鎖 %d 件商品 | 最新上架: %s" % [unlocked.size(), "、".join(sample_names)]
	_update_hud()


func _refresh_monster_list() -> void:
	_monster_ids.clear()
	for k in DataManager.monsters.keys():
		_monster_ids.append(str(k))
	_monster_ids.sort()
	_inspect_idx = 0


func _inspect_current_monster() -> void:
	if _monster_ids.is_empty():
		_preview_line = "目前無星靈資料可檢視"
		return
	var mid: String = _monster_ids[_inspect_idx]
	var mon: Dictionary = DataManager.get_monster(mid)
	var m_type: String = DataManager.get_type_name_zh(str(mon.get("type", "")))
	var stats: Dictionary = mon.get("base_stats", {})
	var skill_names: PackedStringArray = []
	var learnset: Variant = mon.get("learnset", [])
	if learnset is Array:
		for entry in learnset:
			if entry is Dictionary:
				var sk: Dictionary = DataManager.get_skill(str(entry.get("skill_id", "")))
				skill_names.append(str(sk.get("name_zh", "未知技能")))
	_preview_line = "#%02d %s(%s) HP:%d SPD:%d | 技能: %s" % [
		int(mon.get("dex_number", 0)),
		str(mon.get("name_zh", "?")),
		m_type,
		int(stats.get("hp", 0)),
		int(stats.get("spd", 0)),
		" / ".join(skill_names),
	]


func _update_hud() -> void:
	if not is_instance_valid(_hud_label):
		return
	var status_str := "PASS（全部驗證通過）" if DataManager.is_valid() else "FAIL（偵測到 %d 項錯誤！）" % DataManager.validation_errors.size()
	var unlocked: Array[String] = DataManager.get_unlocked_shop_item_ids("shop_dawnleaf_general", GameState.world_flags)
	_hud_label.text = (
		"Phase 1.5 DataManager 驗收 | 驗證狀態: %s\n" % status_str
		+ "快取數 >> 屬性:%d | 技能:%d | 道具:%d | 星靈:%d | 商店:%d (目前解鎖:%d件)\n" % [
			DataManager.type_info.size(),
			DataManager.skills.size(),
			DataManager.items.size(),
			DataManager.monsters.size(),
			DataManager.shops.size(),
			unlocked.size(),
		]
		+ "查表預覽 >> %s\n" % _preview_line
		+ "測試鍵: [1]巡覽12星靈 [2]測屬性倍率 [3]解鎖二階商店 [4]解鎖三階商店 [F6]熱重載JSON"
	)

	if DataManager.validation_errors.is_empty():
		_error_panel.visible = false
	else:
		_error_panel.visible = true
		var lines: PackedStringArray = ["[JSON 驗證錯誤清單（同步印出於 Godot 輸出/除錯器）]"]
		for i in mini(4, DataManager.validation_errors.size()):
			lines.append("%d. %s" % [i + 1, DataManager.validation_errors[i]])
		_error_label.text = "\n".join(lines)
