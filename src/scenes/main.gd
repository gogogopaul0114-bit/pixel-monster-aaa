extends Node2D
## Phase 1.2 像素完美顯示與零抖動攝影機驗收測試場景

const TILE_SIZE := 16
const MAP_TILES_W := 60  # 960 px（2 倍寬度，方便測試鏡頭捲動與邊界夾限）
const MAP_TILES_H := 34  # 544 px（2 倍高度）
const WALK_SPEED := 72.0 # 對齊 GDD_Core.md 步行速度
const RUN_SPEED := 120.0 # 對齊 GDD_Core.md 跑步速度

var _test_player: Sprite2D
var _player_exact_pos := Vector2(240.0, 135.0)
var _hud_label: Label


func _ready() -> void:
	_create_test_player()
	_create_debug_hud()

	# 綁定 CameraManager：設定地圖邊界與跟隨目標
	var map_rect := Rect2i(0, 0, MAP_TILES_W * TILE_SIZE, MAP_TILES_H * TILE_SIZE)
	CameraManager.set_bounds(map_rect)
	CameraManager.set_target(_test_player, true)
	CameraManager.display_settings_changed.connect(_on_display_changed)
	_update_hud()


func _draw() -> void:
	# 繪製 16x16 雙色像素棋盤地磚（任何模糊或像素抖動在棋盤格上一覽無遺）
	var c_light := Color("#3a4b5c")
	var c_dark := Color("#2c3a47")
	var c_border := Color("#e85d4a")

	for y in MAP_TILES_H:
		for x in MAP_TILES_W:
			var col := c_light if (x + y) % 2 == 0 else c_dark
			draw_rect(Rect2(x * TILE_SIZE, y * TILE_SIZE, TILE_SIZE, TILE_SIZE), col)

	# 繪製地圖 2px 紅色外框，方便測試 CameraManager 的邊界夾限是否精準停住
	var map_w := MAP_TILES_W * TILE_SIZE
	var map_h := MAP_TILES_H * TILE_SIZE
	draw_rect(Rect2(0, 0, map_w, map_h), c_border, false, 2.0)


func _create_test_player() -> void:
	# 以程式碼動態生成一張嚴格 1:1 的 16x24 像素測試小人（含 1px 深色染色描邊）
	var img := Image.create_empty(16, 24, false, Image.FORMAT_RGBA8)
	var outline := Color("#1e1b2e") # Colored Dark Outline（禁用純黑）
	var cloak := Color("#4eba6f")   # 翡翠披風
	var skin := Color("#f5d0a9")    # 臉部
	var highlight := Color("#fff2a6")

	for y in 24:
		for x in 16:
			if x == 0 or x == 15 or y == 0 or y == 23:
				img.set_pixel(x, y, outline)
			elif y >= 3 and y <= 9 and x >= 4 and x <= 11:
				img.set_pixel(x, y, skin)
			elif y == 1 and x >= 1 and x <= 7:
				img.set_pixel(x, y, highlight) # 左上 45 度高光測試線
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
	bg.color = Color(0.06, 0.09, 0.16, 0.78)
	bg.position = Vector2(6, 6)
	bg.size = Vector2(310, 52)
	canvas.add_child(bg)

	_hud_label = Label.new()
	_hud_label.position = Vector2(10, 8)
	_hud_label.add_theme_font_size_override("font_size", 8)
	canvas.add_child(_hud_label)


func _physics_process(delta: float) -> void:
	# 暫用內建按鍵做 Phase 1.2 測試（Phase 1.3 會改為正式 InputManager）
	var input_dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		input_dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		input_dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		input_dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		input_dir.y += 1.0

	if input_dir != Vector2.ZERO:
		var speed := RUN_SPEED if Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED
		_player_exact_pos += input_dir.normalized() * speed * delta
		# 限制測試小人不出紅色地圖框
		_player_exact_pos.x = clampf(_player_exact_pos.x, 8.0, MAP_TILES_W * TILE_SIZE - 8.0)
		_player_exact_pos.y = clampf(_player_exact_pos.y, 12.0, MAP_TILES_H * TILE_SIZE - 12.0)
		_test_player.global_position = _player_exact_pos.round()

	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			CameraManager.shake(4.0, 0.22)


func _on_display_changed(_fs: bool, _scale: int, _int_scale: bool) -> void:
	_update_hud()


func _update_hud() -> void:
	if not is_instance_valid(_hud_label):
		return
	var win_size := DisplayServer.window_get_size()
	var mode_str := "全螢幕" if CameraManager.is_fullscreen() else "%dx 視窗" % CameraManager.current_window_scale
	var scale_str := "INTEGER (1:1)" if CameraManager.is_integer_scaling else "FRACTIONAL"
	_hud_label.text = (
		"Phase 1.2 驗收 | 視窗: %dx%d (%s) | 縮放: %s\n" % [win_size.x, win_size.y, mode_str, scale_str]
		+ "鏡頭座標: %s | 角色座標: %s\n" % [str(CameraManager.camera.global_position), str(_test_player.global_position)]
		+ "[WASD/方向鍵] 8向移動  [Shift] 跑步  [Space] 震動\n"
		+ "[F11] 全螢幕  [F10] 視窗倍率  [F9] 整數/填滿切換"
	)
