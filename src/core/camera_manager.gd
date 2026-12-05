extends Node
## 全域像素完美攝影機與視窗顯示管理器（Autoload: CameraManager）
## 負責：
## 1. 480x270 整數倍視窗縮放與全螢幕切換（F11 / Alt+Enter / F10 / F9）
## 2. 零像素抖動（Zero-Jitter）目標跟隨與地圖邊界限制
## 3. AAA 戰鬥與暴擊用螢幕微震（Screen Shake）

const BASE_RESOLUTION := Vector2i(480, 270)
const DEFAULT_WINDOW_SCALE := 2 # 預設 2x = 960x540

## 視窗與縮放狀態訊號（供未來 SettingsUI 同步顯示）
signal display_settings_changed(is_fullscreen: bool, scale_factor: int, integer_scaling: bool)

var camera: Camera2D
var target: Node2D = null

## 跟隨手感：0.0 代表完全緊鎖無延遲；8.0 ~ 14.0 代表滑順 RPG 跟隨
var follow_speed: float = 12.0

## 內部精確浮點位置（計算時保持流暢，賦值給 Camera2D 時一律 .round() 對齊整數像素）
var _true_position: Vector2 = Vector2.ZERO

## 地圖邊界限制（Rect2i.size == Vector2i.ZERO 代表不限制邊界）
var _bounds: Rect2i = Rect2i()

## 螢幕震動狀態
var _shake_intensity: float = 0.0
var _shake_duration: float = 0.0
var _shake_timer: float = 0.0
var _rng := RandomNumberGenerator.new()

## 顯示設定狀態
var current_window_scale: int = DEFAULT_WINDOW_SCALE
var is_integer_scaling: bool = true


func _ready() -> void:
	# 確保 CameraManager 永遠在主角與實體移動（預設優先權 0）之後更新，杜絕 1 幀不同步抖動
	process_physics_priority = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()

	_setup_camera()
	_apply_stretch_mode()
	_center_window()


func _setup_camera() -> void:
	camera = Camera2D.new()
	camera.name = "GameCamera2D"
	# 嚴格關閉內建浮點平滑，改由下方整數對齊演算法控制
	camera.position_smoothing_enabled = false
	camera.limit_smoothed = false
	camera.ignore_rotation = true
	add_child(camera)
	camera.make_current()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11 or (event.keycode == KEY_ENTER and event.alt_pressed):
			toggle_fullscreen()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F10:
			cycle_window_scale()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F9:
			toggle_integer_scaling()
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(camera):
		return

	# 1. 更新浮點追蹤座標
	if is_instance_valid(target):
		var desired_pos := target.global_position
		if follow_speed <= 0.0:
			_true_position = desired_pos
		else:
			# 幀率無關平滑插值，避免不同更新率螢幕手感跑掉
			var weight := 1.0 - exp(-follow_speed * delta)
			_true_position = _true_position.lerp(desired_pos, weight)

	# 2. 套用地圖邊界夾限（小於 480x270 的室內房間自動置中）
	var clamped_pos := _clamp_to_bounds(_true_position)

	# 3. 計算螢幕震動偏移（供 Phase 7 暴擊/受擊呼叫）
	var shake_offset := Vector2.ZERO
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var decay := _shake_timer / maxf(_shake_duration, 0.001)
		var current_amp := _shake_intensity * decay
		shake_offset = Vector2(
			_rng.randf_range(-current_amp, current_amp),
			_rng.randf_range(-current_amp, current_amp)
		)

	# 4. 最終強制取整數像素座標（杜絕任何亞像素抖動）
	camera.global_position = (clamped_pos + shake_offset).round()


# ==============================================================================
# 攝影機控制公開 API
# ==============================================================================

## 指定攝影機跟隨目標（snap_immediately = true 時立刻瞬移對齊，切地圖必用）
func set_target(new_target: Node2D, snap_immediately: bool = true) -> void:
	target = new_target
	if snap_immediately and is_instance_valid(target):
		_true_position = target.global_position
		camera.global_position = _clamp_to_bounds(_true_position).round()


## 立刻解除目標並將鏡頭定點於指定世界座標（進戰鬥或過場動畫用）
func focus_position(world_pos: Vector2) -> void:
	target = null
	_true_position = world_pos
	camera.global_position = world_pos.round()


## 設定當前地圖的可見邊界（傳入 Rect2i() 清空邊界限制）
func set_bounds(map_rect_px: Rect2i) -> void:
	_bounds = map_rect_px
	camera.global_position = _clamp_to_bounds(_true_position).round()


## 觸發螢幕震動（intensity 單位為原生邏輯像素，建議一般受擊 2.0、暴擊 4.5）
func shake(intensity: float = 3.0, duration: float = 0.18) -> void:
	if intensity >= _shake_intensity or _shake_timer <= 0.0:
		_shake_intensity = intensity
		_shake_duration = maxf(duration, 0.01)
		_shake_timer = _shake_duration


func _clamp_to_bounds(pos: Vector2) -> Vector2:
	if _bounds.size == Vector2i.ZERO:
		return pos

	var half_view := Vector2(BASE_RESOLUTION) * 0.5
	var result := pos

	if _bounds.size.x <= BASE_RESOLUTION.x:
		result.x = float(_bounds.position.x) + float(_bounds.size.x) * 0.5
	else:
		result.x = clampf(
			pos.x,
			float(_bounds.position.x) + half_view.x,
			float(_bounds.end.x) - half_view.x
		)

	if _bounds.size.y <= BASE_RESOLUTION.y:
		result.y = float(_bounds.position.y) + float(_bounds.size.y) * 0.5
	else:
		result.y = clampf(
			pos.y,
			float(_bounds.position.y) + half_view.y,
			float(_bounds.end.y) - half_view.y
		)

	return result


# ==============================================================================
# 視窗整數縮放與全螢幕控制公開 API
# ==============================================================================

func is_fullscreen() -> bool:
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN \
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


## 切換無邊框全螢幕 / 視窗模式（F11 或 Alt+Enter）
func toggle_fullscreen() -> void:
	if is_fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		set_window_scale(current_window_scale)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_emit_display_signal()


## 循環切換視窗整數倍率（1x / 2x / 3x / 4x，自動跳過超出目前螢幕的倍率）
func cycle_window_scale() -> void:
	if is_fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

	var max_scale := _get_max_supported_window_scale()
	var next_scale := current_window_scale + 1
	if next_scale > max_scale:
		next_scale = 1
	set_window_scale(next_scale)


## 直接設定整數視窗倍率並置中
func set_window_scale(scale_factor: int) -> void:
	var max_scale := _get_max_supported_window_scale()
	current_window_scale = clampi(scale_factor, 1, max_scale)
	var new_size := BASE_RESOLUTION * current_window_scale
	DisplayServer.window_set_size(new_size)
	_center_window()
	_emit_display_signal()


## 切換「嚴格整數倍（1:1 零變形，2K 螢幕有微黑邊）」或「等比填滿（Fractional）」
func toggle_integer_scaling() -> void:
	is_integer_scaling = not is_integer_scaling
	_apply_stretch_mode()
	_emit_display_signal()


func _apply_stretch_mode() -> void:
	var root_window := get_tree().root
	root_window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	root_window.content_scale_stretch = (
		Window.CONTENT_SCALE_STRETCH_INTEGER
		if is_integer_scaling
		else Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	)


func _get_max_supported_window_scale() -> int:
	var screen_idx := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen_idx).size
	var max_x := int(usable.x / BASE_RESOLUTION.x)
	var max_y := int(usable.y / BASE_RESOLUTION.y)
	return maxi(1, mini(max_x, max_y))


func _center_window() -> void:
	if is_fullscreen():
		return
	var screen_idx := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen_idx)
	var win_size := DisplayServer.window_get_size()
	var centered := usable.position + (usable.size - win_size) / 2
	DisplayServer.window_set_position(centered)


func _emit_display_signal() -> void:
	display_settings_changed.emit(is_fullscreen(), current_window_scale, is_integer_scaling)
