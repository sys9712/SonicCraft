# TASKS.md — 音律工坊 · SonicCraft 任務與進度交接檔

> 追蹤目前開發階段與已完成／未完成事項，每次交付皆同步更新。

## 目前狀態
- **專案名稱**：音律工坊 · SonicCraft（`https://github.com/sys9712/SonicCraft`）
- **目前階段**：**Wave 1（介面體驗與互動升級）已完成**，待進入 Wave 2
- **驗證狀態**：`dart format .`、`flutter analyze`（`No issues found!`）、`flutter test`（**24/24 passed**）；macOS GitHub Actions（`macos-15-intel`）已通過（Run `#52785004299`）；前一版 Linux x64 release 已上傳至 Google Drive（Wave 1 尚未重編）。

---

## 已完成：Phase 1 + Phase 2 核心功能
- [x] 建立 Flutter Desktop 專案骨架與 `shadcn_ui` Studio 細邊框 UI
- [x] `BinaryLocator`（偵測、版本、手動目錄、Linux `apt-get` 卡死修復、獨立置右「檢查更新」與按鈕啟停狀態、`resolveFfplay`）
- [x] `LogService`（`logs/YYYY-MM-DD_HHMMSS.log`）與 `SessionService`（原子讀寫、崩潰復原、`.tmp.mp3`／安全 `.bak` 自動清理）
- [x] `TaskEngine`（動態 CPU 併發池、`nice -n 10` / `cmd /c start "" /BELOWNORMAL`、取消狀態同步與單項／整批暫存清理）
- [x] **工具 1：音量平均化**（EBU R128、保留 ID3/封面、`?` 響度說明、安全覆蓋／保留根目錄另存）
- [x] **工具 2：MP3 合併與時間軸**（自然排序、拖曳排序、間隔靜音 `0`～`5s`、`HH:MM:SS` 章節 `.txt`、UTF-8 無 BOM `list.txt`）
- [x] **工具 3：編碼與繁簡修正**（中文 `Big5`/`GBK`/`Latin-1`、日文 `Shift_JIS`/`EUC-JP`/`CP1252`、雙重亂碼、OpenCC 簡轉繁、可選資料夾名稱修正由深至淺更名）
- [x] **工具 4：影片批次抽音訊轉 MP3**（8 種影片格式、`128`～`320 kbps`）
- [x] **工具 5：簡易降噪與人聲增強**（輕量降噪 / 人聲清晰化 / 強力降噪）
- [x] 設定頁（返回上一頁鍵、**15 種主題 3×5**、字型 `11`～`17 px`、編碼/輸出/系統匣偏好）
- [x] 單一程式實體鎖定（`SingleInstanceService`）、系統匣常駐即時進度、清單點擊檢視完整媒體資訊
- [x] 統一「`清空清單`」與「`停止任務`／`停止目前任務`」並完整同步狀態列、進度條、日誌與系統匣

## 已完成：Wave 1（介面體驗與互動升級）
- [x] **左選單色條與 Hover 微互動**（`SidebarNavItem`：高對比 `accent` 3.5px 圓角色條 vs `accentSoft` + 淡邊框選中底色；Hover 時底色淡入、圖示與文字右移 3px 並預覽較短半透明色條）
- [x] **左選單可捲動與可折疊分組**（`核心處理` / `整理與修正` / `擴充轉換`）＋ **檔案數徽章與執行中脈動小圓點**
- [x] **清單搜尋／篩選列與欄位排序**（`ListFilterToolbar`：檔名／標籤搜尋、原始順序／檔名／大小／時長／狀態排序；合併頁搜尋時自動停用拖曳以免打亂索引）
- [x] **清單 Play 試聽按鈕 + 迷你播放狀態列**（`AudioPreviewService` 優先呼叫 `ffplay`，缺失時自動退回系統預設播放器並提示）
- [x] **完成後「開啟輸出資料夾」快捷按鈕**（`BottomTaskBar` + `PathUtils.openFolderInExplorer`）
- [x] **記住上次參數設定**（`AppSettings` 持久化目標響度、輸出方式與目錄、合併間隔與前置平均化、影片位元率、降噪預設）
- [x] **基礎快捷鍵與技術債清理**（`Ctrl/Cmd+O` 開檔、`Esc` 停止試聽／關閉對話框；修正 `lib/app/theme.dart` 第 49 行舊註解為 15 種主題）

---

## 尚未完成（待實作／待驗證）

### Wave 1 剩餘微項
- [ ] 清單列選取高亮狀態與 `Delete` 鍵移除選取項快捷鍵
- [ ] 有檔案時的浮動全視窗拖曳提示條（目前僅邊框亮色與空狀態文字變化）

### Wave 2：整理、健檢與轉碼工具 — 尚未開始
- [ ] **ID3 標籤批次編輯器**（批次改專輯／演出者／年份／曲目編號、從檔名自動解析曲名／曲目編號、批次套用專輯封面圖；預設另存保留根目錄）
- [ ] **檔案健檢與壞檔掃描**（無法解碼／0 位元組／時長異常／截斷，支援匯出 TXT/CSV 報告；預設不含重複檔雜湊）
- [ ] **音質規格批次轉換**（Bitrate / Sample Rate / 單雙聲道；預設另存保留根目錄）

### Wave 3：靜音處理與剪輯進階工具 — 尚未開始
- [ ] **頭尾靜音自動裁切**（預設 `-40 dB` / `0.5s`）
- [ ] **自動偵測靜音分割**（預設 `-40 dB` / `1.5s`）
- [ ] **無損剪輯、淡入／淡出與變速不變調（`atempo`）**

### 實機驗證與打包
- [ ] 使用真實 `ffmpeg` / `ffprobe` / `ffplay` 進行端對端實測（含封面保留、章節誤差 < 1 秒、試聽、任務中止與續傳清暫存）
- [ ] 桌面實機目視檢查左選單色條／Hover 動畫、3×5 主題網格與系統匣互動
- [ ] 同步重新編譯 Linux Release 並更新 Google Drive 文件與壓縮檔
- [ ] 隨各平台發布包打包靜態 `ffmpeg` / `ffprobe` / `ffplay`（含 macOS 執行權限與簽署）

## 交接備註
- 提醒：Google Drive 原始資料夾中存在兩份同名 `TASKS.md`（新版持續更新，舊版 1.5 KB 保留未刪除）。
- 若之後要將內部 Dart package `mp3_toolbox` 改名為 `soniccraft`，請在具備 macOS / Xcode 的環境一併驗證 `.pbxproj`。
