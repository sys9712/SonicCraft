# DECISIONS.md — 音律工坊 · SonicCraft 決策與避坑紀錄

> 記錄關鍵技術選型原因（ADR）以及實作過程中已驗證的平台／套件／音訊處理地雷。

## ADR-001：採用 Flutter Desktop + 外掛 FFmpeg/FFprobe 二進位檔
- **決策**：UI 使用 Flutter Desktop，底層透過參數陣列呼叫 `ffmpeg` / `ffprobe`。
- **原因**：跨平台（macOS / Windows / Linux）維護成本低，音訊解編碼相容性最高。

## ADR-002：音量標準化採用 EBU R128（`loudnorm`）而非峰值標準化
- **決策**：預設使用 FFmpeg `loudnorm=I=-16.0:TP=-1.5:LRA=11.0`。
- **原因**：單純拉高峰值（Peak Normalize）無法解決壓縮度不同導致的人耳響度落差。

## ADR-003：同一個 App 內分模組，共用底層 TaskEngine
- **決策**：UI 分離為獨立工具頁面，但背景任務排程、CPU 控制、Log、系統匣與 `task_session.json` 完全共用。

## ADR-004：專案品牌定名為「音律工坊 · SonicCraft」
- **決策**：GitHub Public 儲存庫命名為 `SonicCraft`，視窗標題與 UI 品牌更新為「音律工坊 · SonicCraft」；內部 Dart package 名稱與原生 CMake/Xcode 目標暫保留 `mp3_toolbox`。
- **原因**：在 Linux 建置環境無法驗證 macOS Xcode `.pbxproj` 變更，保留內部 target 名稱可避免破壞既有三平台建置。

## ADR-005：GitHub Actions 採用 `workflow_dispatch` 布林勾選平台與 macOS Runner 選擇
- **決策**：在 `.github/workflows/build.yml` 提供 `build_macos` / `build_windows` / `build_linux` 勾選框與 `macos_runner` 選項（預設 `macos-15-intel`）；推送 `v*` tag 時全平台編譯。
- **原因**：避免 GitHub 託管 `macos-latest`（arm64）runner 容量擁塞導致排隊超時失敗（改用 `macos-15-intel` 後已成功建置）。

## ADR-006：另存保留原始資料夾結構一律包含所選根目錄
- **決策**：`PathUtils.buildPreservedOutputPath` 預設 `includeRootFolderName = true`。
- **原因**：即使使用者只拖入單一資料夾（例如 `/music/Podcasts/EP1/01.mp3`），輸出為 `/out/Podcasts/EP1/01.mp3` 更直覺且避免與輸出目錄既有檔案混淆。

## ADR-007：15 種介面主題（8 暗色 + 7 亮色，3 × 5 網格）
- **決策**：移除 1 種暗色主題（`rose_dusk`）並新增 6 種亮色主題（`paper_warm`、`sage_mist`、`sky_breeze`、`lavender_milk`、`peach_cream`、`mint_cloud`），讓設定頁主題選擇器呈整齊的 3 排 × 5 欄；若舊版 `settings.json` 存有 `rose_dusk`，`resolveStudioTheme` 安全回退至 `dark_studio`。

## 避坑紀錄（Known Pitfalls）
1. **覆蓋原檔損毀風險** → 一律先輸出至 `*.tmp.mp3`，確認 `exitCode == 0` 且大小 > 0 後再原子替換（Windows 採備份替換與失敗回滾）。
2. **`loudnorm` 遺失 ID3 標籤與封面** → 必須補上 `-map 0:a:0 -map 0:v? -map_metadata 0 -id3v2_version 3 -c:v copy`。
3. **Concat `list.txt` 編碼與單引號** → 存成 UTF-8 無 BOM，路徑中 `'` 跳脫成 `'\''`。
4. **Windows `cmd /c start` 標題參數** → 必須多加空標題參數 `""`，否則路徑含空白或引號時會被誤判為視窗標題。
5. **合併時間軸累積誤差** → 用 `ffprobe` 讀浮點秒數轉整數毫秒累加，輸出時才轉 `HH:MM:SS`。
6. **檔名排序異常** → 預設採用自然排序（Natural Sort），確保 `2.mp3` 在 `10.mp3` 之前。
7. **不同規格 MP3 無法無損合併** → 合併前檢查取樣率與聲道數，一致才走 `-c copy`，不一致自動切換轉碼合併。
8. **`window_manager 0.7.x` API 變更** → 改用 `nativeapi` 的 `WindowManager.instance.getCurrent()`，`EventRequest.cancel()` 取代舊版 `veto()`；`TrayService` 直接依賴 `nativeapi: ^0.6.4`。
9. **`desktop_drop 0.9.x` 與 `file_picker` 版本衝突** → `desktop_drop >=0.9.0` 依賴 `cross_file ^0.4.0`，導致 `file_picker` 暫停留在 `7.0.2`（會印出 plugin default_package 警告但不影響編譯）。`DropTarget` 回呼改為 `onEnter` / `onLeave` / `onDrop`，路徑需從 `DropFileItem.localPath` / `DropDirectoryItem.localPath` 取得。
10. **Linux `cnativeapi` 建置依賴** → Linux 執行 `flutter test` 或 `flutter build linux` 需先安裝 `libgtk-3-dev` 與 `libxi-dev`。
11. **Flutter 3.50 棄用提醒** → `flutter/material.dart` 改由 `package:material_ui/material_ui.dart` 匯入；`ReorderableListView` 改用 `onReorderItem`（不再需要手動 `newIndex -= 1`）。
12. **`autoInstallFfmpeg` 在 Linux `apt-get` 完成後卡住** → 嚴格 UTF-8 解碼與無上限等待 `stdoutSub.asFuture()` / `stderrSub.asFuture()` 會導致 UI 永遠停在安裝中。已改為 `Utf8Decoder(allowMalformed: true)`、先等 `exitCode`、加 2 秒 drain 逾時與 `try/catch/finally` 保護。
13. **`charset 2.0.1` 的 `EucJPCodec` 與半形片假名誤判** → `EucJPCodec` 使用位置建構子 `const EucJPCodec()` 且 `_allowMalformed` 邏輯相反，截斷位元組可能拋出 `RangeError`，需以 `try/catch`、拒絕 `U+FFFD` 與 round-trip 檢查保護；日文／雙重亂碼評分只計全形平假名／片假名並扣半形片假名分，避免誤判「台灣皇后白雲裡面」等繁體中文或將 EUC-JP 誤認成 Shift_JIS。
14. **POSIX `fcntl()` 檔案鎖為行程級（per-process）** → `SingleInstanceService` 測試若只靠 `FileLock.exclusive` 在同行程會失效，因此必須先嘗試連線 loopback wakeup socket，再取得獨佔檔案鎖。
15. **macOS 打包權限** → 隨 App 打包的 `ffmpeg` / `ffprobe` 需確保具備執行權限（`chmod +x`），正式發布時一併簽署。
