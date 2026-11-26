import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:morro_do_peo/models/alert_models.dart';
import 'package:morro_do_peo/models/checklist_question_models.dart';
import 'package:morro_do_peo/models/mobile_api_models.dart';
import 'package:morro_do_peo/models/purchase_models.dart';
import 'package:morro_do_peo/models/operator.dart';
import 'package:morro_do_peo/services/mobile_api_client.dart';

class MobileApiServices {
  final MobileApiClient client;
  const MobileApiServices({required this.client});

  Future<MobileAuthTokens> mobileLogin({
    required String origin,
    required String email,
    required String password,
  }) async {
    final base = origin.endsWith('/')
        ? origin.substring(0, origin.length - 1)
        : origin;
    return client.postRawJson<MobileAuthTokens>(
      uri: Uri.parse('$base/auth/mobile/login'),
      body: <String, dynamic>{
        'email': email.trim(),
        'password': password,
      },
      decode: (json) => MobileAuthTokens.fromJson(
        (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
      ),
    );
  }

  Future<MobileAuthTokens> mobileRefresh({
    required String origin,
    required String refreshToken,
  }) async {
    final base = origin.endsWith('/')
        ? origin.substring(0, origin.length - 1)
        : origin;
    return client.postRawJson<MobileAuthTokens>(
      uri: Uri.parse('$base/auth/mobile/refresh'),
      body: <String, dynamic>{'refresh_token': refreshToken},
      decode: (json) => MobileAuthTokens.fromJson(
        (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
      ),
    );
  }

  Future<MobileProfileDetail> getMe() async {
    final env = await client.getJson<Map<String, dynamic>>(
      path: '/me',
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return MobileProfileDetail.fromJson(env.data ?? const <String, dynamic>{});
  }

  Future<MobileTerritoryData> getMyTerritories() async {
    final env = await client.getJson<Map<String, dynamic>>(
      path: '/me/territories',
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return MobileTerritoryData.fromJson(env.data ?? const <String, dynamic>{});
  }

  Future<List<FloatingChecklistTemplate>> listFloatingChecklists() async {
    final env = await client.getJson<List<dynamic>>(
      path: '/me/floating-checklists',
      decodeData: _extractArrayData,
    );
    final items = <FloatingChecklistTemplate>[];
    for (final it in env.data ?? const <dynamic>[]) {
      if (it is Map<String, dynamic>) {
        items.add(FloatingChecklistTemplate.fromJson(it));
      } else if (it is Map) {
        items.add(
          FloatingChecklistTemplate.fromJson(it.cast<String, dynamic>()),
        );
      }
    }
    return items;
  }

  Future<ExecutionSummary> startFloatingChecklist({
    required String checklistId,
    String? location,
    required String idempotencyKey,
  }) async {
    final loc = (location ?? '').trim();
    final env = await client.postJson<Map<String, dynamic>>(
      path: '/me/floating-checklists/$checklistId/start',
      body: <String, dynamic>{
        if (loc.isNotEmpty) 'location': loc,
      },
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return ExecutionSummary.fromJson(env.data ?? const <String, dynamic>{});
  }

  Future<Operator?> validateEmployeeCode(String code) async {
    final tempClient = MobileApiClient(
      apiBaseUrl: client.apiBaseUrl,
      apiKey: client.apiKey,
      employeeCode: code,
      requestTimeout: client.requestTimeout,
      uploadTimeout: client.uploadTimeout,
    );

    try {
      final tempApi = MobileApiServices(client: tempClient);
      try {
        final me = await tempApi.getMe();
        if (me.id > 0) return me.toOperator();
      } catch (_) {
        // Fallback to /employees when /me is unavailable.
      }
      final env = await tempClient.getJson<Map<String, dynamic>>(
        path: '/employees',
        decodeData: (json) =>
            (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
      );

      final data = env.data ?? const <String, dynamic>{};
      final itemsRaw = data['items'];
      if (itemsRaw is List && itemsRaw.isNotEmpty) {
        final first = itemsRaw.first;
        if (first is Map) {
          return Operator.fromMobileApiEmployee(first.cast<String, dynamic>());
        }
      }
      return null;
    } catch (e) {
      debugPrint('Validation failed: $e');
      return null;
    } finally {
      tempClient.dispose();
    }
  }

  Future<PaginatedResult<ChecklistAssignment>> listAssignments({
    required String employeeId,
    String? search,
    int page = 1,
    int pageSize = 25,
    String order = 'title_asc',
  }) async {
    final env = await client.getJson<Map<String, dynamic>>(
      path: '/employees/$employeeId/checklists',
      query: {
        'page': page.toString(),
        'page_size': pageSize.toString(),
        'order': order,
        if ((search ?? '').trim().isNotEmpty) 'search': search!.trim(),
      },
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );

    final data = env.data ?? const <String, dynamic>{};
    final itemsRaw = data['items'];
    final items = <ChecklistAssignment>[];
    if (itemsRaw is List) {
      for (final it in itemsRaw) {
        try {
          // Avoid double-adding when `it` is already `Map<String, dynamic>`.
          if (it is Map<String, dynamic>) {
            items.add(ChecklistAssignment.fromJson(it));
          } else if (it is Map) {
            items.add(ChecklistAssignment.fromJson(it.cast<String, dynamic>()));
          }
        } catch (e) {
          debugPrint('Skipping invalid assignment item: $e');
        }
      }
    }

    return PaginatedResult(
      items: items,
      page: (data['page'] as num?)?.toInt() ?? page,
      pageSize: (data['page_size'] as num?)?.toInt() ?? pageSize,
      total: (data['total'] as num?)?.toInt() ?? items.length,
      pages: (data['pages'] as num?)?.toInt() ?? 1,
    );
  }

  Future<Map<String, dynamic>> getAssignmentDetail({
    required String employeeId,
    required String assignmentId,
  }) async {
    final env = await client.getJson<Map<String, dynamic>>(
      path: '/employees/$employeeId/checklists/$assignmentId',
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return env.data ?? const <String, dynamic>{};
  }

  Future<PaginatedResult<ExecutionSummary>> listExecutions({
    required String employeeId,
    String? status,
    String? assignmentId,
    String? dateFrom,
    String? dateTo,
    String order = 'due_asc',
    int page = 1,
    int pageSize = 25,
  }) async {
    final env = await client.getJson<Map<String, dynamic>>(
      path: '/employees/$employeeId/executions',
      query: {
        'page': page.toString(),
        'page_size': pageSize.toString(),
        'order': order,
        if ((status ?? '').trim().isNotEmpty) 'status': status!.trim(),
        if ((assignmentId ?? '').trim().isNotEmpty)
          'assignment_id': assignmentId!.trim(),
        if ((dateFrom ?? '').trim().isNotEmpty) 'date_from': dateFrom!.trim(),
        if ((dateTo ?? '').trim().isNotEmpty) 'date_to': dateTo!.trim(),
      },
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );

    final data = env.data ?? const <String, dynamic>{};
    final itemsRaw = data['items'];
    final items = <ExecutionSummary>[];
    if (itemsRaw is List) {
      for (final it in itemsRaw) {
        try {
          if (it is Map<String, dynamic>) {
            items.add(ExecutionSummary.fromJson(it));
          } else if (it is Map) {
            items.add(ExecutionSummary.fromJson(it.cast<String, dynamic>()));
          }
        } catch (e) {
          debugPrint('Skipping invalid execution item: $e');
        }
      }
    }

    return PaginatedResult(
      items: items,
      page: (data['page'] as num?)?.toInt() ?? page,
      pageSize: (data['page_size'] as num?)?.toInt() ?? pageSize,
      total: (data['total'] as num?)?.toInt() ?? items.length,
      pages: (data['pages'] as num?)?.toInt() ?? 1,
    );
  }

  Future<ExecutionDetail> getExecutionDetail({
    required String employeeId,
    required String executionId,
  }) async {
    final env = await client.getJson<Map<String, dynamic>>(
      path: '/employees/$employeeId/executions/$executionId',
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return ExecutionDetail(env.data ?? const <String, dynamic>{});
  }

  Future<void> markExecutionStarted({
    required String employeeId,
    required String executionId,
    required String idempotencyKey,
  }) async {
    await client.postJson<Map<String, dynamic>>(
      path: '/employees/$employeeId/executions/$executionId/start',
      body: const {},
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
  }

  Future<void> markExecutionPending({
    required String employeeId,
    required String executionId,
    required String idempotencyKey,
  }) async {
    await client.postJson<Map<String, dynamic>>(
      path: '/employees/$employeeId/executions/$executionId/pending',
      body: const {},
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
  }

  Future<void> completeExecutionJson({
    required String employeeId,
    required String executionId,
    required String idempotencyKey,
    required Map<String, dynamic> payload,
  }) async {
    await client.postJson<Map<String, dynamic>>(
      path: '/employees/$employeeId/executions/$executionId/complete',
      body: payload,
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
  }

  Future<void> completeExecutionWithEvidence({
    required String employeeId,
    required String executionId,
    required String idempotencyKey,
    required Map<String, dynamic> payload,
    http.MultipartFile? photo,
    http.MultipartFile? audio,
    List<http.MultipartFile> photos = const [],
    List<String> photoQuestionIds = const [],
    List<http.MultipartFile> audios = const [],
    List<String> audioQuestionIds = const [],
    List<http.MultipartFile> videos = const [],
    List<String> videoQuestionIds = const [],
    List<http.MultipartFile> files = const [],
    List<String> fileQuestionIds = const [],
    String? evidenceMetadataJson,
  }) async {
    final fields = <MapEntry<String, String>>[
      MapEntry('payload', jsonEncode(payload)),
      if ((evidenceMetadataJson ?? '').trim().isNotEmpty)
        MapEntry('evidence_metadata', evidenceMetadataJson!.trim()),
    ];

    // Structured evidence must be sent as repeated fields in the same order:
    // - photos + photo_question_ids
    // - audios + audio_question_ids
    // - videos + video_question_ids
    // - files + file_question_ids
    // (The service validates 1:1 cardinality.)
    final multipartFiles = <http.MultipartFile>[];

    if (photo != null) multipartFiles.add(photo);
    if (audio != null) multipartFiles.add(audio);

    if (photos.isNotEmpty) {
      for (var i = 0; i < photos.length; i++) {
        final qid = (i < photoQuestionIds.length) ? photoQuestionIds[i] : '';
        multipartFiles.add(photos[i]);
        fields.add(MapEntry('photo_question_ids', qid));
      }
    }

    if (audios.isNotEmpty) {
      for (var i = 0; i < audios.length; i++) {
        final qid = (i < audioQuestionIds.length) ? audioQuestionIds[i] : '';
        multipartFiles.add(audios[i]);
        fields.add(MapEntry('audio_question_ids', qid));
      }
    }

    if (videos.isNotEmpty) {
      for (var i = 0; i < videos.length; i++) {
        final qid = (i < videoQuestionIds.length) ? videoQuestionIds[i] : '';
        multipartFiles.add(videos[i]);
        fields.add(MapEntry('video_question_ids', qid));
      }
    }

    if (files.isNotEmpty) {
      for (var i = 0; i < files.length; i++) {
        final qid = (i < fileQuestionIds.length) ? fileQuestionIds[i] : '';
        multipartFiles.add(files[i]);
        fields.add(MapEntry('file_question_ids', qid));
      }
    }

    await client.postMultipart<Map<String, dynamic>>(
      path:
          '/employees/$employeeId/executions/$executionId/complete-with-evidence',
      idempotencyKey: idempotencyKey,
      fields: fields,
      files: multipartFiles,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
  }

  Future<Uint8List> downloadReferenceAsset({
    required String assetId,
    required String taskId,
  }) async {
    final url = client
        .buildUri('/reference-assets/$assetId', {'task_id': taskId})
        .toString();
    return client.getBinaryAbsoluteUrl(url);
  }

  // ---------------------------------------------------------------------------
  // Server-Synced Drafts & Collaborative Checklists
  // ---------------------------------------------------------------------------

  Future<ChecklistDraft> readExecutionDraft({
    required String employeeId,
    required String executionId,
  }) async {
    final env = await client.getJson<Map<String, dynamic>>(
      path: '/employees/$employeeId/executions/$executionId/draft',
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return ChecklistDraft.fromJson(env.data ?? const <String, dynamic>{});
  }

  Future<ChecklistDraft> writeExecutionDraft({
    required String employeeId,
    required String executionId,
    required int revision,
    Map<String, dynamic>? answers,
    bool? booleanAnswer,
    String? notes,
    required String idempotencyKey,
  }) async {
    final env = await client.putJson<Map<String, dynamic>>(
      path: '/employees/$employeeId/executions/$executionId/draft',
      body: <String, dynamic>{
        'revision': revision,
        if (answers != null) 'answers': answers,
        if (booleanAnswer != null) 'boolean_answer': booleanAnswer,
        if (notes != null) 'notes': notes,
      },
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return ChecklistDraft.fromJson(env.data ?? const <String, dynamic>{});
  }

  Future<ChecklistDraft> clearExecutionDraft({
    required String employeeId,
    required String executionId,
    required int revision,
    required String idempotencyKey,
  }) async {
    final env = await client.deleteJson<Map<String, dynamic>>(
      path: '/employees/$employeeId/executions/$executionId/draft',
      query: {'revision': revision.toString()},
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return ChecklistDraft.fromJson(env.data ?? const <String, dynamic>{});
  }

  Future<List<ChecklistContributionSummary>> listMyContributions() async {
    final env = await client.getJson<List<dynamic>>(
      path: '/checklists/contributions/me',
      decodeData: _extractArrayData,
    );
    final items = <ChecklistContributionSummary>[];
    for (final it in env.data ?? const <dynamic>[]) {
      if (it is Map<String, dynamic>) {
        items.add(ChecklistContributionSummary.fromJson(it));
      } else if (it is Map) {
        items.add(
          ChecklistContributionSummary.fromJson(it.cast<String, dynamic>()),
        );
      }
    }
    return items;
  }

  Future<ChecklistCollaborationInfo> getTaskCollaboration({
    required String taskId,
  }) async {
    final env = await client.getJson<Map<String, dynamic>>(
      path: '/checklists/tasks/$taskId/collaboration',
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return ChecklistCollaborationInfo.fromJson(
      env.data ?? const <String, dynamic>{},
    );
  }

  Future<Map<String, dynamic>> updateTaskLocation({
    required String taskId,
    required int revision,
    required EvidenceCaptureMetadata location,
    required String idempotencyKey,
  }) async {
    final env = await client.putJson<Map<String, dynamic>>(
      path: '/checklists/tasks/$taskId/context/location',
      body: <String, dynamic>{
        'revision': revision,
        'location': location.toJson(),
      },
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return env.data ?? const <String, dynamic>{};
  }

  Future<ChecklistDraft> readTaskDraft({required String taskId}) async {
    final env = await client.getJson<Map<String, dynamic>>(
      path: '/checklists/tasks/$taskId/draft',
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return ChecklistDraft.fromJson(env.data ?? const <String, dynamic>{});
  }

  Future<ChecklistDraft> writeTaskDraft({
    required String taskId,
    required int revision,
    Map<String, dynamic>? answers,
    bool? booleanAnswer,
    String? notes,
    required String idempotencyKey,
  }) async {
    final env = await client.putJson<Map<String, dynamic>>(
      path: '/checklists/tasks/$taskId/draft',
      body: <String, dynamic>{
        'revision': revision,
        if (answers != null) 'answers': answers,
        if (booleanAnswer != null) 'boolean_answer': booleanAnswer,
        if (notes != null) 'notes': notes,
      },
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return ChecklistDraft.fromJson(env.data ?? const <String, dynamic>{});
  }

  Future<Map<String, dynamic>> uploadTaskDraftEvidence({
    required String taskId,
    required String kind,
    required List<http.MultipartFile> files,
    required int revision,
    String questionId = '',
    bool replace = false,
    String? repeatQuestionId,
    String? instanceKey,
    String? evidenceMetadataJson,
    required String idempotencyKey,
  }) async {
    final fields = <MapEntry<String, String>>[
      MapEntry('question_id', questionId),
      MapEntry('kind', kind),
      MapEntry('revision', revision.toString()),
      MapEntry('replace', replace.toString()),
      if (repeatQuestionId != null && repeatQuestionId.isNotEmpty)
        MapEntry('repeat_question_id', repeatQuestionId),
      if (instanceKey != null && instanceKey.isNotEmpty)
        MapEntry('instance_key', instanceKey),
      if (evidenceMetadataJson != null && evidenceMetadataJson.trim().isNotEmpty)
        MapEntry('evidence_metadata', evidenceMetadataJson.trim()),
    ];
    final env = await client.postMultipart<Map<String, dynamic>>(
      path: '/checklists/tasks/$taskId/draft-evidence',
      idempotencyKey: idempotencyKey,
      fields: fields,
      files: files,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return env.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> deleteTaskDraftEvidence({
    required String taskId,
    required String evidenceId,
    required int revision,
    required String idempotencyKey,
  }) async {
    final env = await client.deleteJson<Map<String, dynamic>>(
      path: '/checklists/tasks/$taskId/draft-evidence/$evidenceId',
      query: {'revision': revision.toString()},
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return env.data ?? const <String, dynamic>{};
  }

  Future<Uint8List> downloadTaskDraftEvidence({
    required String taskId,
    required String evidenceId,
  }) async {
    final url = client
        .buildUri('/checklists/tasks/$taskId/draft-evidence/$evidenceId')
        .toString();
    return client.getBinaryAbsoluteUrl(url);
  }

  Future<VideoPreparation> prepareChecklistVideo({
    required http.MultipartFile file,
    required String idempotencyKey,
  }) async {
    final env = await client.postMultipart<VideoPreparation>(
      path: '/checklists/media/video/prepare',
      idempotencyKey: idempotencyKey,
      fields: const [],
      files: [file],
      decodeData: (json) => VideoPreparation.fromJson(
        (json is Map) ? json.cast<String, dynamic>() : const {},
      ),
    );
    return env.data!;
  }

  Future<List<VideoPreparation>> listVideoPreparations() async {
    final env = await client.getJson<List<VideoPreparation>>(
      path: '/checklists/media/video/preparations',
      decodeData: (json) => _extractArrayData(json)
          .whereType<Map>()
          .map((e) => VideoPreparation.fromJson(e.cast<String, dynamic>()))
          .toList(),
    );
    return env.data ?? const [];
  }

  Future<VideoPreparation> getVideoPreparation({
    required String preparationId,
  }) async {
    final env = await client.getJson<VideoPreparation>(
      path: '/checklists/media/video/preparations/$preparationId',
      decodeData: (json) => VideoPreparation.fromJson(
        (json is Map) ? json.cast<String, dynamic>() : const {},
      ),
    );
    return env.data!;
  }

  Future<void> deleteVideoPreparation({
    required String preparationId,
    required String idempotencyKey,
  }) async {
    await client.deleteNoContent(
      path: '/checklists/media/video/preparations/$preparationId',
      idempotencyKey: idempotencyKey,
    );
  }

  Future<Uint8List> downloadPreparedVideoVariant({
    required String preparationId,
    required String variant,
  }) async {
    final url = client
        .buildUri('/checklists/media/video/preparations/$preparationId/$variant')
        .toString();
    return client.getBinaryAbsoluteUrl(url);
  }

  Future<Uint8List> downloadEvidence({
    required String employeeId,
    required String executionId,
    required String evidenceId,
  }) async {
    // This endpoint does not use JSON envelope.
    final url = client
        .buildUri(
          '/employees/$employeeId/executions/$executionId/evidence/$evidenceId',
        )
        .toString();
    return client.getBinaryAbsoluteUrl(url);
  }

  Future<PaginatedResult<OccurrenceSummary>> listOccurrences({
    required String employeeId,
    String? status,
    String? search,
    String? dateFrom,
    String? dateTo,
    String order = 'due_desc',
    int page = 1,
    int pageSize = 25,
  }) async {
    final env = await client.getJson<Map<String, dynamic>>(
      path: '/employees/$employeeId/occurrences',
      query: {
        'page': page.toString(),
        'page_size': pageSize.toString(),
        'order': order,
        if ((status ?? '').trim().isNotEmpty) 'status': status!.trim(),
        if ((search ?? '').trim().isNotEmpty) 'search': search!.trim(),
        if ((dateFrom ?? '').trim().isNotEmpty) 'date_from': dateFrom!.trim(),
        if ((dateTo ?? '').trim().isNotEmpty) 'date_to': dateTo!.trim(),
      },
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );

    final data = env.data ?? const <String, dynamic>{};
    final itemsRaw = data['items'];
    final items = <OccurrenceSummary>[];
    if (itemsRaw is List) {
      for (final it in itemsRaw) {
        try {
          if (it is Map<String, dynamic>) {
            items.add(OccurrenceSummary.fromJson(it));
          } else if (it is Map) {
            items.add(OccurrenceSummary.fromJson(it.cast<String, dynamic>()));
          }
        } catch (e) {
          debugPrint('Skipping invalid occurrence item: $e');
        }
      }
    }

    return PaginatedResult(
      items: items,
      page: (data['page'] as num?)?.toInt() ?? page,
      pageSize: (data['page_size'] as num?)?.toInt() ?? pageSize,
      total: (data['total'] as num?)?.toInt() ?? items.length,
      pages: (data['pages'] as num?)?.toInt() ?? 1,
    );
  }

  Future<OccurrenceDetail> getOccurrenceDetail({
    required String employeeId,
    required String occurrenceId,
  }) async {
    final env = await client.getJson<Map<String, dynamic>>(
      path: '/employees/$employeeId/occurrences/$occurrenceId',
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return OccurrenceDetail(env.data ?? const <String, dynamic>{});
  }

  Future<Map<String, dynamic>> createOccurrence({
    required String employeeId,
    required String idempotencyKey,
    required Map<String, dynamic> payload,
  }) async {
    final env = await client.postJson<Map<String, dynamic>>(
      path: '/employees/$employeeId/occurrences',
      body: payload,
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return env.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> attachOccurrenceFile({
    required String employeeId,
    required String occurrenceId,
    required String idempotencyKey,
    required http.MultipartFile file,
    String? kind,
  }) async {
    final normalizedKind = (kind ?? '').trim();
    final env = await client.postMultipart<Map<String, dynamic>>(
      path: '/employees/$employeeId/occurrences/$occurrenceId/attachments',
      idempotencyKey: idempotencyKey,
      fields: [
        if (normalizedKind.isNotEmpty) MapEntry('kind', normalizedKind),
      ],
      files: [file],
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return env.data ?? const <String, dynamic>{};
  }

  /// Documents `PATCH /employees/{employee_id}/occurrences/{occurrence_id}`
  /// (`MobileOccurrenceUpdate`, added to OpenAPI v0.9.0).
  /// [resolveOccurrencePath]/[resolveOccurrencePayload] are shared with the
  /// offline queue so deferred resolutions produce the exact same request.
  static String resolveOccurrencePath({
    required String employeeId,
    required String occurrenceId,
  }) => '/employees/$employeeId/occurrences/$occurrenceId';

  static Map<String, dynamic> resolveOccurrencePayload({
    required OccurrenceDetail currentDetail,
    String? resolutionNotes,
  }) {
    final notes = (resolutionNotes ?? '').trim();
    return <String, dynamic>{
      'status': 'resolved',
      if (notes.isNotEmpty) 'resolution_notes': notes,
    };
  }

  Future<OccurrenceDetail> resolveOccurrence({
    required String employeeId,
    required String occurrenceId,
    required String idempotencyKey,
    required OccurrenceDetail currentDetail,
    String? resolutionNotes,
  }) async {
    final env = await client.patchJson<Map<String, dynamic>>(
      path: resolveOccurrencePath(
        employeeId: employeeId,
        occurrenceId: occurrenceId,
      ),
      body: resolveOccurrencePayload(
        currentDetail: currentDetail,
        resolutionNotes: resolutionNotes,
      ),
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return OccurrenceDetail(env.data ?? const <String, dynamic>{});
  }

  // ---------------------------------------------------------------------------
  // Alerts
  // ---------------------------------------------------------------------------

  /// Returns the list of alerts for [employeeId].
  /// Optionally filter by [status] (pending | sent | viewed | handled).
  /// The API returns a plain array wrapped in the standard envelope (not paginated).
  Future<List<MobileAlert>> listAlerts({
    required String employeeId,
    String? status,
  }) async {
    final query = <String, String>{};
    if ((status ?? '').trim().isNotEmpty) query['status'] = status!.trim();

    final env = await client.getJson<List<dynamic>>(
      path: '/employees/$employeeId/alerts',
      query: query.isEmpty ? null : query,
      decodeData: (json) => (json is List) ? json : const <dynamic>[],
    );

    final items = <MobileAlert>[];
    for (final it in env.data ?? const <dynamic>[]) {
      try {
        if (it is Map<String, dynamic>) {
          items.add(MobileAlert.fromJson(it));
        } else if (it is Map) {
          items.add(MobileAlert.fromJson(it.cast<String, dynamic>()));
        }
      } catch (e) {
        debugPrint('Skipping invalid alert item: \$e');
      }
    }
    return items;
  }

  /// Updates an alert's status to [status] (`viewed` or `handled`).
  Future<MobileAlert> updateAlert({
    required String employeeId,
    required String alertId,
    required String status,
    required String idempotencyKey,
  }) async {
    final env = await client.patchJson<Map<String, dynamic>>(
      path: '/employees/$employeeId/alerts/$alertId',
      body: <String, dynamic>{'status': status},
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return MobileAlert.fromJson(env.data ?? const <String, dynamic>{});
  }

  /// Transcribes an audio/video occurrence attachment.
  Future<MobileEvidenceRef> transcribeAttachment({
    required String employeeId,
    required String occurrenceId,
    required String attachmentId,
    required String idempotencyKey,
  }) async {
    final env = await client.postJson<Map<String, dynamic>>(
      path:
          '/employees/$employeeId/occurrences/$occurrenceId/attachments/$attachmentId/transcribe',
      body: const <String, dynamic>{},
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return MobileEvidenceRef.fromJson(env.data ?? const <String, dynamic>{});
  }

  // ---------------------------------------------------------------------------
  // Purchases
  // ---------------------------------------------------------------------------

  Future<PurchaseContext> getPurchaseContext() async {
    final env = await client.getJson<Map<String, dynamic>>(
      path: '/purchases/context',
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return PurchaseContext.fromJson(env.data ?? const <String, dynamic>{});
  }

  Future<PaginatedResult<PurchaseRequestSummary>> listPurchases({
    String? status,
    String? itemStatus,
    int? farmId,
    int? sectorId,
    String? priority,
    int? requesterId,
    String? search,
    String? dateFrom,
    String? dateTo,
    int page = 1,
    int pageSize = 25,
    bool viewAll = false,
  }) async {
    // `/me/purchases` only accepts `page` and `page_size`.
    // `/purchases/requests` accepts full filters.
    final query = <String, String>{
      'page': page.toString(),
      'page_size': pageSize.toString(),
      if (viewAll) ...{
        if ((status ?? '').trim().isNotEmpty) 'status': status!.trim(),
        if ((itemStatus ?? '').trim().isNotEmpty)
          'item_status': itemStatus!.trim(),
        if (farmId != null) 'farm_id': farmId.toString(),
        if (sectorId != null) 'sector_id': sectorId.toString(),
        if ((priority ?? '').trim().isNotEmpty) 'priority': priority!.trim(),
        if (requesterId != null) 'requester_id': requesterId.toString(),
        if ((search ?? '').trim().isNotEmpty) 'search': search!.trim(),
        if ((dateFrom ?? '').trim().isNotEmpty) 'date_from': dateFrom!.trim(),
        if ((dateTo ?? '').trim().isNotEmpty) 'date_to': dateTo!.trim(),
      },
    };

    final path = viewAll ? '/purchases/requests' : '/me/purchases';

    final env = await client.getJson<Map<String, dynamic>>(
      path: path,
      query: query,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );

    final data = env.data ?? const <String, dynamic>{};
    final itemsRaw = data['items'];
    final items = <PurchaseRequestSummary>[];
    if (itemsRaw is List) {
      for (final it in itemsRaw) {
        if (it is Map<String, dynamic>) {
          items.add(PurchaseRequestSummary(it));
        } else if (it is Map) {
          items.add(PurchaseRequestSummary(it.cast<String, dynamic>()));
        }
      }
    }

    return PaginatedResult(
      items: items,
      page: (data['page'] as num?)?.toInt() ?? page,
      pageSize: (data['page_size'] as num?)?.toInt() ?? pageSize,
      total: (data['total'] as num?)?.toInt() ?? items.length,
      pages: (data['pages'] as num?)?.toInt() ?? 1,
    );
  }

  Future<Map<String, dynamic>> createPurchase({
    required String idempotencyKey,
    required Map<String, dynamic> payload,
  }) async {
    final env = await client.postJson<Map<String, dynamic>>(
      path: '/purchases/requests',
      body: payload,
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return env.data ?? const <String, dynamic>{};
  }

  Future<PurchaseRequestDetail> getPurchaseDetail({
    required String requestId,
    bool viewAll = false,
  }) async {
    final path = viewAll
        ? '/purchases/requests/$requestId'
        : '/me/purchases/$requestId';
    final env = await client.getJson<Map<String, dynamic>>(
      path: path,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return PurchaseRequestDetail(env.data ?? const <String, dynamic>{});
  }

  Future<PurchaseRequestDetail> updatePurchase({
    required String requestId,
    required String idempotencyKey,
    required Map<String, dynamic> payload,
  }) async {
    final env = await client.putJson<Map<String, dynamic>>(
      path: '/purchases/requests/$requestId',
      body: payload,
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return PurchaseRequestDetail(env.data ?? const <String, dynamic>{});
  }

  Future<void> submitPurchase({
    required String requestId,
    required String idempotencyKey,
  }) async {
    await client.postJson<Map<String, dynamic>>(
      path: '/purchases/requests/$requestId/submit',
      body: const <String, dynamic>{},
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
  }

  Future<void> triagePurchaseItem({
    required String itemId,
    required String idempotencyKey,
    required String action, // 'accept', 'return', 'cancel', 'adjust_quantity'
    num? quantity,
    String? reason,
  }) async {
    final normalizedAction = action == 'adjust' ? 'adjust_quantity' : action;
    await client.postJson<Map<String, dynamic>>(
      path: '/purchases/items/$itemId/triage',
      body: <String, dynamic>{
        'action': normalizedAction,
        if (quantity != null) 'quantity': quantity,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      },
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
  }

  Future<Map<String, dynamic>> uploadPurchaseAttachment({
    required String target,
    required String targetId,
    required String idempotencyKey,
    required http.MultipartFile file,
  }) async {
    final env = await client.postMultipart<Map<String, dynamic>>(
      path: '/purchases/attachments/$target/$targetId',
      idempotencyKey: idempotencyKey,
      fields: [],
      files: [file],
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return env.data ?? const <String, dynamic>{};
  }

  Future<PurchaseDashboard> getPurchaseDashboard({
    String? dateFrom,
    String? dateTo,
  }) async {
    final query = <String, String>{};
    if (dateFrom != null) query['date_from'] = dateFrom;
    if (dateTo != null) query['date_to'] = dateTo;

    final env = await client.getJson<Map<String, dynamic>>(
      path: '/purchases/dashboard',
      query: query,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return PurchaseDashboard(env.data ?? const <String, dynamic>{});
  }

  List<dynamic> _extractArrayData(dynamic json) {
    if (json is List) return json;
    if (json is Map && json['items'] is List) {
      return json['items'] as List;
    }
    return const <dynamic>[];
  }

  Future<List<PurchaseNotification>> listPurchaseNotifications() async {
    final env = await client.getJson<List<dynamic>>(
      path: '/me/purchase-notifications',
      decodeData: _extractArrayData,
    );
    final items = <PurchaseNotification>[];
    for (final it in env.data ?? const <dynamic>[]) {
      if (it is Map<String, dynamic>) {
        items.add(PurchaseNotification.fromJson(it));
      } else if (it is Map) {
        items.add(PurchaseNotification.fromJson(it.cast<String, dynamic>()));
      }
    }
    return items;
  }

  Future<void> markPurchaseNotificationRead({
    required String notificationId,
    required String idempotencyKey,
  }) async {
    await client.patchJson<Map<String, dynamic>>(
      path: '/purchases/notifications/$notificationId',
      body: const <String, dynamic>{'read': true},
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
  }

  Future<Uint8List> downloadPurchaseAttachment({
    required String attachmentId,
    bool viewAll = false,
  }) async {
    final path = viewAll
        ? '/purchases/attachments/$attachmentId'
        : '/me/purchases/attachments/$attachmentId';
    final url = client.buildUri(path).toString();
    return client.getBinaryAbsoluteUrl(url);
  }

  Future<List<PurchaseProduct>> listProducts({
    bool includeInactive = false,
  }) async {
    final env = await client.getJson<List<dynamic>>(
      path: '/purchases/products',
      query: includeInactive ? const {'include_inactive': 'true'} : null,
      decodeData: _extractArrayData,
    );
    final items = <PurchaseProduct>[];
    for (final it in env.data ?? const <dynamic>[]) {
      if (it is Map<String, dynamic>) {
        items.add(PurchaseProduct.fromJson(it));
      } else if (it is Map) {
        items.add(PurchaseProduct.fromJson(it.cast<String, dynamic>()));
      }
    }
    return items;
  }

  Future<List<Supplier>> listSuppliers({
    bool includeInactive = false,
  }) async {
    final env = await client.getJson<List<dynamic>>(
      path: '/purchases/suppliers',
      query: includeInactive ? const {'include_inactive': 'true'} : null,
      decodeData: _extractArrayData,
    );
    final items = <Supplier>[];
    for (final it in env.data ?? const <dynamic>[]) {
      if (it is Map<String, dynamic>) {
        items.add(Supplier(it));
      } else if (it is Map) {
        items.add(Supplier(it.cast<String, dynamic>()));
      }
    }
    return items;
  }

  Future<MobileApiEnvelope<void>> createOrUpdateQuote({
    required int itemId,
    required int supplierId,
    required double unitPrice,
    int? deliveryDays,
    String? conditions,
    String? validUntil,
    required String idempotencyKey,
  }) async {
    final payload = <String, dynamic>{
      'supplier_id': supplierId,
      'unit_price': unitPrice,
    };
    if (deliveryDays != null) payload['delivery_days'] = deliveryDays;
    if (conditions != null) payload['conditions'] = conditions;
    if (validUntil != null) payload['valid_until'] = validUntil;

    return client.postJson<void>(
      path: '/purchases/items/$itemId/quotes',
      body: payload,
      idempotencyKey: idempotencyKey,
      decodeData: (_) {},
    );
  }

  Future<MobileApiEnvelope<void>> selectQuote({
    required int itemId,
    required int quoteId,
    required String idempotencyKey,
  }) async {
    return client.postJson<void>(
      path: '/purchases/items/$itemId/select-quote',
      body: {'quote_id': quoteId},
      idempotencyKey: idempotencyKey,
      decodeData: (_) {},
    );
  }

  Future<MobileApiEnvelope<void>> requestApproval({
    required int itemId,
    required String idempotencyKey,
  }) async {
    return client.postJson<void>(
      path: '/purchases/items/$itemId/request-approval',
      body: const {},
      idempotencyKey: idempotencyKey,
      decodeData: (_) {},
    );
  }

  /// `action`: `'approve' | 'reject' | 'request_information'`.
  /// `paymentMethod`: `'debit' | 'credit' | 'boleto' | 'pix' | 'other'`.
  Future<MobileApiEnvelope<void>> makeApprovalDecision({
    required int approvalId,
    required String action,
    String? reason,
    String? paymentMethod,
    String? paymentMethodOther,
    required String idempotencyKey,
  }) async {
    final normalizedAction =
        action == 'info_requested' ? 'request_information' : action;
    final body = <String, dynamic>{
      'action': normalizedAction,
    };
    if (reason != null && reason.isNotEmpty) body['reason'] = reason;
    if (paymentMethod != null && paymentMethod.isNotEmpty) {
      body['payment_method'] = paymentMethod;
    }
    if (paymentMethodOther != null && paymentMethodOther.isNotEmpty) {
      body['payment_method_other'] = paymentMethodOther;
    }

    return client.postJson<void>(
      path: '/purchases/approvals/$approvalId/decision',
      body: body,
      idempotencyKey: idempotencyKey,
      decodeData: (_) {},
    );
  }

  Future<MobileApiEnvelope<void>> registerPurchase({
    required int itemId,
    required int supplierId,
    required num quantity,
    required num unitPrice,
    required String purchasedOn,
    int? quoteId,
    String? orderNumber,
    String? invoiceNumber,
    bool isEmergency = false,
    String? emergencyReason,
    required String idempotencyKey,
  }) async {
    final body = <String, dynamic>{
      'supplier_id': supplierId,
      'quantity': quantity,
      'unit_price': unitPrice,
      'purchased_on': purchasedOn,
      'is_emergency': isEmergency,
      if (quoteId != null) 'quote_id': quoteId,
      if (orderNumber != null && orderNumber.isNotEmpty)
        'order_number': orderNumber,
      if (invoiceNumber != null && invoiceNumber.isNotEmpty)
        'invoice_number': invoiceNumber,
      if (emergencyReason != null && emergencyReason.isNotEmpty)
        'emergency_reason': emergencyReason,
    };

    return client.postJson<void>(
      path: '/purchases/items/$itemId/purchase',
      body: body,
      idempotencyKey: idempotencyKey,
      decodeData: (_) {},
    );
  }

  Future<MobileApiEnvelope<void>> registerReceipt({
    required int itemId,
    required double quantityReceived,
    String? notes,
    required String idempotencyKey,
  }) async {
    final body = <String, dynamic>{
      'quantity_received': quantityReceived,
    };
    if (notes != null && notes.isNotEmpty) {
      body['notes'] = notes;
    }

    return client.postJson<void>(
      path: '/purchases/items/$itemId/receipts',
      body: body,
      idempotencyKey: idempotencyKey,
      decodeData: (_) {},
    );
  }

  Future<List<PurchaseAccessProfile>> listPurchaseAccessProfiles() async {
    final env = await client.getJson<List<dynamic>>(
      path: '/purchases/access-profiles',
      decodeData: _extractArrayData,
    );
    return (env.data ?? const <dynamic>[])
        .whereType<Map>()
        .map((e) => PurchaseAccessProfile.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<List<PurchaseHistoryItem>> listPurchaseHistory({
    String? search,
    String? dateFrom,
    String? dateTo,
  }) async {
    final query = <String, String>{
      if ((search ?? '').trim().isNotEmpty) 'search': search!.trim(),
      if ((dateFrom ?? '').trim().isNotEmpty) 'date_from': dateFrom!.trim(),
      if ((dateTo ?? '').trim().isNotEmpty) 'date_to': dateTo!.trim(),
    };
    final env = await client.getJson<List<dynamic>>(
      path: '/purchases/history',
      query: query.isEmpty ? null : query,
      decodeData: _extractArrayData,
    );
    return (env.data ?? const <dynamic>[])
        .whereType<Map>()
        .map((e) => PurchaseHistoryItem(e.cast<String, dynamic>()))
        .toList();
  }

  Future<List<PurchaseNotification>> listScopedPurchaseNotifications({
    bool unreadOnly = false,
  }) async {
    final env = await client.getJson<List<dynamic>>(
      path: '/purchases/notifications',
      query: unreadOnly ? const {'unread_only': 'true'} : null,
      decodeData: _extractArrayData,
    );
    return (env.data ?? const <dynamic>[])
        .whereType<Map>()
        .map((e) => PurchaseNotification.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<PurchaseProduct> createProduct({
    required Map<String, dynamic> payload,
    required String idempotencyKey,
  }) async {
    final env = await client.postJson<Map<String, dynamic>>(
      path: '/purchases/products',
      body: payload,
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return PurchaseProduct.fromJson(env.data ?? const <String, dynamic>{});
  }

  Future<PurchaseProduct> updateProduct({
    required int productId,
    required Map<String, dynamic> payload,
    required String idempotencyKey,
  }) async {
    final env = await client.putJson<Map<String, dynamic>>(
      path: '/purchases/products/$productId',
      body: payload,
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return PurchaseProduct.fromJson(env.data ?? const <String, dynamic>{});
  }

  Future<Supplier> createSupplier({
    required Map<String, dynamic> payload,
    required String idempotencyKey,
  }) async {
    final env = await client.postJson<Map<String, dynamic>>(
      path: '/purchases/suppliers',
      body: payload,
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return Supplier(env.data ?? const <String, dynamic>{});
  }

  Future<Supplier> updateSupplier({
    required int supplierId,
    required Map<String, dynamic> payload,
    required String idempotencyKey,
  }) async {
    final env = await client.putJson<Map<String, dynamic>>(
      path: '/purchases/suppliers/$supplierId',
      body: payload,
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return Supplier(env.data ?? const <String, dynamic>{});
  }

  Future<List<PurchaseApprovalRule>> listApprovalRules() async {
    final env = await client.getJson<List<dynamic>>(
      path: '/purchases/approval-rules',
      decodeData: _extractArrayData,
    );
    return (env.data ?? const <dynamic>[])
        .whereType<Map>()
        .map((e) => PurchaseApprovalRule(e.cast<String, dynamic>()))
        .toList();
  }

  Future<PurchaseApprovalRule> createApprovalRule({
    required Map<String, dynamic> payload,
    required String idempotencyKey,
  }) async {
    final env = await client.postJson<Map<String, dynamic>>(
      path: '/purchases/approval-rules',
      body: payload,
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return PurchaseApprovalRule(env.data ?? const <String, dynamic>{});
  }

  Future<PurchaseApprovalRule> updateApprovalRule({
    required int ruleId,
    required Map<String, dynamic> payload,
    required String idempotencyKey,
  }) async {
    final env = await client.putJson<Map<String, dynamic>>(
      path: '/purchases/approval-rules/$ruleId',
      body: payload,
      idempotencyKey: idempotencyKey,
      decodeData: (json) =>
          (json is Map) ? json.cast<String, dynamic>() : <String, dynamic>{},
    );
    return PurchaseApprovalRule(env.data ?? const <String, dynamic>{});
  }
}
