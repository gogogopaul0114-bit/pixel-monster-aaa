extends Node
## 全域 JSON 資料載入與驗證器（Autoload: DataManager）
## 負責：
## 1. 遊戲啟動時自動載入 type_chart / skills / items / monsters / shops 五大 JSON 資料庫
## 2. 建立 O(1) 記憶體 Dictionary 快取索引供五大系統高速查詢
## 3. 執行嚴格「必要欄位檢查」與「跨檔案 ID 關聯驗證」，缺欄位或拼錯 ID 時印出明確錯誤提示

const PATH_TYPE_CHART := "res://data/type_chart.json"
const PATH_SKILLS := "res://data/skills.json"
const PATH_ITEMS := "res://data/items.json"
const PATH_MONSTERS := "res://data/monsters.json"
const PATH_SHOPS := "res://data/shops.json"

const VALID_SKILL_CATEGORIES: PackedStringArray = ["physical", "special", "status"]
const VALID_ITEM_CATEGORIES: PackedStringArray = ["consumable", "capture_orb", "equipment", "key_item"]
const VALID_ITEM_CONTEXTS: PackedStringArray = ["both", "battle_only", "overworld_only", "none"]
const REQUIRED_BASE_STATS: PackedStringArray = ["hp", "atk", "def", "sp_atk", "sp_def", "spd"]

## 記憶體快取索引（Key 均為 String ID）
var type_info: Dictionary = {}
var type_matrix: Dictionary = {}
var effectiveness_labels: Dictionary = {}

var skills: Dictionary = {}
var items: Dictionary = {}
var monsters: Dictionary = {}
var shops: Dictionary = {}

## 驗證錯誤清單（空陣列代表 100% 驗證通過）
var validation_errors: Array[String] = []
var is_loaded: bool = false

signal data_reloaded(success: bool, error_count: int)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	reload_all_data()


## 重新載入並驗證全部 JSON 資料庫（啟動自動呼叫，開發期亦可熱重載測試）
func reload_all_data() -> bool:
	validation_errors.clear()
	type_info.clear()
	type_matrix.clear()
	effectiveness_labels.clear()
	skills.clear()
	items.clear()
	monsters.clear()
	shops.clear()
	is_loaded = false

	# 依相依順序載入：屬性表 → 技能與道具 → 怪物 → 商店
	_load_type_chart()
	_load_skills()
	_load_items()
	_load_monsters()
	_load_shops()
	_validate_cross_references()

	is_loaded = true
	var ok: bool = validation_errors.is_empty()
	_print_load_report(ok)
	data_reloaded.emit(ok, validation_errors.size())
	return ok


func is_valid() -> bool:
	return is_loaded and validation_errors.is_empty()


# ==============================================================================
# 高速快取查詢 API（供戰鬥、背包、商店、圖鑑與 UI 呼叫）
# ==============================================================================

func get_monster(monster_id: String) -> Dictionary:
	if not monsters.has(monster_id):
		push_warning("DataManager: 查詢不存在的星靈 ID '%s'" % monster_id)
		return {}
	var data: Dictionary = monsters[monster_id]
	return data


func get_skill(skill_id: String) -> Dictionary:
	if not skills.has(skill_id):
		push_warning("DataManager: 查詢不存在的技能 ID '%s'" % skill_id)
		return {}
	var data: Dictionary = skills[skill_id]
	return data


func get_item(item_id: String) -> Dictionary:
	if not items.has(item_id):
		push_warning("DataManager: 查詢不存在的道具 ID '%s'" % item_id)
		return {}
	var data: Dictionary = items[item_id]
	return data


func get_shop(shop_id: String) -> Dictionary:
	if not shops.has(shop_id):
		push_warning("DataManager: 查詢不存在的商店 ID '%s'" % shop_id)
		return {}
	var data: Dictionary = shops[shop_id]
	return data


## 取得屬性相剋倍率（預留雙屬性擴充支援）
func get_type_multiplier(atk_type: String, def_type: String) -> float:
	if not type_matrix.has(atk_type):
		push_warning("DataManager: 未知的攻擊屬性 '%s'" % atk_type)
		return 1.0
	var row: Dictionary = type_matrix[atk_type]
	if not row.has(def_type):
		push_warning("DataManager: 未知的防禦屬性 '%s'" % def_type)
		return 1.0
	return float(row[def_type])


func get_type_name_zh(type_id: String) -> String:
	if not type_info.has(type_id):
		return type_id
	var info: Dictionary = type_info[type_id]
	return str(info.get("name_zh", type_id))


## 依據傳入的世界旗標字典，計算指定商店目前已解鎖的商品 ID 清單
func get_unlocked_shop_item_ids(shop_id: String, flags: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var shop_data: Dictionary = get_shop(shop_id)
	if shop_data.is_empty():
		return result

	var tiers_var: Variant = shop_data.get("tiers", [])
	if not (tiers_var is Array):
		return result

	for tier_entry in tiers_var:
		if not (tier_entry is Dictionary):
			continue
		var req_flag: String = str(tier_entry.get("required_flag", ""))
		if req_flag.is_empty() or bool(flags.get(req_flag, false)):
			var tier_items: Variant = tier_entry.get("items", [])
			if tier_items is Array:
				for item_id_var in tier_items:
					var iid: String = str(item_id_var)
					if not result.has(iid):
						result.append(iid)
	return result


# ==============================================================================
# 個別 JSON 載入與必要欄位驗證器
# ==============================================================================

func _read_json_dict(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		_add_error("[%s] 檔案不存在！" % file_path)
		return {}

	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		_add_error("[%s] 無法開啟檔案，錯誤碼: %d" % [file_path, FileAccess.get_open_error()])
		return {}

	var content: String = file.get_as_text()
	file.close()

	var json := JSON.new()
	var err := json.parse(content)
	if err != OK:
		_add_error("[%s] JSON 語法解析失敗（第 %d 行）：%s" % [
			file_path, json.get_error_line(), json.get_error_message()
		])
		return {}

	var parsed: Variant = json.data
	if not (parsed is Dictionary):
		_add_error("[%s] 根節點必須是 JSON Object（{...}）" % file_path)
		return {}

	return parsed


func _load_type_chart() -> void:
	var root: Dictionary = _read_json_dict(PATH_TYPE_CHART)
	if root.is_empty():
		return

	_require_keys(PATH_TYPE_CHART, "root", root, ["types", "matrix", "effectiveness_labels"])

	var raw_types: Variant = root.get("types", null)
	if raw_types is Dictionary:
		type_info = raw_types
		for tid_var in type_info.keys():
			var tid: String = str(tid_var)
			var entry: Variant = type_info[tid_var]
			if entry is Dictionary:
				_require_keys(PATH_TYPE_CHART, "types.%s" % tid, entry, ["name_zh", "color_hex", "icon_index"])
			else:
				_add_error("[%s] types.%s 必須是物件" % [PATH_TYPE_CHART, tid])
	else:
		_add_error("[%s] 缺少或格式錯誤：types 必須是物件" % PATH_TYPE_CHART)

	var raw_matrix: Variant = root.get("matrix", null)
	if raw_matrix is Dictionary:
		type_matrix = raw_matrix
		for atk_key in type_info.keys():
			var atk_id: String = str(atk_key)
			if not type_matrix.has(atk_id) or not (type_matrix[atk_id] is Dictionary):
				_add_error("[%s] matrix 缺少攻擊屬性列 '%s'" % [PATH_TYPE_CHART, atk_id])
				continue
			var row: Dictionary = type_matrix[atk_id]
			for def_key in type_info.keys():
				var def_id: String = str(def_key)
				if not row.has(def_id):
					_add_error("[%s] matrix[%s] 缺少防禦屬性欄位 '%s'" % [PATH_TYPE_CHART, atk_id, def_id])
	else:
		_add_error("[%s] 缺少或格式錯誤：matrix 必須是物件" % PATH_TYPE_CHART)

	var raw_labels: Variant = root.get("effectiveness_labels", null)
	if raw_labels is Dictionary:
		effectiveness_labels = raw_labels


func _load_skills() -> void:
	var root: Dictionary = _read_json_dict(PATH_SKILLS)
	if root.is_empty():
		return

	var list_var: Variant = root.get("skills", null)
	if not (list_var is Array):
		_add_error("[%s] 缺少必要陣列欄位 'skills'" % PATH_SKILLS)
		return

	var required: PackedStringArray = [
		"id", "name_zh", "type", "category", "power", "accuracy", "mp_cost", "target", "effect"
	]
	for idx in list_var.size():
		var item_var: Variant = list_var[idx]
		var loc := "skills[%d]" % idx
		if not (item_var is Dictionary):
			_add_error("[%s] %s 必須是物件" % [PATH_SKILLS, loc])
			continue
		var entry: Dictionary = item_var
		if not _require_keys(PATH_SKILLS, loc, entry, required):
			continue

		var sid: String = str(entry["id"])
		if sid.is_empty():
			_add_error("[%s] %s 的 id 不可為空字串" % [PATH_SKILLS, loc])
			continue
		if skills.has(sid):
			_add_error("[%s] 重複的技能 ID '%s'" % [PATH_SKILLS, sid])
			continue

		var cat: String = str(entry["category"])
		if not VALID_SKILL_CATEGORIES.has(cat):
			_add_error("[%s] 技能 '%s' 的 category '%s' 無效（允許：%s）" % [
				PATH_SKILLS, sid, cat, ", ".join(VALID_SKILL_CATEGORIES)
			])
		skills[sid] = entry


func _load_items() -> void:
	var root: Dictionary = _read_json_dict(PATH_ITEMS)
	if root.is_empty():
		return

	var list_var: Variant = root.get("items", null)
	if not (list_var is Array):
		_add_error("[%s] 缺少必要陣列欄位 'items'" % PATH_ITEMS)
		return

	var required: PackedStringArray = [
		"id", "name_zh", "category", "context", "buy_price", "sell_price", "can_sell", "can_discard", "effect"
	]
	for idx in list_var.size():
		var item_var: Variant = list_var[idx]
		var loc := "items[%d]" % idx
		if not (item_var is Dictionary):
			_add_error("[%s] %s 必須是物件" % [PATH_ITEMS, loc])
			continue
		var entry: Dictionary = item_var
		if not _require_keys(PATH_ITEMS, loc, entry, required):
			continue

		var iid: String = str(entry["id"])
		if iid.is_empty():
			_add_error("[%s] %s 的 id 不可為空字串" % [PATH_ITEMS, loc])
			continue
		if items.has(iid):
			_add_error("[%s] 重複的道具 ID '%s'" % [PATH_ITEMS, iid])
			continue

		var cat: String = str(entry["category"])
		if not VALID_ITEM_CATEGORIES.has(cat):
			_add_error("[%s] 道具 '%s' 的 category '%s' 無效（允許：%s）" % [
				PATH_ITEMS, iid, cat, ", ".join(VALID_ITEM_CATEGORIES)
			])
		var ctx: String = str(entry["context"])
		if not VALID_ITEM_CONTEXTS.has(ctx):
			_add_error("[%s] 道具 '%s' 的 context '%s' 無效（允許：%s）" % [
				PATH_ITEMS, iid, ctx, ", ".join(VALID_ITEM_CONTEXTS)
			])
		if cat == "key_item" and (bool(entry["can_sell"]) or bool(entry["can_discard"])):
			_add_error("[%s] 關鍵道具 '%s' 違反 GDD 鐵則：can_sell 與 can_discard 必須為 false" % [PATH_ITEMS, iid])

		items[iid] = entry


func _load_monsters() -> void:
	var root: Dictionary = _read_json_dict(PATH_MONSTERS)
	if root.is_empty():
		return

	var list_var: Variant = root.get("monsters", null)
	if not (list_var is Array):
		_add_error("[%s] 缺少必要陣列欄位 'monsters'" % PATH_MONSTERS)
		return

	var required: PackedStringArray = [
		"id", "dex_number", "name_zh", "type", "rarity", "capturable",
		"is_boss", "base_catch_rate", "exp_yield", "base_stats", "learnset", "drops"
	]
	for idx in list_var.size():
		var item_var: Variant = list_var[idx]
		var loc := "monsters[%d]" % idx
		if not (item_var is Dictionary):
			_add_error("[%s] %s 必須是物件" % [PATH_MONSTERS, loc])
			continue
		var entry: Dictionary = item_var
		if not _require_keys(PATH_MONSTERS, loc, entry, required):
			continue

		var mid: String = str(entry["id"])
		if mid.is_empty():
			_add_error("[%s] %s 的 id 不可為空字串" % [PATH_MONSTERS, loc])
			continue
		if monsters.has(mid):
			_add_error("[%s] 重複的星靈 ID '%s'" % [PATH_MONSTERS, mid])
			continue

		var stats_var: Variant = entry["base_stats"]
		if stats_var is Dictionary:
			_require_keys(PATH_MONSTERS, "monsters.%s.base_stats" % mid, stats_var, REQUIRED_BASE_STATS)
		else:
			_add_error("[%s] 星靈 '%s' 的 base_stats 必須是物件" % [PATH_MONSTERS, mid])

		if not (entry["learnset"] is Array):
			_add_error("[%s] 星靈 '%s' 的 learnset 必須是陣列" % [PATH_MONSTERS, mid])
		if not (entry["drops"] is Array):
			_add_error("[%s] 星靈 '%s' 的 drops 必須是陣列" % [PATH_MONSTERS, mid])

		monsters[mid] = entry


func _load_shops() -> void:
	var root: Dictionary = _read_json_dict(PATH_SHOPS)
	if root.is_empty():
		return

	var list_var: Variant = root.get("shops", null)
	if not (list_var is Array):
		_add_error("[%s] 缺少必要陣列欄位 'shops'" % PATH_SHOPS)
		return

	var required: PackedStringArray = ["id", "name_zh", "owner_npc_id", "sell_rate", "tiers"]
	for idx in list_var.size():
		var item_var: Variant = list_var[idx]
		var loc := "shops[%d]" % idx
		if not (item_var is Dictionary):
			_add_error("[%s] %s 必須是物件" % [PATH_SHOPS, loc])
			continue
		var entry: Dictionary = item_var
		if not _require_keys(PATH_SHOPS, loc, entry, required):
			continue

		var shid: String = str(entry["id"])
		if shid.is_empty():
			_add_error("[%s] %s 的 id 不可為空字串" % [PATH_SHOPS, loc])
			continue
		if shops.has(shid):
			_add_error("[%s] 重複的商店 ID '%s'" % [PATH_SHOPS, shid])
			continue

		var tiers_var: Variant = entry["tiers"]
		if tiers_var is Array:
			for t_idx in tiers_var.size():
				var t_var: Variant = tiers_var[t_idx]
				if t_var is Dictionary:
					_require_keys(PATH_SHOPS, "shops.%s.tiers[%d]" % [shid, t_idx], t_var, ["tier", "required_flag", "items"])
				else:
					_add_error("[%s] shops.%s.tiers[%d] 必須是物件" % [PATH_SHOPS, shid, t_idx])
		else:
			_add_error("[%s] 商店 '%s' 的 tiers 必須是陣列" % [PATH_SHOPS, shid])

		shops[shid] = entry


# ==============================================================================
# 跨檔案 ID 關聯一致性驗證（防止打錯技能/道具/屬性 ID）
# ==============================================================================

func _validate_cross_references() -> void:
	# 1. 驗證所有技能的 type 是否存在於 type_chart.json
	for sid_var in skills.keys():
		var sid: String = str(sid_var)
		var sk: Dictionary = skills[sid]
		var stype: String = str(sk.get("type", ""))
		if not type_info.has(stype):
			_add_error("[跨表錯誤] 技能 '%s' 引用了不存在的屬性 '%s'" % [sid, stype])

	# 2. 驗證所有星靈的屬性、技能池與掉落素材 ID
	for mid_var in monsters.keys():
		var mid: String = str(mid_var)
		var mon: Dictionary = monsters[mid]
		var mtype: String = str(mon.get("type", ""))
		if not type_info.has(mtype):
			_add_error("[跨表錯誤] 星靈 '%s' 引用了不存在的屬性 '%s'" % [mid, mtype])

		var learnset_var: Variant = mon.get("learnset", [])
		if learnset_var is Array:
			for l_idx in learnset_var.size():
				var l_entry: Variant = learnset_var[l_idx]
				if not (l_entry is Dictionary) or not _require_keys(PATH_MONSTERS, "%s.learnset[%d]" % [mid, l_idx], l_entry, ["level", "skill_id"]):
					continue
				var ref_sk: String = str(l_entry["skill_id"])
				if not skills.has(ref_sk):
					_add_error("[跨表錯誤] 星靈 '%s' 的 learnset 引用了不存在的技能 '%s'" % [mid, ref_sk])

		var drops_var: Variant = mon.get("drops", [])
		if drops_var is Array:
			for d_idx in drops_var.size():
				var d_entry: Variant = drops_var[d_idx]
				if not (d_entry is Dictionary) or not _require_keys(PATH_MONSTERS, "%s.drops[%d]" % [mid, d_idx], d_entry, ["item_id", "chance"]):
					continue
				var ref_item: String = str(d_entry["item_id"])
				if not items.has(ref_item):
					_add_error("[跨表錯誤] 星靈 '%s' 的 drops 引用了不存在的道具 '%s'" % [mid, ref_item])

	# 3. 驗證所有商店上架商品 ID 是否皆存在於 items.json
	for shid_var in shops.keys():
		var shid: String = str(shid_var)
		var shop: Dictionary = shops[shid]
		var tiers_var: Variant = shop.get("tiers", [])
		if tiers_var is Array:
			for t_entry in tiers_var:
				if not (t_entry is Dictionary):
					continue
				var t_items: Variant = t_entry.get("items", [])
				if t_items is Array:
					for item_id_var in t_items:
						var ref_iid: String = str(item_id_var)
						if not items.has(ref_iid):
							_add_error("[跨表錯誤] 商店 '%s' 上架了不存在的商品 '%s'" % [shid, ref_iid])


func _require_keys(file_path: String, location: String, dict: Dictionary, required_keys: PackedStringArray) -> bool:
	var all_present := true
	for key in required_keys:
		if not dict.has(key) or dict[key] == null:
			_add_error("[%s] %s 缺少必要欄位 '%s'" % [file_path, location, key])
			all_present = false
	return all_present


func _add_error(msg: String) -> void:
	validation_errors.append(msg)
	push_error("DataManager 驗證失敗 >> " + msg)


func _print_load_report(ok: bool) -> void:
	if ok:
		print(
			"[DataManager] 全部 JSON 資料庫載入與跨表驗證通過！ | 屬性: %d | 技能: %d | 道具: %d | 星靈: %d | 商店: %d" % [
				type_info.size(), skills.size(), items.size(), monsters.size(), shops.size()
			]
		)
	else:
		printerr("============================================================")
		printerr("[DataManager] 偵測到 %d 項資料驗證錯誤，請立即修正 JSON：" % validation_errors.size())
		for i in validation_errors.size():
			printerr("  %d. %s" % [i + 1, validation_errors[i]])
		printerr("============================================================")
