# 星運兵團小瑪莉（Starluck Mary ATB）— Godot 4 手機優先跨平台專案

本專案為 **Mobile-First（iOS / Android 9:16 單手操作）** 並支援 **PC（Steam / itch.io）** 寬螢幕響應式的 Godot 4.3+ 資料驅動肉鴿（Roguelite）專案。

## 核心功能一覽
- **完整單手流程**：🏛️ 局外大廳（`🌳天賦樹` / `👑主人裝備合成進化` / `🔮8大魔導具選配` / `⚔️兵種升級` / `🪙機台改裝` + 3 難度 + 標準 6F／無盡爬塔／每日挑戰）→ 🗺️ 遠征路線圖 → 🎰 即時 ATB 小瑪莉戰鬥 → 🎁 戰後三選一／🛒 商店／🔥 營火 → 🏆 結算代幣。
- **手機實機體驗**：
  - `scripts/ui/MobileSafeArea.gd`：自動偵測 iPhone 動態島／劉海、Android 挖孔與底部手勢條安全區。
  - `scripts/autoload/AudioManager.gd`：免外部音檔的程式化街機合成音效（轉盤滴答、投幣、召喚、必殺、主角奧義、中獎）＋ Android/iOS 觸控震動回饋（`Input.vibrate_handheld`）。
  - `project.godot`：鎖定直向（Portrait `720×1280`）、開啟 `emulate_touch_from_mouse`、行動版 Vulkan/Mobile 渲染與 ETC2/ASTC 貼圖壓縮。

## 在 Godot 4 編輯器快速試玩
1. 下載 **Godot 4.3+ Standard (GDScript)**。
2. 開啟專案管理器 → 匯入 `project.godot` → 按 `F5` 直接執行 `scenes/Main.tscn`。
3. 拖曳視窗寬度可測試 **9:16 手機單手模式** 與 **PC 寬螢幕三欄模式** 自動切換（由 `scripts/ui/ResponsiveLayout.gd` 控制）。

---

## 📱 Android APK 實機測試與 Google Play AAB 打包
專案已內建 `export_presets.cfg`（含 `permissions/vibrate=true`、`arm64-v8a`、Android SDK 24–34）：
1. 在 Godot 4 選單列點選 **編輯器 (Editor) → 管理匯出範本 (Manage Export Templates)**，下載對應版本範本。
2. 安裝 Android SDK（Android Studio）與 OpenJDK 17，在 **編輯器設定 → 匯出 → Android** 填入 Android SDK 路徑與 Debug Keystore。
3. 點選 **專案 (Project) → 匯出 (Export) → Android (APK / AAB)**：
   - **實機測試**：直接點擊「匯出專案」輸出 `builds/android/StarluckMaryATB.apk`，或透過 USB 開啟偵錯後點擊右上角 Android 圖示一鍵部署至手機。
   - **上架 Google Play**：將 `Gradle Build → Export Format` 改為 `Export AAB`，並填入你的正式 Release Keystore（**切勿將 `.keystore`/`.jks` 提交至 Git**）。

## 🍎 iOS Xcode 打包與 TestFlight / App Store
1. 在 macOS 上安裝 Xcode 與 Godot 4.3+ 匯出範本。
2. 點選 **專案 (Project) → 匯出 (Export) → iOS (Xcode Project)**，填入你的 `App Store Team ID` 與 `Bundle Identifier`（預設 `com.starluck.maryatb`）。
3. 匯出 `builds/ios/StarluckMaryATB.xcodeproj` 後用 Xcode 開啟，選擇 Signing Team 即可直接編譯安裝到 iPhone 實機或 Archive 上傳 TestFlight。

---

## 資料驅動與 DLC 擴充方式
所有兵種、主角天賦樹、8 種魔導具、主人裝備與超進化、敵人行為皆定義在 `data/*.json`：
- 新增兵種／神話融合：編輯 `data/units.json`。
- 新增主角天賦分支：編輯 `data/hero_talents.json` 並在 `ATBBattleEngine.cast_hero_art()` 新增對應分支。
- 新增魔導具：編輯 `data/gadgets.json` 並在 `ATBBattleEngine.use_gadget()` 掛載觸發邏輯。
- 商業化 DLC 更新：將 DLC 內容打包為獨立 `.pck`，透過 `ProjectSettings.load_resource_pack()` 載入並呼叫 `GameData.reload_all()` 即時合併。
