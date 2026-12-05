# 世界觀與第一章主線大綱（World & Story Outline）

- **專案代號**：Project Pixel Tamer (AAA 2D Pixel RPG)
- **文件版本**：v1.0
- **所屬階段**：Phase 0.2 世界觀與主線大綱（試玩版／第一章範圍）
- **對應規格**：對齊 `docs/GDD_Core.md` v1.0 之五大系統與 WorldFlags 機制

---

## 1. 世界觀設定（Worldbuilding）

### 1.1 世界背景
故事發生於被古老能量脈絡「**星脈（Aether Veins）**」滋養的奇幻大陸——**艾瑟爾（Aetheris）**。大地上棲息著能與元素共鳴的奇幻生物「**星靈（Astrals）**」，對應火、水、草、雷、風、岩、光、暗八大屬性。人類中的「**馭靈師（Tamers）**」透過特製的**封印器（Capture Orbs）**與星靈締結平等契約，共同生活與冒險。

### 1.2 第一章衝突核心
近期，位於邊境「翠霧溪谷」深處的古代石造遺跡傳出異常的星脈脈衝，導致原本和平的野生星靈陷入狂躁並襲擊商隊。身為剛滿見習資格的新人馭靈師，主角將從家鄉**晨露鎮**出發，收服並培育夥伴、深入翠霧森林與苔石古遺跡，查明並平息星脈暴走的源頭。

### 1.3 視覺與音訊氛圍定調
| 區域 | 色彩基調 | 氛圍與光影重點 |
| :--- | :--- | :--- |
| **晨露鎮** | 暖翠綠、原木棕、白石磚 | 溫馨田園、夜晚路燈暖黃點光源、柔和木吉他與長笛 BGM |
| **翠霧森林** | 濃蔭深綠、金黃光束、薄霧藍 | 樹冠透光、飄浮光塵與落葉粒子、輕快探險風 BGM |
| **苔石古遺跡** | 冷岩灰、青銅鏽、霓虹星脈青 | 幽暗洞窟與發光符文水晶點光源、神秘低沉電音弦樂 BGM |

---

## 2. 第一章地圖規格與區域連通草圖（World Map Graph）

### 2.1 地圖清單與難度曲線（總計 7 張圖）
| Map ID | 地圖名稱 | 空間類型 | 夥伴跟隨 | 遇敵等級 | 核心功能與關鍵物件 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `map_indoor_home` | 主角家 | 室內 | 收回 | 無 | 開場出生點、床鋪（可休息補血） |
| `map_town_dawnleaf` | 晨露鎮 | 城鎮室外 | 顯示 | 無 | 主城樞紐、鎮長廣場、告示牌、治療水晶（預設復活點） |
| `map_indoor_lab` | 星脈研究所 | 室內 | 收回 | 無 | 領取初始夥伴、**夥伴倉庫終端機（Box）**、圖鑑支線 |
| `map_indoor_shop` | 晨露雜貨舖 | 室內 | 收回 | 無 | 道具買賣商店（依 `WorldFlags` 分三階解鎖） |
| `map_wild_mistwood` | 翠霧森林 | 野外生態區 1 | 顯示 | Lv. 3–6 | 高草叢遇敵、2 名見習訓練家、3 個寶箱（含支線草藥籃）、共鳴碎片祭壇 |
| `map_wild_ruins_outer` | 苔石古遺跡・外層 | 野外生態區 2 | 顯示 | Lv. 7–10 | 洞窟暗雷、2 座共鳴開關石碑、2 個寶箱、考古營地、戰前恢復水晶 |
| `map_wild_ruins_sanctum` | 苔石古遺跡・共鳴聖壇 | Boss 專屬區 | 顯示 | 僅 Boss | 第一章 Boss「裂岩魔像・奧瑞斯（Lv. 12）」、淨化星脈核心 |

### 2.2 區域連通草圖（World Map Graph）

```mermaid
flowchart TB
    subgraph TOWN["初始城鎮區（安全區 / 無遇敵）"]
        HOME["map_indoor_home<br/>主角家（開場起點）"]
        PLAZA["map_town_dawnleaf<br/>晨露鎮廣場<br/>★ 預設治療復活點"]
        LAB["map_indoor_lab<br/>星脈研究所<br/>★ 領取首寵 / 夥伴倉庫終端機"]
        SHOP["map_indoor_shop<br/>晨露雜貨舖<br/>★ 商店（隨旗標解鎖）"]
    end

    subgraph WILD1["野外生態區 1（Lv. 3–6）"]
        FOREST["map_wild_mistwood<br/>翠霧森林<br/>• 高草叢暗雷遇敵<br/>• 支線寶箱：遺失的草藥籃<br/>• 主線目標：共鳴碎片"]
    end

    subgraph WILD2["野外生態區 2（Lv. 7–12）"]
        RUINS_OUT["map_wild_ruins_outer<br/>苔石古遺跡・外層<br/>• 洞窟暗雷遇敵 / 雙石碑開關<br/>• 支線：考古學者委託<br/>• 戰前恢復水晶"]
        SANCTUM["map_wild_ruins_sanctum<br/>共鳴聖壇<br/>★ Ch.1 Boss：裂岩魔像・奧瑞斯 (Lv.12)"]
    end

    HOME <-->|"大門傳送點"| PLAZA
    LAB <-->|"研究所門"| PLAZA
    SHOP <-->|"商店門"| PLAZA

    PLAZA <-->|"東出口<br/>需旗標: flag_got_starter"| FOREST
    FOREST <-->|"北側封印石門<br/>需道具: 古遺跡鑰匙石"| RUINS_OUT
    RUINS_OUT <-->|"聖壇巨門<br/>需旗標: flag_ruins_pillars_lit"| SANCTUM