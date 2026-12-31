/// 任務工具類型（供 Log 標籤與 task_session.json 識別）。
enum ToolType {
  normalize,
  merge,
  textFix,
  extractAudio,
  denoise,
  id3Edit,
  healthCheck,
  convertFormat,
  trimSilence,
  splitSilence,
  editTrimFade;

  String get logTag => switch (this) {
    ToolType.normalize => 'NORMALIZE',
    ToolType.merge => 'MERGE',
    ToolType.textFix => 'TEXTFIX',
    ToolType.extractAudio => 'EXTRACT',
    ToolType.denoise => 'DENOISE',
    ToolType.id3Edit => 'ID3EDIT',
    ToolType.healthCheck => 'HEALTH',
    ToolType.convertFormat => 'CONVERT',
    ToolType.trimSilence => 'TRIM',
    ToolType.splitSilence => 'SPLIT',
    ToolType.editTrimFade => 'EDIT',
  };

  String get displayName => switch (this) {
    ToolType.normalize => '音量平均化',
    ToolType.merge => 'MP3 合併與時間軸',
    ToolType.textFix => '編碼與繁簡修正',
    ToolType.extractAudio => '影片抽音訊',
    ToolType.denoise => '簡易降噪與人聲增強',
    ToolType.id3Edit => 'ID3 標籤批次編輯',
    ToolType.healthCheck => '檔案健檢與壞檔掃描',
    ToolType.convertFormat => '音質規格批次轉換',
    ToolType.trimSilence => '頭尾靜音自動裁切',
    ToolType.splitSilence => '自動偵測靜音分割',
    ToolType.editTrimFade => '剪輯／淡入淡出／變速',
  };
}

/// 單一任務項目的執行狀態。
enum TaskStatus { pending, processing, completed, failed, cancelled }

/// 整個任務工作階段的狀態。
enum SessionStatus { running, completed, failed, cancelled }

/// 任務清單中的單一處理項目。
class TaskItem {
  const TaskItem({
    required this.id,
    required this.sourcePath,
    required this.outputPath,
    this.tempPath,
    this.status = TaskStatus.pending,
    this.durationMs,
    this.errorMessage,
  });

  final String id;
  final String sourcePath;
  final String outputPath;
  final String? tempPath;
  final TaskStatus status;
  final int? durationMs;
  final String? errorMessage;

  TaskItem copyWith({
    String? id,
    String? sourcePath,
    String? outputPath,
    String? tempPath,
    TaskStatus? status,
    int? durationMs,
    String? errorMessage,
    bool clearError = false,
  }) {
    return TaskItem(
      id: id ?? this.id,
      sourcePath: sourcePath ?? this.sourcePath,
      outputPath: outputPath ?? this.outputPath,
      tempPath: tempPath ?? this.tempPath,
      status: status ?? this.status,
      durationMs: durationMs ?? this.durationMs,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sourcePath': sourcePath,
      'outputPath': outputPath,
      'tempPath': tempPath,
      'status': status.name,
      'durationMs': durationMs,
      'errorMessage': errorMessage,
    };
  }

  factory TaskItem.fromJson(Map<String, dynamic> json) {
    final statusName = json['status'] as String? ?? 'pending';
    return TaskItem(
      id: json['id'] as String,
      sourcePath: json['sourcePath'] as String,
      outputPath: json['outputPath'] as String,
      tempPath: json['tempPath'] as String?,
      status: TaskStatus.values.firstWhere(
        (e) => e.name == statusName,
        orElse: () => TaskStatus.pending,
      ),
      durationMs: (json['durationMs'] as num?)?.toInt(),
      errorMessage: json['errorMessage'] as String?,
    );
  }
}

/// 持久化至 `task_session.json` 的任務狀態快照。
class TaskSession {
  const TaskSession({
    required this.id,
    required this.toolType,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.items,
    this.options = const {},
  });

  final String id;
  final ToolType toolType;
  final SessionStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<TaskItem> items;
  final Map<String, dynamic> options;

  int get totalCount => items.length;

  int get completedCount =>
      items.where((item) => item.status == TaskStatus.completed).length;

  int get failedCount =>
      items.where((item) => item.status == TaskStatus.failed).length;

  int get pendingCount =>
      items.where((item) => item.status == TaskStatus.pending).length;

  double get progress => totalCount == 0
      ? 0.0
      : (completedCount + failedCount) / totalCount.toDouble();

  TaskSession copyWith({
    String? id,
    ToolType? toolType,
    SessionStatus? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<TaskItem>? items,
    Map<String, dynamic>? options,
  }) {
    return TaskSession(
      id: id ?? this.id,
      toolType: toolType ?? this.toolType,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      items: items ?? this.items,
      options: options ?? this.options,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'toolType': toolType.name,
      'status': status.name,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'options': options,
      'items': items.map((e) => e.toJson()).toList(),
    };
  }

  factory TaskSession.fromJson(Map<String, dynamic> json) {
    final toolName = json['toolType'] as String? ?? 'normalize';
    final statusName = json['status'] as String? ?? 'running';
    final rawItems = (json['items'] as List<dynamic>? ?? const []);
    final rawOptions = json['options'] as Map<String, dynamic>? ?? const {};

    return TaskSession(
      id: json['id'] as String,
      toolType: ToolType.values.firstWhere(
        (e) => e.name == toolName,
        orElse: () => ToolType.normalize,
      ),
      status: SessionStatus.values.firstWhere(
        (e) => e.name == statusName,
        orElse: () => SessionStatus.running,
      ),
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
      options: Map<String, dynamic>.from(rawOptions),
      items: rawItems
          .map((e) => TaskItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}
