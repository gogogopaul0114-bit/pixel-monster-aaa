# 美術與技術規格書（Art & Technical Specification）

- **專案代號**：Project Pixel Tamer (AAA 2D Pixel RPG)
- **文件版本**：v1.0
- **所屬階段**：Phase 0.6 美術與技術規格鎖定
- **對應前作**：對齊 `GDD_Core.md`、`World_Story.md`、`type_chart.json`、`Balance_Sheet.xlsx`

---

## 1. 顯示解析度與像素完美渲染規格（Pixel-Perfect Pipeline）

### 1.1 解析度與整數倍縮放表
| 參數項目 | 鎖定規格 | 說明 |
| :--- | :--- | :--- |
| **原生基準解析度** | **`480 × 270 px`** | 標準 16:9，兼顧精細像素表現與現代 UI 排版空間 |
| **地磚基準單位** | **`16 × 16 px`** | 畫面橫向可見 30 格、縱向約 16.875 格 |
| **1080p (FHD) 縮放** | **×4 整數倍 (`1920 × 1080`)** | 100% 滿版、零像素變形 |
| **4K (UHD) 縮放** | **×8 整數倍 (`3840 × 2160`)** | 100% 滿版、零像素變形 |
| **1440p (2K) 縮放** | **×5 整數倍 (`2400 × 1350`)** | 預設啟用整數倍置中（微細黑邊），設定頁可切換填滿 |
| **目標幀率** | **60 FPS（鎖定固定物理步長）** | 動畫基準幀率為 6～12 FPS（復古手繪感） |

### 1.2 引擎強制匯入與渲染鐵則
1. **紋理採樣（Texture Filter）**：全專案強制鎖定 `Nearest-Neighbor`（禁用 Linear/Bilinear）。
2. **Mipmaps**：全部關閉（`Generate Mipmaps = False`）。
3. **像素對齊（Pixel Snapping）**：開啟 2D 頂點與攝影機像素對齊，消除角色 8 向移動時的亞像素閃爍。
4. **檔案格式**：所有 2D 圖片素材一律為 **無損 32-bit PNG（RGBA）**，嚴禁使用 JPG。

---

## 2. 像素比率 1:1 規範（嚴禁 Mixels）與尺寸錨點總表

> **核心鐵則**：畫面中所有物件（地磚、角色、Boss、特效、UI、字體）之螢幕視覺像素大小必須嚴格一致（`1 Texel = 1 Logical Pixel`）。嚴禁對精靈進行非整數縮放（如 `1.5x`）或自由旋轉變形。

### 2.1 全資產尺寸與錨點（Pivot）規格表
| 資產類別 | 單格畫布尺寸 | 建議視覺範圍 | 腳底/對齊錨點 (x, y) | 精靈表（Sprite Sheet）排列規格 |
| :--- | :---: | :---: | :---: | :--- |
| **地圖地磚（Tileset）** | `16 × 16 px` | 滿格 | 左上 `(0, 0)` | 遵循 3×3 Auto-tile 規則，無間距（Margin 0, Spacing 0） |
| **主角與 NPC 行走圖** | `32 × 32 px` | `16 × 24 px` | 腳底 `(16, 30)` | 4 列（下/左/右/上）× 4 欄（待機/邁左/立正/邁右），配合 `12×8 px` 腳底碰撞盒 |
| **星靈地圖跟隨圖** | `32 × 32 px` | `18 × 20 px` | 腳底 `(16, 30)` | 4 列（下/左/右/上）× 4 欄，保持主角後方 20px 跟隨 |
| **星靈戰鬥圖（一般）** | `64 × 64 px` | `40 × 48 px` | 腳底 `(32, 60)` | 統一**面朝左**（我方使用時水平翻轉）；3 列：待機 4 幀 / 攻擊 4 幀 / 受擊 2 幀 |
| **Boss 戰鬥圖（奧瑞斯）** | `96 × 96 px` | `76 × 84 px` | 腳底 `(48, 90)` | 維持 1:1 像素密度擴大體積；待機 4 幀 / 攻擊 6 幀 / 蓄力 4 幀 / 受擊 2 幀 |
| **夥伴頭像 / CTB 圖示** | `32 × 32 px` | `28 × 28 px` | 中心 `(16, 16)` | 單張或打包成圖集，用於 CTB 行動條、隊伍、倉庫、圖鑑 |
| **場景互動物件（Props）** | `16×16` / `16×32` / `32×32` | 依物體比例 | 底部中心 | 寶箱（關/開 2 幀）、火把（4 幀）、石碑（熄/亮 2 幀）、恢復水晶（4 幀） |
| **技能與收服 VFX** | `48 × 48` / `64 × 64 px` | 居中特效 | 中心 | 單列橫向 6～8 幀；發光類可採純黑底 Additive 混合 |
| **戰鬥全景背景** | `480 × 270 px` | 滿版 | 左上 `(0, 0)` | 每場景拆為 `sky`（遠景天空）、`mid`（中景樹林/石柱）、`ground`（近景戰台）3 層 |
| **UI 視窗框（9-Slice）** | `24 × 24 px` | 四角各 `8×8 px` | 九宮格延展 | 對話框、選單框、提示彈窗共用統一樣式 |
| **道具與屬性圖示** | `16 × 16 px` | `14 × 14 px` | 中心 `(8, 8)` | 統一打包成單張 Atlas（`ui_atlas_items_16x16.png`） |

### 2.2 地圖 5 層深度排序規範（對齊 GDD_Core.md）
1. `Layer 0 — Ground`：底層地面（草地、泥路、石磚、水面動態幀）。
2. `Layer 1 — Ground_Deco`：地表裝飾（花叢、苔蘚、地毯、陰影貼花，無碰撞）。
3. `Layer 2 — Collision_Base`：低矮障礙物、牆面底部、河岸邊界（含碰撞盒）。
4. `Layer 3 — YSort_Entities`：主角、跟隨星靈、NPC、寶箱、樹幹、高草叢（統一依腳底錨點 Y 座標動態排序）。
5. `Layer 4 — Overhead`：樹冠頂部、屋簷、拱門上緣（永遠繪製於角色上方，製造空間立體遮擋）。

---

## 3. 色彩規範、色板鎖定與美術風格鐵則

### 3.1 鎖定全域色板：`AAP-64`
- **色板標準**：全專案所有 2D 貼圖（外部素材與 AI 生圖後製）統一收斂至 **AAP-64（64 色標準獨立遊戲色板）**，色板檔放置於 `tools/palette_aap64.gpl`。
- **區域主色分工**（對齊 `World_Story.md`）：
  - **晨露鎮**：暖草綠、原木棕、米白石磚 + 暖黃點光源。
  - **翠霧森林**：深蔭苔綠、青藍薄霧 + 金黃樹冠透光粒子。
  - **苔石古遺跡**：冷岩青灰、暗青銅 + 高飽和星脈霓虹青點光源。
- **8 大屬性 UI 識別色**（直接同步 `data/type_chart.json`）：
  - 火 `#E85D4A` ｜ 水 `#3B8BEB` ｜ 草 `#4EBA6F` ｜ 雷 `#F4C430`
  - 風 `#7AD3C8` ｜ 岩 `#A68563` ｜ 光 `#FFF2A6` ｜ 暗 `#7A5BA8`

### 3.2 像素繪製與 AI 後製 4 大鐵則
1. **Colored Dark Outline（深色染色描邊）**：角色、星靈、道具與可互動物件使用 1px 深色染色外框（如深紫/深褐/深藍），禁用死黑 `#000000`；純背景地板禁用硬描邊以凸顯主體。
2. **統一光源方向**：所有靜態貼圖高光統一來自 **左上方 45°**，陰影集中於右下方。
3. **禁止半透明柔邊（No Anti-Aliasing）**：貼圖邊緣像素透明度僅允許 `0%`（全透明）或 `100%`（不透明）；半透明光暈統一交給引擎 2D 光源與 Shader 處理。
4. **外部/AI 素材落地 SOP**：
   `取得原圖 → 去背 → Pixelover/Aseprite 降採樣至精準 1:1 網格 → 載入 AAP-64 色板 Indexed 色彩收斂 → 手修輪廓雜點並對齊腳底錨點 → 依 snake_case 命名歸檔`。

---

## 4. 檔案與資料夾命名規範（Strict `snake_case`）

### 4.1 絕對禁令
- **僅允許**：小寫英文 `a-z`、數字 `0-9`、底線 `_`。
- **嚴禁**：任何大寫字母、空白鍵、中文字元、連字號 `-`、版本字樣（如 `_final`、`_v2`）。

### 4.2 標準前綴命名規則表
| 類別 | 放置路徑 | 命名格式 | 標準範例 |
| :--- | :--- | :--- | :--- |
| 角色行走圖 | `assets/sprites/characters/` | `chr_[身分]_[名稱].png` | `chr_hero_walk.png`、`chr_npc_merchant_mira.png` |
| 星靈精靈圖 | `assets/sprites/monsters/` | `mon_[3碼編號]_[英文名]_[類型].png` | `mon_001_emberfox_battle.png`、`mon_001_emberfox_icon.png` |
| 場景互動物 | `assets/sprites/props/` | `prop_[類別]_[名稱].png` | `prop_chest_wood.png`、`prop_crystal_heal.png` |
| 地圖地磚集 | `assets/tilesets/` | `ts_[區域]_[子類].png` | `ts_town_dawnleaf.png`、`ts_indoor_common.png` |
| 戰鬥場景圖 | `assets/backgrounds/` | `bg_battle_[區域]_[層級].png` | `bg_battle_mistwood_ground.png` |
| 特效序列幀 | `assets/vfx/` | `vfx_[類別]_[名稱].png` | `vfx_atk_fire_burst.png`、`vfx_capture_orb.png` |
| UI 與圖集 | `assets/ui/` | `ui_[元件]_[名稱].png` | `ui_panel_dialog_9slice.png`、`ui_atlas_items_16x16.png` |
| 背景配樂 | `assets/audio/bgm/` | `bgm_[場景或狀態].ogg` | `bgm_town_dawnleaf.ogg`、`bgm_battle_boss.ogg` |
| 互動音效 | `assets/audio/sfx/` | `sfx_[系統]_[動作].wav` | `sfx_ui_confirm.wav`、`sfx_capture_success.wav` |
| 關卡地圖檔 | `data/maps/` | `map_[類型]_[名稱].[ext]` | `map_town_dawnleaf.tmj`、`map_wild_mistwood.tmj` |
| 著色器 | `shaders/` | `shd_[功能].gdshader/.glsl` | `shd_hit_flash.gdshader` |

---

## 5. 第一章首發素材清單總表（Master Asset Manifest）

> 本總表完整對齊 `World_Story.md`（7 張地圖、12 名 NPC、Boss 戰）與 `Balance_Sheet.xlsx`（19 商店商品、5 戰利品素材、4 關鍵道具），Phase 1～5 均先以同尺寸純色占位圖運作，Phase 6 依此表逐項替換打勾。

### 5.1 角色精靈表（`assets/sprites/characters/` — 共 11 組獨立精靈）
| 檔名 | 對應角色 | 規格 | 來源建議 | 狀態 |
| :--- | :--- | :---: | :--- | :---: |
| `chr_hero_walk.png` | 主角（含步行/跑步 4 向） | `128×128`（32×32×16） | AI 生成＋精修 | `[ ]` |
| `chr_npc_mom.png` | 主角母親・艾琳 | `128×128`（32×32×16） | 外部素材改色 | `[ ]` |
| `chr_npc_mayor_glenn.png` | 晨露鎮鎮長・格倫 | `128×128`（32×32×16） | 外部素材改色 | `[ ]` |
| `chr_npc_guard_tom.png` | 城鎮守衛・湯姆 | `128×128`（32×32×16） | 外部素材改色 | `[ ]` |
| `chr_npc_healer_sophie.png` | 藥師・蘇菲 | `128×128`（32×32×16） | AI 生成＋精修 | `[ ]` |
| `chr_npc_town_kid.png` | 村莊男孩・皮皮 | `128×128`（32×32×16） | 外部素材改色 | `[ ]` |
| `chr_npc_prof_lin.png` | 星脈學者・林博士 | `128×128`（32×32×16） | AI 生成＋精修 | `[ ]` |
| `chr_npc_researcher_kai.png` | 助理研究員・阿凱 | `128×128`（32×32×16） | 外部素材改色 | `[ ]` |
| `chr_npc_merchant_mira.png` | 雜貨商・米拉 | `128×128`（32×32×16） | AI 生成＋精修 | `[ ]` |
| `chr_npc_trainer_ranger.png` | 巡林員凱文／見習生蕾娜（2 色變體） | `128×128`（32×32×16） | 外部素材改色 | `[ ]` |
| `chr_npc_scholar_buck.png` | 考古學者・巴克 | `128×128`（32×32×16） | 外部素材改色 | `[ ]` |

### 5.2 首發 12 隻星靈素材（`assets/sprites/monsters/` — 覆蓋全部 8 屬性）
> 註：每隻一般星靈需備妥 3 檔：`*_battle.png`（64×64 序列）、`*_follow.png`（32×32 4向）、`*_icon.png`（32×32 頭像）。

| 編號 | 基礎檔名前綴 | 中文名 | 屬性 | 稀有度 / 出處 | 戰鬥圖規格 | 狀態 |
| :---: | :--- | :--- | :---: | :--- | :---: | :---: |
| 001 | `mon_001_emberfox` | 燼尾狐 | 火 | 御三家（研究所） | `64 × 64 px` | `[ ]` |
| 002 | `mon_002_droplet` | 露鰭獸 | 水 | 御三家（研究所） | `64 × 64 px` | `[ ]` |
| 003 | `mon_003_sproutail` | 芽冠松鼠 | 草 | 御三家（研究所） | `64 × 64 px` | `[ ]` |
| 004 | `mon_004_mossbug` | 苔甲蟲 | 草 | 常見（翠霧森林） | `64 × 64 px` | `[ ]` |
| 005 | `mon_005_breezowl` | 風羽鴞 | 風 | 常見（翠霧森林） | `64 × 64 px` | `[ ]` |
| 006 | `mon_006_sparkmoth` | 閃電蛾 | 雷 | 常見（翠霧森林） | `64 × 64 px` | `[ ]` |
| 007 | `mon_007_puddlefrog` | 溪紋蛙 | 水 | 常見（翠霧森林） | `64 × 64 px` | `[ ]` |
| 008 | `mon_008_duskbat` | 暮影蝠 | 暗 | 罕見（森林深處／遺跡） | `64 × 64 px` | `[ ]` |
| 009 | `mon_009_pebblepup` | 碎岩犬 | 岩 | 常見（苔石古遺跡） | `64 × 64 px` | `[ ]` |
| 010 | `mon_010_glimwisp` | 輝光靈 | 光 | 罕見（苔石古遺跡） | `64 × 64 px` | `[ ]` |
| 011 | `mon_011_cinderlynx` | 炎紋猞猁 | 火 | 稀有（遺跡稀有出沒） | `64 × 64 px` | `[ ]` |
| 012 | `mon_012_auris_golem` | 裂岩魔像・奧瑞斯 | 岩 | Ch.1 Boss（共鳴聖壇） | **`96 × 96 px`** | `[ ]` |

### 5.3 地磚、場景物件與戰鬥背景（`tilesets/`、`props/`、`backgrounds/`）
| 檔名 | 內容描述 | 規格 | 狀態 |
| :--- | :--- | :---: | :---: |
| `ts_town_dawnleaf.png` | 晨露鎮草地、石磚道、木屋建築、圍欄、花圃、水流 | `16×16` 網格 | `[ ]` |
| `ts_indoor_common.png` | 主角家、研究所、雜貨舖通用木地板、牆壁、貨架、實驗台、床鋪 | `16×16` 網格 | `[ ]` |
| `ts_wild_mistwood.png` | 翠霧森林濃草、高草叢、林間小徑、巨樹、溪流、祭壇石階 | `16×16` 網格 | `[ ]` |
| `ts_wild_ruins.png` | 苔石遺跡洞壁、裂縫石板、星脈發光紋路、封印巨門、聖壇地面 | `16×16` 網格 | `[ ]` |
| `prop_atlas_interactive.png` | 寶箱（關/開）、路燈、火把、共鳴石碑（熄/亮）、恢復水晶、倉庫終端機、互動氣泡 `!` | `16×16` / `16×32` / `32×32` | `[ ]` |
| `bg_battle_mistwood_[sky/mid/ground].png` | 翠霧森林 3 層視差戰鬥背景 | `480 × 270 px` ×3 | `[ ]` |
| `bg_battle_ruins_[sky/mid/ground].png` | 苔石古遺跡 3 層視差戰鬥背景 | `480 × 270 px` ×3 | `[ ]` |
| `bg_battle_sanctum_[sky/mid/ground].png` | 共鳴聖壇 Boss 戰專屬 3 層視差背景 | `480 × 270 px` ×3 | `[ ]` |

### 5.4 特效序列幀與 UI 圖集（`vfx/`、`ui/`、`fonts/`）
| 檔名 | 內容描述 | 規格 | 狀態 |
| :--- | :--- | :---: | :---: |
| `vfx_atk_[8大屬性].png` | 火/水/草/雷/風/岩/光/暗 各 1 組代表攻擊序列幀（共 8 檔） | `64×64 px` × 6～8 幀 | `[ ]` |
| `vfx_status_heal_buff.png` | 治療光點、能力上升/下降箭頭、中毒/麻痺/睡眠粒子 | `48×48 px` 序列 | `[ ]` |
| `vfx_capture_orb.png` | 封印器飛行、吸收光束、三段搖晃、收服星芒爆發 | `48×48 px` 序列 | `[ ]` |
| `ui_panel_9slice.png` | 對話框、主選單、戰鬥指令框、確認彈窗 9-Slice 套件 | `24×24 px` 組件 | `[ ]` |
| `ui_hud_battle.png` | HP 血條（綠/黃/紅）、經驗條、CTB 行動條底框、選中游標 | 像素圖集 | `[ ]` |
| `ui_atlas_types_16x16.png` | 8 大屬性圓形/菱形徽章（依 `type_chart.json` `icon_index 0..7` 排列） | `128 × 16 px`（8×1） | `[ ]` |
| `ui_atlas_items_16x16.png` | 完整 28 個道具圖示（19 商店商品＋5 戰利品素材＋4 關鍵道具，8×4 網格預留 4 格） | `128 × 64 px`（8×4） | `[ ]` |
| `font_cubic_11.ttf` | 繁體中文點陣字體（Cubic 11 俐方體，11px 原生點陣無抗鋸齒） | `.ttf` / `.woff2` | `[ ]` |

### 5.5 音訊清單（`assets/audio/bgm/` & `sfx/`）
- **BGM（`.ogg` 44.1kHz、-14 LUFS、無縫循環，共 6 首）**：
  1. `bgm_title_theme.ogg`（標題主選單）
  2. `bgm_town_dawnleaf.ogg`（晨露鎮與室內共用輕快版）
  3. `bgm_shop_mira.ogg`（雜貨舖俏皮節奏）
  4. `bgm_wild_mistwood.ogg`（翠霧森林探險）
  5. `bgm_wild_ruins.ogg`（苔石遺跡神秘氛圍）
  6. `bgm_battle_wild.ogg`（一般野戰與訓練家）＋ `bgm_battle_boss.ogg`（裂岩魔像 Boss 戰）
- **SFX（`.wav` 44.1kHz、Trimmed，共 20 個核心音效）**：
  - UI 類（5）：`sfx_ui_move`、`sfx_ui_confirm`、`sfx_ui_cancel`、`sfx_ui_open_menu`、`sfx_ui_coin_buy`
  - 探索類（5）：`sfx_step_grass`、`sfx_step_stone`、`sfx_door_open`、`sfx_chest_open`、`sfx_heal_jingle`
  - 戰鬥與收服類（10）：`sfx_battle_start`、`sfx_atk_normal`、`sfx_atk_super`、`sfx_atk_weak`、`sfx_atk_crit`、`sfx_orb_throw`、`sfx_orb_shake`、`sfx_capture_success`、`sfx_capture_fail`、`sfx_level_up`

---

## 6. 必備 2D Shader 技術規格清單（`shaders/`）

| Shader ID | 觸發時機 | 核心技術參數 |
| :--- | :--- | :--- |
| `shd_hit_flash` | 戰鬥受擊瞬間 | `flash_amount (0.0~1.0)`，受擊閃純白 80ms 搭配 60ms Hit-Stop |
| `shd_day_night_grade` | 探索地圖日夜循環 | 清晨/正午/黃昏/夜晚 4 組柔和色溫 Tint（夜晚仍保高可讀性） |
| `shd_battle_wipe` | 遇敵進戰轉場 | 像素方塊遮罩溶解或漩渦過渡（0.45 秒完成，嚴格對齊像素網格） |
| `shd_water_ripple` | 森林溪流與城鎮水池 | 依時間軸做 1px 階梯狀水平位移，避免亞像素模糊 |

---

## 7. Phase 0.6 驗收標準（DoD）自檢清單

- [x] 原生解析度鎖定為 `480 × 270 px`（16:9），1080p（×4）與 4K（×8）完美整數倍縮放。
- [x] 地磚（`16×16 px`）、角色（`32×32 px`）、星靈（`64×64 px`）與 Boss（`96×96 px`）全面確立 **1:1 像素比率規範（零 Mixels）** 與腳底錨點標準。
- [x] 全域鎖定 `AAP-64` 64 色板、深色染色描邊、左上 45° 光源與繁體點陣字體規範。
- [x] 檔名命名嚴格鎖定全小寫 `snake_case` 前綴規則，無中文、空格與大寫。
- [x] 第一章首發素材清單總表完整盤點完畢，與 `World_Story.md`、`type_chart.json`、`Balance_Sheet.xlsx` 100% 一對一對應。