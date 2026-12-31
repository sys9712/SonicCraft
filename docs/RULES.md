# RULES.md — 音律工坊 · SonicCraft AI 開發規範檔

> 本文件供 AI 助手與開發者在撰寫、重構或審查「音律工坊 · SonicCraft」程式碼時共同遵守。

## 1. 技術棧與開發環境
- **前端框架**：Flutter Desktop（`3.50+` / Dart `3.14+`，支援 macOS / Windows / Linux）。
- **UI 設計系統**：`shadcn_ui`（禁用預設 Material 3 外觀，維持 Studio 細邊框風格、`StudioThemeScope` 15 種暗／亮主題與 `FontFeature.tabularFigures()`）。
- **底層引擎**：FFmpeg / FFprobe 外部二進位檔（優先尋找隨 App 打包或使用者手動指定的目錄，找不到時退回系統 `PATH`）。
- **主要語言**：Dart（遵循官方 `dart format .`、`flutter analyze` 與 `flutter_lints` 規範）。
- **路徑處理**：一律使用 `package:path` 處理跨平台路徑分隔符，**禁止**手動拼接 `/` 或 `\`。

## 2. 檔案安全與音訊處理規範（鐵則）
- **禁止原地覆寫**：呼叫 FFmpeg 處理音訊（平均化、降噪、抽音訊、重寫標籤）時，絕不可讓輸入檔與輸出檔為同一路徑。
  - 若覆蓋原檔或寫入目標位置，必須先輸出至同目錄的 `*.tmp.mp3` 暫存檔，確認 `exitCode == 0` 且檔案大小 > 0 後，再執行原子重新命名（Rename）替換目標檔（Windows 若目標已存在，採備份替換與失敗回滾）。
- **暫存檔安全清理**：`SessionService.cleanupTempFilesForItem()`／`cleanupTempFilesForSession()` 於復原、單項完成／取消、與工作階段結束時自動執行；清理 `*.bak` 備份檔**必須先確認目標檔存在且大小 > 0**，避免誤刪唯一副本。
- **另存保留原始資料夾結構**：使用 `PathUtils.buildPreservedOutputPath`，預設 `includeRootFolderName = true`，必須包含使用者所選的那一層根目錄；啟用 `fixFolderNames` 時需過濾空字串、`.`、`..` 與路徑分隔符。
- **保留標籤與封面**：`loudnorm` 與降噪濾鏡重新編碼時必須加上 `-map 0:a:0 -map 0:v? -map_metadata 0 -id3v2_version 3 -c:v copy`；影片抽音訊加上 `-vn -map 0:a:0 -map_metadata 0 -id3v2_version 3`。
- **Concat 清單跳脫**：`list.txt` 必須存成 **UTF-8 無 BOM**，並將路徑中的單引號 `'` 跳脫成 `'\''`。
- **編碼修復與防誤判**：
  - 支援 Big5 / GBK / GB18030 / Latin-1 與日文 Shift_JIS / EUC-JP / CP1252 及雙重亂碼還原。
  - 日文偵測與雙重亂碼評分**僅計全形平假名／片假名**（`U+3040`–`U+30FF`），對半形片假名扣分，避免誤傷繁體中文或將 EUC-JP 誤判為 Shift_JIS。
  - 檔案／資料夾重新命名必須走 `PathUtils.safeRenameFile`／`safeRenameDirectory` 撞名自動編號保護；批次更名資料夾必須**由最深層往淺層**執行。
- **時間軸計算精度**：產生合併時間紀錄檔時，必須透過 `ffprobe` 取得浮點數秒數並轉為整數毫秒（`int ms`）累加（間隔空白僅加在相鄰片段之間，最後一首後不加），最後輸出該行時才格式化為 `HH:MM:SS`。
- **外部指令跳脫**：透過 `Process.start` 或 `Process.run` 傳遞參數陣列，**禁止**拼接單一 Shell 字串。

## 3. 系統資源、狀態同步與效能規範
- **禁止吃滿 CPU**：所有 FFmpeg 批次任務必須經過共用的 `TaskEngine` 排程，預設併發數為 `max(1, (Platform.numberOfProcessors * 0.5).floor())`。
- **降低行程優先權**：
  - macOS / Linux：`nice -n 10 <ffmpeg> ...`
  - Windows：`cmd /c start "" /B /WAIT /BELOWNORMAL <ffmpeg> ...`（`start` 後必須保留空標題參數 `""`）。
- **單一程式實體**：啟動時必須先經 `SingleInstanceService` 檢查既有 loopback socket 與 OS 獨佔鎖，避免多開衝突。
- **子行程串流防卡死**：外部安裝或查詢指令（如 `apt-get`）需使用 `Utf8Decoder(allowMalformed: true)`，先等待 `exitCode` 再設短逾時 drain stdout/stderr，並於 `finally` 取消訂閱與重設 busy 狀態。
- **UI 非阻塞與狀態同步**：
  - 所有耗時的檔案掃描、FFmpeg 執行與 Log 寫入皆不得阻塞 UI 執行緒。
  - 執行「`清空清單`」或「`停止任務`」時，必須同步更新項目狀態、底部狀態列、進度條、日誌與系統匣文字。
  - 快捷鍵 `Delete`/`Backspace` 必須透過 `Focus.onKeyEvent` 避開 `EditableText` 焦點，避免劫持文字輸入框；清單有檔案拖曳提示條必須使用 `IgnorePointer` 不攔截 Drop 事件。

## 4. 狀態管理與容錯規範
- **雙軌紀錄**：任務進行時同步寫入：
  1. `task_session.json`（原子寫入 `.tmp` 後替換並保存 `options`，供異常中斷後全工具還原清單與參數）。
  2. `logs/YYYY-MM-DD_HHMMSS.log`（人類可讀的執行與錯誤日誌）。
- **工具模組隔離**：新工具一律以獨立模組加入 `lib/features/`，共用底層 `TaskEngine`、`FfprobeService`、`FfmpegService`、`AudioToolsService`、`AudioPreviewService`、`LogService`、`SessionService`、`TrayService` 與 `AudioToolScaffold`。
- **設定持久化**：新工具參數需寫入 `AppSettings`（`settings.json`），且更新父層設定不可嵌套在子元件 `setState` callback 內。

## 5. AI 協作與修改原則
- 每次修改前，先確認是否影響既有 `task_session.json` / `settings.json` 格式或跨平台相容性。
- 若新增重要架構決策或踩到平台坑，請同步更新 `docs/DECISIONS.md`。
- 任務完成後，請同步更新 `docs/TASKS.md` 的勾選狀態與交接備註。
