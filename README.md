# 星運兵團小瑪莉（Starluck Mary ATB）— Godot 4 跨平台專案骨架

本專案為 **PC（Steam / itch.io）＋ Mobile（iOS / Android）** 共用單一程式碼庫的 Godot 4.3+ 資料驅動專案骨架。

## 開啟方式
1. 下載 **Godot 4.3+ Standard (GDScript)**。
2. 開啟專案管理器 → 匯入 `project.godot` → 直接按 `F5` 執行 `scenes/Main.tscn`。
3. 拖曳視窗寬度即可測試 **9:16 手機單手模式** 與 **PC 寬螢幕三欄模式** 自動切換（由 `scripts/ui/ResponsiveLayout.gd` 控制）。

## 資料驅動與 DLC 擴充方式
所有兵種、主角天賦樹、8 種魔導具、主人裝備與超進化、敵人行為皆定義在 `data/*.json`：
- 新增兵種／神話融合：直接編輯 `data/units.json`。
- 新增主角天賦第四分支：直接編輯 `data/hero_talents.json` 並在 `ATBBattleEngine.cast_hero_art()` 新增對應分支。
- 新增魔導具：編輯 `data/gadgets.json` 並在 `WheelEngine.gd` 掛載觸發邏輯。
- 商業化 DLC 更新：可將 DLC 內容打包為獨立 `.pck` 檔案，透過 `ProjectSettings.load_resource_pack()` 載入並呼叫 `GameData.reload_all()` 即時合併。
