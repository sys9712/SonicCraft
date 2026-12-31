# ARCHITECTURE.md — 音律工坊 · SonicCraft 架構現況檔

> 記錄「音律工坊 · SonicCraft」的實際模組架構、目錄結構與核心資料流。

## 1. 系統總覽
本專案為單一跨平台桌面應用程式，採用「**無框頂部列 + 左側工具導覽（210px）+ 右側工作區 + 底部可展開任務列（36px / 220px）**」Studio 細邊框設計，支援 15 種暗／亮主題（3 × 5 網格）與全域字型縮放。所有工具共用同一套背景任務引擎、日誌、系統匣與斷點續傳機制。

```text
+----------------------------------------------------------------------------+
|  UI Layer (Flutter Desktop + shadcn_ui + StudioThemeScope)                 |
|  [音量平均化] [MP3 合併] [編碼與繁簡修正] [影片抽音訊] [簡易降噪] [設定]        |
|  [MP3/媒體完整資訊對話框]     [底部可展開任務與 Log 列]                        |
+------------------------------------+---------------------------------------+
                                     | 提交任務 / 監聽狀態與 Log Stream
+------------------------------------v---------------------------------------+
|  Core Services Layer (共用核心層)                                           |
|  - TaskEngine (CPU 動態併發控制、佇列管理、取消同步、完成/取消自動清暫存)      |
|  - SessionService (task_session.json 原子讀寫、崩潰復原、安全清理 .tmp/.bak) |
|  - LogService (logs/YYYY-MM-DD_HHMMSS.log + 即時 Stream)                   |
|  - BinaryLocator (偵測/版本/手動目錄/自動安裝與更新檢查/低優先權包裝)          |
|  - TrayService (nativeapi TrayIcon、進度百分比、停止目前任務/還原)           |
|  - SingleInstanceService (loopback 喚醒 socket + FileLock.exclusive)       |
|  - SettingsService (settings.json 持久化，位於 app_settings.dart)           |
+------------------------------------+---------------------------------------+
                                     | 呼叫指令（參數陣列）
+------------------------------------v---------------------------------------+
|  Audio Engine & Text Utils Layer (底層封裝)                                 |
|  - FfmpegService (loudnorm / concat+靜音間隔 / 影片抽音訊 / 降噪 / 標籤重寫)  |
|  - FfprobeService (精準毫秒時長、取樣率、聲道數、封面與完整 ID3 標籤)          |
|  - TextEncodingFixer (Big5/GBK/Latin-1/Shift_JIS/EUC-JP/CP1252/OpenCC S2T) |
+----------------------------------------------------------------------------+
```

## 2. 實際專案目錄結構
```text
.github/
└── workflows/
    └── build.yml                       # 可勾選平台與 macOS runner 的編譯 workflow
assets/
└── icons/
    ├── soniccraft_app_icon.svg         # 官方 App SVG 向量圖示
    ├── soniccraft_tray_dark.svg        # 系統匣深色 SVG
    ├── soniccraft_tray_light.svg       # 系統匣淺色 SVG
    └── tray/                           # 16/20/24/32/48px PNG 系統匣圖示
docs/                                   # 專案規格與交接文件
lib/
├── main.dart                           # 單一實體檢查與 window_manager nativeapi 初始化
├── app/
│   ├── app.dart                        # ShadApp、MainShell、上一頁返回、5 工具與設定整合
│   └── theme.dart                      # 15 種主題（8 暗 / 7 亮）、StudioThemeScope、字型縮放
├── core/
│   ├── models/
│   │   ├── app_settings.dart           # AppSettings（含 fixFolderNames）與 SettingsService
│   │   ├── audio_file_item.dart        # AudioFileItem / AudioProbeStatus
│   │   └── task_session.dart           # ToolType(5種) / TaskStatus / SessionStatus / TaskSession
│   ├── services/
│   │   ├── binary_locator.dart         # ffmpeg/ffprobe 偵測、版本、安裝、更新檢查、低優先權
│   │   ├── ffmpeg_service.dart         # loudnorm、concat+gapMs、影片抽音訊、DenoisePreset
│   │   ├── ffprobe_service.dart        # 時長/規格/封面/標籤讀取與併發掃描（上限 4）
│   │   ├── log_service.dart            # 非同步磁碟日誌與 UI Stream
│   │   ├── session_service.dart        # task_session.json 原子讀寫、復原與暫存檔安全清理
│   │   ├── single_instance_service.dart# 單一程式實體（socket 喚醒 + OS 獨佔鎖）
│   │   ├── task_engine.dart            # 動態 CPU 併發池、子行程管理、取消標記與暫存清理
│   │   └── tray_service.dart           # 系統匣圖示、即時進度文字與右鍵選單
│   └── utils/
│       ├── natural_sort.dart           # 自然排序比較器
│       ├── path_utils.dart             # package:path、保留根目錄+轉換、影片判斷、安全改名/改目錄
│       ├── s2t_map.dart                # OpenCC STCharacters.txt 繁簡字表
│       ├── text_encoding_fixer.dart    # 中文/日文亂碼修復、雙重亂碼還原與 S2T
│       └── time_formatter.dart         # 毫秒轉 HH:MM:SS、檔案大小、Log 時間戳記
└── features/
    ├── normalize/
    │   └── normalize_view.dart         # 工具 1：音量平均化工作區
    ├── merge/
    │   └── merge_view.dart             # 工具 2：MP3 合併、間隔靜音與時間軸工作區
    ├── text_fix/
    │   └── text_fix_view.dart          # 工具 3：編碼、繁簡與可選資料夾名稱修正工作區
    ├── extract_audio/
    │   └── extract_audio_view.dart     # 工具 4：影片批次抽音訊轉 MP3 工作區（Phase 2）
    ├── denoise/
    │   └── denoise_view.dart           # 工具 5：簡易降噪與人聲增強工作區（Phase 2）
    ├── queue/
    │   ├── bottom_task_bar.dart        # 共用底部任務列與等寬 Log 檢視器
    │   └── mp3_info_dialog.dart        # MP3 / 媒體完整資訊檢視對話框
    └── settings/
        └── settings_view.dart          # 系統設定頁（返回鍵、引擎按鈕列、3×5 主題網格）
test/
└── core_services_test.dart             # 核心服務、編碼、暫存清理、資料夾修正與 Phase 2 測試（21 項）
```

## 3. 核心資料流
### A. 啟動與單一實體檢查
1. `main()` 先呼叫 `SingleInstanceService.acquireOrNotifyExisting()`：先嘗試連線既有 loopback socket，若已有實體執行則發送喚醒訊號並退出；否則取得 `FileLock.exclusive` 並啟動監聽。
2. 初始化無框視窗（`window_manager 0.7.2` `nativeapi`）後載入 `settings.json`（舊版不存在的主題 ID 如 `rose_dusk` 安全回退至 `dark_studio`）。
3. 啟動後（`addPostFrameCallback`）執行 `ffmpeg`/`ffprobe` 偵測與 `task_session.json` 異常復原檢查。

### B. 保留目錄輸出與可選資料夾名稱修正
- `PathUtils.buildPreservedOutputPath` 預設 `includeRootFolderName = true`（從使用者所選根目錄那一層開始保留結構）；若啟用 `settings.fixFolderNames`，會透過 `transformFolderSegment` 逐層修復中／日亂碼並依 `autoConvertS2T` 轉換簡轉繁。
- 在「編碼與繁簡修正」工具中勾選修正資料夾名稱後，執行完檔案標籤與檔名修正，會將受影響目錄依路徑深度**由最深往淺層**排序並呼叫 `PathUtils.safeRenameDirectory`，同步更新清單項目的 `path` 與 `sourceRootDir`。

### C. 任務執行、停止同步與暫存檔安全清理
1. **建立任務**：拖入檔案或資料夾時記錄 `sourceRootDir`，先顯示清單再於背景掃描 `ffprobe`（上限 4）。
2. **停止任務**：呼叫 `TaskEngine.cancel()` 後立即更新 `_statusSummary`、Log 與系統匣；剩餘 `pending` / `processing` 項目統一標記為 `TaskStatus.cancelled`，進度條切換至 `warning` 色並輸出統計。
3. **暫存檔清理**：`SessionService.cleanupTempFilesForItem()` / `cleanupTempFilesForSession()` 會清理 `*.tmp.mp3`，且僅在目標檔已存在且大小 > 0 時才清理 Windows `*.bak`；該機制於「啟動復原」、「單項完成／取消」、「工作階段結束」與「重跑成功清除 `task_session.json` 前」皆會執行。
4. **清空清單**：遞增 `_scanGeneration` 丟棄尚未完成的背景掃描結果，清空該工具項目與對應的舊 `_activeSession`，並同步更新底部狀態列、Log 與系統匣。
