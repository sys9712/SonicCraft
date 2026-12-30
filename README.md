# 音律工坊 · SonicCraft

跨平台桌面 MP3 音訊工具箱（macOS / Windows / Linux），採用 **Flutter Desktop + `shadcn_ui`（Dark Studio 深色細邊框風格）**，底層透過 `ffmpeg` / `ffprobe` 執行高品質批次音訊處理，並內建智慧 CPU 並發控制與異常斷點續傳。

> 儲存庫：[https://github.com/sys9712/SonicCraft](https://github.com/sys9712/SonicCraft)

## 核心功能（Phase 1 MVP）

### 1. 音量平均化（Batch Loudness Normalizer）
- 採用 **EBU R128** 響度標準化（`loudnorm`，預設 `-16.0 LUFS`，支援 `-14.0` / `-16.0` / `-18.0` / `-23.0 LUFS`）。
- 完整保留 ID3 標籤與內嵌專輯封面軌（`-map 0:a:0 -map 0:v? -map_metadata 0 -id3v2_version 3 -c:v copy`）。
- 支援「覆蓋原檔（安全暫存）」與「另存至指定目錄」。
- **安全鐵則**：絕不原地讀寫同一檔案；覆蓋原檔一律先寫入同目錄 `*.tmp.mp3`，確認 `exitCode == 0` 且檔案大小 > 0 後再原子替換。

### 2. MP3 合併與時間軸（Audio Merger & Chapter Generator）
- 支援檔名自然排序（`2.mp3` 排在 `10.mp3` 之前）、修改時間、音訊長度、ID3 曲目編號排序，以及滑鼠拖曳手動調整順序。
- 來源取樣率與聲道數完全一致時自動走無損極速合併（`concat -c copy`）；不一致時自動切換統一規格轉碼合併（`44.1 kHz / 2ch`）。
- `list.txt` 以 **UTF-8 無 BOM** 寫入，並自動跳脫路徑中的單引號（`'` → `'\''`）。
- 同步輸出同名 `.txt` 時間紀錄檔（整數毫秒累加避免誤差，輸出格式：`HH:MM:SS 檔案名稱`）。
- 提供選項「合併時順便平均各檔音量（-16.0 LUFS）」。

### 3. 共用系統特性
- **智慧 CPU 排程**：`TaskEngine` 預設最大併發數為 `max(1, (CPU 核心數 * 0.5).floor())`，並降低 FFmpeg 行程優先權（macOS / Linux：`nice -n 10`；Windows：`cmd /c start "" /B /WAIT /BELOWNORMAL`）。
- **背景掃描時長**：拖曳載入檔案或整個資料夾後先立即顯示清單，再於背景分批執行 `ffprobe`（併發上限 4）。
- **雙軌紀錄與斷點續傳**：
  - 結構化狀態快照 `task_session.json`（原子寫入 `.tmp` 後替換），意外中斷後重開會自動清理殘留 `*.tmp.mp3`、重置 `processing` 為 `pending`，並彈出提示對話框詢問是否繼續執行。
  - 可讀日誌 `logs/YYYY-MM-DD_HHMMSS.log`，底部任務列可展開即時檢視。
- **Dark Studio 桌面體驗**：隱藏原生標題列（macOS 左側保留 `68px` 系統按鈕區）、1px 細邊框取代陰影、所有數字/時間/大小/LUFS 均套用 `FontFeature.tabularFigures()`。

## 擴充規劃（Phase 2）
- 合併工具插入固定秒數空白（靜音）
- 影片批次抽音訊轉 MP3（`.mp4` / `.mkv` / `.mov`）
- 簡易降噪與人聲增強（`afftdn` + 高低通濾波）

詳細文件請參閱 [`docs/`](docs/)：
- [`docs/PRD.md`](docs/PRD.md) — 產品與規格總表
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — 架構與核心資料流
- [`docs/RULES.md`](docs/RULES.md) — 開發與音訊安全規範
- [`docs/DECISIONS.md`](docs/DECISIONS.md) — 技術決策（ADR）與踩坑紀錄
- [`docs/TASKS.md`](docs/TASKS.md) — 進度與待辦交接
- [`docs/ANTIGRAVITY_BUILD_SPEC.md`](docs/ANTIGRAVITY_BUILD_SPEC.md) — 建置規格書

## GitHub Actions 編譯（可勾選目標平台）

本專案已設定 [`.github/workflows/build.yml`](.github/workflows/build.yml)，可直接依需求選擇要編譯的平台：

1. 前往 GitHub 儲存庫的 **Actions** 分頁。
2. 左側選擇 **Build Desktop Release**。
3. 點擊 **Run workflow**，勾選要編譯的平台：
   - `編譯 macOS (.zip)`
   - `編譯 Windows x64 (.zip)`
   - `編譯 Linux x64 (.tar.gz)`
4. 等待執行完成後，於該次 Run 的 **Artifacts** 區塊下載對應平台壓縮檔。

> 推送符合 `v*` 格式的 Git Tag（例如 `v1.0.0`）時，會自動觸發三個平台的編譯。

## 本機開發與驗證

### 系統需求
- Flutter `3.50+`（Dart `3.14+`）
- `ffmpeg` 與 `ffprobe`（可放入系統 `PATH`，或隨 App 打包至執行檔同層 / `bin/` / macOS `Resources/bin/`）
- Linux 建置額外需求：`clang cmake ninja-build pkg-config libgtk-3-dev libxi-dev liblzma-dev`

### 常用指令
```bash
flutter pub get
dart format .
flutter analyze
flutter test

# 執行桌面版（依目前系統替換 macos / windows / linux）
flutter run -d macos
```

## 授權與備註
- 內部 Dart package 名稱與原生執行檔目標目前維持 `mp3_toolbox` 以確保各平台建置穩定；視窗標題與應用顯示名稱已全面更新為 **音律工坊 · SonicCraft**。
- 應用程式隨附執行檔時尚未內建靜態 `ffmpeg` / `ffprobe` 二進位檔；使用前請確認系統 `PATH` 已安裝，或自行放入應用程式目錄。
