# ARCHITECTURE.md — 音律工坊 · SonicCraft 架構現況檔

> 記錄「音律工坊 · SonicCraft」的實際模組架構、目錄結構與核心資料流。

## 1. 系統總覽
本專案為單一跨平台桌面應用程式，採用「**無框頂部列 + 左側工具導覽（210px）+ 右側工作區 + 底部可展開任務列（36px / 220px）**」Dark Studio 設計。所有工具共用同一套背景任務引擎、日誌與斷點續傳機制。

```text
+---------------------------------------------------------------+
|  UI Layer (Flutter Desktop + shadcn_ui Dark Studio)           |
|  [音量平均化頁面]   [MP3 合併頁面]   [底部可展開任務與 Log 列]  |
+------------------------------+--------------------------------+
                               | 提交任務 / 監聽狀態與 Log Stream
+------------------------------v--------------------------------+
|  Core Services Layer (共用核心層)                              |
|  - TaskEngine (CPU 動態併發控制、佇列管理、取消)               |
|  - SessionService (task_session.json 原子讀寫與崩潰復原)       |
|  - LogService (logs/YYYY-MM-DD_HHMMSS.log + 即時 Stream)      |
|  - BinaryLocator (跨平台二進位檔定位與低優先權參數包裝)         |
+------------------------------+--------------------------------+
                               | 呼叫指令（參數陣列）
+------------------------------v--------------------------------+
|  Audio Engine Wrapper (底層封裝)                              |
|  - FfmpegService (loudnorm / concat / 時間紀錄檔輸出)          |
|  - FfprobeService (精準毫秒時長、取樣率、聲道數、曲目編號)      |
+---------------------------------------------------------------+
```

## 2. 實際專案目錄結構
```text
.github/
└── workflows/
    └── build.yml                   # 可勾選平台的手動編譯 workflow
docs/                               # 專案規格與交接文件
lib/
├── main.dart                       # window_manager 0.7.2 nativeapi 無框視窗初始化
├── app/
│   ├── app.dart                    # ShadApp、MainShell、復原檢查與背景掃描
│   └── theme.dart                  # Dark Studio Token、ShadThemeData 與 tabularFigures
├── core/
│   ├── models/
│   │   ├── audio_file_item.dart    # AudioFileItem / AudioProbeStatus
│   │   └── task_session.dart       # ToolType / TaskStatus / SessionStatus / TaskItem / TaskSession
│   ├── services/
│   │   ├── binary_locator.dart     # ffmpeg / ffprobe 路徑解析與低優先權包裝
│   │   ├── ffmpeg_service.dart     # loudnorm（保留 metadata/封面）與 concat 合併
│   │   ├── ffprobe_service.dart    # 時長/規格讀取與併發掃描（maxConcurrent = 4）
│   │   ├── log_service.dart        # 非同步磁碟日誌與 UI Stream
│   │   ├── session_service.dart    # task_session.json 原子寫入與啟動復原
│   │   └── task_engine.dart        # 動態 CPU 併發池與子行程管理
│   └── utils/
│       ├── natural_sort.dart       # 自然排序比較器
│       ├── path_utils.dart         # package:path、原子替換、concat 跳脫、遞迴掃描
│       └── time_formatter.dart     # 毫秒轉 HH:MM:SS、檔案大小、Log 時間戳記
└── features/
    ├── normalize/
    │   └── normalize_view.dart     # 工具 1：音量平均化工作區
    ├── merge/
    │   └── merge_view.dart         # 工具 2：MP3 合併與時間軸工作區
    └── queue/
        └── bottom_task_bar.dart    # 共用底部任務列與等寬 Log 檢視器
test/
└── core_services_test.dart         # 核心服務與規則單元測試
```

## 3. 核心資料流：任務執行與斷點續傳
1. **建立任務**：使用者於工具頁加入 MP3 後，先渲染清單並於背景以併發上限 4 掃描 `ffprobe`；按下「開始執行」後建立並原子寫入 `task_session.json`（`status: "running"`）。
2. **排程執行**：`TaskEngine` 依 `max(1, (CPU * 0.5).floor())` 上限啟動低優先權 FFmpeg 子行程。
3. **進度回報**：每更新項目狀態，立即原子寫入 `task_session.json` 並透過 `LogService` 同步寫入磁碟與 UI。
4. **異常重啟復原**：App 啟動完成後（`addPostFrameCallback`）檢查 `task_session.json`，若存在 `status: "running"` 的紀錄：
   - 清理殘留的 `*.tmp.mp3` 暫存檔。
   - 將停留在 `processing` 的項目重置為 `pending`。
   - 彈出 `ShadDialog.alert` 詢問「忽略並清除」或「繼續執行」。
5. **完成清理**：所有任務成功結束後自動清除 `task_session.json`。
