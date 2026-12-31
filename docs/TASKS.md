# TASKS.md — 音律工坊 · SonicCraft 任務與進度交接檔

> 追蹤目前開發階段與下一步待辦事項，方便跨對話或多人協作交接。

## 目前狀態
- **專案名稱**：音律工坊 · SonicCraft（`https://github.com/sys9712/SonicCraft`）
- **階段**：Phase 1 MVP 程式碼與單元測試已完成，已建立 Public GitHub 與可勾選平台的 GitHub Actions 編譯流程；待補真實 `ffmpeg` 端對端驗證與隨 App 打包二進位檔。
- **最新完成**：
  - 建立 Flutter Desktop 三平台專案與 Dark Studio UI（`shadcn_ui` + `window_manager 0.7.2` + `desktop_drop 0.9.2`）。
  - 實作核心模型、服務層與兩大 MVP 工具（通過 `dart format .`、`flutter analyze` 0 issues、`flutter test` 6/6）。
  - 完成品牌更新「音律工坊 · SonicCraft」、`README.md`、`.github/workflows/build.yml` 與 `docs/` 全文件同步。

## Phase 1：核心 MVP（基礎設施與兩大核心工具）
- [x] 建立 Flutter Desktop 專案骨架與側邊欄工具導覽框架
- [x] 整合跨平台 `ffmpeg` / `ffprobe` 執行路徑解析（`BinaryLocator`）
- [x] 實作 `LogService`（自動產生 `logs/YYYY-MM-DD_HHMMSS.log`）
- [x] 實作 `SessionService`（`task_session.json` 原子狀態快照與重啟復原偵測）
- [x] 實作 `TaskEngine`（動態 CPU 併發池 + `nice -n 10` / `cmd /c start "" /BELOWNORMAL`）
- [x] 實作 **工具 1：音量平均化**（保留 ID3/封面、覆蓋原檔安全替換 / 另存目錄）
- [x] 實作 **工具 2：MP3 合併與時間軸**（多種排序、手動拖曳、UTF-8 無 BOM `list.txt`、`HH:MM:SS 檔案名稱` 輸出）
- [x] 在合併工具加入選用核取方塊：「合併時順便平均各檔音量」
- [x] 建立 GitHub Public 儲存庫 `SonicCraft` 與可勾選平台編譯 Workflow（含 `macos_runner` 選項與 SVG 向量圖示）
- [x] 新增系統設定頁、10 種介面主題切換、介面字型大小調整（`11`～`17 px`）
- [x] 新增 `ffmpeg` / `ffprobe` 啟動自動偵測、版本顯示、手動選取目錄與自動安裝
- [x] 新增點擊清單列查看 MP3 完整資訊視窗與目標響度 `?` 說明對話框
- [x] 新增「編碼與繁簡修正」獨立工具（非 UTF-8 轉 UTF-8 + OpenCC 簡轉繁）並整合至平均化／合併工具
- [x] 新增縮至系統匣與即時進度顯示（透過既有 `nativeapi` `TrayIcon`）
- [ ] 使用真實 `ffmpeg` / `ffprobe` 進行端對端實測（含封面保留、章節誤差 < 1 秒、強制中斷續傳）
- [ ] 隨各平台發布包打包靜態 `ffmpeg` / `ffprobe`（含 macOS 執行權限與簽署）

## Phase 2：後續擴充工具（待排程）
- [ ] **合併工具進階選項：插入固定秒數空白（靜音）**
- [ ] **影片批次抽音訊轉 MP3**（`.mp4` / `.mkv` / `.mov`）
- [ ] **簡易降噪與人聲增強**（高通/低通濾波與 `afftdn`）
- [ ] ID3 標籤批次編輯與 Big5/GBK 亂碼修復（轉 UTF-8）
- [ ] 檔案健檢與壞檔掃描
- [ ] 自動偵測靜音分割（適用有聲書 / 錄音檔）
- [ ] 頭尾靜音自動裁切
- [ ] 無損剪輯與淡入／淡出
- [ ] 音質規格批次轉換（Bitrate / Sample Rate）
- [ ] 變速不變調（`atempo`）

## 交接備註
- 下一步建議：先在 GitHub Actions 試跑勾選編譯確認三平台可順利產出，並補真實 MP3 端對端測試；若之後要將內部 Dart package `mp3_toolbox` 也改名為 `soniccraft`，請在具備 macOS / Xcode 的環境一併驗證 `.pbxproj`。
- 提醒：Google Drive 原始資料夾中原本存在兩份同名 `TASKS.md`（新版 2.0 KB 已更新，舊版 1.5 KB 保留未刪除供你自行確認是否清理）。
