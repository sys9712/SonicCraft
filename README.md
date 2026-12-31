# 音律工坊 · SonicCraft

跨平台桌面 MP3 音訊工具箱（macOS / Windows / Linux），採用 **Flutter Desktop + `shadcn_ui`**，支援 **15 種介面主題（8 暗色 / 7 亮色）**、**全域字型大小調整**、**單一實體鎖定**與**系統匣即時進度**，底層透過 `ffmpeg` / `ffprobe` 執行高品質批次音訊處理，並內建智慧 CPU 併發控制與異常斷點續傳。

> 儲存庫：[https://github.com/sys9712/SonicCraft](https://github.com/sys9712/SonicCraft)

## 核心功能

### 1. 音量平均化（Batch Loudness Normalizer）
- 採用 **EBU R128** 響度標準化（`loudnorm`，預設 `-16.0 LUFS`，支援 `-14.0` / `-16.0` / `-18.0` / `-23.0 LUFS`）。
- 目標響度旁附有 **`?` 說明圖示**，點擊可查看 LUFS / EBU R128 / True Peak / LRA 完整說明與情境建議。
- 完整保留 ID3 標籤與內嵌專輯封面軌（`-map 0:a:0 -map 0:v? -map_metadata 0 -id3v2_version 3 -c:v copy`）。
- 支援「覆蓋原檔（安全暫存）」與「另存至指定目錄」（加寬單行不折行下拉選單）；另存時預設**保留原始資料夾結構，並包含所選的那一層根目錄**（例如 `/music/Podcasts/EP1/01.mp3` → `/out/Podcasts/EP1/01.mp3`）。
- 編碼修正設定集中於「設定」頁管理，主頁僅顯示**可點擊跳轉的唯讀狀態標籤**。
- **安全鐵則**：絕不原地讀寫同一檔案；覆蓋原檔一律先寫入同目錄 `*.tmp.mp3`，確認 `exitCode == 0` 且檔案大小 > 0 後再原子替換。

### 2. MP3 合併與時間軸（Audio Merger & Chapter Generator）
- 支援檔名自然排序（`2.mp3` 排在 `10.mp3` 之前）、修改時間、音訊長度、ID3 曲目編號排序，以及滑鼠拖曳手動調整順序。
- 來源取樣率與聲道數完全一致時自動走無損極速合併（`concat -c copy`）；不一致時自動切換統一規格轉碼合併（`44.1 kHz / 2ch`）。
- `list.txt` 以 **UTF-8 無 BOM** 寫入，並自動跳脫路徑中的單引號（`'` → `'\''`）。
- 同步輸出同名 `.txt` 時間紀錄檔（整數毫秒累加避免誤差，輸出格式：`HH:MM:SS 檔案名稱`），並依設定頁偏好套用編碼與簡轉繁修正。
- 提供選項「合併前平均音量（-16.0 LUFS）」。

### 3. 編碼與繁簡修正（獨立工具 + 跨工具整合）
- 支援拖曳或遞迴掃描整個資料夾，自動偵測檔名與 ID3 標籤：
  - **中文／日文非 UTF-8 亂碼修復**：自動辨識 `Big5` / `GBK` / `GB18030` / `Latin-1` 以及日文 `Shift_JIS` / `EUC-JP` / `CP1252` 亂碼，並可修復 `Big5` / `GBK` 誤存造成的雙重亂碼，一律轉為 UTF-8（預設自動啟用）。
  - **防誤判與簡轉繁**：僅依全形平假名／片假名判定日文，避免誤傷台灣繁體標題或將日文漢字誤做簡轉繁；簡體轉繁體採用 OpenCC `STCharacters.txt` 對照表，可於系統設定頁統一開關。
- 提供修正前／後預覽表格，安全執行標籤重寫（`.tmp.mp3` 原子替換）與撞名保護的檔案重新命名。

### 4. 完整 MP3 資訊檢視
- 在任一工具清單中**點擊 MP3 列**，即可開啟資訊對話框檢視所有資訊：檔案路徑、大小、修改時間、精準毫秒時長、容器格式、編碼、位元率、取樣率、聲道配置、內嵌封面資訊，以及全部 ID3 標籤（含編碼/日文/簡體偵測提示）。

### 5. 系統設定頁
- **返回導覽**：標題列左側附有返回按鈕，可一鍵回到進入設定前的頁面。
- **FFmpeg / FFprobe 音訊引擎**：啟動時自動偵測並顯示版本訊息；支援「重新偵測」、「手動選取安裝目錄」、「自動安裝／更新 FFmpeg」（macOS `brew` / Windows `winget` / Linux `apt-get`，已修正 Linux 安裝後等待阻塞問題）與獨立置右的「檢查更新」，所有按鈕皆依目前狀態正確啟用或停用。
- **15 種介面主題即時切換（3 排 × 5 欄）**：
  - 暗色（8）：Dark Studio、午夜藍、翡翠錄音室、琥珀磁帶、紫韻黑膠、緋紅混音台、岩灰極簡、北歐冰霜
  - 亮色（7）：晨光工作室、暖紙米白、鼠尾草霧、晴空微風、薰衣草牛奶、蜜桃奶霜、薄荷雲朵
- **介面字型大小調整**：提供 `11`～`17 px` 全域縮放。
- **輸出、編碼與系統匣偏好**：集中設定「另存保留原始資料夾結構」、「自動簡轉繁／整合套用至其他工具」、「關閉視窗時縮至系統匣」。

### 6. 共用系統特性
- **單一程式實體**：透過 loopback socket 喚醒機制與 OS 獨佔檔案鎖限制同時只執行一個程式實體，重複啟動時自動喚醒既有視窗。
- **系統匣常駐與即時進度**：頂部列可一鍵縮至系統匣，選單與提示文字即時顯示任務進度（macOS 狀態列亦同步顯示百分比），支援直接停止任務或還原主視窗。
- **清晰的清空與停止狀態同步**：工具列統一為「`清空清單`」，底部與系統匣統一為「`停止任務`／`停止目前任務`」。清空清單或停止任務時，立即同步更新項目狀態（剩餘項目轉為已取消）、底部狀態列、進度條（取消態顯示 warning 色）、日誌與系統匣文字。
- **智慧 CPU 排程**：`TaskEngine` 預設最大併發數為 `max(1, (CPU 核心數 * 0.5).floor())`，並降低 FFmpeg 行程優先權（macOS / Linux：`nice -n 10`；Windows：`cmd /c start "" /B /WAIT /BELOWNORMAL`）。
- **背景掃描時長與標籤**：拖入檔案或資料夾後先立即顯示清單，再於背景分批執行 `ffprobe`（併發上限 4）。
- **雙軌紀錄與斷點續傳**：`task_session.json` 原子狀態快照（崩潰重啟自動清理殘留 `*.tmp.mp3`、重置 `processing` → `pending` 並提示續傳）與 `logs/YYYY-MM-DD_HHMMSS.log` 即時日誌列。

詳細文件請參閱 [`docs/`](docs/)。

## GitHub Actions 編譯（可勾選目標平台）

前往 [Actions → Build Desktop Release](https://github.com/sys9712/SonicCraft/actions)，點擊 **Run workflow** 即可勾選要編譯的平台：
- `編譯 macOS (.zip)`（可選 `macos_runner`，`arm64` 擁塞時建議使用預設 `macos-15-intel`）
- `編譯 Windows x64 (.zip)`
- `編譯 Linux x64 (.tar.gz)`

推送符合 `v*` 格式的 Git Tag（例如 `v1.0.0`）時，會自動觸發三個平台的編譯。

## 本機開發與驗證

### 系統需求
- Flutter `3.50+`（Dart `3.14+`）
- `ffmpeg` 與 `ffprobe`（可放入系統 `PATH`、隨 App 打包，或於「設定」手動指定目錄／自動安裝）
- Linux 建置額外需求：`clang cmake ninja-build pkg-config libgtk-3-dev libxi-dev liblzma-dev`

```bash
flutter pub get
dart format .
flutter analyze
flutter test
```
