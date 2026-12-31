import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:path/path.dart' as p;
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../core/models/app_settings.dart';
import '../core/models/audio_file_item.dart';
import '../core/models/task_session.dart';
import '../core/services/audio_preview_service.dart';
import '../core/services/audio_tools_service.dart';
import '../core/services/binary_locator.dart';
import '../core/services/ffmpeg_service.dart';
import '../core/services/ffprobe_service.dart';
import '../core/services/log_service.dart';
import '../core/services/session_service.dart';
import '../core/services/single_instance_service.dart';
import '../core/services/task_engine.dart';
import '../core/services/tray_service.dart';
import '../core/utils/natural_sort.dart';
import '../core/utils/path_utils.dart';
import '../core/utils/text_encoding_fixer.dart';
import '../features/convert_format/convert_format_view.dart';
import '../features/denoise/denoise_view.dart';
import '../features/edit_trim_fade/edit_trim_fade_view.dart';
import '../features/extract_audio/extract_audio_view.dart';
import '../features/health_check/health_check_view.dart';
import '../features/id3_editor/id3_editor_view.dart';
import '../features/merge/merge_view.dart';
import '../features/normalize/normalize_view.dart';
import '../features/queue/bottom_task_bar.dart';
import '../features/queue/mp3_info_dialog.dart';
import '../features/settings/settings_view.dart';
import '../features/split_silence/split_silence_view.dart';
import '../features/text_fix/text_fix_view.dart';
import '../features/trim_silence/trim_silence_view.dart';
import 'sidebar_widgets.dart';
import 'theme.dart';

enum _AppPage {
  normalize,
  merge,
  textFix,
  id3Edit,
  healthCheck,
  trimSilence,
  splitSilence,
  editTrimFade,
  extractAudio,
  denoise,
  convertFormat,
  settings,
}

/// 音律工坊 · SonicCraft 應用程式根節點（支援 15 種主題與全域字型縮放）。
class Mp3ToolboxApp extends StatefulWidget {
  const Mp3ToolboxApp({super.key, this.singleInstanceService});

  final SingleInstanceService? singleInstanceService;

  @override
  State<Mp3ToolboxApp> createState() => _Mp3ToolboxAppState();
}

class _Mp3ToolboxAppState extends State<Mp3ToolboxApp> {
  final SettingsService _settingsService = SettingsService();
  AppSettings _settings = const AppSettings();
  bool _settingsLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final loaded = await _settingsService.load();
    BinaryLocator.customDirectory = loaded.customFfmpegDir;
    if (!mounted) return;
    setState(() {
      _settings = loaded;
      _settingsLoaded = true;
    });
  }

  Future<void> _updateSettings(AppSettings next) async {
    BinaryLocator.customDirectory = next.customFfmpegDir;
    setState(() => _settings = next);
    await _settingsService.save(next);
  }

  @override
  Widget build(BuildContext context) {
    final palette = resolveStudioTheme(_settings.themeId);
    final theme = buildStudioTheme(palette);
    return StudioThemeScope(
      palette: palette,
      child: ShadApp(
        title: '音律工坊 · SonicCraft',
        debugShowCheckedModeBanner: false,
        themeMode: palette.isLight ? ThemeMode.light : ThemeMode.dark,
        theme: theme,
        darkTheme: theme,
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(
              textScaler: TextScaler.linear(_settings.textScaleFactor),
            ),
            child: child ?? const SizedBox.shrink(),
          );
        },
        home: MainShell(
          settings: _settings,
          settingsLoaded: _settingsLoaded,
          onSettingsChanged: _updateSettings,
          singleInstanceService: widget.singleInstanceService,
        ),
      ),
    );
  }
}

/// 主框架：無框頂部列 + 左側導覽欄（210px）+ 右側工作區 + 底部可展開任務列 + 系統匣。
class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.settings,
    required this.settingsLoaded,
    required this.onSettingsChanged,
    this.singleInstanceService,
  });

  final AppSettings settings;
  final bool settingsLoaded;
  final Future<void> Function(AppSettings next) onSettingsChanged;
  final SingleInstanceService? singleInstanceService;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late final LogService _logService;
  late final SessionService _sessionService;
  late final FfprobeService _ffprobeService;
  late final TaskEngine _taskEngine;
  late final FfmpegService _ffmpegService;
  late final AudioToolsService _audioToolsService;
  late final TrayService _trayService;
  late final AudioPreviewService _audioPreviewService;

  ListenerId? _closeListenerId;
  bool _quitting = false;
  bool _hydratedPrefs = false;

  _AppPage _activePage = _AppPage.normalize;
  _AppPage _previousPage = _AppPage.normalize;

  // 左選單折疊狀態
  bool _coreGroupExpanded = true;
  bool _fixGroupExpanded = true;
  bool _editGroupExpanded = true;
  bool _extraGroupExpanded = true;

  // 試聽與上次輸出目錄
  String? _playingPath;
  String? _lastOutputDir;

  // FFmpeg / FFprobe 環境狀態
  FfmpegEnvironmentStatus? _envStatus;
  FfmpegUpdateStatus? _updateStatus;
  bool _isCheckingEnv = false;
  bool _isCheckingUpdate = false;
  bool _isInstallingFfmpeg = false;
  String? _installMessage;

  // 工具 1：音量平均化狀態
  final List<AudioFileItem> _normalizeItems = <AudioFileItem>[];
  final Map<String, TaskStatus> _normalizeStatuses = <String, TaskStatus>{};
  double _targetLufs = -16.0;
  bool _overwriteOriginal = true;
  String? _normalizeOutputDir;
  bool _preserveFolderStructure = true;

  // 工具 2：MP3 合併狀態
  final List<AudioFileItem> _mergeItems = <AudioFileItem>[];
  MergeSortMode _mergeSortMode = MergeSortMode.naturalName;
  bool _normalizeBeforeMerge = false;
  double _mergeGapSeconds = 0;

  // 工具 3：編碼與繁簡修正狀態
  final List<AudioFileItem> _textFixItems = <AudioFileItem>[];
  final Map<String, TaskStatus> _textFixStatuses = <String, TaskStatus>{};
  bool _textFixConvertS2T = false;
  bool _textFixFolderNames = false;

  // 工具 4：影片抽音訊狀態
  final List<AudioFileItem> _extractItems = <AudioFileItem>[];
  final Map<String, TaskStatus> _extractStatuses = <String, TaskStatus>{};
  int _extractBitrateKbps = 192;
  bool _extractSaveBesideSource = true;
  String? _extractOutputDir;

  // 工具 5：簡易降噪與人聲增強狀態
  final List<AudioFileItem> _denoiseItems = <AudioFileItem>[];
  final Map<String, TaskStatus> _denoiseStatuses = <String, TaskStatus>{};
  DenoisePreset _denoisePreset = DenoisePreset.lightNoise;
  bool _denoiseOverwriteOriginal = true;
  String? _denoiseOutputDir;

  // Wave 2：ID3 標籤批次編輯（預設另存）
  final List<AudioFileItem> _id3Items = <AudioFileItem>[];
  final Map<String, TaskStatus> _id3Statuses = <String, TaskStatus>{};
  final TextEditingController _id3ArtistController = TextEditingController();
  final TextEditingController _id3AlbumController = TextEditingController();
  final TextEditingController _id3YearController = TextEditingController();
  final TextEditingController _id3GenreController = TextEditingController();
  bool _id3AutoNumber = false;
  bool _id3ParseFromFilename = false;
  String? _id3CoverPath;
  bool _id3Overwrite = false;
  String? _id3OutputDir;

  // Wave 2：檔案健檢與壞檔掃描
  final List<AudioFileItem> _healthItems = <AudioFileItem>[];
  final Map<String, TaskStatus> _healthStatuses = <String, TaskStatus>{};
  final Map<String, HealthCheckResult> _healthResults =
      <String, HealthCheckResult>{};

  // Wave 2：音質規格批次轉換（預設另存）
  final List<AudioFileItem> _convertItems = <AudioFileItem>[];
  final Map<String, TaskStatus> _convertStatuses = <String, TaskStatus>{};
  int _convertBitrateKbps = 192;
  int? _convertSampleRateHz;
  int? _convertChannels;
  bool _convertOverwrite = false;
  String? _convertOutputDir;

  // Wave 3：頭尾靜音自動裁切（預設另存）
  final List<AudioFileItem> _trimItems = <AudioFileItem>[];
  final Map<String, TaskStatus> _trimStatuses = <String, TaskStatus>{};
  double _trimThresholdDb = -40.0;
  double _trimMinDurationSec = 0.5;
  bool _trimOverwrite = false;
  String? _trimOutputDir;

  // Wave 3：自動偵測靜音分割（固定另存）
  final List<AudioFileItem> _splitItems = <AudioFileItem>[];
  final Map<String, TaskStatus> _splitStatuses = <String, TaskStatus>{};
  final Map<String, int> _splitCounts = <String, int>{};
  double _splitThresholdDb = -40.0;
  double _splitMinSilenceSec = 1.5;
  String? _splitOutputDir;

  // Wave 3：剪輯／淡入淡出／變速（預設另存）
  final List<AudioFileItem> _editItems = <AudioFileItem>[];
  final Map<String, TaskStatus> _editStatuses = <String, TaskStatus>{};
  final TextEditingController _editStartController = TextEditingController();
  final TextEditingController _editEndController = TextEditingController();
  double _editFadeInSec = 0;
  double _editFadeOutSec = 0;
  double _editSpeed = 1.0;
  bool _editOverwrite = false;
  String? _editOutputDir;

  // 共用任務執行狀態
  final Map<ToolType, String> _selectedItemIdByTool = <ToolType, String>{};
  TaskSession? _activeSession;
  bool _isRunning = false;
  String _statusSummary = '';
  int _scanGeneration = 0;

  @override
  void initState() {
    super.initState();
    _applyRememberedPrefs(widget.settings);

    _logService = LogService();
    _sessionService = SessionService(logService: _logService);
    _ffprobeService = FfprobeService(logService: _logService);
    _taskEngine = TaskEngine(
      sessionService: _sessionService,
      logService: _logService,
    );
    _ffmpegService = FfmpegService(
      taskEngine: _taskEngine,
      ffprobeService: _ffprobeService,
      logService: _logService,
    );
    _audioToolsService = AudioToolsService(taskEngine: _taskEngine);
    _audioPreviewService = AudioPreviewService(logService: _logService);
    _audioPreviewService.playingPathNotifier.addListener(_onPlayingChanged);
    _trayService = TrayService(
      onShowWindow: _restoreFromTray,
      onCancelTask: _cancelActiveTask,
      onQuitApp: _quitFromTray,
    );

    _logService.init().then((_) {
      _logService.info(
        'SYSTEM',
        '音律工坊 · SonicCraft 已啟動（CPU 邏輯核心 ${Platform.numberOfProcessors}，任務併發上限 ${_taskEngine.maxConcurrent}）',
      );
    });

    _trayService.init();
    _installCloseListener();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _detectFfmpegEnvironment();
      _checkUnfinishedTask();
    });
  }

  void _applyRememberedPrefs(AppSettings s) {
    _preserveFolderStructure = s.preserveFolderStructure;
    _textFixConvertS2T = s.autoConvertS2T;
    _textFixFolderNames = s.fixFolderNames;
    _targetLufs = s.lastTargetLufs;
    _overwriteOriginal = s.lastNormalizeOverwrite;
    _normalizeOutputDir = s.lastNormalizeOutputDir;
    _mergeGapSeconds = s.lastMergeGapSeconds;
    _normalizeBeforeMerge = s.lastMergeNormalizeBefore;
    _extractBitrateKbps = s.lastExtractBitrateKbps;
    _extractSaveBesideSource = s.lastExtractSaveBeside;
    _extractOutputDir = s.lastExtractOutputDir;
    _denoisePreset = DenoisePreset.values.firstWhere(
      (e) => e.name == s.lastDenoisePreset,
      orElse: () => DenoisePreset.lightNoise,
    );
    _denoiseOverwriteOriginal = s.lastDenoiseOverwrite;
    _denoiseOutputDir = s.lastDenoiseOutputDir;
    _id3Overwrite = s.lastId3Overwrite;
    _id3OutputDir = s.lastId3OutputDir;
    _convertBitrateKbps = s.lastConvertBitrateKbps;
    _convertSampleRateHz = s.lastConvertSampleRateHz;
    _convertChannels = s.lastConvertChannels;
    _convertOverwrite = s.lastConvertOverwrite;
    _convertOutputDir = s.lastConvertOutputDir;
    _trimThresholdDb = s.lastTrimThresholdDb;
    _trimMinDurationSec = s.lastTrimMinDurationSec;
    _trimOverwrite = s.lastTrimOverwrite;
    _trimOutputDir = s.lastTrimOutputDir;
    _splitThresholdDb = s.lastSplitThresholdDb;
    _splitMinSilenceSec = s.lastSplitMinSilenceSec;
    _splitOutputDir = s.lastSplitOutputDir;
    _editFadeInSec = s.lastEditFadeInSec;
    _editFadeOutSec = s.lastEditFadeOutSec;
    _editSpeed = s.lastEditSpeed;
    _editOverwrite = s.lastEditOverwrite;
    _editOutputDir = s.lastEditOutputDir;
  }

  void _onPlayingChanged() {
    if (!mounted) return;
    setState(() => _playingPath = _audioPreviewService.playingPath);
  }

  void _persistPrefs(AppSettings next) {
    unawaited(widget.onSettingsChanged(next));
  }

  Future<void> _togglePreview(String filePath) async {
    final result = await _audioPreviewService.toggle(filePath);
    if (!mounted) return;
    if (result.usedFallback) {
      setState(() => _statusSummary = result.message);
    }
  }

  Future<void> _openLastOutputFolder() async {
    final dir = _lastOutputDir;
    if (dir == null || dir.isEmpty) return;
    await PathUtils.openFolderInExplorer(dir);
  }

  @override
  void didUpdateWidget(covariant MainShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.settingsLoaded && !_hydratedPrefs) {
      _hydratedPrefs = true;
      setState(() => _applyRememberedPrefs(widget.settings));
    }
    if (oldWidget.settings.autoConvertS2T != widget.settings.autoConvertS2T) {
      setState(() {
        _textFixConvertS2T = widget.settings.autoConvertS2T;
      });
    }
    if (oldWidget.settings.fixFolderNames != widget.settings.fixFolderNames) {
      setState(() {
        _textFixFolderNames = widget.settings.fixFolderNames;
      });
    }
    if (oldWidget.settings.preserveFolderStructure !=
        widget.settings.preserveFolderStructure) {
      setState(() {
        _preserveFolderStructure = widget.settings.preserveFolderStructure;
      });
    }
    if (oldWidget.settings.customFfmpegDir != widget.settings.customFfmpegDir) {
      _detectFfmpegEnvironment();
    }
  }

  @override
  void dispose() {
    _scanGeneration++;
    _taskEngine.cancel();
    _id3ArtistController.dispose();
    _id3AlbumController.dispose();
    _id3YearController.dispose();
    _id3GenreController.dispose();
    _editStartController.dispose();
    _editEndController.dispose();
    _audioPreviewService.playingPathNotifier.removeListener(_onPlayingChanged);
    _audioPreviewService.dispose();
    if (_closeListenerId != null) {
      WindowManager.instance.getCurrent()?.removeListener(_closeListenerId!);
    }
    _trayService.dispose();
    widget.singleInstanceService?.dispose();
    _logService.dispose();
    super.dispose();
  }

  void _installCloseListener() {
    if (!(Platform.isMacOS || Platform.isWindows || Platform.isLinux)) return;
    final window = WindowManager.instance.getCurrent();
    if (window == null) return;
    _closeListenerId = window.addListener((event) {
      if (event is WindowCloseRequestedEvent &&
          widget.settings.minimizeToTrayOnClose &&
          !_quitting &&
          _trayService.isSupported) {
        event.request.cancel();
        window.hide();
        _logService.info('SYSTEM', '已縮至系統匣，可在系統匣圖示查看進度');
      }
    });
  }

  void _minimizeToTray() {
    final window = WindowManager.instance.getCurrent();
    if (window == null) return;
    if (_trayService.isSupported) {
      window.hide();
      _updateTrayStatus();
      _logService.info('SYSTEM', '已縮至系統匣，點擊系統匣圖示可還原視窗');
    } else {
      window.minimize();
    }
  }

  void _restoreFromTray() {
    final window = WindowManager.instance.getCurrent();
    if (window == null) return;
    window.show();
    window.focus();
  }

  void _quitFromTray() {
    _quitting = true;
    _taskEngine.cancel();
    _trayService.dispose();
    exit(0);
  }

  void _navigateToPage(_AppPage page) {
    if (page == _activePage) return;
    setState(() {
      if (_activePage != _AppPage.settings) {
        _previousPage = _activePage;
      }
      _activePage = page;
    });
  }

  String get _settingsBackLabel => switch (_previousPage) {
    _AppPage.normalize => '返回音量平均化',
    _AppPage.merge => '返回 MP3 合併',
    _AppPage.textFix => '返回編碼與繁簡修正',
    _AppPage.id3Edit => '返回 ID3 標籤編輯',
    _AppPage.healthCheck => '返回檔案健檢',
    _AppPage.trimSilence => '返回頭尾靜音裁切',
    _AppPage.splitSilence => '返回自動靜音分割',
    _AppPage.editTrimFade => '返回剪輯／淡入／變速',
    _AppPage.extractAudio => '返回影片抽音訊',
    _AppPage.denoise => '返回簡易降噪',
    _AppPage.convertFormat => '返回規格批次轉換',
    _AppPage.settings => '返回主頁',
  };

  void _clearToolList(ToolType tool) {
    if (_isRunning) return;
    setState(() {
      _scanGeneration++;
      switch (tool) {
        case ToolType.normalize:
          _normalizeItems.clear();
          _normalizeStatuses.clear();
        case ToolType.merge:
          _mergeItems.clear();
        case ToolType.textFix:
          _textFixItems.clear();
          _textFixStatuses.clear();
        case ToolType.extractAudio:
          _extractItems.clear();
          _extractStatuses.clear();
        case ToolType.denoise:
          _denoiseItems.clear();
          _denoiseStatuses.clear();
        case ToolType.id3Edit:
          _id3Items.clear();
          _id3Statuses.clear();
        case ToolType.healthCheck:
          _healthItems.clear();
          _healthStatuses.clear();
          _healthResults.clear();
        case ToolType.convertFormat:
          _convertItems.clear();
          _convertStatuses.clear();
        case ToolType.trimSilence:
          _trimItems.clear();
          _trimStatuses.clear();
        case ToolType.splitSilence:
          _splitItems.clear();
          _splitStatuses.clear();
          _splitCounts.clear();
        case ToolType.editTrimFade:
          _editItems.clear();
          _editStatuses.clear();
      }
      _selectedItemIdByTool.remove(tool);
      if (_activeSession?.toolType == tool) {
        _activeSession = null;
      }
      _statusSummary = '已清空「${tool.displayName}」清單，就緒';
    });
    _logService.info(tool.logTag, '已清空「${tool.displayName}」清單與狀態訊息');
    _updateTrayStatus();
  }

  void _selectItem(ToolType tool, String itemId) {
    setState(() => _selectedItemIdByTool[tool] = itemId);
  }

  void _removeItemById(ToolType tool, String id) {
    if (_isRunning) return;
    setState(() {
      switch (tool) {
        case ToolType.normalize:
          _normalizeItems.removeWhere((e) => e.id == id);
          _normalizeStatuses.remove(id);
        case ToolType.merge:
          _mergeItems.removeWhere((e) => e.id == id);
        case ToolType.textFix:
          _textFixItems.removeWhere((e) => e.id == id);
          _textFixStatuses.remove(id);
        case ToolType.extractAudio:
          _extractItems.removeWhere((e) => e.id == id);
          _extractStatuses.remove(id);
        case ToolType.denoise:
          _denoiseItems.removeWhere((e) => e.id == id);
          _denoiseStatuses.remove(id);
        case ToolType.id3Edit:
          _id3Items.removeWhere((e) => e.id == id);
          _id3Statuses.remove(id);
        case ToolType.healthCheck:
          final removed = _healthItems.where((e) => e.id == id).firstOrNull;
          _healthItems.removeWhere((e) => e.id == id);
          _healthStatuses.remove(id);
          if (removed != null) _healthResults.remove(removed.path);
        case ToolType.convertFormat:
          _convertItems.removeWhere((e) => e.id == id);
          _convertStatuses.remove(id);
        case ToolType.trimSilence:
          _trimItems.removeWhere((e) => e.id == id);
          _trimStatuses.remove(id);
        case ToolType.splitSilence:
          _splitItems.removeWhere((e) => e.id == id);
          _splitStatuses.remove(id);
          _splitCounts.remove(id);
        case ToolType.editTrimFade:
          _editItems.removeWhere((e) => e.id == id);
          _editStatuses.remove(id);
      }
      if (_selectedItemIdByTool[tool] == id) {
        _selectedItemIdByTool.remove(tool);
      }
    });
  }

  bool _removeSelectedItem() {
    final tool = _activeToolType;
    if (tool == null || _isRunning) return false;
    final selectedId = _selectedItemIdByTool[tool];
    if (selectedId == null) return false;
    final exists = _listForTool(tool).any((e) => e.id == selectedId);
    if (!exists) {
      _selectedItemIdByTool.remove(tool);
      return false;
    }
    _removeItemById(tool, selectedId);
    return true;
  }

  String _formatSessionSummary(String label, TaskSession session) {
    final cancelled = session.items
        .where((i) => i.status == TaskStatus.cancelled)
        .length;
    if (session.status == SessionStatus.cancelled) {
      return '$label已停止：已完成 ${session.completedCount}/${session.totalCount}（已取消 $cancelled'
          '${session.failedCount > 0 ? '、失敗 ${session.failedCount}' : ''}）';
    }
    return '$label：已完成 ${session.completedCount}/${session.totalCount}'
        '${session.failedCount > 0 ? '（失敗 ${session.failedCount}）' : ''}';
  }

  void _cancelActiveTask() {
    if (!_isRunning) return;
    _taskEngine.cancel();
    setState(() {
      _statusSummary = '正在停止任務，等待目前項目結束...';
    });
    _logService.warn('SYSTEM', '使用者已請求停止目前任務，正在中止子行程...');
    _updateTrayStatus();
  }

  void _updateTrayStatus() {
    final session = _activeSession;
    final pct = session != null && session.totalCount > 0
        ? (session.progress * 100).round()
        : null;
    _trayService.updateProgress(
      statusText: _statusSummary.isNotEmpty
          ? _statusSummary
          : (_isRunning ? '執行中...' : '就緒'),
      isRunning: _isRunning,
      progressPercent: pct,
    );
  }

  Future<void> _detectFfmpegEnvironment() async {
    if (_isCheckingEnv) return;
    setState(() => _isCheckingEnv = true);
    final status = await BinaryLocator.detectEnvironment(
      customDir: widget.settings.customFfmpegDir,
    );
    if (!mounted) return;
    setState(() {
      _envStatus = status;
      _isCheckingEnv = false;
    });

    if (status.isReady) {
      _logService.info(
        'SYSTEM',
        '已偵測到音訊引擎：${status.ffmpeg.versionLine ?? 'ffmpeg'} | ${status.ffprobe.versionLine ?? 'ffprobe'}',
      );
    } else {
      _logService.warn(
        'SYSTEM',
        '尚未偵測到完整的 ffmpeg / ffprobe，請前往「設定」手動選取目錄或執行自動安裝。',
      );
    }
  }

  Future<void> _pickFfmpegDirectory() async {
    final dirPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '選擇包含 ffmpeg / ffprobe 的資料夾',
    );
    if (dirPath == null || dirPath.isEmpty) return;
    await widget.onSettingsChanged(
      widget.settings.copyWith(customFfmpegDir: dirPath),
    );
  }

  Future<void> _checkFfmpegUpdate() async {
    if (_isCheckingUpdate) return;
    setState(() => _isCheckingUpdate = true);
    try {
      final status = await BinaryLocator.checkForFfmpegUpdate();
      if (!mounted) return;
      setState(() => _updateStatus = status);
      _logService.info('SYSTEM', 'FFmpeg 更新檢查：${status.message}');
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _updateStatus = FfmpegUpdateStatus(
          checked: false,
          updateAvailable: false,
          message: '檢查更新失敗：$e',
        ),
      );
    } finally {
      if (mounted) setState(() => _isCheckingUpdate = false);
    }
  }

  Future<void> _autoInstallFfmpeg({bool isUpgrade = false}) async {
    if (_isInstallingFfmpeg) return;
    setState(() {
      _isInstallingFfmpeg = true;
      _installMessage = isUpgrade
          ? '正在透過系統套件管理員更新 FFmpeg...'
          : '正在透過系統套件管理員安裝 FFmpeg...';
    });

    ({bool success, String message})? result;
    try {
      result = await BinaryLocator.autoInstallFfmpeg(
        isUpgrade: isUpgrade,
        onLog: (line) {
          if (line.trim().isNotEmpty) _logService.info('INSTALL', line.trim());
        },
      );
    } catch (e) {
      result = (success: false, message: '安裝過程發生例外：$e');
      _logService.error('INSTALL', 'FFmpeg 安裝例外：$e');
    } finally {
      if (mounted) {
        setState(() {
          _isInstallingFfmpeg = false;
          _installMessage = result?.message ?? '作業已結束，請重新偵測版本。';
        });
      }
    }

    if (!mounted) return;
    await _detectFfmpegEnvironment();
    if (result.success) {
      await _checkFfmpegUpdate();
    }
  }

  /// 啟動復原檢查：偵測 `task_session.json` 中是否殘留未完成任務，並彈出 `ShadDialog.alert`。
  Future<void> _checkUnfinishedTask() async {
    final unfinished = await _sessionService.recoverUnfinishedSession();
    if (unfinished == null || !mounted) return;

    await showShadDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final palette = StudioThemeScope.of(context);
        return ShadDialog.alert(
          title: const Text('偵測到未完成的任務'),
          description: Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Text(
              '上次執行的「${unfinished.toolType.displayName}」異常中斷'
              '（已完成 ${unfinished.completedCount}/${unfinished.totalCount}，'
              '尚餘 ${unfinished.pendingCount} 個項目）。\n'
              '系統已自動清理殘留的 .tmp.mp3 暫存檔並保護原始檔案，是否要繼續執行？',
              style: StudioTypography.tabular(
                fontSize: 12.5,
                color: palette.textSecondary,
                height: 1.5,
              ),
            ),
          ),
          actions: [
            ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await _sessionService.clear();
                _logService.info('SESSION', '使用者選擇忽略並清除未完成任務紀錄');
              },
              child: const Text('忽略並清除'),
            ),
            ShadButton(
              size: ShadButtonSize.sm,
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _resumeUnfinishedSession(unfinished);
              },
              child: const Text('繼續執行'),
            ),
          ],
        );
      },
    );
  }

  _AppPage _pageForTool(ToolType tool) => switch (tool) {
    ToolType.normalize => _AppPage.normalize,
    ToolType.merge => _AppPage.merge,
    ToolType.textFix => _AppPage.textFix,
    ToolType.extractAudio => _AppPage.extractAudio,
    ToolType.denoise => _AppPage.denoise,
    ToolType.id3Edit => _AppPage.id3Edit,
    ToolType.healthCheck => _AppPage.healthCheck,
    ToolType.convertFormat => _AppPage.convertFormat,
    ToolType.trimSilence => _AppPage.trimSilence,
    ToolType.splitSilence => _AppPage.splitSilence,
    ToolType.editTrimFade => _AppPage.editTrimFade,
  };

  Map<String, TaskStatus>? _statusMapForTool(ToolType tool) => switch (tool) {
    ToolType.normalize => _normalizeStatuses,
    ToolType.merge => null,
    ToolType.textFix => _textFixStatuses,
    ToolType.extractAudio => _extractStatuses,
    ToolType.denoise => _denoiseStatuses,
    ToolType.id3Edit => _id3Statuses,
    ToolType.healthCheck => _healthStatuses,
    ToolType.convertFormat => _convertStatuses,
    ToolType.trimSilence => _trimStatuses,
    ToolType.splitSilence => _splitStatuses,
    ToolType.editTrimFade => _editStatuses,
  };

  Future<void> _resumeUnfinishedSession(TaskSession session) async {
    final tool = session.toolType;
    final restoredItems = <AudioFileItem>[];
    final restoredStatuses = <String, TaskStatus>{};

    for (final taskItem in session.items) {
      final file = File(taskItem.sourcePath);
      final stat = await file.exists() ? await file.stat() : null;
      restoredItems.add(
        AudioFileItem(
          id: taskItem.id,
          path: taskItem.sourcePath,
          fileName: p.basename(taskItem.sourcePath),
          sizeBytes: stat?.size ?? 0,
          modifiedAt: stat?.modified ?? DateTime.fromMillisecondsSinceEpoch(0),
          durationMs: taskItem.durationMs,
          probeStatus: taskItem.durationMs != null
              ? AudioProbeStatus.ready
              : AudioProbeStatus.pending,
        ),
      );
      restoredStatuses[taskItem.id] = taskItem.status;
    }

    if (!mounted) return;
    final opts = session.options;
    final targetList = _listForTool(tool);
    final statusMap = _statusMapForTool(tool);

    setState(() {
      _activePage = _pageForTool(tool);
      _selectedItemIdByTool.remove(tool);
      targetList
        ..clear()
        ..addAll(restoredItems);
      statusMap
        ?..clear()
        ..addAll(restoredStatuses);
      if (opts['preserveFolderStructure'] is bool) {
        _preserveFolderStructure = opts['preserveFolderStructure'] as bool;
      }
      switch (tool) {
        case ToolType.normalize:
          _targetLufs = (opts['targetLufs'] as num?)?.toDouble() ?? _targetLufs;
          _overwriteOriginal =
              opts['overwriteOriginal'] as bool? ?? _overwriteOriginal;
          _normalizeOutputDir = opts['outputDir'] as String?;
        case ToolType.merge:
          _normalizeBeforeMerge =
              opts['normalizeBeforeMerge'] as bool? ?? _normalizeBeforeMerge;
          if (opts['gapMs'] is num) {
            _mergeGapSeconds = (opts['gapMs'] as num).toDouble() / 1000.0;
          }
        case ToolType.textFix:
          _textFixConvertS2T =
              opts['convertS2T'] as bool? ?? _textFixConvertS2T;
          _textFixFolderNames =
              opts['fixFolderNames'] as bool? ?? _textFixFolderNames;
        case ToolType.extractAudio:
          _extractBitrateKbps =
              (opts['bitrateKbps'] as num?)?.toInt() ?? _extractBitrateKbps;
          _extractSaveBesideSource =
              opts['saveBesideSource'] as bool? ?? _extractSaveBesideSource;
          _extractOutputDir = opts['outputDir'] as String?;
        case ToolType.denoise:
          final presetName = opts['preset'] as String?;
          if (presetName != null) {
            _denoisePreset = DenoisePreset.values.firstWhere(
              (e) => e.name == presetName,
              orElse: () => _denoisePreset,
            );
          }
          _denoiseOverwriteOriginal =
              opts['overwriteOriginal'] as bool? ?? _denoiseOverwriteOriginal;
          _denoiseOutputDir = opts['outputDir'] as String?;
        case ToolType.id3Edit:
          _id3AutoNumber = opts['autoNumber'] as bool? ?? _id3AutoNumber;
          _id3ParseFromFilename =
              opts['parseFromFilename'] as bool? ?? _id3ParseFromFilename;
          _id3Overwrite = opts['overwriteOriginal'] as bool? ?? _id3Overwrite;
          _id3OutputDir = opts['outputDir'] as String?;
        case ToolType.healthCheck:
          _healthResults.clear();
        case ToolType.convertFormat:
          _convertBitrateKbps =
              (opts['bitrateKbps'] as num?)?.toInt() ?? _convertBitrateKbps;
          if (opts.containsKey('sampleRateHz')) {
            _convertSampleRateHz = (opts['sampleRateHz'] as num?)?.toInt();
          }
          if (opts.containsKey('channels')) {
            _convertChannels = (opts['channels'] as num?)?.toInt();
          }
          _convertOverwrite =
              opts['overwriteOriginal'] as bool? ?? _convertOverwrite;
          _convertOutputDir = opts['outputDir'] as String?;
        case ToolType.trimSilence:
          _trimThresholdDb =
              (opts['thresholdDb'] as num?)?.toDouble() ?? _trimThresholdDb;
          _trimMinDurationSec =
              (opts['minDurationSec'] as num?)?.toDouble() ??
              _trimMinDurationSec;
          _trimOverwrite = opts['overwriteOriginal'] as bool? ?? _trimOverwrite;
          _trimOutputDir = opts['outputDir'] as String?;
        case ToolType.splitSilence:
          _splitCounts.clear();
          _splitThresholdDb =
              (opts['thresholdDb'] as num?)?.toDouble() ?? _splitThresholdDb;
          _splitMinSilenceSec =
              (opts['minSilenceSec'] as num?)?.toDouble() ??
              _splitMinSilenceSec;
          _splitOutputDir = opts['outputDir'] as String?;
        case ToolType.editTrimFade:
          _editFadeInSec =
              (opts['fadeInSec'] as num?)?.toDouble() ?? _editFadeInSec;
          _editFadeOutSec =
              (opts['fadeOutSec'] as num?)?.toDouble() ?? _editFadeOutSec;
          _editSpeed = (opts['speed'] as num?)?.toDouble() ?? _editSpeed;
          _editOverwrite = opts['overwriteOriginal'] as bool? ?? _editOverwrite;
          _editOutputDir = opts['outputDir'] as String?;
      }
      if (tool != ToolType.normalize) {
        _activeSession = session;
        _statusSummary = tool == ToolType.merge
            ? '已切換回「MP3 合併」（原合併任務僅保存單筆摘要，請重新加入完整清單）'
            : '已還原「${tool.displayName}」中斷清單（${restoredItems.length} 檔），請確認參數後繼續執行';
      }
    });

    if (tool == ToolType.normalize) {
      await _executeNormalizeSession(session);
      return;
    }

    if (tool == ToolType.merge) {
      await _sessionService.clear();
      return;
    }

    final needProbe = restoredItems
        .where((e) => e.probeStatus == AudioProbeStatus.pending)
        .toList();
    if (needProbe.isNotEmpty) {
      unawaited(_scanDurationsInBackground(needProbe, tool));
    }
    _updateTrayStatus();
  }

  List<AudioFileItem> _listForTool(ToolType tool) => switch (tool) {
    ToolType.normalize => _normalizeItems,
    ToolType.merge => _mergeItems,
    ToolType.textFix => _textFixItems,
    ToolType.extractAudio => _extractItems,
    ToolType.denoise => _denoiseItems,
    ToolType.id3Edit => _id3Items,
    ToolType.healthCheck => _healthItems,
    ToolType.convertFormat => _convertItems,
    ToolType.trimSilence => _trimItems,
    ToolType.splitSilence => _splitItems,
    ToolType.editTrimFade => _editItems,
  };

  String Function(String segment)? get _folderSegmentFixer =>
      widget.settings.fixFolderNames
      ? (segment) => TextEncodingFixer.analyzeText(
          segment,
          convertS2T: widget.settings.autoConvertS2T,
        ).fixed
      : null;

  Future<void> _ingestPaths(List<String> rawPaths, ToolType targetTool) async {
    final isVideo = targetTool == ToolType.extractAudio;
    final entries = isVideo
        ? await PathUtils.collectVideoEntries(rawPaths)
        : await PathUtils.collectMp3Entries(rawPaths);
    if (entries.isEmpty || !mounted) return;

    final targetList = _listForTool(targetTool);
    final existingCanonical = targetList
        .map((item) => p.canonicalize(item.path))
        .toSet();

    final newlyAdded = <AudioFileItem>[];
    for (final entry in entries) {
      final canonical = p.canonicalize(entry.path);
      if (!existingCanonical.add(canonical)) continue;
      final file = File(entry.path);
      final stat = await file.stat();
      newlyAdded.add(
        AudioFileItem(
          id: '${DateTime.now().microsecondsSinceEpoch}_${newlyAdded.length}_$canonical',
          path: entry.path,
          fileName: p.basename(entry.path),
          sizeBytes: stat.size,
          modifiedAt: stat.modified,
          sourceRootDir: entry.sourceRootDir,
          probeStatus: AudioProbeStatus.pending,
        ),
      );
    }

    if (newlyAdded.isEmpty || !mounted) return;

    final mediaLabel = isVideo ? '影片' : 'MP3';
    setState(() {
      targetList.addAll(newlyAdded);
      if (targetTool == ToolType.merge) {
        _applyMergeSort(_mergeSortMode);
      }
      _statusSummary = '已載入 ${newlyAdded.length} 個$mediaLabel，背景掃描資訊與標籤中...';
    });
    _updateTrayStatus();

    _logService.info(
      targetTool.logTag,
      '已載入 ${newlyAdded.length} 個$mediaLabel檔案，開始背景掃描媒體資訊',
    );
    unawaited(_scanDurationsInBackground(newlyAdded, targetTool));
  }

  Future<void> _scanDurationsInBackground(
    List<AudioFileItem> batch,
    ToolType targetTool,
  ) async {
    final generation = _scanGeneration;
    await _ffprobeService.scanBatch(
      batch,
      maxConcurrent: 4,
      isCancelled: () => !mounted || generation != _scanGeneration,
      onItemUpdated: (updated) {
        if (!mounted || generation != _scanGeneration) return;
        final list = _listForTool(targetTool);
        final idx = list.indexWhere((e) => e.id == updated.id);
        if (idx == -1) return;
        setState(() {
          list[idx] = updated;
        });
      },
    );

    if (!mounted || generation != _scanGeneration) return;
    if (!_isRunning) {
      setState(() => _statusSummary = '媒體與標籤資訊掃描完成');
      _updateTrayStatus();
    }
  }

  Future<void> _pickFiles(ToolType targetTool) async {
    final extensions = targetTool == ToolType.extractAudio
        ? PathUtils.videoExtensions.map((e) => e.substring(1)).toList()
        : const <String>['mp3'];
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
      allowMultiple: true,
    );
    if (result == null) return;
    await _ingestPaths(result.paths.whereType<String>().toList(), targetTool);
  }

  Future<void> _pickFolder(ToolType targetTool) async {
    final dirPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: targetTool == ToolType.extractAudio
          ? '選擇包含影片的資料夾'
          : '選擇包含 MP3 的資料夾',
    );
    if (dirPath == null || dirPath.isEmpty) return;
    await _ingestPaths(<String>[dirPath], targetTool);
  }

  Future<void> _pickNormalizeOutputDir() async {
    final dirPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '選擇音量平均化輸出目錄',
    );
    if (dirPath == null || dirPath.isEmpty || !mounted) return;
    setState(() => _normalizeOutputDir = dirPath);
    _persistPrefs(widget.settings.copyWith(lastNormalizeOutputDir: dirPath));
  }

  Future<void> _pickExtractOutputDir() async {
    final dirPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '選擇影片抽音訊輸出目錄',
    );
    if (dirPath == null || dirPath.isEmpty || !mounted) return;
    setState(() => _extractOutputDir = dirPath);
    _persistPrefs(widget.settings.copyWith(lastExtractOutputDir: dirPath));
  }

  Future<void> _pickDenoiseOutputDir() async {
    final dirPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '選擇簡易降噪輸出目錄',
    );
    if (dirPath == null || dirPath.isEmpty || !mounted) return;
    setState(() => _denoiseOutputDir = dirPath);
    _persistPrefs(widget.settings.copyWith(lastDenoiseOutputDir: dirPath));
  }

  void _applyMergeSort(MergeSortMode mode) {
    _mergeSortMode = mode;
    switch (mode) {
      case MergeSortMode.naturalName:
        _mergeItems.sort((a, b) => NaturalSort.compare(a.fileName, b.fileName));
      case MergeSortMode.modifiedTime:
        _mergeItems.sort((a, b) => a.modifiedAt.compareTo(b.modifiedAt));
      case MergeSortMode.duration:
        _mergeItems.sort(
          (a, b) => (a.durationMs ?? 0).compareTo(b.durationMs ?? 0),
        );
      case MergeSortMode.trackNumber:
        _mergeItems.sort((a, b) {
          final ta = a.trackNumber ?? 999999;
          final tb = b.trackNumber ?? 999999;
          final cmp = ta.compareTo(tb);
          return cmp != 0 ? cmp : NaturalSort.compare(a.fileName, b.fileName);
        });
    }
  }

  Map<String, String> _computeTagFixes(
    Map<String, String> tags, {
    required bool convertS2T,
  }) {
    final updates = <String, String>{};
    for (final entry in tags.entries) {
      final res = TextEncodingFixer.analyzeText(
        entry.value,
        convertS2T: convertS2T,
      );
      if (res.changed) updates[entry.key] = res.fixed;
    }
    return updates;
  }

  Future<void> _startNormalize() async {
    if (_isRunning || _normalizeItems.isEmpty) return;
    if (!_overwriteOriginal &&
        (_normalizeOutputDir == null || _normalizeOutputDir!.isEmpty)) {
      return;
    }

    final now = DateTime.now();
    final applyTextFix = widget.settings.applyTextFixInTools;

    final taskItems = _normalizeItems.map((item) {
      final targetName = applyTextFix
          ? TextEncodingFixer.analyzeText(
              item.fileName,
              convertS2T: widget.settings.autoConvertS2T,
            ).fixed
          : item.fileName;
      final outPath = _overwriteOriginal
          ? item.path
          : PathUtils.buildPreservedOutputPath(
              sourcePath: item.path,
              outputDir: _normalizeOutputDir!,
              targetFileName: targetName,
              sourceRootDir: item.sourceRootDir,
              preserveStructure: _preserveFolderStructure,
              includeRootFolderName: true,
              transformFolderSegment: _folderSegmentFixer,
            );
      final tempPath = _overwriteOriginal
          ? PathUtils.buildTempMp3Path(outPath)
          : null;
      return TaskItem(
        id: item.id,
        sourcePath: item.path,
        outputPath: outPath,
        tempPath: tempPath,
        durationMs: item.durationMs,
        status: TaskStatus.pending,
      );
    }).toList();

    final session = TaskSession(
      id: 'norm_${now.millisecondsSinceEpoch}',
      toolType: ToolType.normalize,
      status: SessionStatus.running,
      createdAt: now,
      updatedAt: now,
      items: taskItems,
      options: <String, dynamic>{
        'targetLufs': _targetLufs,
        'overwriteOriginal': _overwriteOriginal,
        'outputDir': _normalizeOutputDir,
        'preserveFolderStructure': _preserveFolderStructure,
        'fixEncodingAndTags': applyTextFix,
        'autoConvertS2T': widget.settings.autoConvertS2T,
        'fixFolderNames': widget.settings.fixFolderNames,
      },
    );

    await _executeNormalizeSession(session);
  }

  Future<void> _executeNormalizeSession(TaskSession session) async {
    final targetLufs =
        (session.options['targetLufs'] as num?)?.toDouble() ?? _targetLufs;
    final fixText = session.options['fixEncodingAndTags'] as bool? ?? false;
    final convertS2T =
        session.options['autoConvertS2T'] as bool? ??
        widget.settings.autoConvertS2T;
    final overwrite =
        session.options['overwriteOriginal'] as bool? ?? _overwriteOriginal;

    setState(() {
      _isRunning = true;
      _activeSession = session;
      _statusSummary = '音量平均化執行中（目標 ${targetLufs.toStringAsFixed(1)} LUFS）...';
      for (final item in session.items) {
        _normalizeStatuses[item.id] = item.status;
      }
    });
    _updateTrayStatus();

    try {
      final finished = await _taskEngine.runSession(
        session: session,
        onSessionUpdated: (updated) {
          if (!mounted) return;
          setState(() {
            _activeSession = updated;
            for (final item in updated.items) {
              _normalizeStatuses[item.id] = item.status;
            }
            _statusSummary = _formatSessionSummary('音量平均化', updated);
          });
          _updateTrayStatus();
        },
        executor: (item, isCancelled, registerProcess) async {
          Map<String, String>? overrideTags;
          if (fixText) {
            final srcItem = _normalizeItems
                .where((e) => e.id == item.id)
                .firstOrNull;
            final tags =
                srcItem?.tags ??
                (await _ffprobeService.probeAudioInfo(item.sourcePath)).tags;
            final fixes = _computeTagFixes(tags, convertS2T: convertS2T);
            if (fixes.isNotEmpty) overrideTags = fixes;
          }

          await _ffmpegService.normalizeFile(
            inputPath: item.sourcePath,
            outputPath: item.outputPath,
            targetLufs: targetLufs,
            overrideTags: overrideTags,
            isCancelled: isCancelled,
            onProcessStarted: registerProcess,
          );

          // 覆蓋原檔且啟用編碼/繁簡修正時，安全更新檔名。
          if (fixText && overwrite && !isCancelled()) {
            final fixedName = TextEncodingFixer.analyzeText(
              p.basename(item.outputPath),
              convertS2T: convertS2T,
            ).fixed;
            if (fixedName != p.basename(item.outputPath)) {
              final renamedPath = await PathUtils.safeRenameFile(
                sourcePath: item.outputPath,
                newFileName: fixedName,
              );
              if (mounted) {
                final idx = _normalizeItems.indexWhere((e) => e.id == item.id);
                if (idx != -1) {
                  setState(() {
                    _normalizeItems[idx] = _normalizeItems[idx].copyWith(
                      path: renamedPath,
                      fileName: p.basename(renamedPath),
                    );
                  });
                }
              }
            }
          }
        },
      );

      if (finished.status == SessionStatus.completed) {
        if (finished.items.isNotEmpty) {
          final outDir = p.dirname(finished.items.first.outputPath);
          if (mounted) {
            setState(() => _lastOutputDir = outDir);
          }
        }
        await SessionService.cleanupTempFilesForSession(finished);
        await _sessionService.clear();
      }
    } finally {
      if (mounted) {
        setState(() => _isRunning = false);
        _updateTrayStatus();
      }
    }
  }

  Future<void> _startMerge() async {
    if (_isRunning || _mergeItems.length < 2) return;

    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: '選擇合併後的 MP3 儲存位置',
      fileName: 'merged_audio.mp3',
      type: FileType.custom,
      allowedExtensions: const <String>['mp3'],
    );
    if (savePath == null || savePath.isEmpty || !mounted) return;

    final outputMp3Path = savePath.toLowerCase().endsWith('.mp3')
        ? savePath
        : '$savePath.mp3';

    final applyTextFix = widget.settings.applyTextFixInTools;
    final gapMs = (_mergeGapSeconds * 1000).round();
    final chapterTitles = applyTextFix
        ? _mergeItems
              .map(
                (item) => TextEncodingFixer.analyzeText(
                  item.baseNameWithoutExtension,
                  convertS2T: widget.settings.autoConvertS2T,
                ).fixed,
              )
              .toList()
        : null;

    final now = DateTime.now();
    final session = TaskSession(
      id: 'merge_${now.millisecondsSinceEpoch}',
      toolType: ToolType.merge,
      status: SessionStatus.running,
      createdAt: now,
      updatedAt: now,
      items: <TaskItem>[
        TaskItem(
          id: 'merge_job',
          sourcePath: _mergeItems.first.path,
          outputPath: outputMp3Path,
          tempPath: PathUtils.buildTempMp3Path(outputMp3Path),
          status: TaskStatus.pending,
        ),
      ],
      options: <String, dynamic>{
        'normalizeBeforeMerge': _normalizeBeforeMerge,
        'gapMs': gapMs,
        'outputMp3Path': outputMp3Path,
        'fixEncodingAndTags': applyTextFix,
      },
    );

    setState(() {
      _isRunning = true;
      _activeSession = session;
      _statusSummary = '準備合併 ${_mergeItems.length} 個 MP3 檔案...';
    });
    _updateTrayStatus();

    try {
      final finished = await _taskEngine.runSession(
        session: session,
        onSessionUpdated: (updated) {
          if (!mounted) return;
          setState(() {
            _activeSession = updated;
            if (updated.status == SessionStatus.cancelled) {
              _statusSummary = _formatSessionSummary('MP3 合併', updated);
            }
          });
          _updateTrayStatus();
        },
        executor: (item, isCancelled, _) async {
          final result = await _ffmpegService.mergeFiles(
            items: List<AudioFileItem>.from(_mergeItems),
            outputMp3Path: outputMp3Path,
            chapterTitles: chapterTitles,
            normalizeBeforeMerge: _normalizeBeforeMerge,
            gapMs: gapMs,
            targetLufs: _targetLufs,
            isCancelled: isCancelled,
            onProgress: (msg) {
              if (!mounted) return;
              setState(() => _statusSummary = msg);
              _updateTrayStatus();
            },
          );
          if (mounted) {
            setState(() {
              _statusSummary =
                  '合併完成：${p.basename(result.outputAudioPath)} + ${p.basename(result.chapterTxtPath)}';
            });
            _updateTrayStatus();
          }
        },
      );

      if (finished.status == SessionStatus.completed) {
        if (finished.items.isNotEmpty) {
          final outDir = p.dirname(finished.items.first.outputPath);
          if (mounted) {
            setState(() => _lastOutputDir = outDir);
          }
        }
        await SessionService.cleanupTempFilesForSession(finished);
        await _sessionService.clear();
      }
    } finally {
      if (mounted) {
        setState(() => _isRunning = false);
        _updateTrayStatus();
      }
    }
  }

  /// 啟動獨立工具 3：編碼與繁簡修正（標籤重寫 + 檔名與可選資料夾名稱安全重新命名）。
  Future<void> _startTextFix() async {
    if (_isRunning || _textFixItems.isEmpty) return;

    final targets = _textFixItems
        .map(
          (item) => ItemTextFixPreview.analyze(
            item,
            convertS2T: _textFixConvertS2T,
            fixFolderNames: _textFixFolderNames,
          ),
        )
        .where((preview) => preview.needsFix)
        .toList();

    if (targets.isEmpty) return;

    final now = DateTime.now();
    final session = TaskSession(
      id: 'textfix_${now.millisecondsSinceEpoch}',
      toolType: ToolType.textFix,
      status: SessionStatus.running,
      createdAt: now,
      updatedAt: now,
      items: targets
          .map(
            (preview) => TaskItem(
              id: preview.item.id,
              sourcePath: preview.item.path,
              outputPath: preview.item.path,
              tempPath: PathUtils.buildTempMp3Path(preview.item.path),
              status: TaskStatus.pending,
            ),
          )
          .toList(),
      options: <String, dynamic>{
        'convertS2T': _textFixConvertS2T,
        'fixFolderNames': _textFixFolderNames,
      },
    );

    final previewById = <String, ItemTextFixPreview>{
      for (final p in targets) p.item.id: p,
    };

    setState(() {
      _isRunning = true;
      _activeSession = session;
      _statusSummary = '編碼與繁簡修正執行中（${targets.length} 個檔案）...';
      for (final t in targets) {
        _textFixStatuses[t.item.id] = TaskStatus.pending;
      }
    });
    _updateTrayStatus();

    try {
      final finished = await _taskEngine.runSession(
        session: session,
        onSessionUpdated: (updated) {
          if (!mounted) return;
          setState(() {
            _activeSession = updated;
            for (final item in updated.items) {
              _textFixStatuses[item.id] = item.status;
            }
            _statusSummary = _formatSessionSummary('編碼與繁簡修正', updated);
          });
          _updateTrayStatus();
        },
        executor: (item, isCancelled, registerProcess) async {
          final preview = previewById[item.id];
          if (preview == null) return;

          if (preview.changedTags.isNotEmpty) {
            final overrideTags = preview.changedTags.map(
              (k, v) => MapEntry(k, v.fixed),
            );
            await _ffmpegService.rewriteMetadata(
              inputPath: item.sourcePath,
              overrideTags: overrideTags,
              isCancelled: isCancelled,
              onProcessStarted: registerProcess,
            );
          }

          var finalPath = item.sourcePath;
          if (preview.fileNameResult.changed && !isCancelled()) {
            finalPath = await PathUtils.safeRenameFile(
              sourcePath: item.sourcePath,
              newFileName: preview.fileNameResult.fixed,
            );
          }

          if (mounted) {
            final idx = _textFixItems.indexWhere((e) => e.id == item.id);
            if (idx != -1) {
              final updatedTags = Map<String, String>.from(
                _textFixItems[idx].tags,
              );
              for (final entry in preview.changedTags.entries) {
                updatedTags[entry.key] = entry.value.fixed;
              }
              setState(() {
                _textFixItems[idx] = _textFixItems[idx].copyWith(
                  path: finalPath,
                  fileName: p.basename(finalPath),
                  tags: updatedTags,
                );
              });
            }
          }
        },
      );

      // 若勾選修正資料夾名稱且未被取消，由最深層往淺層安全重命名避免路徑失效。
      if (_textFixFolderNames && finished.status != SessionStatus.cancelled) {
        final folderMap = <String, String>{};
        for (final target in targets) {
          for (final entry in target.folderChanges.entries) {
            folderMap[entry.key] = entry.value.fixed;
          }
        }
        final sortedDirs = folderMap.keys.toList()
          ..sort((a, b) => p.split(b).length.compareTo(p.split(a).length));

        for (final oldDir in sortedDirs) {
          if (!await Directory(oldDir).exists()) continue;
          final newDirName = folderMap[oldDir]!;
          try {
            final newDir = await PathUtils.safeRenameDirectory(
              sourceDirPath: oldDir,
              newDirName: newDirName,
            );
            if (newDir == oldDir) continue;
            _logService.info(
              'TEXTFIX',
              '已修正資料夾名稱：${p.basename(oldDir)} → ${p.basename(newDir)}',
            );
            if (mounted) {
              setState(() {
                for (var i = 0; i < _textFixItems.length; i++) {
                  final cur = _textFixItems[i];
                  String? nextPath;
                  String? nextRoot = cur.sourceRootDir;
                  if (p.isWithin(oldDir, cur.path)) {
                    final rel = p.relative(cur.path, from: oldDir);
                    nextPath = p.join(newDir, rel);
                  }
                  if (cur.sourceRootDir != null) {
                    if (p.canonicalize(cur.sourceRootDir!) ==
                        p.canonicalize(oldDir)) {
                      nextRoot = newDir;
                    } else if (p.isWithin(oldDir, cur.sourceRootDir!)) {
                      nextRoot = p.join(
                        newDir,
                        p.relative(cur.sourceRootDir!, from: oldDir),
                      );
                    }
                  }
                  if (nextPath != null || nextRoot != cur.sourceRootDir) {
                    final resolvedPath = nextPath ?? cur.path;
                    _textFixItems[i] = cur.copyWith(
                      path: resolvedPath,
                      fileName: p.basename(resolvedPath),
                      sourceRootDir: nextRoot,
                    );
                  }
                }
              });
            }
          } catch (e) {
            _logService.warn('TEXTFIX', '資料夾更名略過（$oldDir）：$e');
          }
        }
      }

      if (finished.status == SessionStatus.completed) {
        if (finished.items.isNotEmpty) {
          final outDir = p.dirname(finished.items.first.outputPath);
          if (mounted) {
            setState(() => _lastOutputDir = outDir);
          }
        }
        await SessionService.cleanupTempFilesForSession(finished);
        await _sessionService.clear();
      }
    } finally {
      if (mounted) {
        setState(() => _isRunning = false);
        _updateTrayStatus();
      }
    }
  }

  /// 啟動 Phase 2 工具 4：影片批次抽音訊轉 MP3。
  Future<void> _startExtractAudio() async {
    if (_isRunning || _extractItems.isEmpty) return;
    if (!_extractSaveBesideSource &&
        (_extractOutputDir == null || _extractOutputDir!.isEmpty)) {
      return;
    }

    final now = DateTime.now();
    final applyTextFix = widget.settings.applyTextFixInTools;
    final convertS2T = widget.settings.autoConvertS2T;

    final taskItems = _extractItems.map((item) {
      final rawOutName = '${item.baseNameWithoutExtension}.mp3';
      final targetName = applyTextFix
          ? TextEncodingFixer.analyzeText(
              rawOutName,
              convertS2T: convertS2T,
            ).fixed
          : rawOutName;
      final outPath = _extractSaveBesideSource
          ? p.join(p.dirname(item.path), targetName)
          : PathUtils.buildPreservedOutputPath(
              sourcePath: item.path,
              outputDir: _extractOutputDir!,
              targetFileName: targetName,
              sourceRootDir: item.sourceRootDir,
              preserveStructure: _preserveFolderStructure,
              includeRootFolderName: true,
              transformFolderSegment: _folderSegmentFixer,
            );
      return TaskItem(
        id: item.id,
        sourcePath: item.path,
        outputPath: outPath,
        tempPath: PathUtils.buildTempMp3Path(outPath),
        durationMs: item.durationMs,
        status: TaskStatus.pending,
      );
    }).toList();

    final session = TaskSession(
      id: 'extract_${now.millisecondsSinceEpoch}',
      toolType: ToolType.extractAudio,
      status: SessionStatus.running,
      createdAt: now,
      updatedAt: now,
      items: taskItems,
      options: <String, dynamic>{
        'bitrateKbps': _extractBitrateKbps,
        'saveBesideSource': _extractSaveBesideSource,
        'outputDir': _extractOutputDir,
        'preserveFolderStructure': _preserveFolderStructure,
        'fixEncodingAndTags': applyTextFix,
        'autoConvertS2T': convertS2T,
        'fixFolderNames': widget.settings.fixFolderNames,
      },
    );

    setState(() {
      _isRunning = true;
      _activeSession = session;
      _statusSummary = '影片抽音訊執行中（$_extractBitrateKbps kbps）...';
      for (final item in session.items) {
        _extractStatuses[item.id] = item.status;
      }
    });
    _updateTrayStatus();

    try {
      final finished = await _taskEngine.runSession(
        session: session,
        onSessionUpdated: (updated) {
          if (!mounted) return;
          setState(() {
            _activeSession = updated;
            for (final item in updated.items) {
              _extractStatuses[item.id] = item.status;
            }
            _statusSummary = _formatSessionSummary('影片抽音訊', updated);
          });
          _updateTrayStatus();
        },
        executor: (item, isCancelled, registerProcess) async {
          Map<String, String>? overrideTags;
          if (applyTextFix) {
            final srcItem = _extractItems
                .where((e) => e.id == item.id)
                .firstOrNull;
            final tags =
                srcItem?.tags ??
                (await _ffprobeService.probeAudioInfo(item.sourcePath)).tags;
            final fixes = _computeTagFixes(tags, convertS2T: convertS2T);
            if (fixes.isNotEmpty) overrideTags = fixes;
          }

          await _ffmpegService.extractAudioFile(
            inputPath: item.sourcePath,
            outputMp3Path: item.outputPath,
            bitrateKbps: _extractBitrateKbps,
            overrideTags: overrideTags,
            isCancelled: isCancelled,
            onProcessStarted: registerProcess,
          );
        },
      );

      if (finished.status == SessionStatus.completed) {
        if (finished.items.isNotEmpty) {
          final outDir = p.dirname(finished.items.first.outputPath);
          if (mounted) {
            setState(() => _lastOutputDir = outDir);
          }
        }
        await SessionService.cleanupTempFilesForSession(finished);
        await _sessionService.clear();
      }
    } finally {
      if (mounted) {
        setState(() => _isRunning = false);
        _updateTrayStatus();
      }
    }
  }

  /// 啟動 Phase 2 工具 5：簡易降噪與人聲增強。
  Future<void> _startDenoise() async {
    if (_isRunning || _denoiseItems.isEmpty) return;
    if (!_denoiseOverwriteOriginal &&
        (_denoiseOutputDir == null || _denoiseOutputDir!.isEmpty)) {
      return;
    }

    final now = DateTime.now();
    final applyTextFix = widget.settings.applyTextFixInTools;
    final convertS2T = widget.settings.autoConvertS2T;

    final taskItems = _denoiseItems.map((item) {
      final targetName = applyTextFix
          ? TextEncodingFixer.analyzeText(
              item.fileName,
              convertS2T: convertS2T,
            ).fixed
          : item.fileName;
      final outPath = _denoiseOverwriteOriginal
          ? item.path
          : PathUtils.buildPreservedOutputPath(
              sourcePath: item.path,
              outputDir: _denoiseOutputDir!,
              targetFileName: targetName,
              sourceRootDir: item.sourceRootDir,
              preserveStructure: _preserveFolderStructure,
              includeRootFolderName: true,
              transformFolderSegment: _folderSegmentFixer,
            );
      return TaskItem(
        id: item.id,
        sourcePath: item.path,
        outputPath: outPath,
        tempPath: _denoiseOverwriteOriginal
            ? PathUtils.buildTempMp3Path(outPath)
            : null,
        durationMs: item.durationMs,
        status: TaskStatus.pending,
      );
    }).toList();

    final session = TaskSession(
      id: 'denoise_${now.millisecondsSinceEpoch}',
      toolType: ToolType.denoise,
      status: SessionStatus.running,
      createdAt: now,
      updatedAt: now,
      items: taskItems,
      options: <String, dynamic>{
        'preset': _denoisePreset.name,
        'overwriteOriginal': _denoiseOverwriteOriginal,
        'outputDir': _denoiseOutputDir,
        'preserveFolderStructure': _preserveFolderStructure,
        'fixEncodingAndTags': applyTextFix,
        'autoConvertS2T': convertS2T,
        'fixFolderNames': widget.settings.fixFolderNames,
      },
    );

    setState(() {
      _isRunning = true;
      _activeSession = session;
      _statusSummary = '簡易降噪執行中（${_denoisePreset.label}）...';
      for (final item in session.items) {
        _denoiseStatuses[item.id] = item.status;
      }
    });
    _updateTrayStatus();

    try {
      final finished = await _taskEngine.runSession(
        session: session,
        onSessionUpdated: (updated) {
          if (!mounted) return;
          setState(() {
            _activeSession = updated;
            for (final item in updated.items) {
              _denoiseStatuses[item.id] = item.status;
            }
            _statusSummary = _formatSessionSummary('簡易降噪', updated);
          });
          _updateTrayStatus();
        },
        executor: (item, isCancelled, registerProcess) async {
          Map<String, String>? overrideTags;
          if (applyTextFix) {
            final srcItem = _denoiseItems
                .where((e) => e.id == item.id)
                .firstOrNull;
            final tags =
                srcItem?.tags ??
                (await _ffprobeService.probeAudioInfo(item.sourcePath)).tags;
            final fixes = _computeTagFixes(tags, convertS2T: convertS2T);
            if (fixes.isNotEmpty) overrideTags = fixes;
          }

          await _ffmpegService.denoiseFile(
            inputPath: item.sourcePath,
            outputPath: item.outputPath,
            preset: _denoisePreset,
            overrideTags: overrideTags,
            isCancelled: isCancelled,
            onProcessStarted: registerProcess,
          );

          if (applyTextFix && _denoiseOverwriteOriginal && !isCancelled()) {
            final fixedName = TextEncodingFixer.analyzeText(
              p.basename(item.outputPath),
              convertS2T: convertS2T,
            ).fixed;
            if (fixedName != p.basename(item.outputPath)) {
              final renamedPath = await PathUtils.safeRenameFile(
                sourcePath: item.outputPath,
                newFileName: fixedName,
              );
              if (mounted) {
                final idx = _denoiseItems.indexWhere((e) => e.id == item.id);
                if (idx != -1) {
                  setState(() {
                    _denoiseItems[idx] = _denoiseItems[idx].copyWith(
                      path: renamedPath,
                      fileName: p.basename(renamedPath),
                    );
                  });
                }
              }
            }
          }
        },
      );

      if (finished.status == SessionStatus.completed) {
        if (finished.items.isNotEmpty) {
          final outDir = p.dirname(finished.items.first.outputPath);
          if (mounted) {
            setState(() => _lastOutputDir = outDir);
          }
        }
        await SessionService.cleanupTempFilesForSession(finished);
        await _sessionService.clear();
      }
    } finally {
      if (mounted) {
        setState(() => _isRunning = false);
        _updateTrayStatus();
      }
    }
  }

  void _openMp3Info(AudioFileItem item) {
    showMp3InfoDialog(
      context,
      item,
      autoConvertS2T: widget.settings.autoConvertS2T,
    );
  }

  Future<void> _pickOutputDirInto(
    String dialogTitle,
    ValueChanged<String> onPicked, {
    ValueChanged<String>? onAfterSetState,
  }) async {
    final dirPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: dialogTitle,
    );
    if (dirPath == null || dirPath.isEmpty || !mounted) return;
    setState(() => onPicked(dirPath));
    onAfterSetState?.call(dirPath);
  }

  Future<void> _pickCoverImage() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['jpg', 'jpeg', 'png'],
      allowMultiple: false,
    );
    final path = res?.paths.whereType<String>().firstOrNull;
    if (path == null || path.isEmpty || !mounted) return;
    setState(() => _id3CoverPath = path);
  }

  String _resolveOutputPath(
    AudioFileItem item, {
    required bool overwrite,
    required String? outputDir,
  }) {
    if (overwrite) return item.path;
    return PathUtils.buildPreservedOutputPath(
      sourcePath: item.path,
      outputDir: outputDir!,
      targetFileName: item.fileName,
      sourceRootDir: item.sourceRootDir,
      preserveStructure: _preserveFolderStructure,
      includeRootFolderName: true,
      transformFolderSegment: _folderSegmentFixer,
    );
  }

  Future<void> _runBatchTool({
    required ToolType toolType,
    required List<AudioFileItem> items,
    required Map<String, TaskStatus> statusMap,
    required bool overwrite,
    required String? outputDir,
    Map<String, dynamic> options = const {},
    required Future<void> Function(
      AudioFileItem srcItem,
      int index,
      TaskItem taskItem,
      bool Function() isCancelled,
      void Function(Process process) registerProcess,
    )
    execute,
  }) async {
    if (_isRunning || items.isEmpty) return;
    if (!overwrite && (outputDir == null || outputDir.isEmpty)) return;

    final now = DateTime.now();
    final itemById = <String, AudioFileItem>{for (final i in items) i.id: i};
    final indexById = <String, int>{
      for (var i = 0; i < items.length; i++) items[i].id: i,
    };

    final taskItems = items.map((item) {
      final outPath = _resolveOutputPath(
        item,
        overwrite: overwrite,
        outputDir: outputDir,
      );
      return TaskItem(
        id: item.id,
        sourcePath: item.path,
        outputPath: outPath,
        tempPath: PathUtils.buildTempMp3Path(outPath),
        durationMs: item.durationMs,
        status: TaskStatus.pending,
      );
    }).toList();

    final session = TaskSession(
      id: '${toolType.name}_${now.millisecondsSinceEpoch}',
      toolType: toolType,
      status: SessionStatus.running,
      createdAt: now,
      updatedAt: now,
      items: taskItems,
      options: options,
    );

    setState(() {
      _isRunning = true;
      _activeSession = session;
      _statusSummary = '${toolType.displayName}執行中（${items.length} 個檔案）...';
      for (final t in taskItems) {
        statusMap[t.id] = TaskStatus.pending;
      }
    });
    _updateTrayStatus();

    try {
      final finished = await _taskEngine.runSession(
        session: session,
        onSessionUpdated: (updated) {
          if (!mounted) return;
          setState(() {
            _activeSession = updated;
            for (final item in updated.items) {
              statusMap[item.id] = item.status;
            }
            _statusSummary = _formatSessionSummary(
              toolType.displayName,
              updated,
            );
          });
          _updateTrayStatus();
        },
        executor: (taskItem, isCancelled, registerProcess) async {
          final srcItem = itemById[taskItem.id];
          final idx = indexById[taskItem.id] ?? 0;
          if (srcItem == null) return;
          await execute(srcItem, idx, taskItem, isCancelled, registerProcess);
        },
      );

      if (finished.status == SessionStatus.completed) {
        if (finished.items.isNotEmpty) {
          final outDir = overwrite
              ? p.dirname(finished.items.first.outputPath)
              : outputDir!;
          if (mounted) setState(() => _lastOutputDir = outDir);
        }
        await SessionService.cleanupTempFilesForSession(finished);
        await _sessionService.clear();
      }
    } finally {
      if (mounted) {
        setState(() => _isRunning = false);
        _updateTrayStatus();
      }
    }
  }

  Future<void> _startId3Edit() async {
    final artist = _id3ArtistController.text.trim();
    final album = _id3AlbumController.text.trim();
    final year = _id3YearController.text.trim();
    final genre = _id3GenreController.text.trim();
    final coverPath = _id3CoverPath;

    await _runBatchTool(
      toolType: ToolType.id3Edit,
      items: List<AudioFileItem>.from(_id3Items),
      statusMap: _id3Statuses,
      overwrite: _id3Overwrite,
      outputDir: _id3OutputDir,
      options: <String, dynamic>{
        'overwriteOriginal': _id3Overwrite,
        'outputDir': _id3OutputDir,
        'preserveFolderStructure': _preserveFolderStructure,
        'autoNumber': _id3AutoNumber,
        'parseFromFilename': _id3ParseFromFilename,
      },
      execute: (src, idx, task, isCancelled, register) async {
        final tags = <String, String>{
          if (artist.isNotEmpty) 'artist': artist,
          if (album.isNotEmpty) 'album': album,
          if (year.isNotEmpty) 'date': year,
          if (genre.isNotEmpty) 'genre': genre,
        };
        if (_id3ParseFromFilename) {
          final parsed = AudioToolsService.parseTrackAndTitleFromFilename(
            src.fileName,
          );
          if (parsed.title.isNotEmpty) tags['title'] = parsed.title;
          if (parsed.trackNumber != null) {
            tags['track'] = '${parsed.trackNumber}';
          }
        }
        if (_id3AutoNumber) {
          tags['track'] = '${idx + 1}';
        }
        if (tags.isEmpty && coverPath == null) return;
        await _audioToolsService.editId3Tags(
          inputPath: src.path,
          outputPath: task.outputPath,
          tags: tags,
          coverImagePath: coverPath,
          isCancelled: isCancelled,
          onProcessStarted: register,
        );
      },
    );
  }

  Future<void> _startHealthCheck() async {
    setState(() => _healthResults.clear());
    await _runBatchTool(
      toolType: ToolType.healthCheck,
      items: List<AudioFileItem>.from(_healthItems),
      statusMap: _healthStatuses,
      overwrite: true,
      outputDir: null,
      execute: (src, idx, task, isCancelled, register) async {
        final res = await _audioToolsService.checkFileHealth(
          filePath: src.path,
          durationMs: src.durationMs,
          sizeBytes: src.sizeBytes,
          probeFailed: src.probeStatus == AudioProbeStatus.error,
          isCancelled: isCancelled,
          onProcessStarted: register,
        );
        if (mounted) {
          setState(() => _healthResults[src.path] = res);
        }
        if (!res.isHealthy) {
          throw StateError(res.summary);
        }
      },
    );
  }

  Future<void> _exportHealthReport({required bool asCsv}) async {
    if (_healthResults.isEmpty) return;
    final ext = asCsv ? 'csv' : 'txt';
    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: '儲存檔案健檢報告',
      fileName: 'soniccraft_health_report.$ext',
      type: FileType.custom,
      allowedExtensions: <String>[ext],
    );
    if (savePath == null || savePath.isEmpty) return;
    final finalPath = savePath.toLowerCase().endsWith('.$ext')
        ? savePath
        : '$savePath.$ext';
    final content = asCsv
        ? AudioToolsService.buildHealthReportCsv(_healthResults.values.toList())
        : AudioToolsService.buildHealthReportTxt(
            _healthResults.values.toList(),
          );
    await File(finalPath).writeAsString(content);
    if (!mounted) return;
    setState(() {
      _lastOutputDir = p.dirname(finalPath);
      _statusSummary = '已匯出健檢報告：${p.basename(finalPath)}';
    });
    _logService.info('HEALTH', '已匯出健檢報告：$finalPath');
  }

  Future<void> _startConvertFormat() => _runBatchTool(
    toolType: ToolType.convertFormat,
    items: List<AudioFileItem>.from(_convertItems),
    statusMap: _convertStatuses,
    overwrite: _convertOverwrite,
    outputDir: _convertOutputDir,
    options: <String, dynamic>{
      'bitrateKbps': _convertBitrateKbps,
      'sampleRateHz': _convertSampleRateHz,
      'channels': _convertChannels,
      'overwriteOriginal': _convertOverwrite,
      'outputDir': _convertOutputDir,
      'preserveFolderStructure': _preserveFolderStructure,
    },
    execute: (src, idx, task, isCancelled, register) =>
        _audioToolsService.convertFormat(
          inputPath: src.path,
          outputPath: task.outputPath,
          bitrateKbps: _convertBitrateKbps,
          sampleRateHz: _convertSampleRateHz,
          channels: _convertChannels,
          isCancelled: isCancelled,
          onProcessStarted: register,
        ),
  );

  Future<void> _startTrimSilence() => _runBatchTool(
    toolType: ToolType.trimSilence,
    items: List<AudioFileItem>.from(_trimItems),
    statusMap: _trimStatuses,
    overwrite: _trimOverwrite,
    outputDir: _trimOutputDir,
    options: <String, dynamic>{
      'thresholdDb': _trimThresholdDb,
      'minDurationSec': _trimMinDurationSec,
      'overwriteOriginal': _trimOverwrite,
      'outputDir': _trimOutputDir,
      'preserveFolderStructure': _preserveFolderStructure,
    },
    execute: (src, idx, task, isCancelled, register) =>
        _audioToolsService.trimSilence(
          inputPath: src.path,
          outputPath: task.outputPath,
          thresholdDb: _trimThresholdDb,
          minDurationSec: _trimMinDurationSec,
          isCancelled: isCancelled,
          onProcessStarted: register,
        ),
  );

  Future<void> _startSplitSilence() => _runBatchTool(
    toolType: ToolType.splitSilence,
    items: List<AudioFileItem>.from(_splitItems),
    statusMap: _splitStatuses,
    overwrite: false,
    outputDir: _splitOutputDir,
    options: <String, dynamic>{
      'thresholdDb': _splitThresholdDb,
      'minSilenceSec': _splitMinSilenceSec,
      'outputDir': _splitOutputDir,
      'preserveFolderStructure': _preserveFolderStructure,
    },
    execute: (src, idx, task, isCancelled, register) async {
      final outDir = p.dirname(task.outputPath);
      final count = await _audioToolsService.splitBySilence(
        inputPath: src.path,
        outputBaseDir: outDir,
        totalDurationMs: src.durationMs ?? 0,
        thresholdDb: _splitThresholdDb,
        minSilenceSec: _splitMinSilenceSec,
        isCancelled: isCancelled,
        onProcessStarted: register,
      );
      if (mounted) {
        setState(() => _splitCounts[src.id] = count);
      }
    },
  );

  Future<void> _startEditTrimFade() {
    final startSec = AudioToolsService.parseTimeToSeconds(
      _editStartController.text,
    );
    final endSec = AudioToolsService.parseTimeToSeconds(
      _editEndController.text,
    );
    return _runBatchTool(
      toolType: ToolType.editTrimFade,
      items: List<AudioFileItem>.from(_editItems),
      statusMap: _editStatuses,
      overwrite: _editOverwrite,
      outputDir: _editOutputDir,
      options: <String, dynamic>{
        'fadeInSec': _editFadeInSec,
        'fadeOutSec': _editFadeOutSec,
        'speed': _editSpeed,
        'overwriteOriginal': _editOverwrite,
        'outputDir': _editOutputDir,
        'preserveFolderStructure': _preserveFolderStructure,
      },
      execute: (src, idx, task, isCancelled, register) =>
          _audioToolsService.editTrimFadeSpeed(
            inputPath: src.path,
            outputPath: task.outputPath,
            startSec: startSec,
            endSec: endSec,
            fadeInSec: _editFadeInSec,
            fadeOutSec: _editFadeOutSec,
            speed: _editSpeed,
            sourceDurationMs: src.durationMs,
            isCancelled: isCancelled,
            onProcessStarted: register,
          ),
    );
  }

  ToolType? get _activeToolType => switch (_activePage) {
    _AppPage.normalize => ToolType.normalize,
    _AppPage.merge => ToolType.merge,
    _AppPage.textFix => ToolType.textFix,
    _AppPage.id3Edit => ToolType.id3Edit,
    _AppPage.healthCheck => ToolType.healthCheck,
    _AppPage.trimSilence => ToolType.trimSilence,
    _AppPage.splitSilence => ToolType.splitSilence,
    _AppPage.editTrimFade => ToolType.editTrimFade,
    _AppPage.extractAudio => ToolType.extractAudio,
    _AppPage.denoise => ToolType.denoise,
    _AppPage.convertFormat => ToolType.convertFormat,
    _AppPage.settings => null,
  };

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final pageIndex = _activePage.index;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        SingleActivator(
          LogicalKeyboardKey.keyO,
          control: !Platform.isMacOS,
          meta: Platform.isMacOS,
        ): () {
          final tool = _activeToolType;
          if (tool != null && !_isRunning) {
            _pickFiles(tool);
          }
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_playingPath != null) {
            _audioPreviewService.stop();
          }
        },
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          if (event.logicalKey != LogicalKeyboardKey.delete &&
              event.logicalKey != LogicalKeyboardKey.backspace) {
            return KeyEventResult.ignored;
          }
          final focused = FocusManager.instance.primaryFocus?.context;
          if (focused != null &&
              (focused.widget is EditableText ||
                  focused.findAncestorWidgetOfExactType<EditableText>() !=
                      null)) {
            return KeyEventResult.ignored;
          }
          if (_removeSelectedItem()) return KeyEventResult.handled;
          return KeyEventResult.ignored;
        },
        child: Container(
          color: palette.workspaceBg,
          child: Column(
            children: [
              _buildTitleBar(palette),
              Expanded(
                child: Row(
                  children: [
                    _buildSidebar(palette),
                    Expanded(
                      child: Column(
                        children: [
                          Expanded(
                            child: IndexedStack(
                              index: pageIndex,
                              children: [
                                NormalizeView(
                                  items: _normalizeItems,
                                  itemStatuses: _normalizeStatuses,
                                  targetLufs: _targetLufs,
                                  overwriteOriginal: _overwriteOriginal,
                                  outputDir: _normalizeOutputDir,
                                  preserveFolderStructure:
                                      _preserveFolderStructure,
                                  encodingStatusLabel:
                                      widget.settings.encodingStatusLabel,
                                  isRunning: _isRunning,
                                  playingPath: _playingPath,
                                  onTogglePlay: _togglePreview,
                                  onFilesDropped: (paths) =>
                                      _ingestPaths(paths, ToolType.normalize),
                                  onPickFiles: () =>
                                      _pickFiles(ToolType.normalize),
                                  onPickFolder: () =>
                                      _pickFolder(ToolType.normalize),
                                  onClearAll: () =>
                                      _clearToolList(ToolType.normalize),
                                  onRemoveItem: (id) =>
                                      _removeItemById(ToolType.normalize, id),
                                  onItemTap: _openMp3Info,
                                  selectedItemId:
                                      _selectedItemIdByTool[ToolType.normalize],
                                  onSelectItem: (id) =>
                                      _selectItem(ToolType.normalize, id),
                                  onTargetLufsChanged: (value) {
                                    setState(() => _targetLufs = value);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastTargetLufs: value,
                                      ),
                                    );
                                  },
                                  onOverwriteChanged: (value) {
                                    setState(() => _overwriteOriginal = value);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastNormalizeOverwrite: value,
                                      ),
                                    );
                                  },
                                  onPreserveFolderStructureChanged: (value) =>
                                      setState(
                                        () => _preserveFolderStructure = value,
                                      ),
                                  onOpenSettings: () =>
                                      _navigateToPage(_AppPage.settings),
                                  onPickOutputDir: _pickNormalizeOutputDir,
                                  onStart: _startNormalize,
                                ),
                                MergeView(
                                  items: _mergeItems,
                                  sortMode: _mergeSortMode,
                                  normalizeBeforeMerge: _normalizeBeforeMerge,
                                  gapSeconds: _mergeGapSeconds,
                                  encodingStatusLabel:
                                      widget.settings.encodingStatusLabel,
                                  isRunning: _isRunning,
                                  playingPath: _playingPath,
                                  onTogglePlay: _togglePreview,
                                  onFilesDropped: (paths) =>
                                      _ingestPaths(paths, ToolType.merge),
                                  onPickFiles: () => _pickFiles(ToolType.merge),
                                  onPickFolder: () =>
                                      _pickFolder(ToolType.merge),
                                  onClearAll: () =>
                                      _clearToolList(ToolType.merge),
                                  onRemoveItem: (id) =>
                                      _removeItemById(ToolType.merge, id),
                                  onItemTap: _openMp3Info,
                                  selectedItemId:
                                      _selectedItemIdByTool[ToolType.merge],
                                  onSelectItem: (id) =>
                                      _selectItem(ToolType.merge, id),
                                  onReorder: (oldIndex, newIndex) {
                                    setState(() {
                                      final moved = _mergeItems.removeAt(
                                        oldIndex,
                                      );
                                      _mergeItems.insert(newIndex, moved);
                                    });
                                  },
                                  onSortModeChanged: (mode) {
                                    setState(() => _applyMergeSort(mode));
                                  },
                                  onNormalizeBeforeMergeChanged: (value) {
                                    setState(
                                      () => _normalizeBeforeMerge = value,
                                    );
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastMergeNormalizeBefore: value,
                                      ),
                                    );
                                  },
                                  onGapSecondsChanged: (value) {
                                    setState(() => _mergeGapSeconds = value);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastMergeGapSeconds: value,
                                      ),
                                    );
                                  },
                                  onOpenSettings: () =>
                                      _navigateToPage(_AppPage.settings),
                                  onStart: _startMerge,
                                ),
                                TextFixView(
                                  items: _textFixItems,
                                  itemStatuses: _textFixStatuses,
                                  convertS2T: _textFixConvertS2T,
                                  fixFolderNames: _textFixFolderNames,
                                  isRunning: _isRunning,
                                  playingPath: _playingPath,
                                  onTogglePlay: _togglePreview,
                                  onFilesDropped: (paths) =>
                                      _ingestPaths(paths, ToolType.textFix),
                                  onPickFiles: () =>
                                      _pickFiles(ToolType.textFix),
                                  onPickFolder: () =>
                                      _pickFolder(ToolType.textFix),
                                  onClearAll: () =>
                                      _clearToolList(ToolType.textFix),
                                  onRemoveItem: (id) =>
                                      _removeItemById(ToolType.textFix, id),
                                  onItemTap: _openMp3Info,
                                  selectedItemId:
                                      _selectedItemIdByTool[ToolType.textFix],
                                  onSelectItem: (id) =>
                                      _selectItem(ToolType.textFix, id),
                                  onConvertS2TChanged: (value) => setState(
                                    () => _textFixConvertS2T = value,
                                  ),
                                  onFixFolderNamesChanged: (value) => setState(
                                    () => _textFixFolderNames = value,
                                  ),
                                  onStart: _startTextFix,
                                ),
                                Id3EditorView(
                                  items: _id3Items,
                                  itemStatuses: _id3Statuses,
                                  artistController: _id3ArtistController,
                                  albumController: _id3AlbumController,
                                  yearController: _id3YearController,
                                  genreController: _id3GenreController,
                                  autoNumberTracks: _id3AutoNumber,
                                  parseFromFilename: _id3ParseFromFilename,
                                  coverImagePath: _id3CoverPath,
                                  overwriteOriginal: _id3Overwrite,
                                  outputDir: _id3OutputDir,
                                  preserveFolderStructure:
                                      _preserveFolderStructure,
                                  isRunning: _isRunning,
                                  playingPath: _playingPath,
                                  onTogglePlay: _togglePreview,
                                  onFilesDropped: (paths) =>
                                      _ingestPaths(paths, ToolType.id3Edit),
                                  onPickFiles: () =>
                                      _pickFiles(ToolType.id3Edit),
                                  onPickFolder: () =>
                                      _pickFolder(ToolType.id3Edit),
                                  onClearAll: () =>
                                      _clearToolList(ToolType.id3Edit),
                                  onRemoveItem: (id) =>
                                      _removeItemById(ToolType.id3Edit, id),
                                  onItemTap: _openMp3Info,
                                  selectedItemId:
                                      _selectedItemIdByTool[ToolType.id3Edit],
                                  onSelectItem: (id) =>
                                      _selectItem(ToolType.id3Edit, id),
                                  onAutoNumberChanged: (v) =>
                                      setState(() => _id3AutoNumber = v),
                                  onParseFromFilenameChanged: (v) =>
                                      setState(() => _id3ParseFromFilename = v),
                                  onPickCoverImage: _pickCoverImage,
                                  onClearCoverImage: () =>
                                      setState(() => _id3CoverPath = null),
                                  onOverwriteChanged: (v) {
                                    setState(() => _id3Overwrite = v);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastId3Overwrite: v,
                                      ),
                                    );
                                  },
                                  onPickOutputDir: () => _pickOutputDirInto(
                                    '選擇 ID3 標籤編輯輸出目錄',
                                    (dir) => _id3OutputDir = dir,
                                    onAfterSetState: (dir) => _persistPrefs(
                                      widget.settings.copyWith(
                                        lastId3OutputDir: dir,
                                      ),
                                    ),
                                  ),
                                  onPreserveChanged: (v) => setState(
                                    () => _preserveFolderStructure = v,
                                  ),
                                  onStart: _startId3Edit,
                                ),
                                HealthCheckView(
                                  items: _healthItems,
                                  itemStatuses: _healthStatuses,
                                  resultsByPath: _healthResults,
                                  isRunning: _isRunning,
                                  playingPath: _playingPath,
                                  onTogglePlay: _togglePreview,
                                  onFilesDropped: (paths) =>
                                      _ingestPaths(paths, ToolType.healthCheck),
                                  onPickFiles: () =>
                                      _pickFiles(ToolType.healthCheck),
                                  onPickFolder: () =>
                                      _pickFolder(ToolType.healthCheck),
                                  onClearAll: () =>
                                      _clearToolList(ToolType.healthCheck),
                                  onRemoveItem: (id) =>
                                      _removeItemById(ToolType.healthCheck, id),
                                  onItemTap: _openMp3Info,
                                  selectedItemId:
                                      _selectedItemIdByTool[ToolType
                                          .healthCheck],
                                  onSelectItem: (id) =>
                                      _selectItem(ToolType.healthCheck, id),
                                  onExportTxt: () =>
                                      _exportHealthReport(asCsv: false),
                                  onExportCsv: () =>
                                      _exportHealthReport(asCsv: true),
                                  onStart: _startHealthCheck,
                                ),
                                TrimSilenceView(
                                  items: _trimItems,
                                  itemStatuses: _trimStatuses,
                                  thresholdDb: _trimThresholdDb,
                                  minDurationSec: _trimMinDurationSec,
                                  overwriteOriginal: _trimOverwrite,
                                  outputDir: _trimOutputDir,
                                  preserveFolderStructure:
                                      _preserveFolderStructure,
                                  isRunning: _isRunning,
                                  playingPath: _playingPath,
                                  onTogglePlay: _togglePreview,
                                  onFilesDropped: (paths) =>
                                      _ingestPaths(paths, ToolType.trimSilence),
                                  onPickFiles: () =>
                                      _pickFiles(ToolType.trimSilence),
                                  onPickFolder: () =>
                                      _pickFolder(ToolType.trimSilence),
                                  onClearAll: () =>
                                      _clearToolList(ToolType.trimSilence),
                                  onRemoveItem: (id) =>
                                      _removeItemById(ToolType.trimSilence, id),
                                  onItemTap: _openMp3Info,
                                  selectedItemId:
                                      _selectedItemIdByTool[ToolType
                                          .trimSilence],
                                  onSelectItem: (id) =>
                                      _selectItem(ToolType.trimSilence, id),
                                  onThresholdChanged: (v) {
                                    setState(() => _trimThresholdDb = v);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastTrimThresholdDb: v,
                                      ),
                                    );
                                  },
                                  onMinDurationChanged: (v) {
                                    setState(() => _trimMinDurationSec = v);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastTrimMinDurationSec: v,
                                      ),
                                    );
                                  },
                                  onOverwriteChanged: (v) {
                                    setState(() => _trimOverwrite = v);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastTrimOverwrite: v,
                                      ),
                                    );
                                  },
                                  onPickOutputDir: () => _pickOutputDirInto(
                                    '選擇頭尾靜音裁切輸出目錄',
                                    (dir) => _trimOutputDir = dir,
                                    onAfterSetState: (dir) => _persistPrefs(
                                      widget.settings.copyWith(
                                        lastTrimOutputDir: dir,
                                      ),
                                    ),
                                  ),
                                  onPreserveChanged: (v) => setState(
                                    () => _preserveFolderStructure = v,
                                  ),
                                  onStart: _startTrimSilence,
                                ),
                                SplitSilenceView(
                                  items: _splitItems,
                                  itemStatuses: _splitStatuses,
                                  splitCounts: _splitCounts,
                                  thresholdDb: _splitThresholdDb,
                                  minSilenceSec: _splitMinSilenceSec,
                                  outputDir: _splitOutputDir,
                                  preserveFolderStructure:
                                      _preserveFolderStructure,
                                  isRunning: _isRunning,
                                  playingPath: _playingPath,
                                  onTogglePlay: _togglePreview,
                                  onFilesDropped: (paths) => _ingestPaths(
                                    paths,
                                    ToolType.splitSilence,
                                  ),
                                  onPickFiles: () =>
                                      _pickFiles(ToolType.splitSilence),
                                  onPickFolder: () =>
                                      _pickFolder(ToolType.splitSilence),
                                  onClearAll: () =>
                                      _clearToolList(ToolType.splitSilence),
                                  onRemoveItem: (id) => _removeItemById(
                                    ToolType.splitSilence,
                                    id,
                                  ),
                                  onItemTap: _openMp3Info,
                                  selectedItemId:
                                      _selectedItemIdByTool[ToolType
                                          .splitSilence],
                                  onSelectItem: (id) =>
                                      _selectItem(ToolType.splitSilence, id),
                                  onThresholdChanged: (v) {
                                    setState(() => _splitThresholdDb = v);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastSplitThresholdDb: v,
                                      ),
                                    );
                                  },
                                  onMinSilenceChanged: (v) {
                                    setState(() => _splitMinSilenceSec = v);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastSplitMinSilenceSec: v,
                                      ),
                                    );
                                  },
                                  onPickOutputDir: () => _pickOutputDirInto(
                                    '選擇自動靜音分割輸出目錄',
                                    (dir) => _splitOutputDir = dir,
                                    onAfterSetState: (dir) => _persistPrefs(
                                      widget.settings.copyWith(
                                        lastSplitOutputDir: dir,
                                      ),
                                    ),
                                  ),
                                  onPreserveChanged: (v) => setState(
                                    () => _preserveFolderStructure = v,
                                  ),
                                  onStart: _startSplitSilence,
                                ),
                                EditTrimFadeView(
                                  items: _editItems,
                                  itemStatuses: _editStatuses,
                                  startTimeController: _editStartController,
                                  endTimeController: _editEndController,
                                  fadeInSec: _editFadeInSec,
                                  fadeOutSec: _editFadeOutSec,
                                  speed: _editSpeed,
                                  overwriteOriginal: _editOverwrite,
                                  outputDir: _editOutputDir,
                                  preserveFolderStructure:
                                      _preserveFolderStructure,
                                  isRunning: _isRunning,
                                  playingPath: _playingPath,
                                  onTogglePlay: _togglePreview,
                                  onFilesDropped: (paths) => _ingestPaths(
                                    paths,
                                    ToolType.editTrimFade,
                                  ),
                                  onPickFiles: () =>
                                      _pickFiles(ToolType.editTrimFade),
                                  onPickFolder: () =>
                                      _pickFolder(ToolType.editTrimFade),
                                  onClearAll: () =>
                                      _clearToolList(ToolType.editTrimFade),
                                  onRemoveItem: (id) => _removeItemById(
                                    ToolType.editTrimFade,
                                    id,
                                  ),
                                  onItemTap: _openMp3Info,
                                  selectedItemId:
                                      _selectedItemIdByTool[ToolType
                                          .editTrimFade],
                                  onSelectItem: (id) =>
                                      _selectItem(ToolType.editTrimFade, id),
                                  onFadeInChanged: (v) {
                                    setState(() => _editFadeInSec = v);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastEditFadeInSec: v,
                                      ),
                                    );
                                  },
                                  onFadeOutChanged: (v) {
                                    setState(() => _editFadeOutSec = v);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastEditFadeOutSec: v,
                                      ),
                                    );
                                  },
                                  onSpeedChanged: (v) {
                                    setState(() => _editSpeed = v);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastEditSpeed: v,
                                      ),
                                    );
                                  },
                                  onOverwriteChanged: (v) {
                                    setState(() => _editOverwrite = v);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastEditOverwrite: v,
                                      ),
                                    );
                                  },
                                  onPickOutputDir: () => _pickOutputDirInto(
                                    '選擇剪輯／淡入淡出／變速輸出目錄',
                                    (dir) => _editOutputDir = dir,
                                    onAfterSetState: (dir) => _persistPrefs(
                                      widget.settings.copyWith(
                                        lastEditOutputDir: dir,
                                      ),
                                    ),
                                  ),
                                  onPreserveChanged: (v) => setState(
                                    () => _preserveFolderStructure = v,
                                  ),
                                  onStart: _startEditTrimFade,
                                ),
                                ExtractAudioView(
                                  items: _extractItems,
                                  itemStatuses: _extractStatuses,
                                  bitrateKbps: _extractBitrateKbps,
                                  saveBesideSource: _extractSaveBesideSource,
                                  outputDir: _extractOutputDir,
                                  preserveFolderStructure:
                                      _preserveFolderStructure,
                                  encodingStatusLabel:
                                      widget.settings.encodingStatusLabel,
                                  isRunning: _isRunning,
                                  playingPath: _playingPath,
                                  onTogglePlay: _togglePreview,
                                  onFilesDropped: (paths) => _ingestPaths(
                                    paths,
                                    ToolType.extractAudio,
                                  ),
                                  onPickFiles: () =>
                                      _pickFiles(ToolType.extractAudio),
                                  onPickFolder: () =>
                                      _pickFolder(ToolType.extractAudio),
                                  onClearAll: () =>
                                      _clearToolList(ToolType.extractAudio),
                                  onRemoveItem: (id) => _removeItemById(
                                    ToolType.extractAudio,
                                    id,
                                  ),
                                  onItemTap: _openMp3Info,
                                  selectedItemId:
                                      _selectedItemIdByTool[ToolType
                                          .extractAudio],
                                  onSelectItem: (id) =>
                                      _selectItem(ToolType.extractAudio, id),
                                  onBitrateChanged: (value) {
                                    setState(() => _extractBitrateKbps = value);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastExtractBitrateKbps: value,
                                      ),
                                    );
                                  },
                                  onSaveBesideSourceChanged: (value) {
                                    setState(
                                      () => _extractSaveBesideSource = value,
                                    );
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastExtractSaveBeside: value,
                                      ),
                                    );
                                  },
                                  onPreserveFolderStructureChanged: (value) =>
                                      setState(
                                        () => _preserveFolderStructure = value,
                                      ),
                                  onOpenSettings: () =>
                                      _navigateToPage(_AppPage.settings),
                                  onPickOutputDir: _pickExtractOutputDir,
                                  onStart: _startExtractAudio,
                                ),
                                DenoiseView(
                                  items: _denoiseItems,
                                  itemStatuses: _denoiseStatuses,
                                  preset: _denoisePreset,
                                  overwriteOriginal: _denoiseOverwriteOriginal,
                                  outputDir: _denoiseOutputDir,
                                  preserveFolderStructure:
                                      _preserveFolderStructure,
                                  encodingStatusLabel:
                                      widget.settings.encodingStatusLabel,
                                  isRunning: _isRunning,
                                  playingPath: _playingPath,
                                  onTogglePlay: _togglePreview,
                                  onFilesDropped: (paths) =>
                                      _ingestPaths(paths, ToolType.denoise),
                                  onPickFiles: () =>
                                      _pickFiles(ToolType.denoise),
                                  onPickFolder: () =>
                                      _pickFolder(ToolType.denoise),
                                  onClearAll: () =>
                                      _clearToolList(ToolType.denoise),
                                  onRemoveItem: (id) =>
                                      _removeItemById(ToolType.denoise, id),
                                  onItemTap: _openMp3Info,
                                  selectedItemId:
                                      _selectedItemIdByTool[ToolType.denoise],
                                  onSelectItem: (id) =>
                                      _selectItem(ToolType.denoise, id),
                                  onPresetChanged: (value) {
                                    setState(() => _denoisePreset = value);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastDenoisePreset: value.name,
                                      ),
                                    );
                                  },
                                  onOverwriteChanged: (value) {
                                    setState(
                                      () => _denoiseOverwriteOriginal = value,
                                    );
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastDenoiseOverwrite: value,
                                      ),
                                    );
                                  },
                                  onPreserveFolderStructureChanged: (value) =>
                                      setState(
                                        () => _preserveFolderStructure = value,
                                      ),
                                  onOpenSettings: () =>
                                      _navigateToPage(_AppPage.settings),
                                  onPickOutputDir: _pickDenoiseOutputDir,
                                  onStart: _startDenoise,
                                ),
                                ConvertFormatView(
                                  items: _convertItems,
                                  itemStatuses: _convertStatuses,
                                  bitrateKbps: _convertBitrateKbps,
                                  sampleRateHz: _convertSampleRateHz,
                                  channels: _convertChannels,
                                  overwriteOriginal: _convertOverwrite,
                                  outputDir: _convertOutputDir,
                                  preserveFolderStructure:
                                      _preserveFolderStructure,
                                  isRunning: _isRunning,
                                  playingPath: _playingPath,
                                  onTogglePlay: _togglePreview,
                                  onFilesDropped: (paths) => _ingestPaths(
                                    paths,
                                    ToolType.convertFormat,
                                  ),
                                  onPickFiles: () =>
                                      _pickFiles(ToolType.convertFormat),
                                  onPickFolder: () =>
                                      _pickFolder(ToolType.convertFormat),
                                  onClearAll: () =>
                                      _clearToolList(ToolType.convertFormat),
                                  onRemoveItem: (id) => _removeItemById(
                                    ToolType.convertFormat,
                                    id,
                                  ),
                                  onItemTap: _openMp3Info,
                                  selectedItemId:
                                      _selectedItemIdByTool[ToolType
                                          .convertFormat],
                                  onSelectItem: (id) =>
                                      _selectItem(ToolType.convertFormat, id),
                                  onBitrateChanged: (v) {
                                    setState(() => _convertBitrateKbps = v);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastConvertBitrateKbps: v,
                                      ),
                                    );
                                  },
                                  onSampleRateChanged: (v) {
                                    setState(() => _convertSampleRateHz = v);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastConvertSampleRateHz: v,
                                        clearLastConvertSampleRate: v == null,
                                      ),
                                    );
                                  },
                                  onChannelsChanged: (v) {
                                    setState(() => _convertChannels = v);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastConvertChannels: v,
                                        clearLastConvertChannels: v == null,
                                      ),
                                    );
                                  },
                                  onOverwriteChanged: (v) {
                                    setState(() => _convertOverwrite = v);
                                    _persistPrefs(
                                      widget.settings.copyWith(
                                        lastConvertOverwrite: v,
                                      ),
                                    );
                                  },
                                  onPickOutputDir: () => _pickOutputDirInto(
                                    '選擇音質規格轉換輸出目錄',
                                    (dir) => _convertOutputDir = dir,
                                    onAfterSetState: (dir) => _persistPrefs(
                                      widget.settings.copyWith(
                                        lastConvertOutputDir: dir,
                                      ),
                                    ),
                                  ),
                                  onPreserveChanged: (v) => setState(
                                    () => _preserveFolderStructure = v,
                                  ),
                                  onStart: _startConvertFormat,
                                ),
                                SettingsView(
                                  settings: widget.settings,
                                  envStatus: _envStatus,
                                  updateStatus: _updateStatus,
                                  isCheckingEnv: _isCheckingEnv,
                                  isCheckingUpdate: _isCheckingUpdate,
                                  isInstallingFfmpeg: _isInstallingFfmpeg,
                                  installMessage: _installMessage,
                                  backLabel: _settingsBackLabel,
                                  onBack: () => _navigateToPage(
                                    _previousPage == _AppPage.settings
                                        ? _AppPage.normalize
                                        : _previousPage,
                                  ),
                                  onSettingsChanged: (next) {
                                    widget.onSettingsChanged(next);
                                  },
                                  onRecheckFfmpeg: _detectFfmpegEnvironment,
                                  onCheckFfmpegUpdate: _checkFfmpegUpdate,
                                  onPickFfmpegDir: _pickFfmpegDirectory,
                                  onClearFfmpegDir: () {
                                    widget.onSettingsChanged(
                                      widget.settings.copyWith(
                                        clearCustomFfmpegDir: true,
                                      ),
                                    );
                                  },
                                  onAutoInstallFfmpeg: () =>
                                      _autoInstallFfmpeg(isUpgrade: false),
                                  onUpgradeFfmpeg: () =>
                                      _autoInstallFfmpeg(isUpgrade: true),
                                ),
                              ],
                            ),
                          ),
                          BottomTaskBar(
                            logService: _logService,
                            activeSession: _activeSession,
                            isRunning: _isRunning,
                            statusSummary: _statusSummary,
                            onCancelTask: _cancelActiveTask,
                            playingFilePath: _playingPath,
                            onStopPreview: _audioPreviewService.stop,
                            lastOutputDir: _lastOutputDir,
                            onOpenOutputDir: _openLastOutputFolder,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTitleBar(StudioPalette palette) {
    return DragToMoveArea(
      child: Container(
        height: 38,
        decoration: BoxDecoration(
          color: palette.chromeBg,
          border: Border(bottom: BorderSide(color: palette.border, width: 1)),
        ),
        child: Row(
          children: [
            if (Platform.isMacOS) const SizedBox(width: 68),
            const SizedBox(width: 12),
            Icon(LucideIcons.disc3, size: 14, color: palette.accent),
            const SizedBox(width: 8),
            Text(
              '音律工坊',
              style: TextStyle(
                fontFamily: StudioTypography.defaultFontFamily,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'SonicCraft',
              style: TextStyle(
                fontFamily: StudioTypography.defaultFontFamily,
                fontSize: 11,
                color: palette.textMuted,
              ),
            ),
            const Spacer(),
            // 縮至系統匣按鈕
            _WindowControlButton(
              palette: palette,
              icon: LucideIcons.panelBottomClose,
              tooltip: '縮至系統匣',
              onTap: _minimizeToTray,
            ),
            if (!Platform.isMacOS) ...[
              _WindowControlButton(
                palette: palette,
                icon: LucideIcons.minus,
                tooltip: '最小化',
                onTap: () => WindowManager.instance.getCurrent()?.minimize(),
              ),
              _WindowControlButton(
                palette: palette,
                icon: LucideIcons.square,
                tooltip: '最大化 / 還原',
                onTap: () {
                  final window = WindowManager.instance.getCurrent();
                  if (window == null) return;
                  if (window.isMaximized) {
                    window.unmaximize();
                  } else {
                    window.maximize();
                  }
                },
              ),
              _WindowControlButton(
                palette: palette,
                icon: LucideIcons.x,
                tooltip: '關閉',
                isClose: true,
                onTap: () {
                  if (widget.settings.minimizeToTrayOnClose &&
                      _trayService.isSupported) {
                    _minimizeToTray();
                  } else {
                    WindowManager.instance.getCurrent()?.close();
                  }
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSidebar(StudioPalette palette) {
    final ffmpegMissing = _envStatus != null && !_envStatus!.isReady;
    final runningTool = _isRunning ? _activeSession?.toolType : null;

    return Container(
      width: 214,
      decoration: BoxDecoration(
        color: palette.chromeBg,
        border: Border(right: BorderSide(color: palette.border, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SidebarGroupHeader(
                    palette: palette,
                    title: '核心處理',
                    expanded: _coreGroupExpanded,
                    onToggle: () => setState(
                      () => _coreGroupExpanded = !_coreGroupExpanded,
                    ),
                  ),
                  if (_coreGroupExpanded) ...[
                    SidebarNavItem(
                      palette: palette,
                      icon: LucideIcons.audioLines,
                      label: '音量平均化',
                      selected: _activePage == _AppPage.normalize,
                      itemCount: _normalizeItems.length,
                      isRunning: runningTool == ToolType.normalize,
                      onTap: () => _navigateToPage(_AppPage.normalize),
                    ),
                    SidebarNavItem(
                      palette: palette,
                      icon: LucideIcons.listMusic,
                      label: 'MP3 合併',
                      selected: _activePage == _AppPage.merge,
                      itemCount: _mergeItems.length,
                      isRunning: runningTool == ToolType.merge,
                      onTap: () => _navigateToPage(_AppPage.merge),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SidebarGroupHeader(
                    palette: palette,
                    title: '整理與修正',
                    expanded: _fixGroupExpanded,
                    onToggle: () =>
                        setState(() => _fixGroupExpanded = !_fixGroupExpanded),
                  ),
                  if (_fixGroupExpanded) ...[
                    SidebarNavItem(
                      palette: palette,
                      icon: LucideIcons.languages,
                      label: '編碼與繁簡修正',
                      selected: _activePage == _AppPage.textFix,
                      itemCount: _textFixItems.length,
                      isRunning: runningTool == ToolType.textFix,
                      onTap: () => _navigateToPage(_AppPage.textFix),
                    ),
                    SidebarNavItem(
                      palette: palette,
                      icon: LucideIcons.tags,
                      label: 'ID3 標籤編輯',
                      selected: _activePage == _AppPage.id3Edit,
                      itemCount: _id3Items.length,
                      isRunning: runningTool == ToolType.id3Edit,
                      onTap: () => _navigateToPage(_AppPage.id3Edit),
                    ),
                    SidebarNavItem(
                      palette: palette,
                      icon: LucideIcons.heartPulse,
                      label: '檔案健檢',
                      selected: _activePage == _AppPage.healthCheck,
                      itemCount: _healthItems.length,
                      isRunning: runningTool == ToolType.healthCheck,
                      onTap: () => _navigateToPage(_AppPage.healthCheck),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SidebarGroupHeader(
                    palette: palette,
                    title: '剪輯與靜音',
                    expanded: _editGroupExpanded,
                    onToggle: () => setState(
                      () => _editGroupExpanded = !_editGroupExpanded,
                    ),
                  ),
                  if (_editGroupExpanded) ...[
                    SidebarNavItem(
                      palette: palette,
                      icon: LucideIcons.scissorsLineDashed,
                      label: '頭尾靜音裁切',
                      selected: _activePage == _AppPage.trimSilence,
                      itemCount: _trimItems.length,
                      isRunning: runningTool == ToolType.trimSilence,
                      onTap: () => _navigateToPage(_AppPage.trimSilence),
                    ),
                    SidebarNavItem(
                      palette: palette,
                      icon: LucideIcons.split,
                      label: '自動靜音分割',
                      selected: _activePage == _AppPage.splitSilence,
                      itemCount: _splitItems.length,
                      isRunning: runningTool == ToolType.splitSilence,
                      onTap: () => _navigateToPage(_AppPage.splitSilence),
                    ),
                    SidebarNavItem(
                      palette: palette,
                      icon: LucideIcons.scissors,
                      label: '剪輯／淡入／變速',
                      selected: _activePage == _AppPage.editTrimFade,
                      itemCount: _editItems.length,
                      isRunning: runningTool == ToolType.editTrimFade,
                      onTap: () => _navigateToPage(_AppPage.editTrimFade),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SidebarGroupHeader(
                    palette: palette,
                    title: '擴充轉換',
                    expanded: _extraGroupExpanded,
                    onToggle: () => setState(
                      () => _extraGroupExpanded = !_extraGroupExpanded,
                    ),
                  ),
                  if (_extraGroupExpanded) ...[
                    SidebarNavItem(
                      palette: palette,
                      icon: LucideIcons.clapperboard,
                      label: '影片抽音訊',
                      selected: _activePage == _AppPage.extractAudio,
                      itemCount: _extractItems.length,
                      isRunning: runningTool == ToolType.extractAudio,
                      onTap: () => _navigateToPage(_AppPage.extractAudio),
                    ),
                    SidebarNavItem(
                      palette: palette,
                      icon: LucideIcons.sparkles,
                      label: '簡易降噪',
                      selected: _activePage == _AppPage.denoise,
                      itemCount: _denoiseItems.length,
                      isRunning: runningTool == ToolType.denoise,
                      onTap: () => _navigateToPage(_AppPage.denoise),
                    ),
                    SidebarNavItem(
                      palette: palette,
                      icon: LucideIcons.slidersHorizontal,
                      label: '規格批次轉換',
                      selected: _activePage == _AppPage.convertFormat,
                      itemCount: _convertItems.length,
                      isRunning: runningTool == ToolType.convertFormat,
                      onTap: () => _navigateToPage(_AppPage.convertFormat),
                    ),
                  ],
                ],
              ),
            ),
          ),
          SidebarNavItem(
            palette: palette,
            icon: LucideIcons.settings,
            label: '設定',
            selected: _activePage == _AppPage.settings,
            badgeText: ffmpegMissing ? '缺 FFmpeg' : null,
            badgeColor: ffmpegMissing ? palette.danger : null,
            onTap: () => _navigateToPage(_AppPage.settings),
          ),
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: palette.surfaceBg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: palette.border, width: 1),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.cpu, size: 13, color: palette.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '併發上限：${_taskEngine.maxConcurrent} 核心',
                    style: StudioTypography.tabular(
                      fontSize: 11.5,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WindowControlButton extends StatefulWidget {
  const _WindowControlButton({
    required this.palette,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.isClose = false,
  });

  final StudioPalette palette;
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final bool isClose;

  @override
  State<_WindowControlButton> createState() => _WindowControlButtonState();
}

class _WindowControlButtonState extends State<_WindowControlButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hovered
        ? (widget.isClose ? widget.palette.danger : widget.palette.hoverBg)
        : const Color(0x00000000);
    return Semantics(
      label: widget.tooltip,
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: 40,
            height: 38,
            color: bg,
            alignment: Alignment.center,
            child: Icon(
              widget.icon,
              size: 13,
              color: _hovered && widget.isClose
                  ? const Color(0xFFFFFFFF)
                  : widget.palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
