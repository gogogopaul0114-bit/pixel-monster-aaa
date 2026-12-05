extends Node2D
## Phase 1.3 全局輸入管理器（InputManager）驗收測試場景
## 驗證項目：
## 1. 全移動與介面回饋 100% 透過 InputManager 動作名稱呼叫（零硬編碼 KEY_*）
## 2. 支援鍵盤（含中文輸入法狀態）與手把無縫切換
## 3. 按 [F2] 測試即時改鍵並自動存檔；按 [F3] 一鍵還原預設按鍵

const TILE_SIZE := 16
const MAP_TILES_W := 60
const MAP_TILES_H := 34
const WALK_SPEED := 72.0
const RUN_SPEED := 120.0

var _test_player: Sprite2D
var _player_exact_pos := Vector2(240.0, 135.0)
var _hud_label: Label
var _last_action_log: String = "尚未觸發動作"


func _ready() -> void:
	_create_test_player()
	_create_debug_hud()

	var map_rect := Rect2i(0, 0, MAP_TILES_W * TILE_SIZE, MAP_TILES_H * TILE_SIZE)
	CameraManager.set_bounds(map_rect)
	CameraManager.set_target(_test_player, true)
	CameraManager.display_settings_changed.connect(_on_display_changed)

	# 訂閱 InputManager 狀態變化訊號
	InputManager.input_device_changed.connect(_on_input_device_changed)
	InputManager.bindings_changed.connect(_on_bindings_changed)
	InputManager.rebind_started.connect(_on_rebind_started)
	InputManager.rebind_completed.connect(_on_rebind_completed)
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
	bg.color = Color(0.06, 0.09, 0.16, 0.84)
	bg.position = Vector2(6, 6)
	bg.size = Vector2(468, 76)
	canvas.add_child(bg)

	_hud_label = Label.new()
	_hud_label.position = Vector2(10, 8)
	_hud_label.add_theme_font_size_override("font_size", 8)
	canvas.add_child(_hud_label)


func _physics_process(delta: float) -> void:
	# 1. 透過動作向量驅動 8 向移動與跑步（支援鍵盤與手把搖桿）
	var move_dir := InputManager.get_move_vector()
	if move_dir != Vector2.ZERO:
		var speed := RUN_SPEED if InputManager.is_running() else WALK_SPEED
		_player_exact_pos += move_dir * speed * delta
		_player_exact_pos.x = clampf(_player_exact_pos.x, 8.0, MAP_TILES_W * TILE_SIZE - 8.0)
		_player_exact_pos.y = clampf(_player_exact_pos.y, 12.0, MAP_TILES_H * TILE_SIZE - 12.0)
		_test_player.global_position = _player_exact_pos.round()

	# 2. 介面與互動動作測試（全部使用動作名稱常數）
	if InputManager.is_action_just_pressed(InputManager.ACTION_CONFIRM):
		_last_action_log = "觸發 [confirm] 確認/互動！（附帶螢幕微震）"
		CameraManager.shake(3.5, 0.18)
	elif InputManager.is_action_just_pressed(InputManager.ACTION_CANCEL):
		_last_action_log = "觸發 [cancel] 取消/返回！"
	elif InputManager.is_action_just_pressed(InputManager.ACTION_INVENTORY):
		_last_action_log = "觸發 [inventory] 開啟背包介面！"
	elif InputManager.is_action_just_pressed(InputManager.ACTION_MENU):
		_last_action_log = "觸發 [menu] 開啟主選單！"
	elif InputManager.is_action_just_pressed(InputManager.ACTION_TAB_PREV):
		_last_action_log = "觸發 [tab_prev] 切換至上一頁籤！"
	elif InputManager.is_action_just_pressed(InputManager.ACTION_TAB_NEXT):
		_last_action_log = "觸發 [tab_next] 切換至下一頁籤！"

	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	# 僅限開發測試熱鍵：F2 現場改綁 confirm 鍵、F3 還原全部預設按鍵
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F2 and not InputManager.is_listening_rebind():
			InputManager.start_rebind(InputManager.ACTION_CONFIRM)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F3 and not InputManager.is_listening_rebind():
			InputManager.reset_to_defaults()
			_last_action_log = "已還原全部動作為出廠預設按鍵！"
			get_viewport().set_input_as_handled()


func _on_display_changed(_fs: bool, _scale: int, _int_scale: bool) -> void:
	_update_hud()


func _on_input_device_changed(dev: InputManager.DeviceType) -> void:
	_last_action_log = "偵測裝置切換為：%s" % ("手把 Gamepad" if dev == InputManager.DeviceType.GAMEPAD else "鍵盤 Keyboard")
	_update_hud()


func _on_bindings_changed(_action: StringName) -> void:
	_update_hud()


func _on_rebind_started(action: StringName) -> void:
	_last_action_log = ">>> 請按下任意鍵以改綁 [%s]（按 F4 取消）<<<" % String(action)
	_update_hud()


func _on_rebind_completed(action: StringName, success: bool, label: String) -> void:
	if success:
		_last_action_log = "改鍵成功！[%s] 已改為 [%s]（已自動存檔）" % [String(action), label]
	else:
		_last_action_log = "已取消 [%s] 改鍵。" % String(action)
	_update_hud()


func _update_hud() -> void:
	if not is_instance_valid(_hud_label):
		return
	var dev_str := "手把 (Gamepad)" if InputManager.current_device == InputManager.DeviceType.GAMEPAD else "鍵盤 (Keyboard)"
	var run_str := "跑步中" if InputManager.is_running() else "步行"
	_hud_label.text = (
		"Phase 1.3 InputManager 驗收 | 裝置: %s | 狀態: %s\n" % [dev_str, run_str]
		+ "確認:[%s]  取消:[%s]  跑步:[%s]  背包:[%s]\n" % [
			InputManager.get_action_label(InputManager.ACTION_CONFIRM),
			InputManager.get_action_label(InputManager.ACTION_CANCEL),
			InputManager.get_action_label(InputManager.ACTION_RUN),
			InputManager.get_action_label(InputManager.ACTION_INVENTORY),
		]
		+ "選單:[%s]  切頁:[%s / %s]  |  測試熱鍵: [F2]改綁確認鍵  [F3]還原預設\n" % [
			InputManager.get_action_label(InputManager.ACTION_MENU),
			InputManager.get_action_label(InputManager.ACTION_TAB_PREV),
			InputManager.get_action_label(InputManager.ACTION_TAB_NEXT),
		]
		+ "最新事件 >> %s" % _last_action_log
	)
