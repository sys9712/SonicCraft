# RULES.md — 音律工坊 · SonicCraft AI 開發規範檔

> 本文件供 AI 助手與開發者在撰寫、重構或審查「音律工坊 · SonicCraft」程式碼時共同遵守。

## 1. 技術棧與開發環境
- **前端框架**：Flutter Desktop（`3.50+` / Dart `3.14+`，支援 macOS / Windows / Linux）。
- **UI 設計系統**：`shadcn_ui`（禁用預設 Material 3 外觀，維持 Dark Studio 細邊框風格與 `FontFeature.tabularFigures()`）。
- **底層引擎**：FFmpeg / FFprobe 外部二進位檔（優先尋找隨 App 打包的檔案，找不到時退回系統 `PATH`）。
- **主要語言**：Dart（遵循官方 `dart format .`、`flutter analyze` 與 `flutter_lints` 規範）。
- **路徑處理**：一律使用 `package:path` 處理跨平台路徑分隔符，**禁止**手動拼接 `/` 或 `\`。

## 2. 檔案安全與音訊處理規範（鐵則）
- **禁止原地覆寫**：呼叫 FFmpeg 處理音訊時，絕不可讓輸入檔與輸出檔為同一路徑。
  - 若使用者選擇「覆蓋原檔」，必須先輸出至同目錄的 `*.tmp.mp3` 暫存檔，確認 `exitCode == 0` 且檔案大小 > 0 後，再執行原子重新命名（Rename）替換原檔（Windows 若目標已存在，採備份替換與失敗回滾）。
- **保留標籤與封面**：`loudnorm` 重新編碼時必須加上 `-map 0:a:0 -map 0:v? -map_metadata 0 -id3v2_version 3 -c:v copy`。
- **Concat 清單跳脫**：`list.txt` 必須存成 **UTF-8 無 BOM**，並將路徑中的單引號 `'` 跳脫成 `'\''`。
- **時間軸計算精度**：產生合併時間紀錄檔時，必須透過 `ffprobe` 取得浮點數秒數並轉為整數毫秒（`int ms`）累加，最後輸出該行時才格式化為 `HH:MM:SS`。
- **外部指令跳脫**：透過 `Process.start` 或 `Process.run` 傳遞參數陣列，**禁止**拼接單一 Shell 字串。

## 3. 系統資源與效能規範
- **禁止吃滿 CPU**：所有 FFmpeg 批次任務必須經過共用的 `TaskEngine` 排程，預設併發數為 `max(1, (Platform.numberOfProcessors * 0.5).floor())`。
- **降低行程優先權**：
  - macOS / Linux：`nice -n 10 <ffmpeg> ...`
  - Windows：`cmd /c start "" /B /WAIT /BELOWNORMAL <ffmpeg> ...`（`start` 後必須保留空標題參數 `""`）。
- **UI 非阻塞**：所有耗時的檔案掃描、FFmpeg 執行與 Log 寫入皆不得阻塞 UI 執行緒。

## 4. 狀態管理與容錯規範
- **雙軌紀錄**：任務進行時同步寫入：
  1. `task_session.json`（原子寫入 `.tmp` 後替換，供異常中斷後斷點續傳）。
  2. `logs/YYYY-MM-DD_HHMMSS.log`（人類可讀的執行與錯誤日誌）。
- **工具模組隔離**：新工具一律以獨立模組加入 `lib/features/`，共用底層 `TaskEngine`、`FfprobeService`、`FfmpegService`、`LogService` 與 `SessionService`。

## 5. AI 協作與修改原則
- 每次修改前，先確認是否影響既有 `task_session.json` 格式或跨平台相容性。
- 若新增重要架構決策或踩到平台坑，請同步更新 `docs/DECISIONS.md`。
- 任務完成後，請同步更新 `docs/TASKS.md` 的勾選狀態與交接備註。
