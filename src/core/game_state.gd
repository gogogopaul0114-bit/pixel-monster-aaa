extends Node
## 全域遊戲狀態單例（Autoload: GameState）
## 唯一真實資料來源（Single Source of Truth）：
## 統一保存金幣、世界旗標、遊玩時間、隨身隊伍、倉庫、背包、任務與圖鑑，
## 並於所有資料異動時透過 EventBus 廣播，絕不直接引用任何 UI 或場景節點。

const SAVE_SCHEMA_VERSION := 1
const MAX_PARTY_SIZE := 6
const MAX_STORAGE_BOX_SIZE := 300 # 10 頁 x 30 格
const MAX_ITEM_STACK := 99
const WIPEOUT_GOLD_PENALTY_RATE := 0.10
const WIPEOUT_GOLD_EXEMPT_THRESHOLD := 100

const DEFAULT_MAP_ID := "map_indoor_home"
const DEFAULT_HEAL_POINT_ID := "heal_town_dawnleaf"

# ==============================================================================
# 核心狀態資料欄位（對應 GDD_Core.md 第 6 節單一 JSON 七大區塊）
# ==============================================================================

## 1. Meta（遊玩時間）
var play_time_seconds: float = 0.0
var is_tracking_play_time: bool = true

## 2. Player（玩家所在位置、金幣與復活點）
var current_map_id: String = DEFAULT_MAP_ID
var player_position: Vector2 = Vector2.ZERO
var player_facing: String = "down"
var last_heal_point_id: String = DEFAULT_HEAL_POINT_ID
var gold: int = 0

## 3. Party & 4. Storage Box（以 Dictionary 承載個體資料，Phase 3.1 將與 MonsterInstance 雙向轉換）
var party: Array[Dictionary] = []
var storage_box: Array[Dictionary] = []

## 5. Inventory（{ "item_id": quantity }）
var inventory: Dictionary = {}

## 6. Progression（WorldFlags 與任務進度）
var world_flags: Dictionary = {}
var quests: Dictionary = {}

## 7. Dex（圖鑑已見過與已收服之 species_id 集合）
var dex_seen: Dictionary = {}
var dex_caught: Dictionary = {}


func _ready() -> void:
	# 開啟選單／商店時維持計算遊玩時數（標題畫面可將 is_tracking_play_time 設為 false）
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if is_tracking_play_time:
		play_time_seconds += delta


## 重置為全新冒險初始狀態（開啟「新遊戲」時呼叫）
func reset_new_game() -> void:
	play_time_seconds = 0.0
	current_map_id = DEFAULT_MAP_ID
	player_position = Vector2.ZERO
	player_facing = "down"
	last_heal_point_id = DEFAULT_HEAL_POINT_ID
	gold = 0
	party.clear()
	storage_box.clear()
	inventory.clear()
	world_flags.clear()
	quests.clear()
	dex_seen.clear()
	dex_caught.clear()

	EventBus.game_state_reset.emit()
	EventBus.gold_changed.emit(gold, 0)
	EventBus.party_changed.emit()
	EventBus.storage_box_changed.emit()


# ==============================================================================
# 一、金幣與全滅懲罰 API
# ==============================================================================

func add_gold(amount: int) -> void:
	if amount <= 0:
		return
	gold += amount
	EventBus.gold_changed.emit(gold, amount)


func can_afford(cost: int) -> bool:
	return cost >= 0 and gold >= cost


func spend_gold(cost: int) -> bool:
	if cost < 0 or gold < cost:
		return false
	if cost == 0:
		return true
	gold -= cost
	EventBus.gold_changed.emit(gold, -cost)
	return true


## 執行 GDD_Core.md 全滅懲罰：扣 10% 金幣（低於 100G 免扣）、全隊滿血並廣播傳送回治療點
func apply_wipeout_penalty() -> int:
	var gold_lost := 0
	if gold >= WIPEOUT_GOLD_EXEMPT_THRESHOLD:
		gold_lost = int(floor(float(gold) * WIPEOUT_GOLD_PENALTY_RATE))
		gold = maxi(0, gold - gold_lost)
		EventBus.gold_changed.emit(gold, -gold_lost)

	heal_all_party()
	EventBus.player_wiped_out.emit(last_heal_point_id, gold_lost)
	if gold_lost > 0:
		EventBus.toast_requested.emit("全隊力竭，已送回治療點（遺失 %d G）" % gold_lost, "warning")
	else:
		EventBus.toast_requested.emit("全隊力竭，已送回治療點（未滿 100G 免扣款）", "warning")
	return gold_lost


# ==============================================================================
# 二、背包（Inventory）API（含 99 堆疊上限與溢出保護）
# ==============================================================================

func get_item_count(item_id: String) -> int:
	return int(inventory.get(item_id, 0))


func can_add_item(item_id: String, amount: int = 1) -> bool:
	if item_id.is_empty() or amount <= 0:
		return false
	return get_item_count(item_id) + amount <= MAX_ITEM_STACK


## 加入道具：若會超過 99 上限則拒絕並發送溢出事件（防止寶箱獎勵憑空蒸發）
func add_item(item_id: String, amount: int = 1) -> bool:
	if not can_add_item(item_id, amount):
		EventBus.inventory_full_rejected.emit(item_id, amount)
		EventBus.toast_requested.emit("道具 [%s] 已達上限 %d，無法再放入！" % [item_id, MAX_ITEM_STACK], "warning")
		return false

	var new_qty := get_item_count(item_id) + amount
	inventory[item_id] = new_qty
	EventBus.inventory_changed.emit(item_id, new_qty, amount)
	return true


func remove_item(item_id: String, amount: int = 1) -> bool:
	if item_id.is_empty() or amount <= 0:
		return false
	var current_qty := get_item_count(item_id)
	if current_qty < amount:
		return false

	var new_qty := current_qty - amount
	if new_qty == 0:
		inventory.erase(item_id)
	else:
		inventory[item_id] = new_qty
	EventBus.inventory_changed.emit(item_id, new_qty, -amount)
	return true


# ==============================================================================
# 三、隨身隊伍（Party）與夥伴倉庫（Storage Box）API（含防軟鎖鐵則）
# ==============================================================================

func get_alive_party_count() -> int:
	var alive := 0
	for mon in party:
		if int(mon.get("hp", 0)) > 0:
			alive += 1
	return alive


func get_lead_alive_monster() -> Dictionary:
	for mon in party:
		if int(mon.get("hp", 0)) > 0:
			return mon
	return {}


## 新增夥伴（收服或領取首寵）：隊伍未滿進隊伍，滿 6 隻自動傳入倉庫並更新圖鑑
## 回傳值："party" / "box" / "full"
func add_monster(monster_data: Dictionary) -> String:
	var mon_copy: Dictionary = monster_data.duplicate(true)
	var species_id := String(mon_copy.get("species_id", ""))
	if not species_id.is_empty():
		register_dex_caught(species_id)

	if party.size() < MAX_PARTY_SIZE:
		party.append(mon_copy)
		EventBus.party_changed.emit()
		return "party"

	if storage_box.size() < MAX_STORAGE_BOX_SIZE:
		storage_box.append(mon_copy)
		EventBus.storage_box_changed.emit()
		EventBus.monster_sent_to_box.emit(mon_copy)
		var mon_name := String(mon_copy.get("nickname", species_id))
		EventBus.toast_requested.emit("隊伍已滿 6 隻，[%s] 已自動傳送至夥伴倉庫！" % mon_name, "info")
		return "box"

	EventBus.party_action_rejected.emit("隊伍與倉庫皆已額滿！")
	EventBus.toast_requested.emit("夥伴倉庫（300 格）已滿，無法收容新夥伴！", "warning")
	return "full"


## 將隊伍成員移入倉庫（強制檢查防軟鎖規則：不可移走最後 1 隻存活夥伴）
func move_party_to_box(party_index: int) -> bool:
	if party_index < 0 or party_index >= party.size():
		return false
	if storage_box.size() >= MAX_STORAGE_BOX_SIZE:
		EventBus.party_action_rejected.emit("夥伴倉庫已滿。")
		EventBus.toast_requested.emit("夥伴倉庫已滿！", "warning")
		return false

	var target_mon := party[party_index]
	var is_target_alive := int(target_mon.get("hp", 0)) > 0
	if is_target_alive and get_alive_party_count() <= 1:
		var msg := "隊伍至少需保留 1 隻可戰鬥夥伴，無法移入倉庫！"
		EventBus.party_action_rejected.emit(msg)
		EventBus.toast_requested.emit(msg, "warning")
		return false

	party.remove_at(party_index)
	storage_box.append(target_mon)
	EventBus.party_changed.emit()
	EventBus.storage_box_changed.emit()
	return true


## 將倉庫夥伴取出至隨身隊伍
func move_box_to_party(box_index: int) -> bool:
	if box_index < 0 or box_index >= storage_box.size():
		return false
	if party.size() >= MAX_PARTY_SIZE:
		var msg := "隨身隊伍已滿 6 隻，請先移出成員！"
		EventBus.party_action_rejected.emit(msg)
		EventBus.toast_requested.emit(msg, "warning")
		return false

	var target_mon := storage_box[box_index]
	storage_box.remove_at(box_index)
	party.append(target_mon)
	EventBus.party_changed.emit()
	EventBus.storage_box_changed.emit()
	return true


## 交換隨身隊伍順序（改變首發與地圖跟隨夥伴）
func swap_party_slots(index_a: int, index_b: int) -> bool:
	if index_a < 0 or index_a >= party.size() or index_b < 0 or index_b >= party.size():
		return false
	if index_a == index_b:
		return true
	var tmp := party[index_a]
	party[index_a] = party[index_b]
	party[index_b] = tmp
	EventBus.party_changed.emit()
	return true


## 恢復全隊 HP / MP 並清除持續型異常狀態
func heal_all_party() -> void:
	for mon in party:
		if mon.has("max_hp"):
			mon["hp"] = int(mon["max_hp"])
		if mon.has("max_mp"):
			mon["mp"] = int(mon["max_mp"])
		mon["status"] = ""
	EventBus.party_changed.emit()


# ==============================================================================
# 四、世界旗標（WorldFlags）、任務與圖鑑 API
# ==============================================================================

func set_flag(flag_id: String, value: Variant = true) -> void:
	if flag_id.is_empty():
		return
	var changed: bool = (not world_flags.has(flag_id)) or (world_flags[flag_id] != value)
	world_flags[flag_id] = value
	if changed:
		EventBus.world_flag_changed.emit(flag_id, value)

func get_flag(flag_id: String, default_value: Variant = false) -> Variant:
	return world_flags.get(flag_id, default_value)

func has_flag(flag_id: String) -> bool:
	return bool(world_flags.get(flag_id, false))


func set_quest_state(quest_id: String, status: String, step: int = 0, progress: Dictionary = {}) -> void:
	if quest_id.is_empty():
		return
	quests[quest_id] = {
		"status": status, # "active" / "completed"
		"step": step,
		"progress": progress.duplicate(true),
	}
	EventBus.quest_updated.emit(quest_id, status, step)


func get_quest_state(quest_id: String) -> Dictionary:
	return quests.get(quest_id, {})


func register_dex_seen(species_id: String) -> void:
	if species_id.is_empty() or dex_seen.has(species_id):
		return
	dex_seen[species_id] = true
	EventBus.dex_updated.emit(species_id, "seen")


func register_dex_caught(species_id: String) -> void:
	if species_id.is_empty():
		return
	var was_caught := dex_caught.has(species_id)
	dex_seen[species_id] = true
	dex_caught[species_id] = true
	if not was_caught:
		EventBus.dex_updated.emit(species_id, "caught")


func get_dex_seen_count() -> int:
	return dex_seen.size()


func get_dex_caught_count() -> int:
	return dex_caught.size()


# ==============================================================================
# 五、單一 JSON 序列化 / 反序列化（100% 對齊 GDD_Core.md 存檔規格）
# ==============================================================================

func to_save_dict() -> Dictionary:
	return {
		"meta": {
			"save_version": SAVE_SCHEMA_VERSION,
			"saved_at_unix": int(Time.get_unix_time_from_system()),
			"play_time_seconds": int(floor(play_time_seconds)),
			"preview_map_id": current_map_id,
			"preview_party_count": party.size(),
		},
		"player": {
			"current_map_id": current_map_id,
			"position": {"x": snappedf(player_position.x, 0.5), "y": snappedf(player_position.y, 0.5)},
			"facing": player_facing,
			"gold": gold,
			"last_heal_point_id": last_heal_point_id,
		},
		"party": _duplicate_dict_array(party),
		"storage_box": _duplicate_dict_array(storage_box),
		"inventory": inventory.duplicate(true),
		"progression": {
			"world_flags": world_flags.duplicate(true),
			"quests": quests.duplicate(true),
		},
		"dex": {
			"seen": dex_seen.keys(),
			"caught": dex_caught.keys(),
		},
	}


func from_save_dict(data: Dictionary) -> bool:
	if not data.has("meta") or not data.has("player"):
		push_error("GameState: 存檔格式無效，缺少必要區塊 meta 或 player。")
		return false

	var meta: Dictionary = data.get("meta", {})
	var player_data: Dictionary = data.get("player", {})
	var pos_dict: Dictionary = player_data.get("position", {})
	var prog: Dictionary = data.get("progression", {})
	var dex: Dictionary = data.get("dex", {})

	play_time_seconds = float(meta.get("play_time_seconds", 0.0))
	current_map_id = String(player_data.get("current_map_id", DEFAULT_MAP_ID))
	player_position = Vector2(float(pos_dict.get("x", 0.0)), float(pos_dict.get("y", 0.0)))
	player_facing = String(player_data.get("facing", "down"))
	gold = maxi(0, int(player_data.get("gold", 0)))
	last_heal_point_id = String(player_data.get("last_heal_point_id", DEFAULT_HEAL_POINT_ID))

	party = _to_typed_dict_array(data.get("party", []))
	storage_box = _to_typed_dict_array(data.get("storage_box", []))
	inventory = (data.get("inventory", {}) as Dictionary).duplicate(true)
	world_flags = (prog.get("world_flags", {}) as Dictionary).duplicate(true)
	quests = (prog.get("quests", {}) as Dictionary).duplicate(true)

	dex_seen.clear()
	for sid in dex.get("seen", []):
		dex_seen[String(sid)] = true
	dex_caught.clear()
	for sid in dex.get("caught", []):
		dex_caught[String(sid)] = true

	EventBus.game_state_loaded.emit()
	EventBus.gold_changed.emit(gold, 0)
	EventBus.party_changed.emit()
	EventBus.storage_box_changed.emit()
	return true


func get_formatted_play_time() -> String:
	var total := int(floor(play_time_seconds))
	var hours := total / 3600
	var minutes := (total % 3600) / 60
	var seconds := total % 60
	return "%02d:%02d:%02d" % [hours, minutes, seconds]


func _duplicate_dict_array(source: Array[Dictionary]) -> Array:
	var out: Array = []
	for item in source:
		out.append(item.duplicate(true))
	return out


func _to_typed_dict_array(raw: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if raw is Array:
		for item in raw:
			if item is Dictionary:
				result.append(item.duplicate(true))
	return result
