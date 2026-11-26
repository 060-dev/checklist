import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import 'package:morro_do_peo/components/error_banner.dart';
import 'package:morro_do_peo/components/inline_audio_recorder.dart';
import 'package:morro_do_peo/components/media_preview.dart';
import 'package:morro_do_peo/components/media_source_sheet.dart';
import 'package:morro_do_peo/components/responsive_body.dart';
import 'package:morro_do_peo/components/sync_indicator.dart';
import 'package:morro_do_peo/models/checklist_question_models.dart';
import 'package:morro_do_peo/models/mobile_api_models.dart';
import 'package:morro_do_peo/models/queued_media_item.dart';
import 'package:morro_do_peo/services/local_cache_service.dart';
import 'package:morro_do_peo/services/mobile_api_client.dart';
import 'package:morro_do_peo/services/mobile_api_services.dart';
import 'package:morro_do_peo/services/offline_queue_service.dart';
import 'package:morro_do_peo/services/private_audio_player.dart';
import 'package:morro_do_peo/services/tts_service.dart';
import 'package:morro_do_peo/state/app_session.dart';
import 'package:morro_do_peo/theme.dart';
import 'package:morro_do_peo/utils/connectivity.dart';
import 'package:morro_do_peo/utils/file_staging.dart';

class ExecutionDetailPage extends StatefulWidget {
  final String executionId;
  const ExecutionDetailPage({super.key, required this.executionId});

  @override
  State<ExecutionDetailPage> createState() => _ExecutionDetailPageState();
}

class _ExecutionDetailPageState extends State<ExecutionDetailPage> {
  bool _loading = true;
  bool _mutating = false;
  String? _error;
  ExecutionDetail? _detail;
  bool _fromCache = false;
  DateTime? _deviceStartedAt;
  int _optionShuffleSeed = 1;
  int _draftRevision = 0;
  ChecklistCollaborationInfo? _collaboration;

  // Simple checklist state.
  bool? _simpleBoolean;
  final TextEditingController _notesController = TextEditingController();
  XFile? _simplePhoto;
  XFile? _simpleAudio;
  XFile? _simpleVideo;

  // Structured checklist state.
  final Map<String, ChecklistAnswerState> _answers = {};
  final Map<String, TextEditingController> _textControllers = {};
  final Set<String> _shownInterstitials = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    PrivateAudioPlayer.instance.stop();
    TtsService.instance.stop();
    _notesController.dispose();
    for (final c in _textControllers.values) {
      c.dispose();
    }
    _textControllers.clear();
    super.dispose();
  }

  TextEditingController _controllerFor(String key, [String initialText = '']) {
    return _textControllers.putIfAbsent(
      key,
      () => TextEditingController(text: initialText),
    );
  }

  void _resetTextControllers() {
    for (final c in _textControllers.values) {
      c.dispose();
    }
    _textControllers.clear();
  }

  PrivateAudioRef? _narrationRef(ExecutionDetail d) {
    final map = d.narrationAudio;
    if (map == null) return null;
    final sha = (map['sha256'] as String?) ?? '';
    final url = (map['url'] as String?) ?? '';
    if (sha.trim().isEmpty || url.trim().isEmpty) return null;
    return PrivateAudioRef(sha256: sha.trim(), url: url.trim());
  }

  Future<void> _playAudioRef(PrivateAudioRef ref) async {
    await TtsService.instance.stop();
    final session = context.read<AppSession>();
    final employeeId = session.selectedOperator?.id ?? '';
    if (!session.hasApiConfig || employeeId.isEmpty) {
      if (mounted) setState(() => _error = 'Sem acesso configurado.');
      return;
    }

    final client = session.createApiClient();
    try {
      final ok = await PrivateAudioPlayer.instance.play(
        client: client,
        origin: session.origin,
        ref: ref,
      );
      if (!ok && mounted) {
        setState(() => _error = 'Não foi possível reproduzir o áudio.');
      }
    } finally {
      client.dispose();
    }
  }

  Future<void> _playQuestionAudio(ChecklistQuestion q) async {
    await PrivateAudioPlayer.instance.stop();
    if (q.narrationAudio != null) {
      final session = context.read<AppSession>();
      final employeeId = session.selectedOperator?.id ?? '';
      if (!session.hasApiConfig || employeeId.isEmpty) {
        if (mounted) setState(() => _error = 'Sem acesso configurado.');
        return;
      }
      final client = session.createApiClient();
      try {
        final ok = await PrivateAudioPlayer.instance.play(
          client: client,
          origin: session.origin,
          ref: q.narrationAudio!,
        );
        if (!ok && mounted) {
          setState(() => _error = 'Não foi possível reproduzir o áudio.');
        }
      } finally {
        client.dispose();
      }
    } else {
      final speech = q.audioText.trim().isNotEmpty
          ? q.audioText
          : q.localizedText();
      await TtsService.instance.speak(speech);
    }
  }

  Future<void> _playNarration() async {
    final d = _detail;
    if (d == null) return;

    final ref = _narrationRef(d);
    if (ref == null) {
      final loc = (d.location ?? '').trim();
      final locText = loc.isEmpty ? '' : '. Local: $loc';
      await TtsService.instance.speak('${d.title}$locText');
      return;
    }

    await _playAudioRef(ref);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _detail = null;
    });

    final session = context.read<AppSession>();
    final employeeId = session.selectedOperator?.id ?? '';
    if (!session.hasApiConfig || employeeId.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'Sem configuração da API ou funcionário não selecionado.';
      });
      return;
    }

    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    try {
      final detail = await api.getExecutionDetail(
        employeeId: employeeId,
        executionId: widget.executionId,
      );
      unawaited(
        LocalCacheService.instance.saveExecutionDetail(
          employeeId,
          widget.executionId,
          detail.raw,
        ),
      );
      ChecklistDraft? draft;
      ChecklistCollaborationInfo? collab;
      if (detail.status != 'completed') {
        try {
          draft = await api.readExecutionDraft(
            employeeId: employeeId,
            executionId: widget.executionId,
          );
        } catch (_) {}
        try {
          collab = await api.getTaskCollaboration(taskId: widget.executionId);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _collaboration = collab;
        _fromCache = false;
        _bootstrapForm(detail, draft: draft);
        _loading = false;
      });
    } on MobileApiException catch (e) {
      await _fallBackToCache(employeeId, e.message);
    } catch (_) {
      await _fallBackToCache(employeeId, 'Falha ao carregar execução.');
    } finally {
      client.dispose();
    }
  }

  Future<void> _fallBackToCache(String employeeId, String errorMessage) async {
    final cached = await LocalCacheService.instance.getExecutionDetail(
      employeeId,
      widget.executionId,
    );
    if (!mounted) return;
    if (cached == null) {
      setState(() {
        _error = errorMessage;
        _fromCache = false;
        _loading = false;
      });
      return;
    }
    final (_, raw) = cached;
    final detail = ExecutionDetail(raw);
    setState(() {
      _detail = detail;
      _fromCache = true;
      _error = null;
      _bootstrapForm(detail);
      _loading = false;
    });
  }

  void _bootstrapForm(ExecutionDetail d, {ChecklistDraft? draft}) {
    _resetTextControllers();
    _shownInterstitials.clear();
    _optionShuffleSeed =
        int.tryParse(d.executionId) ?? DateTime.now().millisecondsSinceEpoch;
    _draftRevision = draft?.revision ?? 0;
    if (d.status != 'completed') {
      _deviceStartedAt ??= DateTime.now().toUtc();
    }

    final req = (d.raw['requirements'] is Map)
        ? (d.raw['requirements'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final requiresBoolean = req['boolean'] == true;

    _simplePhoto = null;
    _simpleAudio = null;
    _simpleVideo = null;
    _notesController.text = draft?.notes ?? (d.raw['notes'] as String?) ?? '';
    _answers.clear();

    if (d.isSimpleBoolean) {
      _simpleBoolean = draft?.booleanAnswer ?? (requiresBoolean ? true : null);
      return;
    }

    _simpleBoolean = null;
    final questions = _questionsFrom(d);
    final draftAnswers = draft?.answers ?? const <String, dynamic>{};
    for (final q in questions) {
      final rawDraftAns = draftAnswers[q.id];
      final draftMap = (rawDraftAns is Map)
          ? rawDraftAns.cast<String, dynamic>()
          : null;
      Object? initialAnswer = draftMap != null
          ? draftMap['answer']
          : q.defaultValue;
      final initialAddText = draftMap?['additional_text'] as String?;
      final initialLevel = draftMap?['level'];

      if (q.answerType == 'repeat' &&
          q.repeat != null &&
          initialAnswer == null &&
          q.repeat!.minItems > 0) {
        initialAnswer = List.generate(
          q.repeat!.minItems,
          (_) => <String, dynamic>{},
        );
      }
      _answers[q.id] = ChecklistAnswerState(
        questionId: q.id,
        answer: initialAnswer,
        additionalText: initialAddText,
        levelValue: initialLevel,
      );
      if (initialAnswer != null && (q.isTextType || q.isNumericType)) {
        _controllerFor(q.id, initialAnswer.toString());
      }
      if (initialAddText != null && initialAddText.isNotEmpty) {
        _controllerFor('${q.id}::additional', initialAddText);
      }
    }
  }

  Map<String, dynamic> _buildDraftAnswersMap(ExecutionDetail d) {
    final map = <String, dynamic>{};
    for (final q in _questionsFrom(d)) {
      final st = _answers[q.id];
      if (st == null) continue;
      if (ChecklistEngine.isValueEmpty(st.answer) &&
          (st.additionalText ?? '').trim().isEmpty &&
          st.levelValue == null) {
        continue;
      }
      map[q.id] = <String, dynamic>{
        'answer': st.answer,
        if ((st.additionalText ?? '').trim().isNotEmpty)
          'additional_text': st.additionalText!.trim(),
        if (st.levelValue != null) 'level': st.levelValue,
      };
    }
    return map;
  }

  Future<void> _saveDraft() async {
    final d = _detail;
    if (d == null || _mutating) return;
    final session = context.read<AppSession>();
    final employeeId = session.selectedOperator?.id ?? '';
    if (!session.hasApiConfig || employeeId.isEmpty) return;

    setState(() {
      _mutating = true;
      _error = null;
    });
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    try {
      final notes = _notesController.text.trim();
      final saved = await api.writeExecutionDraft(
        employeeId: employeeId,
        executionId: widget.executionId,
        revision: _draftRevision,
        answers: d.isSimpleBoolean ? null : _buildDraftAnswersMap(d),
        booleanAnswer: d.isSimpleBoolean ? _simpleBoolean : null,
        notes: notes.isEmpty ? null : notes,
        idempotencyKey: const Uuid().v4(),
      );
      if (!mounted) return;
      setState(() {
        _draftRevision = saved.revision;
        _mutating = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Rascunho salvo (rev. ${saved.revision}).')),
      );
    } on MobileApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 409) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Conflito de revisão no rascunho. Recarregando versão mais recente.',
            ),
          ),
        );
        setState(() => _mutating = false);
        await _load();
        return;
      }
      setState(() {
        _mutating = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _mutating = false;
        _error = 'Falha ao salvar rascunho.';
      });
    } finally {
      client.dispose();
    }
  }

  Future<void> _clearDraft() async {
    final d = _detail;
    if (d == null || _mutating) return;
    final session = context.read<AppSession>();
    final employeeId = session.selectedOperator?.id ?? '';
    if (!session.hasApiConfig || employeeId.isEmpty) return;

    setState(() {
      _mutating = true;
      _error = null;
    });
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    try {
      final cleared = await api.clearExecutionDraft(
        employeeId: employeeId,
        executionId: widget.executionId,
        revision: _draftRevision,
        idempotencyKey: const Uuid().v4(),
      );
      if (!mounted) return;
      setState(() {
        _bootstrapForm(d, draft: cleared);
        _mutating = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rascunho limpo.')),
      );
    } on MobileApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _mutating = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _mutating = false;
        _error = 'Falha ao limpar rascunho.';
      });
    } finally {
      client.dispose();
    }
  }

  Map<String, Object?> _answersById(List<ChecklistQuestion> questions) {
    final map = <String, Object?>{};
    for (final q in questions) {
      final ans = _answers[q.id]?.answer;
      if (q.answerType == 'calculated' && (q.formula ?? '').trim().isNotEmpty) {
        final computed = ChecklistEngine.evaluateFormula(q.formula!, map);
        if (computed != null) {
          map[q.id] = computed;
        }
      } else {
        map[q.id] = ans;
      }
    }
    return map;
  }

  Future<void> _complete() async {
    final d = _detail;
    if (d == null || _mutating) return;

    final payload = _buildCompletionPayload(d);
    if (payload == null) return;

    final evidence = await _buildEvidenceParts(d);
    if (evidence == null) return;

    setState(() {
      _mutating = true;
      _error = null;
    });

    final session = context.read<AppSession>();
    final employeeId = session.selectedOperator?.id ?? '';
    if (!session.hasApiConfig || employeeId.isEmpty) {
      setState(() {
        _mutating = false;
        _error = 'Sem configuração da API ou funcionário não selecionado.';
      });
      return;
    }

    var networkFailure = !Connectivity.instance.isOnline;
    if (!networkFailure) {
      final client = session.createApiClient();
      final api = MobileApiServices(client: client);
      try {
        final key = const Uuid().v4();
        if (evidence.hasAnyFiles) {
          await api.completeExecutionWithEvidence(
            employeeId: employeeId,
            executionId: widget.executionId,
            idempotencyKey: key,
            payload: payload,
            photo: evidence.photo,
            audio: evidence.audio,
            photos: evidence.photos,
            photoQuestionIds: evidence.photoQuestionIds,
            audios: evidence.audios,
            audioQuestionIds: evidence.audioQuestionIds,
            videos: evidence.videos,
            videoQuestionIds: evidence.videoQuestionIds,
            files: evidence.files,
            fileQuestionIds: evidence.fileQuestionIds,
            evidenceMetadataJson: evidence.evidenceMetadataJson,
          );
        } else {
          try {
            await api.completeExecutionWithEvidence(
              employeeId: employeeId,
              executionId: widget.executionId,
              idempotencyKey: key,
              payload: payload,
            );
          } on MobileApiException catch (e) {
            // Only fall back to JSON completion when no evidence files exist
            // and the backend didn't reject with a 422 validation error.
            if (e.statusCode == 422) rethrow;
            await api.completeExecutionJson(
              employeeId: employeeId,
              executionId: widget.executionId,
              idempotencyKey: key,
              payload: payload,
            );
          }
        }
      } on SocketException {
        networkFailure = true;
      } on TimeoutException {
        networkFailure = true;
      } on MobileApiException catch (e) {
        if (mounted) setState(() => _error = e.message);
      } catch (e) {
        if (mounted) setState(() => _error = 'Falha na operação.');
        debugPrint('Complete failed: $e');
      } finally {
        client.dispose();
      }
    }

    if (networkFailure) {
      await _enqueueCompletion(
        payload: payload,
        detail: d,
        employeeId: employeeId,
        employeeCode: session.employeeCode ?? '',
        evidenceMetadataJson: evidence.evidenceMetadataJson,
      );
      if (!mounted) return;
      setState(() => _mutating = false);
      context.pop(true);
      return;
    }

    if ((_error ?? '').trim().isEmpty) {
      await _load();
    }
    if (!mounted) return;
    setState(() => _mutating = false);
    if ((_error ?? '').trim().isEmpty &&
        (_detail?.status ?? '') == 'completed') {
      context.pop(true);
    }
  }

  Future<void> _enqueueCompletion({
    required Map<String, dynamic> payload,
    required ExecutionDetail detail,
    required String employeeId,
    required String employeeCode,
    String? evidenceMetadataJson,
  }) async {
    final mediaItems = await _buildQueuedMediaItems(detail);
    final basePath = '/employees/$employeeId/executions/${widget.executionId}';
    final queuedBody = Map<String, dynamic>.from(payload);
    if (mediaItems.isNotEmpty &&
        evidenceMetadataJson != null &&
        evidenceMetadataJson.trim().isNotEmpty) {
      queuedBody['__evidence_metadata__'] = evidenceMetadataJson.trim();
    }
    await OfflineQueueService.instance.enqueueApiMutation(
      method: 'POST',
      path: mediaItems.isEmpty
          ? '$basePath/complete'
          : '$basePath/complete-with-evidence',
      jsonBody: queuedBody,
      mediaItems: mediaItems,
      employeeId: employeeId,
      employeeCode: employeeCode,
    );
  }

  Future<List<QueuedMediaItem>> _buildQueuedMediaItems(
    ExecutionDetail d,
  ) async {
    final items = <QueuedMediaItem>[];
    if (d.isSimpleBoolean) {
      if (_simplePhoto != null) {
        items.add(
          QueuedMediaItem(
            stagedPath: await stageFileForQueue(_simplePhoto!.path),
            fieldName: 'photo',
          ),
        );
      }
      if (_simpleAudio != null) {
        items.add(
          QueuedMediaItem(
            stagedPath: await stageFileForQueue(_simpleAudio!.path),
            fieldName: 'audio',
          ),
        );
      }
      if (_simpleVideo != null) {
        items.add(
          QueuedMediaItem(
            stagedPath: await stageFileForQueue(_simpleVideo!.path),
            fieldName: 'videos',
            questionId: '',
          ),
        );
      }
      return items;
    }

    for (final q in _visibleQuestions(d)) {
      final st = _answers[q.id];
      if (st == null) continue;
      for (final f in st.photos) {
        items.add(
          QueuedMediaItem(
            stagedPath: await stageFileForQueue(f.path),
            fieldName: 'photos',
            questionId: q.id,
          ),
        );
      }
      for (final f in st.audios) {
        items.add(
          QueuedMediaItem(
            stagedPath: await stageFileForQueue(f.path),
            fieldName: 'audios',
            questionId: q.id,
          ),
        );
      }
      for (final f in st.videos) {
        items.add(
          QueuedMediaItem(
            stagedPath: await stageFileForQueue(f.path),
            fieldName: 'videos',
            questionId: q.id,
          ),
        );
      }
      for (final f in st.files) {
        items.add(
          QueuedMediaItem(
            stagedPath: await stageFileForQueue(f.path),
            fieldName: 'files',
            questionId: q.id,
          ),
        );
      }
    }
    return items;
  }

  Map<String, dynamic>? _buildCompletionPayload(ExecutionDetail d) {
    setState(() => _error = null);

    final req = (d.raw['requirements'] is Map)
        ? (d.raw['requirements'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final requiresBoolean = req['boolean'] == true;
    final notes = _notesController.text.trim();
    final completedAt = DateTime.now().toUtc().toIso8601String();
    final startedAt = (_deviceStartedAt ?? DateTime.now().toUtc())
        .toIso8601String();

    if (d.isSimpleBoolean) {
      if (requiresBoolean && _simpleBoolean == null) {
        setState(() => _error = 'Responda Sim/Não para concluir.');
        return null;
      }
      return {
        'device_started_at': startedAt,
        'device_completed_at': completedAt,
        'boolean_answer': _simpleBoolean,
        'answers': null,
        'notes': notes.isEmpty ? null : notes,
      };
    }

    final allQuestions = _questionsFrom(d);
    final byId = {for (final q in allQuestions) q.id: q};
    final answersMap = _answersById(allQuestions);
    final visible = ChecklistEngine.computeVisibleQuestions(
      allQuestions,
      answersMap,
    );

    final answersPayload = <String, dynamic>{};
    for (final q in visible) {
      if (q.answerType == 'info') continue;
      final st = _answers[q.id] ?? ChecklistAnswerState(questionId: q.id);

      if (q.answerType == 'calculated' && (q.formula ?? '').trim().isNotEmpty) {
        final computed = ChecklistEngine.evaluateFormula(
          q.formula!,
          answersMap,
        );
        if (computed != null) {
          answersPayload[q.id] = {
            'answer': computed,
            'additional_text': null,
          };
        }
        continue;
      }

      final validationErr = ChecklistEngine.validateAnswer(
        q,
        st,
        answersMap,
        questionsById: byId,
      );
      if (validationErr != null) {
        setState(() => _error = validationErr);
        return null;
      }

      if (q.isMediaAnswerType) {
        final hasMedia = st.photos.isNotEmpty ||
            st.audios.isNotEmpty ||
            st.videos.isNotEmpty ||
            st.files.isNotEmpty;
        if (!hasMedia && ChecklistEngine.isValueEmpty(st.answer)) continue;
        answersPayload[q.id] = {
          'answer': st.answer ?? 'attached',
          'additional_text': (st.additionalText ?? '').trim().isEmpty
              ? null
              : st.additionalText!.trim(),
        };
        continue;
      }

      if (ChecklistEngine.isValueEmpty(st.answer)) continue;

      final Object answerValue;
      if (q.isNumericType) {
        final parsed = num.parse(
          st.answer.toString().trim().replaceAll(',', '.'),
        );
        answerValue = (q.answerType == 'integer' || q.answerType == 'counter')
            ? parsed.toInt()
            : parsed;
      } else {
        answerValue = st.answer!;
      }

      final answerMap = <String, dynamic>{
        'answer': answerValue,
        'additional_text': (st.additionalText ?? '').trim().isEmpty
            ? null
            : st.additionalText!.trim(),
      };
      if (st.levelValue != null) answerMap['level'] = st.levelValue;
      answersPayload[q.id] = answerMap;
    }

    return {
      'device_started_at': startedAt,
      'device_completed_at': completedAt,
      'boolean_answer': null,
      'answers': answersPayload,
      'notes': notes.isEmpty ? null : notes,
    };
  }

  Future<_EvidenceParts?> _buildEvidenceParts(ExecutionDetail d) async {
    setState(() => _error = null);

    final req = (d.raw['requirements'] is Map)
        ? (d.raw['requirements'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final requiresPhoto = req['photo'] == true;
    final requiresAudio = req['audio'] == true;
    final requiresVideo = req['video'] == true;

    http.MultipartFile? photo;
    http.MultipartFile? audio;
    final photos = <http.MultipartFile>[];
    final photoQuestionIds = <String>[];
    final audios = <http.MultipartFile>[];
    final audioQuestionIds = <String>[];
    final videos = <http.MultipartFile>[];
    final videoQuestionIds = <String>[];
    final files = <http.MultipartFile>[];
    final fileQuestionIds = <String>[];
    final metadataList = <Map<String, dynamic>>[];

    try {
      if (d.isSimpleBoolean) {
        if (requiresPhoto && _simplePhoto == null) {
          setState(() => _error = 'Envie a foto para concluir.');
          return null;
        }
        if (requiresAudio && _simpleAudio == null) {
          setState(() => _error = 'Envie o áudio para concluir.');
          return null;
        }
        if (requiresVideo && _simpleVideo == null) {
          setState(() => _error = 'Envie o vídeo para concluir.');
          return null;
        }

        if (_simplePhoto != null) {
          photo = await _multipartFromXFile('photo', _simplePhoto!);
          if (photo == null) {
            setState(() => _error = 'Falha ao ler a foto selecionada.');
            return null;
          }
          metadataList.add({
            'kind': 'photo',
            'filename': _simplePhoto!.name,
            ...EvidenceCaptureMetadata(
              capturedAt: DateTime.now().toUtc(),
            ).toJson(),
          });
        }
        if (_simpleAudio != null) {
          audio = await _multipartFromXFile('audio', _simpleAudio!);
          if (audio == null) {
            setState(() => _error = 'Falha ao ler o áudio selecionado.');
            return null;
          }
          metadataList.add({
            'kind': 'audio',
            'filename': _simpleAudio!.name,
            ...EvidenceCaptureMetadata(
              capturedAt: DateTime.now().toUtc(),
            ).toJson(),
          });
        }
        if (_simpleVideo != null) {
          final mp = await _multipartFromXFile('videos', _simpleVideo!);
          if (mp == null) {
            setState(() => _error = 'Falha ao ler o vídeo selecionado.');
            return null;
          }
          videos.add(mp);
          videoQuestionIds.add('');
          metadataList.add({
            'kind': 'video',
            'filename': _simpleVideo!.name,
            ...EvidenceCaptureMetadata(
              capturedAt: DateTime.now().toUtc(),
            ).toJson(),
          });
        }

        return _EvidenceParts(
          photo: photo,
          audio: audio,
          photos: photos,
          photoQuestionIds: photoQuestionIds,
          audios: audios,
          audioQuestionIds: audioQuestionIds,
          videos: videos,
          videoQuestionIds: videoQuestionIds,
          files: files,
          fileQuestionIds: fileQuestionIds,
          evidenceMetadataJson:
              metadataList.isEmpty ? null : jsonEncode(metadataList),
        );
      }

      for (final q in _visibleQuestions(d)) {
        final st = _answers[q.id];
        if (st == null) continue;

        for (final f in st.photos) {
          final mp = await _multipartFromXFile('photos', f);
          if (mp == null) {
            setState(() => _error = 'Falha ao ler a foto selecionada.');
            return null;
          }
          photos.add(mp);
          photoQuestionIds.add(q.id);
          final meta = st.captureMetadataByPath[f.path] ??
              EvidenceCaptureMetadata(capturedAt: DateTime.now().toUtc());
          metadataList.add({
            'question_id': q.id,
            'kind': 'photo',
            'filename': f.name,
            ...meta.toJson(),
          });
        }

        for (final f in st.audios) {
          final mp = await _multipartFromXFile('audios', f);
          if (mp == null) {
            setState(() => _error = 'Falha ao ler o áudio selecionado.');
            return null;
          }
          audios.add(mp);
          audioQuestionIds.add(q.id);
          final meta = st.captureMetadataByPath[f.path] ??
              EvidenceCaptureMetadata(capturedAt: DateTime.now().toUtc());
          metadataList.add({
            'question_id': q.id,
            'kind': 'audio',
            'filename': f.name,
            ...meta.toJson(),
          });
        }

        for (final f in st.videos) {
          final mp = await _multipartFromXFile('videos', f);
          if (mp == null) {
            setState(() => _error = 'Falha ao ler o vídeo selecionado.');
            return null;
          }
          videos.add(mp);
          videoQuestionIds.add(q.id);
          final meta = st.captureMetadataByPath[f.path] ??
              EvidenceCaptureMetadata(capturedAt: DateTime.now().toUtc());
          metadataList.add({
            'question_id': q.id,
            'kind': 'video',
            'filename': f.name,
            ...meta.toJson(),
          });
        }

        for (final f in st.files) {
          final mp = await _multipartFromXFile('files', f);
          if (mp == null) {
            setState(() => _error = 'Falha ao ler o arquivo selecionado.');
            return null;
          }
          files.add(mp);
          fileQuestionIds.add(q.id);
          final meta = st.captureMetadataByPath[f.path] ??
              EvidenceCaptureMetadata(capturedAt: DateTime.now().toUtc());
          metadataList.add({
            'question_id': q.id,
            'kind': 'file',
            'filename': f.name,
            ...meta.toJson(),
          });
        }
      }
    } catch (e) {
      debugPrint('Failed to build evidence parts: $e');
      setState(() => _error = 'Falha ao preparar arquivos.');
      return null;
    }

    return _EvidenceParts(
      photo: photo,
      audio: audio,
      photos: photos,
      photoQuestionIds: photoQuestionIds,
      audios: audios,
      audioQuestionIds: audioQuestionIds,
      videos: videos,
      videoQuestionIds: videoQuestionIds,
      files: files,
      fileQuestionIds: fileQuestionIds,
      evidenceMetadataJson:
          metadataList.isEmpty ? null : jsonEncode(metadataList),
    );
  }

  Future<http.MultipartFile?> _multipartFromXFile(
    String fieldName,
    XFile file,
  ) async {
    try {
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        debugPrint('Selected file has zero length: ${file.name}');
        return null;
      }
      return http.MultipartFile.fromBytes(
        fieldName,
        bytes,
        filename: file.name,
      );
    } catch (e) {
      debugPrint('Failed to build multipart file ($fieldName): $e');
      return null;
    }
  }

  Future<void> _showReferenceAsset(String assetId) async {
    final session = context.read<AppSession>();
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final bytes = await api.downloadReferenceAsset(
        assetId: assetId,
        taskId: widget.executionId,
      );
      if (!mounted) return;
      Navigator.pop(context);
      await showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppBar(
                automaticallyImplyLeading: false,
                title: const Text('Imagem de referência'),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              InteractiveViewer(
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Pré-visualização indisponível para este arquivo.'),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao abrir referência: $e')),
      );
    } finally {
      client.dispose();
    }
  }

  Future<void> _maybeShowInterstitial(
    ChecklistQuestion q,
    Object? answer,
  ) async {
    final inter = q.interstitial;
    if (inter == null || answer == null) return;
    if (answer.toString() != inter.whenAnswer) return;
    final key = '${q.id}::${inter.id ?? inter.whenAnswer}';
    if (_shownInterstitials.contains(key)) return;
    _shownInterstitials.add(key);

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Atenção'),
        content: Text(inter.message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(inter.buttonLabel),
          ),
        ],
      ),
    );
  }

  Future<void> _openBarcodeScanner(ChecklistQuestion q) async {
    final scanned = await showDialog<String>(
      context: context,
      builder: (context) {
        var handled = false;
        return Dialog(
          insetPadding: const EdgeInsets.all(16),
          child: SizedBox(
            height: 360,
            child: Column(
              children: [
                AppBar(
                  automaticallyImplyLeading: false,
                  title: const Text('Ler código'),
                  actions: [
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                Expanded(
                  child: MobileScanner(
                    onDetect: (capture) {
                      if (handled) return;
                      final val = capture.barcodes.isEmpty
                          ? null
                          : capture.barcodes.first.rawValue;
                      if (val != null && val.trim().isNotEmpty) {
                        handled = true;
                        Navigator.pop(context, val.trim());
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || scanned == null) return;
    _controllerFor(q.id).text = scanned;
    final prev = _answers[q.id] ?? ChecklistAnswerState(questionId: q.id);
    setState(() {
      _answers[q.id] = prev.copyWith(answer: scanned);
    });
  }

  Future<void> _openSignaturePad(ChecklistQuestion q) async {
    final points = <List<Offset>>[];
    final savedBytes = await showDialog<List<int>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Assinatura'),
              content: SizedBox(
                width: 300,
                height: 200,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: AppColors.brandBorder),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: GestureDetector(
                    onPanStart: (d) => setDialogState(() {
                      points.add([d.localPosition]);
                    }),
                    onPanUpdate: (d) => setDialogState(() {
                      if (points.isNotEmpty) {
                        points.last.add(d.localPosition);
                      }
                    }),
                    child: CustomPaint(
                      painter: _SignaturePainter(points),
                      size: const Size(300, 200),
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => setDialogState(() => points.clear()),
                  child: const Text('Limpar'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () async {
                    if (points.isEmpty) return;
                    final recorder = ui.PictureRecorder();
                    final canvas = Canvas(recorder);
                    canvas.drawRect(
                      const Rect.fromLTWH(0, 0, 300, 200),
                      Paint()..color = Colors.white,
                    );
                    _SignaturePainter(points).paint(
                      canvas,
                      const Size(300, 200),
                    );
                    final picture = recorder.endRecording();
                    final img = await picture.toImage(300, 200);
                    final byteData = await img.toByteData(
                      format: ui.ImageByteFormat.png,
                    );
                    if (!context.mounted) return;
                    Navigator.pop(
                      context,
                      byteData?.buffer.asUint8List().toList(),
                    );
                  },
                  child: const Text('Confirmar'),
                ),
              ],
            );
          },
        );
      },
    );

    if (savedBytes == null || savedBytes.isEmpty) return;
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/sig_${q.id}_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(savedBytes);
    final xfile = XFile(file.path, name: 'assinatura_${q.id}.png');
    if (!mounted) return;
    final prev = _answers[q.id] ?? ChecklistAnswerState(questionId: q.id);
    final metaMap = Map<String, EvidenceCaptureMetadata>.from(
      prev.captureMetadataByPath,
    );
    metaMap[xfile.path] = EvidenceCaptureMetadata(
      capturedAt: DateTime.now().toUtc(),
    );
    setState(() {
      _answers[q.id] = prev.copyWith(
        answer: 'signed',
        photos: [xfile],
        captureMetadataByPath: metaMap,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = context.watch<AppSession>();
    final d = _detail;
    final status = d?.status ?? '';
    final canComplete =
        status == 'in_progress' || status == 'pending' || status == 'overdue';

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, size: 28),
          onPressed: () => context.pop(),
        ),
        title: Text(d == null ? 'Checklist' : d.title),
        actions: [
          if (d != null && d.status != 'completed' && _draftRevision > 0)
            IconButton(
              onPressed: _mutating ? null : _clearDraft,
              icon: Icon(
                Icons.delete_sweep_outlined,
                color: theme.colorScheme.error,
              ),
              tooltip: 'Limpar rascunho',
            ),
          if (d != null && _narrationRef(d) != null)
            IconButton(
              onPressed: _playNarration,
              icon: Icon(
                Icons.volume_up_rounded,
                color: theme.colorScheme.primary,
              ),
              tooltip: 'Ouvir checklist',
            ),
          IconButton(
            onPressed: _load,
            icon: Icon(Icons.refresh, color: theme.colorScheme.primary),
          ),
        ],
      ),
      bottomNavigationBar: (d == null || d.status == 'completed')
          ? null
          : SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: (!canComplete || _mutating) ? null : _saveDraft,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Rascunho'),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: (!canComplete || _mutating)
                            ? null
                            : _complete,
                        icon: Icon(
                          Icons.check,
                          color: theme.colorScheme.onPrimary,
                        ),
                        label: Text(
                          'Concluir',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w900,
                            color: theme.colorScheme.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      body: SafeArea(
        child: ResponsiveBody(
          maxWidth: 860,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if ((_error ?? '').trim().isNotEmpty) ...[
                      ErrorBanner(message: _error!, onRetry: _load),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (_fromCache) ...[
                      const OfflineIndicator(pendingCount: 0),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (_collaboration != null &&
                        (_collaboration!.contributors.isNotEmpty ||
                            _collaboration!.draftEvidence.isNotEmpty)) ...[
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: AppColors.infoLight,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.group_outlined,
                              size: 18,
                              color: AppColors.info,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Colaboração ativa · ${_collaboration!.contributors.length} participante(s) · rev. $_draftRevision',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: AppColors.info,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (d != null) ...[
                      if ((d.location ?? '').trim().isNotEmpty ||
                          (d.shiftLabel ?? '').trim().isNotEmpty ||
                          d.isFloating)
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.06,
                            ),
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                            border: Border.all(
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.18,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.place,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  [
                                    if ((d.location ?? '').trim().isNotEmpty)
                                      d.location!.trim(),
                                    if ((d.shiftLabel ?? '').trim().isNotEmpty)
                                      d.shiftLabel!.trim(),
                                    if (d.isFloating) 'Checklist avulso',
                                  ].join(' · '),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    Expanded(
                      child: d == null
                          ? const SizedBox.shrink()
                          : (d.status == 'completed'
                                ? _CompletedExecutionView(
                                    detail: d,
                                    questions: _questionsFrom(d),
                                    origin: session.origin,
                                    authHeaders: session.mediaAuthHeaders,
                                    onPlayAudio: _playAudioRef,
                                  )
                                : _ExecutionForm(
                                    detail: d,
                                    questions: _questionsFrom(d),
                                    optionShuffleSeed: _optionShuffleSeed,
                                    notesController: _notesController,
                                    controllerFor: _controllerFor,
                                    onSpeakQuestion: _playQuestionAudio,
                                    simpleBoolean: _simpleBoolean,
                                    onSimpleBooleanChanged: (v) =>
                                        setState(() => _simpleBoolean = v),
                                    simplePhoto: _simplePhoto,
                                    onPickSimplePhoto: _mutating
                                        ? null
                                        : () async {
                                            final file = await _pickImage();
                                            if (file == null) return;
                                            setState(() => _simplePhoto = file);
                                          },
                                    simpleAudio: _simpleAudio,
                                    onSimpleAudioChanged: _mutating
                                        ? null
                                        : (file) => setState(
                                            () => _simpleAudio = file,
                                          ),
                                    simpleVideo: _simpleVideo,
                                    onPickSimpleVideo: _mutating
                                        ? null
                                        : () async {
                                            final file = await _pickVideo();
                                            if (file == null) return;
                                            setState(() => _simpleVideo = file);
                                          },
                                    answers: _answers,
                                    onAddQuestionPhoto: _mutating
                                        ? null
                                        : (q) => _addQuestionMedia(q, 'photo'),
                                    onAddQuestionAudio: _mutating
                                        ? null
                                        : (q, file) =>
                                            _setQuestionRecordedAudio(q, file),
                                    onAddQuestionVideo: _mutating
                                        ? null
                                        : (q) => _addQuestionMedia(q, 'video'),
                                    onAddQuestionFile: _mutating
                                        ? null
                                        : (q) => _addQuestionMedia(q, 'file'),
                                    onRemoveMedia: _mutating
                                        ? null
                                        : _removeQuestionMedia,
                                    onOpenReference: _showReferenceAsset,
                                    onScanBarcode: _openBarcodeScanner,
                                    onOpenSignature: _openSignaturePad,
                                    onAnswerChanged: (q, next) {
                                      setState(() => _answers[q.id] = next);
                                      unawaited(
                                        _maybeShowInterstitial(q, next.answer),
                                      );
                                    },
                                  )),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Future<void> _addQuestionMedia(ChecklistQuestion q, String kind) async {
    XFile? picked;
    if (kind == 'photo') {
      picked = await _pickImage();
    } else if (kind == 'video') {
      picked = await _pickVideo();
    } else {
      picked = await _pickImage();
    }
    if (picked == null || !mounted) return;

    final prev = _answers[q.id] ?? ChecklistAnswerState(questionId: q.id);
    final reqObj = q.evidenceRequestFor(kind);
    final maxCount = q.isMediaAnswerType
        ? q.maxFiles
        : (reqObj?.maxCount ?? 5);

    final metaMap = Map<String, EvidenceCaptureMetadata>.from(
      prev.captureMetadataByPath,
    );
    metaMap[picked.path] = EvidenceCaptureMetadata(
      capturedAt: DateTime.now().toUtc(),
    );

    if (kind == 'photo') {
      final list = List<XFile>.from(prev.photos);
      if (list.length >= maxCount) list.removeAt(0);
      list.add(picked);
      setState(() {
        _answers[q.id] = prev.copyWith(
          photos: list,
          answer: q.isMediaAnswerType ? 'attached' : prev.answer,
          captureMetadataByPath: metaMap,
        );
      });
    } else if (kind == 'video') {
      final list = List<XFile>.from(prev.videos);
      if (list.length >= maxCount) list.removeAt(0);
      list.add(picked);
      setState(() {
        _answers[q.id] = prev.copyWith(
          videos: list,
          answer: q.isMediaAnswerType ? 'attached' : prev.answer,
          captureMetadataByPath: metaMap,
        );
      });
      unawaited(_prepareVideoInBackground(q.id, picked));
    } else {
      final list = List<XFile>.from(prev.files);
      if (list.length >= maxCount) list.removeAt(0);
      list.add(picked);
      setState(() {
        _answers[q.id] = prev.copyWith(
          files: list,
          answer: q.isMediaAnswerType ? 'attached' : prev.answer,
          captureMetadataByPath: metaMap,
        );
      });
    }
  }

  Future<void> _prepareVideoInBackground(String questionId, XFile file) async {
    final session = context.read<AppSession>();
    if (!Connectivity.instance.isOnline || !mounted) return;
    final multipart = await _multipartFromXFile('file', file);
    if (multipart == null || !mounted) return;
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    try {
      var prep = await api.prepareChecklistVideo(
        file: multipart,
        idempotencyKey: const Uuid().v4(),
      );
      for (var i = 0; i < 5 && !prep.isReady && !prep.isFailed; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 750));
        if (!mounted) return;
        prep = await api.getVideoPreparation(preparationId: prep.id);
      }
      if (!mounted) return;
      final current = _answers[questionId];
      if (current == null || !current.videos.any((v) => v.path == file.path)) {
        return;
      }
      final existingMeta =
          current.captureMetadataByPath[file.path] ??
          EvidenceCaptureMetadata(capturedAt: DateTime.now().toUtc());
      final nextMeta = Map<String, EvidenceCaptureMetadata>.from(
        current.captureMetadataByPath,
      );
      nextMeta[file.path] = EvidenceCaptureMetadata(
        capturedAt: existingMeta.capturedAt,
        locationCapturedAt: existingMeta.locationCapturedAt,
        latitude: existingMeta.latitude,
        longitude: existingMeta.longitude,
        accuracy: existingMeta.accuracy,
        annotated: existingMeta.annotated,
        compressed: prep.isReady,
        preparationId: prep.id.isNotEmpty ? prep.id : existingMeta.preparationId,
        originalSha256: prep.originalSha256 ?? existingMeta.originalSha256,
        preparedSha256: prep.preparedSha256 ?? existingMeta.preparedSha256,
      );
      setState(() {
        _answers[questionId] = current.copyWith(captureMetadataByPath: nextMeta);
      });
    } catch (e) {
      debugPrint('Best-effort video preparation skipped: $e');
    } finally {
      client.dispose();
    }
  }

  void _setQuestionRecordedAudio(ChecklistQuestion q, XFile? file) {
    final prev = _answers[q.id] ?? ChecklistAnswerState(questionId: q.id);
    if (file == null) {
      setState(() {
        _answers[q.id] = prev.copyWith(
          audios: const [],
          answer: q.isMediaAnswerType ? null : prev.answer,
        );
      });
      return;
    }
    final reqObj = q.evidenceRequestFor('audio');
    final maxCount = q.isMediaAnswerType
        ? q.maxFiles
        : (reqObj?.maxCount ?? 5);
    final list = List<XFile>.from(prev.audios);
    if (list.length >= maxCount) list.removeAt(0);
    list.add(file);
    final metaMap = Map<String, EvidenceCaptureMetadata>.from(
      prev.captureMetadataByPath,
    );
    metaMap[file.path] = EvidenceCaptureMetadata(
      capturedAt: DateTime.now().toUtc(),
    );
    setState(() {
      _answers[q.id] = prev.copyWith(
        audios: list,
        answer: q.isMediaAnswerType ? 'attached' : prev.answer,
        captureMetadataByPath: metaMap,
      );
    });
  }

  void _removeQuestionMedia(ChecklistQuestion q, String kind, int index) {
    final prev = _answers[q.id];
    if (prev == null) return;
    if (kind == 'photo') {
      final list = List<XFile>.from(prev.photos)..removeAt(index);
      setState(() {
        _answers[q.id] = prev.copyWith(
          photos: list,
          answer: (q.isMediaAnswerType && list.isEmpty) ? null : prev.answer,
        );
      });
    } else if (kind == 'audio') {
      final list = List<XFile>.from(prev.audios)..removeAt(index);
      setState(() {
        _answers[q.id] = prev.copyWith(
          audios: list,
          answer: (q.isMediaAnswerType && list.isEmpty) ? null : prev.answer,
        );
      });
    } else if (kind == 'video') {
      final list = List<XFile>.from(prev.videos)..removeAt(index);
      setState(() {
        _answers[q.id] = prev.copyWith(
          videos: list,
          answer: (q.isMediaAnswerType && list.isEmpty) ? null : prev.answer,
        );
      });
    } else {
      final list = List<XFile>.from(prev.files)..removeAt(index);
      setState(() {
        _answers[q.id] = prev.copyWith(
          files: list,
          answer: (q.isMediaAnswerType && list.isEmpty) ? null : prev.answer,
        );
      });
    }
  }

  Future<XFile?> _pickImage() async {
    final source = await showMediaSourceSheet(context, title: 'Enviar Foto');
    if (source == null) return null;
    try {
      return await ImagePicker().pickImage(source: source);
    } catch (e) {
      debugPrint('Pick image failed: $e');
      return null;
    }
  }

  Future<XFile?> _pickVideo() async {
    final source = await showMediaSourceSheet(
      context,
      title: 'Enviar Vídeo',
      isVideo: true,
    );
    if (source == null) return null;
    try {
      return await ImagePicker().pickVideo(source: source);
    } catch (e) {
      debugPrint('Pick video failed: $e');
      return null;
    }
  }

  List<ChecklistQuestion> _questionsFrom(ExecutionDetail d) {
    final raw = d.raw['questions'];
    if (raw is! List) return const [];
    final out = <ChecklistQuestion>[];
    for (final it in raw) {
      if (it is Map<String, dynamic>) {
        out.add(ChecklistQuestion.fromJson(it));
      } else if (it is Map) {
        out.add(ChecklistQuestion.fromJson(it.cast<String, dynamic>()));
      }
    }
    return out;
  }

  List<ChecklistQuestion> _visibleQuestions(ExecutionDetail d) {
    final all = _questionsFrom(d);
    return ChecklistEngine.computeVisibleQuestions(all, _answersById(all));
  }
}

class _SignaturePainter extends CustomPainter {
  final List<List<Offset>> strokes;
  const _SignaturePainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      for (var i = 0; i < stroke.length - 1; i++) {
        canvas.drawLine(stroke[i], stroke[i + 1], paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}

@immutable
class _EvidenceParts {
  final http.MultipartFile? photo;
  final http.MultipartFile? audio;
  final List<http.MultipartFile> photos;
  final List<String> photoQuestionIds;
  final List<http.MultipartFile> audios;
  final List<String> audioQuestionIds;
  final List<http.MultipartFile> videos;
  final List<String> videoQuestionIds;
  final List<http.MultipartFile> files;
  final List<String> fileQuestionIds;
  final String? evidenceMetadataJson;

  const _EvidenceParts({
    required this.photo,
    required this.audio,
    required this.photos,
    required this.photoQuestionIds,
    required this.audios,
    required this.audioQuestionIds,
    required this.videos,
    required this.videoQuestionIds,
    required this.files,
    required this.fileQuestionIds,
    this.evidenceMetadataJson,
  });

  bool get hasAnyFiles =>
      photo != null ||
      audio != null ||
      photos.isNotEmpty ||
      audios.isNotEmpty ||
      videos.isNotEmpty ||
      files.isNotEmpty;
}

class _ExecutionForm extends StatelessWidget {
  final ExecutionDetail detail;
  final List<ChecklistQuestion> questions;
  final int optionShuffleSeed;
  final TextEditingController notesController;
  final TextEditingController Function(String key, [String initial])
      controllerFor;

  final bool? simpleBoolean;
  final ValueChanged<bool?> onSimpleBooleanChanged;
  final XFile? simplePhoto;
  final VoidCallback? onPickSimplePhoto;
  final XFile? simpleAudio;
  final ValueChanged<XFile?>? onSimpleAudioChanged;
  final XFile? simpleVideo;
  final VoidCallback? onPickSimpleVideo;

  final Map<String, ChecklistAnswerState> answers;
  final void Function(ChecklistQuestion q, ChecklistAnswerState next)
      onAnswerChanged;
  final void Function(ChecklistQuestion q)? onAddQuestionPhoto;
  final void Function(ChecklistQuestion q, XFile? file)? onAddQuestionAudio;
  final void Function(ChecklistQuestion q)? onAddQuestionVideo;
  final void Function(ChecklistQuestion q)? onAddQuestionFile;
  final void Function(ChecklistQuestion q, String kind, int index)?
      onRemoveMedia;
  final void Function(String assetId) onOpenReference;
  final void Function(ChecklistQuestion q) onScanBarcode;
  final void Function(ChecklistQuestion q) onOpenSignature;
  final void Function(ChecklistQuestion q) onSpeakQuestion;

  const _ExecutionForm({
    required this.detail,
    required this.questions,
    required this.optionShuffleSeed,
    required this.notesController,
    required this.controllerFor,
    required this.onSpeakQuestion,
    required this.simpleBoolean,
    required this.onSimpleBooleanChanged,
    required this.simplePhoto,
    required this.onPickSimplePhoto,
    required this.simpleAudio,
    required this.onSimpleAudioChanged,
    required this.simpleVideo,
    required this.onPickSimpleVideo,
    required this.answers,
    required this.onAnswerChanged,
    required this.onAddQuestionPhoto,
    required this.onAddQuestionAudio,
    required this.onAddQuestionVideo,
    required this.onAddQuestionFile,
    required this.onRemoveMedia,
    required this.onOpenReference,
    required this.onScanBarcode,
    required this.onOpenSignature,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final req = (detail.raw['requirements'] is Map)
        ? (detail.raw['requirements'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final requiresPhoto = req['photo'] == true;
    final requiresAudio = req['audio'] == true;
    final requiresVideo = req['video'] == true;

    String friendlyFileLabel(
      XFile? f, {
      required String empty,
      required String prefix,
    }) {
      if (f == null) return empty;
      final name = f.name.trim();
      final shown = name.isEmpty
          ? 'selecionado'
          : (name.length > 26 ? '${name.substring(0, 23)}…' : name);
      return '$prefix: $shown';
    }

    if (detail.isSimpleBoolean) {
      return ListView(
        children: [
          Text(
            'Checklist simples',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _YesNoSelector(
            value: simpleBoolean,
            onChanged: onSimpleBooleanChanged,
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: notesController,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Observações (opcional)',
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (requiresPhoto || requiresAudio || requiresVideo) ...[
            Text(
              'Evidências',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (requiresPhoto)
            OutlinedButton.icon(
              onPressed: onPickSimplePhoto,
              icon: Icon(Icons.photo, color: theme.colorScheme.primary),
              label: Text(
                friendlyFileLabel(
                  simplePhoto,
                  empty: 'Selecionar foto (obrigatório)',
                  prefix: 'Foto',
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (requiresAudio) ...[
            const SizedBox(height: AppSpacing.sm),
            InlineAudioRecorder(
              value: simpleAudio,
              onChanged: onSimpleAudioChanged ?? (_) {},
              idleLabel: 'Gravar áudio (obrigatório)',
            ),
          ],
          if (requiresVideo) ...[
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: onPickSimpleVideo,
              icon: Icon(Icons.videocam, color: theme.colorScheme.primary),
              label: Text(
                friendlyFileLabel(
                  simpleVideo,
                  empty: 'Selecionar vídeo (obrigatório)',
                  prefix: 'Vídeo',
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ],
      );
    }

    final answersMap = <String, Object?>{};
    for (final q in questions) {
      if (q.answerType == 'calculated' && (q.formula ?? '').trim().isNotEmpty) {
        final computed = ChecklistEngine.evaluateFormula(
          q.formula!,
          answersMap,
        );
        if (computed != null) answersMap[q.id] = computed;
      } else {
        answersMap[q.id] = answers[q.id]?.answer;
      }
    }
    final visible = ChecklistEngine.computeVisibleQuestions(
      questions,
      answersMap,
    );

    return ListView(
      children: [
        Text(
          'Checklist estruturado',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        for (final q in visible) ...[
          _QuestionCard(
            question: q,
            state: answers[q.id] ?? ChecklistAnswerState(questionId: q.id),
            allAnswers: answersMap,
            optionShuffleSeed: optionShuffleSeed + q.id.hashCode,
            controllerFor: controllerFor,
            onChanged: (next) => onAnswerChanged(q, next),
            onPlayNarration: () => onSpeakQuestion(q),
            onAddPhoto:
                onAddQuestionPhoto == null ? null : () => onAddQuestionPhoto!(q),
            onAudioChanged: onAddQuestionAudio == null
                ? null
                : (file) => onAddQuestionAudio!(q, file),
            onAddVideo:
                onAddQuestionVideo == null ? null : () => onAddQuestionVideo!(q),
            onAddFile:
                onAddQuestionFile == null ? null : () => onAddQuestionFile!(q),
            onRemoveMedia: onRemoveMedia == null
                ? null
                : (kind, idx) => onRemoveMedia!(q, kind, idx),
            onOpenReference: q.referenceAssetId != null
                ? () => onOpenReference(q.referenceAssetId!)
                : null,
            onScanBarcode: () => onScanBarcode(q),
            onOpenSignature: () => onOpenSignature(q),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        TextField(
          controller: notesController,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Observações gerais (opcional)',
          ),
        ),
      ],
    );
  }
}

class _YesNoSelector extends StatelessWidget {
  final bool? value;
  final ValueChanged<bool?> onChanged;
  const _YesNoSelector({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final yesSelected = value == true;
    final noSelected = value == false;

    Widget pill(
      String label,
      bool selected,
      VoidCallback onTap, {
      required Color color,
    }) {
      return Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: selected ? color : Colors.transparent,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: selected
                    ? color
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
                width: selected ? 0 : 1.5,
              ),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
                color: selected
                    ? Colors.white
                    : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        pill(
          'Não',
          noSelected,
          () => onChanged(false),
          color: theme.colorScheme.error,
        ),
        const SizedBox(width: AppSpacing.md),
        pill(
          'Sim',
          yesSelected,
          () => onChanged(true),
          color: theme.colorScheme.primary,
        ),
      ],
    );
  }
}

class _QuestionCard extends StatelessWidget {
  final ChecklistQuestion question;
  final ChecklistAnswerState state;
  final Map<String, Object?> allAnswers;
  final int optionShuffleSeed;
  final TextEditingController Function(String key, [String initial])
      controllerFor;
  final ValueChanged<ChecklistAnswerState> onChanged;
  final VoidCallback? onPlayNarration;
  final VoidCallback? onAddPhoto;
  final ValueChanged<XFile?>? onAudioChanged;
  final VoidCallback? onAddVideo;
  final VoidCallback? onAddFile;
  final void Function(String kind, int index)? onRemoveMedia;
  final VoidCallback? onOpenReference;
  final VoidCallback onScanBarcode;
  final VoidCallback onOpenSignature;

  const _QuestionCard({
    required this.question,
    required this.state,
    required this.allAnswers,
    required this.optionShuffleSeed,
    required this.controllerFor,
    required this.onChanged,
    required this.onPlayNarration,
    required this.onAddPhoto,
    required this.onAudioChanged,
    required this.onAddVideo,
    required this.onAddFile,
    required this.onRemoveMedia,
    required this.onOpenReference,
    required this.onScanBarcode,
    required this.onOpenSignature,
  });

  Color? _parseHexColor(String? hex) {
    if (hex == null || hex.trim().isEmpty) return null;
    var clean = hex.trim().replaceFirst('#', '');
    if (clean.length == 6) clean = 'FF$clean';
    final val = int.tryParse(clean, radix: 16);
    return val == null ? null : Color(val);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final q = question;
    final ansStr = state.answer?.toString();
    final showAlert = q.alertWhenAnswer != null && ansStr == q.alertWhenAnswer;
    final isCritical = ansStr != null && q.criticalWhenAnswers.contains(ansStr);
    final wantsAdditional =
        q.wantsAdditionalField(state.answer) || q.wantsComment(state.answer);
    final wantsPhoto =
        (q.photoRequiredWhenAnswer != null &&
            ansStr == q.photoRequiredWhenAnswer) ||
        q.evidenceOffered('photo', state.answer);
    final wantsAudio = q.evidenceOffered('audio', state.answer);
    final wantsVideo = q.evidenceOffered('video', state.answer);
    final wantsFile = q.evidenceOffered('file', state.answer);
    final wantsLevel = q.wantsLevel(state.answer);

    final options = q.effectiveOptions(shuffleSeed: optionShuffleSeed);
    final helpText = q.localizedHelpText();

    // Check numeric acceptable range warning
    bool outOfAcceptableRange = false;
    if (q.isNumericType &&
        state.answer != null &&
        (q.acceptableMin != null || q.acceptableMax != null)) {
      final n = num.tryParse(state.answer.toString().replaceAll(',', '.'));
      if (n != null) {
        if (q.acceptableMin != null && n < q.acceptableMin!) {
          outOfAcceptableRange = true;
        }
        if (q.acceptableMax != null && n > q.acceptableMax!) {
          outOfAcceptableRange = true;
        }
      }
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: isCritical
            ? AppColors.errorLight.withValues(alpha: 0.35)
            : theme.colorScheme.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: isCritical
              ? AppColors.error
              : theme.colorScheme.primary.withValues(alpha: 0.18),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      q.localizedText(),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if ((helpText ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        helpText!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (onOpenReference != null)
                IconButton(
                  onPressed: onOpenReference,
                  tooltip: 'Ver imagem de referência',
                  icon: Icon(Icons.image_outlined, color: theme.colorScheme.primary),
                ),
              if (onPlayNarration != null)
                IconButton(
                  onPressed: onPlayNarration,
                  tooltip: 'Ouvir áudio',
                  icon: Icon(Icons.volume_up, color: theme.colorScheme.primary),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          // ---------- Answer input by answerType ----------
          _buildAnswerInput(context, options),

          if (outOfAcceptableRange) ...[
            const SizedBox(height: AppSpacing.sm),
            ErrorBanner(
              message:
                  'Valor fora da faixa aceitável (${q.acceptableMin ?? '-∞'} a ${q.acceptableMax ?? '+∞'}).',
            ),
          ],
          if (isCritical) ...[
            const SizedBox(height: AppSpacing.sm),
            const ErrorBanner(message: 'Resposta crítica selecionada.'),
          ],
          if (showAlert && (q.alertMessage ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            ErrorBanner(message: q.alertMessage!),
          ],
          if (wantsLevel && q.level != null) ...[
            const SizedBox(height: AppSpacing.md),
            DropdownButtonFormField<Object>(
              initialValue: state.levelValue,
              decoration: InputDecoration(labelText: q.level!.label),
              items: [
                for (final opt in q.level!.options)
                  DropdownMenuItem(value: opt.value, child: Text(opt.label)),
              ],
              onChanged: (v) => onChanged(state.copyWith(levelValue: v)),
            ),
          ],
          if (wantsAdditional) ...[
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: controllerFor(
                '${q.id}::additional',
                state.additionalText ?? '',
              ),
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: q.additionalField?.label ?? 'Observação',
                hintText: q.additionalField?.placeholder,
              ),
              onChanged: (v) => onChanged(state.copyWith(additionalText: v)),
            ),
            const SizedBox(height: AppSpacing.sm),
            InlineAudioRecorder(
              value: state.audios.isEmpty ? null : state.audios.last,
              onChanged: onAudioChanged ?? (_) {},
              idleLabel: 'Adicionar áudio (opcional)',
            ),
          ],
          if (wantsPhoto) ...[
            const SizedBox(height: AppSpacing.md),
            _MediaPickerSection(
              kind: 'photo',
              files: state.photos,
              buttonLabel: q.evidenceRequestFor('photo')?.label ??
                  q.photoLabel ??
                  'Adicionar foto',
              icon: Icons.photo,
              onAdd: onAddPhoto,
              onRemove: onRemoveMedia == null
                  ? null
                  : (idx) => onRemoveMedia!('photo', idx),
            ),
          ],
          if (wantsAudio && !wantsAdditional) ...[
            const SizedBox(height: AppSpacing.md),
            InlineAudioRecorder(
              value: state.audios.isEmpty ? null : state.audios.last,
              onChanged: onAudioChanged ?? (_) {},
              idleLabel: q.evidenceRequestFor('audio')?.label ?? 'Adicionar áudio',
            ),
          ],
          if (wantsVideo) ...[
            const SizedBox(height: AppSpacing.md),
            _MediaPickerSection(
              kind: 'video',
              files: state.videos,
              buttonLabel:
                  q.evidenceRequestFor('video')?.label ?? 'Adicionar vídeo',
              icon: Icons.videocam,
              onAdd: onAddVideo,
              onRemove: onRemoveMedia == null
                  ? null
                  : (idx) => onRemoveMedia!('video', idx),
            ),
          ],
          if (wantsFile) ...[
            const SizedBox(height: AppSpacing.md),
            _MediaPickerSection(
              kind: 'file',
              files: state.files,
              buttonLabel:
                  q.evidenceRequestFor('file')?.label ?? 'Adicionar arquivo',
              icon: Icons.attach_file,
              onAdd: onAddFile,
              onRemove: onRemoveMedia == null
                  ? null
                  : (idx) => onRemoveMedia!('file', idx),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAnswerInput(
    BuildContext context,
    List<ChecklistOptionItem> options,
  ) {
    final theme = Theme.of(context);
    final q = question;

    switch (q.answerType) {
      case 'info':
        return Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.infoLight,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Row(
            children: [
              const Icon(Icons.info_outline, color: AppColors.info),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  q.localizedHelpText() ?? q.localizedText(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.info,
                  ),
                ),
              ),
            ],
          ),
        );

      case 'calculated':
        final val = ChecklistEngine.evaluateFormula(
          q.formula ?? '',
          allAnswers,
        );
        final formatted = val == null
            ? '—'
            : ChecklistEngine.formatAnswerForDisplay(val, question: q);
        return Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Text(
            'Resultado calculado: $formatted',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        );

      case 'number':
      case 'integer':
      case 'decimal':
      case 'currency':
      case 'percentage':
        final isInt = q.answerType == 'integer';
        final suffix = q.unit ?? (q.answerType == 'percentage' ? '%' : null);
        final prefix = q.answerType == 'currency' ? 'R\$ ' : null;
        return TextField(
          controller: controllerFor(
            q.id,
            state.answer?.toString() ?? '',
          ),
          keyboardType: TextInputType.numberWithOptions(
            decimal: !isInt,
            signed: true,
          ),
          decoration: InputDecoration(
            labelText: 'Valor',
            hintText: '0',
            prefixText: prefix,
            suffixText: suffix,
          ),
          onChanged: (v) => onChanged(state.copyWith(answer: v)),
        );

      case 'counter':
        final current =
            num.tryParse(state.answer?.toString() ?? '')?.toInt() ??
            (q.minValue?.toInt() ?? 0);
        final minV = q.minValue?.toInt() ?? 0;
        final maxV = q.maxValue?.toInt();
        return Row(
          children: [
            IconButton.filledTonal(
              onPressed: current <= minV
                  ? null
                  : () => onChanged(state.copyWith(answer: current - 1)),
              icon: const Icon(Icons.remove),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Text(
                '$current${(q.unit ?? '').isNotEmpty ? ' ${q.unit}' : ''}',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            IconButton.filledTonal(
              onPressed: (maxV != null && current >= maxV)
                  ? null
                  : () => onChanged(state.copyWith(answer: current + 1)),
              icon: const Icon(Icons.add),
            ),
          ],
        );

      case 'slider':
        final minV = (q.minValue ?? 0).toDouble();
        final maxV = (q.maxValue ?? 100).toDouble();
        final safeMax = maxV > minV ? maxV : minV + 100;
        final current =
            (num.tryParse(state.answer?.toString() ?? '')?.toDouble() ?? minV)
                .clamp(minV, safeMax);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${current.toStringAsFixed(q.decimalPlaces ?? 0)}${(q.unit ?? '').isNotEmpty ? ' ${q.unit}' : ''}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Slider(
              value: current,
              min: minV,
              max: safeMax,
              onChanged: (v) => onChanged(state.copyWith(answer: v)),
            ),
          ],
        );

      case 'rating':
        final minR = (q.minValue ?? 1).toInt();
        final maxR = (q.maxValue ?? 5).toInt();
        final current = num.tryParse(state.answer?.toString() ?? '')?.toInt();
        return Wrap(
          spacing: 6,
          children: [
            for (var r = minR; r <= maxR; r++)
              ChoiceChip(
                avatar: Icon(
                  Icons.star,
                  size: 16,
                  color: (current != null && r <= current)
                      ? Colors.amber
                      : theme.colorScheme.onSurfaceVariant,
                ),
                label: Text('$r'),
                selected: current == r,
                onSelected: (_) => onChanged(state.copyWith(answer: r)),
              ),
          ],
        );

      case 'text':
      case 'shortText':
      case 'longText':
        if (q.answerType == 'text' && options.isNotEmpty) {
          return _buildSingleChoiceChips(context, options);
        }
        final keyboard = switch (q.textFormat) {
          'email' => TextInputType.emailAddress,
          'phone' => TextInputType.phone,
          'url' => TextInputType.url,
          _ => TextInputType.text,
        };
        return TextField(
          controller: controllerFor(q.id, state.answer?.toString() ?? ''),
          keyboardType: keyboard,
          minLines: q.answerType == 'longText' ? 3 : 1,
          maxLines: q.answerType == 'longText' ? 6 : 3,
          maxLength: q.maxLength,
          decoration: const InputDecoration(labelText: 'Resposta'),
          onChanged: (v) => onChanged(state.copyWith(answer: v)),
        );

      case 'barcode':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: controllerFor(q.id, state.answer?.toString() ?? ''),
              decoration: InputDecoration(
                labelText: 'Código de barras / QR',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.qr_code_scanner),
                  onPressed: onScanBarcode,
                ),
              ),
              onChanged: (v) => onChanged(state.copyWith(answer: v)),
            ),
          ],
        );

      case 'date':
      case 'time':
      case 'dateTime':
        return OutlinedButton.icon(
          onPressed: () async {
            final now = DateTime.now();
            if (q.answerType == 'time') {
              final picked = await showTimePicker(
                context: context,
                initialTime: TimeOfDay.fromDateTime(now),
              );
              if (picked == null) return;
              final formatted =
                  '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
              onChanged(state.copyWith(answer: formatted));
              return;
            }
            final date = await showDatePicker(
              context: context,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
              initialDate: now,
            );
            if (date == null || !context.mounted) return;
            if (q.answerType == 'date') {
              final formatted = DateFormat('yyyy-MM-dd').format(date);
              onChanged(state.copyWith(answer: formatted));
            } else {
              final time = await showTimePicker(
                context: context,
                initialTime: TimeOfDay.fromDateTime(now),
              );
              if (time == null) return;
              final dt = DateTime(
                date.year,
                date.month,
                date.day,
                time.hour,
                time.minute,
              );
              onChanged(state.copyWith(answer: dt.toIso8601String()));
            }
          },
          icon: const Icon(Icons.event),
          label: Text(
            state.answer == null || state.answer.toString().isEmpty
                ? 'Selecionar'
                : state.answer.toString(),
          ),
        );

      case 'duration':
        return TextField(
          controller: controllerFor(q.id, state.answer?.toString() ?? ''),
          decoration: const InputDecoration(
            labelText: 'Duração (ex: 01:30 ou minutos)',
          ),
          onChanged: (v) => onChanged(state.copyWith(answer: v)),
        );

      case 'gps':
        return Row(
          children: [
            Expanded(
              child: TextField(
                controller: controllerFor(
                  '${q.id}::lat',
                  (state.answer is Map)
                      ? ((state.answer as Map)['latitude']?.toString() ?? '')
                      : '',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: const InputDecoration(labelText: 'Latitude'),
                onChanged: (lat) {
                  final prevMap = (state.answer is Map)
                      ? Map<String, dynamic>.from(state.answer as Map)
                      : <String, dynamic>{};
                  prevMap['latitude'] = double.tryParse(
                    lat.replaceAll(',', '.'),
                  );
                  onChanged(state.copyWith(answer: prevMap));
                },
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: TextField(
                controller: controllerFor(
                  '${q.id}::lng',
                  (state.answer is Map)
                      ? ((state.answer as Map)['longitude']?.toString() ?? '')
                      : '',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: const InputDecoration(labelText: 'Longitude'),
                onChanged: (lng) {
                  final prevMap = (state.answer is Map)
                      ? Map<String, dynamic>.from(state.answer as Map)
                      : <String, dynamic>{};
                  prevMap['longitude'] = double.tryParse(
                    lng.replaceAll(',', '.'),
                  );
                  onChanged(state.copyWith(answer: prevMap));
                },
              ),
            ),
          ],
        );

      case 'signature':
        return OutlinedButton.icon(
          onPressed: onOpenSignature,
          icon: const Icon(Icons.draw),
          label: Text(
            state.photos.isNotEmpty
                ? 'Assinatura capturada (${state.photos.first.name})'
                : 'Assinar na tela',
          ),
        );

      case 'photo':
        return _MediaPickerSection(
          kind: 'photo',
          files: state.photos,
          buttonLabel: 'Selecionar foto(s)',
          icon: Icons.photo,
          onAdd: onAddPhoto,
          onRemove: onRemoveMedia == null
              ? null
              : (idx) => onRemoveMedia!('photo', idx),
        );

      case 'audio':
        return InlineAudioRecorder(
          value: state.audios.isEmpty ? null : state.audios.last,
          onChanged: onAudioChanged ?? (_) {},
          idleLabel: 'Gravar áudio',
        );

      case 'video':
        return _MediaPickerSection(
          kind: 'video',
          files: state.videos,
          buttonLabel: 'Selecionar vídeo(s)',
          icon: Icons.videocam,
          onAdd: onAddVideo,
          onRemove: onRemoveMedia == null
              ? null
              : (idx) => onRemoveMedia!('video', idx),
        );

      case 'file':
        return _MediaPickerSection(
          kind: 'file',
          files: state.files,
          buttonLabel: 'Selecionar arquivo(s)',
          icon: Icons.attach_file,
          onAdd: onAddFile,
          onRemove: onRemoveMedia == null
              ? null
              : (idx) => onRemoveMedia!('file', idx),
        );

      case 'dropdown':
        final currentVal = state.answer?.toString();
        final validValue = options.any((o) => o.value == currentVal)
            ? currentVal
            : null;
        return DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: validValue,
          decoration: const InputDecoration(labelText: 'Selecione'),
          items: [
            for (final opt in options)
              DropdownMenuItem(
                value: opt.value,
                child: Text(opt.label, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (val) => onChanged(
            state.copyWith(
              answer: val,
              levelValue: q.wantsLevel(val) ? state.levelValue : null,
            ),
          ),
        );

      case 'multipleChoice':
        final selected = (state.answer is List)
            ? (state.answer as List).map((e) => e.toString()).toSet()
            : <String>{};
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final opt in options)
              FilterChip(
                label: Text(opt.label),
                selected: selected.contains(opt.value),
                onSelected: (checked) {
                  final next = Set<String>.from(selected);
                  if (checked) {
                    next.add(opt.value);
                  } else {
                    next.remove(opt.value);
                  }
                  onChanged(state.copyWith(answer: next.toList()));
                },
              ),
          ],
        );

      case 'grid':
        return _buildGridInput(context);

      case 'repeat':
        return _buildRepeatInput(context);

      default:
        return _buildSingleChoiceChips(context, options);
    }
  }

  Widget _buildSingleChoiceChips(
    BuildContext context,
    List<ChecklistOptionItem> options,
  ) {
    final current = state.answer?.toString();
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final opt in options)
          ChoiceChip(
            label: Text(opt.label),
            selected: current == opt.value,
            selectedColor: _parseHexColor(opt.colorHex),
            onSelected: (_) {
              final nextState = state.copyWith(
                answer: opt.value,
                levelValue:
                    question.wantsLevel(opt.value) ? state.levelValue : null,
              );
              onChanged(nextState);
            },
          ),
      ],
    );
  }

  Widget _buildGridInput(BuildContext context) {
    final grid = question.grid;
    if (grid == null) return const SizedBox.shrink();
    final gridVal = (state.answer is Map)
        ? Map<String, dynamic>.from(state.answer as Map)
        : <String, dynamic>{};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in grid.rows) ...[
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: 4),
            child: Text(
              row.label,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          for (final col in grid.columns) ...[
            Builder(
              builder: (context) {
                final rowMap = (gridVal[row.id] is Map)
                    ? Map<String, dynamic>.from(gridVal[row.id] as Map)
                    : <String, dynamic>{};
                final cellVal = rowMap[col.id];
                void updateCell(Object? val) {
                  final nextGrid = Map<String, dynamic>.from(gridVal);
                  final nextRow = Map<String, dynamic>.from(rowMap);
                  nextRow[col.id] = val;
                  nextGrid[row.id] = nextRow;
                  onChanged(state.copyWith(answer: nextGrid));
                }

                if (col.type == 'singleChoice' && col.options.isNotEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: DropdownButtonFormField<String>(
                      initialValue: cellVal?.toString(),
                      decoration: InputDecoration(labelText: col.label),
                      items: col.options
                          .map((o) => DropdownMenuItem(value: o, child: Text(o)))
                          .toList(),
                      onChanged: updateCell,
                    ),
                  );
                }

                final isNum = col.type == 'number' || col.type == 'integer';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    controller: controllerFor(
                      '${question.id}::grid::${row.id}::${col.id}',
                      cellVal?.toString() ?? '',
                    ),
                    keyboardType: isNum
                        ? TextInputType.numberWithOptions(
                            decimal: col.type == 'number',
                            signed: true,
                          )
                        : TextInputType.text,
                    decoration: InputDecoration(labelText: col.label),
                    onChanged: (v) {
                      if (isNum) {
                        final parsed = num.tryParse(v.replaceAll(',', '.'));
                        updateCell(parsed ?? v);
                      } else {
                        updateCell(v);
                      }
                    },
                  ),
                );
              },
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildRepeatInput(BuildContext context) {
    final rep = question.repeat;
    if (rep == null) return const SizedBox.shrink();

    final list = (state.answer is List)
        ? (state.answer as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
        : <Map<String, dynamic>>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var idx = 0; idx < list.length; idx++)
          Card(
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${rep.itemLabel} ${idx + 1}',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (list.length > rep.minItems)
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () {
                            final next = List<Map<String, dynamic>>.from(list)
                              ..removeAt(idx);
                            onChanged(state.copyWith(answer: next));
                          },
                        ),
                    ],
                  ),
                  for (final subQ in rep.questions) ...[
                    const SizedBox(height: 8),
                    if (subQ.options.isNotEmpty)
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final opt in subQ.options)
                            ChoiceChip(
                              label: Text(opt),
                              selected: list[idx][subQ.id]?.toString() == opt,
                              onSelected: (_) {
                                final next =
                                    List<Map<String, dynamic>>.from(list);
                                next[idx] = Map<String, dynamic>.from(next[idx])
                                  ..[subQ.id] = opt;
                                onChanged(state.copyWith(answer: next));
                              },
                            ),
                        ],
                      )
                    else
                      TextField(
                        controller: controllerFor(
                          '${question.id}::rep::$idx::${subQ.id}',
                          list[idx][subQ.id]?.toString() ?? '',
                        ),
                        keyboardType: subQ.isNumericType
                            ? const TextInputType.numberWithOptions(
                                decimal: true,
                              )
                            : TextInputType.text,
                        decoration: InputDecoration(
                          labelText: subQ.localizedText(),
                        ),
                        onChanged: (v) {
                          final next = List<Map<String, dynamic>>.from(list);
                          next[idx] = Map<String, dynamic>.from(next[idx])
                            ..[subQ.id] = v;
                          onChanged(state.copyWith(answer: next));
                        },
                      ),
                  ],
                ],
              ),
            ),
          ),
        if (list.length < rep.maxItems)
          OutlinedButton.icon(
            onPressed: () {
              final next = List<Map<String, dynamic>>.from(list)
                ..add(<String, dynamic>{});
              onChanged(state.copyWith(answer: next));
            },
            icon: const Icon(Icons.add),
            label: Text('Adicionar ${rep.itemLabel}'),
          ),
      ],
    );
  }
}

class _MediaPickerSection extends StatelessWidget {
  final String kind;
  final List<XFile> files;
  final String buttonLabel;
  final IconData icon;
  final VoidCallback? onAdd;
  final void Function(int index)? onRemove;

  const _MediaPickerSection({
    required this.kind,
    required this.files,
    required this.buttonLabel,
    required this.icon,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: onAdd,
          icon: Icon(icon, color: theme.colorScheme.primary),
          label: Text(
            files.isEmpty
                ? buttonLabel
                : '$buttonLabel (${files.length} selecionado(s))',
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (files.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < files.length; i++)
                Chip(
                  label: Text(
                    files[i].name,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onDeleted: onRemove == null ? null : () => onRemove!(i),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Read-only summary shown once an execution's status is `completed`.
class _CompletedExecutionView extends StatelessWidget {
  final ExecutionDetail detail;
  final List<ChecklistQuestion> questions;
  final String origin;
  final Map<String, String> authHeaders;
  final void Function(PrivateAudioRef ref) onPlayAudio;

  const _CompletedExecutionView({
    required this.detail,
    required this.questions,
    required this.origin,
    required this.authHeaders,
    required this.onPlayAudio,
  });

  @override
  Widget build(BuildContext context) {
    final evidence = detail.completedEvidence
        .map(MobileEvidenceRef.fromJson)
        .toList();
    final generalEvidence = evidence
        .where((e) => (e.questionId ?? '').trim().isEmpty)
        .toList();

    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      children: [
        _CompletedHeaderCard(detail: detail),
        const SizedBox(height: AppSpacing.lg),
        if (detail.isSimpleBoolean) ...[
          _SimpleAnswerCard(
            booleanAnswer: detail.completedBooleanAnswer,
            evidence: generalEvidence,
            origin: origin,
            authHeaders: authHeaders,
            onPlayAudio: onPlayAudio,
          ),
          const SizedBox(height: AppSpacing.lg),
        ] else ...[
          for (final q in questions) ...[
            _CompletedQuestionCard(
              question: q,
              answer: (detail.completedAnswers[q.id] is Map)
                  ? (detail.completedAnswers[q.id] as Map)
                        .cast<String, dynamic>()
                  : const <String, dynamic>{},
              evidence: evidence.where((e) => e.questionId == q.id).toList(),
              origin: origin,
              authHeaders: authHeaders,
              onPlayAudio: onPlayAudio,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (generalEvidence.isNotEmpty) ...[
            _GeneralEvidenceCard(
              evidence: generalEvidence,
              origin: origin,
              authHeaders: authHeaders,
              onPlayAudio: onPlayAudio,
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
        ],
        _CompletedNotesCard(notes: detail.completedNotes),
      ],
    );
  }
}

class _CompletedHeaderCard extends StatelessWidget {
  final ExecutionDetail detail;
  const _CompletedHeaderCard({required this.detail});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final completedAt = detail.completedAt;
    final dateText = completedAt == null
        ? null
        : DateFormat('dd/MM/yyyy HH:mm').format(completedAt.toLocal());

    final isLate = detail.completionStatus == 'completed_late';
    final statusLabel = isLate ? 'Concluído com atraso' : 'Concluído no prazo';
    final statusColor = isLate ? AppColors.warning : AppColors.success;
    final statusBg = isLate ? AppColors.warningLight : AppColors.successLight;
    final statusIcon = isLate
        ? Icons.timer_off_rounded
        : Icons.check_circle_rounded;

    final score = detail.result?['score'] ?? detail.result?['percentage'];

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: statusBg,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.3),
          width: 2,
        ),
      ),
      child: Row(
        children: [
          Icon(
            statusIcon,
            color: statusColor,
            size: 40,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  statusLabel,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: statusColor,
                  ),
                ),
                if (dateText != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    dateText,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: statusColor,
                    ),
                  ),
                ],
                if (score != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Pontuação: $score',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: statusColor,
                    ),
                  ),
                ],
                if ((detail.location ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    detail.location!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: statusColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AnswerBadge extends StatelessWidget {
  final String answer;
  const _AnswerBadge({required this.answer});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final normalized = answer.trim().toLowerCase();
    const positive = {'sim', 'conforme', 'ok', 'yes', 'true'};
    const negative = {'nao', 'não', 'inconforme', 'no', 'false'};

    final Color bg;
    final Color fg;
    if (positive.contains(normalized)) {
      bg = AppColors.successLight;
      fg = AppColors.success;
    } else if (negative.contains(normalized)) {
      bg = AppColors.errorLight;
      fg = AppColors.error;
    } else {
      bg = theme.colorScheme.surfaceContainerHighest;
      fg = theme.colorScheme.onSurfaceVariant;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        answer.toUpperCase(),
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w900,
          color: fg,
        ),
      ),
    );
  }
}

class _SimpleAnswerCard extends StatelessWidget {
  final bool? booleanAnswer;
  final List<MobileEvidenceRef> evidence;
  final String origin;
  final Map<String, String> authHeaders;
  final void Function(PrivateAudioRef ref) onPlayAudio;

  const _SimpleAnswerCard({
    required this.booleanAnswer,
    required this.evidence,
    required this.origin,
    required this.authHeaders,
    required this.onPlayAudio,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.18),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Resposta',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _AnswerBadge(
            answer: booleanAnswer == null
                ? '—'
                : (booleanAnswer! ? 'Sim' : 'Não'),
          ),
          if (evidence.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            _EvidenceGrid(
              evidence: evidence,
              origin: origin,
              authHeaders: authHeaders,
              onPlayAudio: onPlayAudio,
            ),
          ],
        ],
      ),
    );
  }
}

class _CompletedQuestionCard extends StatelessWidget {
  final ChecklistQuestion question;
  final Map<String, dynamic> answer;
  final List<MobileEvidenceRef> evidence;
  final String origin;
  final Map<String, String> authHeaders;
  final void Function(PrivateAudioRef ref) onPlayAudio;

  const _CompletedQuestionCard({
    required this.question,
    required this.answer,
    required this.evidence,
    required this.origin,
    required this.authHeaders,
    required this.onPlayAudio,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final answerText = ChecklistEngine.formatAnswerForDisplay(
      answer['answer'],
      question: question,
    );
    final additionalText = (answer['additional_text'] as String?) ?? '';
    final level = answer['level'];

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.18),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            question.localizedText(),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (answerText.isNotEmpty) _AnswerBadge(answer: answerText),
              if (level != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    'Nível $level',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
            ],
          ),
          if (additionalText.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.chat_bubble_outline,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      additionalText,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (evidence.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            _EvidenceGrid(
              evidence: evidence,
              origin: origin,
              authHeaders: authHeaders,
              onPlayAudio: onPlayAudio,
            ),
          ],
        ],
      ),
    );
  }
}

class _GeneralEvidenceCard extends StatelessWidget {
  final List<MobileEvidenceRef> evidence;
  final String origin;
  final Map<String, String> authHeaders;
  final void Function(PrivateAudioRef ref) onPlayAudio;

  const _GeneralEvidenceCard({
    required this.evidence,
    required this.origin,
    required this.authHeaders,
    required this.onPlayAudio,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Evidências gerais',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _EvidenceGrid(
            evidence: evidence,
            origin: origin,
            authHeaders: authHeaders,
            onPlayAudio: onPlayAudio,
          ),
        ],
      ),
    );
  }
}

class _CompletedNotesCard extends StatelessWidget {
  final String? notes;
  const _CompletedNotesCard({required this.notes});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = (notes ?? '').trim();
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Observações gerais',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            text.isEmpty ? 'Nenhuma observação adicional informada.' : text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: text.isEmpty ? theme.colorScheme.onSurfaceVariant : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _EvidenceGrid extends StatelessWidget {
  final List<MobileEvidenceRef> evidence;
  final String origin;
  final Map<String, String> authHeaders;
  final void Function(PrivateAudioRef ref) onPlayAudio;

  const _EvidenceGrid({
    required this.evidence,
    required this.origin,
    required this.authHeaders,
    required this.onPlayAudio,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in evidence) ...[
          _EvidenceThumb(
            evidence: e,
            origin: origin,
            authHeaders: authHeaders,
            onPlayAudio: onPlayAudio,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }
}

class _EvidenceThumb extends StatelessWidget {
  final MobileEvidenceRef evidence;
  final String origin;
  final Map<String, String> authHeaders;
  final void Function(PrivateAudioRef ref) onPlayAudio;

  const _EvidenceThumb({
    required this.evidence,
    required this.origin,
    required this.authHeaders,
    required this.onPlayAudio,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final absUrl = absoluteMediaUrl(origin: origin, url: evidence.url);

    switch (evidence.kind) {
      case 'photo':
        return GestureDetector(
          onTap: () =>
              showFullscreenImage(context, url: absUrl, headers: authHeaders),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: Image.network(
              absUrl,
              headers: authHeaders,
              height: 160,
              width: double.infinity,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) => progress == null
                  ? child
                  : Container(
                      height: 160,
                      alignment: Alignment.center,
                      child: const CircularProgressIndicator(),
                    ),
              errorBuilder: (context, error, stack) => Container(
                height: 160,
                color: theme.colorScheme.surfaceContainerHighest,
                alignment: Alignment.center,
                child: Icon(
                  Icons.broken_image,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        );
      case 'audio':
        return OutlinedButton.icon(
          onPressed: () => onPlayAudio(
            PrivateAudioRef(sha256: evidence.sha256, url: evidence.url),
          ),
          icon: Icon(Icons.play_circle, color: theme.colorScheme.primary),
          label: Text(
            'Reproduzir áudio',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        );
      case 'video':
        return EvidenceVideoPlayer(url: absUrl, headers: authHeaders);
      default:
        return Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Row(
            children: [
              Icon(
                Icons.insert_drive_file,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  evidence.originalName,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
    }
  }
}
