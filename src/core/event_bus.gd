@warning_ignore_start("unused_signal")
extends Node
## 全域事件匯流排（Autoload: EventBus）
## 設計原則：
## 1. 本腳本「只宣告 signal，不撰寫任何遊戲邏輯」，保持零依賴。
## 2. 所有系統模組（探索、戰鬥、背包、隊伍、商店、UI）不得直接互相引用，
##    一律透過 EventBus 發送（emit）與訂閱（connect）訊號溝通。

# ==============================================================================
# 一、全局狀態與資源變動（主要由 GameState 發送，UI / 任務系統訂閱）
# ==============================================================================
signal gold_changed(new_amount: int, delta: int)
signal inventory_changed(item_id: String, new_quantity: int, delta: int)
signal inventory_full_rejected(item_id: String, attempted_amount: int)
signal party_changed()
signal storage_box_changed()
signal monster_sent_to_box(monster_data: Dictionary)
signal party_action_rejected(reason: String)
signal world_flag_changed(flag_id: String, value: Variant)
signal quest_updated(quest_id: String, status: String, step: int)
signal dex_updated(species_id: String, status: String)
signal game_state_reset()
signal game_state_loaded()

# ==============================================================================
# 二、探索世界與場景互動（Phase 2 / Phase 5 使用）
# ==============================================================================
signal map_change_requested(target_map_id: String, spawn_id: String)
signal map_changed(map_id: String, spawn_id: String)
signal interaction_prompt_changed(is_visible: bool, label: String, world_pos: Vector2)
signal dialogue_requested(dialogue_id: String, speaker_npc_id: String)
signal dialogue_finished(dialogue_id: String)
signal shop_requested(shop_id: String)
signal storage_box_requested()
signal heal_party_requested(heal_point_id: String)

# ==============================================================================
# 三、戰鬥與夥伴收服（Phase 3 使用）
# ==============================================================================
signal battle_requested(encounter_data: Dictionary)
signal battle_started(encounter_data: Dictionary)
signal battle_ended(result: String, rewards: Dictionary)
signal player_wiped_out(respawn_point_id: String, gold_lost: int)

# ==============================================================================
# 四、介面通知、系統控制與視聽演出（Phase 4 ~ Phase 7 使用）
# ==============================================================================
signal toast_requested(message: String, category: String)
signal ui_panel_toggle_requested(panel_name: String)
signal autosave_requested(reason: String)
signal camera_shake_requested(intensity: float, duration: float)
signal bgm_change_requested(bgm_id: String, fade_seconds: float)
signal sfx_play_requested(sfx_id: String)
