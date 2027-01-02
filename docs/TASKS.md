# TASKS.md — 音律工坊 · SonicCraft 任務與進度交接檔

> 追蹤目前開發階段與已完成／未完成事項，每次交付皆同步更新。

## 目前狀態
- **專案名稱**：音律工坊 · SonicCraft（`https://github.com/sys9712/SonicCraft`）
- **目前階段**：**Wave 1、Wave 2、Wave 3 與 4 項體驗微項全數已完成（共 11 項工具 + 設定頁）**
- **驗證狀態**：`dart format .`、`flutter analyze`（`No issues found!`）、`flutter test`（**29/29 passed**）；Google Drive 目前同步至文件 `4532b2b`、Linux x64 Release 壓縮包 `d244bb9`；macOS GitHub Actions（`macos-15-intel`）前版已通過（Run `#52785004299`）。

---

## 已完成：Phase 1 + Phase 2 核心功能
- [x] Flutter Desktop 專案骨架、`shadcn_ui` Studio 細邊框 UI、15 種主題（3×5）、字型縮放（`11`～`17 px`）
- [x] `BinaryLocator`（偵測、版本、手動目錄、Linux `apt-get` 卡死修復、獨立置右「檢查更新」、`resolveFfplay`）
- [x] `LogService`、`SessionService`（原子讀寫、崩潰復原、`.tmp.mp3`／安全 `.bak` 清理）、`TaskEngine`（動態 CPU 併發池、低優先權、取消狀態同步）
- [x] **核心處理**：工具 1 `音量平均化`、工具 2 `MP3 合併與時間軸`（含間隔靜音 `0`～`5s`）
- [x] **整理與修正**：工具 3 `編碼與繁簡修正`（中文/日文/雙重亂碼、OpenCC 簡轉繁、可選資料夾名稱修正由深至淺更名）
- [x] **擴充轉換**：工具 4 `影片批次抽音訊轉 MP3`、工具 5 `簡易降噪與人聲增強`
- [x] 單一程式實體鎖定（`SingleInstanceService`）、系統匣常駐即時進度、清單點擊檢視完整媒體資訊、設定頁返回鍵

## 已完成：Wave 1（介面體驗與互動升級）
- [x] 左選單 `_SidebarNavItem`：高對比 `accent` 3.5px 圓角色條 vs `accentSoft` + 淡邊框選中底色；Hover 時底色淡入、圖示與文字右移 3px 並預覽較短半透明色條
- [x] 左選單可捲動與 4 組可折疊分組（`核心處理` / `整理與修正` / `剪輯與靜音` / `擴充轉換`）＋ 檔案數徽章與執行中脈動小圓點
- [x] `ListFilterToolbar` 清單搜尋／篩選列與欄位排序（已接入全部工具頁；合併頁搜尋時自動停用拖曳）
- [x] 清單 Play 試聽按鈕 + 迷你播放狀態列（`AudioPreviewService`：`ffplay` 優先、缺失退回系統預設播放器）
- [x] 完成後「開啟輸出資料夾」快捷按鈕（`BottomTaskBar` + `PathUtils.openFolderInExplorer`）
- [x] `AppSettings` 記住上次工具參數、`Ctrl/Cmd+O` 開檔、`Esc` 停止試聽、清理 `theme.dart` 舊註解

## 已完成：Wave 2（整理、健檢與轉碼工具）
- [x] **工具 6：ID3 標籤批次編輯器**（`Id3EditorView`：演出者／專輯／年份／類型、依序自動編號、**從檔名自動解析曲名／曲目編號**、**批次套用專輯封面圖**；預設另存保留含根目錄結構）
- [x] **工具 7：檔案健檢與壞檔掃描**（`HealthCheckView`：0 位元組／無法讀取／時長異常／解碼錯誤；支援匯出 **TXT / CSV** 報告，CSV 完整引號跳脫）
- [x] **工具 8：音質規格批次轉換**（`ConvertFormatView`：`96`～`320 kbps`、取樣率 `22.1/44.1/48 kHz`、保留／單／雙聲道；保留標籤與封面，預設另存保留結構）

## 已完成：Wave 3（靜音處理與剪輯進階工具）
- [x] **工具 9：頭尾靜音自動裁切**（`TrimSilenceView`：可調 `-50`～`-30 dB` 門檻與 `0.2`～`2.0s` 最短靜音，預設 `-40 dB / 0.5s`，預設另存保留結構）
- [x] **工具 10：自動偵測靜音分割**（`SplitSilenceView`：可調 `-50`～`-30 dB` 與 `0.8`～`5.0s` 最短停頓，預設 `-40 dB / 1.5s`，依停頓自動分段輸出 `_part01.mp3` 等）
- [x] **工具 11：剪輯／淡入淡出／變速不變調（`atempo`）**（`EditTrimFadeView`：支援 `HH:MM:SS`/`MM:SS`/秒數、淡入淡出、倍速 `0.5x`～`2.0x`；無濾鏡且 `1.0x` 自動採無損 `-c copy`）
- [x] 共用 `AudioToolsService` 與 `AudioToolScaffold` / `OutputDestinationControls`，所有新工具預設一律「另存至指定目錄（保留含根目錄結構）」

## 已完成：體驗微項（Polish）與雲端同步
- [x] **清單列選取高亮 + `Delete`/`Backspace` 快捷鍵**：單擊選取列（`accentSoft` + 左側 `2.5px` `accent` 邊條）、雙擊或點 `RowInfoButton` 開啟完整資訊對話框；`Delete`/`Backspace` 移除選取項（自動避開 `EditableText` 輸入焦點、執行中與設定頁）
- [x] **非空清單浮動拖曳提示條**：`DragHintOverlay`（`Stack` + `IgnorePointer` + `AnimatedOpacity`）於清單有檔案且拖曳進入時浮動顯示
- [x] **Wave 2/3 工具參數持久化至 `settings.json`**：記憶 `id3Edit`、`convertFormat`（含 `clearLastConvertSampleRate`/`clearLastConvertChannels`）、`trimSilence`、`splitSilence`、`editTrimFade` 共 19 個欄位並補齊單元測試
- [x] **全工具 `_resumeUnfinishedSession` 擴充**：`TaskSession.options` 儲存各工具執行參數；重啟偵測未完成任務時可切換至對應工具頁並還原清單／狀態／參數（`normalize` 自動續跑，其餘工具還原清單供確認後繼續，`merge` 安全切回頁面並提示重加完整清單）
- [x] 同步更新 `README.md`、`docs/PRD.md`、`docs/ARCHITECTURE.md`、`docs/RULES.md`、`docs/DECISIONS.md`、`docs/ANTIGRAVITY_BUILD_SPEC.md`、`docs/TASKS.md`，並已將 5 份 `.md` 檔覆蓋回 Google Drive
- [x] 重新在雲端編譯最新版 Linux x64 Release 並上傳覆蓋 Google Drive `SonicCraft-linux-x64.tar.gz`
- [x] **修復 macOS 標題列紅綠燈按鈕消失問題**：`lib/main.dart` 在 `window.titleBarStyle = TitleBarStyle.hidden;` 後補上 `if (Platform.isMacOS) window.isWindowControlButtonsVisible = true;`（因 `cnativeapi 0.6.4` 預設會將 `kWindowButtonsVisibleKey` 設為 `@NO`）
- [x] **新增 4 種可切換介面質感（跨 15 種主題相容）**：`標準` / `Glassmorphism` / `Neumorphism / Soft UI` / `Claymorphism`（`StudioSurfaceStyle` + `StudioSurfacePanel` / `StudioChromeSurface` / `StudioAmbientBackdrop`），持久化於 `AppSettings.surfaceStyle`（`settings.json`），設定頁提供即時預覽卡片，已套用至主框架、側欄、底部任務列、篩選列與全部 11 個工具頁；`BackdropFilter` 僅於 `Glassmorphism` 模式啟用（補齊單元測試，29/29 passed）

---

## 尚未完成（待驗證／待打包）

- [ ] 重新在 GitHub Actions（`macos-15-intel`）編譯 macOS 版並實機確認紅綠燈按鈕顯示與操作（關閉／最小化／縮放）
- [ ] 使用真實 `ffmpeg` / `ffprobe` / `ffplay` 進行端對端實測（涵蓋全部 11 項工具、封面替換、靜音分段準確度、試聽回退與任務中止／續傳清暫存）
- [ ] 桌面實機目視檢查 4 種介面質感 × 15 主題（8 暗／7 亮）的模糊、陰影對比度與 GPU 效能，以及 4 組可折疊側欄、色條／Hover 動畫、選取高亮／`Delete` 鍵、浮動拖曳提示條與系統匣互動
- [ ] 同步最新文件與重新編譯 Linux x64 Release 上傳覆蓋 Google Drive（目前 Drive 文件停在 `4532b2b`、Linux 壓縮包停在 `d244bb9`）
- [ ] 隨各平台發布包打包靜態 `ffmpeg` / `ffprobe` / `ffplay`（含 macOS 執行權限與簽署）

## 交接備註
- 提醒：Google Drive 原始資料夾中保留了原生 Google Doc `ANTIGRAVITY_BUILD_SPEC` 與舊版 1.5 KB `TASKS.md`（未覆蓋／刪除）。
- 若之後要將內部 Dart package `mp3_toolbox` 改名為 `soniccraft`，請在具備 macOS / Xcode 的環境一併驗證 `.pbxproj`。
