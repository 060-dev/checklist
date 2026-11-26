import 'package:flutter/foundation.dart';
import 'package:morro_do_peo/models/operator.dart';

@immutable
class MobileAuthTokens {
  final String accessToken;
  final String refreshToken;
  final String tokenType;
  final int expiresIn;
  final int refreshExpiresIn;
  final Operator user;
  final Map<String, dynamic> rawUser;

  const MobileAuthTokens({
    required this.accessToken,
    required this.refreshToken,
    this.tokenType = 'bearer',
    required this.expiresIn,
    required this.refreshExpiresIn,
    required this.user,
    this.rawUser = const {},
  });

  factory MobileAuthTokens.fromJson(Map<String, dynamic> json) {
    final userMap = (json['user'] is Map)
        ? (json['user'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    return MobileAuthTokens(
      accessToken: (json['access_token'] as String?) ?? '',
      refreshToken: (json['refresh_token'] as String?) ?? '',
      tokenType: (json['token_type'] as String?) ?? 'bearer',
      expiresIn: (json['expires_in'] as num?)?.toInt() ?? 0,
      refreshExpiresIn: (json['refresh_expires_in'] as num?)?.toInt() ?? 0,
      user: Operator.fromUserRead(userMap),
      rawUser: userMap,
    );
  }
}

@immutable
class MobileProfileDetail {
  final int id;
  final String name;
  final String role;
  final String? phone;
  final int activeChecklists;
  final int openExecutions;
  final int openOccurrences;

  const MobileProfileDetail({
    required this.id,
    required this.name,
    required this.role,
    this.phone,
    this.activeChecklists = 0,
    this.openExecutions = 0,
    this.openOccurrences = 0,
  });

  factory MobileProfileDetail.fromJson(Map<String, dynamic> json) =>
      MobileProfileDetail(
        id: (json['id'] as num?)?.toInt() ?? 0,
        name: (json['name'] as String?) ?? '',
        role: (json['role'] as String?) ?? 'colaborador',
        phone: json['phone'] as String?,
        activeChecklists: (json['active_checklists'] as num?)?.toInt() ?? 0,
        openExecutions: (json['open_executions'] as num?)?.toInt() ?? 0,
        openOccurrences: (json['open_occurrences'] as num?)?.toInt() ?? 0,
      );

  Operator toOperator() => Operator(
    id: id.toString(),
    farmId: 'morro-do-peao',
    name: name,
    active: true,
    role: role,
    phone: phone,
  );
}

@immutable
class TerritoryPlot {
  final int id;
  final int farmId;
  final int? areaId;
  final String name;
  final String? description;
  final bool isActive;

  const TerritoryPlot({
    required this.id,
    required this.farmId,
    this.areaId,
    required this.name,
    this.description,
    this.isActive = true,
  });

  factory TerritoryPlot.fromJson(Map<String, dynamic> json) => TerritoryPlot(
    id: (json['id'] as num?)?.toInt() ?? 0,
    farmId: (json['farm_id'] as num?)?.toInt() ?? 0,
    areaId: (json['area_id'] as num?)?.toInt(),
    name: (json['name'] as String?) ?? '',
    description: json['description'] as String?,
    isActive: (json['is_active'] as bool?) ?? true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'farm_id': farmId,
    if (areaId != null) 'area_id': areaId,
    'name': name,
    if (description != null) 'description': description,
    'is_active': isActive,
  };
}

@immutable
class TerritoryArea {
  final int id;
  final int farmId;
  final String name;
  final String? description;
  final bool isActive;
  final List<TerritoryPlot> plots;

  const TerritoryArea({
    required this.id,
    required this.farmId,
    required this.name,
    this.description,
    this.isActive = true,
    this.plots = const [],
  });

  factory TerritoryArea.fromJson(Map<String, dynamic> json) => TerritoryArea(
    id: (json['id'] as num?)?.toInt() ?? 0,
    farmId: (json['farm_id'] as num?)?.toInt() ?? 0,
    name: (json['name'] as String?) ?? '',
    description: json['description'] as String?,
    isActive: (json['is_active'] as bool?) ?? true,
    plots: (json['plots'] is List)
        ? (json['plots'] as List)
              .whereType<Map>()
              .map((e) => TerritoryPlot.fromJson(e.cast<String, dynamic>()))
              .toList()
        : const [],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'farm_id': farmId,
    'name': name,
    if (description != null) 'description': description,
    'is_active': isActive,
    'plots': plots.map((e) => e.toJson()).toList(),
  };
}

@immutable
class TerritoryFarm {
  final int id;
  final String name;
  final String? description;
  final bool isActive;
  final List<TerritoryArea> areas;
  final List<TerritoryPlot> plots;

  const TerritoryFarm({
    required this.id,
    required this.name,
    this.description,
    this.isActive = true,
    this.areas = const [],
    this.plots = const [],
  });

  factory TerritoryFarm.fromJson(Map<String, dynamic> json) => TerritoryFarm(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: (json['name'] as String?) ?? '',
    description: json['description'] as String?,
    isActive: (json['is_active'] as bool?) ?? true,
    areas: (json['areas'] is List)
        ? (json['areas'] as List)
              .whereType<Map>()
              .map((e) => TerritoryArea.fromJson(e.cast<String, dynamic>()))
              .toList()
        : const [],
    plots: (json['plots'] is List)
        ? (json['plots'] as List)
              .whereType<Map>()
              .map((e) => TerritoryPlot.fromJson(e.cast<String, dynamic>()))
              .toList()
        : const [],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (description != null) 'description': description,
    'is_active': isActive,
    'areas': areas.map((e) => e.toJson()).toList(),
    'plots': plots.map((e) => e.toJson()).toList(),
  };
}

@immutable
class TerritoryScope {
  final int farmId;
  final int? territoryAreaId;
  final int? plotId;
  final bool canManage;

  const TerritoryScope({
    required this.farmId,
    this.territoryAreaId,
    this.plotId,
    this.canManage = false,
  });

  factory TerritoryScope.fromJson(Map<String, dynamic> json) => TerritoryScope(
    farmId: (json['farm_id'] as num?)?.toInt() ?? 0,
    territoryAreaId: (json['territory_area_id'] as num?)?.toInt(),
    plotId: (json['plot_id'] as num?)?.toInt(),
    canManage: json['can_manage'] == true,
  );

  Map<String, dynamic> toJson() => {
    'farm_id': farmId,
    if (territoryAreaId != null) 'territory_area_id': territoryAreaId,
    if (plotId != null) 'plot_id': plotId,
    'can_manage': canManage,
  };
}

@immutable
class MobileTerritoryData {
  final List<TerritoryFarm> farms;
  final List<TerritoryScope> scopes;

  const MobileTerritoryData({
    this.farms = const [],
    this.scopes = const [],
  });

  factory MobileTerritoryData.fromJson(Map<String, dynamic> json) =>
      MobileTerritoryData(
        farms: (json['farms'] is List)
            ? (json['farms'] as List)
                  .whereType<Map>()
                  .map((e) => TerritoryFarm.fromJson(e.cast<String, dynamic>()))
                  .toList()
            : const [],
        scopes: (json['scopes'] is List)
            ? (json['scopes'] as List)
                  .whereType<Map>()
                  .map(
                    (e) => TerritoryScope.fromJson(e.cast<String, dynamic>()),
                  )
                  .toList()
            : const [],
      );

  Map<String, dynamic> toJson() => {
    'farms': farms.map((e) => e.toJson()).toList(),
    'scopes': scopes.map((e) => e.toJson()).toList(),
  };
}

@immutable
class FloatingChecklistTemplate {
  final int id;
  final String? code;
  final String title;
  final String? description;
  final String? instructions;
  final String? areaId;
  final String? areaTitle;
  final String category;
  final bool isFloating;
  final int questionCount;
  final bool requiresBoolean;
  final bool requiresPhoto;
  final bool requiresAudio;
  final bool isActive;

  const FloatingChecklistTemplate({
    required this.id,
    this.code,
    required this.title,
    this.description,
    this.instructions,
    this.areaId,
    this.areaTitle,
    this.category = 'operational',
    this.isFloating = true,
    this.questionCount = 0,
    this.requiresBoolean = false,
    this.requiresPhoto = false,
    this.requiresAudio = false,
    this.isActive = true,
  });

  factory FloatingChecklistTemplate.fromJson(Map<String, dynamic> json) =>
      FloatingChecklistTemplate(
        id: (json['id'] as num?)?.toInt() ?? 0,
        code: json['code'] as String?,
        title: (json['title'] as String?) ?? '',
        description: json['description'] as String?,
        instructions: json['instructions'] as String?,
        areaId: json['area_id'] as String?,
        areaTitle: json['area_title'] as String?,
        category: (json['category'] as String?) ?? 'operational',
        isFloating: json['is_floating'] == true,
        questionCount: (json['questions'] is List)
            ? (json['questions'] as List).length
            : 0,
        requiresBoolean: json['requires_boolean'] == true,
        requiresPhoto: json['requires_photo'] == true,
        requiresAudio: json['requires_audio'] == true,
        isActive: (json['is_active'] as bool?) ?? true,
      );
}

@immutable
class ChecklistDraft {
  final int taskId;
  final Map<String, dynamic> answers;
  final bool? booleanAnswer;
  final String? notes;
  final int revision;
  final int? updatedByUserId;
  final DateTime? updatedAt;

  const ChecklistDraft({
    required this.taskId,
    this.answers = const {},
    this.booleanAnswer,
    this.notes,
    this.revision = 0,
    this.updatedByUserId,
    this.updatedAt,
  });

  factory ChecklistDraft.fromJson(Map<String, dynamic> json) => ChecklistDraft(
    taskId: (json['task_id'] as num?)?.toInt() ?? 0,
    answers: (json['answers'] is Map)
        ? (json['answers'] as Map).cast<String, dynamic>()
        : const {},
    booleanAnswer: json['boolean_answer'] as bool?,
    notes: json['notes'] as String?,
    revision: (json['revision'] as num?)?.toInt() ?? 0,
    updatedByUserId: (json['updated_by_user_id'] as num?)?.toInt(),
    updatedAt: (json['updated_at'] is String)
        ? DateTime.tryParse(json['updated_at'] as String)
        : null,
  );
}

@immutable
class ChecklistCollaborationInfo {
  final int taskId;
  final int revision;
  final List<Map<String, dynamic>> contributors;
  final List<Map<String, dynamic>> draftEvidence;
  final Map<String, dynamic>? location;
  final Map<String, dynamic> raw;

  const ChecklistCollaborationInfo({
    required this.taskId,
    this.revision = 0,
    this.contributors = const [],
    this.draftEvidence = const [],
    this.location,
    this.raw = const {},
  });

  factory ChecklistCollaborationInfo.fromJson(Map<String, dynamic> json) {
    final contribRaw = json['contributors'];
    final evRaw = json['draft_evidence'] ?? json['evidence'];
    return ChecklistCollaborationInfo(
      taskId: (json['task_id'] as num?)?.toInt() ?? 0,
      revision: (json['revision'] as num?)?.toInt() ?? 0,
      contributors: (contribRaw is List)
          ? contribRaw
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : const [],
      draftEvidence: (evRaw is List)
          ? evRaw
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : const [],
      location: (json['location'] is Map)
          ? (json['location'] as Map).cast<String, dynamic>()
          : null,
      raw: json,
    );
  }
}

@immutable
class ChecklistContributionSummary {
  final String executionId;
  final String title;
  final String? location;
  final String status;
  final DateTime? dueAt;
  final Map<String, dynamic> raw;

  const ChecklistContributionSummary({
    required this.executionId,
    required this.title,
    this.location,
    this.status = 'pending',
    this.dueAt,
    this.raw = const {},
  });

  factory ChecklistContributionSummary.fromJson(Map<String, dynamic> json) =>
      ChecklistContributionSummary(
        executionId:
            (json['execution_id'] as num?)?.toString() ??
            (json['task_id'] as num?)?.toString() ??
            (json['execution_id']?.toString() ??
                (json['task_id']?.toString() ?? '')),
        title: (json['title'] as String?) ?? 'Checklist compartilhado',
        location: json['location'] as String?,
        status: (json['status'] as String?) ?? 'pending',
        dueAt: (json['due_at'] is String)
            ? DateTime.tryParse(json['due_at'] as String)
            : null,
        raw: json,
      );
}

@immutable
class VideoPreparation {
  final String id;
  final String status;
  final String? originalSha256;
  final String? preparedSha256;
  final String? preparedUrl;
  final String? error;
  final Map<String, dynamic> variants;
  final DateTime? createdAt;
  final Map<String, dynamic> raw;

  const VideoPreparation({
    required this.id,
    this.status = 'pending',
    this.originalSha256,
    this.preparedSha256,
    this.preparedUrl,
    this.error,
    this.variants = const {},
    this.createdAt,
    this.raw = const {},
  });

  bool get isReady => status == 'ready' || status == 'completed';
  bool get isFailed => status == 'failed' || status == 'error';

  factory VideoPreparation.fromJson(Map<String, dynamic> json) =>
      VideoPreparation(
        id:
            (json['preparation_id'] as String?) ??
            (json['id'] as String?) ??
            ((json['id'] as num?)?.toString() ?? ''),
        status: (json['status'] as String?) ?? 'pending',
        originalSha256: json['original_sha256'] as String?,
        preparedSha256: json['prepared_sha256'] as String?,
        preparedUrl: json['prepared_url'] as String?,
        error: json['error'] as String?,
        variants: (json['variants'] is Map)
            ? (json['variants'] as Map).cast<String, dynamic>()
            : const {},
        createdAt: (json['created_at'] is String)
            ? DateTime.tryParse(json['created_at'] as String)
            : null,
        raw: json,
      );
}

@immutable
class PaginatedResult<T> {
  final List<T> items;
  final int page;
  final int pageSize;
  final int total;
  final int pages;

  const PaginatedResult({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.pages,
  });
}

@immutable
class ChecklistAssignment {
  final String assignmentId;
  final String checklistId;
  final String title;
  final String description;
  final String? location;
  final String? frequency;
  final int? interval;
  final List<int> weekdays;
  final int? dayOfMonth;
  final String? startDate;
  final String? endDate;
  final String? dueTime;
  final String? nextExecutionId;
  final DateTime? nextDueAt;
  final String? nextStatus;

  const ChecklistAssignment({
    required this.assignmentId,
    required this.checklistId,
    required this.title,
    required this.description,
    required this.location,
    required this.frequency,
    required this.interval,
    required this.weekdays,
    required this.dayOfMonth,
    required this.startDate,
    required this.endDate,
    required this.dueTime,
    required this.nextExecutionId,
    required this.nextDueAt,
    required this.nextStatus,
  });

  factory ChecklistAssignment.fromJson(Map<String, dynamic> json) =>
      ChecklistAssignment(
        assignmentId:
            (json['assignment_id'] as num?)?.toString() ??
            (json['assignment_id']?.toString() ?? ''),
        checklistId:
            (json['checklist_id'] as num?)?.toString() ??
            (json['checklist_id']?.toString() ?? ''),
        title: (json['title'] as String?) ?? '',
        description: (json['description'] as String?) ?? '',
        location: json['location'] as String?,
        frequency: json['frequency'] as String?,
        interval: (json['interval'] as num?)?.toInt(),
        weekdays: (json['weekdays'] is List)
            ? (json['weekdays'] as List)
                  .whereType<num>()
                  .map((e) => e.toInt())
                  .toList()
            : const [],
        dayOfMonth: (json['day_of_month'] as num?)?.toInt(),
        startDate: json['start_date'] as String?,
        endDate: json['end_date'] as String?,
        dueTime: json['due_time'] as String?,
        nextExecutionId:
            (json['next_execution_id'] as num?)?.toString() ??
            (json['next_execution_id']?.toString()),
        nextDueAt: (json['next_due_at'] is String)
            ? DateTime.tryParse(json['next_due_at'] as String)
            : null,
        nextStatus: json['next_status'] as String?,
      );

  Map<String, dynamic> toJson() => {
    'assignment_id': assignmentId,
    'checklist_id': checklistId,
    'title': title,
    'description': description,
    'location': location,
    'frequency': frequency,
    'interval': interval,
    'weekdays': weekdays,
    'day_of_month': dayOfMonth,
    'start_date': startDate,
    'end_date': endDate,
    'due_time': dueTime,
    'next_execution_id': nextExecutionId,
    'next_due_at': nextDueAt?.toIso8601String(),
    'next_status': nextStatus,
  };
}

@immutable
class ExecutionSummary {
  final String executionId;
  final String assignmentId;
  final String checklistId;
  final String employeeId;
  final String title;
  final String? location;
  final DateTime? dueAt;
  final String status;
  final String? completionStatus;
  final DateTime? scheduledFor;
  final bool isFloating;
  final String? shiftLabel;
  final DateTime? windowStartAt;
  final DateTime? windowEndAt;
  final Map<String, dynamic>? deviceTiming;
  final Map<String, dynamic>? result;
  final Map<String, dynamic> translations;

  const ExecutionSummary({
    required this.executionId,
    required this.assignmentId,
    required this.checklistId,
    required this.employeeId,
    required this.title,
    required this.location,
    required this.dueAt,
    required this.status,
    this.completionStatus,
    this.scheduledFor,
    this.isFloating = false,
    this.shiftLabel,
    this.windowStartAt,
    this.windowEndAt,
    this.deviceTiming,
    this.result,
    this.translations = const {},
  });

  factory ExecutionSummary.fromJson(Map<String, dynamic> json) =>
      ExecutionSummary(
        executionId:
            (json['execution_id'] as num?)?.toString() ??
            (json['execution_id']?.toString() ?? ''),
        assignmentId:
            (json['assignment_id'] as num?)?.toString() ??
            (json['assignment_id']?.toString() ?? ''),
        checklistId:
            (json['checklist_id'] as num?)?.toString() ??
            (json['checklist_id']?.toString() ?? ''),
        employeeId:
            (json['employee_id'] as num?)?.toString() ??
            (json['employee_id']?.toString() ?? ''),
        title: (json['title'] as String?) ?? '',
        location: json['location'] as String?,
        dueAt: (json['due_at'] is String)
            ? DateTime.tryParse(json['due_at'] as String)
            : null,
        status: (json['status'] as String?) ?? 'pending',
        completionStatus: json['completion_status'] as String?,
        scheduledFor: (json['scheduled_for'] is String)
            ? DateTime.tryParse(json['scheduled_for'] as String)
            : null,
        isFloating: json['is_floating'] == true,
        shiftLabel: json['shift_label'] as String?,
        windowStartAt: (json['window_start_at'] is String)
            ? DateTime.tryParse(json['window_start_at'] as String)
            : null,
        windowEndAt: (json['window_end_at'] is String)
            ? DateTime.tryParse(json['window_end_at'] as String)
            : null,
        deviceTiming: (json['device_timing'] is Map)
            ? (json['device_timing'] as Map).cast<String, dynamic>()
            : null,
        result: (json['result'] is Map)
            ? (json['result'] as Map).cast<String, dynamic>()
            : null,
        translations: (json['translations'] is Map)
            ? (json['translations'] as Map).cast<String, dynamic>()
            : const {},
      );

  Map<String, dynamic> toJson() => {
    'execution_id': executionId,
    'assignment_id': assignmentId,
    'checklist_id': checklistId,
    'employee_id': employeeId,
    'title': title,
    'location': location,
    'due_at': dueAt?.toIso8601String(),
    'status': status,
    'completion_status': completionStatus,
    'scheduled_for': scheduledFor?.toIso8601String(),
    'is_floating': isFloating,
    if (shiftLabel != null) 'shift_label': shiftLabel,
    if (windowStartAt != null) 'window_start_at': windowStartAt!.toIso8601String(),
    if (windowEndAt != null) 'window_end_at': windowEndAt!.toIso8601String(),
    if (deviceTiming != null) 'device_timing': deviceTiming,
    if (result != null) 'result': result,
    if (translations.isNotEmpty) 'translations': translations,
  };
}

@immutable
class ExecutionDetail {
  final Map<String, dynamic> raw;

  const ExecutionDetail(this.raw);

  String get executionId =>
      (raw['execution_id'] as num?)?.toString() ??
      (raw['execution_id']?.toString() ?? '');
  String get assignmentId =>
      (raw['assignment_id'] as num?)?.toString() ??
      (raw['assignment_id']?.toString() ?? '');
  String get checklistId =>
      (raw['checklist_id'] as num?)?.toString() ??
      (raw['checklist_id']?.toString() ?? '');
  String get employeeId =>
      (raw['employee_id'] as num?)?.toString() ??
      (raw['employee_id']?.toString() ?? '');
  String get title => (raw['title'] as String?) ?? '';
  String? get description => raw['description'] as String?;
  String? get instructions => raw['instructions'] as String?;
  String? get location => raw['location'] as String?;
  String get status => (raw['status'] as String?) ?? 'pending';
  String? get completionStatus => raw['completion_status'] as String?;
  bool get isFloating => raw['is_floating'] == true;
  String? get shiftLabel => raw['shift_label'] as String?;
  DateTime? get windowStartAt => (raw['window_start_at'] is String)
      ? DateTime.tryParse(raw['window_start_at'] as String)
      : null;
  DateTime? get windowEndAt => (raw['window_end_at'] is String)
      ? DateTime.tryParse(raw['window_end_at'] as String)
      : null;
  Map<String, dynamic>? get deviceTiming => (raw['device_timing'] is Map)
      ? (raw['device_timing'] as Map).cast<String, dynamic>()
      : null;
  Map<String, dynamic>? get result => (raw['result'] is Map)
      ? (raw['result'] as Map).cast<String, dynamic>()
      : null;
  Map<String, dynamic> get translations => (raw['translations'] is Map)
      ? (raw['translations'] as Map).cast<String, dynamic>()
      : const {};
  DateTime? get dueAt => (raw['due_at'] is String)
      ? DateTime.tryParse(raw['due_at'] as String)
      : null;
  DateTime? get scheduledFor => (raw['scheduled_for'] is String)
      ? DateTime.tryParse(raw['scheduled_for'] as String)
      : null;
  Map<String, dynamic>? get narrationAudio =>
      (raw['narration_audio'] is Map)
          ? (raw['narration_audio'] as Map).cast<String, dynamic>()
          : null;

  bool get isSimpleBoolean =>
      raw['requirements'] is Map &&
      ((raw['requirements'] as Map)['boolean'] == true) &&
      ((raw['questions'] is List) ? (raw['questions'] as List).isEmpty : true);

  // --- Completed-execution result fields (MobileExecution schema) ----------

  String? get completedNotes => raw['notes'] as String?;

  bool? get completedBooleanAnswer => raw['boolean_answer'] as bool?;

  Map<String, dynamic> get completedAnswers => (raw['answers'] is Map)
      ? (raw['answers'] as Map).cast<String, dynamic>()
      : const <String, dynamic>{};

  List<Map<String, dynamic>> get completedEvidence => (raw['evidence'] is List)
      ? (raw['evidence'] as List)
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList()
      : const <Map<String, dynamic>>[];

  DateTime? get completedAt => (raw['completed_at'] is String)
      ? DateTime.tryParse(raw['completed_at'] as String)
      : null;
}

@immutable
class MobileEvidenceRef {
  final String id;
  final String kind;
  final String? questionId;
  final String originalName;
  final String url;
  final String sha256;
  final String? transcription;
  final DateTime? transcribedAt;
  final Map<String, dynamic>? captureMetadata;

  const MobileEvidenceRef({
    required this.id,
    required this.kind,
    required this.questionId,
    required this.originalName,
    required this.url,
    required this.sha256,
    this.transcription,
    this.transcribedAt,
    this.captureMetadata,
  });

  /// Checklist evidence (`MobileEvidence`) carries an explicit `kind`.
  /// Occurrence attachments (`MobileOccurrenceAttachment`) don't have a
  /// `kind` field at all, only `content_type` (e.g. `image/jpeg`,
  /// `audio/mp4`, `video/mp4`) — derive it from that instead when missing.
  static String kindFromContentType(String contentType) {
    final ct = contentType.trim().toLowerCase();
    if (ct.startsWith('image/')) return 'photo';
    if (ct.startsWith('audio/')) return 'audio';
    if (ct.startsWith('video/')) return 'video';
    if (ct.isNotEmpty) return 'file';
    return '';
  }

  factory MobileEvidenceRef.fromJson(Map<String, dynamic> json) =>
      MobileEvidenceRef(
        id: (json['id'] as num?)?.toString() ?? (json['id']?.toString() ?? ''),
        kind:
            (json['kind'] as String?) ??
            kindFromContentType((json['content_type'] as String?) ?? ''),
        questionId: json['question_id']?.toString(),
        originalName: (json['original_name'] as String?) ?? '',
        url: (json['url'] as String?) ?? '',
        sha256: (json['sha256'] as String?) ?? '',
        transcription: json['transcription'] as String?,
        transcribedAt: (json['transcribed_at'] is String)
            ? DateTime.tryParse(json['transcribed_at'] as String)
            : null,
        captureMetadata: (json['capture_metadata'] is Map)
            ? (json['capture_metadata'] as Map).cast<String, dynamic>()
            : null,
      );
}

@immutable
class OccurrenceSummary {
  final String occurrenceId;
  final String title;
  final String? location;
  final String? activity;
  final int? farmId;
  final int? territoryAreaId;
  final int? plotId;
  final String? source;
  final String status;
  final String? priority;
  final DateTime? dueAt;
  final bool isOverdue;

  const OccurrenceSummary({
    required this.occurrenceId,
    required this.title,
    required this.location,
    this.activity,
    this.farmId,
    this.territoryAreaId,
    this.plotId,
    this.source,
    required this.status,
    required this.priority,
    required this.dueAt,
    required this.isOverdue,
  });

  factory OccurrenceSummary.fromJson(Map<String, dynamic> json) =>
      OccurrenceSummary(
        occurrenceId:
            (json['occurrence_id'] as num?)?.toString() ??
            (json['id'] as num?)?.toString() ??
            (json['occurrence_id']?.toString() ??
                (json['id']?.toString() ?? '')),
        title: (json['title'] as String?) ?? '',
        location: json['location'] as String?,
        activity: json['activity'] as String?,
        farmId: (json['farm_id'] as num?)?.toInt(),
        territoryAreaId: (json['territory_area_id'] as num?)?.toInt(),
        plotId: (json['plot_id'] as num?)?.toInt(),
        source: json['source'] as String?,
        status: (json['status'] as String?) ?? 'open',
        priority: json['priority'] as String?,
        dueAt: (json['due_at'] is String)
            ? DateTime.tryParse(json['due_at'] as String)
            : null,
        isOverdue: json['is_overdue'] == true,
      );

  Map<String, dynamic> toJson() => {
    'occurrence_id': occurrenceId,
    'title': title,
    'location': location,
    if (activity != null) 'activity': activity,
    if (farmId != null) 'farm_id': farmId,
    if (territoryAreaId != null) 'territory_area_id': territoryAreaId,
    if (plotId != null) 'plot_id': plotId,
    if (source != null) 'source': source,
    'status': status,
    'priority': priority,
    'due_at': dueAt?.toIso8601String(),
    'is_overdue': isOverdue,
  };
}

@immutable
class OccurrenceDetail {
  final Map<String, dynamic> raw;
  const OccurrenceDetail(this.raw);
  String get occurrenceId =>
      (raw['occurrence_id'] as num?)?.toString() ??
      (raw['id'] as num?)?.toString() ??
      (raw['occurrence_id']?.toString() ?? (raw['id']?.toString() ?? ''));
  String get title => (raw['title'] as String?) ?? '';
  String? get description => raw['description'] as String?;
  String? get location => raw['location'] as String?;
  String? get activity => raw['activity'] as String?;
  int? get farmId => (raw['farm_id'] as num?)?.toInt();
  int? get territoryAreaId => (raw['territory_area_id'] as num?)?.toInt();
  int? get plotId => (raw['plot_id'] as num?)?.toInt();
  String? get source => raw['source'] as String?;
  String get status => (raw['status'] as String?) ?? 'open';
  String? get priority => raw['priority'] as String?;
  DateTime? get dueAt => (raw['due_at'] is String)
      ? DateTime.tryParse(raw['due_at'] as String)
      : null;
  bool get isOverdue => raw['is_overdue'] == true;
  DateTime? get createdAt => (raw['created_at'] is String)
      ? DateTime.tryParse(raw['created_at'] as String)
      : null;
  DateTime? get resolvedAt => (raw['resolved_at'] is String)
      ? DateTime.tryParse(raw['resolved_at'] as String)
      : null;
  String? get resolutionNotes => raw['resolution_notes'] as String?;
  Map<String, dynamic>? get narrationAudio =>
      (raw['narration_audio'] is Map)
          ? (raw['narration_audio'] as Map).cast<String, dynamic>()
          : null;

  List<Map<String, dynamic>> get attachments => (raw['attachments'] is List)
      ? (raw['attachments'] as List)
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList()
      : const <Map<String, dynamic>>[];
}
