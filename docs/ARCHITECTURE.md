# ARCHITECTURE.md — 音律工坊 · SonicCraft 架構現況檔

> 記錄「音律工坊 · SonicCraft」的實際模組架構、目錄結構與核心資料流。

## 1. 系統總覽
本專案為單一跨平台桌面應用程式，採用「**無框頂部列 + 左側工具導覽（210px）+ 右側工作區 + 底部可展開任務列（36px / 220px）**」Studio 細邊框設計，支援 15 種暗／亮主題（3 × 5 網格）與全域字型縮放。所有工具共用同一套背景任務引擎、日誌、系統匣與斷點續傳機制。

```text
+----------------------------------------------------------------------------+
|  UI Layer (Flutter Desktop + shadcn_ui + StudioThemeScope)                 |
|  [音量平均化]  [MP3 合併]  [編碼與繁簡修正]  [系統設定 (含返回鍵)]           |
|  [MP3 完整資訊對話框]      [底部可展開任務與 Log 列]                         |
+------------------------------------+---------------------------------------+
                                     | 提交任務 / 監聽狀態與 Log Stream
+------------------------------------v---------------------------------------+
|  Core Services Layer (共用核心層)                                           |
|  - TaskEngine (CPU 動態併發控制、佇列管理、取消狀態同步)                      |
|  - SessionService (task_session.json 原子讀寫與崩潰復原)                    |
|  - LogService (logs/YYYY-MM-DD_HHMMSS.log + 即時 Stream)                   |
|  - BinaryLocator (偵測/版本/手動目錄/自動安裝與更新檢查/低優先權包裝)          |
|  - TrayService (nativeapi TrayIcon、進度百分比、停止目前任務/還原)           |
|  - SingleInstanceService (loopback 喚醒 socket + FileLock.exclusive)       |
|  - SettingsService (settings.json 持久化，位於 app_settings.dart)           |
+------------------------------------+---------------------------------------+
                                     | 呼叫指令（參數陣列）
+------------------------------------v---------------------------------------+
|  Audio Engine & Text Utils Layer (底層封裝)                                 |
|  - FfmpegService (loudnorm / concat / 時間紀錄檔 / 標籤重寫)                |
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
│   ├── app.dart                        # ShadApp、MainShell、上一頁返回、清空/停止同步
│   └── theme.dart                      # 15 種主題（8 暗 / 7 亮）、StudioThemeScope、字型縮放
├── core/
│   ├── models/
│   │   ├── app_settings.dart           # AppSettings 與 SettingsService（settings.json）
│   │   ├── audio_file_item.dart        # AudioFileItem / AudioProbeStatus
│   │   └── task_session.dart           # ToolType / TaskStatus / SessionStatus / TaskSession
│   ├── services/
│   │   ├── binary_locator.dart         # ffmpeg/ffprobe 偵測、版本、安裝、更新檢查、低優先權
│   │   ├── ffmpeg_service.dart         # loudnorm、concat、章節時間軸與 metadata 重寫
│   │   ├── ffprobe_service.dart        # 時長/規格/封面/標籤讀取與併發掃描（上限 4）
│   │   ├── log_service.dart            # 非同步磁碟日誌與 UI Stream
│   │   ├── session_service.dart        # task_session.json 原子寫入與啟動復原
│   │   ├── single_instance_service.dart# 單一程式實體（socket 喚醒 + OS 獨佔鎖）
│   │   ├── task_engine.dart            # 動態 CPU 併發池、子行程管理與取消標記
│   │   └── tray_service.dart           # 系統匣圖示、即時進度文字與右鍵選單
│   └── utils/
│       ├── natural_sort.dart           # 自然排序比較器
│       ├── path_utils.dart             # package:path、保留根目錄輸出、原子替換、安全改名
│       ├── s2t_map.dart                # OpenCC STCharacters.txt 繁簡字表
│       ├── text_encoding_fixer.dart    # 中文/日文亂碼修復、雙重亂碼還原與 S2T
│       └── time_formatter.dart         # 毫秒轉 HH:MM:SS、檔案大小、Log 時間戳記
└── features/
    ├── normalize/
    │   └── normalize_view.dart         # 工具 1：音量平均化工作區
    ├── merge/
    │   └── merge_view.dart             # 工具 2：MP3 合併與時間軸工作區
    ├── text_fix/
    │   └── text_fix_view.dart          # 工具 3：編碼與繁簡修正工作區
    ├── queue/
    │   ├── bottom_task_bar.dart        # 共用底部任務列與等寬 Log 檢視器
    │   └── mp3_info_dialog.dart        # MP3 完整資訊檢視對話框
    └── settings/
        └── settings_view.dart          # 系統設定頁（返回鍵、引擎按鈕列、3×5 主題網格）
test/
└── core_services_test.dart             # 核心服務、編碼修復、主題、路徑與取消單元測試（18 項）
```

## 3. 核心資料流
### A. 啟動與單一實體檢查
1. `main()` 先呼叫 `SingleInstanceService.acquireOrNotifyExisting()`：先嘗試連線既有 loopback socket（解決 POSIX `fcntl()` 同行程鎖限制），若已有實體執行則發送喚醒訊號並退出；否則取得 `FileLock.exclusive` 並啟動監聽。
2. 初始化無框視窗（`window_manager 0.7.2` `nativeapi`）後載入 `settings.json`（舊版不存在的主題 ID 如 `rose_dusk` 安全回退至 `dark_studio`）。
3. 啟動後（`addPostFrameCallback`）執行 `ffmpeg`/`ffprobe` 偵測與 `task_session.json` 異常復原檢查。

### B. 任務執行、停止同步與清空清單
1. **建立任務**：拖入檔案或資料夾時記錄 `sourceRootDir`，先顯示清單再於背景以併發上限 4 掃描 `ffprobe`；按下「開始執行」後建立並原子寫入 `task_session.json`。
2. **保留目錄輸出**：`PathUtils.buildPreservedOutputPath` 預設 `includeRootFolderName = true`，從使用者所選根目錄那一層開始建立輸出路徑。
3. **停止任務**：呼叫 `TaskEngine.cancel()` 後立即更新 `_statusSummary`、Log 與系統匣；引擎結束前將所有剩餘 `pending` / `processing` 項目統一標記為 `TaskStatus.cancelled`，將 `TaskSession.status` 設為 `SessionStatus.cancelled`，底部進度條切換至 `warning` 色彩並輸出統計（已完成／已取消／失敗／總計）。
4. **清空清單**：遞增 `_scanGeneration` 丟棄尚未完成的背景掃描結果，清空該工具項目與對應的舊 `_activeSession`，並同步更新底部狀態列、Log 與系統匣。

### C. 異常重啟復原
- 若 `task_session.json` 存在 `status: "running"` 的紀錄：自動清理殘留 `*.tmp.mp3`、將 `processing` 重置為 `pending`，並彈出 `ShadDialog.alert` 詢問「忽略並清除」或「繼續執行」。
- 任務成功結束後自動清除 `task_session.json`。
