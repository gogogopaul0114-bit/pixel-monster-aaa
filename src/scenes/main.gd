extends Node2D
## Phase 1.4 事件匯流排（EventBus）與全局狀態（GameState）低耦合驗收測試場景
## 架構驗證重點：
## 1. Main（模擬遊戲邏輯端）與 DecoupledHudObserver（模擬 UI 端）彼此零引用！
## 2. Main 只修改 GameState 或發送 EventBus 訊號；HUD 僅透過監聽 EventBus 自動刷新。
## 3. 保留 Phase 1.2 像素完美攝影機與 Phase 1.3 InputManager 動作移動。

const TILE_SIZE := 16
const MAP_TILES_W := 60
const MAP_TILES_H := 34
const WALK_SPEED := 72.0
const RUN_SPEED := 120.0

var _test_player: Sprite2D
var _player_exact_pos := Vector2(240.0, 135.0)
var _capture_counter: int = 0


func _ready() -> void:
	_create_test_player()

	# 掛載完全獨立的 UI 觀察者節點（Main 不保留它的引用，徹底驗證低耦合！）
	add_child(DecoupledHudObserver.new())

	# 讓攝影機震動也可透過 EventBus 遠端觸發
	EventBus.camera_shake_requested.connect(CameraManager.shake)

	var map_rect := Rect2i(0, 0, MAP_TILES_W * TILE_SIZE, MAP_TILES_H * TILE_SIZE)
	CameraManager.set_bounds(map_rect)
	CameraManager.set_target(_test_player, true)

	# 初始化一筆測試用新遊戲狀態，發放 1 隻初始夥伴方便立即測試防軟鎖
	GameState.reset_new_game()
	GameState.add_monster({
		"uid": "mon_starter_001",
		"species_id": "mon_001_emberfox",
		"nickname": "燼尾狐",
		"level": 5,
		"hp": 41,
		"max_hp": 41,
		"mp": 20,
		"max_mp": 20,
		"status": "",
	})
	EventBus.toast_requested.emit("Phase 1.4 測試台就緒！請依序按鍵盤上方 [1]~[6] 驗收", "info")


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


func _physics_process(delta: float) -> void:
	var move_dir := InputManager.get_move_vector()
	if move_dir != Vector2.ZERO:
		var speed := RUN_SPEED if InputManager.is_running() else WALK_SPEED
		_player_exact_pos += move_dir * speed * delta
		_player_exact_pos.x = clampf(_player_exact_pos.x, 8.0, MAP_TILES_W * TILE_SIZE - 8.0)
		_player_exact_pos.y = clampf(_player_exact_pos.y, 12.0, MAP_TILES_H * TILE_SIZE - 12.0)
		_test_player.global_position = _player_exact_pos.round()
		GameState.player_position = _test_player.global_position

	if InputManager.is_action_just_pressed(InputManager.ACTION_CONFIRM):
		EventBus.camera_shake_requested.emit(3.5, 0.18)
		EventBus.toast_requested.emit("透過 EventBus 遠端觸發了鏡頭震動！", "info")


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return

	var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	match code:
		KEY_1:
			# 測試 1：金幣增加 + 背包 99 上限溢出保護（連按 4 次就會撞到 99 上限！）
			GameState.add_gold(150)
			if GameState.add_item("item_potion", 30):
				EventBus.toast_requested.emit("獲得 150 G 與 回復藥 x30（目前 %d/99）" % GameState.get_item_count("item_potion"), "info")
		KEY_2:
			# 測試 2：收服夥伴（連按 6 次，第 7 隻起自動送往夥伴倉庫 Box）
			_capture_counter += 1
			var species_pool := ["mon_004_mossbug", "mon_005_breezowl", "mon_006_sparkmoth", "mon_007_puddlefrog"]
			var sp: String = species_pool[_capture_counter % species_pool.size()]
			var dest := GameState.add_monster({
				"uid": "mon_wild_%03d" % _capture_counter,
				"species_id": sp,
				"nickname": "野生星靈#%d" % _capture_counter,
				"level": 4,
				"hp": 36,
				"max_hp": 36,
				"mp": 15,
				"max_mp": 15,
				"status": "",
			})
			if dest == "party":
				EventBus.toast_requested.emit("收服成功！加入隨身隊伍（目前 %d/6）" % GameState.party.size(), "info")
		KEY_3:
			# 測試 3：防軟鎖測試（嘗試將隊伍最後一格移入倉庫；僅剩 1 隻存活時必被攔截！）
			if GameState.move_party_to_box(GameState.party.size() - 1):
				EventBus.toast_requested.emit("已將隊伍末位夥伴安全移入倉庫！", "info")
		KEY_4:
			# 測試 4：切換世界旗標（模擬解鎖二階商店）
			var next_val := not GameState.has_flag("flag_shop_tier2")
			GameState.set_flag("flag_shop_tier2", next_val)
			EventBus.toast_requested.emit("世界旗標 flag_shop_tier2 = %s" % str(next_val), "info")
		KEY_5:
			# 測試 5：模擬全滅懲罰（持有 >=100G 扣 10%，<100G 免扣）
			GameState.apply_wipeout_penalty()
		KEY_6:
			# 測試 6：驗證單一 JSON 序列化 -> 清空 -> 反序列化 100% 還原
			var snapshot := GameState.to_save_dict()
			var json_text := JSON.stringify(snapshot, "  ")
			print("\n===== [Phase 1.4 存檔 JSON 快照] =====\n", json_text)
			var parsed: Variant = JSON.parse_string(json_text)
			GameState.reset_new_game()
			if parsed is Dictionary and GameState.from_save_dict(parsed):
				EventBus.toast_requested.emit("JSON 序列化→清空→還原成功！（詳見 Godot 輸出面板）", "info")
			else:
				EventBus.toast_requested.emit("JSON 還原失敗，請檢查輸出面板！", "warning")


# ==============================================================================
# 獨立 UI 觀察者類別（完全不知道 Main 存在，100% 透過 EventBus 訊號自動驅動）
# ==============================================================================
class DecoupledHudObserver extends CanvasLayer:
	var _status_label: Label
	var _toast_bg: ColorRect
	var _toast_label: Label
	var _toast_timer: float = 0.0
	var _event_count: int = 0

	func _ready() -> void:
		var bg := ColorRect.new()
		bg.color = Color(0.06, 0.09, 0.16, 0.86)
		bg.position = Vector2(6, 6)
		bg.size = Vector2(468, 72)
		add_child(bg)

		_status_label = Label.new()
		_status_label.position = Vector2(10, 8)
		_status_label.add_theme_font_size_override("font_size", 8)
		add_child(_status_label)

		_toast_bg = ColorRect.new()
		_toast_bg.color = Color(0.11, 0.30, 0.24, 0.92)
		_toast_bg.position = Vector2(6, 240)
		_toast_bg.size = Vector2(468, 22)
		_toast_bg.visible = false
		add_child(_toast_bg)

		_toast_label = Label.new()
		_toast_label.position = Vector2(12, 245)
		_toast_label.add_theme_font_size_override("font_size", 8)
		add_child(_toast_label)

		# 僅訂閱 EventBus 訊號（完全低耦合）
		EventBus.gold_changed.connect(_on_any_state_event)
		EventBus.inventory_changed.connect(_on_any_state_event)
		EventBus.party_changed.connect(_on_any_state_event)
		EventBus.storage_box_changed.connect(_on_any_state_event)
		EventBus.world_flag_changed.connect(_on_any_state_event)
		EventBus.dex_updated.connect(_on_any_state_event)
		EventBus.game_state_reset.connect(_on_any_state_event)
		EventBus.game_state_loaded.connect(_on_any_state_event)
		EventBus.toast_requested.connect(_on_toast_requested)
		_refresh_text()

	func _process(delta: float) -> void:
		# 僅更新時間顯示與 Toast 淡出計時
		_refresh_text()
		if _toast_timer > 0.0:
			_toast_timer -= delta
			if _toast_timer <= 0.0:
				_toast_bg.visible = false
				_toast_label.text = ""

	func _on_any_state_event(_a = null, _b = null, _c = null) -> void:
		_event_count += 1
		_refresh_text()

	func _on_toast_requested(message: String, category: String) -> void:
		_toast_bg.color = Color(0.55, 0.16, 0.16, 0.94) if category == "warning" else Color(0.10, 0.33, 0.26, 0.94)
		_toast_bg.visible = true
		_toast_label.text = ">> %s" % message
		_toast_timer = 3.2

	func _refresh_text() -> void:
		if not is_instance_valid(_status_label):
			return
		var tier2_str := "已解鎖" if GameState.has_flag("flag_shop_tier2") else "未解鎖"
		_status_label.text = (
			"Phase 1.4 EventBus & GameState 驗收 | 時數: %s | 收到廣播: %d 次\n" % [GameState.get_formatted_play_time(), _event_count]
			+ "金幣: %d G | 回復藥: %d/99 | 隊伍: %d/6 (存活:%d) | 倉庫: %d/300 | 圖鑑: %d\n" % [
				GameState.gold,
				GameState.get_item_count("item_potion"),
				GameState.party.size(),
				GameState.get_alive_party_count(),
				GameState.storage_box.size(),
				GameState.get_dex_caught_count(),
			]
			+ "旗標 flag_shop_tier2: [%s]\n" % tier2_str
			+ "測試鍵: [1]加錢+藥(測99上限) [2]抓寵(測滿6進倉) [3]移倉(測防軟鎖) [4]旗標 [5]全滅 [6]JSON還原"
		)
