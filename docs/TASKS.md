# TASKS.md — 音律工坊 · SonicCraft 任務與進度交接檔

> 追蹤目前開發階段與下一步待辦事項，方便跨對話或多人協作交接。

## 目前狀態
- **專案名稱**：音律工坊 · SonicCraft（`https://github.com/sys9712/SonicCraft`）
- **最新功能提交**：`9491135`（`main`）
- **驗證狀態**：`dart format .`、`flutter analyze`（`No issues found!`）、`flutter test`（**21/21 passed**）；macOS GitHub Actions（`macos-15-intel`）已通過（Run `#52785004299`）；Linux x64 release 隨本次同步建置更新至 Google Drive。
- **階段**：Phase 1 核心功能、系統設定、編碼／日文亂碼修復、單一實體鎖定、暫存檔自動清理、可選資料夾名稱修正與 Phase 2 三項擴充工具皆已完成；待補真實 `ffmpeg` 端對端實測與隨 App 打包二進位檔。

## Phase 1：核心功能與體驗完善
- [x] 建立 Flutter Desktop 專案骨架與側邊欄工具導覽框架
- [x] 整合跨平台 `ffmpeg` / `ffprobe` 執行路徑解析（`BinaryLocator`）
- [x] 實作 `LogService`（自動產生 `logs/YYYY-MM-DD_HHMMSS.log`）
- [x] 實作 `SessionService`（`task_session.json` 原子狀態快照與重啟復原偵測）
- [x] 實作 `TaskEngine`（動態 CPU 併發池 + `nice -n 10` / `cmd /c start "" /BELOWNORMAL`）
- [x] 實作 **工具 1：音量平均化**（保留 ID3/封面、覆蓋原檔安全替換 / 另存目錄）
- [x] 實作 **工具 2：MP3 合併與時間軸**（多種排序、手動拖曳、UTF-8 無 BOM `list.txt`、`HH:MM:SS 檔案名稱` 輸出）
- [x] 在合併工具加入選用核取方塊：「合併時順便平均各檔音量」
- [x] 建立 GitHub Public 儲存庫 `SonicCraft` 與可勾選平台編譯 Workflow（預設 `macos-15-intel` + 官方 SVG 向量圖示）
- [x] 新增系統設定頁、返回上一頁按鈕、介面字型大小調整（`11`～`17 px`）
- [x] 擴充介面主題至 **15 種（8 暗色 / 7 亮色，3 × 5 網格）**，移除 `rose_dusk`
- [x] 音訊引擎升級：啟動偵測、版本顯示、手動目錄、修復 Linux 自動安裝卡死、新增「檢查更新」（獨立置右）與正確按鈕啟停狀態
- [x] 新增點擊清單列查看 MP3 完整資訊視窗與目標響度 `?` 說明對話框
- [x] 實作 **工具 3：編碼與繁簡修正**（Big5/GBK/Latin-1 + 日文 Shift_JIS/EUC-JP/CP1252 + 雙重亂碼修復 + OpenCC 簡轉繁，並整合至平均化／合併工具）
- [x] 另存輸出加寬下拉選單並預設保留原始資料夾結構（**包含所選根目錄層級**）；編碼選項集中至設定頁，主頁顯示可點擊狀態標籤
- [x] 實作單一程式實體鎖定（`SingleInstanceService`：loopback 喚醒 socket + OS `FileLock.exclusive`）
- [x] 新增縮至系統匣與即時進度顯示（`nativeapi` `TrayIcon`）
- [x] 統一「`清空清單`」與「`停止任務`／`停止目前任務`」，清空或取消時同步更新項目狀態、底部狀態列、進度條（取消為 warning 色）、日誌與系統匣
- [x] 強化中斷／重跑完成後自動清理暫存檔（`*.tmp.mp3` 及確認目標健全後的 `*.bak`）
- [x] 新增可選「資料夾名稱中／日亂碼修復與簡轉繁」（設定頁開關、另存結構逐層轉換、「編碼與繁簡修正」頁由深至淺安全重命名）
- [ ] 使用真實 `ffmpeg` / `ffprobe` 進行端對端實測（含封面保留、章節誤差 < 1 秒、真實任務中止、強制中斷續傳）
- [ ] 在具備桌面環境的實機目視確認 3 × 5 主題網格、按鈕啟停態與系統匣互動
- [ ] 隨各平台發布包打包靜態 `ffmpeg` / `ffprobe`（含 macOS 執行權限與簽署）

## Phase 2：擴充工具
- [x] **合併工具進階選項：插入固定秒數空白（靜音）**（`0` / `0.5` / `1` / `2` / `3` / `5` 秒，時間軸精準累加）
- [x] **影片批次抽音訊轉 MP3**（`.mp4` / `.mkv` / `.mov` / `.avi` / `.webm` / `.flv` / `.m4v` / `.wmv`）
- [x] **簡易降噪與人聲增強**（輕量降噪 / 人聲清晰化 / 強力降噪，高通/低通濾波與 `afftdn`）
- [ ] ID3 標籤批次編輯器
- [ ] 檔案健檢與壞檔掃描
- [ ] 自動偵測靜音分割（適用有聲書 / 錄音檔）
- [ ] 頭尾靜音自動裁切
- [ ] 無損剪輯與淡入／淡出
- [ ] 音質規格批次轉換（Bitrate / Sample Rate）
- [ ] 變速不變調（`atempo`）

## 交接備註
- `lib/app/theme.dart` 第 49 行註解仍寫舊的「10 種主題預設」，下次動到主題時可順手同步。
- 提醒：Google Drive 原始資料夾中存在兩份同名 `TASKS.md`（新版已持續更新，舊版 1.5 KB 保留未刪除供自行確認清理）。
- 若之後要將內部 Dart package `mp3_toolbox` 改名為 `soniccraft`，請在具備 macOS / Xcode 的環境一併驗證 `.pbxproj`。
