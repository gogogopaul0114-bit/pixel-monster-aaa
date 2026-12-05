extends Node
## 全域輸入管理器（Autoload: InputManager）
## 負責：
## 1. 抽象化鍵盤（採 physical_keycode 防中文輸入法干擾）與手把按鍵映射
## 2. 同步 Godot 內建 ui_* 導覽動作，確保所有 UI 與移動統一透過動作名稱呼叫
## 3. 支援執行期即時改鍵、衝突防呆、還原預設與設定檔持久化（user://input_bindings.cfg）
## 4. 自動偵測鍵盤／手把切換，並提供可堆疊的輸入鎖定機制（供過場/轉場使用）

enum DeviceType { KEYBOARD, GAMEPAD }

# ==============================================================================
# 全遊戲標準動作名稱常數（全專案嚴禁直接寫 KEY_*，一律引用以下常數）
# ==============================================================================
const ACTION_MOVE_UP: StringName = &"move_up"
const ACTION_MOVE_DOWN: StringName = &"move_down"
const ACTION_MOVE_LEFT: StringName = &"move_left"
const ACTION_MOVE_RIGHT: StringName = &"move_right"
const ACTION_CONFIRM: StringName = &"confirm"
const ACTION_CANCEL: StringName = &"cancel"
const ACTION_RUN: StringName = &"run"
const ACTION_INVENTORY: StringName = &"inventory"
const ACTION_MENU: StringName = &"menu"
const ACTION_TAB_PREV: StringName = &"tab_prev"
const ACTION_TAB_NEXT: StringName = &"tab_next"

const ALL_ACTIONS: Array[StringName] = [
	ACTION_MOVE_UP,
	ACTION_MOVE_DOWN,
	ACTION_MOVE_LEFT,
	ACTION_MOVE_RIGHT,
	ACTION_CONFIRM,
	ACTION_CANCEL,
	ACTION_RUN,
	ACTION_INVENTORY,
	ACTION_MENU,
	ACTION_TAB_PREV,
	ACTION_TAB_NEXT,
]

## 自動同步至 Godot 內建 UI 焦點系統的對應表
const UI_MIRROR_MAP: Dictionary = {
	ACTION_MOVE_UP: &"ui_up",
	ACTION_MOVE_DOWN: &"ui_down",
	ACTION_MOVE_LEFT: &"ui_left",
	ACTION_MOVE_RIGHT: &"ui_right",
	ACTION_CONFIRM: &"ui_accept",
	ACTION_CANCEL: &"ui_cancel",
}

const BINDINGS_SAVE_PATH := "user://input_bindings.cfg"
const STICK_DEADZONE := 0.25

# ==============================================================================
# 訊號（供 HUD、SettingsUI 與按鍵提示氣泡訂閱）
# ==============================================================================
signal input_device_changed(new_device: DeviceType)
signal bindings_changed(action: StringName)
signal rebind_started(action: StringName)
signal rebind_completed(action: StringName, success: bool, label: String)

var current_device: DeviceType = DeviceType.KEYBOARD

## 具名輸入鎖定集合（支援多系統同時鎖定而不互蓋，例如 "transition" + "dialogue"）
var _lock_reasons: Dictionary = {}

## 改鍵監聽狀態
var _is_listening_rebind: bool = false
var _rebind_target_action: StringName = &""


func _ready() -> void:
	# 即使遊戲暫停（開啟選單/設定介面）仍維持運作，確保可隨時改鍵與操作 UI
	process_mode = Node.PROCESS_MODE_ALWAYS
	_register_default_bindings()
	load_bindings()
	_sync_godot_ui_actions()


func _input(event: InputEvent) -> void:
	# 1. 若正在監聽「即時改鍵」，優先攔截下一個按鍵或手把按鈕
	if _is_listening_rebind:
		_handle_rebind_input(event)
		return

	# 2. 自動偵測最後操作裝置（鍵盤 vs 手把）
	if event is InputEventKey and event.pressed:
		_set_device(DeviceType.KEYBOARD)
	elif event is InputEventJoypadButton and event.pressed:
		_set_device(DeviceType.GAMEPAD)
	elif event is InputEventJoypadMotion and absf(event.axis_value) > STICK_DEADZONE + 0.15:
		_set_device(DeviceType.GAMEPAD)


# ==============================================================================
# 遊戲邏輯與 UI 呼叫用的統一查詢 API
# ==============================================================================

## 取得 8 方向標準化移動向量（鎖定輸入時回傳 Vector2.ZERO）
func get_move_vector() -> Vector2:
	if is_input_locked():
		return Vector2.ZERO
	return Input.get_vector(
		ACTION_MOVE_LEFT,
		ACTION_MOVE_RIGHT,
		ACTION_MOVE_UP,
		ACTION_MOVE_DOWN,
		STICK_DEADZONE
	)


## 是否按住跑步鍵
func is_running() -> bool:
	if is_input_locked():
		return false
	return Input.is_action_pressed(ACTION_RUN)


## 查詢指定動作是否持續按住（allow_when_locked 供系統選單使用）
func is_action_pressed(action: StringName, allow_when_locked: bool = false) -> bool:
	if not allow_when_locked and is_input_locked():
		return false
	return Input.is_action_pressed(action)


## 查詢指定動作是否於本幀剛按下
func is_action_just_pressed(action: StringName, allow_when_locked: bool = false) -> bool:
	if not allow_when_locked and is_input_locked():
		return false
	return Input.is_action_just_pressed(action)


## 查詢指定動作是否於本幀剛放開
func is_action_just_released(action: StringName, allow_when_locked: bool = false) -> bool:
	if not allow_when_locked and is_input_locked():
		return false
	return Input.is_action_just_released(action)


# ==============================================================================
# 輸入鎖定管理（過場轉場、演出動畫防誤觸）
# ==============================================================================

func lock_input(reason: String) -> void:
	_lock_reasons[reason] = true


func unlock_input(reason: String) -> void:
	_lock_reasons.erase(reason)


func clear_all_locks() -> void:
	_lock_reasons.clear()


func is_input_locked() -> bool:
	return _is_listening_rebind or not _lock_reasons.is_empty()


func is_listening_rebind() -> bool:
	return _is_listening_rebind


func get_rebind_target_action() -> StringName:
	return _rebind_target_action


# ==============================================================================
# 即時改鍵（Rebinding）與持久化存讀檔 API
# ==============================================================================

## 開始監聽下一個按鍵，以替換指定動作的綁定（按 F4 可中止改鍵）
func start_rebind(action: StringName) -> void:
	if not ALL_ACTIONS.has(action):
		push_warning("InputManager: 未知的動作名稱 '%s'" % String(action))
		return
	_is_listening_rebind = true
	_rebind_target_action = action
	rebind_started.emit(action)


## 取消改鍵監聽
func cancel_rebind() -> void:
	if not _is_listening_rebind:
		return
	var target := _rebind_target_action
	_is_listening_rebind = false
	_rebind_target_action = &""
	rebind_completed.emit(target, false, get_action_label(target))


## 直接以程式碼替換某動作的鍵盤或手把按鈕（不影響另一裝置的綁定）
func rebind_action(action: StringName, new_event: InputEvent) -> void:
	if not InputMap.has_action(action):
		return

	var is_kb := new_event is InputEventKey
	var is_joy_btn := new_event is InputEventJoypadButton
	if not is_kb and not is_joy_btn:
		return

	# 1. 取得該動作原本的第一個同類型綁定（供衝突交換使用）
	var old_primary_event: InputEvent = null
	var preserved_events: Array[InputEvent] = []
	for ev in InputMap.action_get_events(action):
		if is_kb and ev is InputEventKey:
			if old_primary_event == null:
				old_primary_event = ev
		elif is_joy_btn and ev is InputEventJoypadButton:
			if old_primary_event == null:
				old_primary_event = ev
		else:
			# 保留另一種裝置（或類比搖桿）的綁定不被洗掉
			preserved_events.append(ev)

	# 2. 衝突防呆：檢查其他動作是否已綁定相同按鍵，若有則安全交換或移除重複項
	for other_action in ALL_ACTIONS:
		if other_action == action:
			continue
		var other_events := InputMap.action_get_events(other_action)
		var matched_idx := -1
		var same_device_count := 0
		for i in other_events.size():
			var ev := other_events[i]
			if (is_kb and ev is InputEventKey) or (is_joy_btn and ev is InputEventJoypadButton):
				same_device_count += 1
				if _events_match(ev, new_event):
					matched_idx = i

		if matched_idx != -1:
			InputMap.action_erase_event(other_action, other_events[matched_idx])
			# 若該動作只剩這顆鍵，將舊主鍵交換過去，避免出現「無鍵可按」的動作
			if same_device_count <= 1 and old_primary_event != null:
				InputMap.action_add_event(other_action, old_primary_event)
			bindings_changed.emit(other_action)

	# 3. 寫入新綁定至目標動作
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, new_event)
	for ev in preserved_events:
		InputMap.action_add_event(action, ev)

	_sync_godot_ui_actions()
	save_bindings()
	bindings_changed.emit(action)


## 一鍵還原所有動作至出廠預設按鍵，並刪除自訂設定檔
func reset_to_defaults() -> void:
	_register_default_bindings()
	_sync_godot_ui_actions()
	if FileAccess.file_exists(BINDINGS_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BINDINGS_SAVE_PATH))
	for action in ALL_ACTIONS:
		bindings_changed.emit(action)


## 將目前所有動作綁定存檔至 user://input_bindings.cfg
func save_bindings() -> void:
	var cfg := ConfigFile.new()
	for action in ALL_ACTIONS:
		var serialized: Array[Dictionary] = []
		for ev in InputMap.action_get_events(action):
			var d := _serialize_event(ev)
			if not d.is_empty():
				serialized.append(d)
		cfg.set_value("bindings", String(action), serialized)
	var err := cfg.save(BINDINGS_SAVE_PATH)
	if err != OK:
		push_error("InputManager: 儲存按鍵設定失敗，錯誤碼: %d" % err)


## 從 user://input_bindings.cfg 讀取玩家自訂按鍵
func load_bindings() -> void:
	if not FileAccess.file_exists(BINDINGS_SAVE_PATH):
		return
	var cfg := ConfigFile.new()
	if cfg.load(BINDINGS_SAVE_PATH) != OK:
		push_warning("InputManager: 讀取按鍵設定檔失敗，將使用預設按鍵。")
		return

	for action in ALL_ACTIONS:
		var key_name := String(action)
		if not cfg.has_section_key("bindings", key_name):
			continue
		var saved_list = cfg.get_value("bindings", key_name, [])
		if not (saved_list is Array) or saved_list.is_empty():
			continue

		InputMap.action_erase_events(action)
		for item in saved_list:
			if item is Dictionary:
				var ev := _deserialize_event(item)
				if ev != null:
					InputMap.action_add_event(action, ev)


## 取得目前裝置對應的友善按鍵顯示文字（供 UI 按鍵提示氣泡與設定頁使用）
func get_action_label(action: StringName, force_device: int = -1) -> String:
	if not InputMap.has_action(action):
		return "?"
	var dev: DeviceType = current_device if force_device == -1 else force_device as DeviceType
	var names: PackedStringArray = []

	for ev in InputMap.action_get_events(action):
		if dev == DeviceType.KEYBOARD and ev is InputEventKey:
			var code: Key = ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode
			var text := OS.get_keycode_string(code)
			if not names.has(text):
				names.append(text)
		elif dev == DeviceType.GAMEPAD and ev is InputEventJoypadButton:
			var text := _joy_button_to_label(ev.button_index)
			if not names.has(text):
				names.append(text)

	if names.is_empty():
		return "L-Stick" if dev == DeviceType.GAMEPAD else "未設定"
	return " / ".join(names)


# ==============================================================================
# 內部初始化、同步與序列化工具
# ==============================================================================

func _register_default_bindings() -> void:
	var defaults := _get_default_binding_definitions()
	for action in ALL_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, STICK_DEADZONE)
		else:
			InputMap.action_set_deadzone(action, STICK_DEADZONE)
			InputMap.action_erase_events(action)

		var events: Array = defaults.get(action, [])
		for ev in events:
			InputMap.action_add_event(action, ev)


func _get_default_binding_definitions() -> Dictionary:
	return {
		ACTION_MOVE_UP: [
			_make_key(KEY_W), _make_key(KEY_UP),
			_make_joy_btn(JOY_BUTTON_DPAD_UP), _make_joy_axis(JOY_AXIS_LEFT_Y, -1.0),
		],
		ACTION_MOVE_DOWN: [
			_make_key(KEY_S), _make_key(KEY_DOWN),
			_make_joy_btn(JOY_BUTTON_DPAD_DOWN), _make_joy_axis(JOY_AXIS_LEFT_Y, 1.0),
		],
		ACTION_MOVE_LEFT: [
			_make_key(KEY_A), _make_key(KEY_LEFT),
			_make_joy_btn(JOY_BUTTON_DPAD_LEFT), _make_joy_axis(JOY_AXIS_LEFT_X, -1.0),
		],
		ACTION_MOVE_RIGHT: [
			_make_key(KEY_D), _make_key(KEY_RIGHT),
			_make_joy_btn(JOY_BUTTON_DPAD_RIGHT), _make_joy_axis(JOY_AXIS_LEFT_X, 1.0),
		],
		ACTION_CONFIRM: [
			_make_key(KEY_Z), _make_key(KEY_ENTER), _make_key(KEY_SPACE),
			_make_joy_btn(JOY_BUTTON_A),
		],
		ACTION_CANCEL: [
			_make_key(KEY_X), _make_key(KEY_ESCAPE),
			_make_joy_btn(JOY_BUTTON_B),
		],
		ACTION_RUN: [
			_make_key(KEY_SHIFT),
			_make_joy_btn(JOY_BUTTON_X),
		],
		ACTION_INVENTORY: [
			_make_key(KEY_TAB),
			_make_joy_btn(JOY_BUTTON_Y),
		],
		ACTION_MENU: [
			_make_key(KEY_M),
			_make_joy_btn(JOY_BUTTON_START),
		],
		ACTION_TAB_PREV: [
			_make_key(KEY_Q),
			_make_joy_btn(JOY_BUTTON_LEFT_SHOULDER),
		],
		ACTION_TAB_NEXT: [
			_make_key(KEY_E),
			_make_joy_btn(JOY_BUTTON_RIGHT_SHOULDER),
		],
	}


func _sync_godot_ui_actions() -> void:
	# 讓 Godot 內建 Control/Button 焦點操作同步套用玩家自訂按鍵
	for custom_action in UI_MIRROR_MAP:
		var ui_action: StringName = UI_MIRROR_MAP[custom_action]
		if not InputMap.has_action(ui_action):
			continue
		InputMap.action_erase_events(ui_action)
		for ev in InputMap.action_get_events(custom_action):
			InputMap.action_add_event(ui_action, ev)


func _handle_rebind_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		# 按 F4 中止改鍵；禁止將系統顯示熱鍵 F9~F11 綁入遊戲操作
		if code == KEY_F4:
			cancel_rebind()
			return
		if code in [KEY_F9, KEY_F10, KEY_F11]:
			return
		var target := _rebind_target_action
		_is_listening_rebind = false
		_rebind_target_action = &""
		_set_device(DeviceType.KEYBOARD)
		rebind_action(target, _make_key(code))
		rebind_completed.emit(target, true, get_action_label(target))
	elif event is InputEventJoypadButton and event.pressed:
		get_viewport().set_input_as_handled()
		var target := _rebind_target_action
		_is_listening_rebind = false
		_rebind_target_action = &""
		_set_device(DeviceType.GAMEPAD)
		rebind_action(target, _make_joy_btn(event.button_index))
		rebind_completed.emit(target, true, get_action_label(target))


func _set_device(new_device: DeviceType) -> void:
	if current_device != new_device:
		current_device = new_device
		input_device_changed.emit(current_device)


func _make_key(phys_code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = phys_code
	return ev


func _make_joy_btn(btn_idx: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = btn_idx
	return ev


func _make_joy_axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	return ev


func _events_match(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventKey and b is InputEventKey:
		return a.physical_keycode == b.physical_keycode
	if a is InputEventJoypadButton and b is InputEventJoypadButton:
		return a.button_index == b.button_index
	return false


func _serialize_event(ev: InputEvent) -> Dictionary:
	if ev is InputEventKey:
		return {"type": "key", "code": int(ev.physical_keycode)}
	if ev is InputEventJoypadButton:
		return {"type": "joy_btn", "code": int(ev.button_index)}
	if ev is InputEventJoypadMotion:
		return {"type": "joy_axis", "axis": int(ev.axis), "value": float(ev.axis_value)}
	return {}


func _deserialize_event(d: Dictionary) -> InputEvent:
	match d.get("type", ""):
		"key":
			return _make_key(int(d.get("code", 0)) as Key)
		"joy_btn":
			return _make_joy_btn(int(d.get("code", 0)) as JoyButton)
		"joy_axis":
			return _make_joy_axis(int(d.get("axis", 0)) as JoyAxis, float(d.get("value", 0.0)))
	return null


func _joy_button_to_label(btn: JoyButton) -> String:
	match btn:
		JOY_BUTTON_A: return "A / ✕"
		JOY_BUTTON_B: return "B / ○"
		JOY_BUTTON_X: return "X / □"
		JOY_BUTTON_Y: return "Y / △"
		JOY_BUTTON_LEFT_SHOULDER: return "LB / L1"
		JOY_BUTTON_RIGHT_SHOULDER: return "RB / R1"
		JOY_BUTTON_START: return "Start"
		JOY_BUTTON_BACK: return "Select"
		JOY_BUTTON_DPAD_UP: return "D-Up"
		JOY_BUTTON_DPAD_DOWN: return "D-Down"
		JOY_BUTTON_DPAD_LEFT: return "D-Left"
		JOY_BUTTON_DPAD_RIGHT: return "D-Right"
		_: return "Joy%d" % int(btn)
