# 音律工坊 · SonicCraft — 實作規格書 (ANTIGRAVITY_BUILD_SPEC)

本文件記錄「音律工坊 · SonicCraft」的專案依賴、Dark Studio 桌面 UI 規範、目錄結構、核心服務實作與建置標準。

## 1. 專案總覽與技術棧
- **專案名稱**：音律工坊 · SonicCraft（Cross-Platform Desktop Audio Toolbox）
- **GitHub 儲存庫**：`https://github.com/sys9712/SonicCraft`（Public）
- **支援平台**：macOS / Windows / Linux
- **前端框架**：Flutter Desktop（Flutter `3.50+` / Dart `3.14+`）
- **UI 設計系統**：`shadcn_ui`（禁用預設 Material 3 外觀，改採 Dark Studio 深色細邊框風格）
- **視窗與互動**：`window_manager`（`0.7.2` `nativeapi`）、`lucide_icons_flutter`、`desktop_drop`（`0.9.2`）、`path`、`path_provider`、`file_picker`
- **底層音訊引擎**：外部呼叫 `ffmpeg` / `ffprobe`（一律使用參數陣列，禁止拼接單一 Shell 字串）

## 2. UI / UX 設計規範（Dark Studio）
- 預設視窗：`1200 × 760`，最小尺寸：`1040 × 680`，啟動置中，`TitleBarStyle.hidden`。
- 無框頂部列高度 `38px`（`DragToMoveArea`），macOS 保留左側 `68px` 給系統按鈕。
- 色彩 Token：工作區 `#111113`、側欄/頂列/底列 `#161619`、卡片/拖曳區 `#1C1C20`、選中/Hover `#25252B`、邊框 `1px solid rgba(255,255,255,0.08)`、主字 `#F2F2F5`、次字 `#9A9AA4`、強調色 `#3B82F6`。
- `ShadThemeData` 透過 `StudioTypography.defaultFontFamily` 預留跨平台繁體中文設定。
- 所有編號、大小、時長、響度、百分比皆套用 `FontFeature.tabularFigures()`。

## 3. 核心實作重點
1. **`loudnorm` 保留中繼資訊與封面**：加上 `-map 0:a:0 -map 0:v? -map_metadata 0 -id3v2_version 3 -c:v copy`；覆蓋原檔先寫 `*.tmp.mp3`，確認 `exitCode == 0` 且大小 > 0 後再原子替換。
2. **Concat `list.txt`**：UTF-8 無 BOM，單引號 `'` 跳脫為 `'\''`。
3. **跨平台低優先權執行**：macOS/Linux `nice -n 10`；Windows `['cmd', '/c', 'start', '""', '/B', '/WAIT', '/BELOWNORMAL', ...]`。
4. **跨平台路徑**：全部使用 `package:path`。
5. **斷點續傳**：`task_session.json` 原子讀寫，重啟後自動清理殘留 `*.tmp.mp3`、重置 `processing` 為 `pending` 並以 `ShadDialog.alert` 詢問是否繼續。

## 4. CI/CD 編譯規格
- GitHub Actions：`.github/workflows/build.yml`
- 觸發方式：
  - `workflow_dispatch`：提供 `build_macos`、`build_windows`、`build_linux` 三個勾選框。
  - `push` tag `v*`：全平台自動編譯。
- 產出：`SonicCraft-macos.zip`、`SonicCraft-windows-x64.zip`、`SonicCraft-linux-x64.tar.gz`。

## 5. 驗證命令
```bash
dart format .
flutter analyze
flutter test
```
