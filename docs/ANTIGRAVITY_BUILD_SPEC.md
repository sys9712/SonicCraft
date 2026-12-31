# 音律工坊 · SonicCraft — 實作規格書 (ANTIGRAVITY_BUILD_SPEC)

本文件記錄「音律工坊 · SonicCraft」的專案依賴、UI 規範、目錄結構、核心服務實作與建置標準。

## 1. 專案總覽與技術棧
- **專案名稱**：音律工坊 · SonicCraft（Cross-Platform Desktop Audio Toolbox）
- **GitHub 儲存庫**：`https://github.com/sys9712/SonicCraft`（Public）
- **支援平台**：macOS / Windows / Linux
- **前端框架**：Flutter Desktop（Flutter `3.50+` / Dart `3.14+`）
- **UI 設計系統**：`shadcn_ui`（禁用預設 Material 3 外觀，採細邊框 Studio 風格）
- **主要依賴**：`window_manager`（`0.7.2`）、`nativeapi`（`^0.6.4`）、`lucide_icons_flutter`、`desktop_drop`（`0.9.2`）、`path`、`path_provider`、`file_picker`（`7.0.2`）、`chinese_codec`（`^0.1.4`）、`charset`（`^2.0.1`）
- **底層音訊引擎**：外部呼叫 `ffmpeg` / `ffprobe` / `ffplay`（一律使用參數陣列，禁止拼接單一 Shell 字串；缺 `ffplay` 退回系統預設播放器）

## 2. UI / UX 設計規範
- 預設視窗：`1200 × 760`，最小尺寸：`1040 × 680`，啟動置中，`TitleBarStyle.hidden`。
- 無框頂部列高度 `38px`（`DragToMoveArea`），macOS 保留左側 `68px` 給系統按鈕。
- 左側可捲動導覽欄（`214px`）分 **4 組可折疊分組（11 項工具 + 設定）**：核心處理／整理與修正／剪輯與靜音／擴充轉換；具獨立色條與 Hover 位移預覽、檔案數徽章、執行中脈動圓點。
- 內建 **15 種主題（3 排 × 5 欄）**：8 暗色 + 7 亮色；預設 Dark Studio（工作區 `#111113`、側欄/頂列/底列 `#161619`、卡片 `#1C1C20`、Hover `#25252B`、邊框 `1px solid rgba(255,255,255,0.08)`、主字 `#F2F2F5`、次字 `#9A9AA4`、強調色 `#3B82F6`）。
- 支援全域介面字型縮放（`11`～`17 px`），`ShadThemeData` 預留 `fontFamily` 供跨平台繁體中文顯示。
- 所有編號、大小、時長、響度、百分比皆套用 `FontFeature.tabularFigures()`。
- 清單支援搜尋篩選／排序、單擊選取高亮、雙擊或點 `ⓘ` 查看完整資訊、列內試聽、非空拖曳浮動提示條、`Ctrl/Cmd+O` 開檔、`Esc` 停止試聽、`Delete`/`Backspace` 移除選取項（避開 `EditableText`）。
- 設定頁標題列提供返回上一頁按鈕；音訊引擎按鈕列「`檢查更新`」獨立置於最右側並依狀態正確啟停。

## 3. 核心實作重點
1. **`loudnorm` 與降噪保留中繼資訊與封面**：加上 `-map 0:a:0 -map 0:v? -map_metadata 0 -id3v2_version 3 -c:v copy`；覆蓋原檔先寫 `*.tmp.mp3`，確認 `exitCode == 0` 且大小 > 0 後再原子替換。
2. **暫存檔自動清理**：`SessionService.cleanupTempFilesForItem()`／`cleanupTempFilesForSession()` 於復原、單項完成／取消、與工作階段結束時自動清理 `*.tmp.mp3` 與確認目標健全時的 `*.bak`。
3. **保留原始資料夾結構與可選名稱修正**：另存輸出預設 `preserveFolderStructure = true` 且 `includeRootFolderName = true`；啟用 `fixFolderNames` 時逐層轉換輸出資料夾名稱，於「編碼與繁簡修正」中採由深至淺安全重命名。
4. **擴充工具群（Phase 2 + Waves 2–3）**：合併間隔靜音、影片抽音訊轉 MP3、簡易降噪與人聲增強、ID3 標籤批次編輯（含檔名解析與封面套用）、檔案健檢（TXT/CSV 匯出）、音質規格批次轉換、頭尾靜音自動裁切、自動偵測靜音分割、剪輯／淡入淡出／`atempo` 變速（無濾鏡 `1.0x` 自動 `-c:a copy`）。
5. **Concat `list.txt`**：UTF-8 無 BOM，單引號 `'` 跳脫為 `'\''`。
6. **中文／日文編碼與繁簡修復**：`Big5` / `GBK` / `GB18030` / `Latin-1` / `Shift_JIS` / `EUC-JP` / `CP1252` 及雙重亂碼修復，僅依全形假名判定日文以避免誤傷繁體標題；簡轉繁採 OpenCC `STCharacters.txt`。
7. **跨平台低優先權執行**：macOS/Linux `nice -n 10`；Windows `['cmd', '/c', 'start', '""', '/B', '/WAIT', '/BELOWNORMAL', ...]`。
8. **單一程式實體與系統匣**：`SingleInstanceService`（loopback 喚醒 socket + `FileLock.exclusive`）與 `TrayService` 即時進度／停止目前任務。
9. **清空與停止狀態同步**：「`清空清單`」與「`停止任務`」同步更新項目狀態（`TaskStatus.cancelled`）、底部狀態列、進度條（`warning` 色）、日誌與系統匣。
10. **參數記憶與全工具斷點復原**：Wave 1–3 所有工具上次參數持久化至 `settings.json`；`task_session.json` 保存 `options`，重啟後自動清理殘留 `*.tmp.mp3` 並切換至對應工具頁還原清單／狀態／參數（`normalize` 自動續跑，其餘工具還原清單供確認後繼續，`merge` 切回頁面提示重加完整清單）。

## 4. CI/CD 編譯規格
- GitHub Actions：`.github/workflows/build.yml`
- 觸發方式：
  - `workflow_dispatch`：提供 `build_macos`、`build_windows`、`build_linux` 三個勾選框與 `macos_runner`（預設 `macos-15-intel`）。
  - `push` tag `v*`：全平台自動編譯。
- 產出：`SonicCraft-macos.zip`、`SonicCraft-windows-x64.zip`、`SonicCraft-linux-x64.tar.gz`。

## 5. 驗證命令
```bash
dart format .
flutter analyze
flutter test
```
